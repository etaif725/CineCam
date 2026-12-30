-- Compare only the speed portion of the lens against the unmodified envelope.
local Dynamics = require("cinecam_dynamics")
local Motion = require("cinecam_motion")
local cfg = table.clone(Config.values)
cfg.fx_strength, cfg.speed_fov, cfg.nos_fov = 1, 6, 3
cfg.speed_rumble, cfg.nos_rumble, cfg.nos_kick, cfg.nos_enabled = false, false, false, true

local function replay(fps, mode)
	Motion.reset()
	Dynamics.reset()
	local ctx = { veh = "car", in_vehicle = true, px = 0, py = 0, pz = 0, fx = 0, fy = 1,
		brake_fov_allowed = mode ~= "incompatible", autodrive = mode == "auto" }
	cfg.brake_fov = mode ~= "disabled"
	cfg.cam_framing_only = mode == "framing"
	local t, frame, y, z, speed = -3, 0, 0, 0, if mode == "parking" then 5 else 50
	local peak, onset, released, last, largest = 0, nil, 0, 0, 0
	while t < 3.5 do
		frame += 1
		local dt = if fps == 0 then (if frame % 2 == 0 then 0.012 else 0.028) else 1 / fps
		t += dt
		local stop = t >= 0 and t < 1
		ctx.brake = stop and mode ~= "coast" and mode ~= "auto"
		ctx.gas = stop and mode == "wheelspin"
		ctx.nitro = stop and mode == "nitro"
		if stop then
			if mode == "impact" then speed = 25
			elseif mode == "downhill" then speed = 50
			elseif mode == "shift" then speed = if t < 0.05 then 48 else 50
			else speed = math.max(0, speed - dt * (if mode == "traffic" then 2 else 11)) end
		elseif t >= 1 then
			speed += 3 * dt
		end
		local grade = if mode == "downhill" then math.clamp(t, 0, 1) * -0.5 else 0
		y += math.cos(grade) * speed * dt * (if mode == "reverse" then -1 else 1)
		z += math.sin(grade) * speed * dt
		if mode ~= "repeats" or frame % 3 == 0 then ctx.py, ctx.pz = y, z end
		ctx.motion = Motion.update(dt, ctx)
		local dyn = Dynamics.update(dt, ctx, cfg, true, false)
		local wanted = cfg.speed_fov * Dynamics.state().speed_k + dyn.nos_fov
		local removed = wanted - dyn.fov
		assert(dyn.fov >= dyn.nos_fov and dyn.dist == 0 and dyn.pitch == 0)
		if mode == "nitro" and t > 0.25 and t < 0.8 then assert(dyn.nos_fov > 1.5) end
		if removed > 0.001 and not onset then onset = t end
		peak = math.max(peak, removed)
		largest = math.max(largest, math.abs(removed - last) / dt)
		last = removed
		if t >= 3 then released = math.max(released, removed) end
	end
	return peak, onset, largest, released
end

for _, fps in { 30, 60, 120, 0 } do
	for _, mode in { "manual", "auto", "nitro", "repeats" } do
		local peak, onset, rate, released = replay(fps, mode)
		check(peak > 1.5 and peak < 3 and onset and onset >= 0.08 and onset < 0.35 and rate < 20 and released < 0.2,
			string.format("%s %s: %.2f° removed, onset %.2f s, peak %.2f°/s, %.2f° left", mode,
				if fps == 0 then "uneven" else tostring(fps), peak, onset or -1, rate, released))
	end
end

for _, mode in { "coast", "downhill", "shift", "impact", "traffic", "parking", "reverse", "wheelspin",
	"disabled", "framing", "incompatible" } do
	check(replay(60, mode) == 0, mode .. ": no brake response")
end
