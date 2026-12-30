--!nonstrict
-- The session owns the library rows and the capability-gated Auto Drive tab.
-- Build a fresh graph so those changes never leak into another menu instance.
local Pages = {}

local function field(kind, key, text)
	return { kind = kind, key = key, label_key = "row." .. text, desc_key = "desc." .. text }
end

local link_text = { presets = "manage", drunk = "drunk_group", reports = "bug_status",
	signals = "vehicle_controls",
	smoke_left = "smoke_left_color", smoke_right = "smoke_right_color",
	mission = "mission_color", waypoint = "waypoint_color", camera_debug = "debug_camera", route_debug = "debug_route" }
local link_help = { reports = "vise.debug_desc", camera_debug = "desc.debug", route_debug = "desc.debug", signals = "desc.signals",
	colors = "desc.custom_colors", look = "desc.look", nitro = "vise.nitro_desc" }
local function link(page, scope)
	local text = link_text[page] or page
	return { kind = "page", page = page, scope = scope, label_key = if page == "colors" then "page.colors" else "row." .. text,
		desc_key = link_help[page] or "desc." .. text }
end

local function action(command, text, keys)
	return { kind = "action", action = command, keys = keys, label_key = "row." .. text, desc_key = "desc." .. text }
end

local function info(name, text)
	return { kind = "info", info = name, label_key = "row." .. text }
end

-- Shared order and labels for Studio and the flat VISE Debug page. Keep
-- feature IDs separate from the existing detailed camera/route providers.
Pages.debug_groups = {
	{ id = "camera_live", title = "row.camera_extras", readings = {
		{"camera", "debug_camera"}, {"calibration", "debug_calibration"},
		{"director", "debug_director"}, {"overrides", "override"},
		{"braking", "brake_fov"}, {"rumble", "speed_rumble"}, {"drunk", "drunk"},
	} },
	{ id = "navigation_live", title = "page.navigation", readings = {
		{"route", "debug_route"}, {"arrows", "arrows"}, {"road", "road"},
		{"signals", "signals"}, {"hazards", "hazards"}, {"hud", "vehicle_hud"}, {"sensors", "debug_sensors"},
	} },
	{ id = "drive_live", title = "row.auto_drive", readings = {
		{"drive", "auto_drive"}, {"offer", "debug_offer"}, {"traffic", "debug_traffic"}, {"parking", "parking"},
	} },
	{ id = "effects_live", title = "row.effects", readings = {
		{"picture", "debug_picture"}, {"filmmaker", "filmmaker"}, {"smoke", "tire_smoke"},
		{"drift", "drift"}, {"trails", "drift_trails"}, {"nitro", "nitro"}, {"crash", "crash_slowmo"},
	} },
	{ id = "settings_live", title = "tab.settings", readings = {
		{"studio", "debug_studio"}, {"profile", "saved"}, {"input", "input"}, {"display", "display"},
		{"preview", "preview"}, {"picture_preset", "picture_preset"}, {"hud_class", "hud_override"},
	} },
}

local function selector(scope)
	local id = if scope == "camera" then "preset" elseif scope == "hud" then "hud_preset" else "picture_preset"
	return { id = id, kind = id .. "_cycle", label_key = "row." .. id, desc_key = "desc." .. id }
end

local function parking(mode)
	return {
		id = "park_" .. mode, kind = "action", action = "parking", mode = mode,
		label_key = "park." .. mode, desc_key = if mode == "exit" then "park.exit_help" else "park.help",
	}
end

local function color_items(name, text)
	local key = name .. "_color"
	text = text or name
	local prefix = "row." .. text .. "_"
	local items = { { kind = "color", key = key, label_key = prefix .. "preset", desc_key = "desc.color_cycle" } }
	for channel, color in { "red", "green", "blue" } do
		table.insert(items, {
			id = key .. "_" .. color, kind = "channel", key = key, channel = channel,
			label_key = prefix .. color, desc_key = "desc.channel",
		})
	end
	table.insert(items, { id = key .. "_hex", kind = "hex", key = key,
		label_key = prefix .. "hex", desc_key = "desc." .. text .. "_hex" })
	return items
end

function Pages.build(Menu)
	local tabs = {
		{ id = "home", label_key = "tab.home" },
		{ id = "presets", label_key = "tab.presets" },
		{ id = "camera", label_key = "tab.camera" },
		{ id = "picture", label_key = "tab.picture" },
		{ id = "hud", label_key = "tab.hud" },
		{ id = "drive", label_key = "row.auto_drive" },
		{ id = "settings", label_key = "tab.settings" },
	}
	local pages = {
		home = {
			tab = "home", title_key = "tab.home",
			items = {
				selector("camera"),
				field("toggle", "override_enabled", "override"),
				field("toggle", "cam_enabled", "cam_enabled"),
				field("number", "cam_distance", "distance"),
				field("number", "cam_height", "height"),
				field("number", "cam_fov", "fov"),
				selector("picture"),
			},
		},
		presets = { tab = "presets", title_key = "page.presets", items = {} },
		camera = {
			tab = "camera", title_key = "page.camera", tools = true,
			items = {
				selector("camera"),
				link("framing"), link("override"),
				link("effects"), link("vehicles"),
				link("camera_extras"), link("combat"),
			},
		},
		override = {
			tab = "camera", title_key = "row.override",
			items = {
				field("toggle", "override_enabled", "override"),
				{ kind = "override_cycle", id = "override_cycle", label_key = "row.forced_preset", desc_key = "desc.forced_preset" },
			},
		},
		framing = {
			tab = "camera", title_key = "row.framing",
			items = {
				field("number", "cam_distance", "distance"),
				field("number", "cam_height", "height"),
				field("number", "cam_fov", "fov"),
				field("number", "cam_side", "side"),
				field("number", "cam_pitch", "pitch"),
				field("number", "cam_smoothing", "follow"),
				field("toggle", "cam_framing_only", "framing_only"),
			},
		},
		vehicles = {
			tab = "camera", title_key = "row.vehicles",
			items = {
				{ kind = "info", info = "category", label_key = "row.body", desc_key = "desc.body" },
				{ kind = "pin", label_key = "row.pin", desc_key = "desc.pin" },
				field("toggle", "garage_off", "garage"),
				field("toggle", "passenger_cam", "passenger"),
				link("burnout"),
			},
		},
		camera_extras = {
			tab = "camera", title_key = "page.camera_extras",
			items = {
				field("enum", "cam_mode", "mode"),
				field("toggle", "cam_enabled", "cam_enabled"),
				{ kind = "action", action = "view", label_key = "vise.toggle", desc_key = "vise.toggle_desc" },
				link("look"),
				link("drone"),
			},
		},
		look = {
			tab = "camera", title_key = "row.look",
			items = {
				field("toggle", "cam_reverse_flip", "reverse"),
				field("toggle", "cam_collision", "collision"),
				field("toggle", "cam_look", "look"),
				field("enum", "cam_autocenter", "autocenter"),
			},
		},
		drone = {
			tab = "camera", title_key = "row.drone",
			items = {
				field("toggle", "drone_autozoom", "drone_zoom"),
				field("number", "drone_fov_min", "drone_in"),
				field("number", "drone_fov_max", "drone_out"),
			},
		},
		burnout = {
			tab = "camera", title_key = "row.burnout",
			items = {
				field("enum", "burnout_zoom_close", "burn_close"),
				field("enum", "burnout_zoom_mid", "burn_mid"),
				field("enum", "burnout_zoom_far", "burn_far"),
				action("reset", "burn_reset", { "burnout_zoom_close", "burnout_zoom_mid", "burnout_zoom_far" }),
			},
		},
		drunk = {
			tab = "camera", title_key = "row.drunk_group",
			items = {
				field("toggle", "drunk_enabled", "drunk"),
				field("number", "drunk_intensity", "intensity"),
				field("number", "drunk_speed", "sway"),
			},
		},
		effects = {
			tab = "camera", title_key = "page.effects",
			items = {
				field("toggle", "crash_slowmo", "crash_slowmo"),
				field("number", "crash_strength", "crash_strength"),
				field("number", "crash_seconds", "crash_seconds"),
				link("speed_effects"), link("drift"), link("nitro"), link("drunk"),
			},
		},
		speed_effects = {
			tab = "camera", title_key = "row.speed_effects",
			items = {
				field("number", "fx_strength", "fx_strength"),
				field("number", "speed_fov", "speed_fov"),
				field("toggle", "brake_fov", "brake_fov"),
				field("toggle", "speed_rumble", "speed_rumble"),
			},
		},
		nitro = {
			tab = "camera", title_key = "row.nitro",
			items = {
				field("toggle", "nos_enabled", "nitro"),
				field("number", "nos_fov", "fov_punch"),
				field("toggle", "nos_kick", "kick"),
				field("toggle", "nos_rumble", "rumble"),
				field("enum", "nos_streak_style", "streaks"),
				field("enum", "nos_wind_style", "wind"),
			},
		},
		drift = {
			tab = "camera", title_key = "row.drift",
			items = {
				field("toggle", "drift_enabled", "drift"),
				field("toggle", "spin_roof", "spin_roof"),
				field("number", "drift_freedom", "drift_freedom"),
				field("number", "corner_strength", "corner_strength"),
				field("enum", "drift_trails", "drift_trails"),
				field("enum", "tire_smoke", "tire_smoke"),
				link("smoke_colors"),
			},
		},
		smoke_colors = { tab = "camera", title_key = "row.smoke_colors",
			items = {
				field("number", "smoke_mix", "smoke_mix"),
				link("smoke_left"), link("smoke_right"),
				action("reset", "reset_smoke", { "smoke_left_color", "smoke_right_color", "smoke_mix" }),
			},
		},
		smoke_left = { tab = "camera", title_key = "row.smoke_left_color", items = color_items("smoke_left", "smoke") },
		smoke_right = { tab = "camera", title_key = "row.smoke_right_color", items = color_items("smoke_right", "smoke") },
		combat = {
			tab = "camera", title_key = "page.combat",
			items = {
				field("toggle", "combat_handoff", "handoff"),
				field("toggle", "combat_hide_arrows", "hide_arrows"),
				field("number", "blend_seconds", "blend"),
				field("number", "return_delay", "return_delay"),
				field("toggle", "aim_key_enabled", "aim_intent"),
				field("bind", "aim_key", "aim_key"),
			},
		},
		picture = {
			tab = "picture", title_key = "page.picture", tools = true,
			items = {
				field("toggle", "picture_enabled", "picture_on"),
				selector("picture"),
				field("toggle", "picture_compare", "picture_compare"),
				link("grading"), link("presets", "picture"),
			},
		},
		grading = {
			tab = "picture", title_key = "row.grading",
			items = {
				field("number", "picture_temp", "picture_temp"),
				field("number", "picture_sat", "picture_sat"),
				field("number", "picture_exposure", "picture_exposure"),
				field("number", "picture_contrast", "picture_contrast"),
				field("number", "picture_tint", "picture_tint"),
				field("number", "picture_shadows", "picture_shadows"),
				field("number", "picture_highlights", "picture_highlights"),
				field("number", "picture_hdr", "picture_hdr"),
				field("toggle", "picture_filmmaker", "filmmaker"),
				action("picture_reset", "picture_reset"),
			},
		},
		navigation = {
			tab = "hud", title_key = "page.navigation", tools = true,
			items = {
				field("toggle", "arrows_enabled", "arrows"),
				field("toggle", "road_enabled", "road"),
				link("route_style"), link("colors"),
				link("visibility"), link("signals"),
			},
		},
		signals = {
			tab = "hud", title_key = "row.vehicle_controls",
			items = {
				field("toggle", "signals_enabled", "signals"),
				field("toggle", "hazards_enabled", "hazards"),
			},
		},
		hud = {
			tab = "hud", title_key = "tab.hud", tools = true,
			items = {
				field("toggle", "drive_hud_enabled", "vehicle_hud"),
				selector("hud"),
				field("enum", "drive_hud_size", "hud_size"),
				field("enum", "drive_hud_height", "hud_height"),
				{ kind = "page", page = "presets", scope = "hud", label_key = "row.manage", desc_key = "desc.hud_studio" },
				link("hud_override"),
				link("hud_dials"),
				{ kind = "page", page = "navigation", label_key = "tab.navigation", desc_key = "vise.arrows_desc" },
			},
		},
		hud_override = {
			tab = "hud", title_key = "row.hud_override",
			items = {
				field("toggle", "hud_override_enabled", "hud_override"),
				{ kind = "hud_override_cycle", id = "hud_override_cycle", label_key = "row.hud_forced", desc_key = "desc.hud_forced" },
			},
		},
		hud_dials = {
			tab = "hud", title_key = "row.hud_dials",
			items = {
				field("toggle", "hud_rpm", "hud_rpm"),
				field("toggle", "hud_fuel", "hud_fuel"),
				field("toggle", "hud_nos", "hud_nos"),
			},
		},
		route_style = {
			tab = "hud", title_key = "row.route_style",
			items = {
				field("number", "arrow_opacity", "brightness"),
				field("number", "arrow_count", "arrow_count"),
				field("number", "glow", "glow"),
				field("number", "road_opacity", "road_opacity"),
			},
		},
		visibility = {
			tab = "hud", title_key = "row.visibility",
			items = {
				field("number", "show_distance", "appear"),
				field("number", "fade_distance", "fade"),
				field("number", "hide_distance", "hide"),
			},
		},
		colors = { tab = "hud", title_key = "page.colors",
			items = { link("mission"), link("waypoint"), action("reset", "reset_colors", { "mission_color", "waypoint_color" }) } },
		mission = { tab = "hud", title_key = "row.mission_color", items = color_items("mission") },
		waypoint = { tab = "hud", title_key = "row.waypoint_color", items = color_items("waypoint") },
		drive = {
			tab = "drive", title_key = "row.auto_drive",
			items = {
				{ kind = "action", action = "drive_toggle", label_fn = Menu.drive_label, desc_key = "desc.auto_drive" },
				field("enum", "drive_profile", "drive_profile"),
				field("toggle", "drive_arrival", "drive_arrival"),
				parking("scan"),
				parking("reverse"),
				parking("forward"),
				parking("exit"),
			},
		},
		settings = {
			tab = "settings", title_key = "tab.settings", tools = true,
			items = { link("input"), link("display"), link("regional"), link("saved"), link("help") },
		},
		regional = {
			tab = "settings", title_key = "row.regional",
			items = {
				{ kind = "enum", key = "ui_lang", label_key = "lang.label", desc_key = "lang.desc" },
				field("enum", "units", "units"),
			},
		},
		input = {
			tab = "settings", title_key = "page.input",
			items = {
				field("enum", "cam_input", "input_mode"),
				field("enum", "ui_button_style", "button_style"),
				link("hotkeys"),
			},
		},
		hotkeys = {
			tab = "settings", title_key = "page.hotkeys",
			items = {
				field("bind", "menu_key", "open_menu"),
				field("bind", "cam_key", "toggle_cam"),
				field("bind", "override_key", "override_key"),
				field("bind", "picture_key", "picture_key"),
				action("reset", "reset_hotkeys", { "menu_key", "cam_key", "override_key", "picture_key" }),
				info("vise_menu", "vise_menu"),
			},
		},
		display = {
			tab = "settings", title_key = "row.display",
			items = {
				field("enum", "ui_layout", "layout"),
				field("enum", "ui_theme", "theme"),
				field("enum", "ui_text_size", "text_size"),
				field("toggle", "ui_reduce_motion", "reduce_motion"),
				field("toggle", "ui_welcome", "background"),
				action("reset", "display_reset", { "ui_layout", "ui_theme", "ui_text_size", "ui_reduce_motion", "ui_welcome" }),
			},
		},
		saved = {
			tab = "settings", title_key = "page.saved",
			items = {
				action("profile_save", "save_settings"),
				field("toggle", "profile_autoload", "autoload"),
				action("profile_load", "load_now"),
				action("profile_clear", "delete_saved"),
				{ kind = "action", action = "reset_all", label_key = "vise.reset_all", desc_key = "vise.reset_all_desc" },
			},
		},
		help = {
			tab = "settings", title_key = "row.help", support = true,
			items = { link("about"), link("debug"), link("reports") },
		},
		about = { tab = "settings", title_key = "page.about", support = true, credits = true, items = {} },
		debug = {
			tab = "settings", title_key = "page.debug", support = true, overview = true,
			items = {
				info("scene", "debug_scene"),
				info("keys", "debug_keys"),
				info("vise_menu", "debug_vise"),
				link("camera_debug"), link("route_debug"),
			},
		},
		camera_debug = {
			tab = "settings", title_key = "row.debug_camera", support = true,
			items = {
				info("camera", "debug_camera"),
				info("collision", "debug_collision"),
				field("toggle", "cam_probe_foliage", "foliage"),
				info("motion", "debug_motion"),
				info("fx", "debug_fx"),
				info("picture", "debug_picture"),
				info("combat", "debug_combat"),
			},
		},
		route_debug = {
			tab = "settings", title_key = "row.debug_route", support = true,
			items = {
				info("route", "debug_route"),
				info("turn", "debug_turn"),
				info("road", "debug_road"),
				info("objects", "debug_objects"),
				info("projection", "debug_projection"),
				info("raster", "debug_raster"),
			},
		},
		reports = {
			tab = "settings", title_key = "row.bug_status", support = true, overview = true,
			items = {
				info("report", "bug_status"),
				action("bug_record", "bug_report"),
				action("bug_stop", "bug_stop"),
				action("bug_send", "bug_send"),
			},
		},
	}
	for _, group in Pages.debug_groups do
		local readings = {}
		for _, entry in group.readings do
			table.insert(readings, info("live_" .. entry[1], entry[2]))
		end
		pages[group.id] = { tab = "settings", title_key = group.title, support = true, items = readings }
		table.insert(pages.debug.items, { kind = "page", page = group.id, label_key = group.title, desc_key = "desc.debug" })
	end
	for _, page in pages do
		-- Status readouts stay in the page inventory, outside the focus order.
		if page.overview then page.controls, page.readouts = {}, {} end
		for _, item in page.items do
			if page == pages.hud_dials then item.desc_key = "desc.hud_dials" end
			item.id = item.id or item.key or item.action or item.page or item.info or item.kind
			if page.overview then
				table.insert(if item.kind == "info" then page.readouts else page.controls, item)
			end
		end
	end
	return pages, tabs
end

return Pages
