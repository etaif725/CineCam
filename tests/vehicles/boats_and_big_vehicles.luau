-- Boats and big vehicles
start_driving()

world.fwd.x, world.fwd.y = 0, 1
Presets.apply("b:street_chase")
tick(120)
local car_d, car_h = behind(), world.cam.z - world.car.z
check(math.abs(car_d - 4) < 0.3, string.format("a car keeps the preset framing (%.1f m back, %.1f m up)", car_d, car_h))
world.bbox = { -4, -20, -2, 4, 20, 8 } -- a 40 m yacht
world.veh_handle = "BOAT_HANDLE_0001"
world.boat = true
tick(2)
Presets.apply("b:street_chase")
tick(120)
local boat_d, boat_h = behind(), world.cam.z - world.car.z
check(boat_d > 20.5 and boat_h > 8, string.format("a yacht is framed from outside its hull (%.1f m back, %.1f m up)", boat_d, boat_h))
-- A wall between the boat and the camera pulls the camera in front of it.
world.boxes = { { -30, world.car.y - 13, 0, 30, world.car.y - 12, 120 } }
tick(80)
check(behind() < 12.5, string.format("collision pulls the camera in front of a wall (%.1f m back)", behind()))
world.boxes = {}
tick(200)
check(math.abs(behind() - boat_d) < 0.5, string.format("and it eases back out once the way is clear (%.1f m back)", behind()))
Config.set("cam_collision", false)
world.boxes = { { -30, world.car.y - 13, 0, 30, world.car.y - 12, 120 } }
tick(30)
check(behind() > 20, "Camera collision off leaves the camera where it is")
world.boxes = {}
Config.reset("cam_collision")
tick(200)
-- A car being overtaken sits between the vehicle and the camera: not a wall.
world.entity_types["TRAFFIC_CAR_0001"] = 2
world.boxes = { { -30, world.car.y - 13, 0, 30, world.car.y - 12, 120, "TRAFFIC_CAR_0001" } }
tick(30)
check(behind() > 20, string.format("passing traffic does not pull the camera in (%.1f m back)", behind()))
world.boxes = {}
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "VEH_HANDLE_00001"
world.boat = false
Presets.reset_to_default()
tick(120)
