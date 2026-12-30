--!nonstrict
-- CineCam pages inside VISE Menu (F4 / Insert > Extensions & Custom Menus), built on VISE's
-- own scripts/lib/menu_bridge.luau. The bridge offers toggles and actions with live labels,
-- so numbers are "-" / "+" action pairs whose labels show the current value. Key rebinding
-- needs a key capture, so that action opens the CineCam overlay on its Hotkeys page.
--
-- Labels are refreshed from Config every tick (set_label / set_toggle only mark the bridge
-- dirty when something changed) and published at most 4 times a second.

local Config = require("cinecam_config")
local Menu = require("cinecam_menu")
local Presets = require("cinecam_presets")
local HudPresets = require("cinecam_hud_presets")
local PicturePresets = require("cinecam_picture_presets")
local Profile = require("cinecam_profile")
local Report = require("cinecam_report")
local Features = require("cinecam_features")
local Pages = require("cinecam_menu_pages")
local Scenarios = require("cinecam_scenarios")
local I18n = require("cinecam_i18n")

local ViseMenu = {}

local SYNC_INTERVAL = 0.25

local bridge: any = nil
local status = "not loaded"
local rows: { any } = {} -- { page, id, kind = "toggle" | "label" | "live", key?, text = () -> string, label_key? }
local sync_accum = 0.0
local hooks: { [string]: () -> () } = {}
local staging = false
local stage = 0
local pages: { [string]: any } = {}
local STAGES: { () -> () } = {}

local function flight_look_locked(): boolean
	local key = Presets.active_key()
	return key == "b:fly_drone" or key == "b:fly_drone_dyn" or key == "b:chopper_chase"
end

local function add_toggle(page, id: string, label_key: string, desc_key: string, key: string)
	page:add_toggle(id, I18n.t(label_key), I18n.t(desc_key), Config.get(key) == true, function(on: boolean)
		if key == "cam_look" and flight_look_locked() then
			return
		end
		if key == "picture_enabled" and on then
			local ok, Picture = pcall(require, "cinecam_picture")
			if not ok or Picture.available() ~= true then
				Menu.toast(I18n.t("toast.picture_unavailable"))
				return
			end
		end
		if key == "hud_override_enabled" and on
			and (Config.get("hud_override_preset") == "" or HudPresets.find(Config.get("hud_override_preset")) == nil) then
			Config.set("hud_override_preset", HudPresets.active_key())
		end
		Config.set(key, on)
		Menu.preview_camera(key)
	end)
	table.insert(rows, { page = page, id = id, kind = "toggle", key = key, label_key = label_key })
end

local function add_action(page, id: string, desc: string, text: () -> string, run: () -> ())
	page:add_action(id, text(), desc, run)
	table.insert(rows, { page = page, id = id, kind = "label", text = text })
end

local function add_number(page, key: string, label_key: string, desc_key: string)
	-- VISE can refresh live labels but not the description after registration.
	local help = if key == "cam_distance" then I18n.t(desc_key, I18n.quoted("10 ft (3 m)"))
		elseif key == "cam_height" then I18n.t(desc_key, I18n.quoted("85 ft (26 m)"), I18n.quoted("115 ft (35 m)"))
		else I18n.t(desc_key)
	add_action(page, key .. ".down", help, function()
		return I18n.t("vise.number", I18n.t(label_key), Config.format(key), "-")
	end, function()
		Config.step(key, -1)
		Menu.preview_camera(key)
	end)
	add_action(page, key .. ".up", help, function()
		return I18n.t("vise.number", I18n.t(label_key), Config.format(key), "+")
	end, function()
		Config.step(key, 1)
		Menu.preview_camera(key)
	end)
end

local function add_color(page, key: string, label_key: string)
	add_action(page, key .. ".next", I18n.t("vise.color_cycle"), function()
		return I18n.t("vise.color", I18n.t(label_key), Menu.color_name(key))
	end, function()
		Menu.cycle_color(key, 1)
	end)
end

local function cycle_option(key)
	local options = Config.schema(key).options
	local i = table.find(options, Config.get(key)) or 1
	Config.set(key, options[i % #options + 1])
end

local function selection(scope, lib)
	local target = Menu.preset_target(scope)
	if not target or target.key == lib.active_key() then return "" end
	return " / " .. I18n.t("studio.selected") .. ": " .. target.name
end

local function add_enum(page, key: string, label_key: string, desc_key: string)
	add_action(page, key, I18n.t(desc_key), function()
		return I18n.t("vise.family_row", I18n.t(label_key), I18n.t("enum." .. Config.enum_value(key, Config.get)))
	end, function()
		Config.cycle_enum(key, 1, Config.get, Config.set)
	end)
end

local function start_build(MenuBridge)
	bridge = MenuBridge.new()
	rows = {}
	pages = {}
	stage = 0
end

local function build_camera_a()
	local camera = bridge:add_menu("cinecam.camera", I18n.t("vise.camera"), I18n.t("vise.camera_desc"))
	pages.camera = camera
	add_action(camera, "view", I18n.t("vise.toggle_desc"), function()
		return I18n.t("vise.toggle")
	end, function()
		if hooks.toggle_view then
			hooks.toggle_view()
		end
	end)
	add_toggle(camera, "cam_enabled", "vise.cinecam", "desc.cam_enabled", "cam_enabled")
	add_toggle(camera, "garage_off", "row.garage", "vise.garage_desc", "garage_off")
	add_toggle(camera, "passenger_cam", "row.passenger", "vise.passenger_desc", "passenger_cam")
	add_action(camera, "override.toggle", I18n.t("vise.override_desc"), function()
		return I18n.t("vise.override_row", if Config.get("override_enabled") then I18n.t("enum.on") else I18n.t("enum.off"))
	end, function()
		local _, message = Presets.toggle_override()
		Menu.toast(message)
	end)
	add_action(camera, "override.next", I18n.t("vise.forced_desc"), function()
		return I18n.t("vise.forced_row", Presets.override_label())
	end, function()
		Presets.cycle_override(1)
	end)
	add_action(camera, "preset.next", I18n.t("desc.manage"), function()
		local label = I18n.t("vise.preset_row", Presets.label())
		local status = Presets.stock_status()
		return (if status then label .. " (" .. status .. ")" else label) .. selection("camera",Presets)
	end, function()
		Menu.preset_command("camera", "next")
	end)
	add_action(camera, "preset.save_user", I18n.t("desc.save_to"), function()
		local p = Menu.preset_target("camera")
		return if p then I18n.t("vise.save_user", p.name) else I18n.t("row.save_as_new")
	end, function()
		Menu.begin_preset_save(false)
	end)
	add_toggle(camera, "cam_framing_only", "row.framing_only", "desc.framing_only", "cam_framing_only")
	add_action(camera, "preset.factory", I18n.t("desc.restore_factory"), function()
		return I18n.t("row.restore_factory")
	end, function()
		Menu.preset_command("camera", "restore")
	end)
	add_action(camera, "class.assign", I18n.t("desc.assign_class"), function()
		local p = Menu.preset_target("camera")
		return I18n.t("vise.assign_row", Scenarios.label(Scenarios.current()), if p then p.name else Presets.label())
	end, function()
		Menu.preset_command("camera", "assign")
	end)
	add_action(camera, "preset.reset", I18n.t("desc.reset_preset"), function()
		return I18n.t("row.reset_preset")
	end, function()
		Menu.preset_command("camera", "apply")
	end)
	add_action(camera, "preset.new", I18n.t("vise.new_desc"), function()
		return I18n.t("row.save_as_new")
	end, function()
		Menu.begin_preset_save(true)
	end)
	add_action(camera, "preset.save", I18n.t("desc.save_to"), function()
		local p = Menu.preset_target("camera")
		return if p then I18n.t("row.save_to", p.name) else I18n.t("row.save_to_custom")
	end, function()
		Menu.preset_command("camera", "save")
	end)
	add_action(camera, "preset.delete", I18n.t("desc.delete"), function()
		local p = Menu.preset_target("camera")
		return if p and not p.builtin then I18n.t("row.delete", p.name) else I18n.t("row.delete_custom")
	end, function()
		Menu.preset_command("camera", "delete")
	end)
	add_action(camera, "mode", I18n.t("vise.mode_desc"), function()
		return I18n.t("vise.mode_row", if Config.get("cam_mode") == "auto" then I18n.t("enum.auto") else I18n.t("enum.hotkey"))
	end, function()
		Config.set("cam_mode", if Config.get("cam_mode") == "auto" then "hotkey" else "auto")
		Menu.preview_camera("cam_mode")
	end)
end

local function build_camera_b()
	local camera = pages.camera
	add_number(camera, "cam_distance", "row.distance", "desc.distance")
	add_number(camera, "cam_height", "row.height", "desc.height")
	add_number(camera, "cam_side", "row.side", "desc.side")
	add_number(camera, "cam_pitch", "row.pitch", "desc.pitch")
	add_number(camera, "cam_fov", "vise.fov", "desc.fov")
	add_toggle(camera, "drone_autozoom", "row.drone_zoom", "desc.drone_zoom", "drone_autozoom")
	add_number(camera, "drone_fov_min", "row.drone_in", "desc.drone_in")
	add_number(camera, "drone_fov_max", "row.drone_out", "desc.drone_out")
	add_number(camera, "cam_smoothing", "vise.smooth", "vise.smooth_desc")
	add_toggle(camera, "cam_reverse_flip", "row.reverse", "desc.reverse", "cam_reverse_flip")
	add_toggle(camera, "cam_look", "row.look", "vise.look_locked_desc", "cam_look")
	add_action(camera, "cam_autocenter", I18n.t("desc.autocenter"), function()
		return I18n.t("vise.auto_row", I18n.t("enum." .. tostring(Config.get("cam_autocenter"))))
	end, function()
		local options = Config.schema("cam_autocenter").options
		local i = table.find(options, Config.get("cam_autocenter")) or 1
		Config.set("cam_autocenter", options[i % #options + 1])
	end)
	add_enum(camera, "burnout_zoom_close", "row.burn_close", "desc.burn_close")
	add_enum(camera, "burnout_zoom_mid", "row.burn_mid", "desc.burn_mid")
	add_enum(camera, "burnout_zoom_far", "row.burn_far", "desc.burn_far")
	add_action(camera, "burnout_reset", I18n.t("desc.burn_reset"), function()
		return I18n.t("row.burn_reset")
	end, function()
		Config.reset("burnout_zoom_close")
		Config.reset("burnout_zoom_mid")
		Config.reset("burnout_zoom_far")
		Menu.toast(I18n.t("toast.burn_reset"))
	end)
	add_toggle(camera, "cam_collision", "row.collision", "vise.collision_desc", "cam_collision")
	add_toggle(camera, "drunk_enabled", "row.drunk", "vise.drunk_desc", "drunk_enabled")
	add_number(camera, "drunk_intensity", "vise.drunk_int", "desc.intensity")
	add_number(camera, "drunk_speed", "vise.drunk_speed", "desc.sway")
end

local function build_effects()
	local effects = bridge:add_menu("cinecam.effects", I18n.t("vise.effects"), I18n.t("vise.effects_desc"))
	add_toggle(effects, "crash_slowmo", "row.crash_slowmo", "desc.crash_slowmo", "crash_slowmo")
	add_number(effects, "crash_strength", "row.crash_strength", "desc.crash_strength")
	add_number(effects, "crash_seconds", "row.crash_seconds", "desc.crash_seconds")
	add_number(effects, "fx_strength", "row.fx_strength", "desc.fx_strength")
	add_number(effects, "speed_fov", "row.speed_fov", "desc.speed_fov")
	add_toggle(effects, "brake_fov", "row.brake_fov", "desc.brake_fov", "brake_fov")
	add_toggle(effects, "speed_rumble", "row.speed_rumble", "desc.speed_rumble", "speed_rumble")
	add_toggle(effects, "nos_enabled", "row.nitro", "vise.nitro_desc", "nos_enabled")
	add_number(effects, "nos_fov", "row.fov_punch", "vise.punch_desc")
	add_toggle(effects, "nos_kick", "row.kick", "vise.kick_desc", "nos_kick")
	add_toggle(effects, "nos_rumble", "vise.nitro_rumble", "desc.rumble", "nos_rumble")
	add_enum(effects, "nos_streak_style", "row.streaks", "desc.streaks")
	add_enum(effects, "nos_wind_style", "row.wind", "desc.wind")
	add_toggle(effects, "drift_enabled", "row.drift", "vise.drift_desc", "drift_enabled")
	add_toggle(effects, "spin_roof", "row.spin_roof", "vise.spin_roof_desc", "spin_roof")
	add_number(effects, "drift_freedom", "row.drift_freedom", "desc.drift_freedom")
	add_number(effects, "corner_strength", "row.corner_strength", "desc.corner_strength")
	add_enum(effects, "drift_trails", "row.drift_trails", "desc.drift_trails")
	add_enum(effects, "tire_smoke", "row.tire_smoke", "desc.tire_smoke")
	add_color(effects, "smoke_left_color", "row.smoke_left_color")
	add_color(effects, "smoke_right_color", "row.smoke_right_color")
	add_number(effects, "smoke_mix", "row.smoke_mix", "desc.smoke_mix")
end

local function build_picture()
	local picture = bridge:add_menu("cinecam.picture", I18n.t("vise.picture"), I18n.t("vise.picture_desc"))
	pages.picture = picture
	local camera = pages.camera
	add_toggle(picture, "picture_enabled", "row.picture_on", "desc.picture_on", "picture_enabled")
	add_action(picture, "picture_preset.next", I18n.t("desc.manage"), function()
		return I18n.t("row.picture_preset") .. ": " .. PicturePresets.label() .. selection("picture",PicturePresets)
	end, function()
		Menu.preset_command("picture", "next")
	end)
	for _, key in PicturePresets.KEYS do
		if Config.schema(key).kind == "number" then
			add_number(picture, key, "row." .. key, "desc." .. key)
		end
	end
	add_toggle(picture, "picture_filmmaker", "row.filmmaker", "desc.filmmaker", "picture_filmmaker")
	add_action(picture, "picture_compare", I18n.t("desc.picture_compare"), function()
		return I18n.t("row.picture_compare")
	end, Menu.compare)
	add_action(picture, "picture_preset.save", I18n.t("desc.picture_save"), function()
		local p = Menu.preset_target("picture")
		return if p then I18n.t("row.save_to", p.name) else I18n.t("row.save_to_custom")
	end, function()
		Menu.preset_command("picture", "save")
	end)
	add_action(picture, "picture_preset.new", I18n.t("desc.picture_new"), function()
		return I18n.t("row.picture_new")
	end, function()
		Menu.begin_picture_preset_name("new")
	end)
	add_action(picture, "picture_preset.factory", I18n.t("desc.picture_factory"), function()
		return I18n.t("row.restore_factory")
	end, function()
		Menu.preset_command("picture", "restore")
	end)
	add_action(picture, "picture_reset", I18n.t("desc.picture_reset"), function()
		return I18n.t("row.picture_reset")
	end, function()
		Menu.request_reset("picture_reset")
	end)
	for scope, target in { camera = camera, picture = picture } do
		for _, op in { "manage", "edit", "rename", "delete", "clear", "force" } do
			if scope == "picture" and (op == "clear" or op == "force") then continue end
			if scope == "camera" and op == "delete" then continue end
			local label = if op == "force" then "row.force" elseif op == "clear" then "row.clear_class" else "studio." .. op
			add_action(target, "studio." .. op, I18n.t("desc.manage"), function()
				if op == "rename" or op == "delete" then
					local p = Menu.preset_target(scope)
					if p and not p.builtin then return I18n.t("row." .. op,p.name) end
					return I18n.t("row." .. op .. "_custom")
				end
				return I18n.t(label)
			end,
				function() Menu.preset_command(scope, op) end)
		end
	end
end

local function build_drive()
	if Menu.drive_available() then
		local drive = bridge:add_menu("cinecam.drive", "CineCam: " .. I18n.t("row.auto_drive"), I18n.t("desc.auto_drive"))
		add_action(drive, "drive_toggle", I18n.t("desc.auto_drive"), function()
			return I18n.t("row.auto_drive") .. ": " .. Menu.drive_label()
		end, Menu.toggle_drive)
		add_enum(drive, "drive_profile", "row.drive_profile", "desc.drive_profile")
		add_toggle(drive, "drive_arrival", "row.drive_arrival", "desc.drive_arrival", "drive_arrival")
		for _, mode in { "scan", "reverse", "forward", "exit" } do
			local description = if mode == "exit" then "park.exit_help" else "park.help"
			add_action(drive, "park_" .. mode, I18n.t(description), function()
				return I18n.t("park." .. mode)
			end, function() Menu.request_parking(mode) end)
		end
	end
end

-- Keep existing route and instrument command IDs under the HUD Studio title.
local function build_arrows()
	local arrows = bridge:add_menu("cinecam.arrows", "CineCam: " .. I18n.t("tab.hud"), I18n.t("vise.arrows_desc"))
	add_toggle(arrows, "arrows_enabled", "row.arrows", "vise.arrows_on", "arrows_enabled")
	add_toggle(arrows, "road_enabled", "row.road", "desc.road", "road_enabled")
	add_toggle(arrows, "signals_enabled", "row.signals", "desc.signals", "signals_enabled")
	add_toggle(arrows, "hazards_enabled", "row.hazards", "desc.hazards", "hazards_enabled")
	add_toggle(arrows, "drive_hud_enabled", "row.vehicle_hud", "desc.vehicle_hud", "drive_hud_enabled")
	add_enum(arrows, "drive_hud_size", "row.hud_size", "desc.hud_size")
	add_enum(arrows, "drive_hud_height", "row.hud_height", "desc.hud_height")
	add_toggle(arrows, "hud_override_enabled", "row.hud_override", "desc.hud_override", "hud_override_enabled")
	add_action(arrows, "hud_override.next", I18n.t("vise.hud_forced_desc"), function()
		return I18n.t("vise.hud_forced_row", HudPresets.override_label())
	end, function()
		HudPresets.cycle_override(1)
	end)
	for _, key in {"hud_rpm", "hud_fuel", "hud_nos"} do
		add_toggle(arrows, key, "row." .. key, "desc.hud_dials", key)
	end
	add_color(arrows, "mission_color", "row.mission_color")
	add_color(arrows, "waypoint_color", "row.waypoint_color")
	add_number(arrows, "arrow_opacity", "row.brightness", "desc.brightness")
	add_number(arrows, "road_opacity", "row.road_opacity", "vise.road_op")
	add_number(arrows, "show_distance", "row.appear", "desc.appear")
	add_number(arrows, "fade_distance", "row.fade", "desc.fade")
	add_number(arrows, "hide_distance", "row.hide", "vise.hide_desc")
	add_number(arrows, "arrow_count", "row.arrow_count", "desc.arrow_count")
	add_number(arrows, "glow", "row.glow", "vise.glow_desc")
	add_action(arrows, "units", I18n.t("vise.units_desc"), function()
		return I18n.t("vise.units_row", I18n.units_label())
	end, function()
		cycle_option("units")
	end)
	add_action(arrows, "ui_theme", I18n.t("vise.theme_desc"), function()
		return I18n.t("vise.theme_row", I18n.t("enum." .. tostring(Config.get("ui_theme"))))
	end, function()
		local order = { "xmas", "newyear", "cinecam" }
		local i = table.find(order, Config.get("ui_theme")) or 1
		Config.set("ui_theme", order[i % #order + 1])
	end)
end

local function build_input()
	local input = bridge:add_menu("cinecam.input", I18n.t("vise.input"), I18n.t("vise.input_desc"))
	for _, id in { "layout", "text_size", "button_style" } do
		add_enum(input, "ui_" .. id, "row." .. id, "desc." .. id)
	end
	add_toggle(input, "ui_reduce_motion", "row.reduce_motion", "desc.reduce_motion", "ui_reduce_motion")
	add_toggle(input, "ui_welcome", "row.background", "desc.background", "ui_welcome")
	add_action(input, "display.reset", I18n.t("desc.display_reset"), function() return I18n.t("row.display_reset") end,
		function() Menu.request_reset("reset") end)
	add_action(input, "cam_input", I18n.t("desc.input_mode"), function()
		return I18n.t("vise.input_row", if Config.get("cam_input") == "mkb" then I18n.t("enum.mkb") else I18n.t("enum.controller"))
	end, function()
		Config.set("cam_input", if Config.get("cam_input") == "mkb" then "controller" else "mkb")
	end)
	add_action(input, "ui_lang", I18n.t("lang.desc"), function()
		return I18n.t("vise.lang_row", I18n.native(I18n.lang()))
	end, function() cycle_option("ui_lang") end)
end

local function build_combat()
	local more = bridge:add_menu("cinecam.combat", I18n.t("vise.combat"), I18n.t("vise.combat_desc"))
	add_toggle(more, "combat_handoff", "row.handoff", "vise.handoff_desc", "combat_handoff")
	add_toggle(more, "combat_hide_arrows", "row.hide_arrows", "vise.hide_desc_combat", "combat_hide_arrows")
	add_toggle(more, "aim_key_enabled", "row.aim_intent", "desc.aim_intent", "aim_key_enabled")
	add_number(more, "blend_seconds", "row.blend", "desc.blend")
	add_number(more, "return_delay", "row.return_delay", "desc.return_delay")
	add_action(more, "rebind", I18n.t("vise.rebind_desc"), function()
		return I18n.t(
			"vise.rebind",
			Config.bind_label(Config.get("menu_key")),
			Config.bind_label(Config.get("cam_key")),
			Config.bind_label(Config.get("aim_key")),
			Config.bind_label(Config.get("override_key")),
			Config.bind_label(Config.get("picture_key"))
		)
	end, function()
		if hooks.open_overlay then
			hooks.open_overlay()
		end
	end)
	add_action(more, "reset_all", I18n.t("vise.reset_all_desc"), function()
		return I18n.t("vise.reset_all")
	end, function()
		Menu.request_reset("reset_all")
	end)
end

local function build_saved()
	local saved = bridge:add_menu("cinecam.saved", I18n.t("vise.saved"), I18n.t("vise.saved_desc"))
	add_action(saved, "profile.save", I18n.t("desc.save_settings"), function()
		return I18n.t("vise.save_row", Profile.status())
	end, function()
		local _, message = Profile.save()
		Menu.toast(message)
	end)
	add_toggle(saved, "profile_autoload", "row.autoload", "desc.autoload", "profile_autoload")
	add_action(saved, "profile.load", I18n.t("desc.load_now"), function()
		return I18n.t("row.load_now")
	end, function()
		Menu.request_action("saved", "profile_load")
	end)
	add_action(saved, "profile.clear", I18n.t("desc.delete_saved"), function()
		return I18n.t("row.delete_saved")
	end, function()
		Menu.request_action("saved", "profile_clear")
	end)
end

local function build_debug()
	local debug = bridge:add_menu("cinecam.debug", I18n.t("vise.debug"), I18n.t("vise.debug_desc"))
	add_action(debug, "bug.record", I18n.t("vise.bug_desc"), function()
		return I18n.t("vise.bug_row", Report.status())
	end, function()
		local _, message = Report.start()
		Menu.toast(message, 4.2)
	end)
	add_action(debug, "bug.stop", I18n.t("vise.bug_stop_desc"), function()
		return I18n.t("vise.bug_stop_row")
	end, function()
		local _, message = Report.stop()
		Menu.toast(message, 4.2)
	end)
	add_action(debug, "bug.send", I18n.t("vise.bug_send_desc"), function()
		return I18n.t("vise.bug_send_row")
	end, function()
		local _, message = Report.send()
		Menu.toast(message, 4.2)
	end)
	-- The bridge has no read-only row type. Omit callbacks so selecting a
	-- heading or a reading can never start recording or change a setting.
	local function reading(id, text)
		debug:add_action(id, text(), "", nil)
		table.insert(rows, { page = debug, id = id, kind = "live", text = text })
	end
	for _, group in Pages.debug_groups do
		reading("group." .. group.id, function() return "[" .. I18n.t(group.title) .. "]" end)
		for _, entry in group.readings do
			local key, label = entry[1], "row." .. entry[2]
			reading("live." .. key, function() return I18n.t(label) .. ": " .. Features.status(key) end)
		end
	end
end

local function build_about()
	local about = bridge:add_menu("cinecam.about", I18n.t("vise.about"), I18n.t("vise.about_desc"))
	add_action(about, "about.mod", I18n.t("about.tagline"), function()
		return I18n.t("vise.about_mod", Menu.version())
	end, function() end)
	-- The native bridge caps descriptions at 240 bytes. The full note is in F2.
	add_action(about, "about.author", I18n.t("about.bio"), function()
		return I18n.t("vise.about_author")
	end, function() end)
	add_action(about, "about.mkb", I18n.t("about.mkb"), function()
		return I18n.t("vise.about_mkb")
	end, function() end)
	add_action(about, "about.vise", I18n.t("vise.about_vise_desc"), function()
		return I18n.t("vise.about_vise")
	end, function() end)
	add_action(about, "about.disclaimer", I18n.t("about.vicecam"), function()
		return I18n.t("vise.about_vice")
	end, function() end)
	add_action(about, "about.fan", I18n.t("about.fan"), function()
		return I18n.t("vise.about_fan")
	end, function() end)
end

local function build_sync()
	bridge:sync(true)
end

STAGES = {
	build_camera_a,
	build_camera_b,
	build_effects,
	build_picture,
	build_drive,
	build_arrows,
	build_input,
	build_combat,
	build_saved,
	build_debug,
	build_about,
	build_sync,
}

local function build(MenuBridge)
	start_build(MenuBridge)
	for _, step in STAGES do
		step()
	end
end

local function open_bridge(): any
	local ok, MenuBridge = pcall(require, "menu_bridge")
	if not ok or type(MenuBridge) ~= "table" then
		status = I18n.t("vise.missing_bridge")
		return nil
	end
	if vise.menu == nil or vise.menu.sync == nil then
		status = I18n.t("vise.no_bridge")
		return nil
	end
	return MenuBridge
end

local function finish_build(ok: boolean, err: any)
	staging = false
	if not ok then
		bridge = nil
		status = I18n.t("vise.failed", tostring(err))
		vise.log("cinecam: VISE Menu pages not added: " .. tostring(err))
		return
	end
	status = I18n.t("vise.ok")
end

local function resume_build()
	local ok, err = pcall(function()
		stage += 1
		STAGES[stage]()
	end)
	if not ok or stage >= #STAGES then
		finish_build(ok, err)
	end
end

-- hooks.toggle_view(), hooks.open_overlay()
function ViseMenu.init(h)
	hooks = h or {}
	local MenuBridge = open_bridge()
	if MenuBridge == nil then
		return
	end
	staging = false
	local built, err = pcall(build, MenuBridge)
	finish_build(built, err)
end

-- Load stays cheap. Each tick adds the next VISE Menu page.
function ViseMenu.prepare(h)
	hooks = h or {}
	local MenuBridge = open_bridge()
	if MenuBridge == nil then
		return
	end
	local started, err = pcall(start_build, MenuBridge)
	if not started then
		finish_build(false, err)
		return
	end
	staging = true
	status = I18n.t("vise.ok")
end

function ViseMenu.tick(dt: number)
	if staging then
		resume_build()
		return
	end
	if bridge == nil then
		return
	end
	bridge:poll()
	sync_accum += dt
	for _, row in rows do
		if row.kind == "live" and sync_accum < SYNC_INTERVAL then continue end
		if row.kind == "toggle" then
			local on = Config.get(row.key) == true
			if row.key == "cam_look" and flight_look_locked() then
				on = false
			end
			row.page:set_toggle(row.id, on)
			if row.label_key ~= nil then
				row.page:set_label(row.id, I18n.t(row.label_key))
			end
		else
			row.page:set_label(row.id, row.text())
		end
	end
	if sync_accum >= SYNC_INTERVAL then
		sync_accum = 0
		if bridge:is_dirty() and not bridge:sync(false) then
			status = I18n.t("vise.refused")
		end
	end
end

function ViseMenu.status(): string
	return status
end

return ViseMenu
