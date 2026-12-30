local Drive = require("cinecam_drive")
natives["PATH::IS_POINT_ON_ROAD"] = function() return true end
natives["ENTITY::_IS_ANY_ENTITY_NEAR_POINT"] = function() return false end
local _, task = world.drive_fixture()
start_driving("auto")
world.routes[0] = { {0,0,30}, {0,900,30} }
world.car.x, world.car.y, world.car.z = 0, 0, 30
tick(60)
Drive.toggle()
tick(5)
assert(Drive.engaged() and world.cam.rendering)
local function edit(page)
	Menu.open(page)
	press(0x27)
	if page == "presets" and Config.get("cam_enabled") then
		local force = Presets.override_key()
		if force then
			for _ = 1, #select(2, Menu.view()).rows do
				local _, m = Menu.view()
				if m.rows[m.sel].id == "actions" then press(0x0D) break end
				press(0x28)
			end
			for _ = 1, #select(2, Menu.view()).rows do
				local _, m = Menu.view()
				if m.rows[m.sel].id == "force" then break end
				press(0x28)
			end
		end
		press(0x0D)
		if force then
			press(0x25)
			press(0x0D)
		else
			assert(not select(2, Menu.view()).confirm, "Apply is immediate during Auto Drive")
		end
	end
	Menu.close(true)
	tick(100)
end
press(0x72)
tick(100)
check(not world.cam.rendering, "F3 stays off during a trip until a camera edit")
local old = Presets.active_key()
edit("presets")
check(world.cam.rendering and Presets.active_key() ~= old, "preset picker previews a visible camera after F3")
Presets.apply("b:chopper_chase")
tick(160)
local high = world.cam.z
Presets.apply("b:cinematic")
tick(160)
check(world.cam.rendering and high - world.cam.z > 10, "switching presets changes the actual camera position")
press(0x72)
tick(100)
Config.set("fx_strength", 0.8)
edit("speed_effects")
check(world.cam.rendering and Config.get("fx_strength") > 0.8, "effect edits bring the auto camera back")
-- The game can drop script rendering without deleting the handle.
world.cam.rendering = false
tick(10)
check(not world.cam.rendering, "a one-frame ownership mismatch cannot force a camera switch")
tick(100)
check(world.cam.rendering and task.starts == 1 and task.stops == 0, "recover a hidden camera without restarting Auto Drive")
local base = world.cam.fov
world.nitro = true
local peak = base
for i = 1, 35 do
	world.car.y += 0.5
	tick()
	peak = math.max(peak,world.cam.fov)
end
check(peak > base + 0.3 and world.cam.rendering, "nitro changes the rendered lens on the same trip")
world.nitro = false
Config.set("override_preset", "b:street_chase")
Config.set("override_enabled", true)
tick(80)
edit("presets")
check(Presets.active_key() ~= "b:street_chase" and Presets.active_key() == Config.get("override_preset"),
	"the preset picker changes an active override instead of snapping back")
Config.set("override_enabled", false)
tick(80)
check(Presets.active_key()=="b:cinematic", "disabling override restores the original class choice")
Config.set("override_preset", "b:vanilla_normal")
Config.set("override_enabled", true)
tick(100)
check(Presets.active_key() == "b:vanilla_normal" and world.cam.rendering and Drive.engaged()
	and task.starts == 1 and task.stops == 0, "a Vanilla override previews without restarting navigation")
Config.set("override_enabled", false)
tick(80)
check(Presets.active_key() == "b:cinematic", "releasing Vanilla leaves the class choice intact")
Config.set("cam_enabled", false)
tick(80)
edit("presets")
check(not world.cam.rendering and Drive.engaged(), "master off still prevents previews")
Drive.stop()
