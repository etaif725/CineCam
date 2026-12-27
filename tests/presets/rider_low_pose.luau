-- Rider low pose and side
start_driving()

world.gp_yaw = car_yaw_deg()
world.gp_pitch = Config.get("cam_pitch")
tick(30)
world.vmodel, world.vtype, world.boat = "carbonrs", "bike", false
world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
world.veh_handle = "RIDERLOW_0000001"
world.boxes = {}
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
world.car.x, world.car.y, world.car.z = 0, 0, 30
world.speed = 0
tick(40)
Presets.apply("b:rider_close")
tick(90)
Config.set("cam_height", 0.55)
Config.set("cam_pitch", 8)
world.gp_pitch = -5
tick(120)
check(Presets.active_key() == "b:rider_close" and world.cam.rendering and world.cam.z - world.car.z < 1.05, string.format("Rider close can sit below eye level (%.2f m)", world.cam.z - world.car.z))
check(world.cam.pitch > 2.0, string.format("Rider close pitch can look up from the bars (%.1f deg)", world.cam.pitch))
local mid_x = world.cam.x
Config.set("cam_side", 0.8)
tick(90)
check(world.cam.x > mid_x + 0.35, string.format("Side slider shifts Rider close to the right (%.2f -> %.2f)", mid_x, world.cam.x))
Config.set("cam_side", 0)
Config.set("cam_height", 5 / 3.28084)
Config.set("cam_pitch", -4)
world.vmodel, world.vtype = "stanier", "car"
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
Presets.reset_to_default()
tick(40)
