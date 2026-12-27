-- Chase height and pitch sliders
start_driving()

world.gp_yaw = car_yaw_deg()
world.gp_pitch = Config.get("cam_pitch")
tick(30)
world.vmodel, world.vtype, world.boat = "stanier", "car", false
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "CHASESLIDER_0001"
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
world.car.x, world.car.y, world.car.z = 0, 0, 30
world.boxes = {}
world.speed = 0
Config.set("drunk_enabled", false)
local chase_rides = {
	{ name = "sedan", model = "stanier", vtype = "car", box = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }, preset = "b:cinematic" },
	{ name = "van", model = "speedo", vtype = "car", box = { -1.2, -3.0, -0.55, 1.2, 2.9, 2.55 }, preset = "b:cinematic" },
	{ name = "motorcycle", model = "carbonrs", vtype = "bike", box = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }, preset = "b:rider_close" },
}
for i, ride in chase_rides do
	world.vmodel = ride.model
	world.vtype = ride.vtype
	world.bbox = ride.box
	world.veh_handle = string.format("CHASESLIDE%06d", i)
	tick(40)
	Presets.apply(ride.preset)
	tick(80)
	local up0 = world.cam.z - world.car.z
	local pitch0 = world.cam.pitch
	local height0 = Config.get("cam_height")
	local pitch_slider = Config.get("cam_pitch")
	Config.set("cam_height", 9 / 3.28084)
	tick(90)
	local up1 = world.cam.z - world.car.z
	local pitch1 = world.cam.pitch
	check(up1 > up0 + 0.45, string.format("%s Height slider raises the camera (%.2f -> %.2f m)", ride.name, up0, up1))
	check(math.abs(pitch1 - pitch0) < 1.5, string.format("%s Height slider keeps the lens pitch (%.1f -> %.1f deg)", ride.name, pitch0, pitch1))
	Config.set("cam_height", height0)
	tick(80)
	Config.set("cam_pitch", math.min(18, pitch_slider + 8))
	tick(90)
	local up2 = world.cam.z - world.car.z
	local pitch2 = world.cam.pitch
	check(pitch2 > pitch0 + 4, string.format("%s Pitch slider tilts the lens (%.1f -> %.1f deg)", ride.name, pitch0, pitch2))
	check(math.abs(up2 - up0) < 0.35, string.format("%s Pitch slider leaves camera height alone (%.2f -> %.2f m)", ride.name, up0, up2))
	Config.set("cam_pitch", pitch_slider)
	tick(40)
end
world.vmodel, world.vtype, world.boat = "stanier", "car", false
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "CHASESLIDER_END1"
Presets.apply("b:cinematic")
tick(40)
