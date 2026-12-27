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
local Profile = require("cinecam_profile")
local Report = require("cinecam_report")
local Scenarios = require("cinecam_scenarios")
local I18n = require("cinecam_i18n")

local ViseMenu = {}

local SYNC_INTERVAL = 0.25

local bridge: any = nil
local status = "not loaded"
local rows: { any } = {} -- { page, id, kind = "toggle" | "label", key?, text = () -> string, label_key? }
local sync_accum = 0.0
local hooks: { [string]: () -> () } = {}

local function flight_look_locked(): boolean
	local key = Presets.active_key()
	return key == "b:fly_drone" or key == "b:fly_drone_dyn" or key == "b:chopper_chase"
end

local function add_toggle(page, id: string, label_key: string, desc_key: string, key: string)
	page:add_toggle(id, I18n.t(label_key), I18n.t(desc_key), Config.get(key) == true, function(on: boolean)
		if key == "cam_look" and flight_look_locked() then
			return
		end
		Config.set(key, on)
	end)
	table.insert(rows, { page = page, id = id, kind = "toggle", key = key, label_key = label_key })
end

local function add_action(page, id: string, desc: string, text: () -> string, run: () -> ())
	page:add_action(id, text(), desc, run)
	table.insert(rows, { page = page, id = id, kind = "label", text = text })
end

local function add_number(page, key: string, label_key: string, desc_key: string)
	add_action(page, key .. ".down", I18n.t(desc_key), function()
		return I18n.t("vise.number", I18n.t(label_key), Config.format(key), "-")
	end, function()
		Config.step(key, -1)
	end)
	add_action(page, key .. ".up", I18n.t(desc_key), function()
		return I18n.t("vise.number", I18n.t(label_key), Config.format(key), "+")
	end, function()
		Config.step(key, 1)
	end)
end

local function add_color(page, key: string, label_key: string)
	add_action(page, key .. ".next", I18n.t("vise.color_cycle"), function()
		return I18n.t("vise.color", I18n.t(label_key), Menu.color_name(key))
	end, function()
		Menu.cycle_color(key, 1)
	end)
end

local function cycle_lang()
	local options = Config.schema("ui_lang").options
	local i = table.find(options, Config.get("ui_lang")) or 1
	Config.set("ui_lang", options[i % #options + 1])
end

local function build(MenuBridge)
	bridge = MenuBridge.new()
	rows = {}

	local camera = bridge:add_menu("cinecam.camera", I18n.t("vise.camera"), I18n.t("vise.camera_desc"))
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
	add_action(camera, "preset.next", I18n.t("vise.preset_desc"), function()
		return I18n.t("vise.preset_row", Presets.label())
	end, function()
		Presets.cycle(1)
	end)
	add_action(camera, "preset.save_user", I18n.t("vise.save_user_desc"), function()
		return if Presets.can_save() then I18n.t("vise.save_user", Presets.active_name() or I18n.t("preset.fallback")) else I18n.t("row.save_preset")
	end, function()
		Menu.begin_preset_save(false)
	end)
	add_toggle(camera, "cam_framing_only", "row.framing_only", "desc.framing_only", "cam_framing_only")
	add_action(camera, "preset.factory", I18n.t("desc.restore_factory"), function()
		return I18n.t("row.restore_factory")
	end, function()
		local _, message = Presets.restore_factory()
		Menu.toast(message)
	end)
	add_action(camera, "class.assign", I18n.t("desc.assign_class"), function()
		return I18n.t("vise.assign_row", Scenarios.label(Scenarios.current()), Presets.label())
	end, function()
		local key = Presets.active_key()
		if type(key) == "string" then
			Presets.assign_class(Scenarios.current(), key)
			Menu.toast(I18n.t("toast.class_assigned", Presets.label(), Scenarios.label(Scenarios.current())))
		end
	end)
	add_action(camera, "preset.reset", I18n.t("desc.reset_preset"), function()
		return I18n.t("row.reset_preset")
	end, function()
		local key = Presets.active_key()
		if type(key) == "string" then
			Presets.apply(key)
			Menu.toast(I18n.t("toast.preset_restored"))
		else
			Presets.reset_to_default()
			Menu.toast(I18n.t("toast.cinematic_restored"))
		end
	end)
	add_action(camera, "preset.new", I18n.t("vise.new_desc"), function()
		return I18n.t("row.save_as_new")
	end, function()
		Menu.begin_preset_save(true)
	end)
	add_action(camera, "preset.save", I18n.t("vise.save_to_desc"), function()
		return if Presets.can_save() then I18n.t("row.save_to", Presets.active_name() or I18n.t("preset.fallback")) else I18n.t("row.save_to_custom")
	end, function()
		local _, message = Presets.save_active()
		Menu.toast(message)
	end)
	add_action(camera, "preset.delete", I18n.t("desc.delete"), function()
		return if Presets.can_overwrite() then I18n.t("row.delete", Presets.active_name() or I18n.t("preset.fallback")) else I18n.t("row.delete_custom")
	end, function()
		local _, message = Presets.delete_active()
		Menu.toast(message)
	end)
	add_action(camera, "mode", I18n.t("vise.mode_desc"), function()
		return I18n.t("vise.mode_row", if Config.get("cam_mode") == "auto" then I18n.t("enum.auto") else I18n.t("enum.hotkey"))
	end, function()
		Config.set("cam_mode", if Config.get("cam_mode") == "auto" then "hotkey" else "auto")
	end)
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
	local function add_family_zoom(key: string, label_key: string, desc_key: string)
		add_action(camera, key, I18n.t(desc_key), function()
			return I18n.t("vise.family_row", I18n.t(label_key), I18n.t("enum." .. tostring(Config.get(key))))
		end, function()
			local options = Config.schema(key).options
			local i = table.find(options, Config.get(key)) or 1
			Config.set(key, options[i % #options + 1])
		end)
	end
	add_family_zoom("burnout_zoom_close", "row.burn_close", "desc.burn_close")
	add_family_zoom("burnout_zoom_mid", "row.burn_mid", "desc.burn_mid")
	add_family_zoom("burnout_zoom_far", "row.burn_far", "desc.burn_far")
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

	local effects = bridge:add_menu("cinecam.effects", I18n.t("vise.effects"), I18n.t("vise.effects_desc"))
	add_number(effects, "fx_strength", "row.fx_strength", "desc.fx_strength")
	add_number(effects, "speed_fov", "row.speed_fov", "desc.speed_fov")
	add_toggle(effects, "speed_rumble", "row.speed_rumble", "desc.speed_rumble", "speed_rumble")
	add_toggle(effects, "nos_enabled", "row.nitro", "vise.nitro_desc", "nos_enabled")
	add_number(effects, "nos_fov", "row.fov_punch", "vise.punch_desc")
	add_toggle(effects, "nos_kick", "row.kick", "vise.kick_desc", "nos_kick")
	add_toggle(effects, "nos_rumble", "vise.nitro_rumble", "desc.rumble", "nos_rumble")
	add_toggle(effects, "nos_streaks", "row.streaks", "desc.streaks", "nos_streaks")
	add_toggle(effects, "nos_wind", "row.wind", "desc.wind", "nos_wind")
	add_toggle(effects, "drift_enabled", "row.drift", "vise.drift_desc", "drift_enabled")
	add_number(effects, "drift_freedom", "row.drift_freedom", "desc.drift_freedom")

	local arrows = bridge:add_menu("cinecam.arrows", I18n.t("vise.arrows"), I18n.t("vise.arrows_desc"))
	add_toggle(arrows, "arrows_enabled", "row.arrows", "vise.arrows_on", "arrows_enabled")
	add_toggle(arrows, "road_enabled", "row.road", "desc.road", "road_enabled")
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
		return I18n.t("vise.units_row", if Config.get("units") == "metric" then I18n.t("enum.metric") else I18n.t("enum.imperial"))
	end, function()
		Config.set("units", if Config.get("units") == "metric" then "imperial" else "metric")
	end)
	add_action(arrows, "ui_theme", I18n.t("vise.theme_desc"), function()
		return I18n.t("vise.theme_row", I18n.t("enum." .. tostring(Config.get("ui_theme"))))
	end, function()
		local order = { "xmas", "newyear", "cinecam" }
		local i = table.find(order, Config.get("ui_theme")) or 1
		Config.set("ui_theme", order[i % #order + 1])
	end)

	local input = bridge:add_menu("cinecam.input", I18n.t("vise.input"), I18n.t("vise.input_desc"))
	add_action(input, "cam_input", I18n.t("desc.input_mode"), function()
		return I18n.t("vise.input_row", if Config.get("cam_input") == "mkb" then I18n.t("enum.mkb") else I18n.t("enum.controller"))
	end, function()
		Config.set("cam_input", if Config.get("cam_input") == "mkb" then "controller" else "mkb")
	end)
	add_action(input, "ui_lang", I18n.t("lang.desc"), function()
		return I18n.t("vise.lang_row", I18n.native(I18n.lang()))
	end, cycle_lang)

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
			Config.bind_label(Config.get("override_key"))
		)
	end, function()
		if hooks.open_overlay then
			hooks.open_overlay()
		end
	end)
	add_action(more, "reset_all", I18n.t("vise.reset_all_desc"), function()
		return I18n.t("vise.reset_all")
	end, function()
		Config.reset_all()
		Presets.reset_to_default()
		Scenarios.clear_pin()
		Menu.toast(I18n.t("toast.defaults"))
	end)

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
		local _, message = Profile.load()
		Menu.toast(message)
	end)
	add_action(saved, "profile.clear", I18n.t("desc.delete_saved"), function()
		return I18n.t("row.delete_saved")
	end, function()
		local _, message = Profile.clear()
		Menu.toast(message)
	end)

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

	local about = bridge:add_menu("cinecam.about", I18n.t("vise.about"), I18n.t("vise.about_desc"))
	add_action(about, "about.mod", I18n.t("about.tagline"), function()
		return I18n.t("vise.about_mod", Menu.version())
	end, function() end)
	add_action(about, "about.author", I18n.t("vise.about_author_desc"), function()
		return I18n.t("vise.about_author")
	end, function() end)
	add_action(about, "about.vise", I18n.t("vise.about_vise_desc"), function()
		return I18n.t("vise.about_vise")
	end, function() end)
	add_action(about, "about.disclaimer", I18n.t("vise.about_vice_desc"), function()
		return I18n.t("vise.about_vice")
	end, function() end)
	add_action(about, "about.mkb", I18n.t("about.mkb"), function()
		return I18n.t("vise.about_mkb")
	end, function() end)
	add_action(about, "about.fan", I18n.t("about.fan"), function()
		return I18n.t("vise.about_fan")
	end, function() end)

	bridge:sync(true)
end

-- hooks.toggle_view(), hooks.open_overlay()
function ViseMenu.init(h)
	hooks = h or {}
	local ok, MenuBridge = pcall(require, "menu_bridge")
	if not ok or type(MenuBridge) ~= "table" then
		status = I18n.t("vise.missing_bridge")
		return
	end
	if vise.menu == nil or vise.menu.sync == nil then
		status = I18n.t("vise.no_bridge")
		return
	end
	local built, err = pcall(build, MenuBridge)
	if not built then
		bridge = nil
		status = I18n.t("vise.failed", tostring(err))
		vise.log("cinecam: VISE Menu pages not added: " .. tostring(err))
		return
	end
	status = I18n.t("vise.ok")
end

function ViseMenu.tick(dt: number)
	if bridge == nil then
		return
	end
	bridge:poll()
	for _, row in rows do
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
	sync_accum += dt
	if bridge:is_dirty() and sync_accum >= SYNC_INTERVAL then
		sync_accum = 0
		if not bridge:sync(false) then
			status = I18n.t("vise.refused")
		end
	end
end

function ViseMenu.status(): string
	return status
end

return ViseMenu
