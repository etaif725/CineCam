-- 2.0 bodies, global presets, themes and binds
start_driving()

local Scenarios = require("cinecam_scenarios")
local Vehicles = require("cinecam_vehicles")
world.storage["menu_key"] = { kind = "key", code = 0x21 }
world.storage["cam_key"] = { kind = "key", code = 0x22 }
Config.load()
check(Config.get("menu_key").code == 0x71 and Config.get("cam_key").code == 0x72, "old Page Up / Page Down defaults migrate to F2 / F3")
world.storage["menu_key"] = { kind = "key", code = 0x78 }
Config.load()
check(Config.get("menu_key").code == 0x78, "a rebound menu key stays rebound")
Config.reset("menu_key")
Config.reset("cam_key")
Config.set("drunk_enabled", false)

world.vclass, world.vtype, world.vlabel, world.vmodel = 1, "car", "PREMIER", "stanier"
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "SEDAN_HANDLE_001"
tick(10)
check(Scenarios.current() == "vehicle.sedan", "a sedan uses the Sedan body")
check(Scenarios.label("vehicle.sedan") == "Sedan", "the old Car slot is named Sedan")
world.vclass, world.vtype, world.vmodel = 0, "car", "aphid"
world.veh_handle = "COMPACT_HANDLE_1"
tick(10)
check(Scenarios.current() == "vehicle.compact", "a compact uses the Compact body")
world.vclass, world.vtype, world.vmodel = 0, "car", "akane"
world.veh_handle = "AKANE_HANDLE_001"
tick(10)
check(Scenarios.current() == "vehicle.sports", "akane stays Sports even when the game reports Compact")
world.vclass, world.vtype, world.vmodel = 6, "car", "buffalo"
world.veh_handle = "BUFFALO_HANDLE01"
tick(10)
check(Scenarios.current() == "vehicle.muscle", "buffalo stays Muscle even when the game reports Sport")
world.vclass, world.vtype, world.vmodel = 29, "car", "dubsta"
world.bbox = { -1.15, -2.7, -0.55, 1.15, 2.6, 1.95 }
world.veh_handle = "DUBSTA_HANDLE_01"
tick(10)
check(Scenarios.current() == "vehicle.suv", "dubsta stays SUV even when the game reports Pickup")
world.vclass, world.vtype, world.vmodel = 1, "boat", "tao"
world.veh_handle = "TAO_HANDLE_00001"
tick(10)
check(Scenarios.current() == "vehicle.boat", "tao is framed as a boat")
world.vclass, world.vtype, world.vmodel = 15, "heli", "dzy80"
world.veh_handle = "DZY80_HANDLE_001"
tick(10)
check(Scenarios.current() == "vehicle.aircraft", "dzy80 is framed as aircraft")
world.vclass, world.vtype, world.vmodel = 8, "car", "ragno"
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "RAGNO_HANDLE_001"
tick(10)
check(Scenarios.current() == "vehicle.super", "ragno stays Super when the model type is a car")
world.vclass, world.vtype, world.vmodel = 8, "bike", "sanchez"
world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
world.veh_handle = "DIRT_HANDLE_0001"
tick(10)
check(Scenarios.current() == "vehicle.offroad_motorcycle", "sanchez uses Off-road motorcycle from the catalog")

Presets.apply("b:cinematic")
local hold_distance = Config.get("cam_distance")
local hold_height = Config.get("cam_height")
local hold_pitch = Config.get("cam_pitch")
local hold_fov = Config.get("cam_fov")
world.vclass, world.vtype, world.vmodel = 2, "car", "baller2"
world.bbox = { -1.15, -2.7, -0.55, 1.15, 2.6, 1.95 }
world.veh_handle = "SUV_HANDLE_00001"
tick(10)
check(Scenarios.current() == "vehicle.suv", "an SUV uses the SUV body")
check(math.abs(Config.get("cam_distance") - hold_distance) < 0.01 and math.abs(Config.get("cam_height") - hold_height) < 0.01, "entering an SUV keeps the Cinematic chase look")
check(Presets.label() == "Cinematic chase", "and the active preset stays Cinematic chase")
world.vclass, world.vtype, world.vmodel = 8, "bike", "bati"
world.vmodel = "carbonrs"
world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
world.veh_handle = "BIKE_HANDLE_0001"
tick(10)
check(Scenarios.current() == "vehicle.motorcycle", "a street bike uses the Motorcycle body")
Presets.clear_class("vehicle.motorcycle")
tick(10)
check(Presets.active_key() == "b:rider_far", "a street bike comes up on Rider far")
Presets.apply("b:cinematic")
tick(10)
check(math.abs(Config.get("cam_height") - hold_height) < 0.01 and math.abs(Config.get("cam_fov") - hold_fov) < 0.01, "a bike keeps the chosen preset values")
check(math.abs(Config.get("cam_pitch") - hold_pitch) < 0.01, "and the chosen pitch")

world.storage["camera_scenarios"] = {
	["vehicle.car"] = { preset = "b:street_chase", values = { cam_distance = 4.5, cam_height = 1.5, cam_pitch = -4, cam_fov = 75 } },
	["vehicle.suv"] = { preset = "b:coil_v15", values = { cam_distance = 9.0, cam_height = 2.8 } },
}
Scenarios.load()
world.vclass, world.vtype, world.vmodel = 2, "car", "baller2"
world.veh_handle = "SUV_HANDLE_00002"
tick(10)
check(Presets.label() == "Cinematic chase" and math.abs(Config.get("cam_distance") - hold_distance) < 0.01, "old category saves do not swap the live preset")

world.storage["saved_profile"] = {
	version = 1,
	preset = "b:street_chase",
	values = { cam_distance = 4.0, cam_height = 6 / 3.28084, cam_pitch = -13, cam_fov = 80, cam_smoothing = 4.0, cam_reverse_flip = true, cam_look = true, fx_strength = 1.0, drift_freedom = 0.6 },
}
Profile.load()
check(math.abs(Config.get("cam_distance") - 4.0) < 0.05 and Presets.active_key() == "b:street_chase", "a version 1 profile restores the one global look")
check(#Scenarios.ids() >= 20, "reserved foot slots still load")
tick(10)
check(world.cam.rendering, "reserved foot slots do not change the driving camera")

press(0x71)
press(0x28) -- Override preset
if Menu.drive_available() then press(0x28) end -- Auto Drive
press(0x28) -- Camera
press(0x28) -- Distance
local dist_before = Config.get("cam_distance")
press(0x27)
check(Config.get("cam_distance") ~= dist_before, "Home sliders change live values")
press(0x26)
if Menu.drive_available() then press(0x26) end
press(0x26) -- Override preset
press(0x26) -- back to Preset
local preset_before = Presets.label()
press(0x27)
check(Presets.label() == preset_before, "browsing leaves the modified camera alone")
press(0x0D)
local _, applied = Menu.view()
check(not applied.confirm and Presets.label() ~= preset_before, "Apply replaces modified live settings in one press")
press(0x1B)

Config.set("burnout_zoom_mid", "far")
Config.set("ui_theme", "cinecam")
Profile.save()
Config.reset("burnout_zoom_mid")
Config.reset("ui_theme")
Profile.load()
check(Config.get("burnout_zoom_mid") == "far" and Config.get("ui_theme") == "cinecam", "Save settings restores family zooms and the theme")
Config.reset("burnout_zoom_mid")
Config.reset("ui_theme")

world.vclass, world.vtype, world.vlabel, world.vmodel = 1, "car", "PREMIER", nil
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "VEH_HANDLE_00001"
Presets.reset_to_default()
Scenarios.clear_pin()
Config.set("drunk_enabled", false)
tick(60)
