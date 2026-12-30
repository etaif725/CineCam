-- Menu
start_driving()

press(0x71)
check(draws.texts > 5 and select(2, Menu.view()).page == "home", "F2 opens Home")
check(draws.strings["V2.2.0"] == true, "the menu shows V2.2.0")
tick()
check(world.disabled[0x4CF871D0] == true, "the open menu keeps the phone button from the game")
check(world.disabled[0x580C4473] == true, "the open menu keeps D-pad Down from the game")
check(world.disabled[0xF1301666] == true, "the open menu keeps D-pad Right from the headlights")
check(world.disabled[0xF1E2852C] == true, "the open menu keeps the left stick from steering")
check(world.disabled[0xD9D0E1C0] == true, "the open menu keeps A from jumping")
check(world.disabled[0x5B9FD4E2] == true, "the open menu keeps throttle from the game")
check(world.disabled[0x6E1F639B] == true, "the open menu keeps brake from the game")
Config.set("ui_layout","compact")
press(0x26) -- up onto Compact's horizontal tab row
for _ = 1, 4 do press(0x27) end -- HUD Studio
press(0x28) -- Vehicle HUD
for _ = 1, 7 do press(0x28) end
press(0x0D) -- Navigation opens on Turn arrows
press(0x28) -- Road line
press(0x28) -- Route style
press(0x28) -- Colors
press(0x0D)
press(0x0D) -- Mission color
press(0x27)
check(Config.get("mission_color") == "#5AC8FA", "color preset cycles: " .. tostring(Config.get("mission_color")))
press(0x28) -- Mission red
press(0x25) -- Left: red - 5
check(Config.get("mission_color") == "#55C8FA", "RGB channel edits the hex: " .. tostring(Config.get("mission_color")))
press(0x08) -- Colors
press(0x08) -- Navigation
Config.set("ui_layout","sidepanel")
Menu.open("settings")
press(0x0D)
press(0x27)
check(Config.get("cam_input") == "mkb", "Settings > Input reaches Input mode")
check(Config.get("cam_autocenter") == "off", "MKB sets Auto-center to Off")
press(0x25) -- back to Controller
check(Config.get("cam_input") == "controller", "Input mode returns to Controller")
check(Config.get("cam_autocenter") == "console", "Controller puts Auto-center back on Console")
require("cinecam_menu").open("camera_extras")
press(0x27) -- Mode starts on Hotkey in this harness
check(Config.get("cam_mode") == "auto", "menu changes the camera mode")
press(0x28) -- Camera enabled
press(0x28) -- Toggle CineCam
press(0x28) -- Look around
press(0x0D)
press(0x28) -- reverse
press(0x28) -- collision
press(0x28) -- Auto-center
press(0x27)
check(Config.get("cam_autocenter") == "off", "Camera controls > Look around reaches Auto-center")
press(0x25) -- back to Console
require("cinecam_menu").open("hotkeys")
press(0x0D) -- Rebind "Open menu"
tick(3) -- release stage
press(0x78) -- F9
check(Config.get("menu_key").code == 0x78, "menu key rebound to F9")
tick(40)
check(world.storage["menu_key"] ~= nil and world.storage["menu_key"].code == 0x78, "rebind saved to storage")
check(world.storage["mission_color"] == "#55C8FA", "custom color saved to storage")
press(0x1B)
check(draws.texts <= 2, "Esc closes the menu")
tick()
check(world.disabled[0x4CF871D0] ~= true, "closing the menu gives the phone button back")
check(world.disabled[0x5B9FD4E2] ~= true, "closing the menu gives throttle back")
check(world.disabled[0xA987235F] ~= true and world.disabled[0xD2047988] ~= true, "closing the menu gives mouse look back")
check(not world.enabled[0xA987235F] and not world.enabled[0xD2047988], "after closing the menu CineCam stops forcing mouse look")
press(0x78) -- open again with F9
press(0x78)
check(not Menu.is_open() and not world.disabled[0x5B9FD4E2], "F9 closes the menu and releases throttle immediately")
tick(10)
check(draws.texts <= 2, "F9 exit animation finishes")
world.ui_overlay = false
require("cinecam_menu").open("camera")
tick()
check(draws.texts > 5, "the menu still draws when VISE skipped the overlay")
check(draws.rects > 5, "the VISE UI kit menu still draws its panel")
require("cinecam_menu").close()
world.ui_overlay = true
world.skip_hud = true
require("cinecam_menu").open("camera")
tick(12)
check(draws.texts > 5, "the menu still draws when the overlay HUD never runs")
check(draws.rects > 5, "the silent-overlay kit menu still draws its panel")
require("cinecam_menu").close()
world.skip_hud = false
tick()
Config.set("cam_mode", "auto")
Config.set("road_enabled", true)
Config.set("cam_autocenter", "console")
