if not TEST_V3 then return end

local Features = require("cinecam_features")
local Dynamics = require("cinecam_dynamics")
local Fx = require("cinecam_fx")
local Raster = require("cinecam_raster")
local cfg = table.clone(Config.values)
cfg.fx_strength, cfg.drift_freedom, cfg.drift_enabled = 1, 1, true
cfg.drift_trails, cfg.tire_smoke = "ember", "mist"
cfg.nos_enabled, cfg.nos_kick, cfg.nos_streaks, cfg.nos_rumble = true, false, true, true
cfg.speed_rumble, cfg.speed_fov, cfg.brake_fov = false, 4, true
local ctx = {
	veh = world.veh_handle, in_vehicle = true, camera_key = "b:street_chase",
	clock = 0, px = 0, py = 0, pz = 0, fx = 0, fy = 1, fz = 0, brake_fov_allowed = true,
}
local axles = {
	back = 2.3, nose = 2.3, rear = 1.4, front = 1.4, half = .95, track = .8,
	top = 1.3, bottom = -.4, model = "sugoi", body = "sports",
}
local grounded, burning = true, true
natives["VEHICLE::IS_VEHICLE_ON_ALL_WHEELS"] = function() return grounded end
natives["VEHICLE::IS_VEHICLE_IN_BURNOUT"] = function() return burning end
local function drive(n, speed)
	for _ = 1, n do
		ctx.clock += 1 / 60
		ctx.py += speed / 60
		Raster.begin_frame()
		-- Fixed chase pose without the main tick's projection calibration.
		local cam = Raster.camera()
		cam.ok, cam.x, cam.y, cam.z = true, 0, ctx.py - 6, 2
		cam.fx, cam.fy, cam.fz = 0, 1, 0
		cam.rx, cam.ry, cam.rz = 1, 0, 0
		cam.ux, cam.uy, cam.uz = 0, 0, 1
		cam.tx, cam.ty = 1, .5625
		Dynamics.update(1 / 60, ctx, cfg, true, false)
		Fx.build(1 / 60, ctx, cfg, 1, axles)
		Raster.end_frame(1 / 60)
	end
end

drive(5, 0)
check(Features.status("smoke") == "active: front", "burnout reports the actual front axle")
check(Features.status("crash") == "blocked: not_free_roam", "a skipped impact solver still reports the free-roam gate")
Features.start(function() return 1 end)
local report = Features.export()
drive(60, 0)
check(#report.changes == 0, "puff counts never become transitions")
axles.model = "sultan"
drive(5, 0)
check(Features.status("smoke") == "active: all", "all-wheel burnout")
axles.model = "unknown"
drive(5, 0)
check(Features.status("smoke") == "active: assumed_rear", "the layout fallback is visible")
grounded = false
drive(5, 0)
check(Features.status("smoke") == "blocked: not_grounded", "wheel contact gates emission")
burning, grounded, ctx.nitro = false, true, true
ctx.fx, ctx.fy = -.5, math.cos(math.rad(30))
drive(90, 25)
check(Features.status("nitro") == "active: lines" and Features.status("rumble") == "active: nitro", "boost lines and rumble")
check(Features.status("drift") == "active: slide", "drift has crossed its speed and slip thresholds")
check(Features.status("trails") == "active: rear", "connected rear axle segments reach the raster")
cfg.drift_enabled, cfg.nos_enabled = false, false
drive(2, 25)
check(Features.status("nitro") == "disabled: setting" and Features.status("drift") == "disabled: setting"
	and Features.status("trails") == "active: rear", "trails remain independent of the camera switches")
cfg.fx_strength = 0
drive(2, 25)
check(Features.status("trails") == "blocked: strength" and report.features.smoke.state == "active",
	"zero strength gates trails but not tire smoke")
cfg.fx_strength, ctx.fx, ctx.fy, ctx.brake = 1, 0, 1, true
ctx.motion = { confident = true, fresh = true, speed = 25, vx = 0, vy = 25, span = 1 / 60, accel = -7 }
drive(10, 25)
check(Features.status("braking") == "active: lens", "sustained deceleration changes the lens")
ctx.clock += 1 / 60
Fx.build(1 / 60, ctx, cfg, 0, nil)
check(Features.status("braking") == "blocked: no_camera" and not report.features.smoke.supported,
	"handoff clears the previous lens and axle decisions")
ctx.boat = true
drive(1, 25)
check(not report.features.braking.supported and not report.features.nitro.supported and not report.features.drift.supported,
	"boat clears the road-only dynamics")
Features.stop()
