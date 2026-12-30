-- Measure the rendered camera against the car, not just the solver's timer.
start_driving()
world.skip_hud, world.hold_chase = true, true
world.fwd.x, world.fwd.y = 0, 1
Config.set("nos_enabled", true)
Config.set("drunk_enabled", false)
local function advance(speed)
	world.speed = speed
	world.car.y += speed * DT
	tick()
	return world.car.y - world.cam.y
end

local Catch = require("cinecam_catch")
local function release(label, fps, rest, gap)
	world.nitro = false
	local last, at, rebound = gap, 0, 0
	for i = 1, 2 * fps do
		local t = i / fps
		local d = advance(40) - rest
		assert(d <= last + .001 and d >= -.001, label .. " smooth return at " .. t)
		if i * 3 == fps then
			check(d > gap * .22 and d < gap * .30, label .. " about a quarter of the gap left after 333 ms")
		end
		assert(Catch.returning() == (t < .5), label .. " 500 ms return at " .. t)
		if d < .002 and at == 0 then at = t end
		if t >= .5 then rebound = math.max(rebound, math.abs(d)) end
		last = d
	end
	check(at >= .46 and at <= .5 and rebound < .001,
		string.format("%s home %.3f s, maximum rebound %.4f m", label, at, rebound))
end

for _, key in {"b:vanilla_close", "b:vanilla_normal", "b:vanilla_far"} do
	assert(Presets.apply(key))
	for _, fps in {30, 60, 120} do
		DT = 1 / fps
		world.frame_time = DT
		world.nitro = false
		local rest = 0
		for _ = 1, 3*fps do rest = advance(28) end
		world.nitro = true
		local peak, at, half, last = 0, 0, 0, 0
		for i = 1, fps do
			local elapsed = i / fps
			last = advance(28 + 12*elapsed) - rest
			if last > peak then peak, at = last, elapsed end
			if i == fps/2 then half = last end
		end
		local label = string.format("%s at %d FPS", key, fps)
		check(peak > 1.5 and at >= .09 and at < .25 and half < peak * .7,
			string.format("%s starts closing at %.0f ms (peak %.2f m, 500 ms %.2f m)", label, at*1000, peak, half))
		check(last > peak * .32 and last < half and car_in_frame(.06), label .. " stays ahead under acceleration")
		local gaps = {last}
		for i = 1, 5 * fps do
			local d = advance(40) - rest
			assert(d <= last + .001 and d > .25 * peak, label .. " holds tension")
			if i % fps == 0 then table.insert(gaps,d) end
			last = d
		end
		check(gaps[2]-gaps[3] > gaps[5]-gaps[6] and gaps[5] > gaps[6], label .. " closes more slowly late in the hold")
		release(label, fps, rest, last)
		world.nitro = true
		for _ = 1, math.floor(.2*fps) do last = advance(40) - rest end
		release(label .. " tap", fps, rest, last)
	end
end

-- F3 can leave the matching stock camera in charge. A long user-selected
-- transition must not hide the boost behind the native-to-script blend.
local Vanilla = require("cinecam_vanilla")
DT, world.frame_time = 1/60, 1/60
local normal = "b:vanilla_normal"
assert(Presets.apply(normal))
world.speed = 0
world.gp_distance = 0 -- no extra settled view before the three samples
press(0x72)
tick(120)
for _, d in {5, 8, 6.2} do
	world.gp_distance, world.gp_height, world.gp_pitch, world.gp_fov = d, 2.1, -11, 66
	tick(75)
end
press(0x72)
tick(60)
Config.set("blend_seconds", 1.5)
for _ = 1, 90 do advance(28) end
assert(Vanilla.native(normal) and not world.cam.rendering)
world.nitro = true
local peak, at, half = 0, 0, 0
for i = 1, 60 do
	local gap = advance(28) - 6.2
	if gap > peak then peak, at = gap, i/60 end
	if i == 30 then half = gap end
end
check(world.cam.rendering and peak > 1.5 and at >= .09 and at < .25 and half < peak * .7,
	string.format("stock handoff starts closing at %.0f ms (peak %.2f m, 500 ms %.2f m)", at*1000, peak, half))
release("stock handoff", 60, 6.2, world.car.y - world.cam.y - 6.2)
