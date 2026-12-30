local Actions = require("cinecam_preset_actions")
local Hud = require("cinecam_hud_presets")
Hud.load()
check(#Hud.list() == 9 and Hud.active_key() == "b:Sedan-ABS", "nine built-in HUDs")
local ok, _, id = Actions.run("hud", "new", nil, { name = "Night dash", values = Hud.factory_values("b:Street-Tuner") })
check(ok and id == "u:1" and Hud.find(id).values.kit == "Street-Tuner", "create a custom HUD")
local draft = Actions.get("hud", id)
draft.values["needle.color"] = "#E85D4C"
draft.values["rpm.needle.color"] = "#4C8DFF"
check(Actions.run("hud", "save", id, { confirmed = true, values = draft.values })
	and Hud.find(id).values["needle.color"] == "#E85D4C"
	and Hud.find(id).values["rpm.needle.color"] == "#4C8DFF", "save layer and gauge override")
local builtin = Actions.get("hud", "b:Sedan-ABS")
builtin.values["needle.color"] = "#3DDC97"
check(Actions.run("hud", "save", "b:Sedan-ABS", { confirmed = true, values = builtin.values })
	and Hud.find("b:Sedan-ABS").values["needle.color"] == "#3DDC97", "save a built-in HUD override")
check(Actions.run("hud", "restore", "b:Sedan-ABS", { confirmed = true })
	and Hud.find("b:Sedan-ABS").values["needle.color"] == Hud.factory("Sedan-ABS")["needle.color"]
	and Hud.builtin_overrides()["b:Sedan-ABS"] == nil
	and vise.storage.get("kit") == nil, "restore returns the built-in HUD without writing look keys")
check(Actions.run("hud", "rename", id, { name = "Blue dash" }) and Hud.find(id).name == "Blue dash", "rename")
check(Actions.run("hud", "assign", id, { class = "vehicle.sports" }) and Hud.resolve("vehicle.sports").key == id, "assign to a class")
check(Actions.run("hud", "apply", id, { class = "vehicle.sedan", confirmed = true })
	and Hud.active_key() == id and Hud.resolve("vehicle.sedan").key == id
	and vise.storage.get("kit") == nil, "apply assigns the HUD without writing look keys")
check(Actions.run("hud", "clear", id, { class = "vehicle.sports" }) and Hud.resolve("vehicle.sports").key == "b:Street-Tuner", "clear restores the class default")
Config.set("hud_override_preset", "b:Formula-Carbon")
Config.set("hud_override_enabled", true)
check(Hud.resolve("vehicle.sedan").key == "b:Formula-Carbon" and Hud.resolve("vehicle.sports").key == "b:Formula-Carbon",
	"HUD override applies to every car")
check(Hud.resolve("vehicle.motorcycle").key == "b:Bike-OLED" and Hud.resolve("vehicle.scooter").key == "b:Scooter-LCD"
	and Hud.resolve("vehicle.boat").key == "b:Marine" and Hud.resolve("vehicle.aircraft").key == "b:Aviation"
	and Hud.resolve("vehicle.quad").key == "b:Bike-Analog",
	"boats, planes, bikes and scooters keep their class HUD")
Config.set("hud_override_enabled", false)
check(Hud.resolve("vehicle.sedan").key == id, "turning the override off restores the class HUD")
Config.reset("hud_override_enabled")
Config.reset("hud_override_preset")
check(Actions.run("hud", "assign", id, { class = "vehicle.boat" }), "assign a car HUD to a boat")
local setter = vise.storage.set
vise.storage.set = function(k, v)
	if k == "hud_presets" then return false end
	return setter(k, v)
end
check(not Actions.run("hud", "rename", id, { name = "Lost" }) and Hud.find(id).name == "Blue dash", "failed write rolls back")
vise.storage.set = setter
check(not Actions.run("hud", "delete", id, {}), "delete needs confirmation")
check(Actions.run("hud", "delete", id, { confirmed = true }) and Hud.find(id) == nil
	and Hud.class_key("vehicle.boat") == nil, "delete clears class assignments")
-- Damaged saves fall back instead of dropping the library.
vise.storage.set("hud_presets", { { id = 2, name = "Broken", values = { kit = "nope", ["needle.opacity"] = 4 } } })
Hud.load()
check(Hud.find("u:2") and Hud.find("u:2").values.kit == "Sedan-ABS", "damaged HUD falls back to a usable kit")
-- An older profile without HUD fields still loads.
local Profile = require("cinecam_profile")
check(Profile.save(), "save a profile that includes HUD fields")
local older = vise.storage.get("saved_profile")
check(type(older) == "table", "saved profile is readable")
older.hud_presets, older.hud_builtin_overrides, older.hud_class_presets, older.hud_preset = nil, nil, nil, nil
vise.storage.set("saved_profile", older)
check(Profile.load(), "an older profile without HUD fields still loads")
check(Hud.factory_values("b:Marine")["speed.size"] > 0, "built-in values stay available")
for i = 1, 10 do
	if Hud.slots_full() then break end
	assert(Actions.run("hud", "new", nil, { name = "Slot " .. i, values = Hud.factory_values("b:Sedan-ABS") }))
end
check(Hud.slots_full() and not Actions.run("hud", "new", nil, { name = "Overflow", values = Hud.factory_values("b:Sedan-ABS") }), "ten custom HUDs")
check(Hud.compatible("Sedan-ABS", "Walnut-Classic", "face"), "round kits share housings")
check(not Hud.compatible("Bike-OLED", "Sedan-ABS", "face"), "screen housings stay inside their kit")
check(Hud.compatible("Bike-OLED", "Sedan-ABS", "digits"), "digits work across shapes")
print("hud presets ok")
