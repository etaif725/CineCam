-- Exercise the common cue before any particular rig or handoff consumes it.
local Dynamics = require("cinecam_dynamics")
local Motion = require("cinecam_motion")
local cfg = table.clone(Config.values)
cfg.speed_rumble, cfg.speed_fov, cfg.corner_strength = false, 0, 1
local preview = { fresh = true, confident = true, turn = { angle = 75, ahead = 8, eta = 0.4 } }
local ctx, heading

local function drive(rate, seconds, input, speed, duplicate)
	local peak, cue = 0, 0
	local x, y = ctx.px, ctx.py
	for i = 1, math.round(60 * seconds) do
		heading += math.rad(rate) / 60
		ctx.fx, ctx.fy = -math.sin(heading), math.cos(heading)
		x += ctx.fx * (speed or 24) / 60
		y += ctx.fy * (speed or 24) / 60
		if not duplicate or i % 2 == 0 then ctx.px, ctx.py = x, y end
		ctx.steer = if type(input) == "function" then input(i) else input
		ctx.motion = Motion.update(1 / 60, ctx)
		local dyn = Dynamics.update(1 / 60, ctx, cfg, true, ctx.reverse == true)
		assert(dyn.dist == 0 and dyn.roll == 0 and dyn.fov == 0)
		cue = dyn.anticipation
		peak = math.max(peak, math.abs(cue))
	end
	return cue, peak
end

local function reset(speed)
	Dynamics.reset()
	Motion.reset()
	ctx = { veh = "car", in_vehicle = true, px = 0, py = 0, pz = 0 }
	heading = 0
	drive(0, 1, 0, speed)
end

reset()
ctx.preview = preview
check(drive(0, 1, 0) == 0, "ignored GPS turn cannot move the cue")
local _, jabs = drive(0, 1, function(i) return if i % 2 == 0 then 1 else -1 end)
check(jabs < 0.001, "filter opposing stick jabs before the dead zone")
local steer = drive(0, 0.5, -0.6)
check(steer > 0.04 and steer < 0.16, "left input can prepare a small lead")
reset()
ctx.two_wheel = true
check(drive(0, 0.5, -0.6) < steer / 4, "rider trusts the path over the bars")
reset()
local left = drive(24, 1, -0.45)
local exit = drive(0, 1.5, 0)
reset()
local right = drive(-24, 1, 0.45)
check(left > 0.45 and math.abs(left + right) < 0.001 and math.abs(exit) < 0.01, "mirrored bends ease back to center")
reset()
check(math.abs(drive(24, 1, -0.45, 24, true) - left) < 0.03, "duplicate poses preserve turn strength")
reset()
ctx.preview = preview
check(drive(24, 1, -0.45) > left + 0.05, "fresh agreeing GPS reinforces real travel")
reset()
preview.fresh = false
ctx.preview = preview
check(math.abs(drive(24, 1, -0.45) - left) < 0.001, "stale GPS has no authority")
reset()
cfg.corner_strength = 0.5
check(math.abs(drive(24, 1, -0.45) - left / 2) < 0.001, "strength scales once")
cfg.corner_strength = 0
check(drive(24, 0.1, -1) == 0, "zero opts out immediately")
cfg.corner_strength = 1
reset(2)
check(drive(45, 1, -1, 2) == 0, "parking speed suppresses the cue")
reset()
ctx.reverse = true
check(drive(25, 1, -1) == 0, "reverse suppresses the cue")
ctx.reverse, ctx.boat = false, true
check(drive(25, 1, -1) == 0, "water behavior stays independent")
