-- A pre-Studio storage image. Do not populate it through the new save commands.
start_driving()
local Picture = require("cinecam_picture_presets")
local store = world.storage
store.camera_presets, store.picture_presets = {}, {}
for i = 1, 10 do
	store.camera_presets[i] = { id = i, name = "Ride " .. i, values = table.clone(Presets.find("b:street_chase").values) }
	store.picture_presets[i] = { id = i, name = "Look " .. i, values = table.clone(Picture.list()[2].values) }
end
store.camera_preset, store.picture_preset = "b:street_chase", "u:10"
store.cam_height = 2.37
store.camera_builtin_overrides = { ["b:street_chase"] = { values = table.clone(store.camera_presets[1].values) } }
store.camera_class_presets = { ["vehicle.sedan"] = "u:9" }
store.override_enabled, store.override_preset = true, "u:7"
for old, expected in { vicecam = "cinecam", cinecam = "cinecam", xmas = "xmas", newyear = "newyear" } do
	store.ui_theme = old
	Config.load()
	Presets.load()
	Picture.load()
	check(Config.get("ui_theme") == expected, "preserves theme " .. old)
	check(Presets.slots_full() and Picture.slots_full(), "both full libraries survive")
	check(Presets.override_key() == "u:7" and Presets.class_key("vehicle.sedan") == "u:9", "forced and class references survive")
	check(Picture.active_key() == "u:10" and Presets.active_key() == "b:street_chase", "separate active IDs")
	check(Presets.modified() and Config.get("cam_height") == 2.37 and Presets.builtin_overrides()["b:street_chase"] ~= nil,
		"live change and saved override survive hot reload separately")
end
