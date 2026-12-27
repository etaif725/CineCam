-- Drone bridge lag and catch-up
start_driving()

world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
world.car.x, world.car.y = 0, 0
world.boxes = {}
world.speed = 18
for _, shot in { { "b:fly_drone", "Flying drone", 2.5 }, { "b:fly_drone_dyn", "Dynamic drone", 2.5 } } do
	world.car.x, world.car.y = 0, 0
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	world.boxes = {}
	Presets.apply(shot[1])
	tick(100)
	local rest_back = world.car.y - world.cam.y
	local rest_h = world.cam.z - world.car.z
	world.boxes = { { -30, 22, world.car.z + 4.0, 30, 48, world.car.z + 5.6 } }
	local min_back = rest_back
	local min_h = rest_h
	for _ = 1, 220 do
		world.car.y += 18 / 60
		tick()
		min_back = math.min(min_back, world.car.y - world.cam.y)
		min_h = math.min(min_h, world.cam.z - world.car.z)
	end
	check(min_h < world.car.z + 4.0 - world.car.z - 0.25, string.format("%s stays under the bridge (%.2f m)", shot[2], min_h))
	check(min_h > rest_h - 0.45, string.format("%s keeps its own height under a deck with room (%.2f m, was %.2f m)", shot[2], min_h, rest_h))
	check(min_back > rest_back - 1.6, string.format("%s keeps its stand-off under the bridge (%.1f m, was %.1f m)", shot[2], min_back, rest_back))
	world.boxes = {}
	for _ = 1, 160 do
		world.car.y += 18 / 60
		tick()
	end
	check(math.abs((world.cam.z - world.car.z) - rest_h) < 0.6, string.format("%s is back on its shot after the bridge (%.2f m, was %.2f m)", shot[2], world.cam.z - world.car.z, rest_h))
end
world.speed = 0
world.boxes = {}

world.vmodel, world.vtype = "carbonrs", "bike"
world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
world.veh_handle = "FLIGHTBIKE_00001"
Presets.apply("b:fly_drone")
tick(50)
if Presets.active_key() ~= "b:fly_drone" then
	Presets.apply("b:fly_drone")
	tick(30)
end
check(Presets.active_key() == "b:fly_drone" and car_in_frame(0.05), string.format("Flying drone stays global on a motorcycle (%s)", cam_report()))
check(world.cam.z - world.car.z < 4.2, string.format("Flying drone sits closer and lower on a motorcycle (%.1f m up)", world.cam.z - world.car.z))
world.vmodel, world.vtype, world.boat = "stanier", "car", false
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "FLIGHTSEDAN_0002"
world.boxes = {}
Presets.apply("b:fly_drone")
tick(90)
local fly_car_h = world.cam.z - world.car.z
local fly_car_back = world.car.y - world.cam.y
check(fly_car_h < 5.2 and fly_car_back < 12.0, string.format("Flying drone sits closer and lower on a car (%.1f m up, %.1f m back)", fly_car_h, fly_car_back))
