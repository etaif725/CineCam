-- Compare the final rendered heading with the boom. A lens cue must not
-- move the camera itself, and it should work without a drawn route.
start_driving()
world.skip_hud = true
Config.set("arrows_enabled", false)
Config.set("road_enabled", false)
Config.set("speed_rumble", false)
Config.set("drunk_enabled", false)
world.speed = 18

local function drive(angle)
	local a = math.rad(angle)
	world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
	world.car.x += world.fwd.x * world.speed * DT
	world.car.y += world.fwd.y * world.speed * DT
	tick()
end

local function offset()
	local x, y = world.cam.x - world.car.x, world.cam.y - world.car.y
	local boom = math.deg(math.atan2(x, -y))
	return (world.cam.yaw - boom + 180) % 360 - 180, math.sqrt(x*x + y*y)
end

for _, key in { "b:street_chase", "b:coil_v15" } do
	Presets.apply(key)
	Config.set("corner_strength", 1)
	for _, direction in { 1, -1 } do
		for _ = 1, 240 do drive(0) end
		local start, distance = offset()
		local fov, misses = world.cam.fov, 0
		world.axes.LX = -0.45 * direction
		for i = 1, 120 do
			drive(i * DT * direction * 28)
			if not car_in_frame(0.04) then misses += 1 end
		end
		local pan, reach = offset()
		check(direction * (pan - start) > 0.3 and math.abs(pan - start) <= 2.21 and misses == 0,
			string.format("%s %d: lens leads %.2f degrees, %d framing misses", key, direction, pan - start, misses))
		check(math.abs(reach - distance) < 0.03 and math.abs(world.cam.fov - fov) < 0.05,
			key .. ": a bend keeps the same stand-off and lens")
		world.axes.LX = 0
		Config.set("corner_strength", 0)
		drive(57 * direction)
		check(math.abs(offset() - start) < 0.03, key .. ": zero disables corner lead")
		Config.set("corner_strength", 1)
	end
end

world.car.x, world.car.y = 0, 0
world.routes[0] = l_route(30, true)
local previewed, pull = false, 0
for _ = 1, 450 do
	drive(0)
	local p = Route.preview()
	if p and p.turn and p.turn.eta < 2 then previewed = true end
	if world.car.y > 75 then pull = math.max(pull, math.abs(offset())) end
end
check(previewed and pull < 0.05, string.format("ignoring a hidden GPS turn: %.3f degrees of pull", pull))
