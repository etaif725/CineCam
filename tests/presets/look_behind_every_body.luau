-- Look behind on every body and preset
start_driving()

local rs_presets = { "b:coil_v15", "b:street_chase", "b:rider_close", "b:rider_far", "b:scooter", "b:cinematic", "b:fly_drone", "b:fly_drone_dyn", "b:chopper_chase", "b:low_tight" }
local rs_bodies = {
	{ name = "super", model = "ragno", vtype = "car", box = { -1.0, -2.35, -0.45, 1.0, 2.3, 1.25 } },
	{ name = "sports", model = "akane", vtype = "car", box = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.35 } },
	{ name = "sports_classic", model = "infernus2", vtype = "car", box = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 } },
	{ name = "muscle", model = "buffalo", vtype = "car", box = { -1.05, -2.4, -0.5, 1.05, 2.35, 1.4 } },
	{ name = "coupe", model = "zion2", vtype = "car", box = { -0.95, -2.25, -0.45, 0.95, 2.2, 1.35 } },
	{ name = "compact", model = "aphid", vtype = "car", box = { -0.9, -2.0, -0.45, 0.9, 1.9, 1.35 } },
	{ name = "sedan", model = "stanier", vtype = "car", box = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 } },
	{ name = "suv", model = "baller2", vtype = "car", box = { -1.15, -2.7, -0.55, 1.15, 2.6, 1.95 } },
	{ name = "pickup", model = "bison", vtype = "car", box = { -1.15, -2.9, -0.55, 1.15, 2.8, 1.9 } },
	{ name = "van", model = "speedo", vtype = "car", box = { -1.15, -2.8, -0.55, 1.15, 2.7, 2.25 } },
	{ name = "offroad", model = "kamacho", vtype = "car", box = { -1.15, -2.7, -0.55, 1.15, 2.6, 1.95 } },
	{ name = "buggy", model = "bandito", vtype = "car", box = { -0.9, -1.8, -0.4, 0.9, 1.7, 1.25 } },
	{ name = "cart", model = "caddy", vtype = "car", box = { -0.7, -1.5, -0.35, 0.7, 1.4, 1.35 } },
	{ name = "quad", model = "blazer4", vtype = "quad", box = { -0.6, -1.3, -0.35, 0.6, 1.2, 1.15 } },
	{ name = "motorcycle", model = "carbonrs", vtype = "bike", box = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 } },
	{ name = "offroad_motorcycle", model = "sanchez", vtype = "bike", box = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 } },
	{ name = "scooter", model = "eboost", vtype = "bike", box = { -0.30, -0.85, -0.25, 0.30, 0.80, 1.55 } },
	{ name = "bicycle", model = "bmx", vtype = "bicycle", box = { -0.35, -1.1, -0.3, 0.35, 1.0, 1.3 } },
	{ name = "large", model = "bus2", vtype = "car", box = { -1.3, -4.2, -0.6, 1.3, 3.8, 3.2 } },
	{ name = "boat", model = "dinghy", vtype = "boat", box = { -1.2, -3.4, -0.4, 1.2, 3.2, 1.6 } },
	{ name = "aircraft", model = "maverick", vtype = "heli", box = { -2.0, -4.0, -0.6, 2.0, 4.0, 2.4 } },
}
local rs_miss = 0
Presets.clear_classes()
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
for pi, key in rs_presets do
	for bi, body in rs_bodies do
		world.vmodel, world.vtype, world.boat = body.model, body.vtype, body.vtype == "boat"
		world.bbox = body.box
		world.veh_handle = string.format("RSLOOK%02d%02d%06d", pi, bi, 0)
		Presets.apply(key)
		tick(40)
		if Presets.active_key() ~= key then
			Presets.apply(key)
			tick(20)
		end
		local base = world.cam.yaw
		world.pads.RS = true
		tick(3)
		local cut = yaw_off(base) > 160 and world.cam.y > world.car.y and cam_clear()
		world.pads.RS = nil
		tick(1)
		local back = yaw_off(base) < 15 and world.cam.y < world.car.y
		if not (cut and back) then
			rs_miss += 1
			check(false, string.format("%s on a %s cuts to the rear view on RS (cut %s, back %s, yaw %.0f)", Presets.label(), body.name, tostring(cut), tostring(back), yaw_off(base)))
		end
	end
end
check(rs_miss == 0, string.format("RS looks behind on every body and preset (%d misses)", rs_miss))
world.vmodel, world.vtype, world.boat = "dinghy", "boat", true
world.bbox = { -1.2, -3.4, -0.4, 1.2, 3.2, 1.6 }
world.veh_handle = "RSBOATBACK_00001"
Presets.apply("b:rider_close")
tick(40)
for _ = 1, 20 do
	back_up(2)
	tick()
end
world.pads.RS = true
tick(40)
check(world.cam.rendering and yaw_off(car_yaw_deg()) > 160 and world.cam.y > world.car.y, string.format("RS looks behind on a boat drifting backwards (%.0f deg)", yaw_off(car_yaw_deg())))
world.pads.RS = nil
tick(1)
world.vmodel, world.vtype, world.boat = "stanier", "car", false
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "VEH_HANDLE_00001"
Presets.reset_to_default()
tick(40)
