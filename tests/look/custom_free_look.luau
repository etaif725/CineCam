-- Custom free-look while driving
start_driving()

local old_dt = DT
local function delta(a, b)
	return (a - b + 180) % 360 - 180
end
world.skip_hud, world.pop_oracle = true, true
world.veh_handle = "FREE_LOOK_000001"
world.speed, world.gas = 18, true
world.boxes = {}
world.car.x, world.car.y, world.car.z = 0, 0, 30
world.ground_z = 29.5
local function drive()
	world.car.x += world.fwd.x * world.speed * DT
	world.car.y += world.fwd.y * world.speed * DT
	tick()
end
tick(120)
Presets.apply("b:street_chase")
Config.set("cam_framing_only", false)
Config.set("cam_height", 3.1)
Config.set("cam_distance", 7.5)
Config.set("cam_pitch", -11)
Config.set("fx_strength", 0)
Config.set("speed_rumble", false)
Config.set("drunk_enabled", false)
for _, fps in { 30, 60, 120 } do
	DT = 1 / fps
	for _, mode in { "controller", "mkb" } do
		local tag = string.format("custom %s %d FPS", mode, fps)
		local pad = mode == "controller"
		Config.set("cam_input", mode)
		Config.set("cam_autocenter", "off")
		Config.set("cam_look", false)
		world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
		world.gp_yaw, world.gp_pitch, world.look, world.gp_hold = 0, -5, 0, false
		world.axes.RX, world.axes.RY, world.look_lr, world.look_ud = 0, 0, 0, 0
		for _ = 1, fps * 2 do drive() end
		Config.set("cam_look", true)
		for _ = 1, fps do drive() end
		reset_pop()
		local base_z, base_pitch, last = world.cam.z, world.cam.pitch, world.cam.yaw
		world.axes.RX, world.axes.RY = if pad then 1 else 0, if pad then 1 else 0
		world.look_lr, world.look_ud = if pad then 0 else 1, if pad then 0 else -1
		for _ = 1, fps / 2 do drive() end
		check(math.abs(delta(world.cam.yaw, last)) < 0.1 and math.abs(world.cam.pitch - base_pitch) < 0.1
			and math.abs(world.cam.z - base_z) < 0.02, tag .. " held inputs cannot move a frozen game camera")
		world.axes.RY, world.look_ud = 0, 0
		local travel, jitter, height, tilt = 0, 0, 0, 0
		world.axes.RX, world.look_lr = if pad then 0.7 else 0, if pad then 0 else 0.7
		for i = 1, 4 * fps do
			world.gp_yaw = delta(-90 * i / fps, 0)
			world.gp_pitch = if i % 2 == 0 then -22 else -16
			drive()
			local step = delta(world.cam.yaw, last)
			travel, last = travel + step, world.cam.yaw
			jitter = math.max(jitter, math.abs(step + 90 / fps))
			height = math.max(height, math.abs(world.cam.z - base_z))
			tilt = math.max(tilt, math.abs(world.cam.pitch - base_pitch))
		end
		check(math.abs(travel + 360) < 1 and jitter < 0.2 and height < 0.02 and tilt < 0.1 and world.pop_count == 0,
			string.format("%s orbit %.2f°, jitter %.2f°, height drift %.3fm, tilt %.2f°, pops %d", tag, travel, jitter, height, tilt, world.pop_count))
		for i = 1, fps do
			world.gp_yaw = -90 * i / fps
			drive()
		end
		world.axes.RX, world.look_lr = 0, 0
		local side, yaw_error, pitch_step = world.cam.yaw, 0, 0
		world.gp_pitch = -5
		drive()
		for _, sign in { 1, -1 } do
			world.axes.RY, world.look_ud = if pad then sign * 0.5 else 0, if pad then 0 else -sign * 0.5
			for i = 1, math.floor(fps / 5) do
				world.gp_yaw = if i % 2 == 0 then -3 else 2
				world.gp_pitch += sign * 35 / fps
				local before = world.cam.pitch
				drive()
				yaw_error = math.max(yaw_error, math.abs(delta(world.cam.yaw, side)))
				pitch_step = math.max(pitch_step, math.abs(world.cam.pitch - before))
			end
			if sign == 1 then
				check(math.abs(world.cam.pitch - base_pitch - 7) < 0.1 and world.cam.z < base_z - 0.2, tag .. " only the game's 7° of pitch tilts the custom boom")
			end
		end
		world.axes.RY, world.look_ud, world.gp_yaw = 0, 0, 0
		for _ = 1, fps do drive() end
		check(yaw_error < 0.2 and pitch_step < 1.6 and math.abs(delta(world.cam.yaw, side)) < 0.2 and math.abs(world.cam.z - base_z) < 0.03,
			string.format("%s vertical round trip, yaw error %.2f°, pitch step %.2f°, final %.2f°", tag, yaw_error, pitch_step, world.cam.yaw))
		world.axes.RX, world.look_lr = if pad then 0.7 else 0, if pad then 0 else 0.7
		last = world.cam.yaw
		world.relative_yaw = 0
		local worst = 0
		for i = 1, fps * 2 do
			local turn = math.rad(35 * i / fps)
			world.fwd.x, world.fwd.y = -math.sin(turn), math.cos(turn)
			world.gp_echo = i > fps / 3 and i < fps
			world.gp_yaw = -52 * i / fps
			world.relative_yaw = world.gp_yaw
			drive()
			local step = delta(world.cam.yaw, last)
			local expected = -52 / fps
			worst, last = math.max(worst, math.abs(step - expected)), world.cam.yaw
		end
		check(worst < 0.25 and world.pop_count == 0, string.format("%s resume through steering and echo, max step error %.2f°", tag, worst))
		world.relative_yaw = nil
		world.axes.RX, world.look_lr, world.gp_echo = 0, 0, false
	end
end
world.skip_hud, world.pop_oracle, world.gas, DT = false, false, false, old_dt
