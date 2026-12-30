-- Compare the same rumble waves with and without the return swell. Vanilla
-- has no cruise vibration, so only the NOS return can change the amplitude.
local Dynamics = require("cinecam_dynamics")
local cfg = table.clone(Config.values)
cfg.fx_strength, cfg.nos_enabled, cfg.nos_kick, cfg.nos_rumble = 0, true, true, true

local function replay(fps, speedRumble, key)
	Dynamics.reset()
	cfg.speed_rumble = speedRumble
	local ctx = {camera_key = key, px = 0, py = 0, fx = 0, fy = 1, nitro = true}
	local energy, peak, peakTime = 0, 0, 0
	-- All the waves repeat every ten seconds. Keep the phase identical across runs.
	for i = 1, 10 * fps do
		local t = i / fps - 8
		ctx.py += 55 / fps
		ctx.nitro = t <= 0
		local o = Dynamics.update(1/fps, ctx, cfg, true, false)
		local extra = Dynamics.state().return_rumble
		if t <= 0 then
			assert(extra == 0, "no extra vibration during boost")
		else
			if t <= .25 then energy += o.roll^2 + o.pitch^2 + o.yaw^2 end
			if extra > peak then peak, peakTime = extra, t end
			if t >= .9 then assert(extra < .05, "extra rumble fades before the return finishes") end
			if t >= 1.5 then assert(extra == 0, "no rumble pulse at the end") end
		end
	end
	return energy, peak, peakTime
end

for _, fps in {30, 60, 120} do
	local normal, off = replay(fps, false, "b:vanilla_normal")
	local louder, peak, at = replay(fps, true, "b:vanilla_normal")
	check(off == 0 and louder > normal * 1.6, fps .. " FPS: Speed rumble adds a brief swell on release")
	check(peak > .5 and peak < .65 and at >= .08 and at <= .16,
		string.format("%d FPS: rumble peaks at %.3f s (%.2f)", fps, at, peak))
end
cfg.fx_strength = 1
local _, chopper = replay(60, true, "b:chopper_chase")
check(chopper == 0, "Chopper keeps its original rumble")
cfg.nos_rumble = false
local _, muted = replay(60, true, "b:street_chase")
check(muted == 0, "NOS rumble off leaves only normal speed vibration")
