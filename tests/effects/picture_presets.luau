-- Picture presets
start_driving()

local PicturePresets = require("cinecam_picture_presets")

local default = "b:original"
local label = "Original"
check(PicturePresets.active_key() == default and PicturePresets.label() == label
	and Config.get("picture_enabled") == false, "picture starts on " .. label)

Menu.open("picture")
tick(2)
check(draws.strings["Preset"] == true and draws.strings[label] == true, "Picture page shows the preset row")
press(0x28)
press(0x4D)
check(draws.strings["Save as new picture"] == true, "Manage opens the Picture library")
press(0x08)

check(PicturePresets.apply("b:vanilla_enhanced") and Config.get("picture_enabled") == true
	and Config.get("picture_temp") == (if TEST_V3 then 5500 else 6500)
	and math.abs(Config.get("picture_sat") - (if TEST_V3 then 1.25 else 1.10)) < 0.001
	and Config.get("picture_exposure") == (if TEST_V3 then -0.3 else -1.5)
	and math.abs(Config.get("picture_contrast") - 1.10) < 0.001
	and Config.get("picture_filmmaker") == false,
	"Vanilla Enhanced loads this build's preset values")
check(PicturePresets.label() == "Vanilla Enhanced" and not PicturePresets.modified(),
	"the Vanilla Enhanced preset is unmodified after load")

local edit_key = if TEST_V3 then "b:night_drive" else "b:sunset"
local edit_label = if TEST_V3 then "Night drive" else "Sunset"
local edit_temp = if TEST_V3 then 7800 else 3600
local edit_sat = if TEST_V3 then 1.05 else 1.18
local edit_exposure = if TEST_V3 then 0.8 else -0.4

if TEST_V3 then
	local names = {}
	for _, preset in PicturePresets.list() do names[preset.name] = true end
	check(not names["Filmmaker Mode"] and not names["Sunset"] and not names["High Beam"],
		"removed picture presets stay unavailable")
else
	check(PicturePresets.apply("b:filmmaker") and Config.get("picture_enabled") == true
		and Config.get("picture_temp") == 6500 and Config.get("picture_sat") == 1
		and Config.get("picture_exposure") == 0 and Config.get("picture_contrast") == 1
		and Config.get("picture_filmmaker") == true,
		"Filmmaker Mode loads the D65 reference look")
	check(PicturePresets.label() == "Filmmaker Mode" and not PicturePresets.modified(),
		"the Filmmaker Mode preset is unmodified after load")
end

check(PicturePresets.apply(edit_key) and Config.get("picture_enabled") == true
	and Config.get("picture_temp") == edit_temp and math.abs(Config.get("picture_sat") - edit_sat) < 0.001
	and Config.get("picture_exposure") == edit_exposure,
	edit_label .. " loads the look from Lua")
check(PicturePresets.label() == edit_label and not PicturePresets.modified(),
	"the " .. edit_label .. " preset is unmodified after load")

Config.set("picture_exposure", 0.2)
check(PicturePresets.modified() and PicturePresets.label() == edit_label .. " (modified)",
	"(modified) means the live sliders differ from the named preset: " .. PicturePresets.label())
check(Config.get("picture_exposure") == 0.2, "the live exposure still changes before the preset is saved")

local saved_ok = PicturePresets.save_active()
check(saved_ok and not PicturePresets.modified() and PicturePresets.label() == edit_label,
	"Save writes the live sliders into the named preset")
check(world.storage.picture_builtin_overrides[edit_key].values.picture_exposure == 0.2,
	"a built-in picture edit is stored as an override")

PicturePresets.restore_factory()
check(Config.get("picture_exposure") == edit_exposure and Config.get("picture_temp") == edit_temp
	and not PicturePresets.modified(), "Restore factory puts " .. edit_label .. " back to its Lua values")

Config.set("picture_sat", 1.15)
local new_ok = PicturePresets.save_new("Custom look")
check(new_ok and PicturePresets.label() == "Custom look" and world.storage.picture_preset == "u:1",
	"Save as new keeps a custom picture preset")
Config.set("picture_contrast", 1.3)
check(PicturePresets.label() == "Custom look (modified)", "a custom picture preset can also show (modified)")
PicturePresets.save_active()
check(not PicturePresets.modified() and world.storage.picture_presets[1].values.picture_contrast == 1.3,
	"saving a custom picture preset stores the live sliders")

PicturePresets.apply("b:night_drive")
check(Config.get("picture_enabled") == true and Config.get("picture_temp") == 7800
	and Config.get("picture_exposure") == 0.8, "Night drive loads the night look from Lua")

PicturePresets.reset_original()
check(PicturePresets.active_key() == default and Config.get("picture_enabled") == false
	and Config.get("picture_sat") == 1
	and Config.get("picture_contrast") == 1
	and Config.get("picture_filmmaker") == false,
	"Reset picture returns to " .. label)

PicturePresets.apply("u:1")
PicturePresets.delete_active()
check(PicturePresets.active_key() == default and #PicturePresets.list() == (if TEST_V3 then 8 else 5),
	"deleting a custom picture preset returns to " .. label)

world.storage.picture_preset = "b:amber_day"
world.storage.picture_builtin_overrides = {
	["b:amber_day"] = { values = { picture_enabled = true, picture_temp = 3600, picture_sat = 1.18, picture_exposure = 0.2, picture_contrast = 1.08 } },
}
PicturePresets.load()
if TEST_V3 then
	check(PicturePresets.active_key() == "b:vanilla_enhanced", "an old day-look save falls back after Sunset was removed")
	assert(PicturePresets.apply("b:quarter_mile"))
	assert(PicturePresets.apply("b:vanilla_enhanced"))
	check(Config.get("picture_exposure") == -0.3 and PicturePresets.label() == "Vanilla Enhanced",
		"the old day-look override does not rewrite Vanilla Enhanced")
else
	check(PicturePresets.active_key() == "b:sunset", "an old day-look save opens as Sunset")
	local migrated = PicturePresets.active_key()
	assert(PicturePresets.apply(migrated))
	check(Config.get("picture_exposure") == 0.2 and PicturePresets.label() == "Sunset",
		"the old day-look override stays with Sunset")
end

if TEST_V3 then
	check(Config.get("picture_tint") == 0 and Config.get("picture_shadows") == 0
		and Config.get("picture_highlights") == 0 and Config.get("picture_hdr") == 0,
		"old overrides do not inherit the previous grade")
	for key, name in {
		the_one = "The One", saturday_hue = "Saturday Hue",
		quarter_mile = "Quarter Mile", cape_hour = "Cape Hour", neon_after_dark = "Neon After Dark",
	} do
		assert(PicturePresets.apply("b:" .. key))
		check(PicturePresets.label() == name and not PicturePresets.modified() and Config.get("picture_enabled"),
			"complete built-in: " .. name)
	end
	assert(PicturePresets.apply("b:the_one"))
	check(Config.get("picture_temp") == 6500 and Config.get("picture_tint") == -1
		and Config.get("picture_sat") == 0.80 and Config.get("picture_hdr") == 0
		and Config.get("picture_shadows") == 0 and Config.get("picture_highlights") == 0,
		"The One uses the 1999 Matrix green grade")
	Config.set("picture_temp", 7400)
	Config.set("picture_sat", 0.65)
	Config.set("picture_exposure", -0.5)
	Config.set("picture_contrast", 1.55)
	Config.set("picture_tint", -0.8)
	Config.set("picture_shadows", -0.65)
	Config.set("picture_highlights", -0.20)
	world.storage.picture_preset = "b:the_one"
	PicturePresets.load()
	check(Config.get("picture_temp") == 6500 and Config.get("picture_tint") == -1
		and Config.get("picture_sat") == 0.80 and not PicturePresets.modified(),
		"the old cold The One look upgrades to the green grade")
	assert(PicturePresets.apply("b:quarter_mile"))
	Config.set("picture_tint", 0.35)
	check(PicturePresets.modified(), "tint participates in modified state")
	assert(PicturePresets.save_new("Custom split"))
	assert(PicturePresets.apply("b:original"))
	PicturePresets.load()
	assert(PicturePresets.apply("u:1"))
	check(Config.get("picture_tint") == 0.35 and Config.get("picture_shadows") == -0.95
		and Config.get("picture_highlights") == 0.90 and Config.get("picture_hdr") == 0.25,
		"custom split and HDR settings survive reload")
	assert(Profile.save())
	for _, key in {"picture_tint", "picture_shadows", "picture_highlights", "picture_hdr"} do
		world.storage.saved_profile.values[key] = nil
		world.storage.saved_profile.picture_presets[1].values[key] = nil
	end
	assert(Profile.load())
	check(Config.get("picture_shadows") == 0 and Config.get("picture_hdr") == 0 and not PicturePresets.modified(),
		"legacy user presets and loaded profiles both use neutral new channels")
	for i = 2, 10 do assert(PicturePresets.save_new("Slot " .. i)) end
	check(PicturePresets.slots_full() and not PicturePresets.save_new("Overflow"), "ten custom slots remain available")
end
