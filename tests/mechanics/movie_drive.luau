-- Full camera replay. Return pending on the first poll of every probe so
-- neither a moving subject nor a delayed answer can be treated as a miss.
local Director = require("cinecam_director")
local result = natives["SHAPETEST::GET_SHAPE_TEST_RESULT"]
local waiting = {}
natives["SHAPETEST::GET_SHAPE_TEST_RESULT"] = function(handle, ...)
	if not waiting[handle] then
		waiting[handle] = true
		return 1
	end
	waiting[handle] = nil
	return result(handle, ...)
end

start_driving()
world.skip_hud = true
Config.set("arrows_enabled", false)
Config.set("road_enabled", false)
Presets.apply("b:cinematic")
world.speed = 42
local function drive(dt)
	DT, world.frame_time = dt, dt
	world.car.y += world.speed * dt
	tick()
	return Director.shot()
end

for _, fps in { 30, 60, 120, 0 } do
	Director.reset()
	local time, frame, cuts, misses = 0, 0, 0, 0
	local previous, changed, opening, holds = "home", 0, true, true
	local seen = {}
	local duration = { quarter = 3.2, side = 2.8, wide = 4, front = 2.5 }
	while time < (if fps == 30 then 29 else 15) - 1e-6 do
		frame += 1
		local dt = if fps == 0 then (if frame % 2 == 0 then 0.012 else 0.028) else 1 / fps
		local shot = drive(dt)
		time += dt
		if shot ~= previous then
			if time <= 15 then cuts += 1 end
			local held = time - changed
			if previous == "home" then
				holds = holds and held >= (if opening then 2.5 else 3.6) - 1e-6
				opening = false
				seen[shot] = true
			else
				holds = holds and shot == "home" and math.abs(held - duration[previous]) < 0.035
			end
			previous, changed = shot, time
		end
		if not body_in_frame() or not cam_clear() or not car_visible() then misses += 1 end
	end
	local label = if fps == 0 then "uneven" else tostring(fps)
	check(cuts >= 2 and cuts <= 4 and holds and misses == 0,
		string.format("%s: %d cuts in 15 s, %d misses, holds %s (%s)", label, cuts, misses, tostring(holds), Director.status()))
	if fps == 30 then
		check(seen.quarter and seen.side and seen.front and seen.wide, "all four moves play on an open road")
	end
end

-- Both overlays are off. By the first cut the waypoint turn is too close.
world.car.y, world.speed = 0, 24
world.routes[0] = l_route(30, true)
Director.reset()
local skipped, samples, lag = true, 0, 0
local update = Director.update
Director.update = function(dt, ctx, rig, dynamics, interrupted)
	local preview = ctx.preview
	if preview and preview.confident and preview.turn then
		samples += 1
		lag = math.max(lag, math.abs(preview.progress - ctx.py))
	end
	update(dt, ctx, rig, dynamics, interrupted)
end
for _ = 1, 100 do
	if drive(1 / 30) ~= "home" then skipped = false end
end
Director.update = update
check(samples > 60 and lag < 0.01, "the director sees this frame's route progress")
local preview = Route.preview()
check(preview and preview.confident and preview.turn and skipped and string.find(Director.status(), "turn", 1, true),
	"hidden GPS reaches the camera before shot selection: " .. Director.status())
world.routes[0] = nil
for _ = 1, 50 do drive(1 / 30) end
check(Director.shot() ~= "home", "stable manual driving resumes cuts after GPS loss")
world.brake = true
check(drive(1 / 30) == "home" and world.cam.y < world.car.y and car_in_frame(), "unexpected braking reveals the live chase")
world.brake = false
Presets.apply("b:street_chase")
for _ = 1, 120 do drive(1 / 30) end
check(Director.shot() == "home", "Street chase never starts a cutaway")

local Drive = require("cinecam_drive")
local _, task = world.drive_fixture()
world.speed = 16
local origin = math.floor(world.car.y)
world.routes[0] = { { 0, origin, 30 }, { 0, origin + 2000, 30 } }
Presets.apply("b:cinematic")
for _, input in { "gas", "steer" } do
	for _ = 1, 45 do drive(1 / 60) end
	Drive.toggle()
	for _ = 1, 320 do
		if drive(1 / 60) ~= "home" and Drive.engaged() then break end
	end
	check(Drive.engaged() and Director.shot() ~= "home", "Auto Drive starts a shot before " .. input .. " takeover")
	if input == "gas" then world.gas = true else world.steer = 0.35 end
	local shot = drive(1 / 60)
	check(not Drive.engaged() and not task.task and shot == "home" and world.cam.y < world.car.y,
		input .. " takeover returns to live chase on the release frame")
	world.gas, world.steer = false, 0
end
