-- Measure the final lens, including the collision re-aim. Use the same drive in seconds.
start_driving()
world.hold_chase = true -- measures the steady shot between cutaways
world.skip_hud = true
Config.set("speed_rumble", false)
Config.set("drunk_enabled", false)
world.speed = 18

local function drive(angle)
	world.frame_time = DT
	local a = math.rad(angle)
	world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
	world.car.x += world.fwd.x * world.speed * DT
	world.car.y += world.fwd.y * world.speed * DT
	tick()
end

local function distance()
	return math.sqrt((world.cam.x - world.car.x)^2 + (world.cam.y - world.car.y)^2)
end

for _, key in { "b:cinematic", "b:fly_drone" } do
	local reference = {}
	for _, fps in { 60, 30, 120, 0 } do
		DT = 1 / 60
		Presets.apply(key)
		for _ = 1, 720 do drive(0) end
		local yaw, prevRate, prevDt = world.cam.yaw, 0, DT
		local base, fov = distance(), world.cam.fov
		local t, frame, accel, peak, misses = 0, 0, 0, 0, 0
		local zoom, travel, bank, mismatch, sample = 0, 0, 0, 0, 1
		while t < 10 - 1e-6 do
			frame += 1
			DT = if fps == 0 then (if frame % 2 == 0 then 0.012 else 0.028) else 1 / fps
			t += DT
			local heading = if t < 3.2 then 3 * (1 - math.cos(2 * math.pi * t / 1.6))
				elseif t < 4.2 then -16 * math.min(t - 3.2, 4.2 - t)
				else 25 * math.clamp(t - 5, 0, 3)
			drive(heading)
			local rate = ((world.cam.yaw - yaw + 180) % 360 - 180) / DT
			accel = math.max(accel, math.abs(rate - prevRate) * 2 / (prevDt + DT))
			if t >= 5 then peak = math.max(peak, math.abs(rate)) end
			yaw, prevRate, prevDt = world.cam.yaw, rate, DT
			zoom = math.max(zoom, math.abs(world.cam.fov - fov))
			travel = math.max(travel, math.abs(distance() - base))
			bank = math.max(bank, math.abs(world.cam.roll or 0))
			local ahead = math.rad(heading + (if t >= 5 and t < 8 then 25 * 25 / 36 else 0))
			if not car_in_frame() or not truth_project(world.car.x - 25 * math.sin(ahead),
				world.car.y + 25 * math.cos(ahead), world.car.z) then misses += 1 end
			-- All four clocks land on each 200 ms boundary.
			if math.abs(t - sample * 0.2) < 1e-5 then
				if fps == 60 then reference[sample] = yaw end
				mismatch = math.max(mismatch, math.abs(yaw - reference[sample]))
				sample += 1
			end
		end
		local label = key .. " " .. (if fps == 0 then "uneven" else tostring(fps))
		check(accel <= 90 and peak >= 22.5 and peak <= 27.5,
			string.format("%s: max speed change %.3f deg/s per 60Hz frame, bend %.2f deg/s", label, accel / 60, peak))
		local expected_bank = if key == "b:cinematic" then 2.4 * math.tanh(25 / 38) else 0
		check(zoom < 0.05 and travel < 0.03 and math.abs(bank - expected_bank) < 0.01,
			string.format("%s: steering FOV %.3f, distance %.3f m, roll %.3f", label, zoom, travel, bank))
		check(sample == 51 and mismatch < 0.35 and misses == 0 and math.abs(yaw - 75) < 0.1,
			string.format("%s: deviation %.3f deg, misses %d, final %.2f", label, mismatch, misses, yaw))
	end
end

-- A steering correction rotates the nose first. The car can be travelling
-- almost straight while the player alternates left and right on the stick.
for _, key in { "b:cinematic", "b:fly_drone" } do
	DT, world.frame_time = 1 / 60, 1 / 60
	Presets.apply(key)
	for _ = 1, 90 do drive(0) end
	local pan, offset, worst_step, previous = 0, 0, 0, world.cam.yaw
	for i = 1, 240 do
		local t = i * DT
		local input = math.sin(t * math.pi * 3)
		world.axes.LX = input * 0.28
		world.axes.RX = 0.006
		local nose = math.rad(4 * input)
		local path = math.rad(0.8 * math.sin((t - 0.1) * math.pi * 3))
		world.fwd.x, world.fwd.y = -math.sin(nose), math.cos(nose)
		world.car.x -= math.sin(path) * world.speed * DT
		world.car.y += math.cos(path) * world.speed * DT
		tick()
		local visible, sx = car_in_frame()
		offset = math.max(offset, if visible then math.abs(sx - 0.5) else 1)
		pan = math.max(pan, math.abs((world.cam.yaw + 180) % 360 - 180))
		worst_step = math.max(worst_step, math.abs((world.cam.yaw - previous + 180) % 360 - 180))
		previous = world.cam.yaw
	end
	check(pan < 0.6 and worst_step < 0.08, string.format("%s: small LX reversals pan %.3f deg, largest step %.3f", key, pan, worst_step))
	check(offset < 0.01, string.format("%s: corrections keep the car centered (%.3f)", key, offset))
	world.axes.LX, world.axes.RX = 0, 0
end

-- Rolling onto the stick tightens a bend gradually. Check the transition
-- through the fast-follow range, not just a turn at a fixed rate.
Presets.apply("b:cinematic")
for _, direction in { 1, -1 } do
	for _ = 1, 180 do drive(0) end
	local heading, previous, peak, rebound, lag = 0, world.cam.yaw, 0, 0, 0
	for i = 1, 360 do
		local rate = 42 * math.clamp(math.min(i, 240 - i) / 90, 0, 1)
		heading += direction * rate * DT
		drive(heading)
		local pan = direction * ((world.cam.yaw - previous + 180) % 360 - 180) / DT
		previous = world.cam.yaw
		peak = math.max(peak, pan)
		rebound = math.max(rebound, -pan)
		lag = math.max(lag, direction * (heading - previous))
	end
	check(peak <= 46.2 and rebound < 1 and lag < 10 and math.abs(previous - heading) < 0.1,
		string.format("progressive bend %d: peak %.2f deg/s, rebound %.2f deg/s, lag %.2f deg", direction, peak, rebound, lag))
end
