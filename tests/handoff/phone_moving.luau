-- Phone in a moving car: a view that hides the driver, or a phone camera, takes the screen
local Presets = require("cinecam_presets")
local Combat_ = require("cinecam_combat")
local Collision = require("cinecam_collision")
world.in_vehicle, world.skip_hud = true, true
Config.set("cam_mode", "auto")
Config.set("drunk_enabled", false)
tick(10)
if not world.cam.rendering then press(0x72) end
tick(80)
print("-- phone in a moving car: a view that hides the driver, or a phone camera, takes the screen")
;(function()
-- Phone: ordinary use keeps the chase, real phone cameras get the screen.
local Presets = require("cinecam_presets")
local Combat_ = Combat
world.in_vehicle, world.skip_hud = true, true
Config.set("cam_mode", "auto") Config.set("drunk_enabled", false)
tick(10)
if not world.cam.rendering then press(0x72) end
tick(120)
local function drive(n) for _ = 1, n do world.car.y += 25 / 60 tick() end end
world.speed = 25
drive(120)
local n = #world.render_log
for _ = 1, 3 do
	world.phone_ui, world.phone_task, world.phone = true, true, true
	drive(200)
	world.phone_ui, world.phone = false, false
	drive(30) world.phone_task = false drive(40)
end
check(#world.render_log == n and world.cam.rendering and Combat_.status() == "clear", "a text or call that leaves the driver visible keeps chase: " .. Combat_.status())
world.phone_ui, world.phone_first_person, world.phone_task = true, true, true
drive(60)
check(not world.cam.rendering, "the first-person phone view gets the screen while driving")
world.phone_ui, world.phone_first_person, world.phone_task = false, false, false
drive(60)
check(world.cam.rendering, "chase comes back after the first-person phone view")
world.phone_ui, world.cell_camera = true, true
drive(90)
check(not world.cam.rendering, "selfie camera gets the screen")
world.phone_ui, world.cell_camera = false, false
drive(150)
check(world.cam.rendering, "chase comes back after the selfie camera")
-- The game itself puts its first-person view up, without the camera-app flag.
world.phone_ui, world.phone_first_person, world.focus_takes_view, world.focus = true, true, true, false
local real = natives["CAMERA::IS_CAM_RENDERING"]
natives["CAMERA::IS_CAM_RENDERING"] = function(c) return false end
drive(60)
check(string.find(Combat_.status(), "phone", 1, true) ~= nil or not world.cam.rendering, "a first-person view the game puts up is left alone: " .. Combat_.status())
natives["CAMERA::IS_CAM_RENDERING"] = real
world.phone_ui, world.phone_first_person, world.focus_takes_view = false, false, false
drive(200)
check(world.cam.rendering, "chase comes back after it")
end)()
