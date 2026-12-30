-- Focus and highlights: the game has exclusive control until release.
local Presets_ = require("cinecam_presets")
start_driving()
world.hold_chase = true -- measures the steady shot between cutaways

;(function()
	local function turned(base: number): number
		return math.abs(((world.cam.yaw - base + 180) % 360) - 180)
	end
	local function game_owns_camera()
		return not world.cam.exists and not world.cam.rendering and world.minimap_cam == nil
	end
	local function count_logs(text: string): number
		local n = 0
		for _, line in world.logs do
			if string.find(line, text, 1, true) then
				n += 1
			end
		end
		return n
	end
	local function start_chord()
		world.pads.LS, world.pads.RS = true, true
		world.time_scale = 0.35
	end
	local function lift_chord()
		world.pads.LS, world.pads.RS = nil, nil
	end

	Presets_.apply("b:cinematic")
	settle_chase()
	tick(300)
	local before = count_logs("Focus hold")
	local writes, switches = world.coord_calls, #world.render_log
	start_chord()
	tick(45)
	check(count_logs("Focus hold") > before, "LS + RS is seen as Focus")
	check(game_owns_camera() and world.coord_calls == writes, "LS + RS releases the script camera from the first tick")
	lift_chord()
	for _ = 1, 30 do
		world.gp_yaw += 2
		tick()
	end
	check(game_owns_camera() and turned(final_cam().yaw) > 45, "the player's game camera can turn freely")
	world.gas = true
	tick(30)
	world.gas = false
	check(game_owns_camera() and world.coord_calls == writes, "gas cannot reclaim the highlight")
	world.gp_yaw = car_yaw_deg()
	world.time_scale = 1
	tick(150)
	check(world.cam.rendering and #world.render_log == switches + 2, "one exit and one return after Focus")

	-- A side look must not fight the game centring its own camera.
	for _, kind in { "a highlight", "LS + RS" } do
		settle_chase()
		tick(60)
		local centre = world.cam.yaw
		for _ = 1, 15 do
			world.gp_yaw += 3
			world.look_lr, world.axes.RX = 1, 1
			tick()
		end
		world.look_lr, world.axes.RX = 0, 0
		tick(60)
		check(turned(centre) > 30, string.format("the player looks to the side before %s (%.0f deg)", kind, turned(centre)))
		writes, switches = world.coord_calls, #world.render_log
		if kind == "a highlight" then
			world.interactive_focus = true
		else
			start_chord()
		end
		tick()
		lift_chord()
		world.gp_yaw = car_yaw_deg()
		tick(30)
		check(game_owns_camera() and world.coord_calls == writes, kind .. " takes over a side look without a scripted swing")
		world.interactive_focus = false
		world.time_scale = 1
		tick(180)
		check(world.cam.rendering and #world.render_log == switches + 2 and turned(centre) < 1, kind .. " returns once without stale look")
	end

	settle_chase()
	tick(60)
	world.interactive_focus = true
	world.relative_yaw = 0
	tick(5)
	writes = world.coord_calls
	world.axes.RX = 1
	for _ = 1, 20 do
		world.relative_yaw -= 1
		world.gp_yaw -= 1
		tick()
	end
	world.relative_yaw = nil
	world.axes.RX = 0
	tick(2)
	check(game_owns_camera() and math.abs(final_cam().yaw - world.gp_yaw) < 0.1, "the game alone supplies the visible stick look")
	tick(30)
	check(world.coord_calls == writes, "releasing the right stick cannot start a hidden orbit")
	world.interactive_focus = false
	tick(120)
	check(next(world.disabled) == nil, "Focus never disables a game control")
	check(world.cam.rendering and turned(car_yaw_deg()) < 1, "parked, the chase returns without stale Focus input")
	world.gp_yaw = car_yaw_deg()
	local biggest, last = 0, world.cam.yaw
	for _ = 1, 420 do
		world.car.y += 12 / 60
		tick()
		biggest = math.max(biggest, turned(last))
		last = world.cam.yaw
	end
	check(turned(car_yaw_deg()) < 5 and biggest < 6, string.format("driving on eases that look home (%.0f deg left, largest step %.1f deg)", turned(car_yaw_deg()), biggest))

	-- The frame rate climbs when Focus ends. Against the baseline frozen during Focus that
	-- read as a slowed clock, and Focus never let go.
	settle_chase()
	local released = count_logs("Focus released")
	start_chord()
	tick(2)
	lift_chord()
	tick(45)
	world.time_scale = 1
	local old_dt = DT
	DT, world.frame_time = 1 / 90, 1 / 90
	local over = 0
	while count_logs("Focus released") == released and over < 600 do
		tick()
		over += 1
	end
	DT, world.frame_time = old_dt, nil
	check(over <= 150, string.format("a faster frame after Focus still ends it (%d ticks)", over))

	local function drive_on()
		settle_chase()
		for _ = 1, 90 do
			world.car.y += 8 / 60
			tick()
		end
		return world.cam.yaw
	end
	local start = drive_on()
	world.pads.RS = true
	tick(3)
	check(turned(start) > 160, "a separate R3 still looks behind after the Focus chord")
	world.pads.RS = nil
	tick(4)

	-- R3 a frame ahead of L3 is still the chord.
	start = drive_on()
	world.pads.RS = true
	tick(1)
	local flash = turned(start)
	world.pads.LS = true
	for _ = 1, 20 do
		tick()
		flash = math.max(flash, turned(start))
	end
	check(flash < 1, string.format("R3 just ahead of L3 never flashes the rear view (%.1f deg)", flash))
	lift_chord()
	tick(90)

	print("-- focus chord release on a stuck pad report")
	world.ability_meter = 100
	settle_chase()
	tick(300)
	switches = #world.render_log
	released = count_logs("Focus released")
	world.pads.LS, world.pads.RS = true, true
	tick(200)
	check(world.cam.rendering and #world.render_log == switches + 2, "a stuck chord cannot repeatedly take the camera")
	check(count_logs("Focus released") > released, "and Focus still lets go of it")
	local started = false
	for _, line in world.logs do
		if string.find(line, "Focus hold", 1, true) and string.find(line, "pad=sdl3", 1, true) and string.find(line, "LS=true", 1, true) then
			started = true
		end
	end
	check(started, "Focus start logs the pad backend and the stick clicks")
	lift_chord()
	tick(20)
	start = drive_on()
	world.pads.RS = true
	tick(3)
	check(turned(start) > 160, "R3 after a stuck Focus chord still looks behind")
	world.pads.RS = nil
	tick(4)
	check(string.find(require("cinecam_camera").status(), "pad sdl3", 1, true) ~= nil, "Debug camera status shows the pad backend: " .. require("cinecam_camera").status())

	Presets_.apply("b:fly_drone")
	tick(120)
	world.focus = true
	world.time_scale = 0.35
	tick(45)
	check(game_owns_camera(), "Flying drone also releases Focus to the game")
	world.focus = false
	world.time_scale = 1
	tick(60)
	Presets_.apply("b:cinematic")
	settle_chase()

	for _, handoff in { true, false } do
		Config.set("combat_handoff", handoff)
		tick(60)
		local resets = world.gp_resets
		writes = world.coord_calls
		world.focus = true
		world.aimcam = true
		tick(45)
		check(game_owns_camera() and world.coord_calls == writes and string.find(require("cinecam_combat").status(), "focus"),
			"Focus owns the view regardless of combat handoff " .. tostring(handoff))
		check(world.gp_resets == resets, "Focus does not reset the game camera")
		world.focus = false
		world.aimcam = false
		tick(90)
	end
	Config.reset("combat_handoff")

	-- The game may put its own camera on screen for Focus. CineCam must not fight it.
	world.focus_takes_view = true
	world.focus = true
	tick(12)
	check(not world.cam.rendering, "CineCam steps aside when the game puts its own camera up for Focus")
	world.focus = false
	world.focus_takes_view = false
	tick(120)
	check(world.cam.rendering, "and glides back after that Focus")

	print("-- focus mode during a drive-by")
	world.driveby = true
	tick(60)
	check(not world.cam.rendering, "drive-by has the screen")
	world.focus = true
	world.aimcam = true
	world.driveby = false -- the game may stop reporting the drive-by while focus aims
	local resets_focus = world.gp_resets
	tick(180)
	check(not world.cam.rendering, "focus mode keeps the drive-by view instead of bringing CineCam back")
	check(world.gp_resets == resets_focus, "and the game's aim is left alone")
	world.focus = false
	world.aimcam = false
	tick(240)
	check(world.cam.rendering, "CineCam comes back once focus and the drive-by end")
	world.focus = true
	tick(45)
	check(game_owns_camera(), "unarmed Focus releases CineCam")
	resets_focus = world.gp_resets
	world.driveby = true
	tick(60)
	check(not world.cam.rendering and world.gp_resets == resets_focus, "a drive-by started during focus hands over without resetting the aim")
	world.driveby = false
	world.focus = false
	tick(240)
end)()
