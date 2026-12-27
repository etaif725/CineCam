-- Drones and low rider shots on long climbs and descents
start_driving()

do
	local hill = math.rad(14)
	local function ride_hill(dir: number, ticks: number, v: number): (number, number, number)
		world.fwd.x, world.fwd.y, world.fwd.z = 0, math.cos(hill), dir * math.sin(hill)
		-- The road tilts with the slope, so a bike reads a hill and not a wheelie.
		world.ground_n = { 0, -dir * math.sin(hill), math.cos(hill) }
		world.speed = v
		local lo, hi, step = math.huge, -math.huge, 0
		local pz = world.cam.z - world.car.z
		for i = 1, ticks do
			world.car.y += math.cos(hill) * v / 60
			world.car.z += dir * math.sin(hill) * v / 60
			world.ground_z = world.car.z
			tick()
			local rel = world.cam.z - world.car.z
			if i > 60 then
				lo, hi = math.min(lo, rel), math.max(hi, rel)
			end
			step = math.max(step, math.abs(rel - pz))
			pz = rel
		end
		return lo, hi, step
	end
	local ground0 = world.ground_z
	for _, key in { "b:fly_drone", "b:fly_drone_dyn" } do
		world.vmodel, world.vtype, world.boat = "stanier", "car", false
		world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
		world.veh_handle = "DRONEHILL_000001"
		world.car.x, world.car.y = 0, 0
		world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
		Presets.apply(key)
		tick(60)
		-- The flat baseline is at the same speed, since the drone rises a little with speed.
		local flat_lo, flat_hi = ride_hill(0, 300, 22)
		local flat = (flat_lo + flat_hi) / 2
		local drift = (flat_hi - flat_lo) / 2
		local up_lo, up_hi, up_step = ride_hill(1, 300, 22)
		check(up_lo > 1.4 and up_lo > flat - drift - 0.6 and up_hi < flat + drift + 1.0, string.format("%s rides a long climb over the car (%.2f to %.2f m, flat %.2f m)", Presets.label(), up_lo, up_hi, flat))
		check(up_step < 0.2, string.format("%s climbs smoothly (largest step %.3f m)", Presets.label(), up_step))
		check(car_in_frame(0.04), string.format("%s keeps the car in frame on the climb (%s)", Presets.label(), cam_report()))
		local dn_lo, dn_hi, dn_step = ride_hill(-1, 300, 22)
		check(dn_lo > flat - drift - 0.6 and dn_hi < flat + drift + 2.0, string.format("%s rides a long descent without floating off or grinding (%.2f to %.2f m, flat %.2f m)", Presets.label(), dn_lo, dn_hi, flat))
		check(dn_step < 0.2, string.format("%s descends smoothly (largest step %.3f m)", Presets.label(), dn_step))
		check(car_in_frame(0.04), string.format("%s keeps the car in frame on the descent (%s)", Presets.label(), cam_report()))
	end
	world.vmodel, world.vtype, world.boat = "carbonrs", "bike", false
	world.bbox = { -0.40, -1.12, -0.30, 0.40, 1.12, 0.65 }
	world.veh_handle = "RIDERHILL_000001"
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	tick(60)
	Presets.apply("b:rider_far")
	tick(120)
	ride_hill(-1, 300, 18)
	local back = world.car.y - world.cam.y
	local road_behind = back * math.tan(hill)
	local over_road = (world.cam.z - world.car.z) - road_behind
	check(over_road > 0.55, string.format("Rider far keeps the lens off the road behind on a steep descent (%.2f m over it)", over_road))
	check(car_in_frame(0.04), string.format("and the rider stays in that descent shot (%s)", cam_report()))
	-- Road rising under a low lens and falling away again. The floor used to cut the
	-- shot straight up and straight back down to the preset height.
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	world.ground_z = world.car.z - 0.6
	world.ground_n = { 0, 0, 1 }
	world.speed = 0
	tick(120)
	local rest_z = world.cam.z
	local deck = { world.cam.x - 2, world.cam.y - 2, world.cam.x + 2, world.cam.y + 0.4, rest_z - 0.05 }
	table.insert(world.decks, deck)
	local up_step, prev_up = 0, world.cam.z
	for _ = 1, 40 do
		tick()
		up_step = math.max(up_step, math.abs(world.cam.z - prev_up))
		prev_up = world.cam.z
	end
	check(world.cam.z > deck[5] + 0.12, string.format("Rider far clears the road that rose under the lens (%.2f m over it)", world.cam.z - deck[5]))
	check(up_step < 0.12, string.format("and it rises without a cut (largest step %.3f m)", up_step))
	table.remove(world.decks, table.find(world.decks, deck))
	local down_step, prev_down = 0, world.cam.z
	for _ = 1, 120 do
		tick()
		down_step = math.max(down_step, math.abs(world.cam.z - prev_down))
		prev_down = world.cam.z
	end
	check(down_step < 0.05, string.format("Rider far eases back down when that road falls away (largest step %.3f m)", down_step))
	check(math.abs(world.cam.z - rest_z) < 0.05, string.format("and settles on its own height (%.2f -> %.2f)", rest_z, world.cam.z))
	world.ground_z = ground0
	world.ground_n = { 0, 0, 1 }
	world.speed = 0
	world.vmodel, world.vtype = "stanier", "car"
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "VEH_HANDLE_00001"
	Presets.reset_to_default()
	tick(80)
end
world.vmodel, world.vtype, world.boat = "stanier", "car", false
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.vmodel, world.vtype, world.boat = "stanier", "car", false
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "FLIGHTLOOK_00001"
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
Presets.apply("b:fly_drone")
tick(80)
local look_base = world.cam.yaw
local look_pitch0 = world.cam.pitch
for _ = 1, 24 do
	world.gp_yaw += 3.0
	tick()
end
local look_turned = math.abs(((world.cam.yaw - look_base + 180) % 360) - 180)
check(look_turned < 12, string.format("Flying drone keeps CineCam's shot when the mouse looks (%.1f deg)", look_turned))
for _ = 1, 10 do
	world.gp_pitch += 1.0
	tick()
end
check(math.abs(world.cam.pitch - look_pitch0) < 4, string.format("Flying drone keeps CineCam's pitch when the mouse looks (%.1f -> %.1f)", look_pitch0, world.cam.pitch))
Presets.apply("b:fly_drone_dyn")
tick(80)
local dyn_yaw = world.cam.yaw
local dyn_pitch = world.cam.pitch
for _ = 1, 24 do
	world.gp_yaw += 3.0
	world.gp_pitch += 1.0
	tick()
end
check(math.abs(((world.cam.yaw - dyn_yaw + 180) % 360) - 180) < 12, string.format("Dynamic drone keeps CineCam's shot when the mouse looks (%.1f deg)", math.abs(((world.cam.yaw - dyn_yaw + 180) % 360) - 180)))
check(math.abs(world.cam.pitch - dyn_pitch) < 4, string.format("Dynamic drone keeps CineCam's pitch when the mouse looks (%.1f -> %.1f)", dyn_pitch, world.cam.pitch))
Presets.apply("b:chopper_chase")
tick(80)
local chop_yaw = world.cam.yaw
local chop_pitch = world.cam.pitch
for _ = 1, 24 do
	world.gp_yaw += 3.0
	world.gp_pitch += 1.0
	tick()
end
check(math.abs(((world.cam.yaw - chop_yaw + 180) % 360) - 180) < 12, string.format("Chopper chase keeps CineCam's shot when the mouse looks (%.1f deg)", math.abs(((world.cam.yaw - chop_yaw + 180) % 360) - 180)))
check(math.abs(world.cam.pitch - chop_pitch) < 4, string.format("Chopper chase keeps CineCam's pitch when the mouse looks (%.1f -> %.1f)", chop_pitch, world.cam.pitch))
world.gp_yaw = car_yaw_deg()
world.gp_pitch = Config.get("cam_pitch")
tick(90)
world.vmodel, world.vtype, world.boat = "stanier", "car", false
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "VEH_HANDLE_00001"
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
Presets.reset_to_default()
tick(40)
