-- Look continuity, Focus release and interrupted glides
start_driving()

local camera = require("cinecam_camera")
local old_dt = DT
local function delta(a, b)
	return (a - b + 180) % 360 - 180
end
world.skip_hud, world.pop_oracle = true, true
world.speed = 0
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
world.look, world.gp_yaw, world.gp_hold = 0, 0, false
world.look_lr, world.look_ud, world.axes.RX, world.axes.RY = 0, 0, 0, 0
world.veh_handle = "LOOK_GLIDE_00001"
tick(120)
Presets.apply("b:cinematic")
Config.set("cam_look", true)
Config.set("combat_handoff", true)
Config.set("blend_seconds", 0.8)
Config.set("cam_fov", 70)
for _, fps in { 30, 60, 120 } do
	DT = 1 / fps
	for _, mode in { "controller", "mkb" } do
		Config.set("cam_input", mode)
		world.gp_yaw, world.gp_pitch = 0, -5
		world.relative_yaw = 0
		tick(3 * fps)
		if mode == "controller" then world.axes.RX = 0.45 else world.look_lr = 0.35 end
		for i = 1, fps / 2 do
			world.gp_yaw = -84 * i / fps
			tick()
		end
		local start = world.cam.yaw
		local last, worst, travel = start, 0, 0
		for i = 1, fps do
			world.gp_yaw = if i == 1 then -40 else 0
			world.gp_echo = i >= 4 and i <= 6
			world.relative_yaw -= 60 / fps
			tick()
			local step = delta(world.cam.yaw, last)
			worst, travel, last = math.max(worst, math.abs(step)), travel - step, world.cam.yaw
		end
		check(math.abs(delta(start, -42)) < 5 and travel > 12 and worst < 8,
			string.format("%s %d FPS held through recenter and echo: start %.1f travel %.1f step %.2f", mode, fps, start, travel, worst))
		world.axes.RX, world.look_lr = 0, 0
		world.relative_yaw = nil
		tick(3 * fps)
	end
	Config.set("cam_input", "controller")
	world.relative_yaw = 0
	world.axes.RX, world.gp_yaw = 0.5, -35
	tick(3)
	local before = world.coord_calls
	world.interactive_focus, world.gp_yaw = true, 0
	for _ = 1, math.floor(fps / 3) do
		world.relative_yaw -= 40 / fps
		tick()
	end
	check(not world.cam.exists and world.coord_calls == before, "Focus gives a held stick to the game from a side look at " .. fps .. " FPS")
	world.relative_yaw = nil
	world.axes.RX, world.interactive_focus = 0, false
	tick(fps)
	for _, mission in { false, true } do
		local label = string.format("%d FPS mission=%s", fps, tostring(mission))
		local switches = #world.render_log
		world.mission, world.focus_takes_view = mission, true
		world.focus, world.aimcam, world.free_aim, world.time_scale = true, true, true, 0.25
		tick(fps * 2)
		check(not world.cam.rendering, label .. " active Focus keeps the game shot")
		world.focus, world.focus_takes_view = false, false
		tick(math.ceil(fps * 1.1))
		check(world.cam.rendering, label .. " residual slow motion and aim allow return within 1.1 seconds")
		tick(fps * 2)
		check(camera.settled_pose() and #world.render_log == switches + 2, label .. " one exit and one settled return")
		world.mission, world.time_scale, world.aimcam, world.free_aim = false, 1, false, false
		tick(2)
		if mission then world.aimcam = true else world.free_aim = true end
		tick(fps)
		check(not world.cam.rendering, label .. " fresh aim is still recognized")
		world.aimcam, world.free_aim = false, false
		tick(fps * 3)
	end
	reset_pop()
	local switches = #world.render_log
	for _, effects in { false, true } do
		Config.set("speed_fov", if effects then 6 else 0)
		Config.set("speed_rumble", effects)
		world.pads.RS = true
		tick(math.ceil(fps / 4))
		world.pads.RS = nil
		for i = 1, fps * 4 do
			world.interactive_focus = i > fps and i <= fps * 2
			world.speed = 60 * i / (fps * 4)
			world.car.y += world.speed * DT
			tick()
		end
		world.speed = 0
		tick(fps)
	end
	check(world.pop_count == 0 and #world.render_log == switches + 4 and world.cam.rendering,
		string.format("%d FPS R3/Focus acceleration, effects off and on: %s", fps, pop_report()))
end
DT = 1 / 60
tick(120)
local fov = world.cam.fov
local switches = #world.render_log
camera.set_desired(false)
tick(25)
local halfway = world.cam.fov
check(fov > 55 and math.abs(halfway - (fov + 50) / 2) < 1, "manual exit eases through the FOV midpoint at 0.4 seconds")
camera.set_desired(true)
tick()
check(math.abs(world.cam.fov - halfway) < 0.2 and #world.render_log == switches, "mid-exit reversal starts on the displayed lens")
tick(60)
camera.set_desired(false)
for i = 1, 52 do
	world.gp_yaw = if i <= 24 then 179 else -179
	world.look = math.rad(world.gp_yaw)
	local last = final_cam().yaw
	tick()
	if i == 25 then
		check(math.abs(delta(final_cam().yaw, last)) < 10, "exit glide holds its arc across the rear heading wrap")
	end
end
local writes = world.coord_calls
world.gp_yaw, world.look = 0, 0
tick(30)
check(not world.cam.rendering and world.coord_calls == writes, "manual vanilla mode stops all hidden camera pose writes")
camera.set_desired(true)
tick(25)
check(math.abs(world.cam.fov - (fov + 50) / 2) < 1, "manual return uses the same ease and configured duration")
tick(60)
check(camera.settled_pose() and #world.render_log == switches + 2, "manual glides settle without an extra switch")
world.skip_hud, world.pop_oracle, DT = false, false, old_dt
