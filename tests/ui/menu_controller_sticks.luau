-- Controller sticks in the menu
local function rebind_menu_to_f9()
	Menu.open("hotkeys")
	press(0x0D)
	tick(3)
	press(0x78)
	press(0x1B)
	tick(40)
end
start_driving("auto")
Config.set("arrows_enabled", true)
rebind_menu_to_f9()

local function stick_tap(name: string, v: number)
	world.axes[name] = v
	tick()
	world.axes[name] = 0
	tick()
end
Config.set("ui_layout","sidepanel")
press(0x78) -- open
stick_tap("LY", 1) -- up onto the tab rail
for _ = 1, 4 do stick_tap("LY", -1) end -- Home to HUD Studio
stick_tap("LX", 1)
for _ = 1, 7 do stick_tap("LY", -1) end
press(0x0D) -- Navigation opens on Turn arrows
local arrows_before = Config.get("arrows_enabled")
stick_tap("LX", 1)
check(Config.get("arrows_enabled") ~= arrows_before, "pushing a stick right changes the setting (Arrows > Turn arrows)")
stick_tap("RX", -1)
check(Config.get("arrows_enabled") == arrows_before, "and the right stick works the same way")
stick_tap("LY", -0.5) -- inside the dead zone of the menu: nothing happens
stick_tap("LY", -1) -- Road line
stick_tap("LY", -1) -- Route style
stick_tap("LY", -1) -- Turn distances
press(0x0D)
check(select(2,Menu.view()).page == "visibility","stick follows the left tool column to Turn distances")
local function hold_steps(v: number): number
	local start = Config.get("show_distance")
	world.axes.LX = v
	tick(60)
	world.axes.LX = 0
	tick()
	local d = Config.get("show_distance") - start
	Config.set("show_distance", start)
	return math.floor(d * 3.28084 / 10 + 0.5) -- 10 ft per step
end
local half_steps, full_steps = hold_steps(0.7), hold_steps(1.0)
check(half_steps >= 8 and half_steps <= 14, string.format("holding the stick repeats like holding the D-pad (%d steps in 1 s)", half_steps))
check(full_steps > half_steps * 1.5, string.format("a full push repeats faster (%d vs %d steps)", full_steps, half_steps))
world.axes.LX, world.axes.LY = 0.8, -0.6 -- a diagonal counts as its stronger axis only
tick()
world.axes.LX, world.axes.LY = 0, 0
tick()
local diag_steps = math.floor((Config.get("show_distance") - 180) * 3.28084 / 10 + 0.5)
check(diag_steps == 1, string.format("a diagonal moves one way only (%d step on Appear within)", diag_steps))
Config.reset("show_distance")
local yaw_menu = world.cam.yaw
for _ = 1, 30 do
	world.axes.RY = 0.2 -- resting on the right stick while the menu is open
	world.gp_yaw += 3 -- the game turns its hidden camera with that stick
	tick()
end
world.axes.RY = 0
check(math.abs(world.cam.yaw - yaw_menu) < 0.5, string.format("the right stick does not swing the camera while the menu is open (%.2f deg)", world.cam.yaw - yaw_menu))
press(0x78) -- close
tick(60)
