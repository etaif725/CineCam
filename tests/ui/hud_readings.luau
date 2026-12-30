if not TEST_V3 then return end

local Features = require("cinecam_features")
local DriveHud = require("cinecam_drive_hud")
local HudPresets = require("cinecam_hud_presets")
local ctx = { veh = world.veh_handle, clock = 1, hud_speed = 12, nitro = false, fx = 0, fy = 1 }
local function draw(class)
	world.ticks += 1
	ctx.clock += .25
	DriveHud.update(ctx, class or "vehicle.sedan")
end

Config.set("drive_hud_enabled", true)
Config.set("hud_override_enabled", false)
Config.set("hud_nos", true)
natives["VEHICLE::GET_VEHICLE_ENVEFF_SCALE"] = function() return 2400 end
natives["VEHICLE::_GET_VEHICLE_PETROL_CAPACITY_AND_LEVEL"] = function(_, tank, fuel)
	buffer.writef32(tank, 0, 50)
	buffer.writef32(fuel, 0, 18)
end
natives["VEHICLE::_HAS_NITROUS"] = function() return true end
local now, cost, reads = 0, 0, 0
vise.perf = { now_ms = function() return now end }
natives["VISE::_GET_VEHICLE_HANDLING_F32"] = function()
	now += cost
	reads += 1
	return true, 10
end

draw()
check(Features.status("hud") == "active: b:Sedan-ABS", "uses the resolved built-in key")
check(Features.status("sensors") == "active: nos_level", "available NOS charge reaches the HUD")
check(Features.export() == nil, "live readings need no report")
Features.start(function() return 1 end)
local report = Features.export()
for i = 1, 12 do
	ctx.hud_speed = i
	draw()
end
check(#report.changes == 0, "speed and polling intervals produce no transitions")
world.storage.hud_presets = { { id = 417, name = "Private", values = HudPresets.factory("Marine") } }
world.storage.hud_class_presets = { ["vehicle.sedan"] = "u:417" }
HudPresets.load()
draw()
check(Features.status("hud") == "active: custom" and report.features.hud.reason == "custom",
	"custom HUD names and slot IDs stay out of readings")
ctx.hud_speed, ctx.motion = nil, { speed = 8, vx = 0, vy = 8 }
draw()
check(Features.status("sensors") == "active: motion_fallback", "speed estimate is distinguished from a native read")
ctx.hud_speed, cost = 10, 4
draw()
local stopped = reads
for _ = 1, 8 do draw() end
check(Features.status("sensors") == "blocked: slow_read" and stopped == reads,
	"an over-budget NOS read latches activation-only mode")
check(report.features.sensors.changes == 2, "fallback and slow read are reported once each")

DriveHud.hide(true)
vise.gameui.picture_load = function() return nil end
draw()
draw()
check(Features.status("hud") == "failed: picture_load" and report.features.hud.failures == 1,
	"unavailable atlases are a single failed transition across retries")
draw("vehicle.bicycle")
check(report.features.hud.supported == false and report.features.sensors.supported == false,
	"unsupported classes clear the previous readings")
Features.stop()
