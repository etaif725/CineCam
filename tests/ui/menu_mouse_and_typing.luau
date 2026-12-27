-- Mouse and typed names in the menu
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

local Menu = require("cinecam_menu")
local Presets = require("cinecam_presets")
press(0x78) -- open on Controller
tick()
local _, _, controller_cursor = Menu.cursor()
check(not controller_cursor, "Controller menu hides the pointer")
press(0x78)
tick()
Config.set("cam_input", "mkb")
local function menu_metrics()
	local s = 1
	local menu_w = 460
	local x = 32
	local y = math.floor(0.036 * 1080)
	local header_h = math.floor(math.clamp(0.11 * 1080, 84, 124 * s))
	local tab_h = math.floor(math.clamp(0.034 * 1080, 26, 38 * s))
	local row_h = math.floor(math.clamp(0.035 * 1080, 27, 40 * s))
	local list_y = y + header_h + tab_h
	return x, list_y, row_h, menu_w, tab_h, y, header_h
end
local function point_cursor(px: number, py: number)
	local gain = 720
	for _ = 1, 160 do
		local x, y = Menu.cursor()
		local dx, dy = px - x, py - y
		if math.abs(dx) <= 2 and math.abs(dy) <= 2 then
			world.look_lr, world.look_ud = 0, 0
			tick()
			return
		end
		world.look_lr = math.clamp(dx / gain, -1, 1)
		world.look_ud = math.clamp(dy / gain, -1, 1)
		tick()
	end
	world.look_lr, world.look_ud = 0, 0
	tick()
end
local gp_yaw_before, gp_pitch_before = world.gp_yaw, world.gp_pitch
world.cursor_x, world.cursor_y = 0.5, 0.5
press(0x78) -- open
tick()
check(world.disabled[0x07CE1E61] == true, "the open menu keeps left click from firing a weapon")
check(world.disabled[0x5B9FD4E2] == true, "the open menu keeps throttle from the game")
check(world.disabled[0x6E1F639B] == true, "the open menu keeps brake from the game")
check(world.disabled[0xA987235F] == true, "the open menu keeps mouse look from the game")
local _, _, cursor_on = Menu.cursor()
check(cursor_on, "the open menu shows a pointer")
check(draws.lines >= 3, "the open menu draws the pointer")
local mx, list_y, row_h = menu_metrics()
Menu.open("navigation")
tick()
local arrows_before = Config.get("arrows_enabled")
point_cursor(mx + 80, list_y + row_h * 0.5)
press(0x01)
check(Config.get("arrows_enabled") ~= arrows_before, "clicking Turn arrows toggles it")
press(0x01)
check(Config.get("arrows_enabled") == arrows_before, "a second click puts Turn arrows back")
Menu.open("camera")
tick()
local dist_before = Config.get("cam_distance")
local dist_y = list_y + 4 * row_h + row_h * 0.5
local right = mx + 460 - 14
local label = Config.format("cam_distance")
local bar_w = 92
local bar_x0 = right - #label * 7 - 12 - bar_w
point_cursor(bar_x0, dist_y)
press(0x01)
check(math.abs(Config.get("cam_distance") - 1.2) < 0.05, string.format("clicking the Distance bar sets the low end (%.2f m)", Config.get("cam_distance")))
Config.set("cam_distance", dist_before)
-- Save preset asks for a name. Type one, then Enter.
local save_y = list_y + 11 * row_h + row_h * 0.5
point_cursor(mx + 80, save_y)
press(0x01)
press(0x4E) -- n, replaces the suggested Custom name
press(0x49)
press(0x47)
press(0x48)
press(0x54)
press(0x20)
press(0x52)
press(0x55)
press(0x4E)
press(0x0D)
check(Presets.label() == "night run", "typed preset name is saved: " .. Presets.label())
local ok_rename = Presets.rename_active("Night chase")
check(ok_rename and Presets.label() == "Night chase", "rename_active changes the custom name")
Presets.delete_active()
Presets.reset_to_default()
-- Hex typing on Navigation > Custom colors
Menu.open("colors")
tick()
local hex_y = list_y + 4 * row_h + row_h * 0.5 -- Mission hex is the 5th colors row
point_cursor(mx + 80, hex_y)
press(0x01)
press(0x31)
press(0x32)
press(0x33)
press(0x41)
press(0x42)
press(0x43)
press(0x0D)
check(Config.get("mission_color") == "#123ABC", "typed hex sets the mission color: " .. tostring(Config.get("mission_color")))
Config.set("mission_color", "#55C8FA")
-- A free Windows cursor reports its screen position. Follow that pointer.
Menu.open("navigation")
tick()
local os_arrows = Config.get("arrows_enabled")
world.cursor_x = (mx + 80) / 1920
world.cursor_y = (list_y + row_h * 0.5) / 1080
tick()
press(0x01)
check(Config.get("arrows_enabled") ~= os_arrows, "clicking with the Windows cursor toggles Turn arrows")
press(0x01)
world.cursor_x, world.cursor_y = 1910, 1070
tick()
local edge_x, edge_y = Menu.cursor()
check(edge_x > 1800 and edge_y > 1000, string.format("pixel cursor reaches the far corner (%.0f, %.0f)", edge_x, edge_y))
world.cursor_x, world.cursor_y = 0.5, 0.5
Menu.open("camera")
tick()
point_cursor(1900, 1060)
local look_x, look_y = Menu.cursor()
check(look_x > 1800 and look_y > 1000, string.format("mouse look can move the pointer across the screen (%.0f, %.0f)", look_x, look_y))
-- vise-mnk maps mouse look onto the virtual right stick.
world.look_lr, world.look_ud = 0, 0
world.cursor_x, world.cursor_y = 0.5, 0.5
Menu.open("camera")
tick()
local stick_x0 = Menu.cursor()
world.axes.RX = 0.8
tick(8)
world.axes.RX = 0
tick()
local stick_x1 = Menu.cursor()
check(stick_x1 > stick_x0 + 40, string.format("virtual right-stick mouse moves the menu pointer (%.0f -> %.0f)", stick_x0, stick_x1))
press(0x1B)
world.look_lr, world.look_ud = 0, 0
world.cursor_x, world.cursor_y = 0.5, 0.5
tick()
check(not Menu.is_open(), "Esc still closes the menu after mouse use")
Config.set("cam_input", "controller")
world.gp_yaw, world.gp_pitch = gp_yaw_before, gp_pitch_before
tick(10)
