-- Exercise the actual entry loop, motion estimator, route reader and cameras.
-- Use the same adapter as VISE. Only the native responses are simulated.
local Drive = require("cinecam_drive")
local _, task = world.drive_fixture()
local drive_tick = Drive.tick
local message
Drive.tick = function(...)
	message = drive_tick(...)
	return message
end

start_driving()
world.skip_hud = true
Config.set("road_enabled", false)
Config.set("arrows_enabled", false)
Config.set("drive_profile", "standard") -- 18.85 m/s on this road, above the fallback cap
-- Reproduce the live refusal: valid waypoint, complete route, no camera
-- match. Start outside even the navigation band's 12 m projection range.
world.car.x, world.car.y, world.car.z = 16, 0, 30
world.routes[0] = { { 0, 0, 30 }, { 0, 500, 30 } }
tick(50)
local function openDrive()
	Menu.open("drive")
	local _,m = Menu.view()
	assert(m.tab == "drive" and m.rows[m.sel].id == "drive_toggle")
end
openDrive()
check(not Drive.needed() and task.starts == 0, "opening the real F2 drive page stays idle")
Menu.open("home")
press(0x28)
press(0x28)
local _, start = Menu.view()
check(start.rows[start.sel].id == "drive_toggle" and not Drive.needed(),"two Downs reach the Home shortcut without starting")
press(0x0D)
Menu.close(true)
tick(30)
local preview = Route.preview()
check(preview and not preview.confident and preview.complete and preview.remaining == math.huge
	and preview.mismatch == "offset" and preview.fallbackRemaining > 500 and preview.turn == nil,
	"the camera still rejects the off-road prediction")
check(Drive.engaged() and task.starts == 1 and task.allowed and task.flag and task.speed == 15,
	"F2 engages the native adapter on the same hidden, unmatched route")

local function advance(frames)
	world.speed = 14
	for _ = 1, frames do
		world.car.y += world.speed * DT
		tick()
	end
end
for _ = 1, 80 do
	world.car.x -= 0.2
	advance(1)
end
advance(60)
check(Drive.engaged() and Route.preview().confident and task.speed > 15 and task.starts == 1,
	"joining the route restores normal pace without reissuing the task")
for _, key in { "b:street_chase", "b:cinematic", "b:fly_drone", "b:chopper_chase" } do
	Presets.apply(key)
	advance(40)
end
Config.set("cam_enabled", false)
advance(90)
world.speed = 0
tick(180)
check(Drive.active() and task.starts == 1 and task.stops == 0, "camera changes, vanilla view and a queue keep one task")
Config.set("cam_enabled", true)
advance(45)
world.axes.LX = -0.6
tick()
check(not Drive.active() and task.stops == 1, "steering releases the trip on the same frame")
world.axes.LX = 0
advance(45)
check(task.starts == 1 and not Drive.active(), "releasing the stick never resumes driving")
Drive.toggle()
advance(2)
check(Drive.active() and task.starts == 2, "a new trip requires explicit engagement")
world.stunt_jump = true
tick()
check(not Drive.active() and task.stops == 2, "a stunt releases the task before the camera early return")

world.stunt_jump, world.speed = false, 0
world.car.y = 480
tick(90)
Drive.toggle()
tick(2)
world.speed = 5
for i = 1, 240 do
	world.car.y = 480 + 20 * i / 240
	tick()
end
check(Drive.active() and task.braking and not task.task and task.stops == 3,
	"the final GPS node ends navigation, but movement prevents an arrival toast")
world.speed = 0
tick(75)
check(message == "drive.arrived" and not Drive.active() and task.starts == 3 and task.stops == 3 and Route.current().ignored == "arrived",
	"after a sustained stop the trip releases once and the arrival clears")

world.routes[0] = { { 0, 500, 30 }, { 0, 900, 30 } }
tick(45)
Menu.open("navigation")
Drive.toggle()
tick(2)
world.axes.LX, world.axes.LT = 0.6, 0.03
tick()
check(Drive.active(), "menu navigation and trigger noise leave the trip alone")
world.axes.LT = 0.18
tick()
check(message == "drive.takeover" and not Drive.active() and task.stops == 4, "a light brake press overrides the menu")
check(not Menu.is_open() and world.enabled[0x6E1F639B] and not world.disabled[0x6E1F639B],
	"pedal takeover releases F2 input on the same frame")
world.axes.LT, world.axes.LX = 0, 0
Drive.toggle()
tick(2)
world.steer = 1
tick()
check(message == "drive.takeover" and task.stops == 5, "keyboard steering releases the trip")
world.steer = 0
task.task_only = true
openDrive()
press(0x0D)
tick(90)
press(0x28)
press(0x27)
check(Drive.engaged() and not task.flag and task.speed > 19 and task.starts == 6, "F2 changes the live task without a restart")
Menu.open("home")
press(0x28)
press(0x28)
local _, stop = Menu.view()
check(stop.rows[stop.sel].value == "Stop drive", "Home sees a trip started under Auto Drive")
world.keys[0x0D] = true
tick()
check(not Drive.needed() and task.clears == 6 and not task.task, "F2 Stop clears a task with no vehicle flag")
check(not Menu.is_open() and world.enabled[0x5B9FD4E2] and not world.disabled[0x5B9FD4E2],
	"F2 Stop hands the car back without an extra close key")
world.keys[0x0D] = nil
tick()
check(not world.disabled[0x5B9FD4E2] and not Drive.active(), "the next frame leaves manual control alone")
Drive.toggle()
tick(3)
local raw = natives["PAD::GET_CONTROL_UNBOUND_NORMAL"]
natives["PAD::GET_CONTROL_UNBOUND_NORMAL"] = function(pad, hash)
	return if hash == 0x5B9FD4E2 then 0.2 else raw(pad, hash)
end
tick()
natives["PAD::GET_CONTROL_UNBOUND_NORMAL"] = raw
check(message == "drive.takeover" and not task.task and task.clears == 7, "a masked accelerator still takes over")
local S = require("cinecam_menu_session")
Drive.toggle()
tick(2)
Menu.preset_command("camera","edit")
local draft = assert(S.draft)
draft.values.cam_distance += 0.25
world.axes.LT = 0.5
tick()
world.axes.LT = 0
check(not Drive.active() and not Menu.is_open() and S.draft == draft, "taking over suspends an unsaved editor")
press(0x71)
check(Menu.is_open() and S.draft == draft, "F2 returns to the same draft")
Menu.close()

local Camera = require("cinecam_camera")
local supported = Camera.vanilla_only
Camera.vanilla_only = function() return true end
openDrive()
press(0x0D)
local _, blocked = Menu.view()
check(not Drive.needed() and not Menu.is_open() and blocked.toast == "Auto Drive unavailable"
	and not world.disabled[0x6E1F639B] and task.starts == 8, "unsupported vehicle rejects Start and gives back input")
Camera.vanilla_only = supported
tick(5)
Drive.toggle()
tick(2)
unload_fn("reload")
check(not Drive.needed() and task.starts == 9 and task.stops == 9 and task.clears == 9, "a reload cancels exactly the owned task")
