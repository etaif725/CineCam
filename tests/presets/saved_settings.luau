-- Saved settings
start_driving()

local Profile = require("cinecam_profile")
check(Profile.status() == "Nothing saved yet", "nothing saved to begin with")
Presets.apply("b:street_chase")
Config.set("cam_fov", 72) -- a tweak on top of the preset
Config.set("nos_palette", "ice")
Config.set("corner_strength", 0)
Config.set("drive_profile", "mad_max")
Config.set("drive_arrival", false)
Config.set("brake_fov", true)
local ok_save = Profile.save()
check(ok_save and type(world.storage["saved_profile"]) == "table", "Save settings stores a snapshot")
local held_os = os
os = nil
local ok_no_clock = Profile.save()
os = held_os
check(ok_no_clock and type(world.storage["saved_profile"]) == "table", "Save settings still works when the clock library is missing")
-- Then the player keeps playing with things (autosaved as always).
Presets.apply("b:fly_drone")
Config.set("nos_palette", "street")
Config.reset("drive_profile")
Config.reset("drive_arrival")
Config.reset("brake_fov")
Config.flush(0, true)
-- A fresh start.
Config.load()
check(Profile.startup() == true, "a fresh start loads the saved settings")
check(Config.get("corner_strength") == 0 and Config.get("brake_fov") and Config.get("drive_profile") == "mad_max"
	and not Config.get("drive_arrival"), "a saved profile restores corner opt-out, braking and drive preferences")
check(Presets.active_key() == "b:street_chase" and Config.get("cam_fov") == 72 and Config.get("nos_palette") == "ice",
	string.format("and comes up exactly as saved, tweaks included (%s, FOV %d, %s)", tostring(Presets.active_key()), Config.get("cam_fov"), Config.get("nos_palette")))
Config.set("profile_autoload", false)
Presets.apply("b:fly_drone")
Config.flush(0, true)
Config.load()
check(Profile.startup() == false and Presets.active_key() == "b:fly_drone", "with Load on start off, CineCam starts where it left off")
check(Profile.load() and Config.get("cam_fov") == 72, "Load saved settings now brings them back")
world.storage["saved_profile"] = { values = { cam_fov = "wide", cam_distance = 999, nonsense = 1 } }
Profile.load()
check(Config.get("cam_distance") == 20 and Config.get("cam_fov") == 72, "a damaged save loads what it can and skips the rest")
check(Profile.clear() and not Profile.exists() and Profile.status() == "Nothing saved yet", "Delete saved settings forgets them")
-- Saves from before this update hold the old defaults: those move to the new ones.
Config.flush(0, true)
world.storage["nos_fov"], world.storage["drunk_intensity"], world.storage["drunk_speed"] = 14, 1.0, 1.3
Config.load()
local punch = if TEST_V3 then 2 else 3
check(Config.get("nos_fov") == punch and Config.get("drunk_intensity") == (if TEST_V3 then 0.6 else 0.5),
	string.format("an old default in the settings file moves to the new one (FOV punch %d, drunk %.1fx)", Config.get("nos_fov"), Config.get("drunk_intensity")))
check(Config.get("drunk_speed") == 1.3, "a value the player chose is kept")
Config.set("nos_fov", 8)
Config.apply_snapshot({ nos_fov = 14, drunk_speed = if TEST_V3 then 0.5 else 1.0 })
check(Config.get("nos_fov") == punch and Config.get("drunk_speed") == (if TEST_V3 then 1.0 else 0.5),
	"old defaults in saved settings move to the new ones too")
Config.reset("nos_fov")
Config.reset("drunk_intensity")
Config.reset("drunk_speed")
Config.flush(0, true)
Config.reset("profile_autoload")
Config.reset("nos_palette")
Presets.reset_to_default()
tick(120)
