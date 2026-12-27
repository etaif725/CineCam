-- Flying drone and chopper chase
start_driving()

world.vmodel, world.vtype, world.boat = "stanier", "car", false
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "FLIGHTSEDAN_0001"
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
world.car.x, world.car.y, world.car.z = 0, 0, 30
world.boxes = {}
Config.set("drunk_enabled", false)
world.lod_scale, world.veh_lod_mul = nil, nil
Presets.apply("b:fly_drone")
tick(90)
check(Presets.active_key() == "b:fly_drone" and math.abs(Config.get("cam_distance") - 6.5) < 0.01, "Flying drone keeps its preset values")
check(world.cam.y < world.car.y - 4.0, string.format("Flying drone starts behind the car (%.1f m)", world.car.y - world.cam.y))
check(car_in_frame(0.04) and cam_clear(), string.format("Flying drone keeps the parked car in frame (%s)", cam_report()))
check(world.cam.pitch > -22 and world.cam.pitch < -6, string.format("Flying drone looks down the road, not at the roof (%.1f deg)", world.cam.pitch))
check(world.hd == nil and world.stream_focus == nil, "Flying drone leaves streaming to the game")
check(world.stream_frustum == nil or world.stream_frustum[1] == false, "Flying drone leaves the streaming view to the game")
check(world.far_draw == false, "Flying drone does not force far vehicles (frame cost)")
check(string.find(require("cinecam_camera").status(), "stream game", 1, true) ~= nil, "Debug reports the game streams Flying drone: " .. require("cinecam_camera").status())
local drone_up0 = world.cam.z - world.car.z
check(drone_up0 > 1.9 and drone_up0 < 3.0, string.format("Flying drone rests just over the roof, under signs and decks (%.2f m)", drone_up0))
local road_ok = truth_project(world.car.x, world.car.y + 16, world.car.z + 0.4)
check(road_ok, "Flying drone keeps the road ahead in the parked shot")
local drone_rest = world.cam.z - world.car.z
local drone_fov_rest = world.cam.fov
local drone_fast = drone_rest
for _ = 1, 220 do
	world.car.y += 36 / 60
	tick()
	drone_fast = math.max(drone_fast, world.cam.z - world.car.z)
end
check(math.abs(drone_fast - drone_rest) < 0.35, string.format("Flying drone keeps its height as speed rises (%.2f -> %.2f m)", drone_rest, drone_fast))
local straight_ahead = -math.huge
local lift_min, lift_max = math.huge, -math.huge
local lift_step = 0.0
local prev_up = world.cam.z - world.car.z
for _ = 1, 280 do
	world.car.y += 38 / 60
	tick()
	straight_ahead = math.max(straight_ahead, world.cam.y - world.car.y)
	local up = world.cam.z - world.car.z
	lift_min = math.min(lift_min, up)
	lift_max = math.max(lift_max, up)
	lift_step = math.max(lift_step, math.abs(up - prev_up))
	prev_up = up
end
check(straight_ahead < -2.0, string.format("Flying drone stays behind on a fast straight (%.1f m along)", straight_ahead))
check(lift_max - lift_min < 0.2, string.format("Flying drone holds a steady height on flat asphalt (%.2f m)", lift_max - lift_min))
check(lift_step < 0.18, string.format("and that lift never jumps (%.3f m)", lift_step))
check(car_in_frame(0.05), string.format("and the car stays in the straight shot (%s)", cam_report()))
check(world.cam.pitch > -22, string.format("Flying drone still looks down the road at speed (%.1f deg)", world.cam.pitch))
check(world.cam.z - world.car.z < 9.0, string.format("Flying drone stays in a road shot, not overhead (%.1f m up)", world.cam.z - world.car.z))
check(world.cam.z - world.car.z > 1.9, string.format("Flying drone stays off the road on a fast straight (%.1f m up)", world.cam.z - world.car.z))
check(lift_max < 3.1, string.format("Flying drone never climbs into the sign band at speed (%.2f m up)", lift_max))
check(world.lod_scale == nil, string.format("Flying drone leaves the LOD scale alone (%s)", tostring(world.lod_scale)))
check(world.veh_lod_mul == nil, string.format("Flying drone leaves the vehicle LOD multiplier alone (%s)", tostring(world.veh_lod_mul)))
check(truth_project(world.car.x + world.fwd.x * 18, world.car.y + world.fwd.y * 18, world.car.z + 0.4), "and the road ahead stays in the fast straight shot")
check(math.abs(world.cam.fov - drone_fov_rest) > 0.4, string.format("Flying drone zooms as the shot changes (%.1f -> %.1f)", drone_fov_rest, world.cam.fov))
check(Config.get("drone_autozoom") == true and Config.get("drone_fov_min") == 48 and Config.get("drone_fov_max") == 82, "drone zoom limits start at 48 and 82")
Config.set("drone_fov_min", 60)
Config.set("drone_fov_max", 64)
tick(40)
check(world.cam.fov >= 59.5 and world.cam.fov <= 64.5, string.format("Flying drone stays inside the zoom limits (%.1f deg)", world.cam.fov))
Config.set("drone_autozoom", false)
tick(50)
local held_fov = world.cam.fov
for _ = 1, 80 do
	world.car.y += 30 / 60
	tick()
end
check(math.abs(world.cam.fov - held_fov) < 1.2, string.format("drone auto-zoom off holds the lens (%.1f -> %.1f)", held_fov, world.cam.fov))
Config.reset("drone_autozoom")
Config.reset("drone_fov_min")
Config.reset("drone_fov_max")
world.fwd.x, world.fwd.y = 0, 1
tick(40)
local straight_fov = world.cam.fov
for _ = 1, 90 do
	world.car.y += 34 / 60
	tick()
end
local fast_fov = world.cam.fov
check(fast_fov > straight_fov + 0.3, string.format("a fast straight opens the drone lens (%.1f -> %.1f)", straight_fov, fast_fov))
local turn_fov = fast_fov
for i = 1, 70 do
	local a = math.rad(70) * i / 70
	world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
	world.car.x += world.fwd.x * 22 / 60
	world.car.y += world.fwd.y * 22 / 60
	tick()
	turn_fov = world.cam.fov
end
check(turn_fov < fast_fov - 0.4, string.format("slowing from 34 to 22 m/s narrows the drone lens (%.1f -> %.1f)", fast_fov, turn_fov))
check(turn_fov >= Config.get("drone_fov_min") - 0.2 and turn_fov <= Config.get("drone_fov_max") + 0.2, string.format("the turn zoom stays inside the limits (%.1f deg)", turn_fov))
world.fwd.x, world.fwd.y = 0, 1
tick(30)
for _ = 1, 180 do
	world.car.y += 6 / 60
	tick()
end
check(world.cam.y < world.car.y, string.format("Flying drone eases back behind the car as it slows (%.1f m)", world.cam.y - world.car.y))
check(car_in_frame(0.05), string.format("and the car stays in frame on the way home (%s)", cam_report()))

-- Drift corners: nose left of travel, then nose right of travel. Stay behind and look ahead.
world.fwd.x, world.fwd.y = 0, 1
Presets.apply("b:fly_drone")
tick(70)
local left_along = -math.huge
local left_a = math.rad(32)
world.fwd.x, world.fwd.y = -math.sin(left_a), math.cos(left_a)
for _ = 1, 160 do
	world.car.y += 26 / 60
	tick()
	left_along = math.max(left_along, (world.cam.x - world.car.x) * world.fwd.x + (world.cam.y - world.car.y) * world.fwd.y)
end
check(left_along < -2.0, string.format("Flying drone stays behind on a left drift corner (%.1f m along)", left_along))
check(car_in_frame(0.06), string.format("and the car stays in the left drift shot (%s)", cam_report()))
check(truth_project(world.car.x + world.fwd.x * 16, world.car.y + world.fwd.y * 16, world.car.z + 0.4), "and the road ahead stays in the left drift shot")
world.fwd.x, world.fwd.y = 0, 1
for _ = 1, 140 do
	world.car.y += 10 / 60
	tick()
end
local right_along = -math.huge
local right_a = -math.rad(32)
world.fwd.x, world.fwd.y = -math.sin(right_a), math.cos(right_a)
for _ = 1, 160 do
	world.car.y += 26 / 60
	tick()
	right_along = math.max(right_along, (world.cam.x - world.car.x) * world.fwd.x + (world.cam.y - world.car.y) * world.fwd.y)
end
check(right_along < -2.0, string.format("Flying drone stays behind on a right drift corner (%.1f m along)", right_along))
check(car_in_frame(0.06), string.format("and the car stays in the right drift shot (%s)", cam_report()))
check(truth_project(world.car.x + world.fwd.x * 16, world.car.y + world.fwd.y * 16, world.car.z + 0.4), "and the road ahead stays in the right drift shot")
world.fwd.x, world.fwd.y = 0, 1
tick(50)

world.fwd.x, world.fwd.y = 0, 1
Presets.apply("b:fly_drone")
tick(80)
local turn_miss = 0
for i = 1, 100 do
	local a = math.rad(80) * i / 100
	world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
	world.car.x += world.fwd.x * 20 / 60
	world.car.y += world.fwd.y * 20 / 60
	tick()
	if not car_in_frame(0.06) then
		turn_miss += 1
	end
end
check(turn_miss == 0, string.format("Flying drone keeps the car in frame through a left turn (%d misses)", turn_miss))
world.fwd.x, world.fwd.y = 0, 1
tick(40)
turn_miss = 0
local drone_yaw_step = 0.0
local drone_prev_yaw = world.cam.yaw
for i = 1, 100 do
	local a = -math.rad(80) * i / 100
	world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
	world.car.x += world.fwd.x * 20 / 60
	world.car.y += world.fwd.y * 20 / 60
	tick()
	if not car_in_frame(0.06) then
		turn_miss += 1
	end
	drone_yaw_step = math.max(drone_yaw_step, math.abs(((world.cam.yaw - drone_prev_yaw + 180) % 360) - 180))
	drone_prev_yaw = world.cam.yaw
end
check(turn_miss == 0, string.format("Flying drone keeps the car in frame through a right turn (%d misses)", turn_miss))
check(drone_yaw_step < 2.8, string.format("Flying drone keeps turn yaw gentle (%.2f deg step)", drone_yaw_step))
local turn_along = (world.cam.x - world.car.x) * world.fwd.x + (world.cam.y - world.car.y) * world.fwd.y
check(turn_along < -2.0, string.format("Flying drone stays behind through the hard turn (%.1f m along)", turn_along))
check(truth_project(world.car.x + world.fwd.x * 16, world.car.y + world.fwd.y * 16, world.car.z + 0.4), "and the road ahead stays in the hard-turn shot")

world.fwd.x, world.fwd.y = 0, 1
world.car.x, world.car.y = 0, 0
Presets.apply("b:fly_drone")
tick(80)
world.entity_types["TRAFFIC_A"] = 2
world.entity_types["TRAFFIC_B"] = 2
world.entity_types["TRAFFIC_C"] = 2
local miss_yaw = 0.0
local miss_prev = world.cam.yaw
local miss_along = -math.huge
for i = 1, 90 do
	world.car.y += 28 / 60
	world.boxes = {
		{ world.car.x - 3.4, world.car.y - 8.0, 0, world.car.x - 1.2, world.car.y - 3.2, 2.2, "TRAFFIC_A" },
		{ world.car.x + 1.4, world.car.y - 6.5, 0, world.car.x + 3.6, world.car.y - 1.8, 2.2, "TRAFFIC_B" },
		{ world.car.x - 2.2, world.car.y + 2.4, 0, world.car.x + 2.2, world.car.y + 6.8, 2.2, "TRAFFIC_C" },
	}
	tick()
	miss_yaw = math.max(miss_yaw, math.abs(((world.cam.yaw - miss_prev + 180) % 360) - 180))
	miss_prev = world.cam.yaw
	miss_along = math.max(miss_along, (world.cam.x - world.car.x) * world.fwd.x + (world.cam.y - world.car.y) * world.fwd.y)
end
world.boxes = {}
check(miss_along < -2.0, string.format("Flying drone stays behind through close traffic (%.1f m along)", miss_along))
check(miss_yaw < 2.8, string.format("and close traffic does not whip the drone around (%.2f deg step)", miss_yaw))
check(truth_project(world.car.x, world.car.y + 16, world.car.z + 0.4), "and the road ahead stays in the near-miss shot")

world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
world.car.x, world.car.y = 0, 0
Presets.apply("b:chopper_chase")
tick(120)
check(Presets.active_key() == "b:chopper_chase" and math.abs(Config.get("cam_distance") - 16.0) < 0.01, "Chopper chase keeps its preset values")
local chopper_up = world.cam.z - world.car.z
local chopper_z = world.cam.z
local chopper_pitch = world.cam.pitch
check(math.abs(chopper_up - 100 / 3.28084) < 0.9, string.format("Chopper chase sits at 100 ft (%.1f m)", chopper_up))
check(chopper_up >= 85 / 3.28084 - 0.2 and chopper_up <= 115 / 3.28084 + 0.2, string.format("Chopper chase stays inside 85 to 115 ft (%.1f m)", chopper_up))
check(world.stream_frustum == nil or world.stream_frustum[1] == false, "Chopper chase leaves the streaming frustum to the game")
check(world.focus_pos == nil and world.stream_focus == nil, "Chopper chase leaves streaming focus to the game")
check(world.far_draw == false, "Chopper chase leaves far vehicle draw to the game")
check(world.lod_scale == nil, "Chopper chase leaves the LOD scale to the game")
check(world.hd == nil, "Chopper chase leaves the HD area to the game")
check(car_in_frame(0.05) and cam_clear(), string.format("Chopper chase keeps the car in frame (%s)", cam_report()))
check(world.cam.pitch > -52, string.format("Chopper chase looks along the road, not straight down (%.1f deg)", world.cam.pitch))
check(math.abs(world.cam.pitch - Config.get("cam_pitch")) < 1.2, string.format("Chopper chase keeps the Pitch slider (%.1f deg, slider %.1f)", world.cam.pitch, Config.get("cam_pitch")))
check(math.abs(Config.get("cam_pitch") - (-38)) < 0.01, "built-in Chopper chase keeps its -38 deg pitch")
check(truth_project(world.car.x, world.car.y + 16, world.car.z + 0.4), "Chopper chase keeps the road ahead in the shot")
local chopper_fov = world.cam.fov
for _ = 1, 120 do
	world.car.y += 34 / 60
	tick()
end
check(math.abs((world.cam.z - world.car.z) - chopper_up) < 0.35, string.format("Chopper chase holds height as speed rises (%.1f -> %.1f m)", chopper_up, world.cam.z - world.car.z))
check(math.abs(world.cam.z - chopper_z) < 0.35, string.format("Chopper chase holds elevation as speed rises (%.2f -> %.2f)", chopper_z, world.cam.z))
check(math.abs(world.cam.pitch - chopper_pitch) < 1.2, string.format("Chopper chase holds pitch as speed rises (%.1f -> %.1f deg)", chopper_pitch, world.cam.pitch))
check(math.abs(world.cam.fov - chopper_fov) > 0.3, string.format("Chopper chase zooms as the stand-off changes (%.1f -> %.1f)", chopper_fov, world.cam.fov))
check(car_in_frame(0.05), string.format("and the car stays in the chopper shot (%s)", cam_report()))
local hill_z = world.cam.z
local hill_pitch = world.cam.pitch
local slope = math.rad(8)
for _ = 1, 70 do
	world.car.y += math.cos(slope) * 16 / 60
	world.car.z += math.sin(slope) * 16 / 60
	world.fwd.z = math.sin(slope)
	tick()
end
check(math.abs(world.cam.z - hill_z) < 0.45, string.format("a short climb leaves Chopper chase elevation alone (%.2f -> %.2f)", hill_z, world.cam.z))
check(math.abs(world.cam.pitch - hill_pitch) < 1.2, string.format("and the lens pitch stays put (%.1f -> %.1f deg)", hill_pitch, world.cam.pitch))
local rel_hill = world.cam.z - world.car.z
check(rel_hill >= 85 / 3.28084 - 0.25 and rel_hill <= 115 / 3.28084 + 0.25, string.format("the short climb stays inside 85 to 115 ft (%.1f m)", rel_hill))
for _ = 1, 90 do
	world.car.y += math.cos(slope) * 16 / 60
	world.car.z += math.sin(slope) * 16 / 60
	tick()
end
rel_hill = world.cam.z - world.car.z
check(rel_hill >= 85 / 3.28084 - 0.25, string.format("a longer climb lifts Chopper chase only enough to stay at 85 ft (%.1f m)", rel_hill))
check(rel_hill <= 115 / 3.28084 + 0.25, string.format("and that climb stays inside 115 ft (%.1f m)", rel_hill))
world.fwd.z = 0
world.fwd.x, world.fwd.y = 0, 1
world.car.z = 30
Presets.apply("b:chopper_chase")
tick(80)

world.fwd.x, world.fwd.y = 0, 1
tick(40)
turn_miss = 0
local yaw_step = 0.0
local prev_yaw = world.cam.yaw
for i = 1, 100 do
	local a = math.rad(70) * i / 100
	world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
	world.car.x += world.fwd.x * 22 / 60
	world.car.y += world.fwd.y * 22 / 60
	tick()
	if not car_in_frame(0.06) then
		turn_miss += 1
	end
	yaw_step = math.max(yaw_step, math.abs(((world.cam.yaw - prev_yaw + 180) % 360) - 180))
	prev_yaw = world.cam.yaw
end
check(turn_miss == 0, string.format("Chopper chase keeps the car in frame through a left turn (%d misses)", turn_miss))
check(yaw_step < 2.4, string.format("Chopper chase keeps turn yaw gentle (%.2f deg step)", yaw_step))

world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
world.car.x, world.car.y = 0, 40
local overpass = { world.car.x - 30, world.car.y - 10, world.car.z + 4.0, world.car.x + 30, world.car.y + 10, world.car.z + 5.6 }
Presets.apply("b:chopper_chase")
tick(80)
world.boxes = { overpass }
tick(90)
check(world.cam.z > world.car.z + 20, string.format("an overpass leaves Chopper chase at its elevation (%.1f m up)", world.cam.z - world.car.z))
check(car_in_frame(0.06), string.format("and the heli still shows the car (%s)", cam_report()))
check(cam_clear(), string.format("and the heli stays out of the overpass (%s)", cam_report()))
world.boxes = {}
tick(100)
check(world.cam.z > world.car.z + 20, string.format("Chopper chase stays high after the overpass (%.1f m up)", world.cam.z - world.car.z))
world.boxes = { overpass }
Presets.apply("b:fly_drone")
tick(140)
check(world.cam.z < world.car.z + 4.0 - 0.25, string.format("an overpass with room keeps Flying drone under the deck (%.1f m up)", world.cam.z - world.car.z))
check(world.cam.z > world.car.z + 1.45, string.format("and that deck shot stays off the road (%.1f m up)", world.cam.z - world.car.z))
check(cam_clear(), string.format("and the drone stays out of the overpass (%s)", cam_report()))
Presets.apply("b:cinematic")
tick(140)
check(world.cam.z < world.car.z + 2.5, string.format("a low overpass pulls Cinematic chase down under the deck (%.1f m up)", world.cam.z - world.car.z))
check(cam_clear(), string.format("and Cinematic chase stays out of the overpass (%s)", cam_report()))
world.boxes = {}
tick(60)
