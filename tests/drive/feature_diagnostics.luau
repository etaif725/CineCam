if not TEST_V3 then return end

local Features = require("cinecam_features")
local Traffic = require("cinecam_traffic")
local drive, car = world.drive_fixture()
local ctx = {
	ped = PED, veh = VEH, driver_confirmed = true, mission = false, drive_allowed = true, route_drive_allowed = true,
	px = 0, py = 0, pz = 30, fx = 0, fy = 1, steer = 0, motion = {speed = 0},
	preview = {slot = 0, source = "waypoint", age = 0, confident = true, complete = true, fresh = true,
		remaining = 500, progress = 0, destination = {x = 0, y = 500, z = 30}},
}
world.veh_handle = VEH
world.routes[0] = {{0,0,30},{0,500,30}}
natives["PATH::IS_POINT_ON_ROAD"] = function() return false end
local preview = Route.preview
Route.preview = function() return ctx.preview end
local function frame()
	return drive.tick(0.25, ctx, Config.values, ctx.preview)
end

for _, key in {"drive", "offer", "traffic", "parking"} do
	check(Features.status(key) ~= "not observed", key .. " initialized before recording")
end
drive.toggle()
drive.toggle()
check(Features.status("drive") == "idle: cancelled" and not Features.export(), "withdrawal updates live status without a report")

Features.start(function() return 1 end)
local session = Features.export()
local rows = session.features
Config.set("drive_profile", "chill")
Config.set("drive_arrival", false)
assert(drive.offer(0,ctx,true) == 1)
check(rows.drive.configured == "chill" and rows.parking.configured == false and rows.offer.state == "active",
	"an idle menu profile edit and offer are visible before a trip")
local count = #session.changes
for _ = 1, 60 do drive.offer(1/60,ctx,true) end
check(#session.changes == count, "offer countdown is not history")
drive.offer(0,ctx,true,false)
drive.offer(0,ctx,true)
check(rows.offer.reason == "declined", "decline survives the next frame")
drive.offer(0,nil,false)
drive.offer(0,ctx,true)
drive.offer(7,ctx,true)
check(rows.offer.reason == "expired", "offer expiry differs from decline")
drive.offer(0,nil,false)
drive.offer(0,ctx,true)
drive.offer(0,ctx,true,true)
assert(frame() == "drive.started")
check(rows.offer.reason == "accepted" and rows.drive.state == "active", "accepted offer starts the reported trip")
car.red = true
frame()
check(rows.traffic.reason == "traffic_light", "traffic reports the actual signal hold")
count = #session.changes
for i = 1, 40 do
	ctx.preview.remaining -= 0.1
	ctx.steer = i / 1000
	frame()
end
check(#session.changes == count, "steering and remaining distance do not churn history")
Config.set("drive_profile", "sloth")
frame()
check(rows.drive.configured == "sloth" and rows.traffic.configured == "sloth", "live trip changes profile")
ctx.brake = true
assert(frame() == "drive.takeover")
ctx.brake = false
check(rows.drive.reason == "manual_takeover" and rows.traffic.state == "idle", "takeover retires the traffic decision")

ctx.veh = nil
drive.toggle()
assert(frame() == "drive.unavailable")
check(rows.drive.reason == "no_vehicle", "a missing car has its own refusal")
ctx.veh = VEH
ctx.motion.speed = 8
drive.park("scan")
assert(frame() == "drive.unavailable")
check(rows.parking.reason == "scan_speed", "a denied scan is visible without a trip")
ctx.motion.speed = 0
drive.park("scan")
frame()
check(rows.parking.state == "active", "manual scan works with automatic arrival off")
drive.stop()
check(rows.parking.reason == "stopped", "stop retires the scan")
Traffic.manualView(ctx, vise.native, 1/60)
check(rows.traffic.state == "active", "manual traffic sensing can run independently")
Traffic.resetView()
check(rows.traffic.state == "idle", "reset retires passive sensing")
drive.toggle()
assert(frame() == "drive.started")
car.stuck = true
assert(drive.stop() == "drive.lost")
check(rows.drive.state == "failed" and rows.drive.last_failure == "release_failed" and drive.active(),
	"failed release retains an actionable stop and reports the failure")
car.stuck = false
assert(drive.stop() == "drive.stopped")
check(rows.drive.reason == "stopped" and rows.drive.failures == 1, "successful retry keeps one failure")

local resolve, live = vise.native.resolve, __cache.cinecam_drive
vise.native.resolve = function() return nil end
__cache.cinecam_drive = nil
local unavailable = require("cinecam_drive")
vise.native.resolve, __cache.cinecam_drive = resolve, live
unavailable.toggle()
for _, key in {"drive", "offer", "parking", "traffic"} do
	check(rows[key].state == "unsupported" and rows[key].supported == false, key .. " reports missing host support")
end
Route.preview = preview
Features.stop()
