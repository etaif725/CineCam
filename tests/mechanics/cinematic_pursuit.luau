-- Replay the final lens through repeated passes, with the game's speed and
-- the car's measured movement in sync. No NOS, crashes or manual look.
start_driving()
world.hold_chase = true -- measures the steady shot between cutaways
world.skip_hud = true
Presets.apply("b:cinematic")
Config.set("speed_rumble", false)
Config.set("drunk_enabled", false)
Config.set("speed_fov", 15)
local car, cam = world.car, world.cam
local traffic = "PASSING_SUV_0001"
world.entity_types[traffic] = 2

local function drive(speed)
	world.speed = speed
	car.y += speed * DT
	tick()
end
for _ = 1, 120 do drive(10) end
local back, fov, height = car.y - cam.y, cam.fov, cam.z - car.z
local function replay(label, pass, handle)
	local zoom, travel, misses = 0, 0, 0
	local low, first = height, ""
	for i = 1, 720 do
		local speed = 10 + math.clamp(math.min(i, 720 - i) / 240, 0, 1) * 38
		world.brake = i > 480
		if pass then
			-- The roof moves through the warning fan, then crosses the boom.
			local y = car.y - 12 + (i % 90) * 0.10
			world.boxes = { { -1.2, y - 4, car.z - 0.5, 1.2, y, car.z + 2.45, handle } }
		end
		drive(speed)
		zoom = math.max(zoom, math.abs(cam.fov - fov))
		travel = math.max(travel, math.abs(car.y - cam.y - back))
		if travel >= 0.03 and first == "" then
			first = string.format(" at frame %d: %s", i, require("cinecam_collision").status())
		end
		low = math.min(low, cam.z - car.z)
		if not car_in_frame(0.08) then misses += 1 end
	end
	check(zoom < 0.01 and travel < 0.03 and misses == 0,
		string.format("%s: FOV change %.3f deg, distance change %.3f m, misses %d%s", label, zoom, travel, misses, first))
	if not pass then
		check(height - low > 0.15 and height - low < 0.4, "fast pursuit lowers the camera without zoom")
	end
	world.boxes, world.brake = {}, false
	for _ = 1, 120 do drive(10) end
end
replay("speed changes", false)
replay("passing traffic", true, traffic)
replay("passing traffic without a handle", true, nil)

-- Real defaults, including the sway and rumble missing from the straight pass.
-- Measure the projected car as well as yaw: a counter-rotating boom can
-- keep a perfectly smooth heading while sweeping the car across the screen.
Config.reset("drunk_enabled")
Config.reset("speed_rumble")
local offset, step, previous, zoom, travel = 0, 0, 0.5, 0, 0
local function measure()
	local visible, x = car_in_frame()
	offset = math.max(offset, if visible then math.abs(x - 0.5) else 1)
	step = math.max(step, math.abs(x - previous))
	previous = x
	zoom = math.max(zoom, math.abs(cam.fov - fov))
	travel = math.max(travel, math.abs(math.sqrt((car.x - cam.x)^2 + (car.y - cam.y)^2) - back))
end
for i = 1, 720 do
	local t = i * DT
	local angle = math.rad(42 * 2.5 / math.pi * (1 - math.cos(t * math.pi / 2.5)))
	world.fwd.x, world.fwd.y = -math.sin(angle), math.cos(angle)
	world.speed = 24 + 10 * math.sin(t)
	car.x += world.fwd.x * world.speed * DT
	car.y += world.fwd.y * world.speed * DT
	tick()
	measure()
end
check(offset < 0.018 and step < 0.003, string.format("linked bends: car offset %.2f%%, largest step %.2f%%", offset * 100, step * 100))
check(zoom < 0.01 and travel < 0.03, string.format("factory chase: FOV change %.3f deg, distance change %.3f m", zoom, travel))

world.fwd.x, world.fwd.y = 0, 1
car.x = 0
for _ = 1, 180 do drive(24) end
-- The wall is outside the lens clearance and getting farther away.
local y = cam.y - 0.85
world.boxes = { { -20, y - 1, 0, 20, y, 55 } }
travel = 0
for _ = 1, 120 do drive(24) measure() end
check(travel < 0.03, string.format("leaving a wall beyond the lens: pull %.3f m", travel))

-- The camera fits under this span. A roof alone does not shorten the boom.
world.boxes = { { -20, car.y + 25, car.z + 4, 20, car.y + 95, car.z + 5 } }
travel = 0
for _ = 1, 420 do drive(24) measure() end
check(travel < 0.03, string.format("passing under an open bridge: pull %.3f m", travel))
Config.set("drunk_enabled", false)
world.speed = 0
world.boxes = { { -20, car.y - 6, 0, 20, car.y - 5.5, 55 } }
tick(45)
check(car.y - cam.y < 5.5 and cam_clear(), "a solid wall still pulls the camera clear")
