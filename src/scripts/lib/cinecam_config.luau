--!nonstrict
-- CineCam settings: schema, validation, persistence through vise.storage, colors and key bindings.
--
-- Each setting is stored under its own key, so scripts/.data/cinecam.json stays a flat,
-- hand-editable object ({ "mission_color": "#FF69B4", ... }).

local Config = {}

export type Bind = { kind: string, code: number?, name: string? }

local VK_RBUTTON = 0x02
local VK_PRIOR = 0x21
local VK_NEXT = 0x22
local VK_END = 0x23
local VK_HOME = 0x24
local VK_F2 = 0x71
local VK_F3 = 0x72

local SAVE_DELAY = 0.5
local FT_PER_M = 3.28084
local CHASE_HEIGHT_MIN = 0.40
local CHASE_HEIGHT_MAX = 30 / FT_PER_M
local CHOPPER_HEIGHT_MIN = 85 / FT_PER_M
local CHOPPER_HEIGHT_MAX = 115 / FT_PER_M
local CHOPPER_HEIGHT_DEFAULT = 100 / FT_PER_M
local chopper_height = false

Config.PRESETS = {
	{ name = "Barbie Pink", hex = "#FF69B4" },
	{ name = "Light Blue", hex = "#5AC8FA" },
	{ name = "Coil Blue", hex = "#3E6AE1" },
	{ name = "White", hex = "#FFFFFF" },
	{ name = "Cyan", hex = "#00E5FF" },
	{ name = "Lime", hex = "#A4FF3C" },
	{ name = "Orange", hex = "#FF9F1C" },
	{ name = "Red", hex = "#FF3B30" },
	{ name = "Purple", hex = "#AF52DE" },
	{ name = "Gold", hex = "#FFD60A" },
}

local SCHEMA = {
	{ key = "cam_enabled", kind = "bool", default = true },
	{ key = "cam_mode", kind = "enum", default = "auto", options = { "hotkey", "auto" }, was = { "hotkey" } },
	-- On: CineCam stands down completely in garages, mod shops and car shops.
	{ key = "garage_off", kind = "bool", default = true },
	-- On: CineCam also runs in passenger, truck-bed, turret and gunner seats.
	{ key = "passenger_cam", kind = "bool", default = true, was = { false } },
	-- Override preset: while on, this one preset loads on every vehicle class.
	{ key = "override_enabled", kind = "bool", default = false },
	{ key = "override_preset", kind = "text", default = "b:fly_drone_dyn", was = { "" } },
	{ key = "cam_distance", kind = "number", default = 17 / FT_PER_M, min = 1.2, max = 20.0, was = { 9.0, 4 } },
	-- Chase shots stay at 30 ft at most, so the camera stays under bridges.
	-- Chopper chase uses 85 to 115 ft, default 100. Storage accepts that band.
	-- The floor sits near the bars so a motorcycle look can sit below eye level.
	{ key = "cam_height", kind = "number", default = 6 / FT_PER_M, min = 0.40, max = 115 / 3.28084, was = { 5.5 } },
	-- Side offset, metres. Positive sits the camera to the right of the ride.
	{ key = "cam_side", kind = "number", default = 0.0, min = -2.0, max = 2.0 },
	{ key = "cam_pitch", kind = "number", default = -12.0, min = -45.0, max = 18.0, was = { -18.0, -13.0 } },
	{ key = "cam_fov", kind = "number", default = 50.0, min = 40.0, max = 90.0, was = { 62.0, 80.0 } },
	-- Drone shots: auto-zoom stays inside these lens limits. Lower FOV is more zoomed in.
	{ key = "drone_autozoom", kind = "bool", default = true },
	{ key = "drone_fov_min", kind = "number", default = 55, min = 40.0, max = 90.0, was = { 48.0 } },
	{ key = "drone_fov_max", kind = "number", default = 70, min = 40.0, max = 90.0, was = { 82.0 } },
	{ key = "cam_smoothing", kind = "number", default = 6.0, min = 1.0, max = 12.0, was = { 4 } },
	{ key = "corner_strength", kind = "number", default = 0.0, min = 0.0, max = 1.0 },
	{ key = "cam_reverse_flip", kind = "bool", default = true },
	{ key = "cam_look", kind = "bool", default = true },
	-- Framing only: distance and FOV. The gameplay camera supplies the rest.
	{ key = "cam_framing_only", kind = "bool", default = false },
	-- Controller keeps vanilla chase look. MKB keeps the mouse look while you drive.
	{ key = "cam_input", kind = "enum", default = "controller", options = { "controller", "mkb" } },
	-- Console is vanilla. Off keeps the look. 1.5 s waits like the PC hold.
	{ key = "cam_autocenter", kind = "enum", default = "console", options = { "console", "off", "1.5" } },
	-- Kept so an older save still loads. A forced Close, Mid or Far copies onto every family.
	{ key = "burnout_zoom", kind = "enum", default = "auto", options = { "auto", "close", "mid", "far" } },
	-- Each family starts on its own shot. Close is cars and motorcycles, Mid SUVs, Far trucks.
	{ key = "burnout_zoom_close", kind = "enum", default = "close", options = { "close", "mid", "far" } },
	{ key = "burnout_zoom_mid", kind = "enum", default = "mid", options = { "close", "mid", "far" } },
	{ key = "burnout_zoom_far", kind = "enum", default = "far", options = { "close", "mid", "far" } },
	{ key = "cam_collision", kind = "bool", default = true },
	-- Debug: on, the collision probes also see foliage. Off, trees and leaves stay out of the shot.
	{ key = "cam_probe_foliage", kind = "bool", default = true, was = { false } },
	-- Drunk cam (global, not part of camera presets): cars, motorbikes, quads and bicycles only.
	{ key = "drunk_enabled", kind = "bool", default = true, was = { false } },
	-- `was`: earlier defaults. A saved value that still equals one of them was never chosen by
	-- the player, so it moves to the current default.
	{ key = "drunk_intensity", kind = "number", default = 0.6, min = 0.1, max = 2.0, was = { 1.0, 0.5 } },
	{ key = "drunk_speed", kind = "number", default = 1, min = 0.3, max = 2.0, was = { 0.5 } },
	-- Global across camera presets. Strength is the fraction of normal speed removed.
	{ key = "crash_slowmo", kind = "bool", default = true },
	{ key = "crash_strength", kind = "number", default = 0.65, min = 0.05, max = 0.95 },
	{ key = "crash_seconds", kind = "number", default = 1, min = 1, max = 5, integer = true, was = { 4 } },
	-- Speed, nitro and drift effects. fx_strength and drift_freedom are part of camera presets.
	{ key = "fx_strength", kind = "number", default = 0.0, min = 0.0, max = 2.0, was = { 0.7, 1 } },
	{ key = "speed_fov", kind = "number", default = 3, min = 0.0, max = 15.0, was = { 6.0 } },
	{ key = "brake_fov", kind = "bool", default = true, was = { false } },
	{ key = "speed_rumble", kind = "bool", default = false, was = { true } },
	{ key = "nos_enabled", kind = "bool", default = true },
	-- The most degrees nitro ever adds, at the peak of the punch, on any preset.
	{ key = "nos_fov", kind = "number", default = 2, min = 0.0, max = 25.0, was = { 14.0, 3.0 } },
	{ key = "nos_kick", kind = "bool", default = true },
	{ key = "nos_rumble", kind = "bool", default = true },
	{ key = "nos_streaks", kind = "bool", default = true },
	{ key = "nos_streak_style", kind = "enum", enabled_by = "nos_streaks", default = "pulse", options = { "classic", "pulse", "neon" }, was = { "classic" } },
	{ key = "nos_wind", kind = "bool", default = true },
	{ key = "nos_wind_style", kind = "enum", enabled_by = "nos_wind", default = "pulse", options = { "classic", "pulse", "neon" }, was = { "classic" } },
	{ key = "nos_tint", kind = "bool", default = true },
	{ key = "nos_palette", kind = "enum", default = "street", options = { "street", "ice" } },
	{ key = "drift_enabled", kind = "bool", default = true },
	{ key = "spin_roof", kind = "bool", default = false },
	{ key = "drift_trails", kind = "enum", default = "off", options = { "off", "neon", "ember" } },
	{ key = "tire_smoke", kind = "enum", default = "off", options = { "off", "mist", "dense" }, was = { "dense" } },
	-- White on both sides is plain smoke. smoke_mix is the player's share, the rest is white.
	{ key = "smoke_left_color", kind = "color", default = "#3E6AE1", was = { "#FFFFFF" } },
	{ key = "smoke_right_color", kind = "color", default = "#A4FF3C", was = { "#FFFFFF" } },
	{ key = "smoke_mix", kind = "number", default = 0, min = 0.0, max = 1.0, was = { 0.6, 0.65 } },
	{ key = "drift_freedom", kind = "number", default = 0.0, min = 0.0, max = 1.0, was = { 0.5, 0.35, 0.6 } },

	-- Only preferences are saved. Starting a trip always requires a menu action.
	{ key = "drive_profile", kind = "enum", default = "hurry", options = { "sloth", "chill", "standard", "hurry", "mad_max" }, was = { "sloth" } },
	{ key = "drive_arrival", kind = "bool", default = true },
	{ key = "arrows_enabled", kind = "bool", default = true, was = { false } },
	{ key = "mission_color", kind = "color", default = "#FF69B4" },
	{ key = "waypoint_color", kind = "color", default = "#5AC8FA" },
	-- Arrows in the row, two chevrons each. `from`: an older key a save may still hold instead.
	{ key = "arrow_count", kind = "number", default = 1, min = 1, max = 4, integer = true,
		from = { key = "chevron_count", map = function(n: number): number
			return math.ceil(n / 2)
		end }, was = { 2 } },
	-- No longer used (replaced by arrow_count): kept so saved files still load.
	{ key = "chevron_count", kind = "number", default = 4, min = 2, max = 6, integer = true },
	-- No longer used (game objects have one size): kept so saved files still load.
	{ key = "chevron_size", kind = "number", default = 1.0, min = 0.5, max = 2.0 },
	{ key = "arrow_opacity", kind = "number", default = 1, min = 0.2, max = 1.0, was = { 0.72 } },
	{ key = "show_distance", kind = "number", default = 201.168, min = 30, max = 500, was = { 180 } },
	{ key = "fade_distance", kind = "number", default = 3.048, min = 3, max = 120, was = { 30 } },
	{ key = "hide_distance", kind = "number", default = 9.144, min = 0, max = 60, was = { 15 } },
	{ key = "glow", kind = "number", default = 1.5, min = 0.0, max = 2.0, was = { 1.0 } },
	-- No longer used (the arrows are game objects now, and the game hides them): kept so
	-- saved files still load.
	{ key = "occlusion", kind = "bool", default = true },
	-- The GPS route laid on the road. Below 100% the game draws it dithered.
	{ key = "road_enabled", kind = "bool", default = true },
	-- Turn signals ahead of GPS turns.
	{ key = "signals_enabled", kind = "bool", default = true },
	{ key = "hazards_enabled", kind = "bool", default = true },
	{ key = "drive_hud_enabled", kind = "bool", default = true, was = { false } },
	{ key = "drive_hud_size", kind = "enum", default = "normal", options = { "small", "normal", "large" } },
	{ key = "drive_hud_height", kind = "enum", default = "low", options = { "regular", "low" }, was = { "regular" } },
	-- While on, every car uses this HUD. Boats, planes, bikes and scooters keep their class HUD.
	{ key = "hud_override_enabled", kind = "bool", default = false },
	{ key = "hud_override_preset", kind = "text", default = "b:Sedan-ABS", was = { "" } },
	-- Speed is the primary instrument and follows the master switch.
	{ key = "hud_rpm", kind = "bool", default = true },
	{ key = "hud_fuel", kind = "bool", default = true },
	{ key = "hud_nos", kind = "bool", default = true },
	{ key = "road_opacity", kind = "number", default = 0.75, min = 0.3, max = 1.0, was = { 0.6, 1.0 } },
	{ key = "units", kind = "enum", default = "auto", options = { "auto", "metric", "imperial" } },

	{ key = "combat_handoff", kind = "bool", default = true },
	{ key = "combat_hide_arrows", kind = "bool", default = true },
	{ key = "blend_seconds", kind = "number", default = 0.6, min = 0.3, max = 1.5 },
	{ key = "return_delay", kind = "number", default = 0.8, min = 0.3, max = 3.0 },
	{ key = "aim_key_enabled", kind = "bool", default = true },
	{ key = "aim_key", kind = "bind", default = { kind = "key", code = VK_RBUTTON } },

	{ key = "menu_key", kind = "bind", default = { kind = "key", code = VK_F2 },
		was = { { kind = "key", code = VK_PRIOR } } },
	{ key = "cam_key", kind = "bind", default = { kind = "key", code = VK_F3 },
		was = { { kind = "key", code = VK_NEXT } } },
	-- Turns the override preset on and off. Keyboard Home only.
	{ key = "override_key", kind = "bind", default = { kind = "key", code = VK_HOME } },
	-- Turns picture controls on and off. Keyboard End only.
	{ key = "picture_key", kind = "bind", default = { kind = "key", code = VK_END } },

	-- Saved settings: whether the saved snapshot is loaded every time CineCam starts.
	{ key = "profile_autoload", kind = "bool", default = true },
	-- Studio preferences are independent. An explicit Christmas choice survives upgrades.
	-- Apex and Contact Sheet stay in Studio as backup layouts. Production cycles the three below.
	{ key = "ui_layout", kind = "enum", default = "sidepanel", options = { "sidepanel", "compact", "blueprint" } },
	{ key = "ui_theme", kind = "enum", default = "newyear", options = { "cinecam", "xmas", "newyear" }, was = { "cinecam" } },
	{ key = "ui_text_size", kind = "enum", default = "small", options = { "small", "normal", "large" }, was = { "normal" } },
	{ key = "ui_reduce_motion", kind = "bool", default = false },
	-- Theme picture under the light menu panel. Off restores the plain white area.
	{ key = "ui_welcome", kind = "bool", default = true },
	{ key = "ui_button_style", kind = "enum", default = "auto", options = { "auto", "ps5", "xbox", "pc" } },
	-- F2 and VISE Menu language. Default English. Not part of a camera preset snapshot.
	{ key = "ui_lang", kind = "enum", default = "en", options = { "en", "es", "ru", "uk", "fr", "de", "pt", "he", "ar", "fa", "ur", "ja", "ko", "zh" } },

	-- Picture controls. Off keeps the game's own color. 6500 K and the 100% sliders hold nothing.
	{ key = "picture_enabled", kind = "bool", default = false, was = { true } },
	{ key = "picture_temp", kind = "number", default = 6500, min = 2700, max = 10000, integer = true, was = { 5500 } },
	{ key = "picture_sat", kind = "number", default = 1.0, min = 0.0, max = 3.0, was = { 1.25 } },
	{ key = "picture_exposure", kind = "number", default = 0.0, min = -3.5, max = 3.0, was = { -0.3 } },
	{ key = "picture_contrast", kind = "number", default = 1.0, min = 0.2, max = 2.5, was = { 1.1 } },
	{ key = "picture_tint", kind = "number", default = 0, min = -1, max = 1 },
	{ key = "picture_shadows", kind = "number", default = 0, min = -1, max = 1 },
	{ key = "picture_highlights", kind = "number", default = 0, min = -1, max = 1 },
	{ key = "picture_hdr", kind = "number", default = 0, min = 0, max = 1 },
	{ key = "picture_filmmaker", kind = "bool", default = false },
	{ key = "picture_compare", kind = "bool", default = false },
}

-- Settings that are about the saved snapshot itself, so they are never part of it.
local NOT_IN_SNAPSHOT = { profile_autoload = true, ui_lang = true, picture_compare = true }

local by_key = {}
for _, entry in SCHEMA do
	by_key[entry.key] = entry
end

local values = {}
local dirty = {}
local dirty_count = 0
local quiet = 0
local color_cache = {}

-- Colors ------------------------------------------------------------------------------------

-- "#RRGGBB" or "RRGGBB" -> r, g, b in 0..255, or nil.
function Config.parse_hex(text: any): (number?, number?, number?)
	if type(text) ~= "string" then
		return nil, nil, nil
	end
	local hex = string.match(text, "^%s*#?(%x%x%x%x%x%x)%s*$")
	if hex == nil then
		return nil, nil, nil
	end
	return tonumber(string.sub(hex, 1, 2), 16), tonumber(string.sub(hex, 3, 4), 16), tonumber(string.sub(hex, 5, 6), 16)
end

function Config.to_hex(r: number, g: number, b: number): string
	local function byte(v: number): number
		return math.clamp(math.floor(v + 0.5), 0, 255)
	end
	return string.format("#%02X%02X%02X", byte(r), byte(g), byte(b))
end

-- Preset index for a hex color, or nil when it is a custom color.
function Config.preset_index(hex: string): number?
	local upper = string.upper(hex)
	for i, preset in Config.PRESETS do
		if preset.hex == upper then
			return i
		end
	end
	return nil
end

-- The color stored under `key` as { r, g, b } in 0..1.
function Config.color(key: string): { number }
	local hex = values[key]
	local cached = color_cache[key]
	if cached ~= nil and cached.hex == hex then
		return cached.rgb
	end
	local r, g, b = Config.parse_hex(hex)
	local rgb = { (r or 255) / 255, (g or 255) / 255, (b or 255) / 255 }
	color_cache[key] = { hex = hex, rgb = rgb }
	return rgb
end

-- Validation --------------------------------------------------------------------------------

local function copy_bind(bind: Bind): Bind
	return { kind = bind.kind, code = bind.code, name = bind.name }
end

local function valid_bind(v: any): boolean
	if type(v) ~= "table" then
		return false
	end
	if v.kind == "key" then
		return type(v.code) == "number" and v.code >= 1 and v.code <= 254 and v.code == math.floor(v.code)
	elseif v.kind == "pad" then
		return type(v.name) == "string" and #v.name > 0 and #v.name <= 16
	end
	return false
end

local function height_limits(live: boolean): (number, number)
	if live and chopper_height then
		return CHOPPER_HEIGHT_MIN, CHOPPER_HEIGHT_MAX
	end
	if live then
		return CHASE_HEIGHT_MIN, CHASE_HEIGHT_MAX
	end
	return CHASE_HEIGHT_MIN, CHOPPER_HEIGHT_MAX
end

-- A valid value for `entry`, or nil when `v` cannot be used.
-- `storage` keeps a saved Chopper chase height. Live sets use the active slider band.
local function sanitize(entry, v: any, storage: boolean?): any
	local kind = entry.kind
	if kind == "bool" then
		if type(v) == "boolean" then
			return v
		end
	elseif kind == "number" then
		local n = tonumber(v)
		if n ~= nil and n - n == 0 then
			-- Older picture saves stored temperature as a -1..1 tint. Map that
			-- onto lamp Kelvin before the new range clamps it.
			if entry.key == "picture_temp" and n >= -1 and n <= 1 then
				if n >= 0 then
					n = 6500 - n * (6500 - 2700)
				else
					n = 6500 + (-n) * (10000 - 6500)
				end
			end
			local lo, hi = entry.min, entry.max
			if entry.key == "cam_height" then
				lo, hi = height_limits(storage ~= true)
			end
			n = math.clamp(n, lo, hi)
			if entry.integer then
				n = math.floor(n + 0.5)
			end
			return n
		end
	elseif kind == "enum" then
		-- Older saves stored the CineCam overlay theme as vicecam.
		if entry.key == "ui_theme" and v == "vicecam" then
			return "cinecam"
		end
		-- Apex and Contact Sheet stay in the tree for later updates.
		if entry.key == "ui_layout" and (v == "apex" or v == "contact_sheet") then
			return "sidepanel"
		end
		if type(v) == "string" and table.find(entry.options, v) ~= nil then
			return v
		end
	elseif kind == "color" then
		local r, g, b = Config.parse_hex(v)
		if r ~= nil then
			return Config.to_hex(r, g :: number, b :: number)
		end
	elseif kind == "bind" then
		if valid_bind(v) then
			if (entry.key == "override_key" or entry.key == "picture_key") and v.kind ~= "key" then
				return nil
			end
			return copy_bind(v)
		end
	elseif kind == "text" then
		if type(v) == "string" and #v <= 64 then
			return v
		end
	end
	return nil
end

local function default_of(entry): any
	if entry.kind == "bind" then
		return copy_bind(entry.default)
	end
	return entry.default
end

local function same(a, b)
	if type(a) == "table" and type(b) == "table" then
		return a.kind == b.kind and a.code == b.code and a.name == b.name
	end
	if type(a) == "number" and type(b) == "number" then return math.abs(a-b) < 1e-4 end
	return a == b
end

local function earlier_default(entry, value)
	if value == nil or not entry.was then return false end
	for _, old in entry.was do
		if same(value, old) then return true end
	end
	return false
end

-- Migrate untouched legacy defaults, but respect explicit Studio choices that
-- happen to equal one (including Hotkey, arrows On and 62 degrees).
local function from_save(entry, v: any, explicit: any): any
	local clean = sanitize(entry, v, true)
	if earlier_default(entry, clean) and not same(clean, explicit) then return default_of(entry) end
	return clean
end

local function choices()
	local ok, data = pcall(vise.storage.get, "studio_choices")
	if not ok then return nil end
	return if type(data) == "table" then data else {}
end

function Config.stage_choices(writes)
	local saved, updated
	for key, value in writes do
		local entry = by_key[key]
		if not entry or not earlier_default(entry, value) then continue end
		saved = saved or choices()
		if not saved then return false end
		if not same(saved[key], value) then
			updated = updated or table.clone(saved)
			updated[key] = value
		end
	end
	if updated then writes.studio_choices = updated end
	return true
end

-- The value carried over from the older key a setting replaced (entry.from), or nil.
local function from_older(entry, read: (string) -> any): any
	local from = entry.from
	local old_entry = if from ~= nil then by_key[from.key] else nil
	if old_entry == nil then
		return nil
	end
	local old = sanitize(old_entry, read(from.key), true)
	if type(old) ~= "number" then
		return nil
	end
	return sanitize(entry, from.map(old), true)
end

-- Access ------------------------------------------------------------------------------------

function Config.schema(key: string)
	local entry = by_key[key]
	if key ~= "cam_height" or entry == nil then
		return entry
	end
	local lo, hi = height_limits(true)
	return {
		key = entry.key,
		kind = entry.kind,
		default = entry.default,
		min = lo,
		max = hi,
		was = entry.was,
	}
end

-- Chopper chase Height runs 85 to 115 ft. Other shots keep the 30 ft ceiling.
function Config.set_chopper_height(on: boolean)
	local want = on == true
	if want and not chopper_height then
		local ft = (values.cam_height or CHASE_HEIGHT_MAX) * FT_PER_M
		-- Old Chopper chase saves stored the 30 ft seed. That seed meant 100 ft live.
		if ft <= 40.0 then
			values.cam_height = math.clamp(CHOPPER_HEIGHT_DEFAULT * FT_PER_M + (ft - 30.0), 85.0, 115.0) / FT_PER_M
		end
	end
	chopper_height = want
	local lo, hi = height_limits(true)
	if type(values.cam_height) == "number" then
		values.cam_height = math.clamp(values.cam_height, lo, hi)
	end
end

function Config.chopper_height_default(): number
	return CHOPPER_HEIGHT_DEFAULT
end

-- The clean value `v` would be stored as for `key`, or nil when it cannot be used.
function Config.validate(key: string, v: any): any
	local entry = by_key[key]
	if entry == nil then
		return nil
	end
	return sanitize(entry, v, true)
end

function Config.get(key: string): any
	return values[key]
end

-- A switch and its style share one selector. Keep the old saved keys so
-- existing profiles and camera drafts retain both the switch and last style.
function Config.enum_value(key, read)
	local switch = by_key[key].enabled_by
	return if switch and not read(switch) then "off" else read(key)
end

function Config.cycle_enum(key, dir, read, write)
	local entry = by_key[key]
	local options, switch = entry.options, entry.enabled_by
	local index = table.find(options, Config.enum_value(key, read)) or 0
	-- A linked switch adds Off at index zero. Ordinary enums start at one.
	local first = if switch then 0 else 1
	local nextIndex = (index - first + dir) % (#options + 1 - first) + first
	if switch then write(switch, nextIndex ~= 0) end
	if nextIndex ~= 0 then write(key, options[nextIndex]) end
end

local function mark_dirty(key: string)
	if not dirty[key] then
		dirty[key] = true
		dirty_count += 1
	end
	quiet = 0
end

-- MKB keeps Auto-center Off. Mouse look stays until the mouse has been still, and game auto-center Off never returns.
-- Leaving MKB puts Auto-center back on Console. A Controller player can still pick Off.
local function sync_input_mode(restore_controller: boolean)
	local want = nil
	if values.cam_input == "mkb" then
		want = "off"
	elseif restore_controller then
		want = "console"
	end
	if want ~= nil and values.cam_autocenter ~= want then
		values.cam_autocenter = want
		mark_dirty("cam_autocenter")
	end
end

-- Sets a value (clamped / validated). Returns true when the stored value changed.
function Config.set(key: string, v: any): boolean
	local entry = by_key[key]
	if entry == nil then
		return false
	end
	local clean = sanitize(entry, v, false)
	if clean == nil then
		return false
	end
	local old = values[key]
	if entry.kind == "bind" then
		if old ~= nil and old.kind == clean.kind and old.code == clean.code and old.name == clean.name then
			return false
		end
	elseif old == clean then
		return false
	end
	values[key] = clean
	if key ~= "picture_compare" then mark_dirty(key) end
	if key == "cam_input" then
		sync_input_mode(true)
	elseif key == "cam_autocenter" then
		sync_input_mode(false)
	end
	return true
end

-- Read-only view used by the other modules every tick.
Config.values = values

function Config.load()
	local explicit = choices() or {}
	for _, entry in SCHEMA do
		local stored = nil
		local ok, v = pcall(vise.storage.get, entry.key)
		if ok then
			stored = from_save(entry, v, explicit[entry.key])
		end
		if stored == nil then
			stored = from_older(entry, function(key)
				local got, old = pcall(vise.storage.get, key)
				return if got then old else nil
			end)
		end
		values[entry.key] = if stored ~= nil and entry.key ~= "picture_compare" then stored else default_of(entry)
	end
	-- An older save that forced one burnout shot keeps that shot on every family.
	local ok_zoom, old_zoom = pcall(vise.storage.get, "burnout_zoom")
	if ok_zoom and (old_zoom == "close" or old_zoom == "mid" or old_zoom == "far") then
		local function missing(key: string): boolean
			local got, v = pcall(vise.storage.get, key)
			return not got or v == nil
		end
		if missing("burnout_zoom_close") then
			values.burnout_zoom_close = old_zoom
		end
		if missing("burnout_zoom_mid") then
			values.burnout_zoom_mid = old_zoom
		end
		if missing("burnout_zoom_far") then
			values.burnout_zoom_far = old_zoom
		end
	end
	sync_input_mode(false)
end

function Config.reset(key: string)
	local entry = by_key[key]
	if entry ~= nil then
		Config.set(key, default_of(entry))
	end
end

function Config.reset_all()
	for _, entry in SCHEMA do
		if entry.key ~= "ui_lang" then
			Config.set(entry.key, default_of(entry))
		end
	end
end

-- A copy of every setting (for the saved snapshot).
function Config.snapshot(): { [string]: any }
	local out = {}
	for _, entry in SCHEMA do
		if not NOT_IN_SNAPSHOT[entry.key] then
			local v = values[entry.key]
			out[entry.key] = if entry.kind == "bind" then copy_bind(v) else v
		end
	end
	return out
end

-- Resolve before publishing either library. Older profiles can omit fields.
function Config.resolve_snapshot(snap: any, studio: boolean?)
	local result = {}
	if type(snap) ~= "table" then
		return result
	end
	for _, entry in SCHEMA do
		if not NOT_IN_SNAPSHOT[entry.key] then
			local clean = nil
			if snap[entry.key] ~= nil then
				clean = if studio then sanitize(entry, snap[entry.key], true) else from_save(entry, snap[entry.key], nil)
			else
				clean = from_older(entry, function(key)
					return snap[key]
				end)
			end
			if clean ~= nil then
				result[entry.key] = clean
			end
		end
	end
	local old_zoom = snap.burnout_zoom
	if (old_zoom == "close" or old_zoom == "mid" or old_zoom == "far")
		and snap.burnout_zoom_close == nil and snap.burnout_zoom_mid == nil and snap.burnout_zoom_far == nil then
		result.burnout_zoom_close = old_zoom
		result.burnout_zoom_mid = old_zoom
		result.burnout_zoom_far = old_zoom
	end
	return result
end

function Config.apply_snapshot(snap: any, studio: boolean?): number
	local result = Config.resolve_snapshot(snap, studio)
	local n = 0
	for _, entry in SCHEMA do
		if result[entry.key] ~= nil then
			Config.set(entry.key, result[entry.key])
			n += 1
		end
	end
	sync_input_mode(false)
	return n
end

-- Writes changed keys once they have been quiet for SAVE_DELAY seconds (sliders held down
-- would otherwise rewrite the file every tick).
function Config.flush(dt: number, force: boolean?)
	if dirty_count == 0 then
		return
	end
	quiet += dt
	if not force and quiet < SAVE_DELAY then
		return
	end
	quiet = 0
	local pending = {}
	for key in dirty do pending[key] = values[key] end
	if not Config.stage_choices(pending) then return end
	if pending.studio_choices then
		local ok, result = pcall(vise.storage.set, "studio_choices", pending.studio_choices)
		if not ok or result == false then return end
	end
	for key in dirty do
		local ok, result = pcall(vise.storage.set, key, values[key])
		if ok and result ~= false then
			dirty[key] = nil
			dirty_count -= 1
		end
	end
end

-- Number formatting and stepping (shared by the overlay menu and the VISE Menu pages) ------

-- Distances are stored in metres and shown in the chosen units.
local STEPS = {
	cam_distance = { distance = true, metric = 0.5, imperial = 1, fmt_m = "%.1f m" },
	-- Height and Side step half a foot. Smaller steps do not show in the game.
	cam_height = { distance = true, metric = 0.15, imperial = 0.5, fine = true },
	cam_side = { distance = true, metric = 0.15, imperial = 0.5, fine = true, signed = true },
	show_distance = { distance = true, metric = 5, imperial = 10 },
	fade_distance = { distance = true, metric = 1, imperial = 5 },
	hide_distance = { distance = true, metric = 1, imperial = 5, zero_off = true },
	cam_pitch = { step = 1, fmt = "%.0f deg" },
	cam_fov = { step = 1, fmt = "%.0f deg" },
	drone_fov_min = { step = 1, fmt = "%.0f deg" },
	drone_fov_max = { step = 1, fmt = "%.0f deg" },
	cam_smoothing = { step = 0.5, fmt = "%.1f" },
	corner_strength = { step = 0.05, percent = true, zero_off = true },
	arrow_count = { step = 1, fmt = "%d" },
	chevron_count = { step = 1, fmt = "%d" },
	chevron_size = { step = 0.05, fmt = "%.2fx" },
	arrow_opacity = { step = 0.05, percent = true },
	road_opacity = { step = 0.05, percent = true },
	glow = { step = 0.1, fmt = "%.1f" },
	blend_seconds = { step = 0.05, fmt = "%.2f s" },
	return_delay = { step = 0.1, fmt = "%.1f s" },
	drunk_intensity = { step = 0.1, fmt = "%.1fx" },
	drunk_speed = { step = 0.1, fmt = "%.1fx" },
	crash_strength = { step = 0.05, percent = true },
	crash_seconds = { step = 1, fmt = "%d s" },
	fx_strength = { step = 0.1, fmt = "%.1fx" },
	speed_fov = { step = 1, fmt = "+%.0f deg", zero_off = true },
	nos_fov = { step = 1, fmt = "+%.0f deg", zero_off = true },
	drift_freedom = { step = 0.05, percent = true },
	smoke_mix = { step = 0.05, percent = true },
	picture_temp = { step = 100, kelvin = true },
	picture_sat = { step = 0.05, percent = true },
	picture_exposure = { step = 0.1, fmt = "%+.1f EV" },
	picture_contrast = { step = 0.05, percent = true },
	picture_tint = { step = 0.05, percent = true },
	picture_shadows = { step = 0.05, percent = true },
	picture_highlights = { step = 0.05, percent = true },
	picture_hdr = { step = 0.05, percent = true },
}

-- Persist the choice, not its result. Changing language must never rewrite
-- camera settings or turn an automatic choice into a manual override.
function Config.measurement_system(): string
	if values.units == "metric" or values.units == "imperial" then return values.units end
	return if (values.ui_lang or "en") == "en" then "imperial" else "metric"
end

function Config.format_speed(mps: number): string
	if Config.measurement_system() == "imperial" then
		return string.format("%.0f mph", mps * 3600 / 1609.344)
	end
	return string.format("%.0f km/h", mps * 3.6)
end

-- Up to two decimals, without trailing zeros: 3, 3.5, 3.25.
local function fine_number(v: number): string
	local text = string.format("%.2f", math.floor(v * 100 + 0.5) / 100)
	text = string.gsub(text, "0+$", "")
	text = string.gsub(text, "%.$", "")
	if text == "-0" then
		text = "0"
	end
	return text
end

function Config.format_distance(m: number, fmt_m: string?, fine: boolean?): string
	local imperial = Config.measurement_system() == "imperial"
	if imperial and math.abs(m) >= 1609.344 then
		return fine_number(m / 1609.344) .. " mi"
	elseif not imperial and math.abs(m) >= 1000 then
		return fine_number(m / 1000) .. " km"
	end
	if fine then
		if imperial then
			return fine_number(m * FT_PER_M) .. " ft"
		end
		return fine_number(m) .. " m"
	end
	if imperial then
		return string.format("%d ft", math.floor(m * FT_PER_M + 0.5))
	end
	if fmt_m ~= nil then
		return string.format(fmt_m, m)
	end
	return string.format("%d m", math.floor(m + 0.5))
end

-- Display text for a number setting.
function Config.format(key: string, override: number?): string
	local v = if override ~= nil then override else values[key]
	local step = STEPS[key]
	if type(v) ~= "number" or step == nil then
		return tostring(v)
	end
	if step.distance then
		if step.zero_off and v <= 0 then
			return require("cinecam_i18n").t("value.off")
		end
		if step.signed then
			local mag = Config.format_distance(math.abs(v), step.fmt_m, step.fine)
			local edge = if step.fine then 0.001 else 0.02
			if v > edge then
				return require("cinecam_i18n").t("value.side_r", mag)
			elseif v < -edge then
				return require("cinecam_i18n").t("value.side_l", mag)
			end
			return mag
		end
		return Config.format_distance(v, step.fmt_m, step.fine)
	end
	if step.zero_off and v <= 0 then
		return require("cinecam_i18n").t("value.off")
	end
	if step.percent then
		return string.format("%d%%", math.floor(v * 100 + 0.5))
	end
	if step.kelvin then
		local k = math.floor(v + 0.5)
		local I18n = require("cinecam_i18n")
		if k <= 3500 then
			return I18n.t("value.kelvin_warm", k)
		end
		if k == 6500 then
			return I18n.t("value.kelvin_natural", k)
		end
		if k >= 8000 then
			return I18n.t("value.kelvin_cold", k)
		end
		return I18n.t("value.kelvin", k)
	end
	return string.format(step.fmt, v :: number)
end

-- Moves a number setting one step up (dir = 1) or down (dir = -1), snapped to the step grid
-- of the units it is shown in.
function Config.stepped(key: string, v: number, dir: number): number?
	local step = STEPS[key]
	if type(v) ~= "number" or step == nil then
		return nil
	end
	if step.distance then
		if Config.measurement_system() == "imperial" then
			local ft = v * FT_PER_M
			ft = math.floor(ft / step.imperial + 0.5) * step.imperial + dir * step.imperial
			return ft / FT_PER_M
		end
		v = math.floor(v / step.metric + 0.5) * step.metric + dir * step.metric
		return v
	end
	v = math.floor(v / step.step + 0.5) * step.step + dir * step.step
	return v
end

function Config.step(key: string, dir: number): boolean
	local v = Config.stepped(key, values[key], dir)
	return v ~= nil and Config.set(key, v)
end

-- Key bindings ------------------------------------------------------------------------------

local VK_NAMES = {
	[0x01] = "Left Mouse", [0x02] = "Right Mouse", [0x04] = "Middle Mouse",
	[0x05] = "Mouse 4", [0x06] = "Mouse 5", [0x08] = "Backspace", [0x09] = "Tab",
	[0x0D] = "Enter", [0x10] = "Shift", [0x11] = "Ctrl", [0x12] = "Alt", [0x13] = "Pause",
	[0x14] = "Caps Lock", [0x1B] = "Esc", [0x20] = "Space", [0x21] = "Page Up",
	[0x22] = "Page Down", [0x23] = "End", [0x24] = "Home", [0x25] = "Left", [0x26] = "Up",
	[0x27] = "Right", [0x28] = "Down", [0x2D] = "Insert", [0x2E] = "Delete",
	[0x5B] = "Left Win", [0x5C] = "Right Win", [0x5D] = "Menu",
	[0x6A] = "Num *", [0x6B] = "Num +", [0x6D] = "Num -", [0x6E] = "Num .", [0x6F] = "Num /",
	[0x90] = "Num Lock", [0x91] = "Scroll Lock",
	[0xA0] = "Left Shift", [0xA1] = "Right Shift", [0xA2] = "Left Ctrl", [0xA3] = "Right Ctrl",
	[0xA4] = "Left Alt", [0xA5] = "Right Alt",
	[0xBA] = ";", [0xBB] = "=", [0xBC] = ",", [0xBD] = "-", [0xBE] = ".", [0xBF] = "/",
	[0xC0] = "`", [0xDB] = "[", [0xDC] = "\\", [0xDD] = "]", [0xDE] = "'",
}

function Config.bind_label(bind: Bind?): string
	if bind == nil then
		return "None"
	end
	if bind.kind == "pad" then
		return "Pad " .. tostring(bind.name)
	end
	local code = bind.code or 0
	local name = VK_NAMES[code]
	if name ~= nil then
		return name
	end
	if (code >= 0x30 and code <= 0x39) or (code >= 0x41 and code <= 0x5A) then
		return string.char(code)
	end
	if code >= 0x60 and code <= 0x69 then
		return "Num " .. tostring(code - 0x60)
	end
	if code >= 0x70 and code <= 0x87 then
		return "F" .. tostring(code - 0x6F)
	end
	return string.format("Key 0x%02X", code)
end

function Config.bind_down(bind: Bind?): boolean
	if bind == nil then
		return false
	end
	if bind.kind == "pad" then
		return vise.input.pad_is_down(bind.name :: string)
	end
	return vise.input.is_key_down(bind.code :: number)
end

function Config.bind_pressed(bind: Bind?): boolean
	if bind == nil then
		return false
	end
	if bind.kind == "pad" then
		return vise.input.pad_just_pressed(bind.name :: string)
	end
	return vise.input.just_pressed(bind.code :: number)
end

return Config
