-- Override preset: Home forces one preset on every vehicle
start_driving()

do
	local P = require("cinecam_presets")
	Config.reset("override_enabled")
	Config.set("override_preset", "")
	P.clear_classes()
	P.apply("b:cinematic")
	tick(20)
	world.vmodel, world.vtype, world.boat = "carbonrs", "bike", false
	world.bbox = { -0.40, -1.12, -0.30, 0.40, 1.12, 0.65 }
	world.veh_handle = "OVERRIDEBIKE0001"
	tick(40)
	check(P.active_key() == "b:rider_far", "a motorcycle comes up on Rider far before the override")
	press(0x24)
	tick(10)
	check(Config.get("override_enabled") == true and Config.get("override_preset") == "b:cinematic", string.format("Home turns the override on with the global preset (%s)", tostring(Config.get("override_preset"))))
	check(P.active_key() == "b:cinematic", string.format("the override loads on the motorcycle (%s)", tostring(P.active_key())))
	press(0x24)
	tick(10)
	check(Config.get("override_enabled") == false and P.active_key() == "b:rider_far", string.format("Home again turns it off and the motorcycle gets Rider far back (%s)", tostring(P.active_key())))
	Config.set("override_preset", "b:street_chase")
	press(0x24)
	tick(10)
	check(Config.get("override_enabled") == true and P.active_key() == "b:street_chase", string.format("Home turns on the picked preset (%s)", tostring(P.active_key())))
	world.vmodel, world.vtype = "stanier", "car"
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "OVERRIDECAR00001"
	tick(40)
	check(P.active_key() == "b:street_chase", "the override keeps loading on a car")
	world.pads.SHARE = true
	tick()
	world.pads.SHARE = nil
	tick(10)
	check(Config.get("override_enabled") == true and P.active_key() == "b:street_chase", "the pad Share button does not switch the override")
	check(Config.set("override_key", { kind = "pad", name = "SHARE" }) == false, "the override key rejects a pad bind")
	press(0x24)
	tick(10)
	check(Config.get("override_enabled") == false and P.active_key() == "b:cinematic", string.format("Home again brings the global preset back (%s)", tostring(P.active_key())))
	Config.reset("override_enabled")
	Config.reset("override_preset")
	Config.reset("override_key")
	world.veh_handle = "VEH_HANDLE_00001"
	tick(30)
end
