-- Street chase: short bridge
start_driving()
world.hold_chase = true -- measures the steady shot between cutaways

;(function()
	print("-- street chase: short bridge")
	Presets.apply("b:street_chase")
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	world.car.x, world.car.y, world.car.z = 0, 0, 30
	world.ground_z = 29.5
	world.speed = 14
	tick(80)
	local street_flat = world.cam.z
	local street_rel = world.cam.z - world.car.z
	local deck_top = world.car.z + 1.45
	local deck_y0, deck_y1 = world.car.y + 14, world.car.y + 42
	world.decks = { { -10, deck_y0, 10, deck_y1, deck_top } }
	world.boxes = { { -10, deck_y0, world.ground_z, 10, deck_y1, deck_top } }
	local before_rise, floor_hits = street_flat, 0
	for _ = 1, 90 do
		world.car.y += 14 / 60
		if world.car.y >= deck_y0 and world.car.y <= deck_y1 then
			world.car.z = deck_top
		end
		tick()
		if world.car.y < deck_y0 then
			before_rise = math.max(before_rise, world.cam.z)
		end
		if world.car.y >= deck_y0 and world.cam.z < world.car.z + 0.55 then
			floor_hits += 1
		end
	end
	check(before_rise < street_flat + 0.35, string.format("Street chase does not rise before the short bridge (%.2f -> %.2f)", street_flat, before_rise))
	check(floor_hits == 0, string.format("and the lens never drops to the floor (%d ticks)", floor_hits))
	check(world.car.y >= deck_y0 and world.cam.z > deck_top + 0.7, string.format("on the bridge the camera stays above the deck (%.2f m)", world.cam.z - deck_top))
	for _ = 1, 80 do
		world.car.y += 14 / 60
		if world.car.y > deck_y1 then
			world.car.z = 30
		elseif world.car.y >= deck_y0 then
			world.car.z = deck_top
		end
		tick()
		if world.cam.z < world.car.z + 0.55 then
			floor_hits += 1
		end
	end
	check(floor_hits == 0, "leaving the bridge still keeps the camera off the floor")
	world.boxes = {}
	world.decks = {}
	local drop_step, prev_drop = 0.0, world.cam.z
	for _ = 1, 90 do
		world.car.y += 14 / 60
		world.car.z = 30
		tick()
		drop_step = math.max(drop_step, math.abs(world.cam.z - prev_drop))
		prev_drop = world.cam.z
	end
	check(drop_step < 0.16, string.format("after the drop the camera eases back like suspension (largest step %.2f m)", drop_step))
	check(math.abs((world.cam.z - world.car.z) - street_rel) < 0.35, string.format("and settles on the Street chase height (%.2f -> %.2f)", street_rel, world.cam.z - world.car.z))
	world.speed = 0
	world.ground_z = 30.0
	Presets.reset_to_default()
	tick(60)
end)()

;(function()
	local keep = { x = world.car.x, y = world.car.y, z = world.car.z, ground = world.ground_z, speed = world.speed,
		gyaw = world.gp_yaw, gpitch = world.gp_pitch, boxes = world.boxes, decks = world.decks }
	local ground_native = natives["MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD"]
	local drunk = Config.get("drunk_enabled")
	Config.set("drunk_enabled", false)
	world.boxes, world.decks = {}, {}
	world.ground_z = -100
	local road = function(_y) return 0 end
	natives["MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD"] = function(_x, y, z, out_z, out_n)
		local g = road(y) + 50
		if z < g then
			return false
		end
		local slope = road(y + 0.5) - road(y - 0.5)
		local n = math.sqrt(1 + slope * slope)
		buffer.writef32(out_z, 0, g)
		buffer.writef32(out_n, 0, 0)
		buffer.writef32(out_n, 4, -slope / n)
		buffer.writef32(out_n, 8, 1 / n)
		return true
	end
	local function heading(deg)
		local a = math.rad(deg)
		world.fwd.x, world.fwd.y, world.fwd.z = -math.sin(a), math.cos(a), 0
	end
	local function start(key)
		road = function(_y) return 0 end
		heading(0)
		world.car.x, world.car.y, world.car.z = 0, 0, 50.5
		world.gp_yaw, world.gp_pitch = 0, Config.get("cam_pitch")
		Presets.apply(key)
		tick(200)
	end
	local function go(speed)
		world.car.x += world.fwd.x * speed / 60
		world.car.y += world.fwd.y * speed / 60
		tick()
	end
	local function rel()
		local dx, dy = world.cam.x - world.car.x, world.cam.y - world.car.y
		local fl = math.sqrt(world.fwd.x ^ 2 + world.fwd.y ^ 2)
		local hx, hy = world.fwd.x / fl, world.fwd.y / fl
		return -(dx * hx + dy * hy), dx * hy - dy * hx, world.cam.z - world.car.z
	end
	local function off_deg(a, b)
		return ((a - b + 180) % 360) - 180
	end

	print("-- preset framing matches 2.0.0 on a hill")
	for _, key in { "b:coil_v15", "b:cinematic", "b:rider_close", "b:rider_far" } do
		start(key)
		local _, _, flat = rel()
		road = function(y) return math.max(0, y - 10) * 0.08 end
		local high = flat
		for _ = 1, 300 do
			local s = (road(world.car.y + 1.4) - road(world.car.y - 1.4)) / 2.8
			local n = math.sqrt(1 + s * s)
			world.fwd.x, world.fwd.y, world.fwd.z = 0, 1 / n, s / n
			world.car.y += 20 / 60 / n
			world.car.z = road(world.car.y) + 50.5
			tick()
			local _, _, up = rel()
			high = math.max(high, up)
		end
		check(high < flat + 0.25, string.format("%s keeps its height on a hill (%.2f -> %.2f m)", key, flat, high))
	end

	print("-- the lens comes down with a car that stops after a drop")
	for _, key in { "b:coil_v15", "b:cinematic", "b:street_chase" } do
		start(key)
		local _, _, flat = rel()
		world.car.z += 3
		world.car.y += 0.2
		tick(1)
		tick(120)
		world.car.z -= 3
		world.car.y += 0.2
		tick(1)
		tick(120)
		local _, _, up = rel()
		check(math.abs(up - flat) < 0.05, string.format("%s settles on its preset height while parked (%.2f, was %.2f m)", key, up, flat))
	end

	print("-- cinematic chase motion")
	start("b:cinematic")
	local rest_back, _, rest_up = rel()
	local rest_fov = world.cam.fov
	local v, far, jump, last_back = 0, rest_back, 0, rest_back
	for _ = 1, 180 do
		v = math.min(v + 8 / 60, 24)
		go(v)
		local back = rel()
		far = math.max(far, back)
		jump = math.max(jump, math.abs(back - last_back))
		last_back = back
	end
	check(math.abs(far - rest_back) < 0.03, string.format("a launch holds distance (%.2f -> %.2f m)", rest_back, far))
	for _ = 1, 360 do
		go(24)
	end
	local cruise = rel()
	check(math.abs(cruise - rest_back) < 0.35, string.format("a steady cruise returns to the preset distance (%.2f m, preset %.2f)", cruise, rest_back))
	local near, brake_roll = cruise, 0
	last_back = cruise
	Config.set("brake_fov", true)
	world.brake = true
	local lens_error = 0
	while v > 0 do
		v = math.max(0, v - 12 / 60)
		go(v)
		lens_error = math.max(lens_error, math.abs(world.cam.fov - rest_fov))
		local back = rel()
		near = math.min(near, back)
		jump = math.max(jump, math.abs(back - last_back))
		last_back = back
		brake_roll = math.max(brake_roll, math.abs(world.cam.roll or 0))
	end
	world.brake = false
	Config.reset("brake_fov")
	check(lens_error < 0.01, "Cinematic chase keeps its focal length even with braking FOV enabled")
	check(math.abs(near - rest_back) < 0.03, string.format("hard braking holds distance (%.2f m)", near))
	check(brake_roll < 0.4, string.format("and braking never sets off the crash shake (%.2f deg)", brake_roll))
	check(jump < 0.06, string.format("the dolly glides (largest step %.3f m)", jump))
	tick(420)
	local back, _, up = rel()
	check(math.abs(back - rest_back) < 0.05 and math.abs(up - rest_up) < 0.05 and math.abs(world.cam.fov - rest_fov) < 0.1,
		string.format("and the parked shot is the preset again (%.2f m back, %.2f up, %.1f FOV)", back, up, world.cam.fov))

	for _, side in { 1, -1 } do
		start("b:cinematic")
		for _ = 1, 150 do
			go(18)
		end
		local a, lead, bank, seen, worst_x = 0, 0, 0, 0, 0
		local previous, peak_rate = world.cam.yaw, 0
		for i = 1, 120 do
			a += side * 0.7
			heading(a)
			go(18)
			peak_rate = math.max(peak_rate, math.abs(off_deg(world.cam.yaw, previous)) / DT)
			previous = world.cam.yaw
			local dx, dy = world.car.x - world.cam.x, world.car.y - world.cam.y
			local boom = math.deg(math.atan2(-dx, dy))
			lead = side * off_deg(world.cam.yaw, boom)
			bank = -side * (world.cam.roll or 0)
			local half = world.cam.fov / 2
			worst_x = math.max(worst_x, math.abs(off_deg(boom, world.cam.yaw)) / half)
			-- The road 25 m on, along the arc the car is driving.
			local ahead = math.rad(a + side * 0.7 * 60 * 25 / 18 / 2)
			local px, py = world.car.x - math.sin(ahead) * 25 - world.cam.x, world.car.y + math.cos(ahead) * 25 - world.cam.y
			if i > 40 and math.abs(off_deg(math.deg(math.atan2(-px, py)), world.cam.yaw)) < half then
				seen += 1
			end
		end
		local name = if side > 0 then "left" else "right"
		check(math.abs(peak_rate - 42) <= 4.2, string.format("a tight %s bend pans at %.2f deg/s for a 42 deg/s turn", name, peak_rate))
		-- The lens and boom must turn together throughout the bend.
		local turn = math.tanh(42 / 38)
		check(math.abs(lead) < 0.1, string.format("a %s corner keeps the lens on the car (%.1f deg)", name, lead))
		check(math.abs(bank - 2.4 * turn) < 0.15, string.format("and banks into the corner (%.1f deg)", bank))
		check(worst_x < 0.01, string.format("the car stays centered through the bend (%.2f%% of the way out)", worst_x * 100))
		check(seen == 80, string.format("and the road ahead stays on screen (%d of 80 ticks)", seen))
	end

	-- Replay the same steering in real seconds. Measure the projected car, not
	-- boom lag: a lagging boom and a panning lens can cancel or amplify each other.
	do
		local old_dt, old_speed, old_hud, old_frame = DT, world.speed, world.skip_hud, world.frame_time
		world.skip_hud = true
		-- Guard composition here. steering_comfort checks pan speed and acceleration.
		for _, fps in { 30, 60, 120, 0 } do
			for _, sway in { true, false } do
				local peak, residual, bank, misses, rebound = 0, 0, 0, 0, 0
				for _, sign in { -1, 1 } do
					DT = old_dt
					world.frame_time = DT
					world.speed = 18
					start("b:cinematic")
					Config.set("drunk_enabled", sway)
					local t, frame, nearest = -1.5, 0, 1
					while t < 7.5 do
						frame += 1
						DT = if fps == 0 then (if frame % 2 == 0 then 0.012 else 0.028) else 1 / fps
						world.frame_time = DT
						t += DT
						-- One lane change, three quick reversals, then a sustained bend.
						local a = if t < 0 then 0 elseif t < 1 then 9 * math.sin(math.pi * t)^2
							elseif t < 3 then 8 * math.sin(2 * math.pi * t)
							else 32 * math.clamp(t - 4, 0, 2)
						heading(sign * a)
						world.car.x += world.fwd.x * world.speed * DT
						world.car.y += world.fwd.y * world.speed * DT
						tick()
						local visible, sx = car_in_frame()
						local arc = if t >= 4 and t < 6 then sign * 32 * 25 / 36 else 0
						local ahead = math.rad(sign * a + arc)
						if not visible or not truth_project(world.car.x - 25 * math.sin(ahead),
							world.car.y + 25 * math.cos(ahead), world.car.z) then
							misses += 1
						end
						if t >= 0 and t < 3 then
							peak = math.max(peak, math.abs(sx - 0.5))
						elseif (t > 3.6 and t < 4) or t > 6.6 then
							residual = math.max(residual, math.abs(sx - 0.5))
						end
						if t > 6.15 then
							nearest = math.min(nearest, math.abs(sx - 0.5))
							rebound = math.max(rebound, math.abs(sx - 0.5) - nearest)
						end
						bank = math.max(bank, math.abs(world.cam.roll or 0))
					end
				end
				local label = string.format("grounded %s sway=%s", if fps == 0 then "uneven" else tostring(fps), tostring(sway))
				check(peak <= 0.015 and residual < 0.01 and rebound < 0.008 and bank > 1.2 and bank < 2.2 and misses == 0,
					string.format("%s: peak %.4f, settled %.4f, rebound %.4f, bank %.2f, road misses %d",
						label, peak, residual, rebound, bank, misses))
			end
		end
		DT, world.speed, world.skip_hud, world.frame_time = old_dt, old_speed, old_hud, old_frame
		Config.set("drunk_enabled", false)
	end

	-- A crash hits the rig once, then it is over.
	start("b:cinematic")
	world.speed = 28
	for _ = 1, 200 do
		go(28)
	end
	world.speed = 0
	local shake, dip, dips, pitch, descending = 0, 0, 0, world.cam.pitch, false
	local rest_pitch = pitch
	for _ = 1, 45 do
		tick()
		shake = math.max(shake, math.abs(world.cam.roll or 0))
		if world.cam.pitch < pitch - 0.02 and not descending then
			dips += 1
			descending = true
		elseif world.cam.pitch > pitch + 0.02 then
			descending = false
		end
		dip = math.max(dip, rest_pitch - world.cam.pitch)
		pitch = world.cam.pitch
	end
	check(shake < 0.25 and dips == 1 and dip > 0.4 and dip < 1.2,
		string.format("grounded impact compresses once (%d dips, %.2f deg, roll %.2f)", dips, dip, shake))
	tick(90)
	local after = 0
	for _ = 1, 60 do
		tick()
		after = math.max(after, math.abs(world.cam.roll or 0))
	end
	check(after < 0.25, string.format("and the shake is gone two seconds later (%.2f deg)", after))

	-- With Effects at zero the preset is only a chase camera.
	start("b:cinematic")
	Config.set("fx_strength", 0)
	tick(60)
	local calm_far, calm_roll = 0, 0
	v = 0
	for _ = 1, 150 do
		v = math.min(v + 8 / 60, 24)
		go(v)
		calm_far = math.max(calm_far, (rel()))
		calm_roll = math.max(calm_roll, math.abs(world.cam.roll or 0))
	end
	check(calm_far < rest_back + 0.05 and calm_roll < 0.02, string.format("Effects at zero turns the motion off (%.2f m back, %.2f deg)", calm_far, calm_roll))

	-- Other presets never pick the motion up.
	start("b:street_chase")
	local tight_back = rel()
	local tight_far = tight_back
	v = 0
	for _ = 1, 150 do
		v = math.min(v + 8 / 60, 24)
		go(v)
		tight_far = math.max(tight_far, (rel()))
	end
	check(tight_far < tight_back + 0.05, string.format("Street chase keeps its own distance on a launch (%.2f -> %.2f m)", tight_back, tight_far))

	natives["MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD"] = ground_native
	Config.set("drunk_enabled", drunk)
	heading(0)
	world.car.x, world.car.y, world.car.z = keep.x, keep.y, keep.z
	world.ground_z, world.speed = keep.ground, keep.speed
	world.gp_yaw, world.gp_pitch = keep.gyaw, keep.gpitch
	world.boxes, world.decks = keep.boxes, keep.decks
	Presets.reset_to_default()
	tick(120)
end)()

-- Nose down, backing up the hill. Chase presets keep the camera and the rider in frame.
world.gp_yaw = car_yaw_deg()
world.gp_pitch = Config.get("cam_pitch")
tick(30)
for _, key in { "b:cinematic", "b:rider_close" } do
	Presets.apply(key)
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	tick(80)
	local down = math.rad(16)
	world.fwd.x, world.fwd.y, world.fwd.z = 0, math.cos(down), -math.sin(down)
	world.brake = true
	for _ = 1, 360 do
		world.car.y -= math.cos(down) * 4 / 60
		world.car.z += math.sin(down) * 4 / 60
		tick()
	end
	check(world.cam.rendering, string.format("%s keeps the chase camera on hill reverse", key))
	world.brake = false
	world.gas = true
	for _ = 1, 120 do
		world.car.y += math.cos(down) * 6 / 60
		world.car.z -= math.sin(down) * 6 / 60
		tick()
	end
	world.gas = false
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	tick(80)
	check(world.cam.rendering, string.format("%s chase returns after hill reverse", key))
end
Presets.reset_to_default()
tick(60)
