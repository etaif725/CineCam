-- Camera presets
start_driving()

local Presets = require("cinecam_presets")
world.storage.camera_preset = "b:retired"
world.storage.camera_class_presets = { ["vehicle.sedan"] = "b:retired" }
world.storage.camera_builtin_overrides = { ["b:retired"] = { values = { cam_distance = 18 } } }
Presets.startup()
local fallback = if TEST_V3 then "b:vanilla_close" else "b:cinematic"
local fallbackName = if TEST_V3 then "Vanilla close" else "Cinematic chase"
check(Presets.active_key() == fallback and Presets.class_key("vehicle.sedan") == nil
	and Presets.builtin_overrides()["b:retired"] == nil, "retired built-ins fall back without carrying over overrides")
Presets.reset_to_default()
local builtins = #Presets.list()
check(builtins == 12, "twelve built-in presets")
check(Presets.find("b:movie_edit") == nil and Presets.find("b:low_tight") == nil, "Movie edit and Low and tight are gone from the list")
check(Presets.label() == fallbackName, "the defaults are the " .. fallbackName .. " preset: " .. Presets.label())
-- Saves from before the rename.
world.storage.camera_preset = "b:movie_edit"
world.storage.camera_class_presets = { ["vehicle.sedan"] = "b:movie_edit", ["vehicle.suv"] = "b:low_tight" }
world.storage.camera_builtin_overrides = {
	["b:cinematic"] = { values = { cam_distance = 9 } },
	["b:movie_edit"] = { values = { cam_distance = 11 } },
	["b:low_tight"] = { values = { cam_distance = 5 } },
}
Config.set("override_preset", "b:movie_edit")
Config.set("override_enabled", true)
Presets.startup()
check(Presets.active_key() == "b:cinematic" and Presets.class_key("vehicle.sedan") == "b:cinematic"
	and Presets.override_key() == "b:cinematic", "old Movie edit picks and override open Cinematic chase")
check(Config.get("cam_distance") == 11, "saved Movie edit tweaks carry over")
check(Presets.class_key("vehicle.suv") == nil and Presets.builtin_overrides()["b:low_tight"] == nil,
	"an old Low and tight pick falls back to the global preset")
Config.set("override_preset", "b:low_tight")
Presets.startup()
check(Config.get("override_enabled") == false and Config.get("override_preset") == "", "an override on Low and tight turns off")
Presets.load_class_map({ ["vehicle.sedan"] = "b:movie_edit" })
Presets.set_active("b:movie_edit")
check(Presets.class_key("vehicle.sedan") == "b:cinematic" and Presets.active_key() == "b:cinematic",
	"a saved settings snapshot follows the rename too")
Presets.clear_classes()
Presets.restore_factory()
Presets.reset_to_default()
Presets.cycle(1)
if TEST_V3 then
	check(Presets.label() == "Vanilla normal" and Config.get("cam_fov") == 58 and Config.format("cam_height") == "7.5 ft" and Config.get("cam_pitch") == -10, string.format("cycling loads the next built-in: %s (%s)", Presets.label(), Config.format("cam_height")))
else
	check(Presets.label() == "Flying drone" and Config.get("cam_fov") == 64 and Config.format("cam_height") == "8.2 ft" and Config.get("cam_pitch") == -12, string.format("cycling loads the next built-in: %s (%s)", Presets.label(), Config.format("cam_height")))
end
Presets.apply("b:street_chase")
tick(90)
local d_before = cam_distance()
Presets.apply("b:fly_drone")
tick(1)
local d_one = cam_distance()
tick(120)
local d_after = cam_distance()
check(d_one > d_before and d_after > d_before + 2.0 and d_one < d_after,
	string.format("switching presets glides (%.1f m -> %.1f m after one frame -> %.1f m)", d_before, d_one, d_after))
Config.step("cam_distance", 1)
check(string.find(Presets.label(), "(modified)", 1, true) ~= nil, "a tweak marks the preset modified: " .. Presets.label())
local ok_ro = Presets.save_active()
check(ok_ro, "built-in presets can be saved in place")
Presets.restore_factory()
Config.set("corner_strength", 0.3)
local ok_new, msg_new = Presets.save_new()
check(ok_new and Presets.label() == "Custom 1", "save as new: " .. msg_new)
check(world.storage["camera_preset"] == "u:1" and #world.storage["camera_presets"] == 1, "preset and active choice saved to storage")
local saved_distance = Config.get("cam_distance")
Config.set("cam_distance", 5)
Config.set("corner_strength", 1)
Config.set("drive_profile", "hurry")
Config.set("drive_arrival", false)
Config.set("brake_fov", true)
Presets.startup()
check(Config.get("cam_distance") == saved_distance, "on start the last saved preset is applied over unsaved changes")
check(Config.get("corner_strength") == 0.3 and not Presets.modified(), "a custom preset restores corner strength")
check(Config.get("drive_profile") == "hurry" and not Config.get("drive_arrival") and Config.get("brake_fov"),
	"a custom preset leaves drive and braking preferences alone")
Config.set("cam_fov", 80)
local ok_ow = Presets.save_active()
check(ok_ow and world.storage["camera_presets"][1].values.cam_fov == 80 and Presets.label() == "Custom 1", "save overwrites the custom preset")
Presets.save_new()
check(Presets.label() == "Custom 2" and #Presets.list() == builtins + 2, "a second custom preset joins the list")
Presets.cycle(1)
check(Presets.label() == "Coil V15", "cycling wraps from the last custom preset to Coil V15")
Presets.apply("u:2")
local ok_del = Presets.delete_active()
check(ok_del and #Presets.list() == builtins + 1 and #world.storage["camera_presets"] == 1, "delete removes the custom preset")
world.menu_cmd = '{"session":"s1","seq":4,"menu_id":"cinecam.camera","item_id":"preset.next","type":"action"}'
tick(30)
check(string.find(world.menu_json, "Preset: " .. Presets.label(), 1, true) ~= nil, "VISE Menu preset row cycles and shows " .. Presets.label())
world.storage["camera_presets"] = { { id = 1, name = "Mine", values = { cam_distance = 999 } }, { id = "x" }, "junk" }
Presets.load()
local mine = Presets.find("u:1")
check(#Presets.list() == builtins + 1 and mine.name == "Mine" and mine.values.cam_distance == 20, "bad saved presets are cleaned or dropped")
check(mine.values.corner_strength == 0.65, "older presets get the default corner strength")
Presets.apply("b:rider_close")
check(Presets.label() == "Rider close" and Config.format("cam_distance") == "9 ft" and Config.format("cam_height") == "4 ft" and Config.format("cam_side") == "L 0.2 ft"
	and Config.get("cam_fov") == 45 and Config.get("cam_pitch") == -10 and Config.get("cam_smoothing") == 8.0,
	string.format("Rider close loads the low shoulder look (%s, %s, %s, %d deg)", Config.format("cam_distance"), Config.format("cam_height"), Config.format("cam_side"), Config.get("cam_fov")))
Presets.apply("b:rider_far")
check(Presets.label() == "Rider far" and Config.format("cam_distance") == "18 ft" and Config.format("cam_height") == "4.5 ft" and Config.get("cam_side") == 0
	and Config.get("cam_fov") == 55 and Config.get("cam_pitch") == 0 and Config.get("cam_smoothing") == 8.0,
	string.format("Rider far loads the low level look (%s, %s, %d deg)", Config.format("cam_distance"), Config.format("cam_height"), Config.get("cam_fov")))
Presets.apply("b:scooter")
check(Presets.label() == "Scooter" and Config.format("cam_distance") == "7 ft" and Config.format("cam_height") == "5 ft" and Config.get("cam_fov") == 62,
	string.format("Scooter loads the electric scooter look (%s, %s)", Config.format("cam_distance"), Config.format("cam_height")))
Presets.apply("b:vanilla_close")
check(Presets.label() == "Vanilla close" and Config.format("cam_distance") == "17 ft" and Config.format("cam_height") == "6 ft"
	and Config.format("cam_side") == "0 ft" and Config.get("cam_pitch") == -12 and Config.get("cam_fov") == 50
	and Config.get("cam_smoothing") == 6.0,
	string.format("Vanilla close loads the factory close look (%s, %s, %s, %d deg, FOV %d, follow %.1f)",
		Config.format("cam_distance"), Config.format("cam_height"), Config.format("cam_side"),
		Config.get("cam_pitch"), Config.get("cam_fov"), Config.get("cam_smoothing")))
Presets.apply("b:vanilla_normal")
check(Presets.label() == "Vanilla normal" and Config.format("cam_distance") == "19 ft" and Config.format("cam_height") == "7.5 ft"
	and Config.format("cam_side") == "0 ft" and Config.get("cam_pitch") == -10 and Config.get("cam_fov") == 58
	and Config.get("cam_smoothing") == 6.0,
	string.format("Vanilla normal loads the factory normal look (%s, %s, %s, %d deg, FOV %d, follow %.1f)",
		Config.format("cam_distance"), Config.format("cam_height"), Config.format("cam_side"),
		Config.get("cam_pitch"), Config.get("cam_fov"), Config.get("cam_smoothing")))
Presets.apply("b:vanilla_far")
check(Presets.label() == "Vanilla far" and Config.format("cam_distance") == "22 ft" and Config.format("cam_height") == "8.5 ft"
	and Config.format("cam_side") == "0 ft" and Config.get("cam_pitch") == -13 and Config.get("cam_fov") == 64
	and Config.get("cam_smoothing") == 6.0,
	string.format("Vanilla far loads the factory far look (%s, %s, %s, %d deg, FOV %d, follow %.1f)",
		Config.format("cam_distance"), Config.format("cam_height"), Config.format("cam_side"),
		Config.get("cam_pitch"), Config.get("cam_fov"), Config.get("cam_smoothing")))
Presets.reset_to_default()
check(Presets.label() == fallbackName and world.storage["camera_preset"] == fallback, "reset loads " .. fallbackName)
Config.set("cam_height", 40)
check(Config.format("cam_height") == "30 ft", "height is capped at 30 ft: " .. Config.format("cam_height"))
Config.set("cam_height", 0.2)
check(Config.get("cam_height") == 0.40, "bike heights can sit down at the bars")
Config.set("cam_pitch", 12)
check(Config.get("cam_pitch") == 12, "pitch can look up from a low shot")
Config.set("cam_side", 0.6)
check(math.abs(Config.get("cam_side") - 0.6) < 0.01, "side offset stores a right-hand shift")
Config.set("cam_side", 0)
-- Height and Side step half a foot.
Config.set("cam_height", 3 / 3.28084)
Config.step("cam_height", 1)
check(Config.format("cam_height") == "3.5 ft", "Height steps 0.5 ft: " .. Config.format("cam_height"))
Config.step("cam_height", -1)
Config.step("cam_height", -1)
check(Config.format("cam_height") == "2.5 ft", "and back down the same way: " .. Config.format("cam_height"))
Config.set("cam_height", 3.77 / 3.28084)
Config.step("cam_height", 1)
check(Config.format("cam_height") == "4.5 ft", "an off-grid Height snaps to the half-foot grid: " .. Config.format("cam_height"))
Config.step("cam_side", 1)
check(Config.format("cam_side") == "R 0.5 ft", "Side steps 0.5 ft: " .. Config.format("cam_side"))
Config.step("cam_side", -1)
Config.step("cam_side", -1)
check(Config.format("cam_side") == "L 0.5 ft", "and goes left the same way: " .. Config.format("cam_side"))
Config.set("units", "metric")
Config.set("cam_height", 1.2)
Config.step("cam_height", 1)
check(Config.format("cam_height") == "1.35 m", "metric Height steps 0.15 m: " .. Config.format("cam_height"))
Config.reset("units")
Config.set("cam_side", 0)
Config.set("cam_pitch", -6)
for _, p in Presets.list() do
	if p.key == "b:chopper_chase" then
		check(math.abs(p.values.cam_height - 100 / 3.28084) < 0.02, "built-in Chopper chase sits at 100 ft")
	else
		check(p.values.cam_height <= 30 / 3.28084 + 1e-6, "built-in " .. p.name .. " stays under 30 ft")
	end
end
Presets.reset_to_default()
tick(60)
