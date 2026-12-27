-- Defaults on a fresh load

check(tick_fn ~= nil and hud_fn ~= nil, "entry registered on_tick and on_hud")
check(Config.get("mission_color") == "#FF69B4" and Config.get("waypoint_color") == "#5AC8FA", "default colors")
check(Config.get("menu_key").code == 0x71 and Config.get("cam_key").code == 0x72, "F2 / F3 defaults")
check(Config.get("ui_theme") == "xmas", "a fresh start uses the Christmas theme")
check(Config.set("ui_theme", "newyear") and Config.get("ui_theme") == "newyear", "New Year 2027 is an overlay theme")
Config.reset("ui_theme")
check(Config.get("cam_input") == "controller", "Input mode starts on Controller")
check(Config.get("cam_autocenter") == "console", "Auto-center starts on Console")
check(Config.get("cam_mode") == "auto" and Config.get("arrows_enabled") == false and Config.get("drunk_enabled") == true,
	"saved defaults: Auto mode, arrows off, drunk cam on")
check(Config.get("cam_distance") == 7.5 and Config.get("cam_fov") == 50 and Config.get("fx_strength") == 1.5,
	"camera defaults match Cinematic chase")
Config.set("cam_mode", "hotkey")
Config.set("drunk_enabled", false)
