--!nonstrict
-- ViceCam in-game menu, drawn on the VISE HUD overlay in the look of VISE Menu's default
-- "Classic Blue" theme: gradient banner, black breadcrumb bar, striped rows, a white selection
-- bar with an accent edge, ON/OFF pills, "< value >" sliders and a description panel.
-- Input is read in tick(); draw() only renders state, so it is safe in the HUD callback.

local Config = require("vicecam_config")
local Presets = require("vicecam_presets")
local Profile = require("vicecam_profile")

local Menu = {}

local VK_BACK, VK_RETURN, VK_ESCAPE = 0x08, 0x0D, 0x1B
local VK_LEFT, VK_UP, VK_RIGHT, VK_DOWN = 0x25, 0x26, 0x27, 0x28
local REPEAT_DELAY, REPEAT_RATE = 0.35, 0.06
local CAPTURE_TIMEOUT = 8.0
local MAX_ROWS = 12
local CHANNEL_STEP = 5

local PAD_BUTTONS = {
	"A", "B", "X", "Y", "LB", "RB", "LT", "RT", "LS", "RS", "START", "BACK",
	"DPAD_UP", "DPAD_DOWN", "DPAD_LEFT", "DPAD_RIGHT",
}

-- VISE Menu "Classic Blue" palette (plugins/vise-menu/src/menu_ui.cpp).
local function rgba(r: number, g: number, b: number, a: number?): { number }
	return { r / 255, g / 255, b / 255, (a or 255) / 255 }
end
local HEADER_TOP = rgba(24, 78, 174, 250)
local HEADER_BOTTOM = rgba(11, 45, 113, 250)
local ACCENT = rgba(78, 158, 255)
local ACCENT_DIM = rgba(78, 158, 255, 115)
local SUB_BG = rgba(0, 0, 0, 248)
local LIST_TOP = rgba(15, 22, 34, 220)
local LIST_BOTTOM = rgba(10, 14, 22, 235)
local FOOTER_BG = rgba(9, 20, 38, 242)
local SEL_TOP = rgba(244, 247, 252, 250)
local SEL_BOTTOM = rgba(230, 236, 244, 248)
local TEXT = rgba(236, 241, 248, 245)
local SEL_TEXT = rgba(11, 14, 20)
local MUTED = rgba(148, 163, 184, 200)
local TOGGLE_ON = rgba(46, 230, 138)
local TOGGLE_ON_SEL = rgba(13, 138, 78)
local SHADOW = rgba(0, 0, 0, 72)

local COLOR_KEYS = { "mission_color", "waypoint_color" }
local HOTKEY_KEYS = { "menu_key", "cam_key", "shop_preview_key" }

local PAGES = {
	root = {
		title = "Main Menu",
		items = {
			{ kind = "page", label = "Camera", page = "camera", desc = "Where the camera sits and how it follows the car." },
			{ kind = "page", label = "Effects", page = "effects", desc = "Speed, nitro and drift: lens punch, rumble, streaks and the drift cam." },
			{ kind = "page", label = "Arrows", page = "arrows", desc = "Turn chevrons: look, distance window and depth." },
			{ kind = "page", label = "Colors", page = "colors", desc = "Mission and waypoint arrow colors, presets or custom RGB." },
			{ kind = "page", label = "Combat", page = "combat", desc = "How the mod steps aside while you aim or shoot from a vehicle." },
			{ kind = "page", label = "Hotkeys", page = "hotkeys", desc = "Rebind the menu and camera keys." },
			{ kind = "page", label = "Debug", page = "debug", desc = "Live state of the camera, route, arrows and probes." },
			{ kind = "enum", label = "Units", key = "units", names = { imperial = "Imperial (ft)", metric = "Metric (m)" }, desc = "Units used for every distance in the menus." },
			{ kind = "header", label = "Saved settings" },
			{ kind = "action", label = "Save settings", action = "profile_save", desc = "Save every ViceCam setting and the current preset. ViceCam starts with them every time." },
			{ kind = "toggle", label = "Load saved settings on start", key = "profile_autoload", desc = "On: every game start or mod restart loads your saved settings. Off: ViceCam starts where you left off." },
			{ kind = "action", label = "Load saved settings now", action = "profile_load", desc = "Go back to your saved settings, dropping any changes since." },
			{ kind = "action", label = "Delete saved settings", action = "profile_clear", desc = "Forget the saved settings. ViceCam starts where you left off." },
			{ kind = "info", label = "Saved", info = "profile" },
			{ kind = "action", label = "Close", action = "close", desc = "Close the ViceCam menu." },
		},
	},
	camera = {
		title = "Camera",
		items = {
			{ kind = "toggle", label = "ViceCam", key = "cam_enabled", desc = "Turns the ViceCam driving camera on or off." },
			{ kind = "enum", label = "Mode", key = "cam_mode", names = { hotkey = "Hotkey", auto = "Auto" }, desc = "Hotkey: the camera key switches the view. Auto: it turns on when you get in a vehicle." },
			{ kind = "toggle", label = "ViceCam in mod shops", key = "shop_vicecam", desc = "Off: car shops and mod shops keep the game camera. On: ViceCam stays on while you customize the car." },
			{ kind = "header", label = "Presets" },
			{ kind = "preset", label = "Preset", desc = "Left and Right switch presets live. The preset you load or save is the one ViceCam starts with." },
			{ kind = "action", label = "Save as new preset", action = "preset_new", desc = "Save the current camera settings as a new custom preset (up to 10)." },
			{
				kind = "action",
				action = "preset_save",
				label_fn = function()
					return if Presets.can_overwrite() then "Save to " .. (Presets.active_name() or "preset") else "Save to preset (custom only)"
				end,
				desc = "Overwrite the current custom preset with the settings below.",
			},
			{
				kind = "action",
				action = "preset_delete",
				label_fn = function()
					return if Presets.can_overwrite() then "Delete " .. (Presets.active_name() or "preset") else "Delete preset (custom only)"
				end,
				desc = "Delete the current custom preset. The camera keeps its current settings.",
			},
			{ kind = "header", label = "Position" },
			{ kind = "number", label = "Distance", key = "cam_distance", desc = "How far behind the car the camera floats." },
			{ kind = "number", label = "Height", key = "cam_height", desc = "How high above the car the camera floats." },
			{ kind = "number", label = "Pitch", key = "cam_pitch", desc = "How steeply the camera looks down." },
			{ kind = "number", label = "Field of view", key = "cam_fov", desc = "Camera field of view." },
			{ kind = "header", label = "Motion" },
			{ kind = "number", label = "Smoothing", key = "cam_smoothing", desc = "How quickly the camera swings around with the car. Higher is snappier." },
			{ kind = "toggle", label = "Reverse flip", key = "cam_reverse_flip", desc = "Swing the camera to the front of the car while reversing. Look around and the reverse shot waits. Gas brings chase back." },
			{ kind = "toggle", label = "Camera collision", key = "cam_collision", desc = "Keep the camera out of walls, hulls and low ceilings, and keep your car in the shot. It rises over the car when there is no room behind it." },
			{ kind = "toggle", label = "Look around", key = "cam_look", desc = "Mouse or right stick swings the camera around the car. Height stays with the road. Auto-center decides when the shot returns behind the car." },
			{ kind = "enum", label = "Auto-center", key = "cam_autocenter", names = { console = "Console", off = "Off", ["1.5"] = "1.5 s" }, desc = "Match Keyboard vehicle controls. Console is vanilla. Off keeps the look. 1.5 s waits 1.5 seconds after you let go." },
			{ kind = "enum", label = "Burnout zoom", key = "burnout_zoom", names = { auto = "Auto", close = "Close", mid = "Mid", far = "Far" }, desc = "Auto picks a zoom for the vehicle. Close is cars and motorcycles. Mid is SUVs, vans and pickups. Far is trucks and buses." },
			{ kind = "header", label = "Drunk cam" },
			{ kind = "toggle", label = "Drunk cam", key = "drunk_enabled", desc = "A woozy GTA IV style sway for cars and bikes. Other vehicles stay steady." },
			{ kind = "number", label = "Intensity", key = "drunk_intensity", desc = "How far the camera sways and tilts." },
			{ kind = "number", label = "Sway speed", key = "drunk_speed", desc = "How fast the sway drifts." },
			{ kind = "action", label = "Reset camera to Cinematic chase", action = "preset_default", desc = "Load the Cinematic chase preset, the default look. Your custom presets stay." },
		},
	},
	effects = {
		title = "Effects",
		items = {
			{ kind = "number", label = "Effects strength", key = "fx_strength", desc = "How strong every speed and nitro effect is. Saved with camera presets." },
			{ kind = "header", label = "Speed" },
			{ kind = "number", label = "Speed FOV", key = "speed_fov", desc = "How much wider the lens gets at high speed." },
			{ kind = "toggle", label = "Speed rumble", key = "speed_rumble", desc = "A light, fast rumble at high speed." },
			{ kind = "header", label = "Nitro" },
			{ kind = "toggle", label = "Nitro effects", key = "nos_enabled", desc = "Everything below kicks in while nitro fires." },
			{ kind = "number", label = "FOV punch", key = "nos_fov", desc = "The most nitro widens the lens, at the peak of the punch, on any preset. It overshoots, then settles a little narrower." },
			{ kind = "toggle", label = "Camera kick", key = "nos_kick", desc = "The camera drops back and down, as if the car pulls away from it." },
			{ kind = "toggle", label = "Rumble", key = "nos_rumble", desc = "A strong, fast shake while boosting." },
			{ kind = "toggle", label = "Edge streaks", key = "nos_streaks", desc = "White speed lines racing past the edges of the screen." },
			{ kind = "toggle", label = "3D wind streaks", key = "nos_wind", desc = "Faint white streaks of wind in the world, rushing past the car." },
			{ kind = "header", label = "Drift" },
			{ kind = "toggle", label = "Drift cam", key = "drift_enabled", desc = "While you slide, the camera follows where the car travels, so you see its side." },
			{ kind = "number", label = "Drift freedom", key = "drift_freedom", desc = "How much of the slide the camera lets show. Saved with camera presets." },
		},
	},
	arrows = {
		title = "Arrows",
		items = {
			{ kind = "toggle", label = "Turn arrows", key = "arrows_enabled", desc = "Neon chevrons over the lane at the next turn on your GPS route." },
			{ kind = "toggle", label = "Road line", key = "road_enabled", desc = "Chevrons follow your GPS route and turn red near the destination." },
			{ kind = "header", label = "Look" },
			{ kind = "color", label = "Mission color", key = "mission_color", desc = "Color while a mission route is active." },
			{ kind = "color", label = "Waypoint color", key = "waypoint_color", desc = "Color for your own map waypoint." },
			{ kind = "number", label = "Brightness", key = "arrow_opacity", desc = "How bright the chevrons glow." },
			{ kind = "number", label = "Arrows", key = "arrow_count", desc = "How many arrows in the row, two chevrons each." },
			{ kind = "number", label = "Glow", key = "glow", desc = "Strength of the neon light running along the chevrons. 0 turns it off." },
			{ kind = "number", label = "Road opacity", key = "road_opacity", desc = "How solid the road band is. Below 100% the game draws it dithered." },
			{ kind = "header", label = "Distance" },
			{ kind = "number", label = "Appear within", key = "show_distance", desc = "Arrows start to appear when the turn is this close. The road band reaches this far too (up to 315 ft)." },
			{ kind = "number", label = "Fade length", key = "fade_distance", desc = "How gradually the arrows fade out on approach." },
			{ kind = "number", label = "Hide closer than", key = "hide_distance", desc = "Arrows stay full until close, then ease out and are gone at this distance, before you start turning. Each turn shows once." },
		},
	},
	colors = {
		title = "Colors",
		items = {
			{ kind = "header", label = "Mission" },
			{ kind = "color", label = "Preset", key = "mission_color", desc = "Cycle preset colors with Left and Right." },
			{ kind = "channel", label = "Red", key = "mission_color", channel = 1, desc = "Red channel, 0 to 255." },
			{ kind = "channel", label = "Green", key = "mission_color", channel = 2, desc = "Green channel, 0 to 255." },
			{ kind = "channel", label = "Blue", key = "mission_color", channel = 3, desc = "Blue channel, 0 to 255." },
			{ kind = "hex", label = "Hex", key = "mission_color" },
			{ kind = "header", label = "Waypoint" },
			{ kind = "color", label = "Preset", key = "waypoint_color", desc = "Cycle preset colors with Left and Right." },
			{ kind = "channel", label = "Red", key = "waypoint_color", channel = 1, desc = "Red channel, 0 to 255." },
			{ kind = "channel", label = "Green", key = "waypoint_color", channel = 2, desc = "Green channel, 0 to 255." },
			{ kind = "channel", label = "Blue", key = "waypoint_color", channel = 3, desc = "Blue channel, 0 to 255." },
			{ kind = "hex", label = "Hex", key = "waypoint_color" },
			{ kind = "action", label = "Reset colors", action = "reset", keys = COLOR_KEYS, desc = "Barbie Pink for missions, Light Blue for waypoints." },
		},
	},
	combat = {
		title = "Combat",
		items = {
			{ kind = "toggle", label = "Hand off camera on aim", key = "combat_handoff", desc = "Glide to the game's drive-by camera while you aim or shoot." },
			{ kind = "toggle", label = "Hide arrows in combat", key = "combat_hide_arrows", desc = "Fade the arrows out while you aim or shoot." },
			{ kind = "number", label = "Blend duration", key = "blend_seconds", desc = "How long the camera glide takes." },
			{ kind = "number", label = "Return delay", key = "return_delay", desc = "Quiet time before ViceCam comes back." },
			{ kind = "toggle", label = "Aim intent key", key = "aim_key_enabled", desc = "Start the handoff the moment the aim key is pressed." },
			{ kind = "bind", label = "Aim key", key = "aim_key", desc = "Press Enter, then the key or button you aim with." },
		},
	},
	hotkeys = {
		title = "Hotkeys",
		items = {
			{ kind = "bind", label = "Open menu", key = "menu_key", desc = "Press Enter, then the new key or pad button." },
			{ kind = "bind", label = "Toggle ViceCam", key = "cam_key", desc = "Press Enter, then the new key or pad button." },
			{ kind = "bind", label = "Shop preview", key = "shop_preview_key", desc = "In a mod shop the game camera takes over. Press this to look around the car with ViceCam, and press it again to give the shop camera back." },
			{ kind = "action", label = "Reset hotkeys", action = "reset", keys = HOTKEY_KEYS, desc = "Page Up for the menu, Page Down for the camera, Home for the shop preview." },
			{ kind = "info", label = "Also in VISE Menu", info = "vise_menu" },
		},
	},
	debug = {
		title = "Debug",
		wide = true,
		items = {
			{ kind = "info", label = "Camera", info = "camera" },
			{ kind = "info", label = "Collision", info = "collision" },
			{ kind = "toggle", label = "Probes see foliage", key = "cam_probe_foliage", desc = "Test switch. Off: camera collision ignores bushes and leaves. Check that walls and fences still stop the camera before relying on it." },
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
local page = "root"
local stack: { { page: string, sel: number } } = {}
local sel = 1
local scroll = 0
local capture: any = nil
local toast_text: string? = nil
local toast_until = 0.0
local shop_hint: string? = nil
local clock = 0.0
local held: { [string]: any } = {}
local stick = { up = false, down = false, left = false, right = false } -- thumbstick directions held
local info: { [string]: () -> string } = {}
local function selectable(item): boolean
	return item.kind ~= "hex" and item.kind ~= "info" and item.kind ~= "header"
end

local function first_selectable(items): number
	for i, item in items do
		if selectable(item) then
			return i
		end
	end
	return 0
end

local function go(page_name: string)
	page = page_name
	sel = first_selectable(PAGES[page].items)
	scroll = 0
end

function Menu.toast(text: string, seconds: number?)
	toast_text = text
	toast_until = clock + (seconds or 1.6)
end

function Menu.set_shop_hint(text: string?)
	shop_hint = text
end

function Menu.set_info(name: string, fn: () -> string)
	info[name] = fn
end
function Menu.is_open(): boolean
	return open
end

function Menu.capturing(): boolean
	return capture ~= nil
end

function Menu.close()
	open = false
	capture = nil
	table.clear(held)
	stick.up, stick.down, stick.left, stick.right = false, false, false, false
end

-- Opens the menu on a page (used by the VISE Menu pages for key rebinding).
function Menu.open(page_name: string?)
	open = true
	table.clear(stack)
	go("root")
	if page_name ~= nil and page_name ~= "root" and PAGES[page_name] ~= nil then
		table.insert(stack, { page = "root", sel = sel })
		go(page_name)
	end
end

-- True on the press and then at the repeat rate while held (faster with `rate_scale` < 1).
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

-- Thumbsticks: either stick moves through the menu like the D-pad. A direction engages past
-- STICK_ON and lets go below STICK_OFF, so a stick resting near the edge does not flutter, and
-- only the stronger axis counts, so a diagonal never moves both ways. A full push repeats faster.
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

-- Strongest push of the two sticks on one axis.
local function stick_axis(left_name: string, right_name: string): number
	local a, b = axis(left_name), axis(right_name)
	return if math.abs(a) >= math.abs(b) then a else b
end

local function read_stick(): (number, number)
	local x, y = stick_axis("LX", "RX"), stick_axis("LY", "RY")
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

-- Shared with the VISE Menu pages: cycles a preset color one step.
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

local function adjust(item, dir: number)
	local key = item.key
	if item.kind == "toggle" then
		Config.set(key, not Config.get(key))
	elseif item.kind == "enum" then
		local options = Config.schema(key).options
		local i = table.find(options, Config.get(key)) or 1
		Config.set(key, options[(i - 1 + dir) % #options + 1])
	elseif item.kind == "number" then
		Config.step(key, dir)
	elseif item.kind == "preset" then
		Presets.cycle(dir)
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
			local _, message = Presets.save_new()
			Menu.toast(message)
		elseif item.action == "preset_save" then
			local _, message = Presets.save_active()
			Menu.toast(message)
		elseif item.action == "preset_delete" then
			local _, message = Presets.delete_active()
			Menu.toast(message)
		elseif item.action == "preset_default" then
			Presets.reset_to_default()
			Menu.toast("Cinematic chase loaded")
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
	elseif item.kind == "toggle" or item.kind == "enum" or item.kind == "color" or item.kind == "preset" then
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
		-- Wait until the Enter / A that started the rebind is let go.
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
		-- Swallow the press so the new key does not also trigger its action this tick.
		held["capture"] = true
	end
end

-- While the menu is open, the same arrows, D-pad, sticks and face buttons still reach the
-- game. Disable those actions every tick, and debounce a held press so a missed frame does
-- not let Quick Navigation, the phone, indicators or a jump through. Throttle and brake stay
-- live so the car can keep rolling. Game scripts pass true as the third argument.
local MENU_PADS = { 0, 1, 2 }
local MENU_ACTIONS = {
	0x4CF871D0, -- INPUT_PHONE, D-pad Up / arrow
	0xD2EE3B1E, -- INPUT_CELLPHONE_UP
	0x82196002, -- INPUT_CELLPHONE_DOWN
	0x3ABBE990, -- INPUT_CELLPHONE_LEFT
	0xD25EFDCD, -- INPUT_CELLPHONE_RIGHT
	0xDC264018, -- INPUT_CELLPHONE_SELECT
	0xDD833287, -- INPUT_CELLPHONE_CANCEL
	0x1036A436, -- INPUT_VEH_INDICATOR_LEFT
	0xC870B7ED, -- INPUT_VEH_INDICATOR_RIGHT
	0xF1301666, -- INPUT_VEH_HEADLIGHT, D-pad Right in a vehicle
	0x73846677, -- INPUT_DETONATE, D-pad Right on foot
	0x580C4473, -- INPUT_HUD_SPECIAL
	0x0F39B3D4, -- INPUT_SELECT_RADAR_MODE
	0xCEE12B50, -- INPUT_SPECIAL_ABILITY
	0x6319DB71, -- INPUT_FRONTEND_UP
	0x05CA7C52, -- INPUT_FRONTEND_DOWN
	0xA65EBAB4, -- INPUT_FRONTEND_LEFT
	0xDEB34313, -- INPUT_FRONTEND_RIGHT
	0xC7B5340A, -- INPUT_FRONTEND_ACCEPT
	0x156F7119, -- INPUT_FRONTEND_CANCEL
	0xFB56DD5B, -- INPUT_FRONTEND_AXIS_X
	0x091178D0, -- INPUT_FRONTEND_AXIS_Y
	0x911CB09E, -- INPUT_GAME_MENU_UP
	0x4403F97F, -- INPUT_GAME_MENU_DOWN
	0xAD7FCC5B, -- INPUT_GAME_MENU_LEFT
	0x65F9EC5B, -- INPUT_GAME_MENU_RIGHT
	0x0DC15ADD, -- INPUT_SCRIPT_PAD_UP
	0xB1DA5574, -- INPUT_SCRIPT_PAD_DOWN
	0x1AF81D9E, -- INPUT_SCRIPT_PAD_LEFT
	0x82A9B758, -- INPUT_SCRIPT_PAD_RIGHT
	0x22E0F7E7, -- INPUT_VEH_NEXT_RADIO
	0x9785CE13, -- INPUT_VEH_PREV_RADIO
	0x4915AC0A, -- INPUT_VEH_RADIO_WHEEL
	0x972F8D1E, -- INPUT_CHARACTER_WHEEL
	0xAC4BD4F1, -- INPUT_OPEN_WHEEL_MENU
	0x1F6D95E5, -- INPUT_SELECT_ITEM_WHEEL
	0x7F8D09B8, -- INPUT_NEXT_CAMERA
	0xD3D76761, -- INPUT_VEH_CIN_CAM
	0xEB707BE1, -- INPUT_OBJECTIVE
	0xDE471B4D, -- INPUT_QUICK_NAVIGATION
	0x018CD0E4, -- INPUT_PARTNER_MENU
	0x0A0065F5, -- INPUT_VEHICLE_MENU
	0xD5503817, -- INPUT_RADIO_MENU
	0x9CFBEBA6, -- INPUT_WAINK_APP
	0xB73BCA77, -- INPUT_CONTEXT
	0xD9D0E1C0, -- INPUT_JUMP, A
	0xDB096B85, -- INPUT_DUCK, B
	0xCEFD9220, -- INPUT_ENTER
	0xFEFAB9B4, -- INPUT_VEH_EXIT
	0x4D8FB4C1, -- INPUT_MOVE_LR
	0xFDA83190, -- INPUT_MOVE_UD
	0xF1E2852C, -- INPUT_VEH_MOVE_LR
	0x8A81C00C, -- INPUT_VEH_MOVE_UD
	0xDEBD7EF6, -- INPUT_VEH_MOVE_UP_ONLY
	0x16D73E1D, -- INPUT_VEH_MOVE_DOWN_ONLY
	0x9DF54706, -- INPUT_VEH_MOVE_LEFT_ONLY
	0x97A8FD98, -- INPUT_VEH_MOVE_RIGHT_ONLY
	0xA987235F, -- INPUT_LOOK_LR
	0xD2047988, -- INPUT_LOOK_UD
}
local menu_input_warned = false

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
		if input.is_key_down(0x0D) or input.is_key_down(0x08) then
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

-- Returns true when the menu used the menu key this tick.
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

	if Config.bind_pressed(Config.values.menu_key) then
		if open then
			Menu.close()
		else
			Menu.open("root")
			hold_game_input()
		end
		return true
	end
	if not open then
		return false
	end
	hold_game_input()

	local items = PAGES[page].items
	local sx, sy = read_stick()
	local fast_y = if math.abs(sy) > STICK_FAST then STICK_FAST_SCALE else 1
	local fast_x = if math.abs(sx) > STICK_FAST then STICK_FAST_SCALE else 1
	local up = repeating("up", vise.input.is_key_down(VK_UP) or vise.input.pad_is_down("DPAD_UP") or stick.up, dt, if stick.up then fast_y else 1)
	local down = repeating("down", vise.input.is_key_down(VK_DOWN) or vise.input.pad_is_down("DPAD_DOWN") or stick.down, dt, if stick.down then fast_y else 1)
	local left = repeating("left", vise.input.is_key_down(VK_LEFT) or vise.input.pad_is_down("DPAD_LEFT") or stick.left, dt, if stick.left then fast_x else 1)
	local right = repeating("right", vise.input.is_key_down(VK_RIGHT) or vise.input.pad_is_down("DPAD_RIGHT") or stick.right, dt, if stick.right then fast_x else 1)
	local accept = vise.input.just_pressed(VK_RETURN) or vise.input.pad_just_pressed("A")
	local cancel = vise.input.just_pressed(VK_BACK) or vise.input.pad_just_pressed("B")

	if sel > 0 and (up or down) then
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
	if cancel then
		back()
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

-- Drawing -----------------------------------------------------------------------------------

local fonts = { loaded_for = 0, title = nil :: number?, body = nil :: number?, bold = nil :: number?, tag = nil :: number? }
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
	fonts.title = load(FONT_BOLD, 30 * scale)
	fonts.body = load(FONT_REGULAR, 17 * scale)
	fonts.bold = load(FONT_BOLD, 15 * scale)
	fonts.tag = load(FONT_BOLD, 12 * scale)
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

-- Vertical gradient as stacked bands.
local function vgradient(x: number, y: number, w: number, h: number, top: { number }, bottom: { number }, bands: number)
	local bh = h / bands
	for i = 0, bands - 1 do
		local t = (i + 0.5) / bands
		local c = {
			top[1] + (bottom[1] - top[1]) * t,
			top[2] + (bottom[2] - top[2]) * t,
			top[3] + (bottom[3] - top[3]) * t,
			top[4] + (bottom[4] - top[4]) * t,
		}
		rect(x, y + i * bh, w, bh + 0.5, c)
	end
end

local function chevron(x: number, cy: number, dir: number, c: { number }, size: number)
	local w, h = 4.2 * size, 3.8 * size
	line(x - dir * w, cy - h, x, cy, c, 1.5)
	line(x, cy, x - dir * w, cy + h, c, 1.5)
end

-- Draws "< value >" right-aligned at right_x and returns the left edge used.
local function slider_value(right_x: number, cy: number, value: string, selected: boolean, size: number): number
	local arrow_w, pad = 4.2 * size, 7 * size
	local tw, th = measure(value, fonts.body)
	local col = if selected then rgba(20, 28, 40, 220) else ACCENT
	chevron(right_x, cy, 1, col, size)
	local tx = right_x - arrow_w - pad - tw
	text(tx, cy - th / 2, value, if selected then SEL_TEXT else TEXT, fonts.body)
	local left_tip = tx - pad - arrow_w
	chevron(left_tip, cy, -1, col, size)
	return left_tip
end

local function toggle_pill(right_x: number, cy: number, on: boolean, selected: boolean, size: number)
	local label = if on then "ON" else "OFF"
	local tw, th = measure(label, fonts.tag)
	local w, h = math.max(38 * size, tw + 14 * size), 17 * size
	local x0, y0 = right_x - w, cy - h / 2
	local fill, border, txt
	if on then
		if selected then
			fill, border, txt = TOGGLE_ON_SEL, TOGGLE_ON_SEL, rgba(255, 255, 255)
		else
			fill, border, txt = { TOGGLE_ON[1], TOGGLE_ON[2], TOGGLE_ON[3], 0.16 }, { TOGGLE_ON[1], TOGGLE_ON[2], TOGGLE_ON[3], 0.85 }, TOGGLE_ON
		end
	elseif selected then
		fill, border, txt = rgba(15, 23, 42, 24), rgba(15, 23, 42, 96), rgba(62, 74, 92)
	else
		fill, border, txt = rgba(255, 255, 255, 14), rgba(148, 163, 184, 90), rgba(142, 156, 176, 225)
	end
	rect(x0, y0, w, h, fill, nil, 3)
	outline(x0, y0, w, h, border, nil, 3)
	text(x0 + (w - tw) / 2, cy - th / 2, label, txt, fonts.tag)
end

local function info_value(item): string
	local fn = info[item.info]
	if fn == nil then
		return "-"
	end
	local ok, v = pcall(fn)
	return if ok then tostring(v) else "error"
end

local function draw_toast(vw: number, size: number)
	if toast_text == nil or clock >= toast_until then
		return
	end
	local fade = math.clamp((toast_until - clock) / 0.3, 0, 1)
	local w, h = measure(toast_text :: string, fonts.body)
	local bw, bh = w + 40 * size, h + 20 * size
	local x, y = (vw - bw) / 2, 36 * size
	rect(x + 3, y + 3, bw, bh, SHADOW, SHADOW[4] * fade, 6)
	rect(x, y, bw, bh, LIST_TOP, LIST_TOP[4] * fade, 6)
	rect(x, y, bw, 2, ACCENT, fade)
	text(x + 20 * size, y + (bh - h) / 2, toast_text :: string, TEXT, fonts.body, fade)
end

-- A small camera mark and the preview key, shown while a mod shop has the car.
local function draw_shop_hint(vw: number, size: number)
	if shop_hint == nil or open then
		return
	end
	local label = shop_hint :: string
	local tw, th = measure(label, fonts.body)
	local icon = 18 * size
	local bw, bh = tw + icon + 36 * size, math.max(th, icon) + 16 * size
	local x, y = (vw - bw) / 2, 36 * size
	rect(x + 3, y + 3, bw, bh, SHADOW, nil, 6)
	rect(x, y, bw, bh, LIST_TOP, nil, 6)
	rect(x, y, bw, 2, ACCENT)
	local ix, iy = x + 12 * size, y + (bh - icon) / 2
	rect(ix, iy + 4 * size, icon, icon - 6 * size, ACCENT, 0.95, 2)
	rect(ix + 5 * size, iy, 8 * size, 5 * size, ACCENT, 0.95, 1)
	rect(ix + icon * 0.32, iy + icon * 0.38, icon * 0.36, icon * 0.36, LIST_TOP, 1, icon)
	text(ix + icon + 10 * size, y + (bh - th) / 2, label, TEXT, fonts.body)
end

-- Word-wraps `s` to `width` pixels.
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

local sel_anim: number? = nil

function Menu.draw()
	local vw, vh = vise.ui.viewport_size()
	if vw <= 0 or vh <= 0 then
		return
	end
	local s = math.clamp(vh / 1080, 0.6, 2.5)
	load_fonts(s)
	draw_toast(vw, s)
	draw_shop_hint(vw, s)
	if not open then
		sel_anim = nil
		return
	end

	local pg = PAGES[page]
	local items = pg.items
	local rows = math.min(#items, MAX_ROWS)
	local menu_w = math.floor((if pg.wide then 640 else 432) * s)
	local x = math.floor(32 * s)
	local y = math.floor(0.036 * vh)
	local pad = math.floor(12 * s)
	local header_h = math.floor(math.clamp(0.095 * vh, 72, 108 * s))
	local sub_h = math.floor(math.clamp(0.034 * vh, 26, 38 * s))
	local row_h = math.floor(math.clamp(0.035 * vh, 27, 40 * s))
	local footer_h = math.floor(math.clamp(0.030 * vh, 22, 34 * s))
	local list_y = y + header_h + sub_h
	local list_h = rows * row_h
	local total_h = header_h + sub_h + list_h + footer_h

	-- Drop shadow
	rect(x + 4, y + 4, menu_w, total_h, SHADOW)

	-- 1. Banner
	vgradient(x, y, menu_w, header_h, HEADER_TOP, HEADER_BOTTOM, 10)
	vgradient(x, y, menu_w, header_h * 0.46, rgba(255, 255, 255, 30), rgba(255, 255, 255, 0), 6)
	rect(x, y + header_h - 2, menu_w, 2, ACCENT, 0.85)
	local title = "ViceCam"
	local tw, th = measure(title, fonts.title)
	local tx, ty = x + (menu_w - tw) / 2, y + (header_h - th) / 2 - 1
	text(tx + 2, ty + 2, title, rgba(0, 0, 0, 165), fonts.title)
	text(tx + 1, ty + 1, title, rgba(0, 0, 0, 105), fonts.title)
	text(tx, ty, title, rgba(255, 255, 255), fonts.title)

	-- 2. Breadcrumb bar
	rect(x, y + header_h, menu_w, sub_h, SUB_BG)
	line(x, y + header_h + sub_h - 1, x + menu_w, y + header_h + sub_h - 1, rgba(255, 255, 255, 20), 1)
	local crumb_y = y + header_h + sub_h / 2
	if page == "root" then
		local label = "MAIN MENU"
		local _, ch = measure(label, fonts.bold)
		text(x + pad, crumb_y - ch / 2, label, ACCENT, fonts.bold)
	else
		local parent = "Main  >  "
		local pw, ph = measure(parent, fonts.body)
		text(x + pad, crumb_y - ph / 2, parent, MUTED, fonts.body)
		local leaf = string.upper(pg.title)
		local _, lh = measure(leaf, fonts.bold)
		text(x + pad + pw, crumb_y - lh / 2, leaf, ACCENT, fonts.bold)
	end
	local selectable_count, sel_number = 0, 0
	for i, item in items do
		if selectable(item) then
			selectable_count += 1
			if i == sel then
				sel_number = selectable_count
			end
		end
	end
	if selectable_count > 0 then
		local counter = string.format("%d/%d", sel_number, selectable_count)
		local cw, chh = measure(counter, fonts.bold)
		text(x + menu_w - pad - cw, crumb_y - chh / 2, counter, TEXT, fonts.bold)
	end

	-- 3. Rows
	vgradient(x, list_y, menu_w, list_h, LIST_TOP, LIST_BOTTOM, 4)
	for r = 1, rows do
		if r % 2 == 0 then
			rect(x, list_y + (r - 1) * row_h, menu_w, row_h, rgba(255, 255, 255, 5))
		end
	end
	local has_scrollbar = #items > MAX_ROWS
	local scroll_reserve = if has_scrollbar then 7 else 0

	-- Smooth selection bar
	local sel_vis = sel - scroll
	if sel > 0 and sel_vis >= 1 and sel_vis <= rows then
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
		vgradient(x, by, menu_w - scroll_reserve, row_h, SEL_TOP, SEL_BOTTOM, 2)
		rect(x, by, 3, row_h, ACCENT)
	end

	for r = 1, rows do
		local i = scroll + r
		local item = items[i]
		if item == nil then
			break
		end
		local ry = list_y + (r - 1) * row_h
		local cy = ry + row_h / 2
		local selected = i == sel
		local right = x + menu_w - pad - scroll_reserve
		if item.kind == "header" then
			rect(x, ry, menu_w - scroll_reserve, row_h, rgba(0, 0, 0, 72))
			local hdr = string.upper(item.label)
			local hw, hh = measure(hdr, fonts.bold)
			text(x + pad, cy - hh / 2, hdr, ACCENT, fonts.bold)
			if x + pad + hw + 8 < right then
				line(x + pad + hw + 8, math.floor(cy), right, math.floor(cy), ACCENT_DIM, 1)
			end
		else
			local label_color = if selected then SEL_TEXT elseif selectable(item) then TEXT else MUTED
			local row_label = if item.label_fn ~= nil then item.label_fn() else item.label
			local _, lh = measure(row_label, fonts.body)
			text(x + pad, cy - lh / 2, row_label, label_color, fonts.body)

			local kind = item.kind
			if kind == "toggle" then
				toggle_pill(right, cy, Config.get(item.key) == true, selected, s)
			elseif kind == "number" then
				slider_value(right, cy, Config.format(item.key), selected, s)
			elseif kind == "preset" then
				slider_value(right, cy, Presets.label(), selected, s)
			elseif kind == "enum" then
				local v = Config.get(item.key)
				slider_value(right, cy, item.names[v] or tostring(v), selected, s)
			elseif kind == "color" then
				local left = slider_value(right, cy, Menu.color_name(item.key), selected, s)
				local sw = 14 * s
				rect(left - sw - 8 * s, cy - sw / 2, sw, sw, Config.color(item.key), 1, 3)
				outline(left - sw - 8 * s, cy - sw / 2, sw, sw, rgba(255, 255, 255, 60), nil, 3)
			elseif kind == "channel" then
				local c = { channel_values(item.key) }
				slider_value(right, cy, tostring(c[item.channel]), selected, s)
			elseif kind == "hex" then
				local hex = Config.get(item.key)
				local hw, hh = measure(hex, fonts.body)
				text(right - hw, cy - hh / 2, hex, MUTED, fonts.body)
				local sw = 14 * s
				rect(right - hw - sw - 8 * s, cy - sw / 2, sw, sw, Config.color(item.key), 1, 3)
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
				local bx = right - bw - 12 * s
				local col = if selected then SEL_TEXT else TEXT
				rect(bx, cy - bh / 2 - 3 * s, bw + 12 * s, bh + 6 * s, if selected then rgba(15, 23, 42, 24) else rgba(255, 255, 255, 14), nil, 3)
				outline(bx, cy - bh / 2 - 3 * s, bw + 12 * s, bh + 6 * s, if selected then rgba(15, 23, 42, 96) else rgba(148, 163, 184, 90), nil, 3)
				text(bx + 6 * s, cy - bh / 2, label, col, fonts.bold)
			elseif kind == "page" then
				chevron(right, cy, 1, if selected then rgba(20, 28, 40, 220) else ACCENT, s)
			elseif kind == "info" then
				local v = info_value(item)
				local vw_, vh_ = measure(v, fonts.body)
				text(right - vw_, cy - vh_ / 2, v, MUTED, fonts.body)
			end
		end
	end

	if has_scrollbar then
		local bar = list_h * MAX_ROWS / #items
		local offset = list_h * scroll / #items
		rect(x + menu_w - 5, list_y + offset, 3, bar, ACCENT, 0.7, 1)
	end

	-- 4. Footer
	local fy = list_y + list_h
	rect(x, fy, menu_w, footer_h, FOOTER_BG)
	local hint = if capture ~= nil then "Press a key or pad button   Esc cancels" else "Up/Down or sticks select   Left/Right change   Enter / A open   Backspace / B back"
	local _, hh = measure(hint, fonts.tag)
	text(x + pad, fy + (footer_h - hh) / 2, hint, MUTED, fonts.tag)

	-- 5. Description of the selected row
	local item = items[sel]
	if item ~= nil and item.desc ~= nil then
		local lines = wrap(item.desc, menu_w - 2 * pad)
		local _, lh = measure("Ag", fonts.body)
		local dh = #lines * (lh + 3 * s) + 2 * pad - 3 * s
		local dy = fy + footer_h + 6 * s
		rect(x + 4, dy + 4, menu_w, dh, SHADOW)
		rect(x, dy, menu_w, dh, LIST_TOP)
		rect(x, dy, menu_w, 2, ACCENT)
		for li, l in lines do
			text(x + pad, dy + pad + (li - 1) * (lh + 3 * s), l, TEXT, fonts.body)
		end
	end
end

return Menu
