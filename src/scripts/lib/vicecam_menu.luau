--!nonstrict
-- CineCam in-game menu, drawn on the VISE HUD overlay. Header art, logo, version, tabs,
-- toggles and sliders follow the 2.0 mockup. Input is read in tick(); draw() only renders
-- state, so it is safe in the HUD callback. Mouse, keyboard and controller all work.

local Config = require("vicecam_config")
local Presets = require("vicecam_presets")
local Profile = require("vicecam_profile")
local Scenarios = require("vicecam_scenarios")

local Menu = {}
local release_game_input: () -> ()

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
		logo = "vicecam_ui/CineCam_xmas_logo.png",
		banner = "vicecam_ui/CineCam_xmas_banner.png",
	},
	vicecam = {
		panel = rgba(28, 14, 35, 250),
		panel_bottom = rgba(15, 10, 22, 250),
		accent = rgba(255, 46, 166),
		accent_dim = rgba(255, 46, 166, 120),
		text = rgba(248, 242, 250, 245),
		muted = rgba(189, 170, 199, 210),
		sel = rgba(89, 25, 64, 180),
		toggle = rgba(255, 92, 186),
		track = rgba(255, 255, 255, 40),
		logo = "vicecam_ui/CineCam_logo.png",
		banner = "vicecam_ui/CineCam_banner.png",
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
		logo = "vicecam_ui/CineCam_ny_logo.png",
		banner = "vicecam_ui/CineCam_ny_banner.png",
	},
}

local SHADOW = rgba(0, 0, 0, 72)
local TEXT_WHITE = rgba(255, 255, 255)

local COLOR_KEYS = { "mission_color", "waypoint_color" }
local HOTKEY_KEYS = { "menu_key", "cam_key", "override_key", "override_pad" }
local BURN_KEYS = { "burnout_zoom_close", "burnout_zoom_mid", "burnout_zoom_far" }

local version_label = "2.0.0"

local function version_text(): string
	local v = version_label
	if string.sub(v, 1, 1) == "V" or string.sub(v, 1, 1) == "v" then
		v = string.sub(v, 2)
	end
	return "V" .. v
end

local TABS = {
	{ id = "camera", label = "Camera" },
	{ id = "navigation", label = "Navigation" },
	{ id = "presets", label = "Presets" },
	{ id = "more", label = "More" },
}

local function category_items()
	return {
		{ kind = "preset_cycle", label = "Named preset", desc = "Left and Right switch the named preset library. Cars keep that look. Motorcycles come up on Rider far. Motorboats, speedboats and jet skis come up on Rider close." },
		{ kind = "toggle", label = "Override preset", key = "override_enabled", desc = "On: the forced preset loads on every vehicle class, bikes, scooters and boats included. Home or the pad Share button switches it." },
		{ kind = "override_cycle", label = "Forced preset", desc = "Left and Right pick the preset the override loads. Built-in and custom presets both work." },
		{ kind = "action", label = "Save as new preset", action = "preset_new", desc = "Type a name, then Enter. Leave the suggested name for Custom 1, Custom 2, and so on. Up to 10." },
		{
			kind = "action",
			action = "preset_save",
			label_fn = function()
				return if Presets.can_overwrite() then "Save to " .. (Presets.active_name() or "preset") else "Save to preset (custom only)"
			end,
			desc = "Overwrite the current custom preset with the live camera settings.",
		},
		{
			kind = "action",
			action = "preset_rename",
			label_fn = function()
				return if Presets.can_overwrite() then "Rename " .. (Presets.active_name() or "preset") else "Rename preset (custom only)"
			end,
			desc = "Type a new name for the current custom preset.",
		},
		{
			kind = "action",
			action = "preset_delete",
			label_fn = function()
				return if Presets.can_overwrite() then "Delete " .. (Presets.active_name() or "preset") else "Delete preset (custom only)"
			end,
			desc = "Delete the current custom preset. The camera keeps its current settings.",
		},
	}
end

local PAGES = {
	camera = {
		title = "Camera",
		tab = "camera",
		items = {
			{ kind = "toggle", label = "Camera enabled", key = "cam_enabled", desc = "Turns the CineCam driving camera on or off." },
			{ kind = "info", label = "Body", info = "category", desc = "The vehicle body CineCam detected for framing and burnout. Pin this vehicle if that is wrong." },
			{ kind = "pin", label = "Pin this vehicle", desc = "Left and Right pin this vehicle to a body when detection is wrong. The preset stays the same." },
			{ kind = "preset_cycle", label = "Preset", desc = "Left and Right load a named preset. Cars keep that look. Motorcycles come up on Rider far. Electric scooters come up on Scooter. Motorboats, speedboats and jet skis come up on Rider close." },
			{ kind = "number", label = "Distance", key = "cam_distance", desc = "How far behind the car the camera floats. Rider and scooter looks can sit closer than 10 ft." },
			{ kind = "number", label = "Height", key = "cam_height", desc = "How high above the car the camera floats. Rider looks can sit down at the bars. Chopper chase stays between 85 ft and 115 ft." },
			{ kind = "number", label = "Side", key = "cam_side", desc = "Shifts the camera left or right of the ride. Use it for a handlebar or cockpit angle." },
			{ kind = "number", label = "Pitch", key = "cam_pitch", desc = "How steeply the camera looks down. Positive pitch looks up from a low shot." },
			{ kind = "number", label = "FOV", key = "cam_fov", desc = "Camera field of view." },
			{ kind = "number", label = "Follow speed", key = "cam_smoothing", desc = "How quickly the camera swings around with the car. Higher is snappier." },
			{ kind = "action", label = "Reset to preset", action = "preset_reset", desc = "Restore the current named preset." },
			{ kind = "action", label = "Save preset", action = "preset_save_user", desc = "Save the current camera, effects, combat and setup rows. A new preset asks for a name." },
			{ kind = "page", label = "More options", page = "more", desc = "Mode, garages and shops, look around, Auto-center, burnout zooms and the rest of setup." },
		},
	},
	navigation = {
		title = "Navigation",
		tab = "navigation",
		items = {
			{ kind = "toggle", label = "Turn arrows", key = "arrows_enabled", desc = "Neon chevrons over the lane at the next turn on your GPS route." },
			{ kind = "toggle", label = "Road line", key = "road_enabled", desc = "Chevrons follow your GPS route and turn red near the destination." },
			{ kind = "color", label = "Mission color", key = "mission_color", desc = "Color while a mission route is active." },
			{ kind = "color", label = "Waypoint color", key = "waypoint_color", desc = "Color for your own map waypoint." },
			{ kind = "number", label = "Brightness", key = "arrow_opacity", desc = "How bright the chevrons glow." },
			{ kind = "number", label = "Arrows", key = "arrow_count", desc = "How many arrows in the row, two chevrons each." },
			{ kind = "number", label = "Glow", key = "glow", desc = "Strength of the neon light running along the chevrons. 0 turns it off." },
			{ kind = "number", label = "Road opacity", key = "road_opacity", desc = "How solid the road band is. Below 100% the game draws it dithered." },
			{ kind = "number", label = "Appear within", key = "show_distance", desc = "Arrows start to appear when the turn is this close." },
			{ kind = "number", label = "Fade length", key = "fade_distance", desc = "How gradually the arrows fade out on approach." },
			{ kind = "number", label = "Hide closer than", key = "hide_distance", desc = "Arrows stay full until close, then ease out and are gone at this distance." },
			{ kind = "page", label = "Custom colors", page = "colors", desc = "Red, green and blue sliders for mission and waypoint colors." },
		},
	},
	presets = {
		title = "Presets",
		tab = "presets",
		items = category_items(),
	},
	more = {
		title = "More",
		tab = "more",
		items = {
			{ kind = "enum", label = "Overlay theme", key = "ui_theme", names = { xmas = "Christmas", newyear = "New Year 2027", vicecam = "CineCam" }, desc = "Christmas is the 2.0 default. New Year 2027 uses the gold night look. CineCam is the regular brand theme." },
			{ kind = "enum", label = "Units", key = "units", names = { imperial = "Imperial (ft)", metric = "Metric (m)" }, desc = "Units used for every distance in the menus." },
			{ kind = "page", label = "Camera extras", page = "camera_extras", desc = "Mode, garages and shops, reverse flip, collision, look around, drone zoom, Auto-center and burnout zooms." },
			{ kind = "page", label = "Input", page = "input", desc = "Controller or MKB. On MKB, hold right click and move the mouse to look around." },
			{ kind = "page", label = "Effects", page = "effects", desc = "Speed, nitro and drift: lens punch, rumble, streaks and the drift cam." },
			{ kind = "page", label = "Combat", page = "combat", desc = "How the mod steps aside while you aim or shoot from a vehicle." },
			{ kind = "page", label = "Hotkeys", page = "hotkeys", desc = "Rebind the menu and camera keys." },
			{ kind = "page", label = "Saved settings", page = "saved", desc = "Save the live look, family zoom, Auto-center and theme." },
			{ kind = "page", label = "About", page = "about", desc = "Credits, version and the CineCam disclaimer." },
			{ kind = "page", label = "Debug", page = "debug", desc = "Live state of the camera, route, arrows and probes." },
			{ kind = "action", label = "Close", action = "close", desc = "Close the CineCam menu." },
		},
	},
	input = {
		title = "Input",
		tab = "more",
		items = {
			{ kind = "enum", label = "Input mode", key = "cam_input", names = { controller = "Controller", mkb = "MKB" }, desc = "Controller looks with the right stick. MKB holds right click and moves the mouse. Left click is the controller right trigger. MKB sets Auto-center to Off." },
		},
	},
	camera_extras = {
		title = "Camera extras",
		tab = "more",
		items = {
			{ kind = "enum", label = "Mode", key = "cam_mode", names = { hotkey = "Hotkey", auto = "Auto" }, desc = "Hotkey: the camera key switches the view. Auto: it turns on when you get in a vehicle." },
			{ kind = "toggle", label = "Off in garages and shops", key = "garage_off", desc = "On: CineCam stands down completely in garages, mod shops and car shops, and comes back when you drive out." },
			{ kind = "toggle", label = "Off during missions", key = "mission_off", desc = "On: CineCam stays off for every story mission. Off: missions keep CineCam while you drive, and firefights and passenger seats still stay vanilla." },
			{ kind = "toggle", label = "Reverse flip", key = "cam_reverse_flip", desc = "Swing the camera to the front of the car while reversing. Look around and the reverse shot waits. Gas brings chase back." },
			{ kind = "toggle", label = "Camera collision", key = "cam_collision", desc = "Keep the camera out of walls, hulls and low ceilings, and keep your car in the shot." },
			{ kind = "toggle", label = "Look around", key = "cam_look", desc = "Controller looks with the right stick. MKB holds right click and moves the mouse. Auto-center decides when the shot returns behind the car. Flying drone, Flying drone (dynamic) and Chopper chase keep this off." },
			{ kind = "enum", label = "Auto-center", key = "cam_autocenter", names = { console = "Console", off = "Off", ["1.5"] = "1.5 s" }, desc = "Match Keyboard vehicle controls. Console is vanilla. Off keeps the look. 1.5 s waits 1.5 seconds after you let go. More > Input > MKB sets this to Off." },
			{ kind = "toggle", label = "Drone auto-zoom", key = "drone_autozoom", desc = "Flying drone and Flying drone (dynamic) zoom with the road and the car speed. Off holds the preset lens." },
			{ kind = "number", label = "Drone zoom in", key = "drone_fov_min", desc = "Tightest lens the drone may use. Lower FOV is more zoomed in." },
			{ kind = "number", label = "Drone zoom out", key = "drone_fov_max", desc = "Widest lens the drone may use. Higher FOV is more zoomed out." },
			{ kind = "enum", label = "Close family zoom", key = "burnout_zoom_close", names = { close = "Close", mid = "Mid", far = "Far" }, desc = "Burnout and 360 shot for cars and motorcycles. Default Close." },
			{ kind = "enum", label = "Mid family zoom", key = "burnout_zoom_mid", names = { close = "Close", mid = "Mid", far = "Far" }, desc = "Burnout and 360 shot for SUVs, vans and pickups. Default Mid." },
			{ kind = "enum", label = "Far family zoom", key = "burnout_zoom_far", names = { close = "Close", mid = "Mid", far = "Far" }, desc = "Burnout and 360 shot for trucks and buses. Default Far." },
			{ kind = "action", label = "Reset burnout zooms", action = "reset", keys = BURN_KEYS, desc = "Put each family back on its own shot." },
			{ kind = "toggle", label = "Drunk cam", key = "drunk_enabled", desc = "A woozy GTA IV style sway for cars and bikes. Other vehicles stay steady." },
			{ kind = "number", label = "Intensity", key = "drunk_intensity", desc = "How far the camera sways and tilts." },
			{ kind = "number", label = "Sway speed", key = "drunk_speed", desc = "How fast the sway drifts." },
		},
	},
	effects = {
		title = "Effects",
		tab = "more",
		items = {
			{ kind = "number", label = "Effects strength", key = "fx_strength", desc = "How strong every speed and nitro effect is. Saved with camera presets." },
			{ kind = "number", label = "Speed FOV", key = "speed_fov", desc = "How much wider the lens gets at high speed." },
			{ kind = "toggle", label = "Speed rumble", key = "speed_rumble", desc = "A light, fast rumble at high speed." },
			{ kind = "toggle", label = "Nitro effects", key = "nos_enabled", desc = "Everything below kicks in while nitro fires." },
			{ kind = "number", label = "FOV punch", key = "nos_fov", desc = "The most nitro widens the lens, at the peak of the punch, on any preset." },
			{ kind = "toggle", label = "Camera kick", key = "nos_kick", desc = "The camera drops back and down, as if the car pulls away from it." },
			{ kind = "toggle", label = "Rumble", key = "nos_rumble", desc = "A strong, fast shake while boosting." },
			{ kind = "toggle", label = "Edge streaks", key = "nos_streaks", desc = "White speed lines racing past the edges of the screen." },
			{ kind = "toggle", label = "3D wind streaks", key = "nos_wind", desc = "Faint white streaks of wind in the world, rushing past the car." },
			{ kind = "toggle", label = "Drift cam", key = "drift_enabled", desc = "While you slide, the camera follows where the car travels, so you see its side." },
			{ kind = "number", label = "Drift freedom", key = "drift_freedom", desc = "How much of the slide the camera lets show. Saved with camera presets." },
		},
	},
	colors = {
		title = "Colors",
		tab = "navigation",
		items = {
			{ kind = "color", label = "Mission preset", key = "mission_color", desc = "Cycle preset colors with Left and Right." },
			{ kind = "channel", label = "Mission red", key = "mission_color", channel = 1, desc = "Red channel, 0 to 255." },
			{ kind = "channel", label = "Mission green", key = "mission_color", channel = 2, desc = "Green channel, 0 to 255." },
			{ kind = "channel", label = "Mission blue", key = "mission_color", channel = 3, desc = "Blue channel, 0 to 255." },
			{ kind = "hex", label = "Mission hex", key = "mission_color", desc = "Type a hex color such as FF69B4." },
			{ kind = "color", label = "Waypoint preset", key = "waypoint_color", desc = "Cycle preset colors with Left and Right." },
			{ kind = "channel", label = "Waypoint red", key = "waypoint_color", channel = 1, desc = "Red channel, 0 to 255." },
			{ kind = "channel", label = "Waypoint green", key = "waypoint_color", channel = 2, desc = "Green channel, 0 to 255." },
			{ kind = "channel", label = "Waypoint blue", key = "waypoint_color", channel = 3, desc = "Blue channel, 0 to 255." },
			{ kind = "hex", label = "Waypoint hex", key = "waypoint_color", desc = "Type a hex color such as 5AC8FA." },
			{ kind = "action", label = "Reset colors", action = "reset", keys = COLOR_KEYS, desc = "Barbie Pink for missions, Light Blue for waypoints." },
		},
	},
	combat = {
		title = "Combat",
		tab = "more",
		items = {
			{ kind = "toggle", label = "Hand off camera on aim", key = "combat_handoff", desc = "Glide to the game's drive-by camera while you aim or shoot." },
			{ kind = "toggle", label = "Hide arrows in combat", key = "combat_hide_arrows", desc = "Fade the arrows out while you aim or shoot." },
			{ kind = "number", label = "Blend duration", key = "blend_seconds", desc = "How long the camera glide takes." },
			{ kind = "number", label = "Return delay", key = "return_delay", desc = "Quiet time before CineCam comes back." },
			{ kind = "toggle", label = "Aim intent key", key = "aim_key_enabled", desc = "Start the handoff the moment the aim key is pressed." },
			{ kind = "bind", label = "Aim key", key = "aim_key", desc = "Press Enter, then the key or button you aim with." },
		},
	},
	hotkeys = {
		title = "Hotkeys",
		tab = "more",
		items = {
			{ kind = "bind", label = "Open menu", key = "menu_key", desc = "Press Enter, then the new key or pad button." },
			{ kind = "bind", label = "Toggle CineCam", key = "cam_key", desc = "Press Enter, then the new key or pad button." },
			{ kind = "bind", label = "Override preset key", key = "override_key", desc = "Switches the override preset on and off. Pick the forced preset on the Presets tab." },
			{ kind = "bind", label = "Override preset pad", key = "override_pad", desc = "The pad button for the override preset. Share on Xbox Series pads and DualSense." },
			{ kind = "action", label = "Reset hotkeys", action = "reset", keys = HOTKEY_KEYS, desc = "F2 for the menu, F3 for the camera, Home and pad Share for the override preset." },
			{ kind = "info", label = "Also in VISE Menu", info = "vise_menu" },
		},
	},
	saved = {
		title = "Saved settings",
		tab = "more",
		items = {
			{ kind = "action", label = "Save settings", action = "profile_save", desc = "Save every CineCam setting, the live look, the active preset, family zooms, Auto-center and the overlay theme." },
			{ kind = "toggle", label = "Load saved settings on start", key = "profile_autoload", desc = "On: every game start or mod restart loads your saved settings. Off: CineCam starts where you left off." },
			{ kind = "action", label = "Load saved settings now", action = "profile_load", desc = "Go back to your saved settings, dropping any changes since." },
			{ kind = "action", label = "Delete saved settings", action = "profile_clear", desc = "Forget the saved settings. CineCam starts where you left off." },
			{ kind = "info", label = "Saved", info = "profile" },
		},
	},
	about = {
		title = "About",
		tab = "more",
		credits = true,
		items = {},
	},
	debug = {
		title = "Debug",
		tab = "more",
		wide = true,
		items = {
			{ kind = "info", label = "Camera", info = "camera" },
			{ kind = "info", label = "Collision", info = "collision" },
			{ kind = "toggle", label = "Probes see foliage", key = "cam_probe_foliage", desc = "Test switch. Off: camera collision ignores trees, bushes and leaves." },
			{ kind = "info", label = "Last key", info = "keys" },
			{ kind = "info", label = "Motion", info = "motion" },
			{ kind = "info", label = "Effects", info = "fx" },
			{ kind = "info", label = "Combat", info = "combat" },
			{ kind = "info", label = "Scene", info = "scene" },
			{ kind = "info", label = "Route", info = "route" },
			{ kind = "info", label = "Next turn", info = "turn" },
			{ kind = "info", label = "Road band", info = "road" },
			{ kind = "info", label = "Objects", info = "objects" },
			{ kind = "info", label = "Projection", info = "projection" },
			{ kind = "info", label = "Raster", info = "raster" },
			{ kind = "info", label = "VISE Menu", info = "vise_menu" },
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

function Menu.close()
	open = false
	capture = nil
	typing = nil
	table.clear(held)
	stick.up, stick.down, stick.left, stick.right = false, false, false, false
	on_tabs = false
	reset_mouse()
	hit = nil
	release_game_input()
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
	return if i ~= nil then Config.PRESETS[i].name else "Custom"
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
	elseif item.kind == "action" then
		if item.action == "close" then
			Menu.close()
		elseif item.action == "reset" then
			for _, key in item.keys do
				Config.reset(key)
			end
			Menu.toast("Reset to defaults")
		elseif item.action == "preset_new" then
			Menu.begin_preset_name("new")
		elseif item.action == "preset_save" then
			local _, message = Presets.save_active()
			Menu.toast(message)
		elseif item.action == "preset_rename" then
			Menu.begin_preset_name("rename")
		elseif item.action == "preset_delete" then
			local _, message = Presets.delete_active()
			Menu.toast(message)
		elseif item.action == "preset_save_user" then
			if Presets.can_overwrite() then
				local _, message = Presets.save_active()
				Menu.toast(message)
			else
				Menu.begin_preset_name("new")
			end
		elseif item.action == "preset_reset" then
			local key = Presets.active_key()
			if type(key) == "string" then
				Presets.apply(key)
				Menu.toast("Preset restored")
			else
				Presets.reset_to_default()
				Menu.toast("Cinematic chase restored")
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
		Menu.toast("Rebind timed out")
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
		Menu.toast("Rebind cancelled")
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
		Config.set(key, bind)
		Menu.toast("Bound to " .. Config.bind_label(bind))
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
	-- give look, driving and the mouse back on that same tick, or VODKA keeps the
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
				vise.log("vicecam: could not hold game input for the menu (" .. tostring(err) .. ")")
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
	if vise.ui ~= nil and vise.ui.viewport_size ~= nil then
		local ok, vw, vh = pcall(vise.ui.viewport_size)
		if ok and type(vw) == "number" and type(vh) == "number" and vw > 0 and vh > 0 then
			view_w, view_h = vw, vh
			return vw, vh
		end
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
			Menu.toast("Built-in presets keep their names")
			return
		end
		typing = { kind = "rename", text = Presets.active_name() or "", replace = true }
		return
	end
	if Presets.slots_full() then
		Menu.toast(string.format("All %d custom slots are used. Delete one first", 10))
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
	if as_new or not Presets.can_overwrite() then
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
			Menu.toast(if job.kind == "hex" then "Color cancelled" else "Name cancelled")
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
			Menu.toast("Color set")
		else
			Menu.toast("Use six hex digits, such as FF69B4")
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
				"vicecam: menu pointer follows the mouse at %.0f, %.0f cursor=%.3f,%.3f view=%.0fx%.0f",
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
			"vicecam: menu pointer fallback cursor=%.3f,%.3f raw=%.3f,%.3f look=%.3f,%.3f stick=%.3f,%.3f view=%.0fx%.0f",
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

local fonts = { loaded_for = 0, title = nil :: number?, body = nil :: number?, bold = nil :: number?, tag = nil :: number?, version = nil :: number? }
local FONT_REGULAR = "vicecam_fonts/segoeui.ttf"
local FONT_BOLD = "vicecam_fonts/segoeuib.ttf"

local function load_fonts(scale: number)
	local key = math.floor(scale * 100 + 0.5)
	if fonts.loaded_for == key then
		return
	end
	fonts.loaded_for = key
	local function load(path: string, px: number): number?
		local ok, id = pcall(vise.ui.load_font, path, math.clamp(math.floor(px + 0.5), 6, 128))
		return if ok then id else nil
	end
	fonts.title = load(FONT_BOLD, 28 * scale)
	fonts.body = load(FONT_REGULAR, 17 * scale)
	fonts.bold = load(FONT_BOLD, 15 * scale)
	fonts.tag = load(FONT_BOLD, 12 * scale)
	fonts.version = load(FONT_BOLD, 30 * scale)
end

local function measure(text: string, font: number?): (number, number)
	local ok, w, h = pcall(vise.ui.measure_text, text, font)
	if ok and type(w) == "number" and w > 0 and type(h) == "number" and h > 0 then
		return w, h
	end
	return #text * 7, 14
end

local function rect(x: number, y: number, w: number, h: number, c: { number }, a: number?, rounding: number?)
	vise.ui.draw_rect(x, y, w, h, c[1], c[2], c[3], a or c[4] or 1, rounding or 0)
end

local function outline(x: number, y: number, w: number, h: number, c: { number }, a: number?, rounding: number?)
	vise.ui.draw_rect_outline(x, y, w, h, c[1], c[2], c[3], a or c[4] or 1, rounding or 0, 1)
end

local function text(x: number, y: number, s: string, c: { number }, font: number?, a: number?)
	vise.ui.draw_text(math.floor(x + 0.5), math.floor(y + 0.5), s, c[1], c[2], c[3], a or c[4] or 1, font)
end

local function line(x1: number, y1: number, x2: number, y2: number, c: { number }, t: number)
	vise.ui.draw_line(x1, y1, x2, y2, c[1], c[2], c[3], c[4] or 1, t)
end

-- Dark panel ramps only span a dozen 8-bit levels, so plain bands show hard steps.
-- Rows are 2 px with exact edges (overlap at partial alpha draws dark seams), and each
-- channel is rounded against a 4-row ordered threshold so neighbouring levels interleave.
local GRADIENT_ROW = 2
local DITHER = { 0.125, 0.625, 0.375, 0.875 }

local function vgradient(x: number, y: number, w: number, h: number, top: { number }, bottom: { number })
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
	if vise.ui.draw_image == nil then
		return false
	end
	local ok, drawn = pcall(vise.ui.draw_image, path, x, y, w, h, 1, 1, 1, 1)
	return ok and drawn == true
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

local function bar_slider(right_x: number, cy: number, key: string, selected: boolean, size: number, pal): (number, number)
	local schema = Config.schema(key)
	local v = Config.get(key)
	local label = Config.format(key)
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
	add_wrap("body", "Driving camera for GTA VI.")
	add("gap", "")
	add("head", "MADE BY")
	add("body", "HungryBamba")
	add("muted", "@etaif725 on GitHub")
	add("gap", "")
	add("head", "THANKS")
	add_wrap("body", "VODKA by skuza and contributors")
	add_wrap("body", "VISE by letilav0 and contributors")
	add("gap", "")
	add("head", "DISCLAIMER")
	add_wrap("body", "ViceCam was created by PEVsufferer. CineCam is a separate mod.")
	add_wrap("muted", "Fan-made for single-player. Not affiliated with Rockstar Games, Take-Two Interactive, or any vehicle manufacturer.")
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
	local vw, vh = vise.ui.viewport_size()
	if vw <= 0 or vh <= 0 then
		return
	end
	view_w, view_h = vw, vh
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
	local about = if credits then about_blocks(menu_w - 2 * pad) else nil
	local list_h = rows * row_h
	if about ~= nil then
		list_h = pad
		for _, line in about do
			list_h += about_line_h(line.style, s)
		end
		list_h += pad
	end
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
		local tw, th = measure(tdef.label, fonts.bold)
		text(tx + (tab_w - tw) / 2, y + header_h + (tab_h - th) / 2, tdef.label, if active then pal.text else pal.muted, fonts.bold)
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
			local hdr = string.upper(item.label)
			local _, hh = measure(hdr, fonts.bold)
			text(x + pad, cy - hh / 2, hdr, pal.accent, fonts.bold)
		else
			local row_label = if item.label_fn ~= nil then item.label_fn() else item.label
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
				row_hit.left_x = slider_value(right, cy, if pinned ~= nil then Scenarios.label(pinned) else "Auto", selected, s, pal)
			elseif kind == "enum" then
				local v = Config.get(item.key)
				row_hit.left_x = slider_value(right, cy, item.names[v] or tostring(v), selected, s, pal)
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
					label = "Press a key..."
				elseif item.key == "aim_key" and not Config.get("aim_key_enabled") then
					label = Config.bind_label(Config.get(item.key)) .. " (off)"
				else
					label = Config.bind_label(Config.get(item.key))
				end
				local bw, bh = measure(label, fonts.bold)
				text(right - bw, cy - bh / 2, label, pal.text, fonts.bold)
			elseif kind == "page" then
				chevron(right, cy, 1, pal.accent, s)
			elseif kind == "info" then
				local v = info_value(item)
				local vw2, vh2 = measure(v, fonts.body)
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
		then "Press a key or pad button   Esc cancels"
		elseif typing ~= nil then (if typing.kind == "hex" then "Type a hex color   Enter sets   Esc cancels" else "Type a name   Enter saves   Esc cancels")
		elseif credits then "Esc  Back"
		else "Mouse or arrows    Enter    Esc Close"
	local _, hh = measure(chips, fonts.tag)
	text(x + pad, fy + (footer_h - hh) / 2, chips, pal.muted, fonts.tag)

	local item = items[sel]
	if typing ~= nil then
		local title = if typing.kind == "hex" then "Hex color" elseif typing.kind == "rename" then "Rename preset" else "Name this preset"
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
	elseif (not credits) and item ~= nil and item.desc ~= nil then
		local lines = wrap(item.desc, menu_w - 2 * pad)
		local _, lh = measure("Ag", fonts.body)
		local dh = #lines * (lh + 3 * s) + 2 * pad - 3 * s
		local dy = fy + footer_h + 6 * s
		rect(x + 4, dy + 4, menu_w, dh, SHADOW)
		rect(x, dy, menu_w, dh, pal.panel)
		rect(x, dy, menu_w, 2, pal.accent)
		for li, l in lines do
			text(x + pad, dy + pad + (li - 1) * (lh + 3 * s), l, pal.text, fonts.body)
		end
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
