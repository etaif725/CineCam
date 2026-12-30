if not TEST_V3 then return end

local Features = require("cinecam_features")
local Crash = require("cinecam_crash")
local ctx = { veh = world.veh_handle, fx = 0, fy = 1, crash_safe = true }
local cfg = Config.values
Config.set("crash_slowmo", true)
natives["CAMERA::IS_GAMEPLAY_CAM_RENDERING"] = function() return true end
local function sample(speed, steps)
	world.speed = speed
	for _ = 1, steps do
		Crash.tick(1 / 60, ctx, cfg, "b:street_chase", nil)
		Crash.guard()
	end
end
sample(30, 2)
Features.start(function() return 1 end)
local report = Features.export()
world.time_scale = .6
sample(1, 20)
check(Features.status("crash") == "blocked: clock_busy" and world.time_scale == .6,
	"an existing slow clock blocks the entire impact")
check(report.features.crash.changes == 1, "a rejected start cannot churn between ready and blocked")
world.time_scale = 1
sample(30, 180)
sample(1, 5)
check(Features.status("crash") == "active: hit" and world.time_scale < 1, "owned slow motion records the cause")
world.time_scale = .4
sample(1, 5)
check(Features.status("crash") == "blocked: clock_taken" and world.time_scale == .4, "another clock owner takes priority")
world.time_scale = 1
sample(30, 180)
sample(1, 5)
local read = natives["MISC::_GET_SCRIPT_TIME_SCALE"]
natives["MISC::_GET_SCRIPT_TIME_SCALE"] = function() return nil end
Crash.guard()
check(Features.status("crash") == "failed: restore_pending" and world.time_scale < 1, "guard reports an unconfirmed release")
natives["MISC::_GET_SCRIPT_TIME_SCALE"] = read
Crash.guard()
check(Features.status("crash") == "blocked: guard" and world.time_scale == 1, "guard confirms restoration on retry")
check(report.features.crash.activations == 2 and report.features.crash.failures == 1, "counts reflect ownership changes only")
Features.stop()
