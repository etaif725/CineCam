-- Body framing for every preset
local Scenarios_ = require("cinecam_scenarios")
local Vehicles_ = require("cinecam_vehicles")
start_driving()

local Presets_ = require("cinecam_presets")
local Config_ = require("cinecam_config")
world.in_vehicle = true
if not world.cam.rendering then
	press(0x72)
end
tick(30)
check(world.cam.rendering, "CineCam is rendering for body framing: " .. require("cinecam_camera").status())
local function chase_back(): number
	return math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
end
local function chase_up(): number
	return world.cam.z - world.car.z
end
local frame_bodies = {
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
local builtin_keys = {
	"b:coil_v15",
	"b:street_chase",
	"b:rider_close",
	"b:rider_far",
	"b:scooter",
	"b:cinematic",
	"b:fly_drone",
	"b:fly_drone_dyn",
	"b:chopper_chase",
}
Config_.set("drunk_enabled", false)
Scenarios_.clear_pin()
world.boxes = {}
world.rider = false
local frame_fail = 0
for pi, key in builtin_keys do
	Presets_.apply(key)
	local dist, height, pitch, fov = Config_.get("cam_distance"), Config_.get("cam_height"), Config_.get("cam_pitch"), Config_.get("cam_fov")
	for i, body in frame_bodies do
		world.vmodel = body.model
		world.vtype = body.vtype
		world.vclass = 1
		world.boat = body.vtype == "boat"
		world.bbox = body.box
		world.veh_handle = string.format("FB%02d%02d%010d", pi, i, 0)
		tick(50)
		if Presets_.active_key() ~= key then
			-- The ride borrowed its own look first. Give the glide back time to land.
			Presets_.apply(key)
			tick(90)
		end
		local outside = cam_clear()
		local framed = car_in_frame(0.02)
		local held = Presets_.active_key() == key
			and math.abs(Config_.get("cam_distance") - dist) < 0.01
			and math.abs(Config_.get("cam_height") - height) < 0.01
			and math.abs(Config_.get("cam_pitch") - pitch) < 0.01
			and math.abs(Config_.get("cam_fov") - fov) < 0.01
		if not (outside and framed and held) then
			frame_fail += 1
			check(false, string.format("%s on %s stays framed (%s, in frame %s, preset held %s)", Presets_.label(), body.name, cam_report(), tostring(framed), tostring(held)))
		end
	end
end
check(frame_fail == 0, string.format("every built-in preset frames all 21 bodies (%d misses)", frame_fail))

world.vmodel, world.vtype, world.boat = "stanier", "car", false
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "FRAMESEDAN_00001"
Presets_.clear_classes()
Presets_.apply("b:cinematic")
tick(50)
local sedan_back, sedan_up = chase_back(), chase_up()
world.vmodel, world.vtype = "carbonrs", "bike"
world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
world.veh_handle = "FRAMEBIKE_000001"
Presets_.clear_class("vehicle.motorcycle")
tick(50)
check(Presets_.active_key() == "b:rider_far", "a motorcycle comes up on Rider far from Cinematic chase")
Presets_.apply("b:cinematic")
tick(50)
check(chase_back() < sedan_back - 1.0, string.format("Cinematic chase sits closer on a motorcycle (%.1f m vs sedan %.1f m)", chase_back(), sedan_back))
check(car_in_frame(0.02), string.format("and the motorcycle stays in the shot (%s)", cam_report()))
check(math.abs(Config_.get("cam_distance") - 7.5) < 0.01 and Presets_.active_key() == "b:cinematic", "the motorcycle shot keeps the Cinematic chase preset values")

Presets_.apply("b:rider_close")
tick(50)
local rider_back = chase_back()
check(math.abs(rider_back - 9 / 3.28084) < 0.7, string.format("Rider close stays at the Rider framing on a motorcycle (%.2f m)", rider_back))
check(rider_back > (9 / 3.28084) * 0.70, string.format("Rider close is not pulled in again by the motorcycle profile (%.2f m)", rider_back))
check(math.abs((world.cam.z - world.car.z) - 4 / 3.28084) < 0.25, string.format("Rider close keeps its low motorcycle height (%.2f m)", world.cam.z - world.car.z))
check(math.abs(world.cam.fov - 45) < 1.5, string.format("Rider close keeps its motorcycle lens (%.1f deg)", world.cam.fov))
Presets_.apply("b:rider_far")
tick(50)
check(math.abs(world.cam.fov - 55) < 1.5, string.format("Rider far keeps its motorcycle lens (%.1f deg)", world.cam.fov))
check(math.abs(world.cam.pitch) < 1.5, string.format("Rider far keeps its level motorcycle pitch (%.1f deg)", world.cam.pitch))
check(math.abs((world.cam.z - world.car.z) - 4.5 / 3.28084) < 0.25, string.format("Rider far keeps its low motorcycle height (%.2f m)", world.cam.z - world.car.z))
Presets_.apply("b:street_chase")
tick(50)
local street_back = chase_back()
check(math.abs(street_back - 4.0) < 0.35, string.format("Street chase keeps its span on a motorcycle (%.2f m)", street_back))
check(math.abs(world.cam.pitch - (-13)) < 1.5, string.format("Street chase keeps its motorcycle pitch (%.1f deg)", world.cam.pitch))
check(math.abs(world.cam.fov - 80) < 1.5, string.format("Street chase keeps its motorcycle lens (%.1f deg)", world.cam.fov))

world.vmodel, world.vtype = "aphid", "car"
world.bbox = { -0.9, -2.0, -0.45, 0.9, 1.9, 1.35 }
world.veh_handle = "FRAMECOMP_000001"
Presets_.apply("b:cinematic")
tick(50)
check(chase_back() < sedan_back - 0.4, string.format("a compact sits closer than a sedan on Cinematic chase (%.1f m vs %.1f m)", chase_back(), sedan_back))

world.vmodel, world.vtype, world.boat = "stanier", "car", false
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "FRAMESEDAN_00002"
world.storage["camera_presets"] = {}
Presets_.load()
Presets_.apply("b:cinematic")
tick(40)
local saved_ok = Presets_.save_new("Body fit")
world.vmodel, world.vtype = "carbonrs", "bike"
world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
world.veh_handle = "FRAMEBIKE_000002"
Presets_.clear_class("vehicle.motorcycle")
tick(50)
check(Presets_.active_key() == "b:rider_far", "a custom look still comes up on Rider far on a motorcycle")
Presets_.apply("u:1")
tick(50)
check(saved_ok and chase_back() < 6.2 and math.abs(Config_.get("cam_distance") - 7.5) < 0.01, string.format("a custom preset adapts on a motorcycle without rewriting the saved distance (%.1f m)", chase_back()))
Presets_.delete_active()

world.vmodel, world.vtype = "stanier", "car"
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "FRAMESEDAN_00003"
Presets_.apply("b:cinematic")
tick(50)
local before_pin = chase_back()
world.vmodel, world.vtype = "carbonrs", "bike"
world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
world.veh_handle = "FRAMEPINBK_00001"
Scenarios_.pin_current("vehicle.motorcycle")
Presets_.clear_class("vehicle.motorcycle")
tick(50)
check(Presets_.active_key() == "b:rider_far", "pinning a motorcycle comes up on Rider far")
Presets_.apply("b:cinematic")
tick(40)
check(chase_back() < before_pin - 1.0 and Presets_.active_key() == "b:cinematic" and math.abs(Config_.get("cam_distance") - 7.5) < 0.01, string.format("Pin this vehicle reframes as a motorcycle and keeps Cinematic chase (%.1f m)", chase_back()))
Scenarios_.clear_pin()
tick(40)

Presets_.apply("b:cinematic")
tick(30)
local unit = if Config_.measurement_system() == "imperial" then " ft" else " m"
check(string.find(require("cinecam_camera").status(), unit .. " back", 1, true) ~= nil, "Debug camera status reports the adapted chase distance: " .. require("cinecam_camera").status())

local catalog_pose_miss = 0
for i, name in Vehicles_.names() do
	local body = Vehicles_.body_for_name(name)
	world.vmodel = name
	world.vtype = type_for(body or "sedan")
	world.vclass = 1
	world.boat = body == "boat"
	local box = if body == "boat" then { -1.2, -3.4, -0.4, 1.2, 3.2, 1.6 }
		elseif body == "aircraft" then { -2.0, -4.0, -0.6, 2.0, 4.0, 2.4 }
		elseif body == "large" then { -1.3, -4.2, -0.6, 1.3, 3.8, 3.2 }
		elseif body == "suv" or body == "pickup" or body == "van" or body == "offroad" then { -1.15, -2.7, -0.55, 1.15, 2.6, 1.95 }
		elseif body == "scooter" then { -0.30, -0.85, -0.25, 0.30, 0.80, 1.55 }
		elseif body == "motorcycle" or body == "offroad_motorcycle" or body == "bicycle" or body == "quad" then { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
		else { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	-- Same class, different hulls: some models sit taller or longer than the class default.
	if i % 3 == 0 then
		box[6] += 0.45
	elseif i % 3 == 1 then
		box[2] -= 0.35
		box[5] += 0.25
	end
	world.bbox = box
	world.veh_handle = string.format("POSEHNDL%08d", i)
	tick(50)
	if Vehicles_.vanilla_only(name, 1, false, false, false) then
		check(not world.cam.rendering, name .. " does not reclaim the screen")
		continue
	end
	if Presets_.active_key() ~= "b:cinematic" then
		Presets_.apply("b:cinematic")
		tick(40)
	end
	if not cam_clear() or not car_in_frame(0.02) or not body_in_frame(0.04) or Presets_.active_key() ~= "b:cinematic" then
		catalog_pose_miss += 1
		check(false, string.format("%s Cinematic chase stays outside the body (clear %s, body %s, %s)", name, tostring(cam_clear()), tostring(body_in_frame(0.04)), cam_report()))
	end
end
check(catalog_pose_miss == 0, string.format("every VISE model stays framed on Cinematic chase (%d misses)", catalog_pose_miss))
