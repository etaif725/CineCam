world.hold_chase = true -- measures the steady shot between cutaways
-- Live regressions: crashes, a drifting hidden camera, walls and buildings
start_driving("auto")

do
	world.vmodel, world.vtype, world.boat = "stanier", "car", false
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "LIVESEDAN_000001"
	world.rider = false
	world.lean = 0
	Config.set("drunk_enabled", false)
	local function wrap(a: number): number
		return ((a + 180) % 360) - 180
	end
	local function face(deg: number)
		local a = math.rad(deg)
		world.fwd.x, world.fwd.y, world.fwd.z = -math.sin(a), math.cos(a), 0
	end
	local function roll(speed: number)
		world.car.x += world.fwd.x * speed / 60
		world.car.y += world.fwd.y * speed / 60
	end
	local function off_car(): number
		return wrap(world.cam.yaw - car_yaw_deg())
	end
	local function fresh(key: string, speed: number)
		world.boxes = {}
		world.gas, world.brake = false, false
		world.look_lr, world.look_ud = 0, 0
		world.axes.RX, world.axes.RY = 0, 0
		face(0)
		world.car.x, world.car.y, world.car.z = 0, 0, 30
		world.gp_yaw = 0
		world.gp_pitch = -5
		world.speed = speed
		-- A look left by the last preset must not carry into this one.
		local blend_ticks = math.ceil(Config.get("blend_seconds") / DT) + 2
		press(0x72)
		tick(blend_ticks)
		press(0x72)
		tick(blend_ticks)
		Presets.reset_to_default()
		tick(5)
		Presets.apply(key)
		for _ = 1, 120 do
			roll(speed)
			tick()
		end
	end
	-- Lens position against the car, so driving itself never counts as a jump.
	local function rel(): (number, number, number)
		return world.cam.x - world.car.x, world.cam.y - world.car.y, world.cam.z - world.car.z
	end
	local function watch(ticks: number, step: ((number) -> ())?): (number, number, number)
		local px, py, pz = rel()
		local pyaw = world.cam.yaw
		local worst, yaw_worst, off_worst = 0, 0, 0
		for i = 1, ticks do
			if step ~= nil then
				step(i)
			end
			tick()
			local x, y, z = rel()
			worst = math.max(worst, math.sqrt((x - px) ^ 2 + (y - py) ^ 2 + (z - pz) ^ 2))
			yaw_worst = math.max(yaw_worst, math.abs(wrap(world.cam.yaw - pyaw)))
			off_worst = math.max(off_worst, math.abs(off_car()))
			px, py, pz, pyaw = x, y, z, world.cam.yaw
		end
		return worst, yaw_worst, off_worst
	end

	local chase = { "b:street_chase", "b:cinematic", "b:coil_v15", "b:rider_far", "b:rider_close" }
	for _, input in { "controller", "mkb" } do
		Config.set("cam_input", input)
		for _, key in chase do
			-- The car turns around while the hidden camera stays on its old heading. A crash
			-- then shakes that camera. Nobody touched the stick or the mouse.
			fresh(key, 14)
			local name = Presets.label() .. ", " .. input
			for i = 1, 150 do
				face(math.min(180, i * 1.4))
				roll(14)
				tick()
			end
			for _ = 1, 60 do
				roll(14)
				tick()
			end
			local _, shake_yaw, shake_off = watch(90, function(i)
				world.gas = i % 30 < 15
				roll(14)
				if i % 12 < 4 then
					world.gp_yaw += if i % 2 == 0 then 1.6 else -1.2
					world.gp_pitch += if i % 2 == 0 then 0.9 else -0.7
				end
			end)
			world.gas = false
			check(shake_yaw < 2 and shake_off < 8, string.format("%s: a shaken hidden camera never moves the shot (step %.1f deg, %.1f deg off the car)", name, shake_yaw, shake_off))

			-- Hit something head on: the car bounces back for a second and a half, no reverse held.
			local _, bounce_yaw, bounce_off = watch(90, function(i)
				roll(-5)
				world.gp_yaw += if i < 8 then 9 else 0
			end)
			check(bounce_yaw < 2 and bounce_off < 10, string.format("%s: a crash rebound stays behind the car (step %.1f deg, %.1f deg off)", name, bounce_yaw, bounce_off))
			local _, roll_yaw, roll_off = watch(180, function()
				roll(-4)
			end)
			check(roll_yaw < 2 and roll_off < 10, string.format("%s: rolling back with nothing held keeps the chase shot (step %.1f deg, %.1f deg off)", name, roll_yaw, roll_off))

			-- A real look still works after all of that, and starts from the shot on screen.
			local before = off_car()
			-- Keep the hidden heading continuous. A teleport onto the car is a cut, not a 3 deg look.
			world.look = math.rad(wrap(world.gp_yaw - car_yaw_deg()))
			mouse_look(3)
			roll(8)
			tick()
			check(math.abs(wrap(off_car() - before)) < 8, string.format("%s: the first mouse move starts from the shot on screen (%.1f deg)", name, wrap(off_car() - before)))
			for _ = 1, 20 do
				mouse_look(3)
				roll(8)
				tick()
			end
			check(math.abs(wrap(off_car() - before)) > 45, string.format("%s: and the mouse still turns the shot (%.0f deg)", name, wrap(off_car() - before)))
		end
	end
	Config.set("cam_input", "controller")

	-- A wall that turns up behind the car pulls the lens in quickly, never in one frame.
	for _, key in chase do
		for _, speed in { 0, 6, 20 } do
			fresh(key, speed)
			local name = string.format("%s at %d m/s", Presets.label(), speed)
			local gap = math.max(2.9, (world.car.y - world.cam.y) * 0.5)
			local function behind()
				local c = world.car
				world.boxes = { { c.x - 30, c.y - gap - 0.3, c.z - 5, c.x + 30, c.y - gap, c.z + 60 } }
			end
			local pull = watch(45, function()
				roll(speed)
				behind()
			end)
			check(pull < 0.55, string.format("%s: a wall pulls the lens in without a jump (%.2f m step)", name, pull))
			check(cam_clear() and car_in_frame(), string.format("%s: and it ends up in front of that wall (%s)", name, cam_report()))
			local out = watch(120, function()
				roll(speed)
				world.boxes = {}
			end)
			check(out < 0.35, string.format("%s: and it eases back out (%.2f m step)", name, out))
			-- Buildings with gaps between them slide past the boom.
			local pass = watch(150, function(i)
				roll(speed)
				if i % 24 < 12 then
					behind()
				else
					world.boxes = {}
				end
			end)
			check(pass < 0.55, string.format("%s: gaps between walls never snap the lens (%.2f m step)", name, pass))
			world.boxes = {}
		end
	end

	-- Chopper chase in a city.
	local function sight_blocked(): boolean
		local c, p = world.cam, world.car
		for _, b in world.boxes do
			if segment_box(p.x, p.y, p.z + 1.6, c.x, c.y, c.z, b) ~= nil then
				return true
			end
		end
		return false
	end
	local function reach(): number
		local x, y, z = rel()
		return math.sqrt(x * x + y * y + z * z)
	end
	for _, side in { 1, -1 } do
		for _, speed in { 10, 20, 32 } do
			fresh("b:chopper_chase", speed)
			local name = string.format("Chopper chase, buildings on the %s, %d m/s", if side > 0 then "right" else "left", speed)
			local open, open_up = reach(), world.cam.z - world.car.z
			local c = world.car
			local y0 = c.y + 40
			-- Both sides are solid, so the only way through is the zoom.
			local town = {
				{ math.min(9 * side, 40 * side), y0, c.z - 2, math.max(9 * side, 40 * side), y0 + 200, c.z + 45 },
				{ math.min(-9 * side, -40 * side), y0, c.z - 2, math.max(-9 * side, -40 * side), y0 + 200, c.z + 45 },
			}
			world.boxes = town
			local inside, hidden, out, closest, seen = 0, 0, 0, math.huge, 0
			local ticks = math.ceil((40 + 200 + 30) / speed * 60)
			local step, yaw_step = watch(ticks, function()
				if world.car.y > y0 + 5 then
					seen += 1
					closest = math.min(closest, reach())
					if not cam_clear() then
						inside += 1
					end
					if sight_blocked() then
						hidden += 1
					end
					if not car_in_frame(0.02) then
						out += 1
					end
				end
				roll(speed)
			end)
			check(inside == 0, string.format("%s: the lens is never inside a building (%d of %d ticks)", name, inside, seen))
			check(hidden <= seen * 0.03, string.format("%s: buildings do not hide the car (%d of %d ticks)", name, hidden, seen))
			check(closest < open * 0.75, string.format("%s: it zooms in toward the car (%.1f m, open %.1f m)", name, closest, open))
			check(out == 0, string.format("%s: the car stays in frame (%d of %d ticks)", name, out, seen))
			check(step < 1.15 and yaw_step < 3, string.format("%s: the zoom is smooth (%.2f m step, %.1f deg step)", name, step, yaw_step))
			local back = watch(300, function()
				roll(speed)
			end)
			check(math.abs(reach() - open) < 2.5 and math.abs(world.cam.z - world.car.z - open_up) < 0.5,
				string.format("%s: it eases back to its height once they are passed (%.1f m, was %.1f m)", name, reach(), open))
			check(back < 1.0, string.format("%s: and that climb is smooth (%.2f m step)", name, back))
		end
	end
	-- Buildings on the right only. The heli cuts to the mirrored left side and stays high.
	for _, collision in { true, false } do
		fresh("b:chopper_chase", 18)
		Config.set("cam_collision", collision)
		tick(20)
		local open_up = world.cam.z - world.car.z
		local c = world.car
		local y0 = c.y + 36
		local town = {}
		for i = 0, 4 do
			table.insert(town, { 8, y0 + i * 32, c.z - 2, 42, y0 + i * 32 + 24, c.z + 48 })
		end
		world.boxes = town
		local inside, seen, left, high = 0, 0, 0, 0
		local ticks = math.ceil((36 + 170) / 18 * 60)
		watch(ticks, function()
			if world.car.y > y0 + 4 then
				seen += 1
				if not cam_clear() then
					inside += 1
				end
				if world.cam.x < world.car.x - 4 then
					left += 1
				end
				if world.cam.z - world.car.z > 20 then
					high += 1
				end
			end
			roll(18)
		end)
		local tag = if collision then "collision on" else "collision off"
		check(inside == 0, string.format("Chopper chase, buildings on the right, %s: the lens stays out of the buildings (%d of %d ticks)", tag, inside, seen))
		check(left > seen * 0.7, string.format("Chopper chase, buildings on the right, %s: it cuts to the left side (%d of %d ticks)", tag, left, seen))
		check(high > seen * 0.7, string.format("Chopper chase, buildings on the right, %s: it stays high after the cut (%d of %d ticks, was %.1f m)", tag, high, seen, open_up))
		world.boxes = {}
		Config.reset("cam_collision")
		watch(180, function()
			roll(18)
		end)
		check(world.cam.x > world.car.x + 4, string.format("Chopper chase, %s: a clear right side brings the heli back (cam x %.1f, car x %.1f)", tag, world.cam.x, world.car.x))
	end

	-- Real frames are never even. The car then covers a little more or less road each tick,
	-- and a lens placed from that raw speed shakes the car while look-behind is held.
	;(function()
		local seed = 11
		local function uneven(speed: number)
			seed = (seed * 16807) % 2147483647
			roll(speed * (1 + 0.15 * (seed / 2147483647 * 2 - 1)))
		end
		for _, key in { "b:fly_drone", "b:fly_drone_dyn", "b:chopper_chase", "b:street_chase", "b:cinematic", "b:coil_v15", "b:rider_far", "b:rider_close" } do
			for _, speed in { 12, 28 } do
				fresh(key, speed)
				watch(120, function()
					uneven(speed)
				end)
				local name = string.format("%s at %d m/s", Presets.label(), speed)
				local before = { rel() }
				world.pads.RS = true
				for _ = 1, 6 do
					uneven(speed)
					tick()
				end
				local flipped = { rel() }
				local step, yaw_step = watch(180, function()
					uneven(speed)
				end)
				check(step < 0.08 and yaw_step < 0.25, string.format("%s: look-behind holds the car still on uneven frames (%.3f m, %.2f deg a frame)", name, step, yaw_step))
				check(before[2] * flipped[2] < 0, string.format("%s: and it is the rear view (%.1f m, then %.1f m)", name, before[2], flipped[2]))
				world.pads.RS = nil
				for _ = 1, 4 do
					uneven(speed)
					tick()
				end
				local after = { rel() }
				local off = math.sqrt((after[1] - before[1]) ^ 2 + (after[2] - before[2]) ^ 2 + (after[3] - before[3]) ^ 2)
				check(off < 1.6, string.format("%s: letting go gives the same shot back (%.2f m off)", name, off))
			end
		end
	end)()

	-- Crash shot: the heli stays put, the lens zooms in and tilts, and the game slows down.
	;(function()
		local CHOPPER = "b:chopper_chase"
		local function calm(key: string, speed: number)
			world.engine_health = 1.0
			world.lean = 0
			world.time_scale = 1
			fresh(key, speed)
			tick(200)
			world.time_writes = 0
		end
		local function lens_off(): number
			local x, y, z = rel()
			local _, sx, sy = car_in_frame(0.02)
			return if x * x + y * y + z * z > 0 then math.max(math.abs(sx - 0.5), math.abs(sy - 0.5)) else 1
		end

		for _, case in { "engine", "hit", "roll" } do
			calm(CHOPPER, 25)
			local rx, ry, rz = rel()
			local rest_fov, rest_roll = world.cam.fov, world.cam.roll or 0
			check(world.time_scale == 1, case .. ": a calm drive runs at normal speed")
			local slowest, tightest, tilt, moved, off, last_slow = 1, 999, 0, 0, 0, 0
			local step_fov, was_fov = 0, world.cam.fov
			for i = 1, 420 do
				if case == "engine" and i == 2 then
					world.engine_health = 0.52
				elseif case == "hit" and i == 2 then
					world.speed = 6
				elseif case == "roll" then
					world.lean = if i < 100 then i / 100 * 2 * math.pi else 0
				end
				roll(world.speed)
				tick()
				local x, y, z = rel()
				moved = math.max(moved, math.sqrt((x - rx) ^ 2 + (y - ry) ^ 2 + (z - rz) ^ 2))
				slowest = math.min(slowest, world.time_scale)
				tightest = math.min(tightest, world.cam.fov)
				tilt = math.max(tilt, math.abs((world.cam.roll or 0) - rest_roll))
				step_fov = math.max(step_fov, math.abs(world.cam.fov - was_fov))
				was_fov = world.cam.fov
				if world.time_scale < 0.5 then
					off = math.max(off, if i > 60 then lens_off() else 0)
				end
				if world.time_scale < 1 then
					last_slow = i
				end
			end
			check(slowest < 0.4 and slowest > 0.3, string.format("Chopper chase, %s: slow motion comes in (%.2fx)", case, slowest))
			check(last_slow < 330 and world.time_scale == 1, string.format("Chopper chase, %s: normal speed is back after %.1f s", case, last_slow / 60))
			check(tightest < rest_fov * 0.5, string.format("Chopper chase, %s: the lens zooms in (%.1f, was %.1f)", case, tightest, rest_fov))
			check(moved < 6, string.format("Chopper chase, %s: the heli keeps its place (%.1f m)", case, moved))
			check(tilt > 3 and tilt < 8, string.format("Chopper chase, %s: with a slight tilt (%.1f deg)", case, tilt))
			check(off < 0.2, string.format("Chopper chase, %s: the car sits near the middle of the shot (%.2f)", case, off))
			check(step_fov < 6, string.format("Chopper chase, %s: the zoom never snaps (%.1f deg step)", case, step_fov))
			check(math.abs(world.cam.fov - rest_fov) < 4, string.format("Chopper chase, %s: the lens eases back out (%.1f, was %.1f)", case, world.cam.fov, rest_fov))
		end

		-- Ordinary driving stays at normal speed.
		calm(CHOPPER, 35)
		for _ = 1, 170 do
			world.speed = math.max(0, world.speed - 12 / 60)
			roll(world.speed)
			tick()
		end
		check(world.time_writes == 0, "full braking is not a crash")
		calm(CHOPPER, 20)
		world.engine_health = 0.60
		tick(400)
		world.time_writes = 0
		for _ = 1, 12 do
			world.engine_health -= 0.016
			tick(10)
		end
		check(world.time_writes == 0, "bullets chipping at a damaged engine do not slow the game")

		-- A car that never stops rolling still gets normal speed back.
		calm(CHOPPER, 25)
		world.lean = math.rad(170)
		tick(330)
		check(world.time_scale == 1, string.format("an endless roll still ends the slow motion (%.2fx)", world.time_scale))

		-- Whatever takes the shot away gives normal speed back.
		local function slowed(): boolean
			calm(CHOPPER, 25)
			world.speed = 5
			tick(30)
			return world.time_scale < 0.5
		end
		check(slowed(), "a hit slows the game before each hand-back check")
		world.in_vehicle = false
		tick(3)
		check(world.time_scale == 1, "leaving the car gives normal speed back")
		world.in_vehicle = true
		tick(5)
		slowed()
		world.cutscene = true
		tick(2)
		check(world.time_scale == 1, "a cutscene gives normal speed back")
		world.cutscene = false
		tick(120)
		slowed()
		world.phone_ui, world.phone_first_person = true, true
		tick(2)
		check(world.time_scale == 1, "taking out the phone gives normal speed back")
		world.phone_ui, world.phone_first_person = false, false
		tick(240)
		slowed()
		Presets.apply("b:cinematic")
		tick(2)
		check(world.time_scale == 1, "switching the preset gives normal speed back")
		slowed()
		world.tick_dead = true
		tick(2)
		check(world.time_scale == 1, "a stopped CineCam tick cannot leave the game slowed")
		world.tick_dead = nil
		tick(5)
		slowed()
		unload_fn("reload")
		check(world.time_scale == 1, "a script reload gives normal speed back")

		-- Slow motion that belongs to the game stays with the game.
		calm(CHOPPER, 25)
		world.time_scale = 0.6
		world.speed = 5
		tick(60)
		check(world.time_scale == 0.6 and world.time_writes == 0, "a mission's own slow motion is left alone")
		slowed()
		world.time_scale = 0.2
		tick(200)
		check(world.time_scale == 0.2, string.format("and one that starts during a crash is never written over (%.2fx)", world.time_scale))
		world.time_scale = 1

		-- Cinematic cars have a separate, much smaller lens move. They must
		-- never acquire time from a mission or a game-owned shot.
		local CINEMA = "b:cinematic"
		for _, case in { "hit", "roll", "engine" } do
			calm(CINEMA, 25)
			local before = world.cam.fov
			if case == "hit" then world.speed = 5
			elseif case == "roll" then world.lean = math.rad(110)
			else world.engine_health = 0.52 end
			for _ = 1, 32 do
				roll(world.speed)
				tick()
			end
			check(world.time_scale < 0.4 and world.time_scale >= 0.34 and car_in_frame()
				and math.abs(world.cam.roll or 0) < 1 and world.cam.fov < before - 0.4 and world.cam.fov > before - 8,
				string.format("grounded %s: %.2fx, FOV %.1f -> %.1f", case, world.time_scale, before, world.cam.fov))
			tick(370)
			check(world.time_scale == 1, "grounded " .. case .. " releases time even in a sustained roll")
		end
		local mission = vise.story.is_mission_active
		local scale = natives["MISC::_GET_SCRIPT_TIME_SCALE"]
		for _, case in { "mission", "missing", "failed", "focus", "phone_ui", "shop", "passenger", "external", "unreadable", "disabled" } do
			calm(CINEMA, 25)
			local passenger, garage = Config.get("passenger_cam"), Config.get("garage_off")
			if case == "missing" then vise.story.is_mission_active = nil
			elseif case == "failed" then vise.story.is_mission_active = function() error("no story state") end
			elseif case == "shop" then
				Config.set("garage_off", false)
				world.interior, world.door_lock = 157953, 2
			elseif case == "passenger" then
				Config.set("passenger_cam", true)
				world.driver_ped, world.player_seat = "OTHER_DRIVER_001", 0
			elseif case == "external" then world.time_scale = 0.6
			elseif case == "unreadable" then natives["MISC::_GET_SCRIPT_TIME_SCALE"] = function() return nil end
			elseif case == "disabled" then Config.set("crash_slowmo", false)
			else world[case] = true end
			world.speed = if case == "shop" then 0 else 5
			tick(15)
			vise.story.is_mission_active = mission
			natives["MISC::_GET_SCRIPT_TIME_SCALE"] = scale
			world.interior, world.door_lock = 0, 1
			world.driver_ped, world.player_seat = nil, nil
			Config.set("passenger_cam", passenger)
			Config.set("garage_off", garage)
			Config.reset("crash_slowmo")
			world.mission, world.focus, world.phone_ui, world.time_scale = false, false, false, 1
			tick(90)
			check(world.time_writes == 0, "grounded " .. case .. " blocks slowdown and stale triggers")
		end
		for _, case in { "mission", "focus", "tick_dead", "external", "preset", "vehicle", "read failure" } do
			calm(CINEMA, 25)
			local vehicle = world.veh_handle
			world.speed = 5
			tick(if case == "external" then 1 else 24)
			local started = world.time_scale < 1
			if case == "external" then world.time_scale = 0.2
			elseif case == "preset" then Presets.apply(CHOPPER)
			elseif case == "vehicle" then world.veh_handle = "NEXTSEDAN_000001"
			elseif case == "read failure" then
				natives["MISC::_GET_SCRIPT_TIME_SCALE"] = function() return nil end
				world.tick_dead = true
			else world[case] = true end
			tick(2)
			natives["MISC::_GET_SCRIPT_TIME_SCALE"] = scale
			world.veh_handle = vehicle
			world.mission, world.focus, world.tick_dead = false, false, false
			tick(45)
			check(started and world.time_scale == (if case == "external" then 0.2 else 1),
				"grounded interruption: " .. case)
		end
		calm(CINEMA, 35)
		local speed_native = natives["ENTITY::GET_ENTITY_SPEED"]
		natives["ENTITY::GET_ENTITY_SPEED"] = function() return nil end
		tick()
		natives["ENTITY::GET_ENTITY_SPEED"] = speed_native
		for i = 1, 140 do
			world.speed = 35 - i * 0.2 - (if i == 10 then 2 else 0)
			if i ~= 20 then roll(world.speed * (if i == 21 then 2 else 1)) end
			tick()
		end
		check(world.time_writes == 0, "grounded invalid speed, shifting, repeated position and braking stay at normal speed")

		-- Turning off slow motion must not disable the Chopper lens.
		calm(CHOPPER, 25)
		Config.set("crash_slowmo", false)
		Config.set("fx_strength", 0)
		local rest_fov = world.cam.fov
		world.speed = 5
		tick(45)
		check(world.time_writes == 0 and world.cam.fov < rest_fov * 0.6, "disabling slow motion keeps the Chopper zoom")
		for _, key in { "b:street_chase", "b:rider_far", "b:fly_drone", "b:fly_drone_dyn" } do
			calm(key, 25)
			world.speed = 5
			world.engine_health = 0.3
			world.lean = math.rad(170)
			tick(60)
			check(world.time_writes == 0, Presets.label() .. " leaves the game speed alone in a crash")
		end
		Config.reset("crash_slowmo")
		world.engine_health = 1.0
		world.lean = 0
		world.time_scale = 1
	end)()

	world.boxes = {}
	world.speed = 0
	face(0)
	world.car.x, world.car.y, world.car.z = 0, 0, 30
	world.gp_yaw = 0
	world.veh_handle = "VEH_HANDLE_00001"
	Config.reset("cam_input")
	Config.reset("cam_autocenter")
	Presets.reset_to_default()
	tick(60)
end
