-- Same delayed pose stream through the original single-step velocity and the
-- shared travel estimate. Placement must still see the untouched current pose.
local Motion = require("cinecam_motion")
local Dynamics = require("cinecam_dynamics")
local cfg = table.clone(Config.values)
cfg.brake_fov, cfg.corner_strength = true, 1

for _, fps in { 30, 60, 120, 0 } do
	Motion.reset()
	Dynamics.reset()
	local ctx = { veh = "car", in_vehicle = true, px = 0, py = 0, pz = 0, fx = 0, fy = 1,
		clock = 0, brake = true, brake_fov_allowed = true }
	local peak, original, false_cue, false_brake = 0, 0, 0, 0
	local duplicates, moved_pose = 0, false
	local label = if fps == 0 then "uneven" else tostring(fps)
	local function step(i)
		return if fps == 0 then (if i % 2 == 0 then 0.012 else 0.028) else 1 / fps
	end
	for i = 1, 640 do
		local dt = if i == 311 then 0.12 else step(i)
		ctx.clock += dt
		-- The phone can return a pose one step behind for a few frames,
		-- then make up the missing distance in one jump.
		local delay = if i % 31 >= 3 and i % 31 <= 5 then dt else 0
		local y = (ctx.clock - delay) * 36
		local repeated = math.abs(y - ctx.py) < 1e-6
		ctx.py = y
		ctx.motion = Motion.update(dt, ctx)
		local dyn = Dynamics.update(dt, ctx, cfg, true, false)
		moved_pose = moved_pose or ctx.py ~= y or ctx.px ~= 0 or ctx.fy ~= 1
		if ctx.clock > 2 then
			if repeated then
				duplicates += 1
				assert(not ctx.motion.fresh and ctx.motion.confident)
			end
			peak = math.max(peak, math.abs(ctx.motion.speed - 36))
			original = math.max(original, math.abs(Dynamics.state().speed - 36))
			false_cue = math.max(false_cue, math.abs(dyn.anticipation))
			false_brake = math.max(false_brake, Dynamics.state().brake_k)
		end
	end
	check(peak < original and duplicates > 0, string.format("%s: peak speed error %.2f vs original %.2f m/s", label, peak, original))
	check(not moved_pose and false_cue == 0 and false_brake == 0, label .. ": no pose edits, phantom bend or brake on catch-up")

	local t, heading, response = 0, 0, nil
	ctx.brake = false
	for i = 1, 60 do
		local dt = step(i)
		ctx.clock += dt
		t += dt
		heading += math.rad(30) * dt
		ctx.fx, ctx.fy = -math.sin(heading), math.cos(heading)
		ctx.px += ctx.fx * 36 * dt
		ctx.py += ctx.fy * 36 * dt
		ctx.motion = Motion.update(dt, ctx)
		if ctx.motion.turn_rate > math.rad(5) and not response then response = t end
	end
	check(response and response < 0.12 and math.abs(math.deg(ctx.motion.turn_rate) - 30) < 2,
		label .. ": sustained travel turns left within 120 ms")
end

local ctx = { veh = "a", in_vehicle = true, px = 0, py = 0, pz = 0, fx = 0, fy = 1, clock = 1 }
local function sample(dt, distance)
	ctx.py += distance
	ctx.clock += dt
	return Motion.update(dt, ctx)
end
local function recover()
	for _ = 1, 4 do sample(1 / 30, 1) end
end
Motion.reset()
local m = sample(1 / 30, 0)
recover()
check(m.confident and math.abs(m.vy - 30) < 0.01, "reacquires forward travel")
ctx.pz = 44
check(not sample(1 / 30, 1).confident and m.speed == 0, "vertical teleport discards travel")
recover()
ctx.veh = "b"
check(not sample(1 / 30, 1).confident, "new vehicle has no old intent")
recover()
ctx.clock -= 1
check(not sample(1 / 30, 1).confident, "backward clock discards history")
recover()
ctx.game_step = 1 / 30
check(not sample(0.4, 2).confident, "long hitch requires reacquisition even with an ordinary game step")
recover()
for _ = 1, 12 do sample(1 / 30, 0) end
check(not m.confident and m.speed == 0, "parked car loses direction and speed")
recover()
check(m.confident and math.abs(m.vy - 30) < 0.01, "new launch excludes parked time")
ctx.in_vehicle = false
check(not sample(1 / 30, 0).confident and m.speed == 0, "leaving vehicle clears travel")
