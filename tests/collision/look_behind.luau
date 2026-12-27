-- RS look-behind and collision
start_driving()

do
	local LEAK = "OWNLEAK_00000001"
	local GHOST = "GHOSTCAR00000001"
	world.invalid_handles[LEAK] = true
	world.invalid_handles[GHOST] = true
	local speed_was = world.speed
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	local function reach(): number
		return math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
	end
	-- Something solid between the lens and the car's middle.
	local function wall_between(): boolean
		local fx, fy, fz = car_focus()
		local c = world.cam
		for _, b in world.boxes do
			local t = segment_box(c.x, c.y, c.z, fx, fy, fz, b)
			if t ~= nil and t < 0.97 then
				return true
			end
		end
		return false
	end
	local function wall(y0: number, y1: number)
		local c = world.car
		return { c.x - 30, c.y + y0, c.z - 5, c.x + 30, c.y + y1, c.z + 120 }
	end
	local bodies = {
		{ name = "sedan", model = "stanier", vtype = "car", box = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 } },
		{ name = "suv", model = "baller2", vtype = "car", box = { -1.15, -2.7, -0.55, 1.15, 2.6, 1.95 } },
		{ name = "van", model = "speedo", vtype = "car", box = { -1.15, -2.8, -0.55, 1.15, 2.7, 2.25 } },
		{ name = "large", model = "bus2", vtype = "car", box = { -1.3, -4.2, -0.6, 1.3, 3.8, 3.2 } },
	}
	for pi, key in { "b:cinematic", "b:street_chase", "b:low_tight" } do
		for bi, body in bodies do
			for si, speed in { 0, 30 } do
				world.vmodel, world.vtype, world.boat = body.model, body.vtype, false
				world.bbox = body.box
				world.veh_handle = string.format("RSWALL%02d%02d%02d0000", pi, bi, si)
				world.boxes = {}
				world.speed = speed
				Presets.apply(key)
				tick(60)
				if Presets.active_key() ~= key then
					Presets.apply(key)
					tick(30)
				end
				local label = string.format("%s, %s, %d m/s", Presets.label(), body.name, speed)
				local chase_reach, chase_up = reach(), world.cam.z - world.car.z
				world.pads.RS = true
				tick(20)
				local open = reach()
				world.pads.RS = nil
				tick(20)

				-- A wall just behind the car pulls the chase boom in. RS must not carry that
				-- pull onto the rear view, and release must not wait for fresh probes.
				local back_y = body.box[2] - 1.0
				world.boxes = { wall(back_y - 0.2, back_y) }
				tick(60)
				local closest, clipped = math.huge, false
				world.pads.RS = true
				tick(2) -- the stick click waits for the other half of the Focus chord
				for _ = 1, 20 do
					tick()
					closest = math.min(closest, reach())
					clipped = clipped or not cam_clear() or dist_to_body(world.cam.x, world.cam.y, world.cam.z) < 0.1
				end
				check(closest > open - 0.4 and not clipped, string.format("%s: RS ignores the wall behind the car (closest %.1f m, open %.1f m)", label, closest, open))
				world.pads.RS = nil
				tick()
				check(world.cam.y > world.car.y + back_y and cam_clear() and dist_to_body(world.cam.x, world.cam.y, world.cam.z) > 0.1,
					string.format("%s: RS release lands back in front of the wall behind on the first frame (%s)", label, cam_report()))
				world.boxes = {}
				tick(40)

				-- A wall ahead of the car is where the rear view sits. It pulls in at once and
				-- keeps the car in frame.
				local ahead_y = body.box[5] + 2.0
				world.boxes = { wall(ahead_y, ahead_y + 0.2) }
				tick(30)
				world.pads.RS = true
				local bad, first_bad = 0, ""
				for i = 1, 30 do
					tick()
					if i > 5 and (wall_between() or not cam_clear() or not car_in_frame() or dist_to_body(world.cam.x, world.cam.y, world.cam.z) < 0.1) then
						bad += 1
						if first_bad == "" then
							first_bad = string.format("tick %d, %s", i, cam_report())
						end
					end
				end
				check(bad == 0, string.format("%s: RS stays in front of a wall ahead and keeps the car in frame (%d bad ticks%s)", label, bad, if first_bad ~= "" then ", first " .. first_bad else ""))
				world.pads.RS = nil
				world.boxes = {}
				tick(40)

				-- The probes meet the car's own body with an invalid handle. A long hood or
				-- a van nose is still the car, not a wall. A clear RS tap first, so the rear
				-- view does not start from the wall the last section just took away.
				world.pads.RS = true
				tick(10)
				world.pads.RS = nil
				tick(20)
				world.own_leak = LEAK
				tick(40)
				check(math.abs(reach() - chase_reach) < 0.4 and math.abs((world.cam.z - world.car.z) - chase_up) < 0.3,
					string.format("%s: an invalid hit on the car's own body does not move the chase shot (%.1f m back, %.1f m up, was %.1f, %.1f)", label, reach(), world.cam.z - world.car.z, chase_reach, chase_up))
				world.pads.RS = true
				local leak_close = math.huge
				for _ = 1, 20 do
					tick()
					leak_close = math.min(leak_close, reach())
				end
				check(leak_close > open - 0.4 and cam_clear() and dist_to_body(world.cam.x, world.cam.y, world.cam.z) > 0.1,
					string.format("%s: RS ignores the car's own nose behind an invalid handle (closest %.1f m, open %.1f m)", label, leak_close, open))
				world.pads.RS = nil
				world.own_leak = nil
				tick(40)

				-- A passing car whose handle did not come back must not pull the boom in or
				-- lift the lens, not even for the frames the roof probe takes.
				local settled, settled_up = reach(), world.cam.z - world.car.z
				local c = world.car
				local near_y, far_y = body.box[2] - 0.7, math.max(body.box[2] - 2.9, -settled + 0.8)
				if far_y < near_y - 0.5 then
					world.boxes = { { c.x - 1.1, c.y + far_y, c.z - 0.5, c.x + 1.1, c.y + near_y, c.z + 2.3, GHOST } }
					local ghost_close, ghost_up = math.huge, -math.huge
					for _ = 1, 30 do
						tick()
						ghost_close = math.min(ghost_close, reach())
						ghost_up = math.max(ghost_up, world.cam.z - world.car.z)
					end
					check(ghost_close > settled - 0.3 and ghost_up < settled_up + 0.3,
						string.format("%s: invalid traffic never pulls the camera in (closest %.1f m, settled %.1f m, up %.1f m, was %.1f m)", label, ghost_close, settled, ghost_up, settled_up))
					world.boxes = {}
					tick(30)
				end
			end
		end
	end
	world.speed = speed_was

	-- Every shot leaves streaming to the game, RS included.
	world.vmodel, world.vtype, world.boat = "stanier", "car", false
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "VEH_HANDLE_00001"
	Presets.apply("b:cinematic")
	tick(60)
	world.pads.RS = true
	tick(3)
	check(world.hd == nil and world.stream_focus == nil and world.focus_pos == nil, "RS on a close shot still leaves streaming to the game")
	world.pads.RS = nil
	tick(3)
	Presets.apply("b:fly_drone")
	tick(90)
	check(world.hd == nil and world.stream_focus == nil and world.focus_pos == nil, "Flying drone leaves streaming to the game")
	Presets.apply("b:chopper_chase")
	tick(90)
	check(world.cam.rendering, "Chopper chase is rendering before the streaming check")
	check(world.hd == nil and world.stream_focus == nil and world.focus_pos == nil, "Chopper chase leaves the HD area and streaming focus to the game")
	world.pads.RS = true
	tick(12)
	check(world.hd == nil and world.stream_focus == nil and world.focus_pos == nil, "RS on Chopper chase still leaves streaming to the game")
	world.pads.RS = nil
	tick(12)
	check(world.hd == nil and world.stream_focus == nil, "RS release still leaves streaming to the game")

	Presets.apply("b:chopper_chase")
	tick(120)
	world.pads.RS = true
	for _ = 1, 20 do
		tick()
		check(world.focus_pos == nil, "Chopper chase does not move streaming focus on RS")
	end
	tick(100)
	check(world.focus_pos == nil and world.stream_focus == nil, "and the rear-view shot leaves streaming focus to the game")
	world.pads.RS = nil
	tick(60)

	world.invalid_handles[LEAK] = nil
	world.invalid_handles[GHOST] = nil
	world.boxes = {}
	Presets.reset_to_default()
	tick(40)
end
