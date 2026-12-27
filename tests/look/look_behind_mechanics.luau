-- Look behind keeps the game's mechanics
start_driving()

do
	local start_x, start_y = world.car.x, world.car.y
	local function signed(): number
		return ((world.cam.yaw - car_yaw_deg() + 180) % 360) - 180
	end
	local function off_rear(): number
		return math.abs(((signed() - 180 + 180) % 360) - 180)
	end
	local function settle(stick: boolean)
		world.pads.RS, world.look_behind = nil, false
		world.gas, world.brake = false, false
		world.look_lr, world.look_ud = 0, 0
		world.fwd.x, world.fwd.y = 0, 1
		world.gp_yaw, world.gp_pitch = car_yaw_deg(), Config.get("cam_pitch")
		world.axes.RX = if stick then 0.2 else 0
		tick()
		world.axes.RX = 0
		for _ = 1, 150 do
			world.car.y += 8 / 60
			tick()
		end
	end
	Presets.apply("b:cinematic")
	settle(true)
	world.look_behind = true
	tick()
	check(off_rear() < 15, string.format("a look-behind key gives the rear view on that frame (%.0f deg off)", off_rear()))
	world.look_behind = false
	tick()
	check(math.abs(signed()) < 10, string.format("and letting the key go gives the chase shot back (%.0f deg)", signed()))
	-- The game turns its hidden camera around while the mouse or the stick is moving.
	for _, device in { "mouse", "stick" } do
		for _, cut in { true, false } do
			settle(device == "stick")
			local worst_in, worst_out = 0.0, 0.0
			local function nudge()
				if device == "mouse" then
					world.look_lr = 0.01
				else
					world.axes.RX = 0.35
				end
			end
			world.pads.RS = true
			for i = 1, 40 do
				nudge()
				world.gp_yaw = car_yaw_deg() + (if cut then 180 else math.min(180, i * 9))
				world.car.y += 8 / 60
				tick()
				-- The stick click waits a moment for the other half of the Focus chord.
				if i > 3 then
					worst_in = math.max(worst_in, off_rear())
				end
			end
			world.pads.RS = nil
			for i = 1, 40 do
				nudge()
				world.gp_yaw = car_yaw_deg() + (if cut then 0 else math.max(0, 180 - i * 9))
				world.car.y += 8 / 60
				tick()
				worst_out = math.max(worst_out, math.abs(signed()))
			end
			world.look_lr, world.axes.RX = 0, 0
			local label = string.format("%s moving, game camera %s", device, if cut then "cuts" else "swings")
			check(worst_in < 45, string.format("%s: the rear view holds (worst %.0f deg off)", label, worst_in))
			check(worst_out < 45, string.format("%s: release goes to chase (worst %.0f deg)", label, worst_out))
		end
	end
	-- Nothing but the player moves a held rear view. Drive hard, slide, reverse, burn out and
	-- shake, with the hidden camera thrown around and the stick leaning from the click.
	local smooth_was, drunk_was = Config.get("cam_smoothing"), Config.get("drunk_enabled")
	Config.set("cam_smoothing", 3)
	Config.set("drunk_enabled", true)
	for _, key in { "b:cinematic", "b:street_chase", "b:rider_close", "b:low_tight" } do
		for _, echo in { false, true } do
			Presets.apply(key)
			settle(true)
			world.gp_echo = echo
			world.relative_yaw = 0
			tick(4)
			world.pads.RS = true
			tick(3)
			local held_pitch = world.cam.pitch
			local worst, worst_pitch, worst_roll, dark = 0.0, 0.0, 0.0, 0
			for i = 1, 420 do
				local turn = if i < 200 then math.sin(i / 14) * 2.2 else 0
				local a = math.atan2(-world.fwd.x, world.fwd.y) + math.rad(turn)
				world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
				world.gas = i < 200 or i > 320
				world.brake = i >= 200
				local v = if i < 200 then 22 elseif i <= 320 then -6 else 0
				world.car.x += world.fwd.x * v / 60 + (if i < 200 then world.fwd.y * 6 / 60 else 0)
				world.car.y += world.fwd.y * v / 60
				world.gp_yaw = car_yaw_deg() + (i * 37) % 360
				world.gp_pitch = -5 + (i % 9) * 3
				world.axes.RX, world.axes.RY = 0.22, -0.18
				world.look_lr, world.look_ud = 0.3, 0.25
				tick()
				worst = math.max(worst, off_rear())
				worst_pitch = math.max(worst_pitch, math.abs(world.cam.pitch - held_pitch))
				worst_roll = math.max(worst_roll, math.abs(world.cam.roll or 0))
				if not world.cam.rendering then
					dark += 1
				end
			end
			world.axes.RX, world.axes.RY = 0, 0
			world.look_lr, world.look_ud = 0, 0
			local label = Presets.label() .. (if echo then ", echoed getters" else "")
			check(dark == 0, string.format("%s: held look-behind never leaves CineCam (%d ticks off)", label, dark))
			check(worst < 1.5, string.format("%s: nothing turns a held look-behind (worst %.2f deg)", label, worst))
			check(worst_pitch < 1.5 and worst_roll < 0.5, string.format("%s: nothing tilts it (pitch %.2f, roll %.2f deg)", label, worst_pitch, worst_roll))
			world.brake, world.gas = false, false
			local from = signed()
			for _ = 1, 20 do
				world.axes.RX = 1
				world.relative_yaw -= 2
				tick()
			end
			world.axes.RX = 0
			local turned = ((signed() - from + 180) % 360) - 180
			tick(40)
			local rest = ((signed() - from + 180) % 360) - 180
			check(turned < -30, string.format("%s: the stick turns it right (%.0f deg)", label, turned))
			check(math.abs(rest - turned) < 1, string.format("%s: and it stays where the player left it (%.0f -> %.0f deg)", label, turned, rest))
			world.pads.RS = nil
			world.gp_echo = false
			world.relative_yaw = nil
			tick()
		end
	end
	Config.set("cam_smoothing", smooth_was)
	Config.set("drunk_enabled", drunk_was)
	Presets.apply("b:cinematic")
	-- The angle from before the press comes back.
	settle(false)
	for _ = 1, 10 do
		mouse_look(4)
		tick()
	end
	tick(12)
	local before = signed()
	world.look_behind = true
	world.gp_yaw += 180
	tick(20)
	world.look_behind = false
	world.gp_yaw -= 180
	tick()
	check(math.abs(before) > 25 and math.abs(signed() - before) < 4, string.format("release gives the earlier look back (%.0f -> %.0f deg)", before, signed()))
	for _ = 1, 150 do
		world.car.y += 8 / 60
		tick()
	end
	check(math.abs(signed() - before) < 6, string.format("and the mouse look stays there (%.0f -> %.0f deg)", before, signed()))
	-- The car turning under a hidden camera that never moves is no recenter.
	local held_world = world.cam.yaw
	for _ = 1, 60 do
		local a = math.atan2(-world.fwd.x, world.fwd.y) + math.rad(before / 60)
		world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
		world.car.x += world.fwd.x * 8 / 60
		world.car.y += world.fwd.y * 8 / 60
		tick()
	end
	for _ = 1, 150 do
		world.car.x += world.fwd.x * 8 / 60
		world.car.y += world.fwd.y * 8 / 60
		tick()
	end
	check(math.abs(((world.cam.yaw - held_world + 180) % 360) - 180) < 8, string.format("the car lining up with the game camera does not recenter the mouse (%.0f -> %.0f deg, world %.1f held %.1f gp %.1f)", before, signed(), world.cam.yaw, held_world, world.gp_yaw))
	-- Reverse on the mouse, with Input mode still on Controller.
	settle(false)
	mouse_look(0.5)
	tick()
	local rev_from, worst_rev = signed(), 0.0
	for _ = 1, 240 do
		back_up(4)
		tick()
		worst_rev = math.max(worst_rev, math.abs(signed() - rev_from))
	end
	check(world.cam.rendering and worst_rev < 8, string.format("reverse keeps the mouse angle on the preset (moved %.1f deg)", worst_rev))
	settle(true)
	for _ = 1, 240 do
		back_up(4)
		tick()
	end
	check(world.cam.rendering and off_rear() < 15, string.format("reverse on the stick still swings to the front (%.0f deg off)", off_rear()))
	world.gas = true
	for _ = 1, 200 do
		world.car.y += 8 / 60
		tick()
	end
	settle(true)
	-- A pad resting off centre next to a slow mouse.
	world.axes.RX = 0.03
	local slow = signed()
	for _ = 1, 40 do
		world.look_lr = 0.06
		world.gp_yaw -= 1
		tick()
	end
	world.axes.RX, world.look_lr = 0, 0
	check(signed() - slow < -30, string.format("a resting stick does not swallow a slow mouse (%.0f deg)", signed() - slow))
	-- Later walls sit at fixed world positions, so put the car back.
	world.car.x, world.car.y = start_x, start_y
	settle(true)
	Presets.reset_to_default()
	tick(80)
end
