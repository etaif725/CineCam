-- Drone shots ignore reverse, burnout and the 360
start_driving()

world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
world.car.x, world.car.y = 0, 40
world.boxes = {}
world.speed = 0
for _, shot in { { "b:fly_drone", "Flying drone", 2.0 }, { "b:fly_drone_dyn", "Dynamic drone", 1.5 } } do
	Presets.apply(shot[1])
	tick(120)
	local hold_z = world.cam.z - world.car.z
	local hold_yaw = world.cam.yaw
	world.gas, world.brake = true, true
	tick(120)
	check(world.cam.z - world.car.z > shot[3], string.format("%s burnout keeps the drone height (%.1f m)", shot[2], world.cam.z - world.car.z))
	check(math.abs(((world.cam.yaw - hold_yaw + 180) % 360) - 180) < 12, string.format("%s burnout keeps the drone yaw", shot[2]))
	world.axes.LX = 1
	tick(80)
	check(world.cam.z - world.car.z > shot[3], string.format("%s burnout 360 keeps the drone height (%.1f m)", shot[2], world.cam.z - world.car.z))
	world.axes.LX = 0
	world.gas, world.brake = false, false
	tick(40)
	world.speed = -6
	for _ = 1, 90 do
		back_up(6)
		tick()
	end
	check(world.cam.y < world.car.y - 2.0, string.format("%s stays behind while reversing (%.1f m)", shot[2], world.car.y - world.cam.y))
	check(world.cam.z - world.car.z > shot[3], string.format("%s stays high while reversing (%.1f m)", shot[2], world.cam.z - world.car.z))
	world.speed = 0
	tick(40)
	check(math.abs((world.cam.z - world.car.z) - hold_z) < 2.4, string.format("%s returns to the drone height after reverse (%.1f m)", shot[2], world.cam.z - world.car.z))
	check(world.cam.exists and world.cam.rendering, string.format("%s keeps CineCam on screen while reversing", shot[2]))
end
Presets.apply("b:chopper_chase")
tick(120)
world.speed = -6
for _ = 1, 90 do
	back_up(6)
	tick()
end
check(world.cam.exists and world.cam.rendering, "Chopper chase keeps CineCam on screen while reversing")
world.speed = 0
tick(40)

world.car.x, world.car.y = 0, 0
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
Presets.apply("b:fly_drone")
tick(90)
local fly_open = world.cam.z - world.car.z
check(fly_open > 2 and fly_open < 2.6, "Flying drone has shed the previous Chopper height before the bridge")
-- A deck lower than the drone shot: it drops only as far as that underside forces.
local deck = 2.9
world.boxes = { { world.car.x - 30, world.car.y + 14, world.car.z + deck, world.car.x + 30, world.car.y + 34, world.car.z + 4.5 } }
tick(36)
local covered = world.cam.z - world.car.z
local target = deck - .75 -- prescribed drone clearance below the deck
check(fly_open > target and covered >= target-.01 and covered <= target + .2*(fly_open-target),
	string.format("Flying drone closes at least 80%% of the gap to deck clearance (%.2f -> %.2f m)", fly_open, covered))
world.boxes = {}
tick(50)
