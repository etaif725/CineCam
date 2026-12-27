--!nonstrict
-- CineCam in-game menu. Header art, logo, version, tabs, toggles and sliders follow
-- the 2.0 mockup. Input is read in tick(); draw() only renders state. The VISE overlay
-- draws it when that HUD is live. The VISE UI kit draws it when VISE skipped the overlay.
-- Mouse, keyboard and controller all work.

local Config = require("cinecam_config")
local Presets = require("cinecam_presets")
local Profile = require("cinecam_profile")
local Report = require("cinecam_report")
local Scenarios = require("cinecam_scenarios")
local Hud = require("cinecam_hud")
local I18n = require("cinecam_i18n")

local Menu = {}
local release_game_input: () -> ()
local assign_at = 1

local VK_BACK, VK_RETURN, VK_ESCAPE = 0x08, 0x0D, 0x1B
local VK_LEFT, VK_UP, VK_RIGHT, VK_DOWN = 0x25, 0x26, 0x27, 0x28
local VK_LBUTTON, VK_RBUTTON = 0x01, 0x02
local VK_SHIFT, VK_LSHIFT, VK_RSHIFT = 0x10, 0xA0, 0xA1
local VK_CONTROL, VK_LCONTROL, VK_RCONTROL = 0x11, 0xA2, 0xA3
local REPEAT_DELAY, REPEAT_RATE = 0.35, 0.06
local CAPTURE_TIMEOUT = 8.0
local MAX_ROWS = 13
local CHANNEL_STEP = 5
local CURSOR_GAIN = 720
local CAM_CURSOR_GAIN = 420
local INPUT_LOOK_LR, INPUT_LOOK_UD = 0xA987235F, 0xD2047988
local INPUT_CURSOR_X, INPUT_CURSOR_Y = 0xD6C4ECDC, 0xE4130778
local INPUT_CURSOR_SCROLL_UP, INPUT_CURSOR_SCROLL_DOWN = 0x62800C92, 0x8BDE7443
local ROT_ORDER = 2

local PAD_BUTTONS = {
	"A", "B", "X", "Y", "LB", "RB", "LT", "RT", "LS", "RS", "START", "BACK", "SHARE",
	"DPAD_UP", "DPAD_DOWN", "DPAD_LEFT", "DPAD_RIGHT",
}

local function rgba(r: number, g: number, b: number, a: number?): { number }
	return { r / 255, g / 255, b / 255, (a or 255) / 255 }
end

local THEMES = {
	xmas = {
		panel = rgba(10, 28, 18, 236),
		panel_bottom = rgba(6, 18, 12, 242),
		accent = rgba(220, 38, 48),
		accent_dim = rgba(220, 38, 48, 120),
		text = rgba(244, 246, 242, 245),
		muted = rgba(176, 196, 180, 210),
		sel = rgba(220, 38, 48, 70),
		toggle = rgba(220, 38, 48),
		track = rgba(255, 255, 255, 40),
		logo = "cinecam_ui/CineCam_xmas_logo.png",
		banner = "cinecam_ui/CineCam_xmas_banner.png",
	},
	cinecam = {
		panel = rgba(28, 14, 35, 250),
		panel_bottom = rgba(15, 10, 22, 250),
		accent = rgba(255, 46, 166),
		accent_dim = rgba(255, 46, 166, 120),
		text = rgba(248, 242, 250, 245),
		muted = rgba(189, 170, 199, 210),
		sel = rgba(89, 25, 64, 180),
		toggle = rgba(255, 92, 186),
		track = rgba(255, 255, 255, 40),
		logo = "cinecam_ui/CineCam_logo.png",
		banner = "cinecam_ui/CineCam_banner.png",
	},
	newyear = {
		panel = rgba(9, 24, 45, 245),
		panel_bottom = rgba(3, 9, 27, 250),
		accent = rgba(255, 200, 102),
		accent_dim = rgba(255, 200, 102, 120),
		text = rgba(244, 246, 242, 245),
		muted = rgba(189, 206, 228, 210),
		sel = rgba(234, 166, 56, 64),
		toggle = rgba(223, 162, 60),
		track = rgba(255, 255, 255, 40),
		logo = "cinecam_ui/CineCam_ny_logo.png",
		banner = "cinecam_ui/CineCam_ny_banner.png",
	},
}

local SHADOW = rgba(0, 0, 0, 72)
local TEXT_WHITE = rgba(255, 255, 255)

local COLOR_KEYS = { "mission_color", "waypoint_color" }
local HOTKEY_KEYS = { "menu_key", "cam_key", "override_key" }
local BURN_KEYS = { "burnout_zoom_close", "burnout_zoom_mid", "burnout_zoom_far" }

local version_label = "2.1.2"

local function version_text(): string
	local v = version_label
	if string.sub(v, 1, 1) == "V" or string.sub(v, 1, 1) == "v" then
		v = string.sub(v, 2)
	end
	return "V" .. v
end

local TABS = {
	{ id = "camera", label_key = "tab.camera" },
	{ id = "navigation", label_key = "tab.navigation" },
	{ id = "presets", label_key = "tab.presets" },
	{ id = "more", label_key = "tab.more" },
}

local function shown_label(item): string
	if item.label_fn ~= nil then
		return item.label_fn()
	end
	if item.label_key ~= nil then
		return I18n.t(item.label_key)
	end
	return item.label or ""
end

local function shown_desc(item): string?
	if item.desc_key ~= nil then
		return I18n.t(item.desc_key)
	end
	return item.desc
end

local function enum_shown(item, value: any): string
	if item.key == "ui_lang" then
		return I18n.native(tostring(value))
	end
	local key = "enum." .. tostring(value)
	local text = I18n.t(key)
	if text ~= key then
		return text
	end
	if item.names ~= nil and item.names[value] ~= nil then
		return item.names[value]
	end
	return tostring(value)
end

local function category_items()
	return {
		{ kind = "preset_cycle", label_key = "row.named_preset", desc_key = "desc.named_preset" },
		{ kind = "toggle", label_key = "row.override", key = "override_enabled", desc_key = "desc.override" },
		{ kind = "override_cycle", label_key = "row.forced_preset", desc_key = "desc.forced_preset" },
		{ kind = "action", label_key = "row.save_as_new", action = "preset_new", desc_key = "desc.save_as_new" },
		{
			kind = "action",
			action = "preset_save",
			label_fn = function()
				return if Presets.can_save() then I18n.t("row.save_to", Presets.active_name() or I18n.t("preset.fallback")) else I18n.t("row.save_to_custom")
			end,
			desc_key = "desc.save_to",
		},
		{ kind = "class_assign", label_key = "row.assign_class", desc_key = "desc.assign_class" },
		{ kind = "action", label_key = "row.clear_class", action = "class_clear", desc_key = "desc.clear_class" },
		{ kind = "action", label_key = "row.restore_factory", action = "preset_factory", desc_key = "desc.restore_factory" },
		{
			kind = "action",
			action = "preset_rename",
			label_fn = function()
				return if Presets.can_overwrite() then I18n.t("row.rename", Presets.active_name() or I18n.t("preset.fallback")) else I18n.t("row.rename_custom")
			end,
			desc_key = "desc.rename",
		},
		{
			kind = "action",
			action = "preset_delete",
			label_fn = function()
				return if Presets.can_overwrite() then I18n.t("row.delete", Presets.active_name() or I18n.t("preset.fallback")) else I18n.t("row.delete_custom")
			end,
			desc_key = "desc.delete",
		},
	}
end

local PAGES = {
	camera = {
		title_key = "page.camera",
		tab = "camera",
		items = {
			{ kind = "toggle", label_key = "row.cam_enabled", key = "cam_enabled", desc_key = "desc.cam_enabled" },
			{ kind = "info", label_key = "row.body", info = "category", desc_key = "desc.body" },
			{ kind = "pin", label_key = "row.pin", desc_key = "desc.pin" },
			{ kind = "preset_cycle", label_key = "row.preset", desc_key = "desc.preset" },
			{ kind = "number", label_key = "row.distance", key = "cam_distance", desc_key = "desc.distance" },
			{ kind = "number", label_key = "row.height", key = "cam_height", desc_key = "desc.height" },
			{ kind = "number", label_key = "row.side", key = "cam_side", desc_key = "desc.side" },
			{ kind = "number", label_key = "row.pitch", key = "cam_pitch", desc_key = "desc.pitch" },
			{ kind = "number", label_key = "row.fov", key = "cam_fov", desc_key = "desc.fov" },
			{ kind = "number", label_key = "row.follow", key = "cam_smoothing", desc_key = "desc.follow" },
			{ kind = "action", label_key = "row.reset_preset", action = "preset_reset", desc_key = "desc.reset_preset" },
			{ kind = "action", label_key = "row.save_preset", action = "preset_save_user", desc_key = "desc.save_preset" },
			{ kind = "page", label_key = "row.more_options", page = "more", desc_key = "desc.more_options" },
		},
	},
	navigation = {
		title_key = "page.navigation",
		tab = "navigation",
		items = {
			{ kind = "toggle", label_key = "row.arrows", key = "arrows_enabled", desc_key = "desc.arrows" },
			{ kind = "toggle", label_key = "row.road", key = "road_enabled", desc_key = "desc.road" },
			{ kind = "color", label_key = "row.mission_color", key = "mission_color", desc_key = "desc.mission_color" },
			{ kind = "color", label_key = "row.waypoint_color", key = "waypoint_color", desc_key = "desc.waypoint_color" },
			{ kind = "number", label_key = "row.brightness", key = "arrow_opacity", desc_key = "desc.brightness" },
			{ kind = "number", label_key = "row.arrow_count", key = "arrow_count", desc_key = "desc.arrow_count" },
			{ kind = "number", label_key = "row.glow", key = "glow", desc_key = "desc.glow" },
			{ kind = "number", label_key = "row.road_opacity", key = "road_opacity", desc_key = "desc.road_opacity" },
			{ kind = "number", label_key = "row.appear", key = "show_distance", desc_key = "desc.appear" },
			{ kind = "number", label_key = "row.fade", key = "fade_distance", desc_key = "desc.fade" },
			{ kind = "number", label_key = "row.hide", key = "hide_distance", desc_key = "desc.hide" },
			{ kind = "page", label_key = "row.custom_colors", page = "colors", desc_key = "desc.custom_colors" },
		},
	},
	presets = {
		title_key = "page.presets",
		tab = "presets",
		items = category_items(),
	},
	more = {
		title_key = "page.more",
		tab = "more",
		items = {
			{ kind = "enum", label_key = "lang.label", key = "ui_lang", desc_key = "lang.desc" },
			{ kind = "enum", label_key = "row.theme", key = "ui_theme", desc_key = "desc.theme" },
			{ kind = "enum", label_key = "row.units", key = "units", desc_key = "desc.units" },
			{ kind = "page", label_key = "row.camera_extras", page = "camera_extras", desc_key = "desc.camera_extras" },
			{ kind = "page", label_key = "row.input", page = "input", desc_key = "desc.input" },
			{ kind = "page", label_key = "row.effects", page = "effects", desc_key = "desc.effects" },
			{ kind = "page", label_key = "row.combat", page = "combat", desc_key = "desc.combat" },
			{ kind = "page", label_key = "row.hotkeys", page = "hotkeys", desc_key = "desc.hotkeys" },
			{ kind = "page", label_key = "row.saved", page = "saved", desc_key = "desc.saved" },
			{ kind = "page", label_key = "row.about", page = "about", desc_key = "desc.about" },
			{ kind = "page", label_key = "row.debug", page = "debug", desc_key = "desc.debug" },
			{ kind = "action", label_key = "row.close", action = "close", desc_key = "desc.close" },
		},
	},
	input = {
		title_key = "page.input",
		tab = "more",
		items = {
			{ kind = "enum", label_key = "row.input_mode", key = "cam_input", desc_key = "desc.input_mode" },
			{ kind = "enum", label_key = "lang.label", key = "ui_lang", desc_key = "lang.desc" },
		},
	},
	camera_extras = {
		title_key = "page.camera_extras",
		tab = "more",
		items = {
			{ kind = "enum", label_key = "row.mode", key = "cam_mode", desc_key = "desc.mode" },
			{ kind = "toggle", label_key = "row.garage", key = "garage_off", desc_key = "desc.garage" },
			{ kind = "toggle", label_key = "row.passenger", key = "passenger_cam", desc_key = "desc.passenger" },
			{ kind = "toggle", label_key = "row.reverse", key = "cam_reverse_flip", desc_key = "desc.reverse" },
			{ kind = "toggle", label_key = "row.collision", key = "cam_collision", desc_key = "desc.collision" },
			{ kind = "toggle", label_key = "row.look", key = "cam_look", desc_key = "desc.look" },
			{ kind = "toggle", label_key = "row.framing_only", key = "cam_framing_only", desc_key = "desc.framing_only" },
			{ kind = "enum", label_key = "row.autocenter", key = "cam_autocenter", desc_key = "desc.autocenter" },
			{ kind = "toggle", label_key = "row.drone_zoom", key = "drone_autozoom", desc_key = "desc.drone_zoom" },
			{ kind = "number", label_key = "row.drone_in", key = "drone_fov_min", desc_key = "desc.drone_in" },
			{ kind = "number", label_key = "row.drone_out", key = "drone_fov_max", desc_key = "desc.drone_out" },
			{ kind = "enum", label_key = "row.burn_close", key = "burnout_zoom_close", desc_key = "desc.burn_close" },
			{ kind = "enum", label_key = "row.burn_mid", key = "burnout_zoom_mid", desc_key = "desc.burn_mid" },
			{ kind = "enum", label_key = "row.burn_far", key = "burnout_zoom_far", desc_key = "desc.burn_far" },
			{ kind = "action", label_key = "row.burn_reset", action = "reset", keys = BURN_KEYS, desc_key = "desc.burn_reset" },
			{ kind = "toggle", label_key = "row.drunk", key = "drunk_enabled", desc_key = "desc.drunk" },
			{ kind = "number", label_key = "row.intensity", key = "drunk_intensity", desc_key = "desc.intensity" },
			{ kind = "number", label_key = "row.sway", key = "drunk_speed", desc_key = "desc.sway" },
		},
	},
	effects = {
		title_key = "page.effects",
		tab = "more",
		items = {
			{ kind = "number", label_key = "row.fx_strength", key = "fx_strength", desc_key = "desc.fx_strength" },
			{ kind = "number", label_key = "row.speed_fov", key = "speed_fov", desc_key = "desc.speed_fov" },
			{ kind = "toggle", label_key = "row.speed_rumble", key = "speed_rumble", desc_key = "desc.speed_rumble" },
			{ kind = "toggle", label_key = "row.nitro", key = "nos_enabled", desc_key = "desc.nitro" },
			{ kind = "number", label_key = "row.fov_punch", key = "nos_fov", desc_key = "desc.fov_punch" },
			{ kind = "toggle", label_key = "row.kick", key = "nos_kick", desc_key = "desc.kick" },
			{ kind = "toggle", label_key = "row.rumble", key = "nos_rumble", desc_key = "desc.rumble" },
			{ kind = "toggle", label_key = "row.streaks", key = "nos_streaks", desc_key = "desc.streaks" },
			{ kind = "toggle", label_key = "row.wind", key = "nos_wind", desc_key = "desc.wind" },
			{ kind = "toggle", label_key = "row.drift", key = "drift_enabled", desc_key = "desc.drift" },
			{ kind = "number", label_key = "row.drift_freedom", key = "drift_freedom", desc_key = "desc.drift_freedom" },
		},
	},
	colors = {
		title_key = "page.colors",
		tab = "navigation",
		items = {
			{ kind = "color", label_key = "row.mission_preset", key = "mission_color", desc_key = "desc.color_cycle" },
			{ kind = "channel", label_key = "row.mission_red", key = "mission_color", channel = 1, desc_key = "desc.channel" },
			{ kind = "channel", label_key = "row.mission_green", key = "mission_color", channel = 2, desc_key = "desc.channel" },
			{ kind = "channel", label_key = "row.mission_blue", key = "mission_color", channel = 3, desc_key = "desc.channel" },
			{ kind = "hex", label_key = "row.mission_hex", key = "mission_color", desc_key = "desc.mission_hex" },
			{ kind = "color", label_key = "row.waypoint_preset", key = "waypoint_color", desc_key = "desc.color_cycle" },
			{ kind = "channel", label_key = "row.waypoint_red", key = "waypoint_color", channel = 1, desc_key = "desc.channel" },
			{ kind = "channel", label_key = "row.waypoint_green", key = "waypoint_color", channel = 2, desc_key = "desc.channel" },
			{ kind = "channel", label_key = "row.waypoint_blue", key = "waypoint_color", channel = 3, desc_key = "desc.channel" },
			{ kind = "hex", label_key = "row.waypoint_hex", key = "waypoint_color", desc_key = "desc.waypoint_hex" },
			{ kind = "action", label_key = "row.reset_colors", action = "reset", keys = COLOR_KEYS, desc_key = "desc.reset_colors" },
		},
	},
	combat = {
		title_key = "page.combat",
		tab = "more",
		items = {
			{ kind = "toggle", label_key = "row.handoff", key = "combat_handoff", desc_key = "desc.handoff" },
			{ kind = "toggle", label_key = "row.hide_arrows", key = "combat_hide_arrows", desc_key = "desc.hide_arrows" },
			{ kind = "number", label_key = "row.blend", key = "blend_seconds", desc_key = "desc.blend" },
			{ kind = "number", label_key = "row.return_delay", key = "return_delay", desc_key = "desc.return_delay" },
			{ kind = "toggle", label_key = "row.aim_intent", key = "aim_key_enabled", desc_key = "desc.aim_intent" },
			{ kind = "bind", label_key = "row.aim_key", key = "aim_key", desc_key = "desc.aim_key" },
		},
	},
	hotkeys = {
		title_key = "page.hotkeys",
		tab = "more",
		items = {
			{ kind = "bind", label_key = "row.open_menu", key = "menu_key", desc_key = "desc.open_menu" },
			{ kind = "bind", label_key = "row.toggle_cam", key = "cam_key", desc_key = "desc.toggle_cam" },
			{ kind = "bind", label_key = "row.override_key", key = "override_key", desc_key = "desc.override_key" },
			{ kind = "action", label_key = "row.reset_hotkeys", action = "reset", keys = HOTKEY_KEYS, desc_key = "desc.reset_hotkeys" },
			{ kind = "info", label_key = "row.vise_menu", info = "vise_menu" },
		},
	},
	saved = {
		title_key = "page.saved",
		tab = "more",
		items = {
			{ kind = "action", label_key = "row.save_settings", action = "profile_save", desc_key = "desc.save_settings" },
			{ kind = "toggle", label_key = "row.autoload", key = "profile_autoload", desc_key = "desc.autoload" },
			{ kind = "action", label_key = "row.load_now", action = "profile_load", desc_key = "desc.load_now" },
			{ kind = "action", label_key = "row.delete_saved", action = "profile_clear", desc_key = "desc.delete_saved" },
			{ kind = "info", label_key = "row.saved_info", info = "profile" },
		},
	},
	about = {
		title_key = "page.about",
		tab = "more",
		credits = true,
		items = {},
	},
	debug = {
		title_key = "page.debug",
		tab = "more",
		wide = true,
		items = {
			{ kind = "info", label_key = "row.debug_camera", info = "camera" },
			{ kind = "info", label_key = "row.debug_collision", info = "collision" },
			{ kind = "toggle", label_key = "row.foliage", key = "cam_probe_foliage", desc_key = "desc.foliage" },
			{ kind = "info", label_key = "row.debug_keys", info = "keys" },
			{ kind = "info", label_key = "row.debug_motion", info = "motion" },
			{ kind = "info", label_key = "row.debug_fx", info = "fx" },
			{ kind = "info", label_key = "row.debug_combat", info = "combat" },
			{ kind = "info", label_key = "row.debug_scene", info = "scene" },
			{ kind = "info", label_key = "row.debug_route", info = "route" },
			{ kind = "info", label_key = "row.debug_turn", info = "turn" },
			{ kind = "info", label_key = "row.debug_road", info = "road" },
			{ kind = "info", label_key = "row.debug_objects", info = "objects" },
			{ kind = "info", label_key = "row.debug_projection", info = "projection" },
			{ kind = "info", label_key = "row.debug_raster", info = "raster" },
			{ kind = "info", label_key = "row.debug_vise", info = "vise_menu" },
			{ kind = "info", label_key = "row.bug_status", info = "report" },
			{ kind = "action", label_key = "row.bug_report", action = "bug_record", desc_key = "desc.bug_report" },
			{ kind = "action", label_key = "row.bug_stop", action = "bug_stop", desc_key = "desc.bug_stop" },
			{ kind = "action", label_key = "row.bug_send", action = "bug_send", desc_key = "desc.bug_send" },
		},
	},
}

local open = false
local page = "camera"
local tab = "camera"
local stack: { { page: string, sel: number } } = {}
local sel = 1
local scroll = 0
local on_tabs = false
local capture: any = nil
local typing: any = nil
local toast_text: string? = nil
local toast_until = 0.0
local clock = 0.0
local held: { [string]: any } = {}
local stick = { up = false, down = false, left = false, right = false }
local info: { [string]: () -> string } = {}

local mouse = {
	x = 0.0,
	y = 0.0,
	visible = false,
	moved = false,
	os = false,
	last_cx = nil :: number?,
	last_cy = nil :: number?,
	raw_cx = nil :: number?,
	raw_cy = nil :: number?,
	gp_yaw = nil :: number?,
	gp_pitch = nil :: number?,
	logged = false,
	drag = nil :: any,
}
local hit: any = nil
local view_w, view_h = 0.0, 0.0

local function theme()
	local key = Config.get("ui_theme")
	if key == "vicecam" then
		key = "cinecam"
	end
	return THEMES[key] or THEMES.xmas
end

local function selectable(item): boolean
	return item.kind ~= "info" and item.kind ~= "header"
end

local function first_selectable(items): number
	for i, item in items do
		if selectable(item) then
			return i
		end
	end
	return 0
end

local function tab_index(id: string): number
	for i, t in TABS do
		if t.id == id then
			return i
		end
	end
	return 1
end

local function go(page_name: string)
	page = page_name
	local pg = PAGES[page]
	tab = if pg ~= nil and pg.tab ~= nil then pg.tab else tab
	sel = first_selectable(pg.items)
	scroll = 0
	on_tabs = false
end

function Menu.toast(text: string, seconds: number?)
	toast_text = text
	toast_until = clock + (seconds or 1.6)
end

function Menu.set_info(name: string, fn: () -> string)
	info[name] = fn
end

function Menu.set_version(text: string)
	if type(text) == "string" and text ~= "" then
		version_label = text
	end
end

function Menu.version(): string
	return version_text()
end

function Menu.is_open(): boolean
	return open
end

function Menu.capturing(): boolean
	return capture ~= nil or typing ~= nil
end

local function reset_mouse()
	mouse.x, mouse.y = 0, 0
	mouse.visible = false
	mouse.moved = false
	mouse.os = false
	mouse.last_cx, mouse.last_cy = nil, nil
	mouse.raw_cx, mouse.raw_cy = nil, nil
	mouse.gp_yaw, mouse.gp_pitch = nil, nil
	mouse.logged = false
	mouse.drag = nil
end

function Menu.close(before_input: boolean?)
	open = false
	capture = nil
	typing = nil
	table.clear(held)
	stick.up, stick.down, stick.left, stick.right = false, false, false, false
	on_tabs = false
	reset_mouse()
	hit = nil
	-- A stunt can close the menu before it disabled anything this frame.
	-- Re-enabling actions then would override the game's own restrictions.
	if not before_input then
		release_game_input()
	end
end

-- Opens the menu on a page (used by the VISE Menu pages for key rebinding).
function Menu.open(page_name: string?)
	open = true
	typing = nil
	reset_mouse()
	table.clear(stack)
	go("camera")
	if page_name ~= nil and page_name ~= "camera" and page_name ~= "root" and PAGES[page_name] ~= nil then
		table.insert(stack, { page = "camera", sel = sel })
		go(page_name)
	elseif page_name == "hotkeys" then
		table.insert(stack, { page = "more", sel = 1 })
		go("hotkeys")
	end
end

local function repeating(name: string, down: boolean, dt: number, rate_scale: number?): boolean
	local h = held[name]
	if not down then
		held[name] = nil
		return false
	end
	if h == nil then
		held[name] = { t = 0, next = REPEAT_DELAY }
		return true
	end
	h.t += dt
	if h.t >= h.next then
		h.next += REPEAT_RATE * (rate_scale or 1)
		return true
	end
	return false
end

local STICK_ON, STICK_OFF = 0.55, 0.35
local STICK_FAST, STICK_FAST_SCALE = 0.92, 0.5

local function axis(name: string): number
	local input = vise.input
	if input.pad_axis == nil then
		return 0
	end
	local ok, v = pcall(input.pad_axis, name)
	return if ok and type(v) == "number" and v - v == 0 then v else 0
end

local function stick_axis(left_name: string, right_name: string): number
	local a, b = axis(left_name), axis(right_name)
	return if math.abs(a) >= math.abs(b) then a else b
end

local function mkb_menu(): boolean
	return Config.get("cam_input") == "mkb"
end

local function read_stick(): (number, number)
	-- MKB mouse look arrives on the virtual right stick. That stick moves the pointer.
	local x, y
	if mkb_menu() then
		x, y = axis("LX"), axis("LY")
	else
		x, y = stick_axis("LX", "RX"), stick_axis("LY", "RY")
	end
	local function engage(dir: string, value: number)
		stick[dir] = if stick[dir] then value > STICK_OFF else value > STICK_ON
	end
	local vertical = math.abs(y) >= math.abs(x)
	engage("up", if vertical then y else 0)
	engage("down", if vertical then -y else 0)
	engage("left", if vertical then 0 else -x)
	engage("right", if vertical then 0 else x)
	return x, y
end

function Menu.stick_active(): boolean
	return open and (stick.up or stick.down or stick.left or stick.right)
end

local function channel_values(key: string): (number, number, number)
	local r, g, b = Config.parse_hex(Config.get(key))
	return r or 255, g or 255, b or 255
end

function Menu.cycle_color(key: string, dir: number)
	local presets = Config.PRESETS
	local i = Config.preset_index(Config.get(key))
	local nxt
	if i == nil then
		nxt = if dir > 0 then 1 else #presets
	else
		nxt = (i - 1 + dir) % #presets + 1
	end
	Config.set(key, presets[nxt].hex)
end

function Menu.color_name(key: string): string
	local i = Config.preset_index(Config.get(key))
	if i == nil then
		return I18n.t("color.custom")
	end
	local keys = { "color.barbie", "color.light_blue", "color.coil", "color.white", "color.cyan", "color.lime", "color.orange", "color.red", "color.purple", "color.gold" }
	return I18n.t(keys[i] or "color.custom")
end

local function cycle_named(dir: number): string
	return Presets.cycle(dir)
end

local function flight_look_locked(): boolean
	local key = Presets.active_key()
	return key == "b:fly_drone" or key == "b:fly_drone_dyn" or key == "b:chopper_chase"
end

local function adjust(item, dir: number)
	local key = item.key
	if item.kind == "toggle" then
		if key == "cam_look" and flight_look_locked() then
			return
		end
		if key == "override_enabled" then
			local _, message = Presets.toggle_override()
			Menu.toast(message)
			return
		end
		Config.set(key, not Config.get(key))
	elseif item.kind == "enum" then
		local options = Config.schema(key).options
		local i = table.find(options, Config.get(key)) or 1
		Config.set(key, options[(i - 1 + dir) % #options + 1])
	elseif item.kind == "number" then
		Config.step(key, dir)
	elseif item.kind == "preset_cycle" then
		cycle_named(dir)
	elseif item.kind == "override_cycle" then
		Presets.cycle_override(dir)
	elseif item.kind == "pin" then
		Scenarios.cycle_pin(dir)
	elseif item.kind == "class_assign" then
		local ids = Scenarios.vehicle_ids()
		assign_at = (assign_at - 1 + dir) % #ids + 1
	elseif item.kind == "color" then
		Menu.cycle_color(key, dir)
	elseif item.kind == "channel" then
		local c = { channel_values(key) }
		c[item.channel] = math.clamp(c[item.channel] + dir * CHANNEL_STEP, 0, 255)
		Config.set(key, Config.to_hex(c[1], c[2], c[3]))
	end
end

local function activate(item)
	if item.kind == "page" then
		table.insert(stack, { page = page, sel = sel })
		go(item.page)
	elseif item.kind == "class_assign" then
		local ids = Scenarios.vehicle_ids()
		local key = Presets.active_key()
		if type(key) == "string" then
			Presets.assign_class(ids[assign_at], key)
			Menu.toast(I18n.t("toast.class_assigned", Presets.label(), Scenarios.label(ids[assign_at])))
		end
	elseif item.kind == "action" then
		if item.action == "close" then
			Menu.close()
		elseif item.action == "reset" then
			for _, key in item.keys do
				Config.reset(key)
			end
			Menu.toast(I18n.t("toast.reset_defaults"))
		elseif item.action == "preset_new" then
			Menu.begin_preset_name("new")
		elseif item.action == "preset_save" then
			local _, message = Presets.save_active()
			Menu.toast(message)
		elseif item.action == "preset_factory" then
			local _, message = Presets.restore_factory()
			Menu.toast(message)
		elseif item.action == "class_clear" then
			local ids = Scenarios.vehicle_ids()
			Presets.clear_class(ids[assign_at])
			Menu.toast(I18n.t("toast.class_cleared", Scenarios.label(ids[assign_at])))
		elseif item.action == "preset_rename" then
			Menu.begin_preset_name("rename")
		elseif item.action == "preset_delete" then
			local _, message = Presets.delete_active()
			Menu.toast(message)
		elseif item.action == "preset_save_user" then
			Menu.begin_preset_name("new")
		elseif item.action == "preset_reset" then
			local key = Presets.active_key()
			if type(key) == "string" then
				Presets.apply(key)
				Menu.toast(I18n.t("toast.preset_restored"))
			else
				Presets.reset_to_default()
				Menu.toast(I18n.t("toast.cinematic_restored"))
			end
		elseif item.action == "profile_save" then
			local _, message = Profile.save()
			Menu.toast(message)
		elseif item.action == "profile_load" then
			local _, message = Profile.load()
			Menu.toast(message)
		elseif item.action == "profile_clear" then
			local _, message = Profile.clear()
			Menu.toast(message)
		elseif item.action == "bug_record" or item.action == "bug_stop" or item.action == "bug_send" then
			local run = if item.action == "bug_record" then Report.start elseif item.action == "bug_stop" then Report.stop else Report.send
			local _, message = run()
			Menu.toast(message, 4.2)
		end
	elseif item.kind == "bind" then
		capture = { key = item.key, stage = "release", started = clock }
	elseif item.kind == "hex" then
		Menu.begin_hex(item.key)
	elseif item.kind == "toggle" or item.kind == "enum" or item.kind == "color" or item.kind == "preset_cycle" or item.kind == "override_cycle" or item.kind == "pin" then
		adjust(item, 1)
	end
end

local function back()
	local top = table.remove(stack)
	if top == nil then
		Menu.close()
		return
	end
	page = top.page
	sel = top.sel
	local pg = PAGES[page]
	tab = if pg ~= nil and pg.tab ~= nil then pg.tab else tab
	on_tabs = false
end

local function any_input_down(): boolean
	for vk = 1, 254 do
		if vise.input.is_key_down(vk) then
			return true
		end
	end
	for _, name in PAD_BUTTONS do
		if vise.input.pad_is_down(name) then
			return true
		end
	end
	return false
end

local function run_capture()
	if clock - capture.started > CAPTURE_TIMEOUT then
		capture = nil
		Menu.toast(I18n.t("toast.rebind_timeout"))
		return
	end
	if capture.stage == "release" then
		if not any_input_down() then
			capture.stage = "listen"
		end
		return
	end
	if vise.input.is_key_down(VK_ESCAPE) then
		capture = nil
		Menu.toast(I18n.t("toast.rebind_cancel"))
		return
	end
	local bind = nil
	for vk = 1, 254 do
		if vk ~= VK_ESCAPE and vise.input.is_key_down(vk) then
			bind = { kind = "key", code = vk }
			break
		end
	end
	if bind == nil then
		for _, name in PAD_BUTTONS do
			if vise.input.pad_is_down(name) then
				bind = { kind = "pad", name = name }
				break
			end
		end
	end
	if bind ~= nil then
		local key = capture.key
		capture = nil
		if key == "override_key" and bind.kind ~= "key" then
			Menu.toast(I18n.t("toast.override_keyboard"))
		else
			Config.set(key, bind)
			Menu.toast(I18n.t("toast.bound", Config.bind_label(bind)))
		end
		held["capture"] = true
	end
end

local MENU_PADS = { 0, 1, 2 }
local MENU_ACTIONS = {
	0x4CF871D0, 0xD2EE3B1E, 0x82196002, 0x3ABBE990, 0xD25EFDCD, 0xDC264018, 0xDD833287,
	0x1036A436, 0xC870B7ED, 0xF1301666, 0x73846677, 0x580C4473, 0x0F39B3D4, 0xCEE12B50,
	0x6319DB71, 0x05CA7C52, 0xA65EBAB4, 0xDEB34313, 0xC7B5340A, 0x156F7119, 0xFB56DD5B,
	0x091178D0, 0x911CB09E, 0x4403F97F, 0xAD7FCC5B, 0x65F9EC5B, 0x0DC15ADD, 0xB1DA5574,
	0x1AF81D9E, 0x82A9B758, 0x22E0F7E7, 0x9785CE13, 0x4915AC0A, 0x972F8D1E, 0xAC4BD4F1,
	0x1F6D95E5, 0x7F8D09B8, 0xD3D76761, 0xEB707BE1, 0xDE471B4D, 0x018CD0E4, 0x0A0065F5,
	0xD5503817, 0x9CFBEBA6, 0xB73BCA77, 0xD9D0E1C0, 0xDB096B85, 0xCEFD9220, 0xFEFAB9B4,
	0x4D8FB4C1, 0xFDA83190, 0xF1E2852C, 0x8A81C00C, 0xDEBD7EF6, 0x16D73E1D, 0x9DF54706,
	0x97A8FD98, 0xA987235F, 0xD2047988,
	0x07CE1E61, 0xF84FA74F, 0x0283C582, 0xF4330038, 0xD7CAFCEF, 0xF1C341BA,
	0x5B9FD4E2, 0x6E1F639B, 0x65D24C98, 0x63A0D258, 0x39CCABD5,
	0x7232BAB3, 0x084DFF95, 0x31589AD1, 0xBD143FC6, 0x3C8AB570, 0x56F84EA0,
	0x876B3361, 0xE67E1E57, 0x6280BA1A, 0x0F4E369F, 0xFE0FE518, 0x1D71D7AA,
	0x24E94299, 0xD28C446F, 0xF5B2CEFB, 0x627C4619, 0xD7991F74, 0x7D51DE24,
	0x469CE271, 0xFD8D64A7, 0xF03EE151, 0x585E942D, 0xF8CBAFB5, 0x3E7CF9A4,
	0xAA56B926, 0x3CF77E69, 0xC7083798, 0xC61611E6, 0xEE2804D0, 0x27AD4433,
	0x889A626F, 0x0C97BAC7, 0x5572F386, 0xE30CD707, 0xDE794E3E, 0xE6360A8E,
	0x8FFC75D6, 0xCAE9B017, 0x9959A6F0, 0xB6F3E4FE, 0x482560EE, 0x080B8809,
	0xC70843F0, 0x8601EC91, 0xE31C6A41, 0x9D2AEA88, 0x27568539, 0xD82E0BD2,
	0x4A903C11, 0x63424080, 0x91D96701, 0x4AA1560E, 0x4D83147C, 0xA41411B6,
	0xF59534E2, 0xC915F4CC,
}
local menu_input_warned = false

release_game_input = function()
	local native = vise.native
	if native == nil or native.call == nil then
		return
	end
	-- DISABLE_CONTROL_ACTION lasts for the rest of the frame. Closing the menu has to
	-- give look, driving and the mouse back on that same tick, or the game keeps the
	-- stick fallback after F2.
	for _, pad in MENU_PADS do
		for _, action in MENU_ACTIONS do
			pcall(native.call, "PAD::ENABLE_CONTROL_ACTION", "i32,u32->", pad, action)
		end
	end
end

local function hold_game_input()
	local native = vise.native
	if native == nil or native.call == nil then
		return
	end
	for _, pad in MENU_PADS do
		for _, action in MENU_ACTIONS do
			local ok, err = pcall(native.call, "PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", pad, action, true)
			if not ok and not menu_input_warned then
				menu_input_warned = true
				vise.log("cinecam: could not hold game input for the menu (" .. tostring(err) .. ")")
			end
		end
	end
	local input = vise.input
	local function held_now(): boolean
		if input.is_key_down(0x25) or input.is_key_down(0x26) or input.is_key_down(0x27) or input.is_key_down(0x28) then
			return true
		end
		if input.is_key_down(0x0D) or input.is_key_down(0x08) or input.is_key_down(0x1B) then
			return true
		end
		if input.is_key_down(VK_LBUTTON) or input.is_key_down(VK_RBUTTON) then
			return true
		end
		for _, name in { "DPAD_UP", "DPAD_DOWN", "DPAD_LEFT", "DPAD_RIGHT", "A", "B" } do
			if input.pad_is_down(name) then
				return true
			end
		end
		local sx, sy = read_stick()
		return math.abs(sx) > STICK_OFF or math.abs(sy) > STICK_OFF
	end
	if not held_now() then
		return
	end
	for _, pad in MENU_PADS do
		for _, action in MENU_ACTIONS do
			pcall(native.call, "PAD::_DEBOUNCE_CONTROL_ACTION", "i32,u32->", pad, action)
		end
	end
end

local function native_call(name: string, sig: string, ...): (boolean, any)
	local native = vise.native
	if native == nil or native.call == nil then
		return false, nil
	end
	return pcall(native.call, name, sig, ...)
end

-- Prefer the pad that actually moved. UNBOUND still reports a control after it is disabled.
local function control_axis(hash: number): number?
	local best: number? = nil
	for _, name in { "PAD::GET_CONTROL_UNBOUND_NORMAL", "PAD::GET_CONTROL_NORMAL" } do
		for _, pad in { 0, 1, 2 } do
			local ok, v = native_call(name, "i32,u32->f32", pad, hash)
			if ok and type(v) == "number" and v - v == 0 then
				if best == nil or math.abs(v) > math.abs(best) then
					best = v
				end
			end
		end
		if best ~= nil and math.abs(best) > 0.0005 then
			return best
		end
	end
	return best
end

local function cursor_control(hash: number): (number?, number?)
	local best: number? = nil
	local value: number? = nil
	for _, pad in { 2, 0, 1 } do
		for _, name in { "PAD::GET_CONTROL_UNBOUND_NORMAL", "PAD::GET_CONTROL_NORMAL" } do
			local ok, v = native_call(name, "i32,u32->f32", pad, hash)
			if ok and type(v) == "number" and v - v == 0 then
				if best == nil or math.abs(v) > math.abs(best) then
					best = v
				end
			end
		end
		local ok_value, raw = native_call("PAD::GET_CONTROL_VALUE", "i32,u32->i32", pad, hash)
		if ok_value and type(raw) == "number" and raw - raw == 0 then
			if value == nil or math.abs(raw) > math.abs(value) then
				value = raw
			end
		end
	end
	return best, value
end

local function look_axis(hash: number): number
	return control_axis(hash) or 0
end

local function enable_cursor_controls()
	for _, pad in MENU_PADS do
		pcall(vise.native.call, "PAD::ENABLE_CONTROL_ACTION", "i32,u32->", pad, INPUT_CURSOR_X)
		pcall(vise.native.call, "PAD::ENABLE_CONTROL_ACTION", "i32,u32->", pad, INPUT_CURSOR_Y)
		pcall(vise.native.call, "PAD::ENABLE_CONTROL_ACTION", "i32,u32->", pad, INPUT_CURSOR_SCROLL_UP)
		pcall(vise.native.call, "PAD::ENABLE_CONTROL_ACTION", "i32,u32->", pad, INPUT_CURSOR_SCROLL_DOWN)
		pcall(vise.native.call, "PAD::ENABLE_CONTROL_ACTION", "i32,u32->", pad, INPUT_LOOK_LR)
		pcall(vise.native.call, "PAD::ENABLE_CONTROL_ACTION", "i32,u32->", pad, INPUT_LOOK_UD)
	end
end

local screen_w_buf, screen_h_buf = buffer.create(8), buffer.create(8)

local function screen_size(vw: number, vh: number): (number, number)
	buffer.fill(screen_w_buf, 0, 0)
	buffer.fill(screen_h_buf, 0, 0)
	local ok = pcall(vise.native.call, "GRAPHICS::GET_ACTUAL_SCREEN_RESOLUTION", "buf,buf->", screen_w_buf, screen_h_buf)
	if ok then
		local sw, sh = buffer.readi32(screen_w_buf, 0), buffer.readi32(screen_h_buf, 0)
		if sw >= 320 and sh >= 200 and sw <= 16384 and sh <= 16384 then
			return sw, sh
		end
	end
	return vw, vh
end

local function cursor_fraction(v: number, span: number): number?
	if v >= 0 and v <= 1 then
		return v
	end
	if v >= -1 and v < 0 then
		return (v + 1) * 0.5
	end
	if v > 1 and span > 1 and v <= span + 1 then
		return math.clamp(v / span, 0, 1)
	end
	if v > 1 and v <= 255 then
		return v / 255
	end
	return nil
end

local function wrap_pi(a: number): number
	while a > math.pi do
		a -= 2 * math.pi
	end
	while a < -math.pi do
		a += 2 * math.pi
	end
	return a
end

local function gameplay_look(): (number?, number?)
	local ok, pitch, _, yaw = native_call("CAMERA::GET_GAMEPLAY_CAM_ROT", "i32->v3", ROT_ORDER)
	if not ok or type(yaw) ~= "number" or yaw - yaw ~= 0 then
		return nil, nil
	end
	if type(pitch) ~= "number" or pitch - pitch ~= 0 then
		pitch = nil
	end
	local degrees = (pitch ~= nil and math.abs(pitch) > math.pi / 2 + 0.2)
		or (math.abs(yaw) > 2 * math.pi + 0.1 and (pitch == nil or math.abs(pitch) > math.pi / 2 + 0.2))
	if degrees then
		return math.rad(yaw), if pitch then math.rad(pitch) else nil
	end
	return yaw, pitch
end

local function viewport(): (number, number)
	local vw, vh = Hud.viewport()
	if vw > 0 and vh > 0 then
		view_w, view_h = vw, vh
		return vw, vh
	end
	return view_w, view_h
end

local function shift_down(): boolean
	local input = vise.input
	return input.is_key_down(VK_SHIFT) or input.is_key_down(VK_LSHIFT) or input.is_key_down(VK_RSHIFT)
end

local function ctrl_down(): boolean
	local input = vise.input
	return input.is_key_down(VK_CONTROL) or input.is_key_down(VK_LCONTROL) or input.is_key_down(VK_RCONTROL)
end

local function name_char(vk: number): string?
	local shift = shift_down()
	if vk >= 0x41 and vk <= 0x5A then
		local ch = string.char(vk)
		return if shift then ch else string.lower(ch)
	end
	if vk >= 0x30 and vk <= 0x39 and not shift then
		return string.char(vk)
	end
	if vk >= 0x60 and vk <= 0x69 then
		return string.char(vk - 0x30)
	end
	if vk == 0x20 then
		return " "
	end
	if vk == 0xBD or vk == 0x6D then
		return if shift then "_" else "-"
	end
	return nil
end

local function hex_char(vk: number): string?
	if vk >= 0x30 and vk <= 0x39 then
		return string.char(vk)
	end
	if vk >= 0x60 and vk <= 0x69 then
		return string.char(vk - 0x30)
	end
	if vk >= 0x41 and vk <= 0x46 then
		return string.char(vk)
	end
	return nil
end

local function typed_vk(): number?
	if ctrl_down() then
		return nil
	end
	for vk = 1, 254 do
		if vk ~= VK_LBUTTON and vk ~= VK_RBUTTON and vk ~= VK_BACK and vk ~= VK_RETURN and vk ~= VK_ESCAPE and vise.input.just_pressed(vk) then
			return vk
		end
	end
	return nil
end

function Menu.begin_preset_name(kind: string)
	if kind == "rename" then
		if not Presets.can_overwrite() then
			Menu.toast(I18n.t("toast.builtin_names"))
			return
		end
		typing = { kind = "rename", text = Presets.active_name() or "", replace = true }
		return
	end
	if Presets.slots_full() then
		Menu.toast(I18n.t("toast.slots_full", 10))
		return
	end
	typing = { kind = "new", text = Presets.next_default_name(), replace = true }
end

function Menu.begin_hex(key: string)
	local hex = Config.get(key)
	local text = if type(hex) == "string" then string.gsub(hex, "#", "") else ""
	typing = { kind = "hex", key = key, text = text, replace = true }
end

-- Opens the overlay and asks for a preset name. Used by VISE Menu save actions.
function Menu.begin_preset_save(as_new: boolean?)
	if not open then
		Menu.open("presets")
	end
	if as_new or not Presets.can_save() then
		Menu.begin_preset_name("new")
	else
		local _, message = Presets.save_active()
		Menu.toast(message)
	end
end

local function finish_typing(accept: boolean)
	local job = typing
	typing = nil
	if job == nil or not accept then
		if job ~= nil then
			Menu.toast(if job.kind == "hex" then I18n.t("toast.color_cancel") else I18n.t("toast.name_cancel"))
		end
		return
	end
	if job.kind == "hex" then
		local raw = job.text
		if string.sub(raw, 1, 1) ~= "#" then
			raw = "#" .. raw
		end
		local clean = Config.validate(job.key, raw)
		if clean ~= nil then
			Config.set(job.key, clean)
			Menu.toast(I18n.t("toast.color_set"))
		else
			Menu.toast(I18n.t("toast.hex"))
		end
		return
	end
	local _, message
	if job.kind == "rename" then
		_, message = Presets.rename_active(job.text)
	else
		_, message = Presets.save_new(job.text)
	end
	Menu.toast(message)
end

local function run_typing(dt: number)
	if vise.input.just_pressed(VK_ESCAPE) or vise.input.pad_just_pressed("B") then
		finish_typing(false)
		return
	end
	if vise.input.just_pressed(VK_RETURN) or vise.input.pad_just_pressed("A") then
		finish_typing(true)
		return
	end
	local limit = if typing.kind == "hex" then 6 else Presets.max_name()
	if repeating("bs", vise.input.is_key_down(VK_BACK), dt) then
		if typing.replace then
			typing.text = ""
			typing.replace = false
		elseif #typing.text > 0 then
			typing.text = string.sub(typing.text, 1, #typing.text - 1)
		end
		return
	end
	local vk = typed_vk()
	if vk == nil then
		return
	end
	local ch = if typing.kind == "hex" then hex_char(vk) else name_char(vk)
	if ch == nil then
		return
	end
	if typing.replace then
		typing.text = ch
		typing.replace = false
	elseif #typing.text < limit then
		typing.text ..= ch
	end
end

local function place_mouse()
	local vw, vh = viewport()
	if hit ~= nil then
		mouse.x = hit.x + 56 * hit.s
		mouse.y = hit.list_y + hit.row_h * 0.5
	elseif vw > 0 then
		mouse.x, mouse.y = 80, 220
	end
	if vw > 0 then
		mouse.x = math.clamp(mouse.x, 0, vw - 1)
		mouse.y = math.clamp(mouse.y, 0, vh - 1)
	end
end

local function cursor_sample(hash: number, span: number): (number?, number?)
	local raw, value = cursor_control(hash)
	if raw ~= nil and math.abs(raw) > 0.0005 then
		return cursor_fraction(raw, span), raw
	end
	if value ~= nil and value > 0 then
		if value <= 1 then
			return value, value
		end
		if value <= 255 then
			return value / 255, value
		end
		if span > 1 and value <= span + 1 then
			return math.clamp(value / span, 0, 1), value
		end
	end
	if raw ~= nil then
		return cursor_fraction(raw, span), raw
	end
	return nil, nil
end

local function read_os_cursor(vw: number, vh: number): boolean
	local sw, sh = screen_size(vw, vh)
	local cx, raw_x = cursor_sample(INPUT_CURSOR_X, sw)
	local cy, raw_y = cursor_sample(INPUT_CURSOR_Y, sh)
	mouse.raw_cx, mouse.raw_cy = raw_x, raw_y
	if cx == nil or cy == nil then
		return false
	end
	-- 0,0 usually means the cursor controls are idle, not that the pointer is in the corner.
	if cx <= 0.001 and cy <= 0.001 then
		return false
	end
	local moved = mouse.last_cx ~= nil
		and (math.abs(cx - mouse.last_cx) > 0.0008 or math.abs(cy - (mouse.last_cy or cy)) > 0.0008)
	local off_center = math.abs(cx - 0.5) > 0.012 or math.abs(cy - 0.5) > 0.012
	mouse.last_cx, mouse.last_cy = cx, cy
	if not (mouse.os or moved or off_center) then
		return false
	end
	local nx, ny = cx * vw, cy * vh
	if math.abs(nx - mouse.x) > 0.4 or math.abs(ny - mouse.y) > 0.4 then
		mouse.moved = true
	end
	mouse.x = math.clamp(nx, 0, vw - 1)
	mouse.y = math.clamp(ny, 0, vh - 1)
	mouse.os = true
	mouse.visible = true
	return true
end

local function read_mouse(_dt: number)
	mouse.moved = false
	if not mkb_menu() then
		mouse.visible = false
		mouse.drag = nil
		return
	end
	local vw, vh = viewport()
	if vw <= 0 or vh <= 0 then
		return
	end
	enable_cursor_controls()
	if read_os_cursor(vw, vh) then
		if mouse.moved and not mouse.logged then
			mouse.logged = true
			vise.log(string.format(
				"cinecam: menu pointer follows the mouse at %.0f, %.0f cursor=%.3f,%.3f view=%.0fx%.0f",
				mouse.x,
				mouse.y,
				mouse.last_cx or -1,
				mouse.last_cy or -1,
				vw,
				vh
			))
		end
		return
	end
	if not mouse.visible then
		place_mouse()
		mouse.visible = true
	end
	local look_x = look_axis(INPUT_LOOK_LR)
	local look_y = look_axis(INPUT_LOOK_UD)
	local rx, ry = axis("RX"), axis("RY")
	local dx, dy = 0.0, 0.0
	if math.abs(look_x) > 0.0004 or math.abs(look_y) > 0.0004 then
		local gain = CURSOR_GAIN * (vw / 1920)
		dx = look_x * gain
		dy = look_y * gain
	elseif math.abs(rx) > 0.02 or math.abs(ry) > 0.02 then
		-- vise-mnk maps mouse look onto the virtual right stick.
		local gain = CURSOR_GAIN * (vw / 1920)
		dx = rx * gain
		dy = -ry * gain
	else
		-- Mouse look often shows up as hidden-camera motion, even when the look axis stays quiet.
		local yaw, pitch = gameplay_look()
		local cam_gain = math.max(CAM_CURSOR_GAIN * (vw / 1920), vh / 0.85)
		if yaw ~= nil and mouse.gp_yaw ~= nil then
			local yaw_delta = wrap_pi(yaw - (mouse.gp_yaw :: number))
			if math.abs(yaw_delta) > 0.0004 and math.abs(yaw_delta) < 0.4 then
				dx = -yaw_delta * cam_gain
			end
		end
		if pitch ~= nil and mouse.gp_pitch ~= nil then
			local pitch_delta = pitch - (mouse.gp_pitch :: number)
			if math.abs(pitch_delta) > 0.0004 and math.abs(pitch_delta) < 0.4 then
				dy = -pitch_delta * cam_gain
			end
		end
		mouse.gp_yaw, mouse.gp_pitch = yaw, pitch
	end
	if dx ~= 0 or dy ~= 0 then
		mouse.x = math.clamp(mouse.x + dx, 0, vw - 1)
		mouse.y = math.clamp(mouse.y + dy, 0, vh - 1)
		mouse.moved = true
	end
	if mouse.moved and not mouse.logged then
		mouse.logged = true
		vise.log(string.format(
			"cinecam: menu pointer fallback cursor=%.3f,%.3f raw=%.3f,%.3f look=%.3f,%.3f stick=%.3f,%.3f view=%.0fx%.0f",
			mouse.last_cx or -1,
			mouse.last_cy or -1,
			mouse.raw_cx or -1,
			mouse.raw_cy or -1,
			look_x,
			look_y,
			rx,
			ry,
			vw,
			vh
		))
	end
end

local function point_in(px: number, py: number, x: number, y: number, w: number, h: number): boolean
	return px >= x and px <= x + w and py >= y and py <= y + h
end

local function set_bar_from_x(key: string, mx: number, x0: number, bar_w: number)
	local schema = Config.schema(key)
	if schema == nil or bar_w <= 0 then
		return
	end
	local t = math.clamp((mx - x0) / bar_w, 0, 1)
	Config.set(key, schema.min + t * (schema.max - schema.min))
end

local function hover_mouse()
	if hit == nil or not mouse.visible or not mouse.moved then
		return
	end
	local mx, my = mouse.x, mouse.y
	if point_in(mx, my, hit.x, hit.y + hit.header_h, hit.menu_w, hit.tab_h) then
		on_tabs = true
		return
	end
	if not point_in(mx, my, hit.x, hit.list_y, hit.menu_w, hit.list_h) then
		return
	end
	local row = math.floor((my - hit.list_y) / hit.row_h) + 1
	local i = scroll + row
	local items = PAGES[page].items
	if items[i] ~= nil and selectable(items[i]) then
		sel = i
		on_tabs = false
	end
end

local function click_mouse()
	if hit == nil then
		return
	end
	local mx, my = mouse.x, mouse.y
	if point_in(mx, my, hit.x, hit.y + hit.header_h, hit.menu_w, hit.tab_h) then
		local i = math.clamp(math.floor((mx - hit.x) / hit.tab_w) + 1, 1, #TABS)
		table.clear(stack)
		go(TABS[i].id)
		return
	end
	if not point_in(mx, my, hit.x, hit.list_y, hit.menu_w - hit.scroll_reserve, hit.list_h) then
		return
	end
	local row = math.floor((my - hit.list_y) / hit.row_h) + 1
	local i = scroll + row
	local items = PAGES[page].items
	local item = items[i]
	if item == nil or not selectable(item) then
		return
	end
	sel = i
	on_tabs = false
	local info_row = hit.rows[row]
	if item.kind == "number" and info_row ~= nil and info_row.bar_w ~= nil and mx >= info_row.bar_x0 - 6 and mx <= info_row.bar_x0 + info_row.bar_w + 6 then
		set_bar_from_x(item.key, mx, info_row.bar_x0, info_row.bar_w)
		mouse.drag = { key = item.key, x0 = info_row.bar_x0, bar_w = info_row.bar_w }
		return
	end
	if info_row ~= nil and info_row.left_x ~= nil then
		if mx <= info_row.left_x + 10 * hit.s then
			adjust(item, -1)
			return
		end
		if mx >= hit.right - 14 * hit.s then
			adjust(item, 1)
			return
		end
	end
	activate(item)
end

local function drag_mouse()
	local drag = mouse.drag
	if drag == nil then
		return
	end
	if not vise.input.is_key_down(VK_LBUTTON) then
		mouse.drag = nil
		return
	end
	set_bar_from_x(drag.key, mouse.x, drag.x0, drag.bar_w)
end

local function wheel_mouse()
	if hit == nil then
		return
	end
	local items = PAGES[page].items
	if #items <= MAX_ROWS then
		return
	end
	local up = false
	local down = false
	for _, pad in { 0, 2 } do
		local ok_up, pressed_up = native_call("PAD::IS_CONTROL_JUST_PRESSED", "i32,u32->b", pad, INPUT_CURSOR_SCROLL_UP)
		local ok_down, pressed_down = native_call("PAD::IS_CONTROL_JUST_PRESSED", "i32,u32->b", pad, INPUT_CURSOR_SCROLL_DOWN)
		up = up or (ok_up and pressed_up == true)
		down = down or (ok_down and pressed_down == true)
	end
	if up then
		scroll = math.max(0, scroll - 1)
	elseif down then
		scroll = math.min(#items - MAX_ROWS, scroll + 1)
	end
end

local function handle_mouse(dt: number)
	read_mouse(dt)
	if not mkb_menu() then
		return
	end
	if typing ~= nil then
		return
	end
	if mouse.drag ~= nil then
		drag_mouse()
		return
	end
	hover_mouse()
	wheel_mouse()
	if vise.input.just_pressed(VK_LBUTTON) then
		if not mouse.visible then
			place_mouse()
			mouse.visible = true
		end
		click_mouse()
	elseif vise.input.just_pressed(VK_RBUTTON) then
		back()
	end
end

function Menu.cursor(): (number, number, boolean)
	return mouse.x, mouse.y, mouse.visible
end

function Menu.tick(dt: number): boolean
	clock += dt
	if capture ~= nil then
		hold_game_input()
		run_capture()
		return true
	end
	if held["capture"] then
		held["capture"] = nil
		hold_game_input()
		return true
	end

	if typing == nil and Config.bind_pressed(Config.values.menu_key) then
		if open then
			Menu.close()
		else
			Menu.open("camera")
			hold_game_input()
		end
		return true
	end
	if not open then
		return false
	end

	-- Read the mouse before the menu freezes look, or the pointer only gets leftover camera motion.
	if typing ~= nil then
		run_typing(dt)
		handle_mouse(dt)
		hold_game_input()
		return true
	end

	handle_mouse(dt)
	hold_game_input()

	local items = PAGES[page].items
	local credits = PAGES[page].credits == true
	local sx, sy = read_stick()
	local fast_y = if math.abs(sy) > STICK_FAST then STICK_FAST_SCALE else 1
	local fast_x = if math.abs(sx) > STICK_FAST then STICK_FAST_SCALE else 1
	local up = repeating("up", vise.input.is_key_down(VK_UP) or vise.input.pad_is_down("DPAD_UP") or stick.up, dt, if stick.up then fast_y else 1)
	local down = repeating("down", vise.input.is_key_down(VK_DOWN) or vise.input.pad_is_down("DPAD_DOWN") or stick.down, dt, if stick.down then fast_y else 1)
	local left = repeating("left", vise.input.is_key_down(VK_LEFT) or vise.input.pad_is_down("DPAD_LEFT") or stick.left, dt, if stick.left then fast_x else 1)
	local right = repeating("right", vise.input.is_key_down(VK_RIGHT) or vise.input.pad_is_down("DPAD_RIGHT") or stick.right, dt, if stick.right then fast_x else 1)
	local accept = vise.input.just_pressed(VK_RETURN) or vise.input.pad_just_pressed("A")
	local cancel = vise.input.just_pressed(VK_BACK) or vise.input.pad_just_pressed("B")
	local escape = vise.input.just_pressed(VK_ESCAPE)

	if on_tabs then
		if left or right then
			local i = tab_index(tab)
			i = (i - 1 + (if right then 1 else -1)) % #TABS + 1
			table.clear(stack)
			go(TABS[i].id)
			on_tabs = true
		elseif down then
			on_tabs = false
		end
	else
		if credits and up then
			on_tabs = true
		elseif sel > 0 and (up or down) then
			if up and sel == first_selectable(items) then
				on_tabs = true
			else
				local dir = if down then 1 else -1
				local i = sel
				for _ = 1, #items do
					i = (i - 1 + dir) % #items + 1
					if selectable(items[i]) then
						break
					end
				end
				sel = i
			end
		end
		local item = items[sel]
		if item ~= nil then
			if left then
				adjust(item, -1)
			elseif right then
				adjust(item, 1)
			end
			if accept then
				activate(item)
			end
		end
	end
	if cancel then
		back()
	end
	if escape then
		Menu.close()
	end

	if sel > 0 then
		if sel <= scroll then
			scroll = sel - 1
		elseif sel > scroll + MAX_ROWS then
			scroll = sel - MAX_ROWS
		end
	end
	return false
end

local fonts = { loaded_for = 0, overlay = true, title = nil :: number?, body = nil :: number?, bold = nil :: number?, tag = nil :: number?, version = nil :: number? }
local FONT_REGULAR = "cinecam_fonts/segoeui.ttf"
local FONT_BOLD = "cinecam_fonts/segoeuib.ttf"

local function load_fonts(scale: number)
	local key = math.floor(scale * 100 + 0.5)
	local overlay = Hud.overlay()
	if fonts.loaded_for == key and fonts.overlay == overlay then
		return
	end
	fonts.loaded_for = key
	fonts.overlay = overlay
	local function load(path: string, px: number): number?
		return Hud.load_font(path, px)
	end
	fonts.title = load(FONT_BOLD, 28 * scale)
	fonts.body = load(FONT_REGULAR, 17 * scale)
	fonts.bold = load(FONT_BOLD, 15 * scale)
	fonts.tag = load(FONT_BOLD, 12 * scale)
	fonts.version = load(FONT_BOLD, 30 * scale)
end

local function measure(text: string, font: number?): (number, number)
	return Hud.measure(text, font)
end

local function rect(x: number, y: number, w: number, h: number, c: { number }, a: number?, rounding: number?)
	Hud.rect(x, y, w, h, c, a, rounding)
end

local function outline(x: number, y: number, w: number, h: number, c: { number }, a: number?, rounding: number?)
	Hud.outline(x, y, w, h, c, a, rounding)
end

local function text(x: number, y: number, s: string, c: { number }, font: number?, a: number?)
	Hud.text(x, y, s, c, font, a)
end

local function line(x1: number, y1: number, x2: number, y2: number, c: { number }, t: number)
	Hud.line(x1, y1, x2, y2, c, t)
end

-- Dark panel ramps only span a dozen 8-bit levels, so plain bands show hard steps.
-- Rows are 2 px with exact edges (overlap at partial alpha draws dark seams), and each
-- channel is rounded against a 4-row ordered threshold so neighbouring levels interleave.
local GRADIENT_ROW = 2
local DITHER = { 0.125, 0.625, 0.375, 0.875 }

local function vgradient(x: number, y: number, w: number, h: number, top: { number }, bottom: { number })
	if Hud.solid_fill() then
		rect(x, y, w, h, top)
		return
	end
	local y0 = math.floor(y + 0.5)
	local y_end = math.floor(y + h + 0.5)
	local rows = math.max(1, math.ceil((y_end - y0) / GRADIENT_ROW))
	for i = 0, rows - 1 do
		local ry = y0 + i * GRADIENT_ROW
		local rh = math.min(GRADIENT_ROW, y_end - ry)
		local t = if rows > 1 then i / (rows - 1) else 0
		local th = DITHER[i % 4 + 1]
		local c = table.create(4)
		for k = 1, 3 do
			local v = (top[k] + (bottom[k] - top[k]) * t) * 255
			local base = math.floor(v)
			c[k] = (if v - base > th then base + 1 else base) / 255
		end
		c[4] = top[4] + (bottom[4] - top[4]) * t
		rect(x, ry, w, rh, c)
	end
end

local function draw_image(path: string, x: number, y: number, w: number, h: number): boolean
	return Hud.image(path, x, y, w, h)
end

local function chevron(x: number, cy: number, dir: number, c: { number }, size: number)
	local w, h = 4.2 * size, 3.8 * size
	line(x - dir * w, cy - h, x, cy, c, 1.5)
	line(x, cy, x - dir * w, cy + h, c, 1.5)
end

local function slider_value(right_x: number, cy: number, value: string, selected: boolean, size: number, pal): number
	local arrow_w, pad = 4.2 * size, 7 * size
	local tw, th = measure(value, fonts.body)
	local col = if selected then pal.accent else pal.muted
	chevron(right_x, cy, 1, col, size)
	local tx = right_x - arrow_w - pad - tw
	text(tx, cy - th / 2, value, pal.text, fonts.body)
	local left_tip = tx - pad - arrow_w
	chevron(left_tip, cy, -1, col, size)
	return left_tip
end

-- "deg" is English. The other languages get the degree sign.
local function shown_number(key: string): string
	local v = Config.format(key)
	return if I18n.lang() == "en" then v else (string.gsub(v, " deg$", "°"))
end

local function bar_slider(right_x: number, cy: number, key: string, selected: boolean, size: number, pal): (number, number)
	local schema = Config.schema(key)
	local v = Config.get(key)
	local label = shown_number(key)
	local tw, th = measure(label, fonts.body)
	text(right_x - tw, cy - th / 2, label, pal.text, fonts.body)
	local bar_w, bar_h = 92 * size, 4 * size
	local x0 = right_x - tw - 12 * size - bar_w
	local y0 = cy - bar_h / 2
	rect(x0, y0, bar_w, bar_h, pal.track, nil, 2)
	local t = 0
	if type(v) == "number" and schema ~= nil and schema.max ~= schema.min then
		t = math.clamp((v - schema.min) / (schema.max - schema.min), 0, 1)
	end
	rect(x0, y0, math.max(2, bar_w * t), bar_h, if selected then pal.accent else pal.accent_dim, nil, 2)
	local knob = 8 * size
	rect(x0 + bar_w * t - knob / 2, cy - knob / 2, knob, knob, pal.accent, 1, knob)
	return x0, bar_w
end

local function toggle_switch(right_x: number, cy: number, on: boolean, size: number, pal)
	local w, h = 36 * size, 18 * size
	local x0, y0 = right_x - w, cy - h / 2
	rect(x0, y0, w, h, if on then pal.toggle else pal.track, 1, h / 2)
	local knob = 14 * size
	local kx = if on then x0 + w - knob - 2 * size else x0 + 2 * size
	rect(kx, cy - knob / 2, knob, knob, TEXT_WHITE, 1, knob)
end

local function info_value(item): string
	local fn = info[item.info]
	if fn == nil then
		return "-"
	end
	local ok, v = pcall(fn)
	return if ok then tostring(v) else "error"
end

local function draw_toast(vw: number, size: number, pal)
	if toast_text == nil or clock >= toast_until then
		return
	end
	local fade = math.clamp((toast_until - clock) / 0.3, 0, 1)
	local w, h = measure(toast_text :: string, fonts.body)
	local bw, bh = w + 40 * size, h + 20 * size
	local x, y = (vw - bw) / 2, 36 * size
	rect(x + 3, y + 3, bw, bh, SHADOW, SHADOW[4] * fade, 6)
	rect(x, y, bw, bh, pal.panel, pal.panel[4] * fade, 6)
	rect(x, y, bw, 2, pal.accent, fade)
	text(x + 20 * size, y + (bh - h) / 2, toast_text :: string, pal.text, fonts.body, fade)
end

local function wrap(s: string, width: number): { string }
	local lines, current = {}, ""
	for word in string.gmatch(s, "%S+") do
		local candidate = if current == "" then word else current .. " " .. word
		if current ~= "" and measure(candidate, fonts.body) > width then
			table.insert(lines, current)
			current = word
		else
			current = candidate
		end
	end
	if current ~= "" then
		table.insert(lines, current)
	end
	return lines
end

local function about_blocks(width: number): { { style: string, text: string } }
	local out = {}
	local function add(style: string, text: string)
		table.insert(out, { style = style, text = text })
	end
	local function add_wrap(style: string, text: string)
		for _, line in wrap(text, width) do
			add(style, line)
		end
	end
	add("title", "CineCam  " .. version_text())
	add_wrap("body", I18n.t("about.tagline"))
	add("gap", "")
	add("head", I18n.t("about.made_by"))
	add("body", "HungryBamba")
	add("muted", "@etaif725 on GitHub")
	add("gap", "")
	add("head", I18n.t("about.thanks"))
	add_wrap("body", I18n.t("about.vise"))
	add("gap", "")
	add("head", I18n.t("about.disclaimer"))
	add_wrap("body", I18n.t("about.vicecam"))
	add_wrap("body", I18n.t("about.mkb"))
	add_wrap("muted", I18n.t("about.fan"))
	return out
end

local function about_line_h(style: string, s: number): number
	if style == "gap" then
		return 12 * s
	end
	if style == "title" then
		local _, h = measure("CineCam", fonts.bold)
		return h + 6 * s
	end
	local _, h = measure("Ag", fonts.body)
	return h + 4 * s
end

local sel_anim: number? = nil

function Menu.draw()
	local vw, vh = Hud.viewport()
	if vw <= 0 or vh <= 0 then
		return
	end
	view_w, view_h = vw, vh
	Hud.set_language(I18n.lang())
	local s = math.clamp(vh / 1080, 0.6, 2.5)
	load_fonts(s)
	local pal = theme()
	draw_toast(vw, s, pal)
	if not open then
		sel_anim = nil
		hit = nil
		return
	end

	local pg = PAGES[page]
	local items = pg.items
	local credits = pg.credits == true
	local rows = math.min(#items, MAX_ROWS)
	local menu_w = math.floor((if pg.wide then 640 else 460) * s)
	local x = math.floor(32 * s)
	local y = math.floor(0.036 * vh)
	local pad = math.floor(14 * s)
	local header_h = math.floor(math.clamp(0.11 * vh, 84, 124 * s))
	local tab_h = math.floor(math.clamp(0.034 * vh, 26, 38 * s))
	local row_h = math.floor(math.clamp(0.035 * vh, 27, 40 * s))
	local footer_h = math.floor(math.clamp(0.034 * vh, 24, 36 * s))
	local list_y = y + header_h + tab_h
	Hud.long_text(credits)
	local about = if credits then about_blocks(menu_w - 2 * pad) else nil
	local list_h = rows * row_h
	if about ~= nil then
		list_h = pad
		for _, line in about do
			list_h += about_line_h(line.style, s)
		end
		list_h += pad
	end
	Hud.long_text(false)
	local total_h = header_h + tab_h + list_h + footer_h

	rect(x + 4, y + 4, menu_w, total_h, SHADOW, nil, 8)
	if not draw_image(pal.banner, x, y, menu_w, header_h) then
		vgradient(x, y, menu_w, header_h, pal.panel, pal.panel_bottom)
	else
		rect(x, y, menu_w, header_h, pal.panel, 0.28)
	end
	local ver = version_text()
	local vw_, vh_ = measure(ver, fonts.version)
	local ver_x = x + menu_w - 28 * s - vw_
	local ver_y = y + (header_h - vh_) / 2
	local logo_h = header_h - 16 * s
	local logo_w = math.min(logo_h * 3, math.max(logo_h, ver_x - x - 18 * s))
	if not draw_image(pal.logo, x + 10 * s, y + 8 * s, logo_w, logo_h) then
		text(x + pad, y + (header_h - 18 * s) / 2, "CineCam", TEXT_WHITE, fonts.title)
	end
	text(ver_x + 1.5 * s, ver_y + 1.5 * s, ver, SHADOW, fonts.version)
	text(ver_x, ver_y, ver, TEXT_WHITE, fonts.version)

	rect(x, y + header_h, menu_w, tab_h, pal.panel)
	local tab_w = menu_w / #TABS
	for i, tdef in TABS do
		local tx = x + (i - 1) * tab_w
		local active = tdef.id == tab
		local tab_label = I18n.t(tdef.label_key)
		local tw, th = measure(tab_label, fonts.bold)
		text(tx + (tab_w - tw) / 2, y + header_h + (tab_h - th) / 2, tab_label, if active then pal.text else pal.muted, fonts.bold)
		if active then
			rect(tx + 10 * s, y + header_h + tab_h - 3, tab_w - 20 * s, 3, pal.accent)
		end
	end
	if on_tabs then
		outline(x + 4, y + header_h + 2, menu_w - 8, tab_h - 4, pal.accent, 0.9, 4)
	end

	vgradient(x, list_y, menu_w, list_h, pal.panel, pal.panel_bottom)
	local has_scrollbar = (not credits) and #items > MAX_ROWS
	local scroll_reserve = if has_scrollbar then 7 else 0
	local right_edge = x + menu_w - pad - scroll_reserve
	hit = {
		s = s,
		x = x,
		y = y,
		menu_w = menu_w,
		header_h = header_h,
		tab_h = tab_h,
		row_h = row_h,
		list_y = list_y,
		list_h = list_h,
		tab_w = menu_w / #TABS,
		scroll_reserve = scroll_reserve,
		right = right_edge,
		rows = {},
	}

	if about ~= nil then
		Hud.long_text(true)
		local cy = list_y + pad
		for _, line in about do
			local h = about_line_h(line.style, s)
			if line.style == "title" then
				text(x + pad, cy, line.text, pal.text, fonts.bold)
			elseif line.style == "head" then
				text(x + pad, cy, line.text, pal.accent, fonts.bold)
			elseif line.style == "muted" then
				text(x + pad, cy, line.text, pal.muted, fonts.body)
			elseif line.style == "body" then
				text(x + pad, cy, line.text, pal.text, fonts.body)
			end
			cy += h
		end
		Hud.long_text(false)
	end

	local sel_vis = sel - scroll
	if (not credits) and (not on_tabs) and sel > 0 and sel_vis >= 1 and sel_vis <= rows then
		local target = list_y + (sel_vis - 1) * row_h
		if sel_anim == nil or math.abs((sel_anim :: number) - target) > row_h * 6 then
			sel_anim = target
		else
			sel_anim = (sel_anim :: number) + (target - (sel_anim :: number)) * 0.35
			if math.abs((sel_anim :: number) - target) < 0.35 then
				sel_anim = target
			end
		end
		local by = math.floor(sel_anim :: number)
		rect(x, by, menu_w - scroll_reserve, row_h, pal.sel)
		rect(x, by, 3, row_h, pal.accent)
	end

	for r = 1, if credits then 0 else rows do
		local i = scroll + r
		local item = items[i]
		if item == nil then
			break
		end
		local ry = list_y + (r - 1) * row_h
		local cy = ry + row_h / 2
		local selected = i == sel and not on_tabs
		local right = right_edge
		local row_hit = { i = i }
		hit.rows[r] = row_hit
		if item.kind == "header" then
			local hdr = string.upper(shown_label(item))
			local _, hh = measure(hdr, fonts.bold)
			text(x + pad, cy - hh / 2, hdr, pal.accent, fonts.bold)
		else
			local row_label = shown_label(item)
			local _, lh = measure(row_label, fonts.body)
			text(x + pad, cy - lh / 2, row_label, if selected then pal.text else pal.muted, fonts.body)

			local kind = item.kind
			if kind == "toggle" then
				local on = Config.get(item.key) == true
				if item.key == "cam_look" and flight_look_locked() then
					on = false
				end
				toggle_switch(right, cy, on, s, pal)
			elseif kind == "number" then
				local bar_x0, bar_w = bar_slider(right, cy, item.key, selected, s, pal)
				row_hit.bar_x0, row_hit.bar_w = bar_x0, bar_w
			elseif kind == "preset_cycle" then
				row_hit.left_x = slider_value(right, cy, Presets.label(), selected, s, pal)
			elseif kind == "override_cycle" then
				row_hit.left_x = slider_value(right, cy, Presets.override_label(), selected, s, pal)
			elseif kind == "pin" then
				local pinned = Scenarios.pinned()
				row_hit.left_x = slider_value(right, cy, if pinned ~= nil then Scenarios.label(pinned) else I18n.t("pin.auto"), selected, s, pal)
			elseif kind == "class_assign" then
				local ids = Scenarios.vehicle_ids()
				local id = ids[assign_at] or ids[1]
				row_hit.left_x = slider_value(right, cy, Scenarios.label(id) .. " · " .. Scenarios.class_preset_label(id), selected, s, pal)
			elseif kind == "enum" then
				local v = Config.get(item.key)
				row_hit.left_x = slider_value(right, cy, enum_shown(item, v), selected, s, pal)
			elseif kind == "color" then
				local left = slider_value(right, cy, Menu.color_name(item.key), selected, s, pal)
				row_hit.left_x = left
				local sw = 14 * s
				rect(left - sw - 8 * s, cy - sw / 2, sw, sw, Config.color(item.key), 1, 3)
			elseif kind == "channel" then
				local c = { channel_values(item.key) }
				row_hit.left_x = slider_value(right, cy, tostring(c[item.channel]), selected, s, pal)
			elseif kind == "hex" then
				local hex = if typing ~= nil and typing.kind == "hex" and typing.key == item.key then "#" .. typing.text else Config.get(item.key)
				local hw, hh = measure(hex, fonts.body)
				text(right - hw, cy - hh / 2, hex, if selected then pal.text else pal.muted, fonts.body)
			elseif kind == "bind" then
				local label
				if capture ~= nil and capture.key == item.key then
					label = I18n.t("bind.press")
				elseif item.key == "aim_key" and not Config.get("aim_key_enabled") then
					label = I18n.t("bind.off", Config.bind_label(Config.get(item.key)))
				else
					label = Config.bind_label(Config.get(item.key))
				end
				local bw, bh = measure(label, fonts.bold)
				text(right - bw, cy - bh / 2, label, pal.text, fonts.bold)
			elseif kind == "page" then
				chevron(right, cy, 1, pal.accent, s)
			elseif kind == "info" then
				local v = info_value(item)
				local label_w = measure(row_label, fonts.body)
				local max_w = math.max(24, right - (x + pad) - label_w - 16 * s)
				local vw2, vh2 = measure(v, fonts.body)
				if vw2 > max_w then
					local ellipsis = "..."
					while #v > 0 and measure(v .. ellipsis, fonts.body) > max_w do
						v = string.sub(v, 1, #v - 1)
					end
					v ..= ellipsis
					vw2, vh2 = measure(v, fonts.body)
				end
				text(right - vw2, cy - vh2 / 2, v, pal.muted, fonts.body)
			end
		end
	end

	if has_scrollbar then
		local bar = list_h * MAX_ROWS / #items
		local offset = list_h * scroll / #items
		rect(x + menu_w - 5, list_y + offset, 3, bar, pal.accent, 0.7, 1)
	end

	local fy = list_y + list_h
	rect(x, fy, menu_w, footer_h, pal.panel_bottom)
	local chips = if capture ~= nil
		then I18n.t("footer.rebind")
		elseif typing ~= nil then (if typing.kind == "hex" then I18n.t("footer.hex") else I18n.t("footer.name"))
		elseif credits then I18n.t("footer.back")
		else I18n.t("footer.help")
	Hud.long_text(true)
	local _, hh = measure(chips, fonts.tag)
	text(x + pad, fy + (footer_h - hh) / 2, chips, pal.muted, fonts.tag)
	Hud.long_text(false)

	local item = items[sel]
	if typing ~= nil then
		local title = if typing.kind == "hex" then I18n.t("type.hex") elseif typing.kind == "rename" then I18n.t("type.rename") else I18n.t("type.name")
		local shown = typing.text .. "_"
		local _, th = measure(shown, fonts.body)
		local _, title_h = measure(title, fonts.bold)
		local dh = title_h + th + 3 * pad
		local dy = fy + footer_h + 6 * s
		rect(x + 4, dy + 4, menu_w, dh, SHADOW)
		rect(x, dy, menu_w, dh, pal.panel)
		rect(x, dy, menu_w, 2, pal.accent)
		text(x + pad, dy + pad, title, pal.muted, fonts.bold)
		text(x + pad, dy + pad + title_h + 6 * s, shown, pal.text, fonts.body)
	elseif (not credits) and item ~= nil and shown_desc(item) ~= nil then
		Hud.long_text(true)
		local lines = wrap(shown_desc(item) :: string, menu_w - 2 * pad)
		local _, lh = measure("Ag", fonts.body)
		local dh = #lines * (lh + 3 * s) + 2 * pad - 3 * s
		local dy = fy + footer_h + 6 * s
		rect(x + 4, dy + 4, menu_w, dh, SHADOW)
		rect(x, dy, menu_w, dh, pal.panel)
		rect(x, dy, menu_w, 2, pal.accent)
		for li, l in lines do
			text(x + pad, dy + pad + (li - 1) * (lh + 3 * s), l, pal.text, fonts.body)
		end
		Hud.long_text(false)
	end

	if mouse.visible then
		local mx, my = mouse.x, mouse.y
		local outline = rgba(0, 0, 0, 220)
		line(mx + 1, my + 1, mx + 1, my + 18 * s, outline, 4)
		line(mx + 1, my + 1, mx + 14 * s, my + 12 * s, outline, 4)
		line(mx + 1, my + 18 * s, mx + 14 * s, my + 12 * s, outline, 4)
		line(mx, my, mx, my + 16 * s, TEXT_WHITE, 2)
		line(mx, my, mx + 12 * s, my + 11 * s, TEXT_WHITE, 2)
		line(mx, my + 16 * s, mx + 12 * s, my + 11 * s, pal.accent, 2)
	end
end

return Menu
