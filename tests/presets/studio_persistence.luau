start_driving("auto")
local Picture = require("cinecam_picture_presets")
local store = world.storage
local setter = vise.storage.set
local reject
vise.storage.set = function(key, value)
	if key == reject then return false end
	return setter(key, value)
end

Config.set("profile_autoload", false)
Config.flush(0, true)
local old, height = Presets.active_key(), Config.get("cam_height")
reject = "cam_height"
check(not Presets.apply("b:street_chase") and Presets.active_key() == old and Config.get("cam_height") == height,
	"rejecting one applied slider keeps the previous camera")
reject = nil
assert(Presets.apply("b:street_chase"))
local picture_look = if TEST_V3 then "b:the_one" else "b:sunset"
assert(Picture.apply(picture_look))
Config.load()
Profile.startup()
check(Presets.active_key() == "b:street_chase" and not Presets.modified(), "immediate reload keeps applied camera values")
check(Picture.active_key() == picture_look and not Picture.modified(), "immediate reload keeps applied Picture values")

Config.set("cam_fov", 62)
-- V3 starts with arrows on. Force a real change before testing a partial flush.
Config.set("arrows_enabled", false)
Config.set("arrows_enabled", true)
Config.set("cam_mode", "hotkey")
reject = "cam_fov"
Config.flush(0, true)
check(store.cam_fov ~= 62 and store.arrows_enabled == true, "unrelated changes still save on a partial failure")
reject = nil
Config.flush(.6)
check(store.cam_fov == 62, "failed autosave retries after the quiet interval")
Config.load()
Profile.startup()
check(Config.get("cam_fov") == 62 and Config.get("arrows_enabled") and Config.get("cam_mode") == "hotkey",
	"explicit settings equal to old defaults survive a reload")
assert(Profile.save())
assert(Presets.apply("b:fly_drone"))
assert(Picture.apply("b:night_drive"))
local revision = Profile.revision()
reject = "picture_presets"
check(not Profile.load() and Profile.revision() == revision and Presets.active_key() == "b:fly_drone"
	and Picture.active_key() == "b:night_drive" and store.camera_preset == "b:fly_drone"
	and store.picture_preset == "b:night_drive", "failed profile load publishes neither library")
reject = nil
check(Profile.load() and Config.get("cam_fov") == 62 and Presets.active_key() == "b:street_chase"
	and Picture.active_key() == picture_look, "profile retry restores both looks and exact live values")
vise.storage.set = setter

store.saved_profile = {version = 2, values = {ui_theme = "xmas", cam_fov = 62, picture_compare = true}}
Config.set("ui_theme", "newyear")
assert(Profile.load())
check(Config.get("ui_theme") == "newyear" and Config.get("cam_fov") == Config.schema("cam_fov").default,
	"legacy profile migrates defaults without resetting the current theme")
Config.set("picture_compare", true)
Config.flush(0, true)
check(Config.snapshot().picture_compare == nil and store.picture_compare ~= true,
	"temporary Picture comparison stays out of saves")
