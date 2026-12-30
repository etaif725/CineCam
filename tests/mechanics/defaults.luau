-- Defaults on a fresh load

check(tick_fn ~= nil and hud_fn ~= nil, "entry registered on_tick and on_hud")
check(Config.get("mission_color") == "#FF69B4" and Config.get("waypoint_color") == "#5AC8FA", "default colors")
check(Config.get("menu_key").code == 0x71 and Config.get("cam_key").code == 0x72, "F2 / F3 defaults")
check(Config.get("ui_theme") == (if TEST_V3 then "newyear" else "cinecam") and Config.get("ui_layout") == "sidepanel", "a fresh start uses Classic Sidepanel")
Config.set("ui_layout", "compact")
check(Config.set("ui_layout", "apex") and Config.get("ui_layout") == "sidepanel", "a saved Apex layout falls back to Sidepanel")
Config.set("ui_layout", "compact")
check(Config.set("ui_layout", "contact_sheet") and Config.get("ui_layout") == "sidepanel", "a saved Contact Sheet layout falls back to Sidepanel")
check(Config.set("ui_layout", "compact") and Config.get("ui_layout") == "compact", "Compact stays a production layout")
Config.reset("ui_layout")
check(Config.set("ui_theme", "newyear") and Config.get("ui_theme") == "newyear", "New Year 2027 is an overlay theme")
Config.reset("ui_theme")
check(Config.get("cam_input") == "controller", "Input mode starts on Controller")
check(Config.get("cam_autocenter") == "console", "Auto-center starts on Console")
check(Config.get("cam_mode") == "auto" and Config.get("arrows_enabled") == TEST_V3 and Config.get("drunk_enabled") == true,
	"saved defaults: Auto mode, arrows " .. (if TEST_V3 then "on" else "off") .. ", drunk cam on")
if TEST_V3 then
	check(math.abs(Config.get("cam_distance") - 17 / 3.28084) < 0.001 and Config.get("cam_fov") == 50
		and Config.get("cam_pitch") == -12 and Config.get("fx_strength") == 0
		and Config.get("tire_smoke") == "off" and Config.get("smoke_mix") == 0
		and Config.get("picture_enabled") == false,
		"camera defaults match Vanilla close")
else
	check(Config.get("cam_distance") == 7.5 and Config.get("cam_fov") == 50 and Config.get("fx_strength") == 1.5,
		"camera defaults match Cinematic chase")
end
Config.set("cam_mode", "hotkey")
Config.set("drunk_enabled", false)
