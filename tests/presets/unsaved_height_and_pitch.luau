-- Unsaved look height and pitch
start_driving()

local saved_ok = Presets.save_new("Height seed")
check(saved_ok, "saved a custom look for the unsaved Height check")
Config.set("cam_height", 9 / 3.28084)
Config.set("cam_pitch", -11)
tick(80)
Presets.delete_active()
tick(40)
check(Presets.label() == "Unsaved look", "deleting the custom look leaves an unsaved camera: " .. Presets.label())
local unsaved_up0 = world.cam.z - world.car.z
local unsaved_pitch0 = world.cam.pitch
Config.set("cam_height", 14 / 3.28084)
tick(90)
local unsaved_up1 = world.cam.z - world.car.z
local unsaved_pitch1 = world.cam.pitch
check(unsaved_up1 > unsaved_up0 + 0.45, string.format("unsaved Height slider raises the camera (%.2f -> %.2f m)", unsaved_up0, unsaved_up1))
check(math.abs(unsaved_pitch1 - unsaved_pitch0) < 1.5, string.format("unsaved Height slider keeps the lens pitch (%.1f -> %.1f deg)", unsaved_pitch0, unsaved_pitch1))
Config.set("cam_pitch", -3)
tick(90)
local unsaved_up2 = world.cam.z - world.car.z
local unsaved_pitch2 = world.cam.pitch
check(unsaved_pitch2 > unsaved_pitch0 + 4, string.format("unsaved Pitch slider tilts the lens (%.1f -> %.1f deg)", unsaved_pitch0, unsaved_pitch2))
check(math.abs(unsaved_up2 - unsaved_up1) < 0.35, string.format("unsaved Pitch slider leaves camera height alone (%.2f -> %.2f m)", unsaved_up1, unsaved_up2))
Presets.apply("b:cinematic")
tick(40)
