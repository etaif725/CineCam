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
local function row(id)
	for _, target in Menu.view().rows do
		if target.id == id then return target end
	end
	error("missing visible control " .. id)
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
Menu.open("navigation")
tick()
local arrows = row("arrows_enabled")
local mx, list_y, row_h = arrows.x, arrows.y, arrows.h
local arrows_before = Config.get("arrows_enabled")
point_cursor(mx + 80, list_y + row_h * 0.5)
press(0x01)
check(Config.get("arrows_enabled") ~= arrows_before, "clicking Turn arrows toggles it")
press(0x01)
check(Config.get("arrows_enabled") == arrows_before, "a second click puts Turn arrows back")
Menu.open("framing")
tick()
local dist_before = Config.get("cam_distance")
local distance = row("cam_distance")
point_cursor(distance.bar_x0, distance.y + distance.h/2)
press(0x01)
check(math.abs(Config.get("cam_distance") - 1.2) < 0.05, string.format("clicking the Distance bar sets the low end (%.2f m)", Config.get("cam_distance")))
Config.set("cam_distance", dist_before)
-- Save preset asks for a name. Type one, then Enter.
Menu.open("presets")
tick()
local save = row("new")
point_cursor(save.x + 80, save.y + save.h/2)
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
check(Presets.find("u:1").name == "night run" and Presets.active_key() ~= "u:1", "typed preset name is saved without activation")
Presets.apply("u:1")
local ok_rename = Presets.rename_active("Night chase")
check(ok_rename and Presets.label() == "Night chase", "rename_active changes the custom name")
Presets.delete_active()
Presets.reset_to_default()
-- Hex typing on Navigation > Colors > Mission color
Menu.open("mission")
tick()
local hex = row("mission_color_hex")
point_cursor(hex.x + 80, hex.y + hex.h/2)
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
for _, layout in Config.schema("ui_layout").options do
	Config.set("ui_layout", layout)
	Menu.open()
	tick(2)
	local height = row("cam_height")
	world.cursor_x = (height.bar_x0 + height.bar_w*.75)/1920
	world.cursor_y = (height.bar_y or height.y+height.h/2)/1080
	tick(2)
	press(0x01)
	local schema = Config.schema("cam_height")
	local expected = schema.min + .75*(schema.max-schema.min)
	check(math.abs(Config.get("cam_height")-expected) < .1, layout .. " resolves mouse slider against its rendered bounds")
	local settings
	for _, b in Menu.view().tabs do if b.id == "settings" then settings = b end end
	if settings then
		world.cursor_x, world.cursor_y = (settings.x+settings.w/2)/1920, (settings.y+settings.h/2)/1080
		tick()
		press(0x01)
		check(select(2, Menu.view()).page == "settings", layout .. " opens the clicked tab")
	end
	Menu.close()
end
Config.set("cam_input", "controller")
world.gp_yaw, world.gp_pitch = gp_yaw_before, gp_pitch_before
tick(10)
