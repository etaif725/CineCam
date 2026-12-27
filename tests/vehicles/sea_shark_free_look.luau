-- Sea Shark Rider close: free look on water
start_driving()

local old_dt = DT
local function diff(a, b)
	return (a - b + 180) % 360 - 180
end
world.skip_hud, world.pop_oracle = true, true
world.boat, world.rider, world.vtype, world.vmodel, world.vclass = true, true, "boat", "seashark", 14
world.bbox = { -0.64, -1.825, -0.35, 0.64, 1.825, 1.15 }
world.veh_handle = "SEASHARK_LOOK_01"
world.boxes, world.ground_z, world.water_z = {}, 10, 30
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
world.car.x, world.car.y, world.car.z = 0, 0, 30
world.speed, world.gas, world.brake = 0, false, false
world.gp_echo, world.gp_hold, world.look = false, true, 0
tick(90)
Presets.apply("b:rider_close")
Config.set("cam_framing_only", false)
Config.set("cam_input", "controller")
Config.set("cam_autocenter", "console")
for _, fps in { 30, 60, 120 } do
	DT = 1 / fps
	for _, collision in { false, true } do
		local tag = string.format("Sea Shark %d FPS collision=%s", fps, tostring(collision))
		Config.set("cam_collision", collision)
		Config.set("cam_look", false)
		world.gp_yaw, world.gp_pitch = 52, -5
		world.axes.RX, world.axes.RY, world.look_lr, world.look_ud = 0, 0, 0, 0
		tick(fps * 2)
		Config.set("cam_look", true)
		tick(fps)
		reset_pop()
		local yaw, height = world.cam.yaw, world.cam.z
		world.axes.RX, world.gp_yaw = -0.4, 53
		tick()
		local start = diff(world.cam.yaw, yaw)
		check(math.abs(start - 1) < 0.1, string.format("%s 1° game turn from a stale 52° heading moves %.2f°", tag, start))
		world.axes.RX = 0
		local worst_z, last_z, rest_pitch, pitch_error = 0, world.cam.z, world.cam.pitch, 0
		local tilts = { -1, 0, 1, 0 }
		for i = 1, 20 do
			local tilt = tilts[(i - 1) % #tilts + 1]
			world.axes.RY = if -5 + tilt < world.gp_pitch then -0.4 else 0.4
			world.gp_pitch = -5 + tilt
			tick()
			pitch_error = math.max(pitch_error, math.abs(world.cam.pitch - rest_pitch - tilt))
			worst_z = math.max(worst_z, math.abs(world.cam.z - last_z))
			last_z = world.cam.z
		end
		check(pitch_error < 0.1 and worst_z < 0.065 and math.abs(last_z - height) < 0.01,
			string.format("%s pitch reversals, error %.2f°, worst height step %.3f m", tag, pitch_error, worst_z))
		world.axes.RY, world.axes.RX, world.speed = 0, -0.7, 15
		local prev, max_yaw_error, max_height_step, travel = world.cam.yaw, 0, 0, 0
		local dx, dy, max_step = world.cam.x - world.car.x, world.cam.y - world.car.y, 0
		for i = 1, fps * 4 do
			local wave = math.sin(i * DT * 12)
			world.car.y += 15 * DT
			world.car.z, world.fwd.z = 30 + 0.22 * wave, 0.2 * wave
			world.gp_yaw = diff(53 + 90 * i / fps, 0)
			tick()
			local step = diff(world.cam.yaw, prev)
			max_yaw_error = math.max(max_yaw_error, math.abs(step - 90 / fps))
			max_height_step = math.max(max_height_step, math.abs(world.cam.z - last_z))
			local x, y = world.cam.x - world.car.x, world.cam.y - world.car.y
			max_step = math.max(max_step, math.sqrt((x - dx)^2 + (y - dy)^2))
			dx, dy = x, y
			prev, last_z, travel = world.cam.yaw, world.cam.z, travel + step
		end
		check(max_yaw_error < 0.25 and math.abs(travel - 360) < 0.5 and max_height_step < 3.5 / fps and max_step < 6 / fps and world.pop_count == 0,
			string.format("%s orbit in waves %.2f°, yaw error %.2f°, XY/Z step %.3f/%.3f m, %s", tag, travel, max_yaw_error, max_step, max_height_step, pop_report()))
		world.car.z, world.fwd.z, world.speed, world.axes.RX = 30, 0, 0, 0
	end
end
world.skip_hud, world.pop_oracle, DT = false, false, old_dt
