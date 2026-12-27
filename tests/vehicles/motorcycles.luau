-- Motorcycles default to Rider far
start_driving()

Presets.clear_classes()
Presets.apply("b:cinematic")
tick(20)
world.vmodel, world.vtype, world.boat = "carbonrs", "bike", false
world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
world.veh_handle = "CARBONRS_HANDLE1"
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
world.lean = 0
world.ground_n = { 0, 0, 1 }
tick(40)
check(Presets.active_key() == "b:rider_far" and Config.format("cam_distance") == "18 ft" and Config.get("cam_fov") == 55,
	string.format("a motorcycle comes up on Rider far (%s, %s)", Presets.label(), Config.format("cam_distance")))
check(world.storage["camera_preset"] == "b:cinematic", "the saved global preset stays Cinematic chase on a motorcycle")
tick(40)
local bike_far = math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
check(bike_far > 4.6 and bike_far < 6.4, string.format("Rider far sits well back from the motorcycle (%.2f m)", bike_far))
world.vmodel, world.vtype = "sanchez", "bike"
world.veh_handle = "SANCHEZ_HANDLE01"
tick(40)
check(Presets.active_key() == "b:rider_far", "an off-road motorcycle comes up on Rider far")
world.vmodel, world.vtype = "bmx", "bicycle"
world.bbox = { -0.35, -1.1, -0.3, 0.35, 1.0, 1.3 }
world.veh_handle = "BMX_HANDLE_00001"
tick(40)
check(Presets.active_key() == "b:rider_far", string.format("a bicycle comes up on Rider far (%s)", tostring(Presets.active_key())))
local bmx_back = math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
tick(60)
bmx_back = math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
check(bmx_back > 4.3 and bmx_back < 6.4 and math.abs(world.cam.fov - 55) < 1.5 and math.abs(world.cam.pitch) < 2.5,
	string.format("a bicycle keeps the Rider far distance, lens and pitch (%.2f m, %.1f deg FOV, %.1f deg)", bmx_back, world.cam.fov, world.cam.pitch))
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
world.car.x, world.car.y = 0, 0
tick(50)
local bike_yaw = world.cam.yaw
local bicycle_peak = 0.0
for i = 1, 70 do
	local wag = math.rad(7) * math.sin(i * 0.35)
	world.fwd.x, world.fwd.y = -math.sin(wag), math.cos(wag)
	world.car.y += 10 / 60
	tick()
	bicycle_peak = math.max(bicycle_peak, math.abs(((world.cam.yaw - bike_yaw + 180) % 360) - 180))
end
check(bicycle_peak < 2.2, string.format("bicycle bar corrections leave the camera yaw straight (%.2f deg)", bicycle_peak))
world.fwd.x, world.fwd.y = 0, 1
tick(30)
world.vmodel, world.vtype = "eboost", "bike"
world.bbox = { -0.30, -0.85, -0.25, 0.30, 0.80, 1.55 }
world.veh_handle = "EBOOST_HANDLE001"
tick(40)
check(Scenarios.current() == "vehicle.scooter", "a Fan-E uses the Electric scooter body")
check(Presets.active_key() == "b:scooter" and Config.format("cam_distance") == "7 ft" and Config.get("cam_fov") == 62,
	string.format("an electric scooter comes up on Scooter (%s, %s)", Presets.label(), Config.format("cam_distance")))
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
world.car.x, world.car.y = 0, 0
tick(90)
local scooter_yaw = world.cam.yaw
local scooter_peak = 0.0
for i = 1, 70 do
	local wag = math.rad(7) * math.sin(i * 0.35)
	world.fwd.x, world.fwd.y = -math.sin(wag), math.cos(wag)
	world.car.y += 12 / 60
	tick()
	scooter_peak = math.max(scooter_peak, math.abs(((world.cam.yaw - scooter_yaw + 180) % 360) - 180))
end
check(scooter_peak < 2.8, string.format("scooter bar corrections leave the camera yaw straight (%.2f deg)", scooter_peak))
world.fwd.x, world.fwd.y = 0, 1
tick(30)
tick(40)
local scooter_back = math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
local scooter_up = world.cam.z - world.car.z
check(scooter_back > 1.7 and scooter_back < 2.7, string.format("Scooter sits close behind the electric scooter (%.2f m)", scooter_back))
check(scooter_up > 1.25 and scooter_up < 1.85, string.format("Scooter sits at helmet eye height (%.2f m)", scooter_up))
world.vmodel, world.vtype = "mobilityscooter", "bike"
world.veh_handle = "BOOMAZOOM_HANDL1"
tick(40)
check(Scenarios.current() == "vehicle.scooter", "a Boomazoom uses the Electric scooter body")
check(Presets.active_key() == "b:scooter", "a mobility scooter comes up on Scooter")
world.vmodel, world.vtype = "bmx", "bicycle"
world.bbox = { -0.35, -1.1, -0.3, 0.35, 1.0, 1.3 }
world.veh_handle = "BMX_HANDLE_00002"
tick(40)
check(Presets.active_key() == "b:rider_far", "a bicycle after the scooter comes up on Rider far")
world.vmodel, world.vtype = "carbonrs", "bike"
world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
world.veh_handle = "CARBONRS_HANDLE2"
tick(40)
check(Presets.active_key() == "b:rider_far", "getting back on a motorcycle comes up on Rider far again")
Presets.apply("b:street_chase")
tick(20)
check(Presets.active_key() == "b:street_chase" and world.storage["camera_preset"] ~= "b:street_chase",
	"a preset picked on the motorcycle is remembered for motorcycles and leaves the global look alone")
world.veh_handle = "CARBONRS_HANDLE4"
tick(40)
check(Presets.active_key() == "b:street_chase", string.format("another motorcycle comes up on the remembered preset (%s)", tostring(Presets.active_key())))
Presets.clear_class("vehicle.motorcycle")
world.veh_handle = "CARBONRS_HANDLE5"
tick(40)
check(Presets.active_key() == "b:rider_far", string.format("clearing the motorcycle assignment restores Rider far (%s)", tostring(Presets.active_key())))
world.vmodel, world.vtype = "stanier", "car"
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "VEH_HANDLE_00003"
tick(40)
check(Presets.active_key() == world.storage["camera_preset"], string.format("a car after the ride loads the global preset (%s)", tostring(Presets.active_key())))
Presets.apply("b:street_chase")
tick(10)
check(world.storage["camera_preset"] == "b:street_chase", "a preset picked on a car becomes the global look")
world.veh_handle = "VEH_HANDLE_00005"
tick(40)
check(Presets.active_key() == "b:street_chase", "the next car loads that global look")
Presets.apply("b:cinematic")
world.vmodel, world.vtype = "carbonrs", "bike"
world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
world.veh_handle = "CARBONRS_HANDLE3"
tick(40)
world.in_vehicle = false
tick(10)
world.in_vehicle = true
world.vmodel, world.vtype = "stanier", "car"
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "VEH_HANDLE_00004"
tick(40)
check(Presets.active_key() == "b:cinematic" and math.abs(Config.get("cam_distance") - 7.5) < 0.01,
	string.format("leaving the motorcycle restores Cinematic chase (%s, %.1f m)", Presets.label(), Config.get("cam_distance")))
