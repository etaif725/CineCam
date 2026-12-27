-- Jet ski: the rider sits above the vehicle
start_driving()

world.bbox = { -0.6, -1.5, -0.3, 0.6, 1.5, 0.8 }
world.veh_handle = "JETSKI_HANDLE_01"
world.boat = true
world.rider = true
tick(2) -- boat category loads first
Presets.apply("b:street_chase")
tick(150)
check(behind() > 1.5 + 0.62 and world.cam.z - world.car.z > 1.5 and cam_clear(),
	string.format("the camera is not pulled into the rider (%.1f m back, %.1f m up)", behind(), world.cam.z - world.car.z))
local ski_yaw = world.cam.yaw
for _ = 1, 90 do
	world.car.y -= 2 / 60 -- drifting backwards on the water
	tick()
end
check(math.abs(((world.cam.yaw - ski_yaw + 180) % 360) - 180) < 5, "no reverse flip on a jet ski drifting backwards")
world.rider = false
world.boat = false
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "VEH_HANDLE_00001"
Presets.reset_to_default()
tick(120)
