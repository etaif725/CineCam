--!nonstrict
-- Layer compositor for the driving HUD.
-- Overlay and game sprites use the same Parts atlases, placements and needle frames.

local Art = require("cinecam_hud_parts")
local Presets = require("cinecam_hud_presets")
local Config = require("cinecam_config")
local Hud = require("cinecam_hud")

local Instruments = {}
local pictures = {}
local nextAttempt, warned = 0, false
local KEEP_SECONDS = 2 -- a class change can swap kits between frames
local announced
Instruments.sprites = 0
Instruments.previewSprites = 0

local SPRITE = "0x9F47B86CD5A28148"
local DRAW_ORDER = "0xE374C7EB303387C6" -- 0-2 draw under the game's HUD, 3-5 over it
local UNDER_GAME_UI, DEFAULT_ORDER = 1, 4
local SIG = "u64,u32,f32,f32,f32,f32,f32,i32,i32,i32,i32,f32,f32,f32,f32->"
-- Height over width of the whole cluster. The preview keeps the same shape.
local ASPECT = 0.446
local GAUGES = { "fuel", "nos", "rpm", "speed" }
local PLATE = { ticks = true, numbers = true, unit = true, redline = true }
local BLACK, WHITE = "#000000", "#FFFFFF"

local function drop(pic)
	if pic.key and vise.gameui and vise.gameui.picture_release then
		pcall(vise.gameui.picture_release, pic.key)
	end
	table.clear(pic)
end

function Instruments.release()
	for _, pic in pictures do drop(pic) end
	table.clear(pictures)
	nextAttempt = 0
end

-- The road and the preview pass different clocks, so art keeps its own.
local function seconds()
	return if vise.time and vise.time.clock then vise.time.clock() else 0
end

local function load(path, now)
	local pic = pictures[path]
	if pic and pic.key then return pic end
	if now and now < nextAttempt then return nil end
	if not vise.gameui or not vise.gameui.picture_load then return nil end
	local name = "cinecam_hud_" .. path:match("([^/]+)%.png$")
	local ok, key = pcall(vise.gameui.picture_load, path, name)
	if not ok or type(key) ~= "string" then
		if not warned then
			vise.log("cinecam: vehicle HUD picture unavailable")
			warned = true
		end
		nextAttempt = (now or 0) + 2
		return nil
	end
	pic = { key = key, hash = vise.joaat(name), path = path }
	pictures[path] = pic
	return pic
end

local parsed = {}
local function hex(text)
	text = text or WHITE
	local c = parsed[text]
	if not c then
		local r, g, b = Config.parse_hex(text)
		c = { (r or 255) / 255, (g or 255) / 255, (b or 255) / 255 }
		parsed[text] = c
	end
	return c[1], c[2], c[3]
end

-- The stored size closest to the drawn one. Neither path has mipmaps.
local function pick(sizes, size)
	local best = sizes[1]
	for _, rec in sizes do
		if rec.side * 1.12 >= size then best = rec end
	end
	return best
end

local function use(kit, rel)
	local kitUses = Art.uses[kit]
	return kitUses and kitUses[rel] or nil
end

local function blit(ctx, sizes, cx, cy, size, color, opacity)
	opacity *= ctx.fade
	if not sizes or size <= 0 or opacity <= 0 then return end
	local art = pick(sizes, size)
	local x = cx - size / 2 + art.box[1] * size
	local y = cy - size / 2 + art.box[2] * size
	local w, h = art.box[3] * size, art.box[4] * size
	local r, g, b = hex(color)
	Instruments.sprites += 1
	if ctx.ui then
		if not Hud.image_crop(art.path, x, y, w, h, art.uv[1], art.uv[2], art.uv[3], art.uv[4], { r, g, b }, opacity) then
			error("overlay image unavailable: " .. art.path)
		end
		return
	end
	local pic = load(art.path, seconds())
	if not pic then return end
	vise.native.call(SPRITE, SIG, pic.key, pic.hash, (x + w / 2) / ctx.vw, (y + h / 2) / ctx.vh,
		w / ctx.vw, h / ctx.vh, 0,
		math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5), math.floor(opacity * 255 + 0.5),
		art.uv[1], art.uv[2], art.uv[3], art.uv[4])
end

-- One layer of one gauge, with that gauge's own overrides applied.
local function style(values, gauge, layer)
	return {
		on = Presets.layer_value(values, gauge, layer, "on") ~= false,
		kit = if PLATE[layer] then values["scale.part"] or values.kit
			else Presets.layer_value(values, gauge, layer, "part") or values.kit,
		color = Presets.layer_value(values, gauge, layer, "color") or WHITE,
		opacity = Presets.layer_value(values, gauge, layer, "opacity") or 1,
	}
end

local function folder(kit, gauge, unit)
	local spec = Art.kits[kit]
	if gauge == "speed" then
		if unit == "kmh" then return "Speed-KMH" end
		if unit == "kts" and use(kit, "Speed-KTS/Ticks.png") then return "Speed-KTS" end
		return "Speed-MPH"
	end
	if gauge == "rpm" then return spec.rpm_folder or "RPM" end
	if gauge == "fuel" then return spec.fuel_folder or "Fuel" end
	return "NOS"
end

-- Knots need a printed knots scale. Other kits read a boat in mph.
function Instruments.has_knots(values)
	return use(values["scale.part"] or values.kit, "Speed-KTS/Ticks.png") ~= nil
end

function Instruments.ratio(values, gauge, reading, unit)
	local spec = Art.kits[values["scale.part"] or values.kit]
	if not spec or reading == nil then return nil end
	if gauge == "speed" then return math.clamp(reading / (spec.speed[unit] or spec.speed.mph), 0, 1) end
	if gauge == "rpm" then
		local max = spec.rpm.max
		-- The scooter shows power, which has no RPM scale of its own.
		return math.clamp(reading / ((if max <= 1 then 8 else max) * 1000), 0, 1)
	end
	return math.clamp(reading, 0, 1)
end

-- The number a readout shows. Speed is already in the driver's units.
local function readout(name, spec, reading, ratio, panel)
	if name == "speed" then return math.min(999, math.floor(reading + 0.5)) end
	if name == "rpm" and spec.rpm.max > 1 then
		local rpm = ratio * spec.rpm.max
		return if panel then math.floor(rpm * 20 + 0.5) * 50 else math.floor(rpm + 0.5)
	end
	return math.floor(ratio * 100 + 0.5)
end

local function digits(ctx, values, name, plate, spec, number, cx, cy, size)
	local look = style(values, name, "digits")
	if not look.on then return end
	local text = tostring(number)
	local cells = spec.readout
	if cells then
		blit(ctx, use(plate.kit, plate.folder .. "/Readout-blank.png"), cx, cy, size, look.color, look.opacity * 0.09)
		-- Fill the printed cells from the right.
		for i = 1, #text do
			local x = cx + (cells.x - 0.5 - cells.pitch * (#text - i)) * size
			blit(ctx, use(look.kit, "Digits/" .. string.sub(text, i, i) .. ".png"), x, cy + (cells.y - 0.5) * size,
				cells.size * size, look.color, look.opacity)
		end
		return
	end
	-- Round dials: Street-Tuner has a printed panel, the rest use the open arc.
	local panel = use(plate.kit, plate.folder .. "/LCD.png")
	if panel then blit(ctx, panel, cx, cy, size, "#0B0F16", look.opacity) end
	local ds = (if panel then 0.10 else 0.15) * size
	local pitch = ds * (if panel then 0.62 else 0.56)
	local y = cy + (if panel then 0.252 else 0.255) * size
	for i = 1, #text do
		blit(ctx, use(look.kit, "Digits/" .. string.sub(text, i, i) .. ".png"), cx + (i - (#text + 1) / 2) * pitch, y,
			ds, look.color, look.opacity)
	end
end

-- A finished image stands in for its layers only while they are all as printed.
local function as_printed(values, name, kit, layer, color, opacity)
	local look = style(values, name, layer)
	return look.on and look.kit == kit and look.color == color and look.opacity == opacity
end

local function finished_dial(values, name, plate)
	local kit = plate.kit
	local ink = Art.inks[kit]
	return ink and as_printed(values, name, kit, "backing", WHITE, 1) and as_printed(values, name, kit, "face", WHITE, 1)
		and as_printed(values, name, kit, "ticks", ink.ink, if Art.kits[kit].shape == "round" then 1 else 0.14)
		and as_printed(values, name, kit, "numbers", ink.ink, 1) and as_printed(values, name, kit, "unit", ink.unit, 1)
		and as_printed(values, name, kit, "redline", ink.redline, 1) and use(kit, "Baked/" .. plate.folder .. ".png") or nil
end

local function finished_top(values, name, kit, cover)
	local glass = style(values, name, "cover")
	if cover ~= "Glass-Clear" or not glass.on or glass.color ~= WHITE or glass.opacity ~= 1
		or style(values, name, "smudges").on or style(values, name, "wear").on
		or style(values, name, "backing").kit ~= kit
		or not Art.kits[kit].segments and not as_printed(values, name, kit, "hub", WHITE, 1)
		or not as_printed(values, name, kit, "bezel", WHITE, 1) then return nil end
	return use(kit, "Baked/Top.png")
end

local function gauge(ctx, values, name, reading, state, cx, cy, size)
	local spec = Art.kits[values["scale.part"] or values.kit]
	local function paint(layer, rel, kit, strength)
		local look = style(values, name, layer)
		if look.on then
			blit(ctx, use(kit or look.kit, rel), cx, cy, size, look.color, look.opacity * (strength or 1))
		end
	end
	local plate = { kit = values["scale.part"] or values.kit }
	plate.folder = folder(plate.kit, name, state.unit)
	local ratio = if name == "speed" then Instruments.ratio(values, "speed", reading, state.unit) else reading
	local dial = finished_dial(values, name, plate)
	if dial then
		blit(ctx, dial, cx, cy, size, WHITE, 1)
	else
		paint("backing", "01-Backing.png")
		paint("face", "02-Face.png")
		paint("ticks", plate.folder .. "/Ticks.png")
		paint("numbers", plate.folder .. "/Numbers.png")
		paint("unit", plate.folder .. "/Unit.png")
		paint("redline", plate.folder .. "/Redline.png")
	end
	local revs = state.ratios.rpm
	if name ~= "fuel" and name ~= "nos" and revs then
		paint("redline", plate.folder .. "/Shift-lights.png", nil, if revs >= 0.86 then 1 else 0.14)
	end
	if spec.segments or name == "speed" or name == "rpm" and use(plate.kit, plate.folder .. "/LCD.png") then
		digits(ctx, values, name, plate, spec, readout(name, spec, reading, ratio, not spec.segments), cx, cy, size)
	end
	local cover = Presets.layer_value(values, name, "cover", "part") or "Glass-Clear"
	local top = finished_top(values, name, plate.kit, cover)
	local needle = style(values, name, "needle")
	if spec.segments then
		local lit = math.floor(ratio * spec.segments + 0.5)
		if needle.on and lit > 0 then
			blit(ctx, Art.fills[plate.kit][lit], cx, cy, size, needle.color, needle.opacity)
		end
	else
		local scale = spec[name]
		local index = math.floor((scale.start + scale.sweep * ratio) / 2 + 0.5) % 180 + 1
		local frames = Art.needles[needle.kit] or Art.needles[plate.kit]
		if needle.on then
			local drop = size * 0.008
			blit(ctx, frames[index], cx + drop, cy + drop * 1.6, size, BLACK, needle.opacity * 0.45)
			blit(ctx, frames[index], cx, cy, size, needle.color, needle.opacity)
		end
		if not top then paint("hub", "Pointers/Hub.png") end
	end
	if top then
		blit(ctx, top, cx, cy, size, WHITE, 1)
		return
	end
	paint("cover", "Covers/" .. cover .. ".png", style(values, name, "backing").kit)
	paint("smudges", "Covers/Smudges.png")
	paint("wear", "Covers/Wear.png")
	paint("bezel", "03-Bezel.png")
end

-- A soft edge under each housing so it sits on the picture.
local function shadow(ctx, values, name, cx, cy, size)
	local look = style(values, name, "backing")
	if not look.on then return end
	blit(ctx, use(look.kit, "Baked/Shadow.png"), cx, cy, size * Art.spans.shadow, WHITE, look.opacity)
end

-- Turn signals in the kit's capsule, then warning lamps and gear in sockets.
-- The strip itself is one finished image, so only lit lamps cost a sprite.
local function lamps(ctx, values, state, box)
	local look = style(values, "lamps", "lamps")
	if values["lamps.on"] == false or not look.on then return end
	local h = (values["lamps.size"] or 0.14) * box.h
	local cy = box.y + (values["lamps.y"] or 0.5) * box.h
	local function art(name) return use(look.kit, name) end
	local bar = h / 0.346
	local step = h * 1.13
	local width = bar * 0.977 + step * 5
	local x = box.x + (values["lamps.x"] or 0.5) * box.w - width / 2 + bar * 0.977 / 2
	local tinted = look.color ~= WHITE
	blit(ctx, art("Baked/Rail.png"), x - bar * 0.977 / 2 + width / 2, cy, width * Art.spans.rail, WHITE, look.opacity)
	for _, side in { { "Left", state.leftOn, -0.324, "#2FE36B" }, { "Hazard", state.hazardOn, 0, "#FF4336" }, { "Right", state.rightOn, 0.324, "#2FE36B" } } do
		local lit = side[2] == true
		local color = if tinted then look.color else side[4]
		if lit then
			blit(ctx, art("Lamps/" .. side[1] .. "-Glow.png"), x + side[3] * bar, cy, h * 1.5, WHITE, look.opacity * 0.8)
			blit(ctx, art("Lamps/Bar-" .. side[1] .. ".png"), x, cy, bar, color, look.opacity)
		end
	end
	x += bar * 0.977 / 2 + step * 0.55
	local electric = Art.kits[look.kit].fuel_folder == "Battery"
	for _, lamp in {
		{ if electric then "Battery" else "Fuel", state.lowFuel }, { "NOS", state.nosOn },
		{ "Oil", state.warning ~= nil }, { "Engine", state.warning == "red" }, { "gear" },
	} do
		if lamp[1] == "gear" then
			if state.gear then
				blit(ctx, art("Labels/" .. state.gear .. ".png"), x + h * 0.02, cy + h * 0.03, h * 2.9, look.color, look.opacity)
			end
		elseif lamp[2] == true then
			blit(ctx, art("Lamps/" .. lamp[1] .. "-Glow.png"), x, cy, h * 1.5, WHITE, look.opacity * 0.8)
			blit(ctx, art("Lamps/" .. lamp[1] .. "-On.png"), x, cy, h * 1.02, look.color, look.opacity)
		end
		x += step
	end
end

-- Every atlas the design can touch, so nothing goes missing mid-frame.
local kitPaths = {}
local function paths_of(kit)
	local paths = kitPaths[kit]
	if paths then return paths end
	paths = {}
	local function add(sizes)
		for _, rec in sizes do paths[rec.path] = true end
	end
	for _, sizes in Art.uses[kit] do add(sizes) end
	for _, sizes in Art.needles[kit] or Art.fills[kit] do add(sizes) end
	kitPaths[kit] = paths
	return paths
end

local function needed(values)
	local paths, kits = {}, { [values.kit] = true }
	for key, value in values do
		if string.sub(key, -5) == ".part" and Art.kits[value] then kits[value] = true end
	end
	for kit in kits do
		for path in paths_of(kit) do paths[path] = true end
	end
	return paths
end

local function prepare(values, ui)
	if ui then return true end
	local keep, now = needed(values), seconds()
	for path, pic in pictures do
		if keep[path] then pic.used = now
		elseif now - (pic.used or now) > KEEP_SECONDS then
			drop(pic)
			pictures[path] = nil
		end
	end
	for path in keep do
		local pic = load(path, now)
		if not pic then return false end
		pic.used = now
	end
	return true
end

local function cluster(values, state, box, ui)
	Instruments.sprites = 0
	if not prepare(values, ui) then
		return 0, if vise.gameui and vise.gameui.picture_load then "picture_load" else "no_renderer"
	end
	local ctx = { ui = ui, vw = state.vw, vh = state.vh, time = state.time or 0, fade = 1 }
	local fade = state.fade or 1
	local shown = {}
	for _, name in GAUGES do
		local reading = if name == "speed" then state.speed or 0 else state.ratios[name]
		-- A vehicle without this reading has no dial for it.
		if values[name .. ".on"] ~= false and reading ~= nil and not (state.hidden and state.hidden[name]) then
			table.insert(shown, {
				name = name, reading = reading,
				x = box.x + (values[name .. ".x"] or 0.5) * box.w,
				y = box.y + (values[name .. ".y"] or 0.5) * box.h,
				size = (values[name .. ".size"] or 0.4) * box.h,
			})
		end
	end
	local function focus(name)
		ctx.fade = fade * (if state.focus and state.focus ~= name then 0.35 else 1)
	end
	for _, item in shown do
		focus(item.name)
		shadow(ctx, values, item.name, item.x, item.y, item.size)
	end
	focus("lamps")
	lamps(ctx, values, state, box)
	for _, item in shown do
		focus(item.name)
		gauge(ctx, values, item.name, item.reading, state, item.x, item.y, item.size)
	end
	return Instruments.sprites
end

function Instruments.draw(values, state, w, h, ui)
	if w <= 0 or h <= 0 then return 0, "no_viewport" end
	state.vw, state.vh = w, h
	state.ratios = state.ratios or {}
	local scale = math.min(w / 1600, math.max(h / 1080, 0.75))
	local width = math.min((state.width or 500) * scale, w * 0.6)
	local height = width * ASPECT
	-- Regular leaves the gap below. Low sits in the corner.
	local margin = (if state.low then 16 else 28) * scale
	local bottom = if state.low then h - margin else h * 0.845
	local box = { x = w - margin - width, y = bottom - height, w = width, h = height }
	local reason
	if ui then
		cluster(values, state, box, ui)
	else
		-- The order is shared by every script, so put it back even after an error.
		pcall(vise.native.call, DRAW_ORDER, "i32->", UNDER_GAME_UI)
		local ok, err, failure = pcall(cluster, values, state, box)
		pcall(vise.native.call, DRAW_ORDER, "i32->", DEFAULT_ORDER)
		if not ok then error(err, 0) end
		reason = failure
	end
	local renderer = if ui then "overlay" else "game sprites"
	if announced ~= renderer then
		vise.log("cinecam: HUD studio " .. renderer .. " (" .. tostring(values.kit) .. ", " .. Instruments.sprites .. " sprites)")
		announced = renderer
	end
	return Instruments.sprites, reason
end

function Instruments.preview(values, state, box, ui)
	state.vw, state.vh = state.vw or box.vw, state.vh or box.vh
	local ratios = state.ratios or {}
	state.ratios = ratios
	-- A slow pull through the range, so every moving layer shows itself.
	local t = if state.still then nil else state.time or 0
	local wave = if t then 0.5 - 0.5 * math.cos(t * 0.8) else 0.42
	local spec = Art.kits[values["scale.part"] or values.kit]
	state.unit = state.unit or "mph"
	state.speed = state.speed or wave * 0.9 * (spec.speed[state.unit] or spec.speed.mph)
	ratios.rpm = ratios.rpm or 0.12 + 0.82 * (if t then (wave * 2.6) % 1 else wave)
	ratios.fuel = ratios.fuel or 0.64
	ratios.nos = ratios.nos or (if t then 1 - 0.8 * wave else 0.7)
	state.gear = state.gear or "D"
	if t and state.leftOn == nil then
		state.leftOn = t % 9.6 < 4 and t % 0.8 < 0.4
		state.nosOn = wave > 0.8
	end
	-- Same proportions as the road, fitted to the panel.
	local width = math.min(box.w, box.h / ASPECT)
	local height = width * ASPECT
	cluster(values, state, { x = box.x + (box.w - width) / 2, y = box.y + (box.h - height) / 2, w = width, h = height }, ui)
	Instruments.previewSprites = Instruments.sprites
	return Instruments.sprites
end

-- One gauge on its own, large enough to judge a layer. Call it after preview
-- so both show the same reading.
function Instruments.closeup(values, state, name, box, ui)
	Instruments.sprites = 0
	local ctx = { ui = ui, vw = state.vw, vh = state.vh, time = state.time or 0, fade = state.fade or 1 }
	if name == "lamps" then
		local h = math.min(box.h, box.w / 8.8)
		local rail = setmetatable({ ["lamps.size"] = h / box.h, ["lamps.x"] = 0.5, ["lamps.y"] = 0.5 }, { __index = values })
		lamps(ctx, rail, state, box)
	else
		local size = math.min(box.w, box.h) / 1.055
		local x, y = box.x + box.w / 2, box.y + box.h / 2
		shadow(ctx, values, name, x, y, size)
		gauge(ctx, values, name, if name == "speed" then state.speed else state.ratios[name], state, x, y, size)
	end
	return Instruments.sprites
end

return Instruments
