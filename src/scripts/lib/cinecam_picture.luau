--!nonstrict
-- Picture controls: white balance, split tone, HDR-style metering and contrast held on
-- the game's own timecycle values. No extra DLLs and no per-pixel pass. VISE writes each
-- override after the game's modifiers, and GET still returns the value the game chose
-- this frame, so a slider can follow weather and hour.
--
-- Temperature is lamp Kelvin, applied as a white-balance gain. The game's color grade
-- multiplies the frame by postfx_color_grading_global_gain_r/g/b, and the same for the
-- alt grade. Both grades stay off until their enable flag is 1, so the gain also turns
-- that flag on. Black stays black and the HUD keeps its own colors. 6500 K is Natural
-- and holds nothing.
--
-- Off, Compare, a cutscene or a missing native gives every held value back.

local Config = require("cinecam_config")

local Picture = {}

local GET = "VISE::_GET_TIMECYCLE_VAR"
local SET = "VISE::_SET_TIMECYCLE_VAR_OVERRIDE"
local CLEAR = "VISE::_CLEAR_TIMECYCLE_VAR_OVERRIDE"
local REFRESH = 0.5
local PROBE_S = 3.0
local EPS = 0.0005
local NATURAL_K = 6500

local names, warned = {}, {}
local function variable(name)
	local hash = vise.joaat(name)
	names[hash] = name
	return hash
end

-- Player sliders mapped onto named timecycle vars from the 1.0.2.1 table.
-- Multipliers are neutral at 1, offsets at 0, independent of the startup preset.
local CHANNELS = {
	{ key = "picture_sat", name = "postfx_desaturation", mode = "mul", lo = 0.0, hi = 3.0 },
	{ key = "picture_exposure", name = "postfx_exposure", mode = "add", scale = 1.0, lo = -3.5, hi = 3.0 },
	{ key = "picture_contrast", name = "postfx_contrast_amount", mode = "mul", lo = 0.2, hi = 2.5 },
	-- Move both tails of the exposure meter together. Actual shadow lift and
	-- highlight compression come from the separate tonal gains below.
	{ key = "picture_hdr", name = "postfx_exposure_lowlights_percent", mode = "add", scale = -0.08, lo = 0, hi = 1 },
	{ key = "picture_hdr", name = "postfx_exposure_highlights_percent", mode = "add", scale = -0.08, lo = 0, hi = 1 },
	{ key = "picture_hdr", name = "postfx_contrast_pivot", mode = "add", scale = -0.04, lo = 0.01, hi = 1 },
}

for _, ch in CHANNELS do
	ch.hash = variable(ch.name)
end

-- The game's own yellow-green cast. Cold fades it out and Filmmaker Mode clears it.
local FILTER = {
	target = variable("color_temperature_target"),
	tint = variable("color_temperature_tint"),
}

local function grade_pass(prefix)
	local function gains(band)
		local base = prefix .. band .. "_gain_"
		return { variable(base .. "r"), variable(base .. "g"), variable(base .. "b") }
	end
	return {
		enabled = variable(prefix .. "enabled"),
		global = gains("global"),
		shadows = gains("shadows"),
		highlights = gains("highlights"),
	}
end
local GRADES = { grade_pass("postfx_color_grading_"), grade_pass("postfx_color_grading_alt_") }

-- Filmmaker Mode shows the source frame without these effects.
local FILMMAKER_OFF = {
	variable("postfx_motionblurlength"),
	variable("postfx_motionblur_strength_scale"),
	variable("postfx_vignette_intensity"),
	variable("chrom_aberration_coeff"),
}

-- Share of the full lamp color that reaches the picture. An eye adapts to a lamp, so
-- the full color of 2700 K would look far more orange than the room does.
local LAMP_STRENGTH = 0.6
-- A script reload can drop an override without telling us, so each one is sent again.
local RESEND_S = 2.0
local logged_kelvin = nil
local Features = require("cinecam_features")
local logged_filmmaker = false

local sent_at: { [number]: number } = {}
local held: { [number]: number } = {}
local last_apply = -math.huge
local last_values = {}
local rendered = nil
local clock = 0.0
local available: boolean? = nil
local failed = false
local probe_left: number? = nil
local logged_missing = false
local logged_ready = false
local boot_checked = false

local function finite(v: any): boolean
	return type(v) == "number" and v == v and math.abs(v) < 50000
end

local function call(name: string, sig: string, ...): (boolean, any)
	return pcall(vise.native.call, name, sig, ...)
end

local function storage_get(key: string): any
	local ok, v = pcall(vise.storage.get, key)
	return if ok then v else nil
end

local function storage_set(key: string, v: any)
	pcall(vise.storage.set, key, v)
end

local function clear_hash(hash: number)
	if held[hash] == nil then
		return
	end
	call(CLEAR, "u32->b", hash)
	held[hash] = nil
end

function Picture.release()
	for hash in held do
		call(CLEAR, "u32->b", hash)
	end
	table.clear(held)
	table.clear(last_values)
	rendered = nil
end

local function crash_locked(): boolean
	if failed then
		return true
	end
	-- Only a leftover flag from the previous run means the first use crashed.
	-- The live probe also writes picture_testing, and that must not lock this session.
	if not boot_checked then
		boot_checked = true
		if storage_get("picture_testing") == true then
			storage_set("picture_testing", false)
			storage_set("picture_failed", true)
			failed = true
			Config.set("picture_enabled", false)
			vise.log("cinecam: picture controls stayed off after a failed first use")
			return true
		end
		if storage_get("picture_failed") == true then
			failed = true
			return true
		end
	end
	return false
end

local function probe(): boolean
	if available ~= nil then
		return available
	end
	if crash_locked() then
		available = false
		return false
	end
	local ok, v = call(GET, "u32->f32", CHANNELS[3].hash)
	if not ok then
		available = false
		if not logged_missing then
			logged_missing = true
			vise.log("cinecam: picture controls unavailable (" .. GET .. ")")
		end
		return false
	end
	if not finite(v) then
		-- World still loading: try again next tick.
		return false
	end
	available = true
	if not logged_ready then
		logged_ready = true
		vise.log("cinecam: picture controls ready")
	end
	return true
end

function Picture.available(): boolean
	if crash_locked() then
		return false
	end
	if vise.native == nil or not vise.native.available() then
		return false
	end
	if available == false then
		return false
	end
	if available == true then
		return true
	end
	probe()
	return available ~= false
end

-- No formatted strings or temporary tables on unchanged frames.
local GRADE_KEYS = { "picture_temp", "picture_sat", "picture_exposure", "picture_contrast",
	"picture_filmmaker", "picture_tint", "picture_shadows", "picture_highlights", "picture_hdr" }
local function changed(cfg)
	for _, key in GRADE_KEYS do
		if cfg[key] ~= last_values[key] then return true end
	end
	return false
end

local function wanted(cfg): boolean
	return cfg.picture_enabled == true and cfg.picture_compare ~= true
end

local function target_of(ch, cfg): number?
	local slider = cfg[ch.key]
	if type(slider) ~= "number" then
		return nil
	end
	local neutral = if ch.mode == "add" then 0 else 1
	if math.abs(slider - neutral) <= EPS then
		return nil
	end
	return slider
end

local function unavailable(hash)
	clear_hash(hash)
	if not warned[hash] then
		warned[hash] = true
		vise.log("cinecam: skipping unavailable picture channel " .. names[hash])
	end
end

local function hold_hash(hash: number, want: number): boolean
	if held[hash] ~= nil and math.abs(want - held[hash]) <= EPS and clock - (sent_at[hash] or -math.huge) < RESEND_S then
		return true
	end
	local set_ok, placed = call(SET, "u32,f32->b", hash, want)
	if set_ok and placed == true then
		held[hash] = want
		sent_at[hash] = clock
		return true
	end
	unavailable(hash)
	return false
end

local function read_game(hash: number): number?
	local ok, value = call(GET, "u32->f32", hash)
	if ok and finite(value) then
		return value
	end
	unavailable(hash)
	return nil
end

-- Linear sRGB of a black-body lamp, from the Kim et al. fit of the Planckian locus.
local function lamp_rgb(kelvin: number): { number }
	local t = math.clamp(kelvin, 2300, 25000)
	local x, y
	if t <= 4000 then
		x = -0.2661239e9 / t ^ 3 - 0.2343589e6 / t ^ 2 + 0.8776956e3 / t + 0.179910
		y = -0.9549476 * x ^ 3 - 1.37418593 * x ^ 2 + 2.09137015 * x - 0.16748867
	else
		x = -3.0258469e9 / t ^ 3 + 2.1070379e6 / t ^ 2 + 0.2226347e3 / t + 0.240390
		y = 3.0817580 * x ^ 3 - 5.87338670 * x ^ 2 + 3.75112997 * x - 0.37001483
	end
	local X, Z = x / y, (1 - x - y) / y
	return {
		math.max(3.2406 * X - 1.5372 - 0.4986 * Z, 0.001),
		math.max(-0.9689 * X + 1.8758 + 0.0415 * Z, 0.001),
		math.max(0.0557 * X - 0.2040 + 1.0570 * Z, 0.001),
	}
end

-- Red, green and blue gains for a lamp. 6500 K is 1, 1, 1. Rec.709 luminance of white
-- stays at 1, so the slider changes hue and leaves brightness to Exposure.
function Picture.gains(kelvin: number): { number }
	local lamp, white = lamp_rgb(kelvin), lamp_rgb(NATURAL_K)
	local g = {}
	for i = 1, 3 do
		g[i] = (lamp[i] / white[i]) ^ LAMP_STRENGTH
	end
	local luma = 0.2126 * g[1] + 0.7152 * g[2] + 0.0722 * g[3]
	for i = 1, 3 do
		g[i] /= luma
	end
	return g
end

local function apply_filter(kelvin: number, filmmaker: boolean, tint: number)
	local keep = 1
	if filmmaker then
		keep = 0
	elseif kelvin > NATURAL_K then
		keep = math.clamp(1 - (kelvin - NATURAL_K) / (10000 - NATURAL_K), 0, 1)
	end
	for _, hash in FILTER do
		local offset = if hash == FILTER.tint then tint * 0.35 else 0
		local game = if keep < 1 or math.abs(offset) > EPS then read_game(hash) else nil
		if game == nil then
			clear_hash(hash)
		else
			hold_hash(hash, game * keep + offset)
		end
	end
end

-- Negative values cool toward teal, positive values warm toward amber.
-- Balance the green channel so split tone alone leaves white luminance alone.
local function tone(amount, level)
	if math.abs(amount) <= EPS and math.abs(level - 1) <= EPS then return nil end
	local red, blue = 0.48 * amount, -0.60 * amount
	local green = -(0.2126 * red + 0.0722 * blue) / 0.7152
	return { level * (1 + red), level * (1 + green), level * (1 + blue) }
end

local function apply_band(hashes, gains)
	-- Don't leave a partial RGB cast if the game rejects one component.
	if gains then
		for i, hash in hashes do
			local game = read_game(hash)
			if not game or not hold_hash(hash, math.clamp(game * gains[i], 0, 16)) then break end
			if i == 3 then return true end
		end
	end
	for _, hash in hashes do clear_hash(hash) end
	return false
end

local function apply_grades(cfg)
	local kelvin = if type(cfg.picture_temp) == "number" then cfg.picture_temp else NATURAL_K
	apply_filter(kelvin, cfg.picture_filmmaker == true, cfg.picture_tint or 0)
	local gains = if math.abs(kelvin - NATURAL_K) > 0.5 then Picture.gains(kelvin) else nil
	local hdr = cfg.picture_hdr or 0
	local shadows = tone(cfg.picture_shadows or 0, 1 + 0.55 * hdr)
	local highlights = tone(cfg.picture_highlights or 0, 1 - 0.28 * hdr)
	local active = 0
	for _, grade in GRADES do
		local enabled = (gains or shadows or highlights) and read_game(grade.enabled) ~= nil and hold_hash(grade.enabled, 1)
		local lamp = apply_band(grade.global, enabled and gains)
		local low = apply_band(grade.shadows, enabled and shadows)
		local high = apply_band(grade.highlights, enabled and highlights)
		if lamp then active += 1 end
		if not (lamp or low or high) then
			clear_hash(grade.enabled)
		end
	end
	if gains and logged_kelvin ~= kelvin then
		logged_kelvin = kelvin
		vise.log(string.format(
			"cinecam: picture temperature %.0f K, gain %.2f %.2f %.2f, active passes %d",
			kelvin, gains[1], gains[2], gains[3], active
		))
	end
end

local function apply_filmmaker(cfg)
	local on = cfg.picture_filmmaker == true
	local placed = 0
	for _, hash in FILMMAKER_OFF do
		if on and read_game(hash) ~= nil then
			if hold_hash(hash, 0) then
				placed += 1
			end
		else
			clear_hash(hash)
		end
	end
	Features.set("filmmaker", if not on then "disabled" elseif placed == 0 then "unsupported" else "active",
		if not on then "setting" elseif placed == #FILMMAKER_OFF then "all" elseif placed > 0 then "partial" else "no_channels",
		on, if on then placed > 0 else nil)
	if on and not logged_filmmaker then
		logged_filmmaker = true
		vise.log(string.format("cinecam: picture filmmaker held %d of %d effects off", placed, #FILMMAKER_OFF))
	end
end

local function apply(cfg)
	-- The persistent first-use test belongs to committed Picture controls.
	-- A temporary grade must not mark a look as tested on disk.
	if cfg == Config.values and probe_left == nil and storage_get("picture_tested") ~= true then
		storage_set("picture_testing", true)
		probe_left = PROBE_S
	end
	apply_grades(cfg)
	apply_filmmaker(cfg)
	for _, ch in CHANNELS do
		local slider = target_of(ch, cfg)
		if slider == nil then
			clear_hash(ch.hash)
			continue
		end
		local game = read_game(ch.hash)
		if game ~= nil then
			local want = if ch.mode == "add" then game + slider * ch.scale else game * slider
			hold_hash(ch.hash, math.clamp(want, ch.lo, ch.hi))
		end
	end
end

function Picture.tick(dt: number, paused: boolean?, effective)
	clock += if type(dt) == "number" and dt > 0 then dt else 0
	if probe_left ~= nil then
		probe_left -= if type(dt) == "number" and dt > 0 then dt else 0
		if probe_left <= 0 then
			probe_left = nil
			storage_set("picture_testing", false)
			storage_set("picture_tested", true)
		end
	end
	local cfg = effective or Config.values
	if paused or not wanted(cfg) then
		local why = if paused then (if cfg.cam_framing_only then "framing_only" else "scene")
			elseif cfg.picture_compare then "compare" else "setting"
		Features.set("picture", if failed then "failed" elseif not cfg.picture_enabled then "disabled" else "blocked",
			if failed then "first_use_lock" else why, cfg.picture_enabled, available)
		Features.set("filmmaker", if cfg.picture_filmmaker then "blocked" else "disabled", why, cfg.picture_filmmaker, available)
		if next(last_values) ~= nil or next(held) ~= nil then Picture.release() end
		rendered = cfg
		return
	end
	if not probe() then
		local why = if failed then "first_use_lock" elseif available == false then "vise" else "loading"
		Features.set("picture", if failed then "failed" elseif available == false then "unsupported" else "pending", why, true, available)
		Features.set("filmmaker", "blocked", why, cfg.picture_filmmaker, available)
		Picture.release()
		return
	end
	-- Committing a preview still needs the first-use check for the live config.
	if rendered == cfg and clock - last_apply < REFRESH and not changed(cfg) then
		return
	end
	rendered = cfg
	for _, key in GRADE_KEYS do last_values[key] = cfg[key] end
	last_apply = clock
	apply(cfg)
	Features.set("picture", if next(held) then "active" else "idle",
		if cfg ~= Config.values then "preview" elseif next(warned) then "channel_fallback" elseif not next(held) then "neutral" else "applied", true, true)
end

function Picture.status(): string
	if not Picture.available() then
		return "unavailable"
	end
	local cfg = rendered or Config.values
	if cfg.picture_enabled ~= true then
		return "off"
	end
	if cfg.picture_compare == true then
		return "comparing original"
	end
	local n = 0
	for _ in held do
		n += 1
	end
	return string.format("on, %d held", n)
end

return Picture
