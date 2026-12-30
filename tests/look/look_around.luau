-- Look around, recentring and the hidden gameplay camera
start_driving()
world.hold_chase = true -- measures the steady shot between cutaways

world.fwd.x, world.fwd.y = 0, 1
world.gp_yaw = car_yaw_deg()
world.gp_pitch = Config.get("cam_pitch")
world.look_lr, world.look_ud = 0, 0
world.axes.RX, world.axes.RY = 0, 0
tick(30)
local function yaw_offset(): number
	return ((world.cam.yaw - car_yaw_deg() + 180) % 360) - 180
end
local function drive(ticks: number, turn_deg: number?)
	for _ = 1, ticks do
		if turn_deg then
			local a = math.atan2(-world.fwd.x, world.fwd.y) + math.rad(turn_deg)
			world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
		end
		world.car.x += world.fwd.x * 10 / 60
		world.car.y += world.fwd.y * 10 / 60
		tick()
	end
end
drive(30)
-- With the gameplay camera following the car, a turn with no look keeps the chase shot.
world.gp_follow = true
drive(120, 0.75) -- a 90 degree turn over 2 s, no look input
drive(45)
world.gp_follow = false
check(math.abs(yaw_offset()) < 8, string.format("stays centred through a turn with no look input (%.1f deg off)", yaw_offset()))
world.fwd.x, world.fwd.y = 0, 1
world.gp_yaw = car_yaw_deg()
world.gp_pitch = Config.get("cam_pitch")
drive(40)
-- Mouse input orbits the camera from the shot already on screen.
local mouse_from = yaw_offset()
for _ = 1, 20 do
	mouse_look(4.5)
	tick()
end
tick(10)
check(math.abs(yaw_offset() - mouse_from - 90) < 8, string.format("mouse movement swings the camera 90 deg (%.0f deg)", yaw_offset() - mouse_from))
local pitch_before_look = world.cam.pitch
for _ = 1, 12 do
	mouse_look(0, 1.0)
	tick()
end
check(world.cam.pitch > pitch_before_look + 6, string.format("mouse up and down follow the game look (%.1f -> %.1f deg)", pitch_before_look, world.cam.pitch))
check(next(world.disabled) == nil, "looking around never disables a game control")
check(not world.enabled[0xA987235F] and not world.enabled[0xD2047988], "looking around never forces a game control on")
local snap_from = yaw_offset()
world.look_lr = 0.45
mouse_look(6)
tick()
world.look_lr = 0
check(math.abs(yaw_offset() - snap_from) > 4, string.format("mouse look follows the game camera on the same tick (%.1f deg)", yaw_offset() - snap_from))
check(math.abs(yaw_offset() - snap_from - 6) < 2, string.format("that same tick applies the 6 deg game turn (%.1f deg)", yaw_offset() - snap_from))
-- Native mouse and vise-mnk: the hidden camera can sit still while CineCam is on screen.
local function reset_look()
	world.fwd.x, world.fwd.y = 0, 1
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = Config.get("cam_pitch")
	world.look = 0
	world.gp_hold = false
	world.look_lr, world.look_ud = 0, 0
	world.axes.RX, world.axes.RY = 0, 0
	world.gas, world.brake = false, false
	world.disabled[0xA987235F] = nil
	world.disabled[0xD2047988] = nil
	drive(120)
end
reset_look()
local frozen_from = yaw_offset()
for _ = 1, 16 do
	world.look_lr = 0.45
	world.car.x += world.fwd.x * 10 / 60
	world.car.y += world.fwd.y * 10 / 60
	tick()
end
tick(30)
check(string.find(require("cinecam_camera").status(), "look held", 1, true) ~= nil or string.find(require("cinecam_camera").status(), "look idle", 1, true) ~= nil, "a still hidden camera does not invent mouse look: " .. require("cinecam_camera").status())
world.look_lr = 0
tick(8)
press(0x71) -- F2: the menu freezes look, and Debug still shows the last driving source
tick(2)
check(string.find(require("cinecam_camera").status(), "look ", 1, true) ~= nil, "Debug keeps the last look source after the menu opens: " .. require("cinecam_camera").status())
press(0x71)
tick(2)
check(math.abs(yaw_offset() - frozen_from) < 4, string.format("a still hidden camera keeps the last game look (%.0f deg)", yaw_offset()))
world.gas = true
local gas_from = yaw_offset()
for _ = 1, 16 do
	world.look_lr = 0.45
	world.car.x += world.fwd.x * 10 / 60
	world.car.y += world.fwd.y * 10 / 60
	tick()
end
world.look_lr = 0
world.gas = false
tick(8)
mouse_look(40)
tick()
check(math.abs(yaw_offset() - gas_from) > 25, string.format("game look still swings the camera while gas is held (%.0f deg)", yaw_offset()))
-- Small mouse deltas sit under the stick dead zone.
reset_look()
local small_from = yaw_offset()
for _ = 1, 30 do
	world.look_lr = 0.05
	tick()
end
world.look_lr = 0
tick(8)
check(math.abs(yaw_offset() - small_from) < 3, string.format("a still hidden camera ignores a small mouse move (%.1f deg)", yaw_offset()))
-- Look controls can read 0 after they are disabled. UNBOUND still reports the mouse.
reset_look()
world.disabled[0xA987235F] = true
world.disabled[0xD2047988] = true
local unbound_from = yaw_offset()
for _ = 1, 16 do
	world.look_lr = 0.45
	tick()
end
world.look_lr = 0
world.disabled[0xA987235F] = nil
world.disabled[0xD2047988] = nil
tick(8)
check(math.abs(yaw_offset() - unbound_from) < 4, string.format("disabled look controls do not rebuild look (%.0f deg)", yaw_offset()))
-- vise-mnk maps mouse look onto the virtual right stick.
reset_look()
local stick_from = yaw_offset()
for _ = 1, 16 do
	world.axes.RX = 0.8
	tick()
end
world.axes.RX = 0
tick(8)
check(math.abs(yaw_offset() - stick_from) < 4, string.format("a still hidden camera does not rebuild stick look (%.0f deg)", yaw_offset()))
mouse_look(35)
tick()
check(string.find(require("cinecam_camera").status(), "look game", 1, true) ~= nil, "the camera status reports game look: " .. require("cinecam_camera").status())
check(math.abs(yaw_offset() - stick_from) > 20, string.format("the shot follows the gameplay camera on the same tick (%.0f deg)", yaw_offset()))
reset_look()
for _ = 1, 20 do
	mouse_look(4.5)
	tick()
end
tick(10)
-- When the game camera swings back, CineCam follows that auto-center.
for _ = 1, 40 do
	world.gp_yaw += (((car_yaw_deg() - world.gp_yaw + 180) % 360) - 180) * 0.2
	world.gp_pitch += (-5 - world.gp_pitch) * 0.2
	world.car.x += world.fwd.x * 10 / 60
	world.car.y += world.fwd.y * 10 / 60
	tick()
end
check(math.abs(yaw_offset()) < 12, string.format("CineCam follows the game camera auto-center (%.1f deg off)", yaw_offset()))
-- Let go while driving. The hidden camera is frozen under the script cam, so CineCam
-- returns the chase shot itself, the way vanilla does mid-drive.
for _ = 1, 20 do
	mouse_look(4.5)
	mouse_look(0, 0.6)
	tick()
end
tick(10)
local held_look = yaw_offset()
drive(40) -- still inside the delay: the look holds
check(math.abs(yaw_offset() - held_look) < 8, string.format("look holds through the follow delay (%.1f deg, was %.1f)", yaw_offset(), held_look))
drive(200)
check(math.abs(yaw_offset() - held_look) < 8, string.format("a still hidden camera keeps the look (%.1f deg, was %.1f)", yaw_offset(), held_look))
world.gp_yaw = car_yaw_deg()
world.gp_pitch = Config.get("cam_pitch")
tick(45)
check(math.abs(yaw_offset()) < 6, string.format("the shot follows the game camera home (%.1f deg off)", yaw_offset()))
check(math.abs(world.cam.pitch - Config.get("cam_pitch")) < 6, string.format("and pitch follows the game camera (%.1f deg)", world.cam.pitch))
-- Gas and reverse must not freeze look. After a glance, the shot still comes home.
world.fwd.x, world.fwd.y = 0, 1
world.gp_yaw = car_yaw_deg()
world.gp_pitch = Config.get("cam_pitch")
drive(30)
for _ = 1, 20 do
	mouse_look(4.5)
	tick()
end
tick(10)
world.gas = true
drive(200)
check(math.abs(yaw_offset()) > 60, string.format("holding gas does not invent a recenter (%.1f deg off)", yaw_offset()))
world.gp_yaw = car_yaw_deg()
tick(45)
check(math.abs(yaw_offset()) < 6, string.format("holding gas still follows the game camera home (%.1f deg off)", yaw_offset()))
world.gas = false
world.gp_yaw = car_yaw_deg()
for _ = 1, 20 do
	mouse_look(4.5)
	tick()
end
tick(10)
world.brake = true
for _ = 1, 200 do
	world.car.x -= world.fwd.x * 4 / 60
	world.car.y -= world.fwd.y * 4 / 60
	tick()
end
check(world.cam.rendering, "holding reverse keeps the chase camera on screen")
world.brake = false
world.gas = true
world.gp_yaw = car_yaw_deg()
tick(45)
drive(40)
check(world.cam.rendering, "gas after reverse brings the chase camera back")
check(math.abs(yaw_offset()) < 8, string.format("gas after reverse follows the game camera home (%.1f deg off)", yaw_offset()))
world.gas = false
-- Hidden camera can twitch while throttle or reverse is held. That is not look input.
world.gp_yaw = car_yaw_deg()
world.gp_pitch = Config.get("cam_pitch")
drive(20)
for _ = 1, 20 do
	mouse_look(4.5)
	mouse_look(0, 0.4)
	tick()
end
tick(10)
local twitched_from = yaw_offset()
check(math.abs(twitched_from) > 70, string.format("look is held before throttle twitch (%.0f deg)", twitched_from))
world.gas = true
for i = 1, 200 do
	world.car.x += world.fwd.x * 10 / 60
	world.car.y += world.fwd.y * 10 / 60
	world.gp_yaw += if i % 2 == 0 then 0.15 else -0.15
	world.gp_pitch += if i % 2 == 0 then 0.08 else -0.08
	tick()
end
check(math.abs(yaw_offset() - twitched_from) < 20, string.format("the shot stays with the game camera through a throttle twitch (%.1f deg, was %.1f)", yaw_offset(), twitched_from))
world.gas = false
world.gp_yaw = car_yaw_deg()
for _ = 1, 20 do
	mouse_look(4.5)
	tick()
end
tick(10)
world.brake = true
for i = 1, 200 do
	world.car.x -= world.fwd.x * 4 / 60
	world.car.y -= world.fwd.y * 4 / 60
	world.gp_yaw += if i % 2 == 0 then 0.15 else -0.15
	tick()
end
check(world.cam.rendering, "a reverse camera twitch leaves the chase camera on screen")
world.brake = false
world.gas = true
drive(50)
world.gas = false
-- After reverse the hidden camera can sit off the car. Look must still come home.
world.gas = true
world.gp_yaw = car_yaw_deg()
drive(40)
for _ = 1, 20 do
	mouse_look(4.5)
	tick()
end
tick(10)
world.gp_yaw = car_yaw_deg() + 80
tick()
drive(40)
check(math.abs(yaw_offset() - 80) < 12, string.format("the shot stays with a hidden camera that stays swung out (%.1f deg off)", yaw_offset()))
world.gas = false
world.brake = false
world.gp_yaw = car_yaw_deg()
world.gp_pitch = -5
world.fwd.x, world.fwd.y = 0, 1
world.car.x, world.car.y = 0, 0
drive(40)
-- The hidden camera is still swung out. Its late return must not pull the shot off center.
for _ = 1, 40 do
	world.gp_yaw += (((car_yaw_deg() - world.gp_yaw + 180) % 360) - 180) * 0.2
	world.car.x += world.fwd.x * 10 / 60
	world.car.y += world.fwd.y * 10 / 60
	tick()
end
check(math.abs(yaw_offset()) < 6, string.format("a late hidden-camera return leaves the centered shot alone (%.1f deg off)", yaw_offset()))
-- The hidden camera is left alone while nobody looks around.
world.gp_pitch = -85
local resets_idle = world.gp_resets
drive(60)
check(world.gp_resets == resets_idle and math.abs(world.gp_pitch + 85) < 0.01,
	"CineCam never resets the hidden camera while driving")
-- Drive-by keeps the game camera as the player left it. CineCam does not reset look.
world.gp_pitch = -85
world.gp_yaw = car_yaw_deg() + 140
world.driveby = true
tick(1)
check(math.abs(world.gp_pitch + 85) < 0.01 and math.abs(((world.gp_yaw - car_yaw_deg() - 140 + 180) % 360) - 180) < 1,
	"drive-by keeps the game camera where the player left it")
local resets = world.gp_resets
drive(60)
check(world.gp_resets == resets, "the game camera is left alone while the game has the screen")
world.driveby = false
drive(120)
check(world.cam.rendering, "CineCam comes back after combat")
-- A build where the hidden camera does follow the car.
world.gp_follow = true
drive(120, -0.75)
drive(45)
check(math.abs(yaw_offset()) < 4, string.format("stays centred when the hidden camera follows the car (%.1f deg off)", yaw_offset()))
world.gp_follow = false
-- Left and right turns must stay locked behind the car, even if the hidden camera jumps
-- back toward the car in the middle of the turn.
local function turn_step_max(turn_deg: number, yank: boolean): (number, number)
	world.fwd.x, world.fwd.y = 0, 1
	world.car.x, world.car.y = 0, 0
	world.gp_yaw = 0
	world.gp_follow = true
	tick(80)
	drive(40)
	local prev = world.cam.yaw
	local step_max, off_max = 0.0, 0.0
	for i = 1, 120 do
		local a = math.atan2(-world.fwd.x, world.fwd.y) + math.rad(turn_deg)
		world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
		world.car.x += world.fwd.x * 16 / 60
		world.car.y += world.fwd.y * 16 / 60
		if yank and i == 50 then
			world.gp_yaw = car_yaw_deg()
		end
		tick()
		if i > 12 then
			step_max = math.max(step_max, math.abs(((world.cam.yaw - prev + 180) % 360) - 180))
			off_max = math.max(off_max, math.abs(yaw_offset()))
		end
		prev = world.cam.yaw
	end
	world.gp_follow = false
	return step_max, off_max
end
local left_step, left_off = turn_step_max(0.75, false)
check(left_step < 1.3 and left_off < 26, string.format("a left turn stays smooth behind the car (step %.2f deg, %.1f deg off)", left_step, left_off))
local right_step, right_off = turn_step_max(-0.75, false)
check(right_step < 1.3 and right_off < 26, string.format("a right turn stays smooth behind the car (step %.2f deg, %.1f deg off)", right_step, right_off))
local yank_step, yank_off = turn_step_max(0.75, true)
check(yank_off < 26, string.format("a hidden-camera snap during a left turn follows the gameplay camera (step %.2f deg, %.1f deg off)", yank_step, yank_off))
yank_step, yank_off = turn_step_max(-0.75, true)
check(yank_off < 26, string.format("a hidden-camera snap during a right turn follows the gameplay camera (step %.2f deg, %.1f deg off)", yank_step, yank_off))
-- After a turn the gameplay camera is already behind the car, so the shot stays there.
local function recenter_after_turn(turn_deg: number): (number, number, boolean)
	world.fwd.x, world.fwd.y = 0, 1
	world.car.x, world.car.y = 0, 0
	world.gp_yaw = 0
	world.gp_follow = true
	tick(80)
	drive(40)
	for _ = 1, 90 do
		local a = math.atan2(-world.fwd.x, world.fwd.y) + math.rad(turn_deg)
		world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
		world.car.x += world.fwd.x * 16 / 60
		world.car.y += world.fwd.y * 16 / 60
		tick()
	end
	local prev = world.cam.yaw
	local step_max, prev_off = 0.0, math.abs(yaw_offset())
	local easing = true
	for _ = 1, 70 do
		world.car.x += world.fwd.x * 16 / 60
		world.car.y += world.fwd.y * 16 / 60
		tick()
		local step = math.abs(((world.cam.yaw - prev + 180) % 360) - 180)
		step_max = math.max(step_max, step)
		local off = math.abs(yaw_offset())
		if off > prev_off + 0.35 then
			easing = false
		end
		prev_off = off
		prev = world.cam.yaw
	end
	world.gp_follow = false
	return step_max, math.abs(yaw_offset()), easing
end
local left_home_step, left_home_off, left_ease = recenter_after_turn(0.75)
check(left_home_off < 8, string.format("after a left turn the camera stays with the gameplay camera (%.1f deg off)", left_home_off))
check(left_ease and left_home_step < 1.15, string.format("and that left-turn heading eases home (%.2f deg step)", left_home_step))
local right_home_step, right_home_off, right_ease = recenter_after_turn(-0.75)
check(right_home_off < 8, string.format("after a right turn the camera stays with the gameplay camera (%.1f deg off)", right_home_off))
check(right_ease and right_home_step < 1.15, string.format("and that right-turn heading eases home (%.2f deg step)", right_home_step))
reset_look()
for _ = 1, 20 do
	mouse_look(4.5)
	tick()
end
tick(10)
drive(70)
local center_prev = world.cam.yaw
local center_step = 0.0
for _ = 1, 140 do
	world.car.x += world.fwd.x * 10 / 60
	world.car.y += world.fwd.y * 10 / 60
	tick()
	center_step = math.max(center_step, math.abs(((world.cam.yaw - center_prev + 180) % 360) - 180))
	center_prev = world.cam.yaw
end
check(center_step < 1.8, string.format("a still hidden camera does not snap the held look (%.2f deg step)", center_step))
check(math.abs(yaw_offset()) > 60, string.format("CineCam does not invent a look recenter (%.1f deg off)", yaw_offset()))
-- Auto-center stays the game's. A still hidden camera keeps the look for every setting.
world.gp_yaw = car_yaw_deg()
world.gp_pitch = Config.get("cam_pitch")
drive(30)
for _ = 1, 20 do
	mouse_look(4.5)
	tick()
end
tick(10)
Config.set("cam_autocenter", "off")
local held_off = yaw_offset()
drive(200)
check(math.abs(yaw_offset() - held_off) < 8, string.format("Off keeps the look after you let go (%.1f deg, was %.1f)", yaw_offset(), held_off))
Config.set("cam_autocenter", "1.5")
world.gp_yaw = car_yaw_deg()
drive(40)
for _ = 1, 20 do
	mouse_look(4.5)
	tick()
end
tick(10)
local held_hold = yaw_offset()
drive(70)
check(math.abs(yaw_offset() - held_hold) < 8, string.format("1.5 s does not invent a recenter while the hidden camera stays still (%.1f deg, was %.1f)", yaw_offset(), held_hold))
drive(200)
check(math.abs(yaw_offset() - held_hold) < 8, string.format("1.5 s still keeps the look while the hidden camera stays still (%.1f deg, was %.1f)", yaw_offset(), held_hold))
Config.set("cam_autocenter", "console")
world.gp_yaw = car_yaw_deg()
drive(40)
for _ = 1, 20 do
	mouse_look(4.5)
	tick()
end
tick(10)
local held_console = yaw_offset()
drive(200)
check(math.abs(yaw_offset() - held_console) < 8, string.format("Console does not invent a recenter while the hidden camera stays still (%.1f deg, was %.1f)", yaw_offset(), held_console))
world.gp_yaw = car_yaw_deg()
tick(45)
check(math.abs(yaw_offset()) < 6, string.format("Console follows the game camera home (%.1f deg off)", yaw_offset()))
Config.reset("cam_autocenter")
-- MKB keeps mouse look while driving. Gas and reverse do not bring the shot home.
local mkb_distance, mkb_height = Config.get("cam_distance"), Config.get("cam_height")
local mkb_pitch, mkb_fov = Config.get("cam_pitch"), Config.get("cam_fov")
Config.set("cam_input", "mkb")
check(Config.get("cam_autocenter") == "off", "MKB sets Auto-center Off")
check(Config.get("cam_distance") == mkb_distance and Config.get("cam_height") == mkb_height, "MKB keeps the Controller distance and height")
check(Config.get("cam_pitch") == mkb_pitch and Config.get("cam_fov") == mkb_fov, "MKB keeps the Controller pitch and FOV")
Config.set("cam_autocenter", "console")
check(Config.get("cam_autocenter") == "off", "MKB keeps Auto-center Off")
world.gp_yaw = car_yaw_deg()
world.gp_pitch = Config.get("cam_pitch")
world.look_lr, world.look_ud = 0, 0
world.axes.RX, world.axes.RY = 0, 0
world.gas, world.brake = false, false
drive(80)
tick()
check(string.find(require("cinecam_camera").status(), "input mkb", 1, true) ~= nil, "the camera status reports MKB: " .. require("cinecam_camera").status())
check(string.find(require("cinecam_camera").status(), "center off", 1, true) ~= nil, "MKB camera status reports center off: " .. require("cinecam_camera").status())
check(math.abs(yaw_offset()) < 6, string.format("MKB keeps the Controller chase heading (%.1f deg off)", yaw_offset()))
check(math.abs(world.cam.pitch - Config.get("cam_pitch")) < 4, string.format("MKB keeps the Controller chase pitch (%.1f deg)", world.cam.pitch))
world.gas = true
local mkb_idle = yaw_offset()
for _ = 1, 16 do
	world.look_lr = 0.45
	world.car.x += world.fwd.x * 10 / 60
	world.car.y += world.fwd.y * 10 / 60
	tick()
end
world.look_lr = 0
drive(20)
check(math.abs(yaw_offset() - mkb_idle) < 8, string.format("MKB mouse look stays put while the hidden camera stays still (%.1f deg)", yaw_offset()))
world.keys[0x02] = true
tick(4)
check(world.cam.rendering, "MKB right click keeps CineCam on screen")
world.look_lr = 0
world.keys[0x02] = nil
local hidden_from = yaw_offset()
for _ = 1, 20 do
	mouse_look(4.5)
	world.car.x += world.fwd.x * 10 / 60
	world.car.y += world.fwd.y * 10 / 60
	tick()
end
check(math.abs(yaw_offset() - hidden_from) > 25, string.format("MKB follows the hidden camera mouse look without a right-click gate (%.0f deg)", yaw_offset()))
local mkb_from = yaw_offset()
for _ = 1, 16 do
	world.look_lr = 0.45
	world.car.x += world.fwd.x * 10 / 60
	world.car.y += world.fwd.y * 10 / 60
	tick()
end
world.look_lr = 0
world.keys[0x02] = nil
drive(20)
mouse_look(40)
tick()
check(math.abs(yaw_offset() - mkb_from) > 25, string.format("MKB game look works while gas is held (%.0f deg)", yaw_offset()))
local mkb_held = yaw_offset()
drive(200)
check(math.abs(yaw_offset() - mkb_held) < 8, string.format("MKB keeps the look while gas stays held (%.1f deg, was %.1f)", yaw_offset(), mkb_held))
world.gas = false
Config.set("cam_reverse_flip", false)
world.brake = true
world.keys[0x02] = true
local mkb_rev_from = yaw_offset()
for _ = 1, 16 do
	world.look_lr = 0.45
	world.car.x -= world.fwd.x * 4 / 60
	world.car.y -= world.fwd.y * 4 / 60
	tick()
end
world.look_lr = 0
world.keys[0x02] = nil
for _ = 1, 20 do
	world.car.x -= world.fwd.x * 4 / 60
	world.car.y -= world.fwd.y * 4 / 60
	tick()
end
world.look_lr = 0.45
mouse_look(40)
tick()
world.look_lr = 0
for _ = 1, 50 do
	world.car.x -= world.fwd.x * 4 / 60
	world.car.y -= world.fwd.y * 4 / 60
	tick()
end
check(world.cam.rendering, "MKB reverse keeps the chase camera on screen")
world.brake = false
world.gas = true
drive(50)
world.gas = false
Config.reset("cam_reverse_flip")
-- The hidden PC camera only glances. MKB mouse look follows that game look.
world.fwd.x, world.fwd.y = 0, 1
world.gp_yaw = car_yaw_deg()
world.gp_pitch = Config.get("cam_pitch")
world.look_lr, world.look_ud = 0, 0
drive(40)
local glance_from = yaw_offset()
world.keys[0x02] = true
for _ = 1, 50 do
	world.look_lr = 0.45
	local glance = car_yaw_deg() + 35
	world.gp_yaw += math.clamp(glance - world.gp_yaw, -2, 2)
	world.car.x += world.fwd.x * 10 / 60
	world.car.y += world.fwd.y * 10 / 60
	tick()
end
world.look_lr = 0
world.keys[0x02] = nil
tick(10)
check(math.abs(yaw_offset() - glance_from - 35) < 8, string.format("MKB mouse look follows the hidden camera glance (%.0f deg)", yaw_offset() - glance_from))
reset_look()
tick(100)
world.keys[0x02] = true
local mkb_still = yaw_offset()
for _ = 1, 50 do
	world.look_lr = 0.45
	world.car.x += world.fwd.x * 10 / 60
	world.car.y += world.fwd.y * 10 / 60
	tick()
end
world.look_lr = 0
world.keys[0x02] = nil
tick(8)
check(math.abs(yaw_offset() - mkb_still) < 4, string.format("MKB keeps the last look when the hidden camera stays still (%.0f deg)", yaw_offset()))
local pitch_before_mkb = world.cam.pitch
for _ = 1, 16 do
	mouse_look(0, 0.6)
	tick()
end
tick(8)
check(math.abs(world.cam.pitch - pitch_before_mkb) > 4, string.format("MKB pitch follows the gameplay camera (%.1f -> %.1f deg)", pitch_before_mkb, world.cam.pitch))
-- Look back while driving forward. The mouse owns the shot until it moves again.
world.fwd.x, world.fwd.y = 0, 1
world.gp_yaw = car_yaw_deg()
world.gp_pitch = Config.get("cam_pitch")
world.look_lr, world.look_ud = 0, 0
drive(40)
world.gas = true
for _ = 1, 40 do
	mouse_look(4.5)
	world.car.x += world.fwd.x * 10 / 60
	world.car.y += world.fwd.y * 10 / 60
	tick()
end
check(math.abs(math.abs(yaw_offset()) - 180) < 12, string.format("MKB can look back while driving forward (%.0f deg)", yaw_offset()))
local back_held = yaw_offset()
drive(80)
check(math.abs(yaw_offset() - back_held) < 12, string.format("MKB look-back stays while the mouse is still (%.1f deg, was %.1f)", yaw_offset(), back_held))
for _, key in { "b:fly_drone", "b:fly_drone_dyn", "b:chopper_chase" } do
	world.gp_yaw = car_yaw_deg()
	Presets.apply(key)
	tick(120)
	local start = ((world.cam.yaw - car_yaw_deg() + 180) % 360) - 180
	local before, total, largest = world.cam.yaw, 0, 0
	for _ = 1, 80 do
		mouse_look(4.5)
		tick()
		local step = ((world.cam.yaw - before + 180) % 360) - 180
		before = world.cam.yaw
		total += step
		largest = math.max(largest, math.abs(step))
	end
	world.look_lr = 0
	check(math.abs(math.abs(total) - 360) < 8, string.format("%s: the mouse turns a full circle around the car (%.0f deg)", Presets.label(), total))
	check(largest < 6, string.format("%s: the circle has no jump (largest step %.1f deg)", Presets.label(), largest))
	tick(60)
	local rest = ((world.cam.yaw - car_yaw_deg() - start + 180) % 360) - 180
	check(math.abs(rest) < 12, string.format("%s: a full circle ends on the same shot (%.1f deg off)", Presets.label(), rest))
end
Presets.reset_to_default()
world.gp_yaw = car_yaw_deg()
world.gp_pitch = Config.get("cam_pitch")
tick(40)
world.gp_yaw = car_yaw_deg()
tick(10)
for _ = 1, 20 do
	mouse_look(4.5)
	tick()
end
tick(8)
local glance = yaw_offset()
-- A game return inside 1.5 s of the last look must not take the shot home.
for _ = 1, 20 do
	world.gp_yaw += (((car_yaw_deg() - world.gp_yaw + 180) % 360) - 180) * 0.25
	world.car.x += world.fwd.x * 10 / 60
	world.car.y += world.fwd.y * 10 / 60
	tick()
end
check(math.abs(yaw_offset() - glance) < 12, string.format("MKB holds the look when the game camera returns inside 1.5 s (%.1f deg, was %.1f)", yaw_offset(), glance))
-- Game auto-center Off: the gameplay camera stays out, so CineCam never recenters.
world.gp_yaw = car_yaw_deg() + 90
drive(120)
check(math.abs(yaw_offset() - glance) < 12, string.format("MKB never recenters while the game leaves the look out (%.1f deg, was %.1f)", yaw_offset(), glance))
-- After the mouse has been still more than 1.5 s, a game return may take the shot home.
world.gp_yaw = car_yaw_deg()
tick(45)
check(math.abs(yaw_offset()) < 12, string.format("MKB follows a game return after 1.5 s of still mouse (%.1f deg off)", yaw_offset()))
world.gas = false
world.gp_yaw = car_yaw_deg()
world.gp_pitch = Config.get("cam_pitch")
Config.set("cam_reverse_flip", true)
world.brake = true
for _ = 1, 200 do
	world.car.x -= world.fwd.x * 4 / 60
	world.car.y -= world.fwd.y * 4 / 60
	tick()
end
check(world.cam.rendering, "MKB reverse keeps the chase camera on screen")
-- Hidden camera reverse swing with no mouse stays off the chase look.
world.gp_yaw = car_yaw_deg() + 180
tick(30)
check(world.cam.rendering, "MKB reverse stays on the chase camera through a hidden reverse swing")
world.brake = false
world.gas = true
for _ = 1, 80 do
	world.car.x += world.fwd.x * 6 / 60
	world.car.y += world.fwd.y * 6 / 60
	world.gp_yaw = car_yaw_deg() + 180
	tick()
end
check(world.cam.rendering, "MKB gas brings the chase camera back")
check(math.abs(yaw_offset()) < 15, string.format("MKB gas does not lock look on a hidden reverse camera (%.1f deg off)", yaw_offset()))
world.gas = false
world.gp_yaw = car_yaw_deg()
Config.reset("cam_reverse_flip")
-- Reverse stays latched until the car rolls forward, so clear that shot before look-off.
world.gas = true
drive(80)
world.gas = false
world.gp_yaw = car_yaw_deg()
world.gp_pitch = Config.get("cam_pitch")
Config.set("cam_input", "controller")
check(Config.get("cam_autocenter") == "console", "leaving MKB restores Console auto-center")
world.gp_yaw = car_yaw_deg()
world.gp_pitch = Config.get("cam_pitch")
tick(90)
Config.set("cam_look", false)
for _ = 1, 20 do
	mouse_look(4.5)
	tick()
end
tick(90)
check(math.abs(yaw_offset()) < 6, string.format("Look around off keeps the camera behind the car (%.1f deg)", yaw_offset()))
Config.reset("cam_look")
world.fwd.x, world.fwd.y = 0, 1
world.car.x, world.car.y = 0, 40
world.gp_yaw = car_yaw_deg()
world.gp_pitch = Config.get("cam_pitch")
tick(100)
