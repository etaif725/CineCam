-- Catalog, class fallback, preset hold and collision on every body
start_driving("auto")

-- Auto mode starts the camera on a fresh entry.
world.in_vehicle = false
tick(5)
world.in_vehicle = true
world.vmodel, world.vtype, world.boat = "stanier", "car", false
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "VEH_HANDLE_00001"
tick(20)
check(world.cam.rendering, "CineCam is rendering for catalog and collision checks: " .. require("cinecam_camera").status())
local Vehicles_ = require("cinecam_vehicles")
local Scenarios_ = require("cinecam_scenarios")
local function handle_for(i: number): string
	return string.format("MDLHANDLE_%06d", i)
end
check(Vehicles_.count() == 329, string.format("the VISE catalog has every base model (%d)", Vehicles_.count()))
local catalog_miss = 0
for i, name in Vehicles_.names() do
	local body = Vehicles_.body_for_name(name)
	world.vmodel = name
	world.vtype = type_for(body or "sedan")
	world.vclass = 1
	world.boat = body == "boat"
	world.bbox = if body == "boat" then { -1.2, -3.4, -0.4, 1.2, 3.2, 1.6 }
		elseif body == "aircraft" then { -2.0, -4.0, -0.6, 2.0, 4.0, 2.4 }
		elseif body == "large" then { -1.3, -4.2, -0.6, 1.3, 3.8, 3.2 }
		elseif body == "suv" or body == "pickup" or body == "van" or body == "offroad" then { -1.15, -2.7, -0.55, 1.15, 2.6, 1.95 }
		elseif body == "scooter" then { -0.30, -0.85, -0.25, 0.30, 0.80, 1.55 }
		elseif body == "motorcycle" or body == "offroad_motorcycle" or body == "bicycle" or body == "quad" then { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
		else { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = handle_for(i)
	tick(3)
	if Vehicles_.vanilla_only(name, 1, false, false, false) then
		check(not world.cam.exists, name .. " is left to vanilla by model hash")
	elseif Scenarios_.current() ~= Vehicles_.category_id(body) then
		catalog_miss += 1
		check(false, string.format("%s resolved to %s, expected %s", name, Scenarios_.current(), tostring(body)))
	end
end
check(catalog_miss == 0, string.format("every VISE model resolves to the expected body (%d misses)", catalog_miss))

world.vmodel = nil
world.boat = false
local class_expect = {
	[0] = "vehicle.compact",
	[1] = "vehicle.sedan",
	[2] = "vehicle.suv",
	[3] = "vehicle.coupe",
	[4] = "vehicle.muscle",
	[5] = "vehicle.sports_classic",
	[6] = "vehicle.sports",
	[7] = "vehicle.super",
	[8] = "vehicle.motorcycle",
	[9] = "vehicle.offroad",
	[10] = "vehicle.large",
	[11] = "vehicle.large",
	[12] = "vehicle.van",
	[13] = "vehicle.bicycle",
	[14] = "vehicle.boat",
	[15] = "vehicle.aircraft",
	[16] = "vehicle.aircraft",
	[17] = "vehicle.large",
	[18] = "vehicle.sedan",
	[19] = "vehicle.large",
	[20] = "vehicle.large",
	[21] = "vehicle.large",
	[22] = "vehicle.buggy",
	[23] = "vehicle.cart",
	[29] = "vehicle.pickup",
}
for class_id = 0, 29 do
	world.vclass = class_id
	world.vtype = if class_id == 8 then "bike" elseif class_id == 13 then "bicycle" elseif class_id == 14 then "boat" elseif class_id == 15 then "heli" elseif class_id == 16 then "plane" else "car"
	world.boat = class_id == 14
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = string.format("CLASSHANDLE_%04d", class_id)
	tick(3)
	local want = class_expect[class_id] or "vehicle.sedan"
	if class_id == 10 or class_id == 16 or class_id == 20 then
		check(not world.cam.exists, "unsupported add-on class stays vanilla: " .. class_id)
	else
		check(Scenarios_.current() == want, string.format("class %d falls back to %s (%s)", class_id, want, Scenarios_.current()))
	end
end

Presets.clear_classes()
local hold_presets = { "b:cinematic", "b:street_chase", "b:low_tight" }
local hold_rides = {
	{ model = "stanier", body = "sedan", box = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 } },
	{ model = "baller2", body = "suv", box = { -1.15, -2.7, -0.55, 1.15, 2.6, 1.95 } },
	{ model = "bison", body = "pickup", box = { -1.15, -2.9, -0.55, 1.15, 2.8, 1.9 } },
	{ model = "carbonrs", body = "motorcycle", box = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 } },
	{ model = "eboost", body = "scooter", box = { -0.30, -0.85, -0.25, 0.30, 0.80, 1.55 } },
	{ model = "dinghy", body = "boat", box = { -1.2, -3.4, -0.4, 1.2, 3.2, 1.6 } },
	{ model = "bus2", body = "large", box = { -1.3, -4.2, -0.6, 1.3, 3.8, 3.2 } },
}
for _, key in hold_presets do
	Presets.clear_classes()
	Presets.apply(key)
	local dist, height, pitch, fov = Config.get("cam_distance"), Config.get("cam_height"), Config.get("cam_pitch"), Config.get("cam_fov")
	for i, ride in hold_rides do
		world.vmodel = ride.model
		world.vtype = type_for(ride.body)
		world.vclass = 1
		world.boat = ride.body == "boat"
		world.bbox = ride.box
		world.veh_handle = string.format("HOLDHNDL%08d", i + string.byte(key, 3) * 10)
		tick(8)
		if ride.model == "dinghy" or ride.model == "carbonrs" or ride.model == "eboost" then
			Presets.clear_class(if ride.model == "dinghy" then "vehicle.boat" elseif ride.model == "carbonrs" then "vehicle.motorcycle" else "vehicle.scooter")
			tick(8)
		end
		if ride.model == "dinghy" then
			check(Presets.active_key() == "b:rider_close", string.format("a dinghy comes up on Rider close from %s", key))
			Presets.apply(key)
			tick(8)
		end
		if ride.model == "carbonrs" then
			check(Presets.active_key() == "b:rider_far", string.format("a motorcycle comes up on Rider far from %s", key))
			Presets.apply(key)
			tick(8)
		end
		if ride.model == "eboost" then
			check(Presets.active_key() == "b:scooter", string.format("an electric scooter comes up on Scooter from %s", key))
			Presets.apply(key)
			tick(8)
		end
		check(
			math.abs(Config.get("cam_distance") - dist) < 0.01
				and math.abs(Config.get("cam_height") - height) < 0.01
				and math.abs(Config.get("cam_pitch") - pitch) < 0.01
				and math.abs(Config.get("cam_fov") - fov) < 0.01
				and Presets.active_key() == key,
			string.format("%s stays put on a %s", Presets.label(), ride.body)
		)
	end
end

local bodies = {
	{ name = "compact", model = "aphid", box = { -0.9, -2.0, -0.45, 0.9, 1.9, 1.35 } },
	{ name = "sedan", model = "stanier", box = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 } },
	{ name = "suv", model = "baller2", box = { -1.15, -2.7, -0.55, 1.15, 2.6, 1.95 } },
	{ name = "pickup", model = "bison", box = { -1.15, -2.9, -0.55, 1.15, 2.8, 1.9 } },
	{ name = "van", model = "speedo", box = { -1.15, -2.8, -0.55, 1.15, 2.7, 2.25 } },
	{ name = "motorcycle", model = "carbonrs", box = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 } },
	{ name = "scooter", model = "eboost", box = { -0.30, -0.85, -0.25, 0.30, 0.80, 1.55 } },
	{ name = "quad", model = "blazer4", box = { -0.6, -1.3, -0.35, 0.6, 1.2, 1.15 } },
	{ name = "boat", model = "dinghy", box = { -1.2, -3.4, -0.4, 1.2, 3.2, 1.6 } },
	{ name = "large", model = "bus2", box = { -1.3, -4.2, -0.6, 1.3, 3.8, 3.2 } },
	{ name = "aircraft", model = "maverick", box = { -2.0, -4.0, -0.6, 2.0, 4.0, 2.4 } },
}
Presets.apply("b:cinematic")
world.speed = 0
tick(40)
local TRAFFIC = "TRAFFIC_BODY_001"
world.entity_types[TRAFFIC] = 2
world.ent_bbox[TRAFFIC] = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
for i, body in bodies do
	world.vmodel = body.model
	world.vtype = type_for(body.name)
	world.boat = body.name == "boat"
	world.bbox = body.box
	world.veh_handle = string.format("BODYHANDLE_%05d", i)
	world.boxes = {}
	tick(50)
	local settled = math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
	local preset = Presets.active_key()
	local dist = Config.get("cam_distance")
	local c = world.car
	world.boxes = { { c.x - 30, c.y - 6.2, c.z - 5, c.x + 30, c.y - 6.0, c.z + 120 } }
	tick(40)
	check(car_in_frame() and cam_clear(), string.format("%s: wall behind keeps the car in shot (%s)", body.name, cam_report()))
	world.boxes = { { c.x - 30, c.y - 2.8, c.z - 5, c.x + 30, c.y - 2.6, c.z + 120 } }
	tick(40)
	check(cam_clear() and car_in_frame(), string.format("%s: wall at the bumper stays out of the mesh (%s)", body.name, cam_report()))
	local ceil_z = c.z + math.max(2.3, body.box[6] + 0.45)
	world.boxes = { { c.x - 30, c.y - 30, ceil_z, c.x + 30, c.y + 30, ceil_z + 0.3 } }
	tick(80)
	check(world.cam.z < ceil_z and car_in_frame(), string.format("%s: a ceiling keeps the camera under it (%s)", body.name, cam_report()))
	world.boxes = { { c.x - 30, c.y - 4.2, c.z - 5, c.x + 30, c.y - 4.0, c.z + 0.9 } }
	tick(40)
	check(car_visible() and cam_clear(), string.format("%s: a low barrier does not hide the car (%s)", body.name, cam_report()))
	world.boxes = { { c.x - 1.1, c.y - 5.4, c.z - 0.5, c.x + 1.1, c.y - 3.2, c.z + 1.6, TRAFFIC } }
	tick(90)
	local after_pass = math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
	check(after_pass > settled - 0.8, string.format("%s: a passing car does not collapse the boom (%.1f m, settled %.1f m)", body.name, after_pass, settled))
	world.type_fail = true
	tick(20)
	local after_fail = math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
	check(after_fail > settled - 0.8, string.format("%s: a failed entity-type read still passes traffic (%.1f m)", body.name, after_fail))
	world.type_fail = false
	world.boxes = { { c.x - 1.05, c.y - 2.5, c.z - 0.5, c.x + 1.05, c.y - 0.4, c.z + 1.5, TRAFFIC } }
	tick(20)
	-- Traffic passes through the boom. A lens set below the car's own roof can sit inside
	-- a car that has crashed into the tail, so only the framing is checked there.
	local low_shot = world.cam.z - c.z < body.box[6]
	check((low_shot or cam_clear()) and car_in_frame(), string.format("%s: overlapping traffic does not shove the lens into the mesh (%s)", body.name, cam_report()))
	world.boxes = { { c.x + 0.9, c.y - 2.4, c.z - 0.5, c.x + 2.2, c.y + 2.2, c.z + 1.5, TRAFFIC } }
	tick(20)
	check(cam_clear() and car_in_frame(), string.format("%s: a flank scrape keeps the car in frame (%s)", body.name, cam_report()))
	world.fwd.z = 0.18
	world.boxes = { { c.x - 1.1, c.y + 2.0, c.z - 0.4, c.x + 1.1, c.y + 3.6, c.z + 1.5, TRAFFIC } }
	tick(20)
	check(cam_clear() and car_in_frame(), string.format("%s: a rear-end bump keeps the lens outside the body (%s)", body.name, cam_report()))
	world.fwd.z = 0
	world.boxes = {}
	tick(80)
	local recovered = math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
	check(math.abs(recovered - settled) < 1.2, string.format("%s: the camera eases back without a snap (%.1f m, settled %.1f m)", body.name, recovered, settled))
	check(world.lod[world.veh_handle] == nil or world.lod[world.veh_handle] == world.lod_default, string.format("%s: LOD stays with the game after the hits (%s)", body.name, tostring(world.lod[world.veh_handle])))
	check(Presets.active_key() == preset and math.abs(Config.get("cam_distance") - dist) < 0.01, body.name .. ": the chosen preset is unchanged after collision")
end

local BAD = "BADHANDLE_000001"
world.invalid_handles[BAD] = true
world.ent_bbox[BAD] = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.vmodel = "stanier"
world.vtype = "car"
world.boat = false
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "VEH_HANDLE_00001"
tick(40)
local clear_back = world.car.y - world.cam.y
world.boxes = { { world.car.x - 1.1, world.car.y - 5.2, world.car.z - 0.5, world.car.x + 1.1, world.car.y - 3.0, world.car.z + 1.6, BAD } }
tick(30)
check(world.car.y - world.cam.y > clear_back - 0.8, string.format("an invalid hit handle next to the car is not treated as a wall (%.1f m)", world.car.y - world.cam.y))
world.boxes = {}
world.invalid_handles[BAD] = nil
