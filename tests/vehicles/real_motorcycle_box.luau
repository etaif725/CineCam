-- Real motorcycle box: the bike is 0.65 m tall, the rider sits above it
start_driving()
world.hold_chase = true -- measures the steady shot between cutaways
world.entity_types["TRAFFIC_BODY_001"] = 2 -- the car close behind is a vehicle
world.entity_types["POLE_HANDLE_0001"] = 3

world.gp_yaw = car_yaw_deg()
world.gp_pitch = Config.get("cam_pitch")
tick(30)
do
	local RIDER_HEAD = 1.9
	world.vmodel, world.vtype, world.boat = "carbonrs", "bike", false
	world.bbox = { -0.40, -1.12, -0.30, 0.40, 1.12, 0.65 }
	world.veh_handle = "REALBIKE_0000001"
	world.rider = true
	world.boxes = {}
	world.lean = 0
	world.speed = 0
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	world.car.x, world.car.y, world.car.z = 0, 0, 30
	local function inside_rider(): boolean
		local c, p = world.cam, world.car
		return math.abs(c.x - p.x) < 0.45 and math.abs(c.y - p.y) < 0.45 and c.z > p.z + 0.25 and c.z < p.z + RIDER_HEAD + 0.05
	end
	local function local_cam(): (number, number, number)
		local fx, fy = world.fwd.x, world.fwd.y
		local fl = math.sqrt(fx * fx + fy * fy)
		fx, fy = fx / fl, fy / fl
		local dx, dy = world.cam.x - world.car.x, world.cam.y - world.car.y
		return dx * fy - dy * fx, dx * fx + dy * fy, world.cam.z - world.car.z
	end
	-- One scene: step runs every tick. Reports the worst jump, height over the head and look swing.
	local function ride(label: string, ticks: number, step: (number) -> ())
		local px, py, pz = local_cam()
		local pp = world.cam.pitch
		local worst, top, pitch_jump, in_rider = 0, -math.huge, 0, 0
		for i = 1, ticks do
			step(i)
			tick()
			local x, y, z = local_cam()
			local d = math.sqrt((x - px) ^ 2 + (y - py) ^ 2 + (z - pz) ^ 2)
			worst = math.max(worst, d)
			top = math.max(top, z)
			pitch_jump = math.max(pitch_jump, math.abs(world.cam.pitch - pp))
			if inside_rider() then
				in_rider += 1
			end
			px, py, pz, pp = x, y, z, world.cam.pitch
		end
		return worst, top, pitch_jump, in_rider
	end
	local function cruise(speed: number)
		return function()
			world.car.x += world.fwd.x * speed / 60
			world.car.y += world.fwd.y * speed / 60
		end
	end
	for _, key in { "b:rider_far", "b:rider_close", "b:scooter", "b:street_chase", "b:cinematic", "b:coil_v15" } do
		world.boxes = {}
		world.lean = 0
		world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
		Presets.apply(key)
		tick(150)
		local name = Presets.label()
		local _, _, rest_z = local_cam()
		local scenes = {}
		local function add(label: string, ticks: number, setup: (() -> ())?, step: (number) -> ())
			if setup ~= nil then
				setup()
			end
			local w, t, pj, ir = ride(label, ticks, step)
			table.insert(scenes, { label = label, worst = w, top = t, pitch = pj, rider = ir })
			world.boxes = {}
			world.lean = 0
			world.fwd.z = 0
			tick(30)
		end
		add("straight", 120, nil, cruise(16))
		local heading = 0
		for _, dir in { 1, -1 } do
			add(if dir > 0 then "left lean turn" else "right lean turn", 120, nil, function()
				heading += dir * math.rad(70) / 60
				world.fwd.x, world.fwd.y = -math.sin(heading), math.cos(heading)
				world.lean = -dir * math.rad(30)
				cruise(16)()
			end)
		end
		heading = 0
		world.fwd.x, world.fwd.y = 0, 1
		tick(60)
		add("wall alongside in a turn", 120, nil, function()
			heading += math.rad(50) / 60
			world.fwd.x, world.fwd.y = -math.sin(heading), math.cos(heading)
			world.lean = math.rad(24)
			cruise(14)()
			local c = world.car
			world.boxes = { { c.x + 1.8, c.y - 8, c.z - 1, c.x + 2.1, c.y + 8, c.z + 4 } }
		end)
		heading = 0
		world.fwd.x, world.fwd.y = 0, 1
		tick(60)
		add("traffic close behind", 90, nil, function(i)
			cruise(14)()
			local c = world.car
			local gap = 1.2 + 0.8 * math.sin(i * 0.08)
			world.boxes = { { c.x - 1.0, c.y - 1.12 - gap - 4.6, c.z - 0.5, c.x + 1.0, c.y - 1.12 - gap, c.z + 1.0, "TRAFFIC_BODY_001" } }
		end)
		add("overpass", 160, function()
			local c = world.car
			world.boxes = { { c.x - 30, c.y + 20, c.z + 4.6, c.x + 30, c.y + 44, c.z + 6.0 } }
		end, cruise(16))
		-- Riding on after the span is where the bridge hold used to let go in one frame.
		add("after the overpass", 220, nil, cruise(16))
		add("lamp post beside the lane", 100, function()
			local c = world.car
			world.boxes = { { c.x + 1.4, c.y + 18, c.z - 0.5, c.x + 1.65, c.y + 18.25, c.z + 7.5, "POLE_HANDLE_0001" } }
		end, cruise(16))
		add("sign gantry over the lane", 100, function()
			local c = world.car
			world.boxes = { { c.x - 6, c.y + 18, c.z + 4.4, c.x + 6, c.y + 18.4, c.z + 5.4 } }
		end, cruise(16))
		add("hard braking", 60, nil, function(i)
			cruise(math.max(0, 20 - i * 0.5))()
		end)
		for _, sc in scenes do
			check(sc.worst < 0.30 and sc.pitch < 4.0 and sc.rider == 0 and sc.top < math.max(rest_z, RIDER_HEAD) + 0.6,
				string.format("%s, real motorcycle, %s: no snap or jump over the rider (step %.3f m, pitch jump %.2f deg, top %.2f m, rest %.2f m, in rider %d)",
					name, sc.label, sc.worst, sc.pitch, sc.top, rest_z, sc.rider))
		end
	end
	world.rider = false
	world.boxes = {}
	world.lean = 0
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	world.vmodel, world.vtype = "stanier", "car"
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "VEH_HANDLE_00001"
	Presets.reset_to_default()
	tick(40)
end
