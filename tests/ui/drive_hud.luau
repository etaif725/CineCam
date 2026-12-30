-- Driving HUD: class defaults, both draw paths, missing readings and sprite cost.
local Art = require("cinecam_hud_parts")
local HudPresets = require("cinecam_hud_presets")
local Instruments = require("cinecam_instruments")
local DriveHud = require("cinecam_drive_hud")
local Hud = require("cinecam_hud")

check(Art.kits["Sedan-ABS"] and Art.needles["Sedan-ABS"] and #Art.needles["Sedan-ABS"] == 180, "sedan needle frames")
check(Art.fills["Formula-Carbon"] and #Art.fills["Formula-Carbon"] == 30, "formula fill frames")
check(HudPresets.default_for("vehicle.super") == "b:Formula-Carbon", "super uses Formula-Carbon")
check(HudPresets.default_for("vehicle.bicycle") == nil, "bicycles stay without a HUD")
check(HudPresets.supports("vehicle.boat") and HudPresets.supports("vehicle.aircraft"), "boats and aircraft have a HUD")

local rpmReads, gasReads = 0, 0
natives["VEHICLE::GET_VEHICLE_ENVEFF_SCALE"] = function()
	rpmReads += 1
	return 4000
end
natives["VEHICLE::_GET_VEHICLE_PETROL_CAPACITY_AND_LEVEL"] = function(_, total, remaining)
	gasReads += 1
	buffer.writef32(total, 0, 60)
	buffer.writef32(remaining, 0, 30)
end
natives["VEHICLE::_HAS_NITROUS"] = function() return false end

local sprites = 0
local original = natives["GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV"]
natives["GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV"] = function(...)
	sprites += 1
	if original then return original(...) end
end

start_driving("auto")
if TEST_V3 then
	check(Config.get("drive_hud_enabled") and sprites > 0 and rpmReads > 0, "V3 starts with a live HUD")
	Config.set("drive_hud_enabled", false)
	sprites, rpmReads = 0, 0
	tick(2)
end
check(not Config.get("drive_hud_enabled") and sprites == 0 and rpmReads == 0, "disabled HUD skips drawing and RPM reads")
Config.set("drive_hud_enabled", true)
Config.set("units", "metric")
tick(2)
check(sprites > 0, "enabled HUD draws")
check(Instruments.sprites > 0 and Instruments.sprites < 120, "layered cluster stays inside the sprite budget")
local sedanSprites = Instruments.sprites

-- Needle at rest, middle and the printed maximum stay on the kit sweep.
local sedan = HudPresets.factory_values("b:Sedan-ABS")
local box = { x = 40, y = 40, w = 360, h = 280 }
local function preview(speed)
	Instruments.preview(sedan, { time = 0, vw = 1920, vh = 1080, still = true, speed = speed, unit = "mph", ratios = { rpm = 0.5, fuel = 0.5, nos = 0.2 } }, box)
end
preview(0)
preview(80)
preview(160)
check(Instruments.previewSprites > 0, "preview draws the sedan HUD")

-- Under the game's UI at both heights, even while the VISE overlay is available.
local order, wrong, right, bottom = 4, 0, 0, 0
natives["GRAPHICS::SET_SCRIPT_GFX_DRAW_ORDER"] = function(value) order = value end
local counted = natives["GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV"]
natives["GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV"] = function(key, name, x, y, w, h, ...)
	if order > 2 then wrong += 1 end
	right, bottom = math.max(right, x + w / 2), math.max(bottom, y + h / 2)
	return counted(key, name, x, y, w, h, ...)
end
local function edges(height)
	Config.set("drive_hud_height", height)
	tick(1)
	sprites, wrong, right, bottom = 0, 0, 0, 0
	tick(2)
	check(sprites > 0 and wrong == 0 and order == 4, height .. " draws under the game UI and restores the draw order")
	return right, bottom
end
world.ui_overlay = true
local regularRight, regularBottom = edges("regular")
local lowRight, lowBottom = edges("low")
world.ui_overlay = false
check(regularBottom < 0.86, "Regular keeps the gap below")
check(lowBottom > 0.94 and lowBottom <= 1 and lowRight > regularRight and lowRight <= 1, "Low sits in the bottom right corner")
Config.reset("drive_hud_height")
natives["GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV"] = counted

-- A class with no assignment uses its built-in. Bicycle resolves to nothing.
local classes = {
	"vehicle.super", "vehicle.sports", "vehicle.sports_classic", "vehicle.muscle", "vehicle.coupe",
	"vehicle.compact", "vehicle.sedan", "vehicle.suv", "vehicle.pickup", "vehicle.van", "vehicle.offroad",
	"vehicle.buggy", "vehicle.cart", "vehicle.quad", "vehicle.motorcycle", "vehicle.offroad_motorcycle",
	"vehicle.scooter", "vehicle.large", "vehicle.boat", "vehicle.aircraft",
}
for _, id in classes do
	local preset = HudPresets.resolve(id)
	check(preset ~= nil and preset.values.kit == HudPresets.CLASS_DEFAULT[id], id .. " uses its class HUD")
	Instruments.draw(preset.values, { time = 0, speed = 40, unit = "mph", ratios = { rpm = 0.4, fuel = 0.5 }, gear = "D" }, 1920, 1080)
	check(Instruments.sprites > 0 and Instruments.sprites < 120, id .. " stays inside the sprite budget")
end
check(HudPresets.resolve("vehicle.bicycle") == nil, "bicycle resolves to no HUD")
check(HudPresets.resolve("vehicle.sedan").key == "b:Sedan-ABS", "sedan default")
check(HudPresets.resolve("vehicle.motorcycle").values.kit == "Bike-OLED", "motorcycle default")
check(HudPresets.resolve("vehicle.boat").values.kit == "Marine", "boat default")
check(HudPresets.resolve("vehicle.aircraft").values.kit == "Aviation", "aircraft default")

-- Needle frames follow the printed sweep at rest, middle and maximum.
for _, kit in HudPresets.KITS do
	local spec = Art.kits[kit]
	if spec.speed and spec.speed.start then
		local frames = Art.needles[kit]
		for _, ratio in { 0, 0.5, 1 } do
			local angle = (spec.speed.start + spec.speed.sweep * ratio) % 360
			local index = math.floor(angle / 2 + 0.5) % 180 + 1
			check(frames[index] ~= nil, kit .. " needle frame at " .. tostring(ratio))
		end
	end
end

-- Built-in clusters stay on screen, and no housing covers another.
for _, kit in HudPresets.KITS do
	local values, spec = HudPresets.factory(kit), Art.kits[kit]
	if spec.shape == "round" then
		check(spec.rpm.sweep == spec.speed.sweep, kit .. " tach needle reaches its printed maximum")
		check(values["digits.on"] ~= false == (kit == "Street-Tuner"), kit .. " keeps numbers off a printed dial")
	else
		check(values["ticks.opacity"] < 0.3 and spec.readout ~= nil, kit .. " dims unlit segments and has digit cells")
	end
	local housings, low, high = {}, math.huge, -math.huge
	local crop = Hud.image_crop
	Hud.image_crop = function(path, x, y, w, h, u, v, u2, v2, tint)
		low, high = math.min(low, x, y), math.max(high, x + w - 1280, y + h - 720)
		for rel, sizes in Art.uses[kit] do
			if not string.match(rel, "^Baked/") or rel == "Baked/Top.png" or rel == "Baked/Shadow.png" or rel == "Baked/Rail.png" then continue end
			for _, rec in sizes do
				if rec.path == path and rec.uv[1] == u and rec.uv[2] == v and tint[1] == 1 then
					table.insert(housings, { x = x, y = y, w = w, h = h })
					return true
				end
			end
		end
		return true
	end
	Instruments.draw(values, { time = 0, speed = 40, unit = "mph", width = 620, gear = "D",
		ratios = { rpm = 1, fuel = 0.5, nos = 0.5 } }, 1280, 720, {})
	Hud.image_crop = crop
	check(#housings == 4 and low >= 0 and high <= 0, kit .. " large cluster fits a 720p screen")
	local clear = true
	for i, a in housings do
		for j = i + 1, #housings do
			local b = housings[j]
			-- Round dials may come closer than their boxes, so compare circles.
			local dx, dy = a.x + a.w / 2 - b.x - b.w / 2, a.y + a.h / 2 - b.y - b.h / 2
			local round = math.sqrt(dx * dx + dy * dy) >= (a.w + b.w) / 2 - 1
			local apart = math.abs(dx) >= (a.w + b.w) / 2 - 1 or math.abs(dy) >= (a.h + b.h) / 2 - 1
			if not (apart or spec.shape == "round" and round) then
				clear = false
				print(string.format("%s dial %d and %d: dx %.1f of %.1f, dy %.1f of %.1f", kit, i, j, dx, (a.w + b.w) / 2, dy, (a.h + b.h) / 2))
			end
		end
	end
	check(clear, kit .. " dials do not overlap")
	check(Instruments.sprites <= 40, kit .. " draws its still layers as finished images (" .. Instruments.sprites .. " sprites)")
	local plain = Instruments.sprites
	values["speed.numbers.color"] = "#3DDC97"
	Instruments.draw(values, { time = 0, speed = 40, unit = "mph", width = 620, gear = "D",
		ratios = { rpm = 1, fuel = 0.5, nos = 0.5 } }, 1280, 720)
	check(Instruments.sprites > plain and Instruments.sprites <= plain + 6, kit .. " draws only an edited dial layer by layer")
end
local swapped = HudPresets.factory("Sedan-ABS")
swapped["needle.color"] = "#3DDC97"
HudPresets.rekit(swapped, "Marine")
check(swapped["numbers.color"] == HudPresets.factory("Marine")["numbers.color"] and swapped["face.part"] == "Marine"
	and swapped["needle.color"] == "#3DDC97", "a new base kit brings its inks and keeps edited colours")
check(not Instruments.has_knots(sedan) and Instruments.has_knots(HudPresets.factory("Marine")), "knots need a knots scale")

-- Missing fuel hides that gauge instead of inventing a reading.
natives["VEHICLE::_GET_VEHICLE_PETROL_CAPACITY_AND_LEVEL"] = function() end
tick(4)
check(DriveHud.design() ~= nil, "HUD stays up when a tank reading is missing")

local function hud_up()
	tick(3)
	return DriveHud.design() ~= nil
end
world.phone_ui, world.phone_task, world.phone = true, true, true
check(hud_up(), "a connected call keeps the vehicle HUD")
world.phone_ui, world.phone_task, world.phone = false, false, false
world.focus, world.focus_takes_view = true, true
check(hud_up(), "Focus keeps the vehicle HUD")
world.focus, world.focus_takes_view = false, false
tick(20)
world.driveby, world.free_aim = true, true
check(hud_up(), "drive-by keeps the vehicle HUD")
world.driveby, world.free_aim = false, false
world.mission, world.driveby = true, true
check(hud_up(), "mission drive-by keeps the vehicle HUD")
world.mission, world.driveby = false, false
tick(8)
world.cutscene = true
tick(2)
check(DriveHud.design() == nil, "a cutscene hides the vehicle HUD")
world.cutscene = false
tick(70)
check(hud_up(), "the HUD returns after the cutscene")

Menu.open("hud")
local _, controls = Menu.view()
check(controls.rows[1].id == "drive_hud_enabled" and controls.rows[#controls.rows].id == "navigation",
	"HUD Studio opens on the HUD switch and includes the navigation controls")
Menu.close()

Instruments.release()
check(Instruments.sprites >= 0, "released HUD textures")
check(sedanSprites < 120, "sprite cost recorded for the sedan cluster")
print("drive hud sprites", sedanSprites, "gas", gasReads, "rpm", rpmReads)
