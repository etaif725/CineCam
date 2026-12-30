local Traffic = require("cinecam_traffic")
local Director = require("cinecam_director")
local _, task = world.drive_fixture()
local pedestrian, lead = "WALKER_HANDLE_01", "TRAFFIC_CAR_0001"
world.entity_types[pedestrian], world.entity_types[lead] = 1, 2
local forward = natives["ENTITY::GET_ENTITY_FORWARD_VECTOR"]
local velocity = natives["ENTITY::GET_ENTITY_VELOCITY"]
natives["ENTITY::GET_ENTITY_FORWARD_VECTOR"] = function(h)
	if h == lead then return 1, 0, 0 end
	return forward(h)
end
natives["ENTITY::GET_ENTITY_VELOCITY"] = function(h, ...)
	if h == lead then return 6, 0, 0 end
	return velocity(h, ...)
end
start_driving()
world.hold_chase = true -- measures the steady shot between cutaways
world.skip_hud, world.speed = true, 32
local launch = natives["SHAPETEST::START_SHAPE_TEST_LOS_PROBE"]
local sweeps = 0
natives["SHAPETEST::START_SHAPE_TEST_LOS_PROBE"] = function(x, y, z, tx, ty, ...)
	if math.abs(ty - y - 45) < 0.01 then sweeps += 1 end
	return launch(x, y, z, tx, ty, ...)
end
local view, manual = nil, Traffic.manualView
Traffic.manualView = function(...)
	view = manual(...)
	return view
end
local function advance(seconds, fps, entity, x)
	local t, frame = 0, 0
	while t < seconds do
		frame += 1
		DT = if fps == 0 then (if frame % 2 == 0 then 0.012 else 0.028) else 1 / fps
		world.frame_time = DT
		t += DT
		world.car.y += world.speed * DT
		local y = world.car.y + 14
		world.boxes = if x then { { x - 0.28, y, 29, x + 0.28, y + 0.4, 33, entity } } else {}
		tick()
	end
end
world.native_counts = {}
for _, fps in { 30, 60, 120, 0 } do
	sweeps = 0
	advance(3.5, fps, pedestrian, 2.8)
	check(sweeps > 0 and sweeps <= 108, "at most ten three-ray sweeps per second at " .. fps)
	local height, distance, fov = world.cam.z, cam_distance(), world.cam.fov
	check(view.clear and not view.hazard, "sidewalk stays quiet at " .. fps)
	advance(1.2, fps, pedestrian, 0.65)
	check(view.hazard == "pedestrian" and world.cam.z > height + 0.25 and car_in_frame()
		and math.abs(cam_distance() - distance) < 0.03 and math.abs(world.cam.fov - fov) < 0.03,
		"pedestrian raises the sightline without zoom at " .. fps)
	advance(0.5, fps, nil, 0)
	check(view.hazard == "obstacle", "solid geometry in the lane at " .. fps)
	advance(0.5, fps, lead, 0)
	check(view.hazard == "crossing", "cross traffic at " .. fps)
	advance(0.5, fps, lead, 3)
	check(view.clear, "adjacent car doesn't trigger a reaction at " .. fps)
end
task.red = true
advance(0.4, 60)
check(view.signal and task.resets == 0 and task.starts == 0 and not task.allowed and #task.requests == 0
	and not world.native_counts["VEHICLE::SET_VEHICLE_STEER_BIAS"], "manual sensing never writes driving controls")
task.red = false
world.hold_chase = false
Presets.apply("b:cinematic")
advance(3.4, 60)
check(Director.shot() ~= "home", "a clear lane admits a shot")
advance(0.3, 60, pedestrian, 0)
check(Director.shot() == "home", "a pedestrian interrupts an actual live cut")
local result = natives["SHAPETEST::GET_SHAPE_TEST_RESULT"]
natives["SHAPETEST::GET_SHAPE_TEST_RESULT"] = function() return 1 end
advance(0.45, 60)
check(not view.clear and not view.hazard, "pending probes expire old hazards without declaring the road clear")
natives["SHAPETEST::GET_SHAPE_TEST_RESULT"] = result
Presets.apply("b:street_chase")
view = nil
advance(0.5, 60)
check(view == nil, "other presets skip the forward camera sensor")
