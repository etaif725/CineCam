-- Phone: first-person use and camera apps get the screen, banners and calls don't.
start_driving()

local Combat_ = Combat
check(world.cam.rendering, "CineCam is showing before the phone comes out")
;(function()
	local old_dt, old_pop = DT, world.pop_oracle
	local camera = require("cinecam_camera")
	local report = require("cinecam_report")
	world.pop_oracle = true
	for _, fps in { 30, 60, 120 } do
		DT = 1 / fps
		tick(2 * fps)
		reset_pop()
		report.start()
		tick()
		local switches, cam = #world.render_log, camera.handle()
		local steady = camera.settled_pose()
		for frame = 1, fps * 2 do
			-- An animation can overlap the first-person flag at either
			-- edge without ever opening an interactive phone view.
			world.phone_task = frame < 2 * fps
			world.phone_ui = frame <= fps
			world.phone = frame <= 2 or frame == fps
			world.phone_first_person = frame <= 2 or frame >= fps - 1 and frame <= fps
			world.phone_hidden = frame == fps + 1
			world.car.y += 12 * DT
			tick()
			steady = steady and camera.settled_pose() and camera.handle() == cam and Combat_.status() == "clear"
		end
		check(steady and #world.render_log == switches and world.pop_count == 0,
			string.format("%d FPS banner entry and exit keep the same settled camera: %s", fps, pop_report()))
		report.stop()
		local payload = world.storage.bug_report
		local hidden, recovered = false, false
		for _, row in payload.timeline do
			if row.alpha == 0 and row.visible == false and row.on_screen == false and row.own_screen and not row.phone then
				hidden = true
			elseif hidden and row.alpha == 255 and row.visible and row.on_screen then
				recovered = true
			end
		end
		check(hidden and recovered and payload.diagnostics.visibility_changes == 2 and payload.diagnostics.phone_changes > 0,
			fps .. " FPS report catches a single-frame fade and recovery without a camera handoff")
		tick(fps)
		local samples = world.phone_samples
		tick(fps)
		check(samples ~= nil and samples == world.phone_samples, fps .. " FPS visibility sampling stops with recording")
		report.clear_saved()
	end
	world.phone_hidden, world.pop_oracle, DT = nil, old_pop, old_dt
end)()
do
	local switches = #world.render_log
	world.phone_task, world.phone_ui = true, true
	tick(2)
	world.phone_ui = false
	tick(60)
	world.phone, world.phone_task = true, false
	tick(120)
	world.phone = false
	check(world.cam.rendering and #world.render_log == switches and Combat_.status() == "clear",
		"an SMS pulse, phone animation and unanswered call never switch cameras")
	for _, mission in { false, true } do
		-- Recorded call: the UI stays up for ~9 seconds. PHONE_ACTIVE
		-- flickers while the task continues beyond the call banner.
		world.mission, world.phone_task, world.phone = mission, true, true
		tick(38)
		world.phone_ui = true
		local uninterrupted = true
		for i = 1, 540 do
			world.phone = i < 15 or (i >= 138 and i < 175) or i == 539
			world.car.y += 12 * DT
			tick()
			uninterrupted = uninterrupted and world.cam.rendering and Combat_.status() == "clear"
		end
		world.phone_ui, world.phone = false, false
		tick(125)
		world.phone_task, world.mission = false, false
		check(uninterrupted and #world.render_log == switches,
			"connected call HUD and dialogue keep chase throughout, mission=" .. tostring(mission))
	end
	world.phone_ui = true
	tick(120)
	check(world.cam.rendering and #world.render_log == switches, "a persistent SMS banner alone cannot request a handoff")
	world.phone_ui = false
end
;(function()
	local switches = #world.render_log
	local gameplay = natives["CAMERA::GET_GAMEPLAY_CAM_COORD"]
	local handle = require("cinecam_camera").handle()
	-- The stock phone lens moves about 6.4 m when the phone closes.
	natives["CAMERA::GET_GAMEPLAY_CAM_COORD"] = function()
		if world.phone_first_person then return world.car.x, world.car.y, world.car.z + 0.8 end
		return gameplay()
	end
	-- The game hides the driver for its first-person phone view. A chase shot of that is an
	-- empty car with an arm holding a phone, so the game gets the screen, by a cut.
	local empty, back = 0, 0
	for _ = 1, 2 do
		world.phone_ui, world.phone_first_person, world.phone_task = true, true, true
		local shown = 0
		for _ = 1, 120 do
			tick()
			if world.cam.rendering then shown += 1 end
		end
		empty = math.max(empty, shown)
		world.phone_ui, world.phone_first_person = false, false
		local waited = 0
		for _ = 1, 36 do
			tick()
			if not world.cam.rendering then waited += 1 end
		end
		back = math.max(back, waited)
		world.phone_task = false
		tick(26)
	end
	check(handle ~= nil and empty <= 6, string.format("the chase shot never sits on a hidden driver (%d frames of 120)", empty))
	check(back <= 20, string.format("the chase is back right after the phone closes (%d frames)", back))
	check(#world.render_log == switches + 4 and world.cam.rendering and Combat_.status() == "clear",
		string.format("each phone open is one cut out and one cut back (%d switches for 2)", #world.render_log - switches))
	natives["CAMERA::GET_GAMEPLAY_CAM_COORD"] = gameplay
end)()
do
	-- Messenger and Contacts in the car: no UI-open event. The phone task
	-- starts first, ACTIVE drops after a second and pulses again on close.
	local camera = require("cinecam_camera")
	local old_dt = DT
	for _, fps in { 30, 60, 120 } do
		DT = 1 / fps
		local switches = #world.render_log
		world.phone_ui, world.phone, world.phone_task = false, true, true
		tick()
		world.phone_first_person = true
		tick(math.ceil(fps * 0.1) + 1)
		check(not world.cam.rendering and last_render().ms == 0,
			fps .. " FPS: first-person phone releases chase without a UI-open event")
		tick()
		check(camera.handle() == nil, fps .. " FPS: inactive camera is removed on the next tick")
		tick(fps)
		world.phone = false
		tick(fps * 2)
		check(not world.cam.rendering and #world.render_log == switches + 1,
			fps .. " FPS: the ongoing phone task keeps the cabin view after ACTIVE drops")
		world.phone = true
		tick()
		world.phone, world.phone_first_person = false, false
		tick(math.ceil(fps * 0.4))
		check(world.cam.rendering and #world.render_log == switches + 2,
			fps .. " FPS: one return when first person ends, even while the task winds down")
		world.phone_task = false
		tick(fps)
	end
	DT = old_dt
end
world.phone_ui, world.cell_camera = true, true
tick(8)
check(world.cam.rendering, "camera app starts the glide to the game view")
check(not world.enabled[0xA987235F] and not world.enabled[0xD2047988], "phone glide stops forcing both look controls")
tick(45)
check(not world.cam.rendering and last_render().on == false, "camera app hands the screen back to the game")
tick(30)
check(string.find(Combat_.status(), "phone", 1, true) ~= nil, "the handoff is for the phone: " .. Combat_.status())
check(not world.cam.exists, "the phone gets the screen with no CineCam camera left active")
check(world.hd == nil and world.stream_focus == nil, "the phone leaves streaming focus and the HD area to the game")
check(world.stream_frustum == nil or world.stream_frustum[1] == false, "the phone leaves the streaming frustum to the game")
world.phone_ui, world.cell_camera = false, false
tick(120)
check(world.cam.rendering, "CineCam glides back after the phone is put away")
