start_driving()
world.hold_chase = true -- measures the steady shot between cutaways
Presets.apply("b:cinematic")
Config.set("cam_input", "controller")
Config.set("drunk_enabled", false)
Config.set("speed_rumble", false)
world.skip_hud, world.speed = true, 18
local function delta(a, b)
	return (a - b + 180) % 360 - 180
end
local function drive()
	world.car.x += world.speed * DT * world.fwd.x
	world.car.y += world.speed * DT * world.fwd.y
	tick()
end
-- An idle right stick inside the original 0.12 dead zone must not adopt
-- the gameplay camera's own movement when steering with the left stick.
for _ = 1, 120 do drive() end
world.axes.RX, world.axes.RY = 0.08, -0.06
local yaw, pitch = world.cam.yaw, world.cam.pitch
for i = 1, 90 do
	world.axes.LX = 0.25 * math.sin(i / 9)
	world.gp_yaw += 0.5
	world.gp_pitch += 0.1
	drive()
end
check(math.abs(delta(world.cam.yaw, yaw)) < 0.4 and math.abs(world.cam.pitch - pitch) < 0.4,
	"stick drift doesn't turn steering into a manual orbit")
world.axes.LX, world.axes.RX, world.axes.RY = 0, 0, 0
world.gp_yaw, world.gp_pitch = 0, -5
for _ = 1, 120 do drive() end
world.gp_echo = true
world.relative_yaw, world.relative_pitch = 0, 0
for _, fps in { 30, 60, 120 } do
	DT, world.frame_time = 1 / fps, 1 / fps
	for _, sign in { 1, -1 } do
		local from = world.cam.yaw
		world.axes.RX = sign * 0.6
		for _ = 1, fps / 2 do drive() end
		local travel = delta(world.cam.yaw, from)
		check(math.abs(travel + math.deg(sign * 0.6 * 2.4 * 0.5)) < 0.5,
			string.format("%d FPS echoed camera: right stick moves %.2f degrees", fps, travel))
	end
end
world.axes.RX = 0
world.interactive_focus = true
local writes = world.coord_calls
world.axes.RX = 0.5
for _ = 1, 60 do
	world.relative_yaw += 5
	drive()
end
check(not world.cam.exists and world.coord_calls == writes,
	"the script leaves stick control to the game throughout a highlight")
world.axes.RX, world.interactive_focus = 0, false
for _ = 1, 240 do drive() end
local from = world.cam.yaw
world.axes.RX = 0.5
for _ = 1, 60 do drive() end
check(math.abs(delta(world.cam.yaw, from) + math.deg(0.6)) < 0.5, "right stick works again after Focus")
world.axes.RX = 0
for _ = 1, 480 do drive() end
check(math.abs(delta(world.cam.yaw, from)) < 1, "continued driving recenters even if gameplay keeps echoing")
Config.set("cam_autocenter", "off")
world.relative_yaw, world.relative_pitch = nil, nil
world.axes.RX = -0.5
for _ = 1, 60 do drive() end
world.axes.RX = 0
for _ = 1, 360 do drive() end
check(math.abs(delta(world.cam.yaw, from) - math.deg(0.6)) < 1,
	"missing relative getters still allow an orbit, and auto-center off retains it")
