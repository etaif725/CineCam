-- Turn, lose the rear, countersteer and recover. Measure the rendered camera,
-- including the first frame that interrupts a live movie shot.
start_driving()
world.speed, world.skip_hud = 22, true
local Director = require("cinecam_director")
local function replay(key, slide, fps, expected)
	Presets.apply(key)
	world.fwd.x, world.fwd.y, world.steer = 0, 1, 0
	DT, world.frame_time = 1/60, 1/60
	for _ = 1, if expected then 1800 else 200 do
		world.car.y += world.speed * DT
		tick()
		if expected and Director.shot() == expected then break end
	end
	local shot = Director.shot()
	local t, frame, peak, rate, near, misses = 0, 0, 0, 0, math.huge, 0
	local last = world.cam.yaw
	while t < 3.75 do
		frame += 1
		DT = if fps == 0 then (if frame % 2 == 0 then 0.012 else 0.028) else 1/fps
		world.frame_time = DT
		t += DT
		local sign = math.sign(slide)
		local road = math.min(t, 1.2) * 32 * sign
		local slip = slide * math.clamp(math.min((t - 0.15)/0.9, 2.05 - t), 0, 1)
		local heading = math.rad(road + slip)
		world.steer = sign * (if t < 1.05 then -0.75 elseif t < 2 then 0.65 else 0)
		world.fwd.x, world.fwd.y = -math.sin(heading), math.cos(heading)
		world.car.x -= math.sin(math.rad(road)) * world.speed * DT
		world.car.y += math.cos(math.rad(road)) * world.speed * DT
		tick()
		local step = math.abs((world.cam.yaw - last + 180) % 360 - 180)
		last = world.cam.yaw
		peak, rate = math.max(peak, step), math.max(rate, step / DT)
		near = math.min(near, math.sqrt((world.cam.x - world.car.x)^2 + (world.cam.y - world.car.y)^2))
		if not car_in_frame() or Director.shot() ~= "home" then misses += 1 end
	end
	local settled = math.abs((last - math.sign(slide) * 38.4 + 180) % 360 - 180)
	check(rate < (if math.abs(slide) == 55 then 215 else 470) and near > 3 and misses == 0 and settled < 6,
		string.format("%s %s %d deg, %d fps: %.2f deg/frame, %.1f deg/s, %.2f m, %d misses, %.1f residual",
			key, shot, slide, fps, peak, rate, near, misses, settled))
	return shot
end

for _, key in { "b:coil_v15", "b:street_chase", "b:cinematic" } do
	for _, slide in { 55, -55, 105, 155, 210, 320, -320 } do replay(key, slide, 60) end
end
for _, fps in { 30, 120, 0 } do
	replay("b:street_chase", 55, fps)
	replay("b:street_chase", -320, fps)
end
for i, angle in { "quarter", "side", "wide", "front" } do
	local actual = replay("b:cinematic", if i % 2 == 0 then -55 else 55, 60, angle)
	check(actual == angle, "countersteering interrupts the live " .. angle .. " shot")
end
