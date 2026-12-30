-- Free look keeps the live chase height, and driving stays smooth
start_driving()

local old_dt = DT
local function diff(a, b)
	return (a - b + 180) % 360 - 180
end
local function rel()
	return world.cam.x - world.car.x, world.cam.y - world.car.y, world.cam.z - world.car.z
end
world.skip_hud, world.pop_oracle = true, true
world.boat, world.rider, world.vtype, world.vmodel, world.vclass = false, false, "car", "baller2", 2
world.bbox = { -1.15, -2.59, -0.45, 1.15, 2.59, 1.23 }
world.veh_handle = "SUV_LOOK_TEST_01"
world.boxes, world.ground_z = {}, 30
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
world.car.x, world.car.y, world.car.z = 0, 0, 30
world.speed, world.gas, world.brake = 0, false, false
world.gp_echo, world.gp_hold, world.look = false, true, 0
Config.set("drunk_enabled", false)
Config.set("speed_rumble", false)
Config.set("speed_fov", 0)
Config.set("cam_collision", true)
Config.set("cam_look", true)
Config.set("cam_input", "controller")
Config.set("cam_autocenter", "console")
tick(90)
Presets.apply("b:street_chase")
tick(90)
for _, fps in { 30, 60, 120 } do
	DT = 1 / fps
	local tag = string.format("SUV street chase %d FPS", fps)
	world.axes.RX, world.axes.RY, world.look_lr, world.look_ud = 0, 0, 0, 0
	world.look, world.gp_hold = 0, false
	world.gp_yaw, world.gp_pitch = 0, -4
	tick(fps)
	world.gp_hold, world.gp_yaw, world.gp_pitch = true, 48, -5
	tick(fps)
	reset_pop()
	local rest_h = world.cam.z - world.car.z
	local rest_yaw = world.cam.yaw
	local rx, ry, rz = rel()
	world.axes.RX, world.gp_yaw = -0.4, 49
	tick()
	local yaw_step = diff(world.cam.yaw, rest_yaw)
	local nx, ny, nz = rel()
	local jump = math.sqrt((nx - rx) ^ 2 + (ny - ry) ^ 2 + (nz - rz) ^ 2)
	check(math.abs(yaw_step - 1) < 0.15, string.format("%s 1° game turn from a stale 48° heading moves %.2f°", tag, yaw_step))
	check(math.abs((world.cam.z - world.car.z) - rest_h) < 0.04 and jump < 0.12,
		string.format("%s first look keeps height %.3f -> %.3f, step %.3f m", tag, rest_h, world.cam.z - world.car.z, jump))
	world.axes.RX = 0
	world.look, world.gp_hold = 0, false
	world.gp_yaw, world.gp_pitch = 0, -4
	tick(fps)
	rest_h = world.cam.z - world.car.z
	world.gp_hold = true
	world.axes.RY, world.gp_pitch = -0.4, -5
	tick()
	check(math.abs((world.cam.z - world.car.z) - rest_h) < 0.12,
		string.format("%s 1° look down orbits from the live height (%.3f -> %.3f)", tag, rest_h, world.cam.z - world.car.z))
	world.axes.RY = 0
	world.look, world.gp_hold = 0, false
	world.gp_yaw, world.gp_pitch = 0, -4
	tick(fps)
	world.speed, world.gas = 18, true
	reset_pop()
	rx, ry, rz = rel()
	local max_step, max_h = 0, 0
	for _ = 1, fps * 2 do
		world.car.y += 18 * DT
		tick()
		nx, ny, nz = rel()
		max_step = math.max(max_step, math.sqrt((nx - rx) ^ 2 + (ny - ry) ^ 2 + (nz - rz) ^ 2))
		max_h = math.max(max_h, math.abs(nz - rz))
		rx, ry, rz = nx, ny, nz
	end
	check(max_step < 0.08 and max_h < 0.04 and world.pop_count == 0,
		string.format("%s straight drive step %.3f m, height %.3f m, %s", tag, max_step, max_h, pop_report()))
	world.speed, world.gas = 0, false
	world.car.z, world.fwd.z = 30, 0
	world.look, world.gp_hold = 0, false
	world.gp_yaw, world.gp_pitch = 0, -4
	tick(fps)
end
-- Descent: the chase shot lifts for the road behind. A sideways look must not drop that height in one frame.
DT = 1 / 60
Presets.apply("b:street_chase")
world.fwd.x, world.fwd.y, world.fwd.z = 0, math.cos(math.rad(-14)), math.sin(math.rad(-14))
world.speed, world.gas = 16, true
for _ = 1, 90 do
	world.car.y += math.cos(math.rad(-14)) * 16 / 60
	world.car.z += math.sin(math.rad(-14)) * 16 / 60
	world.ground_z = world.car.z
	tick()
end
world.look, world.gp_hold = 0, false
tick(20)
local hill_h = world.cam.z - world.car.z
world.gp_hold = true
world.axes.RX, world.gp_yaw = 0.5, world.gp_yaw - 8
tick()
check(math.abs((world.cam.z - world.car.z) - hill_h) < 0.08,
	string.format("a sideways look on a descent keeps the live height (%.3f -> %.3f)", hill_h, world.cam.z - world.car.z))
world.axes.RX, world.speed, world.gas = 0, 0, false
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
world.car.z, world.ground_z = 30, 30
world.skip_hud, world.pop_oracle, DT = false, false, old_dt
