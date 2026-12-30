-- Uneven frames: position sample, camera write and draw order
local Presets = require("cinecam_presets")
local Combat_ = require("cinecam_combat")
local Collision = require("cinecam_collision")
world.in_vehicle, world.skip_hud = true, true
Config.set("cam_mode", "auto")
Config.set("drunk_enabled", false)
tick(10)
if not world.cam.rendering then press(0x72) end
tick(80)
;(function()
	print("-- uneven frames: position sample, camera write and draw order")
	local report = require("cinecam_report")
	local old_dt, old_frame_time = DT, world.frame_time
	local velocity, rendered = natives["ENTITY::GET_ENTITY_VELOCITY"], natives["CAMERA::GET_FINAL_RENDERED_CAM_COORD"]
	local reads = 0
	natives["ENTITY::GET_ENTITY_VELOCITY"] = function(veh, bone)
		assert(veh == world.veh_handle and bone == -1, "use root velocity")
		reads += 1
		return velocity()
	end
	world.skip_hud = true
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	world.speed, world.gas, world.gp_hold, world.look = 30, true, false, 0
	Presets.apply("b:street_chase")
	Config.set("speed_fov", 0)
	Config.set("speed_rumble", false)
	Config.set("drunk_enabled", false)
	Config.set("cam_collision", false)
	DT = 0.016
	for _ = 1, 150 do
		world.car.y += world.speed * DT
		tick()
	end
	check(reads > 0 and reads <= 150, string.format("root velocity is read at most once a frame while driving (%d reads in 150)", reads))

	local function drive(after, late_getter)
		report.start()
		local worst, last_gap = 0, nil
		for _, ms in { 16, 22, 65, 22, 120, 16, 22, 16 } do
			DT = ms / 1000
			world.frame_time = DT
			local travel = world.speed * world.frame_time
			if late_getter then
				local x, y, z = rendered()
				natives["CAMERA::GET_FINAL_RENDERED_CAM_COORD"] = function() return x, y, z end
			end
			if not after then world.car.y += travel end
			tick()
			if after then world.car.y += travel end
			local gap = world.car.y - final_cam().y
			if last_gap then worst = math.max(worst, math.abs(gap - last_gap)) end
			last_gap = gap
		end
		natives["CAMERA::GET_FINAL_RENDERED_CAM_COORD"] = rendered
		report.stop()
		local counts = world.storage.bug_report.diagnostics
		check(counts.timed_frames == 8 and counts.moving_pairs == 7 and counts.tick_game_diff_ms == 0,
			"timing counts consecutive moving frames and compares raw 120 ms dt")
		check(counts.position_current == (if after then 0 else 7) and counts.position_previous == (if after then 7 else 0),
			"distinguishes pre-tick from post-tick vehicle motion")
		-- In the post-tick model the late-read correction can hold the lens still for a frame,
		-- and a lens that did not move is not counted either way.
		check(counts.lens_previous == (if late_getter then 7 else 0) and (if late_getter then counts.lens_current == 0 else counts.lens_current > 0),
			"distinguishes a stale final camera getter from the current write")
		check(counts.lens_steps_over_80cm == 0, "a stale getter is paired with the car from the same frame")
		return worst
	end
	local before = drive(false, true)
	local after = drive(true, false)
	check(before < 0.01, string.format("pre-tick travel: largest gap change %.3f m", before))
	-- Negative control: the drive matched this frame, not the post-tick model.
	check(math.abs(after - 3.12) < 0.01, string.format("post-tick simulation detects %.3f m of phase error", after))

	local coords = natives["ENTITY::GET_ENTITY_COORDS"]
	local offset = natives["ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS"]
	local stale, bad = nil, false
	natives["ENTITY::GET_ENTITY_COORDS"] = function(h)
		if stale and h == world.veh_handle then return stale.x, stale.y, stale.z end
		return coords(h)
	end
	natives["ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS"] = function(h, x, y, z)
		if h ~= world.veh_handle then return offset(h, x, y, z) end
		assert(x == 0 and y == 0 and z == 0, "sample the transform origin")
		if bad then return world.car.x + 10, world.car.y, world.car.z end
		return coords(h)
	end
	local function move(ms, repeat_read, scale)
		DT = ms / 1000
		world.frame_time = DT * (scale or 1)
		stale = if repeat_read then table.clone(world.car) else nil
		world.car.x += world.fwd.x * world.speed * world.frame_time
		world.car.y += world.fwd.y * world.speed * world.frame_time
		tick()
		stale = nil
		return world.car.y - final_cam().y
	end
	report.start()
	world.speed = 48
	local target, worst = move(16), 0
	for _, ms in { 16, 22, 65, 120 } do
		world.phone_ui = ms == 22
		worst = math.max(worst, math.abs(move(ms, true) - target))
		world.speed -= 4
		world.brake, world.gas = true, false
		worst = math.max(worst, math.abs(move(16, false) - target))
	end
	world.brake = false
	check(worst < 0.01, string.format("repeated coordinates during braking and phone UI: gap change %.3f m", worst))
	world.pads.RS = true
	for _ = 1, 12 do move(16) end
	local rear = move(22)
	check(rear < 0 and math.abs(move(65, true, 0.25) - rear) < 0.01, "look-behind uses the live position in slow motion")
	world.pads.RS = nil
	for _ = 1, 90 do move(16) end
	local gap = move(16)
	-- An alternating tick cadence should change neither the current camera
	-- anchor nor the travel estimate used for the upcoming bend.
	local Motion = require("cinecam_motion")
	local update, error_peak, gap_peak = Motion.update, 0, 0
	Motion.update = function(dt, ctx)
		local motion = update(dt, ctx)
		assert(motion.confident)
		error_peak = math.max(error_peak, math.abs(motion.speed - world.speed))
		return motion
	end
	for i = 1, 120 do
		local current = move(if i % 2 == 0 then 12 else 28, i % 7 == 0)
		gap_peak = math.max(gap_peak, math.abs(current - gap))
	end
	Motion.update = update
	check(error_peak < 0.5 and gap_peak < 0.01,
		string.format("12/28 ms with repeated reads: %.2f m/s speed error, %.3f m gap change", error_peak, gap_peak))
	bad = true
	check(math.abs(move(22, true) - gap) < 0.05, "an unrelated transform is ignored and the game clock covers the late read")
	bad = false
	move(16)
	world.frozen = true
	check(math.abs(move(22, true) - gap - 0.022 * world.speed) < 0.01, "a frozen vehicle never gets a position correction")
	world.frozen = false
	move(16)
	world.phone_ui, world.cell_camera = true, true
	local first_gap = move(16)
	local largest = 0
	for _ = 1, 6 do
		local next_gap = move(22)
		largest = math.max(largest, math.abs(next_gap - first_gap))
		first_gap = next_gap
	end
	check(largest < 0.3, string.format("phone glide starts from the moving car's previous shot (%.3f m)", largest))
	world.phone_ui, world.cell_camera = false, false
	for _ = 1, 120 do move(16) end
	world.fwd.x, world.fwd.y = 0.6, 0.8
	move(22, true)
	world.phone_ui, world.cell_camera = true, true
	for i = 1, 75 do move(16, i == 10) end
	local released = not world.cam.rendering
	world.phone_ui, world.cell_camera = false, false
	for i = 1, 150 do move(16, i == 70) end
	check(released and world.cam.rendering, "a repeated position during a turn and phone glides does not break handoff")
	report.stop()
	check(world.storage.bug_report.diagnostics.refreshed_positions >= 6, "counts verified transforms separately from repeated positions")
	natives["ENTITY::GET_ENTITY_COORDS"] = coords
	natives["ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS"] = offset
	world.fwd.x, world.fwd.y = 0, 1
	world.speed = 42.5
	Presets.apply("b:fly_drone_dyn")
	for _ = 1, 240 do move(19) end
	local drone = move(19)
	Presets.apply("b:street_chase")
	Config.set("blend_seconds", 0.6)
	local last, peak = drone, 0
	for i = 1, 120 do
		local next_gap = move(if i % 2 == 0 then 16 else 19)
		peak = math.max(peak, math.abs(next_gap - last))
		last = next_gap
	end
	check(drone > last + 2 and peak < 0.6, string.format("153 km/h Dynamic drone to Street chase: peak %.3f m", peak))

	report.start()
	world.frame_time = 0.008
	tick(2)
	world.ticks += 1
	tick()
	world.ticks -= 1
	tick()
	world.frame_time = 0
	tick()
	report.stop()
	local counts = world.storage.bug_report.diagnostics
	check(counts.repeated_positions == 1 and counts.frame_gaps == 1 and counts.duplicate_ticks == 1
		and counts.timed_frames == 4 and counts.tick_game_max_diff_ms == 8,
		"separates repeated positions, skipped ticks, duplicate ticks and invalid time")
	report.clear_saved()
	natives["ENTITY::GET_ENTITY_VELOCITY"] = velocity
	world.speed, world.gas, world.skip_hud = 0, false, false
	DT, world.frame_time = old_dt, old_frame_time
end)()
