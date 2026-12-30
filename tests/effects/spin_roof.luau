-- Optional roof 360. Off, the original flank shot stays. On, the camera holds a high
-- side station and looks down at the roof while the car stays inside its radius.
start_driving()

local Presets_ = require("cinecam_presets")
Presets_.apply("b:low_tight")
world.fwd.x, world.fwd.y = 0, 1
for _ = 1, 90 do
	world.car.y += 8 / 60
	tick()
end

local function spin_circle(cx: number, cy: number, radius: number, ticks: number, heading0: number)
	local heading = heading0
	for i = 1, ticks do
		heading += 4
		local a = math.rad(heading)
		-- Travel around the circle. The nose sits 40 deg off the tangent so the spin gate opens.
		world.car.x = cx + math.cos(a) * radius
		world.car.y = cy + math.sin(a) * radius
		local nose = a + math.rad(40)
		world.fwd.x, world.fwd.y = -math.sin(nose), math.cos(nose)
		tick()
	end
	return heading
end

-- Toggle off: a left spin still uses the original diagonal, glued to the car.
local heading = 0.0
world.car.x, world.car.y = 0, 0
local along = 0.0
for i = 1, 120 do
	heading += 360 / 60
	world.fwd.x, world.fwd.y = -math.sin(math.rad(heading)), math.cos(math.rad(heading))
	world.car.y += 20 / 60
	tick()
	if i > 50 then
		local fx, fy = world.fwd.x, world.fwd.y
		local ox, oy = world.cam.x - world.car.x, world.cam.y - world.car.y
		along = ox * fx + oy * fy
	end
end
check(along < -2.4 and along > -4.2, string.format("with Roof 360 off the original 360 stays on the diagonal (%.1f m)", along))
world.fwd.x, world.fwd.y = 0, 1
for _ = 1, 120 do
	world.car.y += 8 / 60
	tick()
end

Config.set("spin_roof", true)
world.car.x, world.car.y = 0, 0
world.fwd.x, world.fwd.y = 0, 1
for _ = 1, 60 do
	world.car.y += 8 / 60
	tick()
end
local hold_x, hold_y = 0.0, world.car.y
heading = spin_circle(hold_x, hold_y, 2.0, 150, 0)
local cam_x, cam_y, cam_z = world.cam.x, world.cam.y, world.cam.z
local lift = cam_z - world.car.z
local station = math.sqrt((cam_x - hold_x) ^ 2 + (cam_y - hold_y) ^ 2)
check(lift > 2.5, string.format("the roof shot sits above the roof (%.1f m up)", lift))
check(world.cam.pitch < -6, string.format("and pitches down toward the roof (%.1f deg)", world.cam.pitch))
check(station > 7.0 and station < 12.0, string.format("the camera holds a side station (%.1f m from the spin)", station))
local dx, dy = world.car.x - cam_x, world.car.y - cam_y
local want_yaw = math.deg(math.atan2(-dx, dy))
local yaw_err = math.abs(((world.cam.yaw - want_yaw + 180) % 360) - 180)
check(yaw_err < 10, string.format("the lens stays aimed at the car (%.1f deg off)", yaw_err))

local drift_x, drift_y = world.cam.x, world.cam.y
heading = spin_circle(hold_x, hold_y, 2.0, 60, heading)
local held = math.sqrt((world.cam.x - drift_x) ^ 2 + (world.cam.y - drift_y) ^ 2)
check(held < 0.8, string.format("the anchored camera stays put while the car spins inside the radius (%.2f m)", held))

-- Leave the radius while still spinning. The shot has to ease back to the chase.
local leave = 0.0
local prev_x, prev_y, prev_z = world.cam.x, world.cam.y, world.cam.z
for i = 1, 90 do
	heading += 4
	world.car.x = hold_x + 8.0
	world.car.y = hold_y + i * (12 / 60)
	local nose = math.rad(heading) + math.rad(40)
	world.fwd.x, world.fwd.y = -math.sin(nose), math.cos(nose)
	tick()
	leave = math.max(leave, math.sqrt((world.cam.x - prev_x) ^ 2 + (world.cam.y - prev_y) ^ 2 + (world.cam.z - prev_z) ^ 2))
	prev_x, prev_y, prev_z = world.cam.x, world.cam.y, world.cam.z
end
world.fwd.x, world.fwd.y = 0, 1
for _ = 1, 150 do
	world.car.y += 8 / 60
	tick()
end
local back = world.car.y - world.cam.y
check(back > 3.0, string.format("leaving the radius brings the camera back behind the car (%.1f m behind)", back))
check(math.abs(((world.cam.yaw - 0 + 180) % 360) - 180) < 12, string.format("and the chase heading returns (%.1f deg)", world.cam.yaw))
check(leave < 0.85, string.format("the return stays smooth (largest step %.2f m)", leave))

Config.set("spin_roof", false)
