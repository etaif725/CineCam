-- Burnout cam
start_driving()

local Presets_ = require("cinecam_presets")
tick(40) -- stand still so the burnout speed gate can open
local function burnout_on(key: string, label: string)
	Presets_.apply(key)
	tick(120)
	local chase_z, chase_yaw = world.cam.z, world.cam.yaw
	local prev_x, prev_y, prev_z = world.cam.x, world.cam.y, world.cam.z
	local burn_step = 0.0
	world.gas, world.brake = true, true
	tick(20)
	check(world.cam.z > world.car.z + 1.0, string.format("%s: a short gas-and-brake tap does not drop the camera (cam z %.1f)", label, world.cam.z))
	for _ = 1, 100 do
		tick()
		burn_step = math.max(burn_step, math.sqrt((world.cam.x - prev_x) ^ 2 + (world.cam.y - prev_y) ^ 2 + (world.cam.z - prev_z) ^ 2))
		prev_x, prev_y, prev_z = world.cam.x, world.cam.y, world.cam.z
	end
	if key == "b:fly_drone" or key == "b:fly_drone_dyn" or key == "b:chopper_chase" then
		local floor = if key == "b:chopper_chase" then 20.0 else 1.8
		check(world.cam.z >= world.car.z + floor - 0.05, string.format("%s: holding gas and brake keeps the aerial shot (cam z %.1f, car z %.1f)", label, world.cam.z, world.car.z))
		check(math.abs(((world.cam.yaw - chase_yaw + 180) % 360) - 180) < 12, string.format("%s: burnout does not swing the aerial shot (%.0f deg off the chase)", label, math.abs(((world.cam.yaw - chase_yaw + 180) % 360) - 180)))
	else
		check(world.cam.z < world.car.z + 0.7, string.format("%s: holding gas and brake drops the camera to the tires (cam z %.1f, car z %.1f)", label, world.cam.z, world.car.z))
		check(math.abs(((world.cam.yaw - chase_yaw + 180) % 360) - 180) > 25, string.format("%s: the burnout shot swings to the rear quarter (%.0f deg off the chase)", label, math.abs(((world.cam.yaw - chase_yaw + 180) % 360) - 180)))
	end
	check(burn_step < (if key == "b:fly_drone" or key == "b:fly_drone_dyn" or key == "b:chopper_chase" then 0.66 else 0.48), string.format("%s: the burnout hold stays smooth (largest step %.2f m)", label, burn_step))
	world.gas, world.brake = false, false
	local back_step = 0.0
	prev_x, prev_y, prev_z = world.cam.x, world.cam.y, world.cam.z
	for _ = 1, 90 do
		tick()
		back_step = math.max(back_step, math.sqrt((world.cam.x - prev_x) ^ 2 + (world.cam.y - prev_y) ^ 2 + (world.cam.z - prev_z) ^ 2))
		prev_x, prev_y, prev_z = world.cam.x, world.cam.y, world.cam.z
	end
	local back_slack = if key == "b:fly_drone" or key == "b:fly_drone_dyn" or key == "b:chopper_chase" then 1.6 else 0.6
	check(world.cam.z > chase_z - back_slack, string.format("%s: letting go eases the camera back up (%.1f)", label, world.cam.z))
	check(back_step < 0.48, string.format("%s: leaving the burnout stays smooth (largest step %.2f m)", label, back_step))
end
burnout_on("b:coil_v15", "Coil V15")
burnout_on("b:fly_drone", "Flying drone")
burnout_on("b:fly_drone_dyn", "Dynamic drone")
burnout_on("b:chopper_chase", "Chopper chase")
burnout_on("b:cinematic", "Cinematic chase")
burnout_on("b:street_chase", "Street chase")
burnout_on("b:low_tight", "Low and tight")
-- Burnout plus a held stick is the 360. Positive stick is the right flank. Negative mirrors it.
world.fwd.x, world.fwd.y = 0, 1
world.gas, world.brake = true, true
local function flank(): (number, number)
	local ox, oy = world.cam.x - world.car.x, world.cam.y - world.car.y
	return ox, world.cam.z - world.car.z
end
world.axes.LX = -1
world.axes.RX = 0
local left_step, prev_lx, prev_ly, prev_lz = 0.0, world.cam.x, world.cam.y, world.cam.z
for _ = 1, 110 do
	tick()
	left_step = math.max(left_step, math.sqrt((world.cam.x - prev_lx) ^ 2 + (world.cam.y - prev_ly) ^ 2 + (world.cam.z - prev_lz) ^ 2))
	prev_lx, prev_ly, prev_lz = world.cam.x, world.cam.y, world.cam.z
end
local left_side, left_lift = flank()
check(left_side < -2.5, string.format("burnout with the left stick puts the camera on the left (%.1f m)", left_side))
check(left_lift > 1.3, string.format("and rises to the 360 diagonal (%.1f m up)", left_lift))
check(left_step < 0.32, string.format("the left burnout 360 eases across (largest step %.2f m)", left_step))
world.axes.LX = 0
world.axes.RX = 1
local right_step, prev_rx, prev_ry, prev_rz = 0.0, world.cam.x, world.cam.y, world.cam.z
for _ = 1, 110 do
	tick()
	right_step = math.max(right_step, math.sqrt((world.cam.x - prev_rx) ^ 2 + (world.cam.y - prev_ry) ^ 2 + (world.cam.z - prev_rz) ^ 2))
	prev_rx, prev_ry, prev_rz = world.cam.x, world.cam.y, world.cam.z
end
local right_side, right_lift = flank()
check(right_side > 2.5, string.format("burnout with the right stick puts the camera on the right (%.1f m)", right_side))
check(right_lift > 1.3, string.format("the right stick 360 stays up on the diagonal (%.1f m up)", right_lift))
check(right_step < 0.32, string.format("the right burnout 360 eases across (largest step %.2f m)", right_step))
-- A quick flip back to the left has to stay on the arc around the tail.
world.axes.LX = -1
world.axes.RX = 0
local flip_step, prev_fx, prev_fy, prev_fz = 0.0, world.cam.x, world.cam.y, world.cam.z
local nearest = math.huge
for _ = 1, 110 do
	tick()
	flip_step = math.max(flip_step, math.sqrt((world.cam.x - prev_fx) ^ 2 + (world.cam.y - prev_fy) ^ 2 + (world.cam.z - prev_fz) ^ 2))
	prev_fx, prev_fy, prev_fz = world.cam.x, world.cam.y, world.cam.z
	local ox, oy = world.cam.x - world.car.x, world.cam.y - world.car.y
	nearest = math.min(nearest, math.sqrt(ox * ox + oy * oy))
end
local flip_side = world.cam.x - world.car.x
check(flip_side < -2.5, string.format("flipping the stick back left returns the camera to the left (%.1f m)", flip_side))
check(flip_step < 0.32, string.format("the burnout side flip stays smooth (largest step %.2f m)", flip_step))
check(nearest > 2.2, string.format("the side flip stays out on the arc instead of cutting in (%.1f m)", nearest))
world.axes.LX, world.axes.RX = nil, nil
world.gas, world.brake = false, false
tick(90)
Presets_.apply("b:street_chase")
tick(90)
