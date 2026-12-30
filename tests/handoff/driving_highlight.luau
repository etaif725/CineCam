-- XInput driving highlight: the ability, interactive and scale natives
-- stay unchanged while game frames advance ~7 ms per 17 ms of real time.
start_driving()
Presets.apply("b:cinematic")
Config.set("drunk_enabled", false)
Config.set("speed_rumble", false)
world.skip_hud = true
world.speed, world.gas, world.ability_meter = 30, true, 20
local Camera = require("cinecam_camera")
local function drive(n, slow)
	for i = 1, n do
		DT = if i % 4 == 1 then 0.012 elseif i % 4 == 2 then 0.022 else 0.017
		world.frame_time = if slow then 0.007 else DT
		world.car.y += world.speed * world.frame_time
		tick()
	end
end
drive(150, false)
local writes, switches = world.coord_calls, #world.render_log
local resets = world.gp_resets
world.pads.LS, world.pads.RS = true, true
drive(1, false)
check(not world.cam.rendering and world.minimap_cam == nil and not last_render().on and last_render().ease
	and last_render().ms == 250 and world.coord_calls == writes,
	"LS+RS gives the game control immediately with one native 250 ms blend")
drive(4, false)
check(world.cam.exists and not world.cam.rendering and world.coord_calls == writes and #world.render_log == switches + 1,
	"the source camera survives the engine blend without a single pose write or restart")
world.pads.LS, world.pads.RS = false, false
drive(100, true)
local function released()
	for _, line in world.logs do
		if string.find(line, "Focus released", 1, true) then return true end
	end
	return false
end
check(not released(), "driving highlight survives the short slow-frame grace period")
-- A highlight can raise free aim late, then drop it and raise it again.
for i = 1, 2 do
	world.free_aim, world.aimcam = i == 1, i == 2
	drive(45, true)
	world.free_aim, world.aimcam = false, false
	drive(100, true)
end
check(not released() and Camera.handle() == nil and world.coord_calls == writes and #world.render_log == switches + 1,
	"CineCam stays out of the game's camera through late changes in highlight and aim")
world.axes.RX, world.axes.RY = 0.7, -0.4
drive(90, false)
check(not released() and world.coord_calls == writes and not world.cam.exists,
	"normal time cannot start a return over a held right-stick pan")
check(next(world.disabled) == nil and world.gp_resets == resets, "Focus leaves controls and the game camera untouched")
world.axes.RX, world.axes.RY = 0, 0
drive(120, false)
check(released() and Camera.settled_pose() and #world.render_log == switches + 2,
	"normal game time brings the chase back once")
world.pads.RS = true
drive(5, false)
check(math.abs(world.cam.yaw) > 160, "a separate R3 after the driving highlight works")
world.pads.RS = false
drive(60, false)
world.free_aim = true
drive(60, false)
check(not world.cam.rendering, "a new aim after the highlight still hands off")
world.free_aim = false
drive(150, false)
check(world.cam.rendering, "CineCam returns after real aim")

-- Time dilation alone is not a highlight. This includes a frame rate
-- change where host and game frames both get shorter after the chord.
table.clear(world.logs)
drive(120, true)
check(not released() and Camera.settled_pose(), "slow frames without a chord do not create a Focus cycle")
world.pads.LS, world.pads.RS = true, true
drive(4, false)
world.pads.LS, world.pads.RS = false, false
DT, world.frame_time = 1 / 144, 1 / 144
tick(220)
check(released(), "a change to 144 FPS cannot keep driving Focus alive")

-- Less pronounced slowdown used to fail the 60% threshold. Brief
-- full-speed islands and a script-scale change must not reclaim the lens.
drive(120, false)
Config.set("combat_handoff", false)
Config.set("combat_hide_arrows", false)
switches, writes = #world.render_log, world.coord_calls
world.pads.LS, world.pads.RS = true, true
drive(3, false)
world.pads.LS, world.pads.RS = false, false
DT = 1 / 60
for i = 1, 300 do
	world.frame_time = if i % 75 < 10 then DT else DT * 0.8
	world.time_scale = if i > 130 and i < 200 then 0.8 else 1
	world.car.y += world.speed * world.frame_time
	tick()
end
check(world.coord_calls == writes and not world.cam.exists and #world.render_log == switches + 1,
	"partial slowdown and short dropouts leave control with the game even with combat handoff disabled")
drive(130, false)
check(Camera.settled_pose() and #world.render_log == switches + 2, "one return after a partial slowdown")

-- Leave Focus looking almost backwards. The return takes the same 250 ms as the way in
-- and still curves around the car. Measure the actual return, not the solver target.
DT, world.frame_time = 1 / 60, 1 / 60
Config.set("blend_seconds", 0.6)
world.interactive_focus = true
tick(45)
world.gp_yaw = 165
tick(15)
world.interactive_focus = false
local previous, worst, min_radius = 165, 0, math.huge
local first, count, home = false, 0, nil
for _ = 1, 150 do
	world.car.y += world.speed * DT
	tick()
	if world.cam.rendering then
		local c = final_cam()
		count += 1
		if count == 1 then
			local gp = gameplay_cam()
			first = math.abs(c.x - gp.x) < 0.01 and math.abs(c.y - gp.y) < 0.01 and math.abs(c.z - gp.z) < 0.01
				and math.abs(c.yaw - gp.yaw) < 0.01 and math.abs(c.fov - gp.fov) < 0.01
		end
		worst = math.max(worst, math.abs((c.yaw - previous + 180) % 360 - 180))
		min_radius = math.min(min_radius, math.sqrt((c.x - world.car.x)^2 + (c.y - world.car.y)^2))
		previous = c.yaw
		if not home and math.abs(c.yaw) < 1 then home = count end
	end
end
check(first and Camera.settled_pose() and math.abs(previous) < 1, "return matches the visible Focus shot before settling behind the car")
check(home and home <= 17 and min_radius >= 5.99, string.format("wide Focus return: home in %d frames, %.2f deg max step, %.2f m closest approach", home or -1, worst, min_radius))

-- Time from the end of the slowdown to the first CineCam frame and to the finished glide, at an uneven frame rate.
Config.reset("combat_handoff")
Config.reset("combat_hide_arrows")
Config.set("return_delay", 0.8)
world.gp_yaw = 0
local function come_back()
	local started, settled
	local ms = 0
	for i = 1, 240 do
		DT = if i % 4 == 1 then 0.012 elseif i % 4 == 2 then 0.022 else 0.017
		world.frame_time = DT
		world.car.y += world.speed * DT
		tick()
		ms += DT * 1000
		if world.cam.rendering and not started then started = ms end
		if started and Combat.status() == "clear" then settled = ms break end
	end
	return started or 9999, settled or 9999
end
drive(150, false)
world.pads.LS, world.pads.RS = true, true
drive(4, false)
world.pads.LS, world.pads.RS = false, false
drive(60, true)
local started, settled = come_back()
check(started <= 260 and settled <= 530, string.format("a highlight returns at once (starts at %d ms, done at %d ms)", started, settled))

-- Dead Eye inside a drive-by: aim can outlast it. The return is just as quick once aim ends.
drive(150, false)
world.driveby, world.free_aim = true, true
drive(60, false)
world.pads.LS, world.pads.RS = true, true
drive(4, false)
world.pads.LS, world.pads.RS = false, false
drive(60, true)
drive(60, false)
check(not world.cam.rendering, "still aiming after Dead Eye keeps the game view")
world.driveby, world.free_aim = false, false
started, settled = come_back()
check(started <= 140 and settled <= 410, string.format("Dead Eye in a drive-by returns at once (starts at %d ms, done at %d ms)", started, settled))

-- Plain aiming keeps the player's own return delay.
drive(150, false)
world.driveby = true
drive(60, false)
world.driveby = false
started = come_back()
check(started >= 780, string.format("aim without Dead Eye keeps the Return delay setting (%d ms)", started))
