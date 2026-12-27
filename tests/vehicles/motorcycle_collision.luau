-- Motorcycle collision, turns, wheelie and stoppie
start_driving()

world.vmodel, world.vtype, world.boat = "carbonrs", "bike", false
world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
world.veh_handle = "BIKECAM_HANDLE01"
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
world.lean = 0
world.ground_n = { 0, 0, 1 }
world.boxes = {}
tick(80)
check(Presets.active_key() == "b:rider_far", "the motorcycle shot is Rider far for the ride tests")
local function bike_local()
	local fx, fy = world.fwd.x, world.fwd.y
	local fl = math.sqrt(fx * fx + fy * fy)
	fx, fy = if fl > 1e-6 then fx / fl else 0, if fl > 1e-6 then fy / fl else 1
	local rx, ry = fy, -fx
	local dx, dy = world.cam.x - world.car.x, world.cam.y - world.car.y
	return dx * rx + dy * ry, dx * fx + dy * fy, world.cam.z - world.car.z
end
local function bike_steps(ticks: number, step_fn): (number, number)
	local max_step, min_body = 0, math.huge
	local px, py, pz = bike_local()
	for i = 1, ticks do
		step_fn(i)
		tick()
		local rx, ry, rz = bike_local()
		max_step = math.max(max_step, math.sqrt((rx - px) ^ 2 + (ry - py) ^ 2 + (rz - pz) ^ 2))
		min_body = math.min(min_body, dist_to_body(world.cam.x, world.cam.y, world.cam.z))
		px, py, pz = rx, ry, rz
	end
	return max_step, min_body
end
local straight_step = bike_steps(40, function()
	world.car.y += 18 / 60
end)
check(straight_step < 0.02, string.format("a straight motorcycle ride stays still in the bike frame (%.3f m)", straight_step))
local wobble_yaw = world.cam.yaw
local wobble_peak, wobble_jerk = 0.0, 0.0
local wobble_prev = world.cam.yaw
local wobble_rate = nil
for i = 1, 90 do
	local wag = math.rad(7) * math.sin(i * 0.35)
	world.fwd.x, world.fwd.y = -math.sin(wag), math.cos(wag)
	-- A real left-right correction moves the bike along the bars, not on a locked rail.
	world.car.x += world.fwd.x * 18 / 60
	world.car.y += world.fwd.y * 18 / 60
	world.lean = wag * 2.2
	tick()
	local yaw_now = world.cam.yaw
	wobble_peak = math.max(wobble_peak, math.abs(((yaw_now - wobble_yaw + 180) % 360) - 180))
	local rate = ((yaw_now - wobble_prev + 180) % 360) - 180
	if wobble_rate ~= nil then
		wobble_jerk = math.max(wobble_jerk, math.abs(rate - wobble_rate))
	end
	wobble_rate, wobble_prev = rate, yaw_now
end
check(wobble_jerk < 0.25, string.format("motorcycle left-right riding turns the lens without a jerk (%.3f deg/tick change)", wobble_jerk))
check(wobble_peak > 0.4 and wobble_peak < 8.0, string.format("and the lens follows that left-right ride instead of locking straight (%.2f deg)", wobble_peak))
check(car_in_frame(0.06), string.format("and the leaned motorcycle stays in that straight shot (%s)", cam_report()))
world.lean = 0
world.fwd.x, world.fwd.y = 0, 1
tick(40)
local heading = 0
local turn_step, turn_body = bike_steps(90, function()
	heading += math.rad(90) / 45
	world.fwd.x, world.fwd.y = -math.sin(heading), math.cos(heading)
	world.car.x += world.fwd.x * 18 / 60
	world.car.y += world.fwd.y * 18 / 60
	world.lean = math.rad(32)
end)
local turn_side = select(1, bike_local())
check(turn_step < 0.28, string.format("a hard motorcycle turn stays smooth (largest step %.3f m)", turn_step))
check(math.abs(turn_side) < 2.4, string.format("the camera stays behind the motorcycle through the turn (%.2f m to the side)", turn_side))
check(turn_body > 0.12 and cam_clear(), string.format("the leaned motorcycle stays clear of the lens (%.3f m)", turn_body))
world.lean = 0
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
tick(80)
-- A gentle steer: the lens trails the bike, turns without a jerky yaw rate, and the horizon leans after it.
local steer = 0
local yaw_prev = world.cam.yaw
local rate_prev = nil
local jerk_max, early_lag, roll_peak = 0, 0, 0
for i = 1, 90 do
	steer += math.rad(35) / 60
	world.fwd.x, world.fwd.y = -math.sin(steer), math.cos(steer)
	world.car.x += world.fwd.x * 16 / 60
	world.car.y += world.fwd.y * 16 / 60
	world.lean = math.rad(16)
	tick()
	local rate = ((world.cam.yaw - yaw_prev + 180) % 360) - 180
	if rate_prev ~= nil then
		jerk_max = math.max(jerk_max, math.abs(rate - rate_prev))
	end
	rate_prev, yaw_prev = rate, world.cam.yaw
	if i == 20 then
		early_lag = math.abs(((car_yaw_deg() - world.cam.yaw + 180) % 360) - 180)
	end
	roll_peak = math.max(roll_peak, math.abs(world.cam.roll or 0))
end
check(jerk_max < 0.12, string.format("a motorcycle steer turns the lens without a jerky yaw rate (%.3f deg/tick change)", jerk_max))
check(early_lag > 1.5, string.format("the lens trails the motorcycle into a steer (%.2f deg behind)", early_lag))
check(roll_peak > 1.5 and roll_peak < 7.5, string.format("the horizon leans a little with the motorcycle (%.2f deg)", roll_peak))
check(car_in_frame(0.06), string.format("the steered motorcycle stays in the shot (%s)", cam_report()))
world.lean = 0
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
tick(80)
local a = math.rad(30)
world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
world.lean = math.rad(18)
for _ = 1, 80 do
	world.car.y += 22 / 60
	tick()
end
local drift_step = bike_steps(40, function()
	world.car.y += 22 / 60
end)
check(drift_step < 0.04, string.format("a settled motorcycle drift stays smooth (largest step %.3f m)", drift_step))
check(cam_clear() and car_in_frame(0.02), string.format("the drifting motorcycle stays in the shot (%s)", cam_report()))
world.lean = 0
world.fwd.x, world.fwd.y = 0, 1
tick(50)
heading = 0
-- The bike reports its real speed, so the camera is not on the parked-car wall snap.
world.speed = 18
local wall_step, wall_body = bike_steps(90, function()
	heading += math.rad(90) / 45
	world.fwd.x, world.fwd.y = -math.sin(heading), math.cos(heading)
	world.car.x += world.fwd.x * 18 / 60
	world.car.y += world.fwd.y * 18 / 60
	world.lean = math.rad(28)
	local c = world.car
	world.boxes = { { c.x + 2.4, c.y - 8, c.z - 1, c.x + 2.7, c.y + 8, c.z + 4 } }
end)
world.speed = 0
check(wall_step < 0.34, string.format("a motorcycle turn beside a wall stays smooth (largest step %.3f m)", wall_step))
check(wall_body > 0.12 and cam_clear() and car_in_frame(), string.format("the wall turn keeps the lens outside the motorcycle (%.3f m, %s)", wall_body, cam_report()))
world.boxes = {}
world.lean = 0
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
tick(50)
local flat_up = world.cam.z - world.car.z
local chatter_z, chatter_pitch = 0, 0
local prev_z, prev_pitch = world.cam.z, world.cam.pitch
for i = 1, 80 do
	world.fwd.z = 0.16 * math.sin(i * 0.7)
	world.car.y += 16 / 60
	tick()
	if i > 20 then
		chatter_z = math.max(chatter_z, math.abs(world.cam.z - prev_z))
		chatter_pitch = math.max(chatter_pitch, math.abs(world.cam.pitch - prev_pitch))
	end
	prev_z, prev_pitch = world.cam.z, world.cam.pitch
end
check(chatter_z < 0.06 and chatter_pitch < 2.2, string.format("motorcycle pitch chatter does not hitch the shot (%.3f m, %.2f deg)", chatter_z, chatter_pitch))
world.fwd.z = 0
tick(50)
-- Rider far sits at the bars. A wheelie holds that low shot, with no jump over the helmet.
local low_up = world.cam.z - world.car.z
local low_step, low_prev = 0, low_up
for _ = 1, 80 do
	world.fwd.z = 0.45
	world.car.y += 12 / 60
	tick()
	local up = world.cam.z - world.car.z
	low_step = math.max(low_step, math.abs(up - low_prev))
	low_prev = up
end
check(math.abs(low_prev - low_up) < 0.25 and low_step < 0.05, string.format("a wheelie holds the low Rider far shot (%.2f -> %.2f m, step %.3f)", low_up, low_prev, low_step))
world.fwd.z = 0
tick(60)
-- The wheelie dip and stoppie lift belong to a shot over the rider.
local ride_d, ride_h, ride_p, ride_f = Config.get("cam_distance"), Config.get("cam_height"), Config.get("cam_pitch"), Config.get("cam_fov")
Config.set("cam_distance", 18 / 3.28084)
Config.set("cam_height", 7 / 3.28084)
Config.set("cam_pitch", -8)
Config.set("cam_fov", 60)
tick(120)
flat_up = world.cam.z - world.car.z
for _ = 1, 80 do
	world.fwd.z = 0.45
	world.car.y += 12 / 60
	tick()
end
local wheelie_up = world.cam.z - world.car.z
check(wheelie_up < flat_up - 0.22, string.format("a wheelie lowers the camera (%.2f -> %.2f m)", flat_up, wheelie_up))
check(wheelie_up > world.bbox[6] + 0.08 and cam_clear(), string.format("the wheelie shot stays above the rider (%.2f m)", wheelie_up))
world.fwd.z = 0
tick(60)
flat_up = world.cam.z - world.car.z
for _ = 1, 80 do
	world.fwd.z = -0.40
	world.car.y += 12 / 60
	tick()
end
local stoppie_up = world.cam.z - world.car.z
check(stoppie_up > flat_up + 0.28, string.format("a front wheelie stop raises the camera (%.2f -> %.2f m)", flat_up, stoppie_up))
check(car_in_frame(0.02), string.format("the stoppie shot keeps the motorcycle in frame (%s)", cam_report()))
Config.set("cam_distance", ride_d)
Config.set("cam_height", ride_h)
Config.set("cam_pitch", ride_p)
Config.set("cam_fov", ride_f)
tick(60)
world.fwd.z = 0
world.lean = 0
world.ground_n = { 0, 0, 1 }
world.vmodel, world.vtype, world.boat = "stanier", "car", false
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "VEH_HANDLE_00001"
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
world.car.x, world.car.y, world.car.z = 0, 0, 30
Presets.reset_to_default()
tick(40)
