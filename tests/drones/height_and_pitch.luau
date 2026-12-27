-- Drone height and pitch sliders
start_driving()

world.vmodel, world.vtype, world.boat = "stanier", "car", false
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "DRONESLIDER_0001"
world.vmodel, world.vtype, world.boat = "stanier", "car", false
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
world.car.x, world.car.y, world.car.z = 0, 0, 30
world.boxes = {}
world.speed = 0
Config.set("drunk_enabled", false)
for _, key in { "b:fly_drone", "b:fly_drone_dyn", "b:chopper_chase" } do
	Presets.apply(key)
	tick(220)
	local h0 = world.cam.z - world.car.z
	local p0 = world.cam.pitch
	local base_h = Config.get("cam_height")
	local base_p = Config.get("cam_pitch")
	if key == "b:fly_drone" or key == "b:fly_drone_dyn" then
		Config.set("cam_height", 9.0)
		tick(220)
		h0 = world.cam.z - world.car.z
		Config.set("cam_height", base_h)
		tick(220)
		local h1 = world.cam.z - world.car.z
		check(h1 < h0 - 0.8, string.format("Flying drone height slider lowers the shot (%.2f -> %.2f m)", h0, h1))
		Config.set("cam_height", 0.75)
		tick(160)
		local low_h = world.cam.z - world.car.z
		check(low_h > world.bbox[6] + 0.2, string.format("%s low Height still clears the roof (%.2f m)", Presets.label(), low_h))
		check(low_h < 2.05, string.format("%s follows its own low Height instead of a fixed floor (%.2f m)", Presets.label(), low_h))
	else
		Config.set("cam_height", math.max(0.75, base_h - 2.0))
		tick(220)
		local h1 = world.cam.z - world.car.z
		check(h1 < h0 - 0.8, string.format("%s height slider lowers the shot (%.2f -> %.2f m)", Presets.label(), h0, h1))
		if key == "b:chopper_chase" then
			local p_h = world.cam.pitch
			check(math.abs(p_h - p0) < 4, string.format("%s height slider keeps the lens pitch (%.1f -> %.1f deg)", Presets.label(), p0, p_h))
		end
		if key == "b:chopper_chase" then
			check(h1 >= 85 / 3.28084 - 0.25 and h0 <= 115 / 3.28084 + 0.25, string.format("Chopper chase height stays inside 85 to 115 ft (%.2f -> %.2f m)", h0, h1))
		end
	end
	Config.set("cam_height", base_h)
	tick(120)
	Config.set("cam_pitch", math.min(0, base_p + 10))
	tick(100)
	local p1 = world.cam.pitch
	check(p1 > p0 + 6, string.format("%s pitch slider tilts the lens (%.1f -> %.1f deg)", Presets.label(), p0, p1))
	Config.set("cam_pitch", base_p)
	tick(40)
end
