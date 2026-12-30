--!nonstrict
-- Native input and capture remain in the tick owner. Studio draws read-only snapshots.
local Config = require("cinecam_config")
local Camera = require("cinecam_camera")
local Presets = require("cinecam_presets")
local PicturePresets = require("cinecam_picture_presets")
local HudPresets = require("cinecam_hud_presets")
local Instruments = require("cinecam_instruments")
local Profile = require("cinecam_profile")
local Report = require("cinecam_report")
local Features = require("cinecam_features")
local Pages = require("cinecam_menu_pages")
local Scenarios = require("cinecam_scenarios")
local Hud = require("cinecam_hud")
local I18n = require("cinecam_i18n")

local S = require("cinecam_menu_session")
local Layout = require("cinecam_menu_layout")
local Render = require("cinecam_menu_render")
local Preview = require("cinecam_menu_preview")
local Actions = require("cinecam_preset_actions")
local t = I18n.t
local Menu = {}
-- Only explicit camera edits request a preview. Automatic class loads and
-- navigation settings must leave a deliberately hidden camera alone.
local preview_requested = false
local function framingBlocked(key)
	if not key or not Config.get("cam_framing_only") then return false end
	if key == "cam_distance" or key == "cam_fov" or key == "combat_hide_arrows" or key == "aim_key_enabled" then
		return false
	end
	return table.find(Presets.KEYS,key) ~= nil or key == "brake_fov" or key == "cam_probe_foliage"
		or key:sub(1,6) == "crash_" or key:sub(1,6) == "smoke_"
		or key:sub(1,6) == "drone_" or (key:sub(1,8) == "picture_" and key ~= "picture_key")
end

function Menu.preview_camera(key)
	if framingBlocked(key) then return end
	if key == "cam_enabled" or key == "cam_mode" or key == "preset" or key == "brake_fov"
		or key == "cam_framing_only" or table.find(Presets.KEYS, key) then
		preview_requested = true
	end
end

function Menu.take_preview()
	local requested = preview_requested
	preview_requested = false
	return requested
end

local release_game_input: () -> ()

local VK_BACK, VK_RETURN, VK_ESCAPE = 0x08, 0x0D, 0x1B
local VK_LEFT, VK_UP, VK_RIGHT, VK_DOWN = 0x25, 0x26, 0x27, 0x28
local VK_LBUTTON, VK_RBUTTON = 0x01, 0x02
local VK_SHIFT, VK_LSHIFT, VK_RSHIFT = 0x10, 0xA0, 0xA1
local VK_CONTROL, VK_LCONTROL, VK_RCONTROL = 0x11, 0xA2, 0xA3
local REPEAT_DELAY, REPEAT_RATE = 0.35, 0.06
local CAPTURE_TIMEOUT = 8.0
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

local version_label = "3.0.0"

local function version_text(): string
	local v = version_label
	if string.sub(v, 1, 1) == "V" or string.sub(v, 1, 1) == "v" then
		v = string.sub(v, 2)
	end
	return "V" .. v
end

-- Both menus use the same capability gate. Trip state and feedback belong to Drive.
function Menu.drive_available(): boolean
	local ok, Drive = pcall(require, "cinecam_drive")
	return ok and Drive.available() == true
end

function Menu.drive_label(): string
	return I18n.t(if require("cinecam_drive").active() then "row.drive_stop" else "row.drive_start")
end

function Menu.toggle_drive()
	if Menu.drive_available() then
		require("cinecam_drive").toggle()
	else
		Menu.toast(I18n.t("drive.unavailable"))
	end
end

function Menu.request_parking(mode)
	local drive = require("cinecam_drive")
	if Menu.drive_available() and drive.park then
		drive.park(mode)
	else
		Menu.toast(I18n.t("drive.unavailable"))
	end
end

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
	if item.kind == "preset_cycle" then
		local status = Presets.stock_status()
		if status then return status .. ". " .. I18n.t(item.desc_key) end
	end
	if item.desc_key ~= nil then
		return I18n.setting_help(item.desc_key)
	end
	return item.desc
end

local function enum_shown(item, value: any): string
	if item.key == "ui_lang" then
		return I18n.native(tostring(value))
	elseif item.key == "units" then
		return I18n.units_label()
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

local open = false
local PAGES, ALL_TABS = Pages.build(Menu)
local TABS = ALL_TABS
local standardTabs = {}
for _, entry in ALL_TABS do
	if entry.id ~= "drive" then table.insert(standardTabs, entry) end
end
local page = "home"
local tab = "home"
local stack = {}
local tabMemory = {}
local sel = 1
local scroll = 0
local on_tabs = false
local capture: any = nil
local toast_text: string? = nil
local toast_until = 0.0
local clock = 0.0
-- F2 owns the slide. Only its visual snapshot may outlive input capture.
local panelProgress, pageStarted, closing = 1, nil, nil
local function settle()
	panelProgress, pageStarted, closing = 1, nil, nil
end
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
local device = "pc"
local offerFraction, offerDevice
local view_w, view_h = 0.0, 0.0
local focusedAt = 0

local function tab_index(id: string): number
	for i, t in TABS do
		if t.id == id then
			return i
		end
	end
	return 1
end

function Menu.toast(text: string, seconds: number?)
	toast_text = text
	toast_until = clock + (seconds or 1.6)
end

-- The route notification never opens F2 or captures driving controls.
-- Only a fresh press after the notification appears can answer it.
function Menu.update_drive_offer(drive, dt, ctx, visible)
	visible = ctx ~= nil and visible and not open and not closing and not capture and not held.capture
	local answer
	if visible and offerFraction then
		local input = vise.input
		if input.just_pressed(VK_BACK) or input.just_pressed(VK_ESCAPE) or input.pad_just_pressed("B") then
			answer = false
		elseif input.just_pressed(VK_RETURN) or input.pad_just_pressed("A") then
			if ctx.gas or ctx.brake or math.abs(ctx.steer) >= .22 then
				Menu.toast(t("drive.release"))
			else
				answer = true
			end
		end
	end
	offerFraction = drive.offer(math.max(dt,0),ctx,visible,answer)
	if offerFraction then
		local ok, keyboard = pcall(vise.native.call,"PAD::IS_USING_KEYBOARD_AND_MOUSE","i32->b",0)
		offerDevice = if ok and type(keyboard) == "boolean" then (if keyboard then "pc" else "xbox") else device
	end
end

function Menu.set_info(name: string, fn: () -> string)
	info[name] = fn
end

for _, group in Pages.debug_groups do
	for _, entry in group.readings do
		local key = entry[1]
		Menu.set_info("live_" .. key, function() return Features.status(key) end)
	end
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

function Menu.panel_visible(): boolean
	return open or closing ~= nil
end

function Menu.capturing(): boolean
	return capture ~= nil or S.typing ~= nil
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

local function hide(before_input: boolean?)
	settle()
	open = false
	capture = nil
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

function Menu.close(before_input: boolean?)
	hide(before_input)
	S.reset()
end

-- A stopped trip hands the pedals and steering back on this tick. Keep
-- unfinished edits in memory so taking over never discards a preset.
function Menu.release_drive_input(before_input: boolean?)
	if not open then return end
	if S.draft or S.typing then
		S.endPreview()
		hide(before_input)
	else
		Menu.close(before_input)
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

local function flight_look_locked(): boolean
	local key = Presets.active_key()
	return key == "b:fly_drone" or key == "b:fly_drone_dyn" or key == "b:chopper_chase"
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
		if (key == "override_key" or key == "picture_key") and bind.kind ~= "key" then
			Menu.toast(I18n.t(if key == "picture_key" then "toast.picture_keyboard" else "toast.override_keyboard"))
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

local debounced = false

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
		debounced = false
		return
	end
	-- Once per press. A held key or stick does not need it again every frame.
	if debounced then return end
	debounced = true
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

local function place_mouse()
	local w, h = viewport()
	mouse.x, mouse.y = w / 2, h / 2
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

function Menu.cursor(): (number, number, boolean)
	return mouse.x, mouse.y, mouse.visible
end

local function info_value(item): string
	local fn = info[item.info]
	if fn == nil then
		return "-"
	end
	local ok, v = pcall(fn)
	return if ok then tostring(v) else "error"
end

-- Opening Home or Auto Drive must never dispatch the trip command.
local drivingHome = table.clone(PAGES.home.items)
table.insert(drivingHome,3,PAGES.drive.items[1])
local function items()
	if page == "presets" then return S.rows(PAGES) end
	if page == "about" then
		local rows = { { id = "credits", kind = "info", label = "CineCam" } }
		if Config.get("ui_layout") == "compact" then
			table.insert(rows, { id = "notes", kind = "info", label_key = "about.notices" })
		end
		return rows
	end
	return PAGES[page].controls or PAGES[page].items
end

-- The library page serves two tabs. HUD Studio owns it while it lists HUDs.
local function tabFor(name)
	return if name == "presets" and S.scope == "hud" then "hud" else PAGES[name].tab
end

local function focus(id)
	local list = items()
	sel = math.clamp(sel,1,#list)
	for i, row in list do if row.id == id then sel = i break end end
end

local function go(name, id, offset, actions)
	if not PAGES[name] then name = "home" end
	if name == "drive" and not Menu.drive_available() then name = "home" end
	if name == "home" then
		PAGES.home.controls = if Menu.drive_available() then drivingHome else nil
	end
	S.endPreview()
	hit, mouse.drag = nil, nil
	pageStarted = if Config.get("ui_reduce_motion") then nil else clock
	page, tab = name, tabFor(name)
	S.actions = name == "presets" and actions == true
	sel, scroll, on_tabs = 1, offset or 0, false
	focusedAt = clock
	if name == "reports" and not id then
		id = if Report.recording() then "bug_stop" elseif Report.state() == "saved" then "bug_send" else "bug_record"
	end
	focus(id)
end

local function position()
	-- Draft rows disappear when the user confirms discard.
	return { page = page, id = if S.draft then "edit" else items()[sel].id, scroll = if S.draft then 0 else scroll,
		actions = S.actions, scope = S.scope }
end

local function rememberTab()
	tabMemory[tab] = { position = position(), parents = table.clone(stack) }
end

local function push(name)
	if tabFor(name) ~= tab then rememberTab() end
	table.insert(stack, position())
	go(name)
end

-- Direct opens (including VISE) should have the same Back path as a click.
local function openPath(name)
	if name == "more" then name = "regional" end
	local root = PAGES[name] and PAGES[name].tab or "home"
	go(root)
	if root == name or name == "root" then return end
	local function visit(parent)
		for _, item in PAGES[parent].items do
			if item.kind ~= "page" or PAGES[item.page].tab ~= root then continue end
			table.insert(stack, { page = parent, id = item.id, scroll = 0 })
			if item.page == name or visit(item.page) then return true end
			table.remove(stack)
		end
		return false
	end
	if visit(root) then go(name) end
end

function Menu.open(name)
	settle()
	if not open and (S.draft or S.typing) then
		open = true
		return
	end
	if open and (S.draft or S.typing or S.confirm) then return end
	S.reset()
	reset_mouse()
	table.clear(stack)
	table.clear(tabMemory)
	table.clear(held)
	open, capture = true, nil
	TABS = if Menu.drive_available() then ALL_TABS else standardTabs
	openPath(name or "home")
end

local function back()
	if S.strip then
		S.endPreview()
	elseif on_tabs then
		on_tabs = false
	elseif S.draft then
		S.leave(function() go("presets", "edit") end)
	elseif S.actions then
		go("presets","actions")
	else
		local parent = table.remove(stack)
		if not parent then Menu.close() return end
		if tabFor(parent.page) ~= tab then tabMemory[tab] = nil end
		go(parent.page, parent.id, parent.scroll)
	end
end

local function scopeOf(item)
	if page == "hud" or page == "hud_dials" then return "hud" end
	if item.kind == "picture_preset_cycle" or tab == "picture" then return "picture" end
	if page == "presets" then return S.scope end
	return "camera"
end

local function selector(item)
	return item.kind == "preset_cycle" or item.kind == "picture_preset_cycle" or item.kind == "hud_preset_cycle"
end

local function manage(scope)
	if page == "presets" then return end
	S.scope = scope
	S.select(scope, S.candidate(scope,false))
	push("presets")
	stack[#stack].library = scope
end

local function canManage(item)
	return selector(item) or (page == "home" and item.kind == "number")
		or page == "grading" or page == "framing" or item.page == "framing" or item.page == "grading"
end

local function focusPreset(scope)
	if not S.candidate(scope,true) then focus("new") return end
	focus(if scope == "camera" then "preset" elseif scope == "hud" then "hud_preset" else "picture_preset")
end

local function command(scope, op, candidate)
	local original = items()[sel].id
	S.command(scope, op, candidate, function(completed)
		if completed == "apply" then
			if scope == "camera" then Menu.preview_camera("preset") end
			if page == "presets" then
				S.scope = scope
				if #stack > 0 and stack[#stack].library == scope then back() else focusPreset(scope) end
			elseif page == "home" then
				focusPreset(scope)
			end
		elseif completed == "edit" then
			sel, scroll = 1, 0
			if items()[1].id == "section" then sel = 2 end
		elseif page == "presets" then
			if completed == "new" or completed == "delete" or completed == "restore" then
				S.actions = false
				focusPreset(scope)
			else focus(original) end
		end
	end, Menu.toast)
end

-- Native menu labels and commands must agree on the target, even while
-- Studio is browsing an inactive record. Never substitute another library.
function Menu.preset_target(scope)
	if open then return S.candidate(scope,page == "presets") end
	local lib = if scope == "camera" then Presets elseif scope == "hud" then HudPresets else PicturePresets
	return Actions.get(scope,lib.active_key())
end

function Menu.preset_command(scope, op)
	if S.draft or S.typing or S.confirm or S.strip or capture then return end
	if scope == "picture" and (op == "assign" or op == "clear" or op == "force") then return end
	local target = Menu.preset_target(scope)
	if not open then Menu.open("presets")
	elseif page ~= "presets" then manage(scope) end
	if scope ~= S.scope then table.clear(stack) end
	S.scope = scope
	tab = tabFor("presets")
	if scope == "hud" and #stack == 0 then table.insert(stack, { page = "hud", id = "presets", scroll = 0 }) end
	S.actions = false
	on_tabs, scroll = false, 0
	if op == "next" then S.browse(scope,false,1) end
	if (op == "delete" or op == "rename") and (not target or target.builtin) then
		-- A built-in isn't a target. Let the player choose a custom record
		-- before asking for confirmation, even if only one slot is filled.
		S.showGroup(scope,"custom")
		focusPreset(scope)
		return
	end
	focusPreset(scope)
	if op ~= "next" and op ~= "manage" then
		if not target and op ~= "new" then return end
		if op == "restore" and not target.builtin then Menu.toast(t("toast.readonly")) return end
		if op == "assign" or op == "clear" then S.class = Scenarios.current() or S.class end
		S.actions = op == "rename" or op == "assign" or op == "clear"
			or (op == "restore" and (if scope == "camera" then Presets elseif scope == "hud" then HudPresets else PicturePresets).builtin_overrides()[target.key] ~= nil)
			or (op == "force" and Presets.override_key() ~= nil)
		focus(op)
		command(scope,op,target)
	end
end

function Menu.begin_picture_preset_name(kind) Menu.preset_command("picture", kind) end
function Menu.begin_preset_name(kind) Menu.preset_command("camera", kind) end
function Menu.begin_preset_save(as_new) Menu.preset_command("camera", if as_new or not Menu.preset_target("camera") then "new" else "save") end

function Menu.begin_hex(key)
	S.name(t("row.custom_colors"), Config.get(key):gsub("#",""), function(text)
		local value = Config.validate(key, "#" .. text)
		if not value then Menu.toast(t("toast.hex")) return false end
		Config.set(key,value)
		Menu.toast(t("toast.color_set"))
		return true
	end, true)
end

local function current(key)
	if S.draft and S.scope == "hud" then
		if S.draft.values[key] ~= nil then return S.draft.values[key] end
		local gauge, layer, field = string.match(key or "", "^(%w+)%.(%w+)%.(%w+)$")
		if gauge and layer and field then return HudPresets.layer_value(S.draft.values, gauge, layer, field) end
		return nil
	end
	if S.draft and S.draft.values[key] ~= nil then return S.draft.values[key] end
	return Config.get(key)
end

local function range(key)
	local schema = Config.schema(key)
	if S.draft and key == "cam_height" then
		if S.draft.key == "b:chopper_chase" then return 85/3.28084, 115/3.28084 end
		return .4, 30/3.28084
	end
	if not schema then
		if string.sub(key,-5) == ".size" then return .12, 1.2 end
		if string.sub(key,-8) == ".opacity" then return 0, 1 end
		return .05, .95
	end
	return schema.min, schema.max
end

local function write(key, value)
	if not S.draft and framingBlocked(key) then return end
	if S.draft then
		if S.scope == "hud" then
			local clean = HudPresets.validate(key, value, S.draft.values.kit)
			if clean ~= nil then
				if key == "kit" then HudPresets.rekit(S.draft.values, clean) else S.draft.values[key] = clean end
			end
			return
		end
		if type(value) == "number" then
			local lo, hi = range(key)
			value = math.clamp(value,lo,hi)
		end
		local clean = Config.validate(key,value)
		if clean ~= nil then S.draft.values[key] = clean end
	else
		Config.set(key,value)
		Menu.preview_camera(key)
	end
end

local function baseline(key)
	if S.draft then return S.draft.source.values[key] end
	local lib = if key:sub(1,8) == "picture_" then PicturePresets else Presets
	local p = lib.find(lib.active_key())
	if p and p.values[key] ~= nil then return p.values[key] end
	return Config.schema(key).default
end

-- Back to the value this edit started from. A HUD layer can also be an
-- override that wasn't there before, and that one goes away.
local function resetField(item)
	if not (S.draft and item.hud) then write(item.key,baseline(item.key)) return end
	local was = S.draft.source.values[item.key]
	if item.key == "kit" then write("kit",was) else S.draft.values[item.key] = was end
end

local function disabled(item)
	if S.draft then return nil end
	if framingBlocked(item.key) or (item.kind == "picture_preset_cycle" and Config.get("cam_framing_only")) then
		return t("desc.framing_only")
	end
	if page == "reports" then
		local state = Report.state()
		if item.action == "bug_record" and state == "armed" then return t("toast.bug_need_stop") end
		if item.action == "bug_stop" and state ~= "armed" then
			return t(if state == "saved" then "desc.bug_send" elseif state == "sent" then "report.sent" else "toast.bug_need_record")
		end
		if item.action == "bug_send" and state ~= "saved" then
			return t(if state == "armed" then "toast.bug_need_stop" elseif state == "sent" then "report.sent" else "toast.bug_need_record")
		end
	end
	if item.key == "cam_look" and flight_look_locked() then return t("vise.look_locked_desc") end
	if item.key == "picture_enabled" and not Config.get(item.key) and not require("cinecam_picture").available() then
		return t("toast.picture_unavailable")
	end
	if item.key == "picture_compare" and not Preview.context().picture then return t("toast.picture_unavailable") end
	return nil
end

local function homeOverride(item)
	return page == "home" and item.key == "override_enabled"
end

local function toggleOverride()
	local _, msg = Presets.toggle_override()
	Menu.toast(msg)
end

local function adjust(item, dir)
	local key, kind = item.key, item.kind
	local reason = disabled(item)
	if reason then Menu.toast(reason) return end
	if selector(item) then S.browse(scopeOf(item), page == "presets", dir)
	elseif kind == "choice" then
		S.switch(item.id,dir)
		if item.id == "group" then focusPreset(S.scope) else focus(item.id) end
	elseif kind == "number" then
		if item.hud then write(key, HudPresets.step(key, current(key), dir, S.draft and S.draft.values.kit))
		else write(key, Config.stepped(key,current(key),dir)) end
	elseif kind == "enum" then
		if item.hud then write(key, HudPresets.step(key, current(key), dir, S.draft and S.draft.values.kit))
		else Config.cycle_enum(key, dir, current, write) end
	elseif kind == "toggle" then
		if homeOverride(item) then Presets.cycle_override(dir)
		elseif key == "override_enabled" then toggleOverride()
		elseif key == "hud_override_enabled" then
			local on = not Config.get("hud_override_enabled")
			if on and (Config.get("hud_override_preset") == "" or HudPresets.find(Config.get("hud_override_preset")) == nil) then
				Config.set("hud_override_preset", HudPresets.active_key())
			end
			Config.set("hud_override_enabled", on)
		elseif key == "picture_compare" then
			S.startPreview("picture",PicturePresets.find(PicturePresets.default_key()),true,Menu.toast)
		else write(key,not current(key)) end
	elseif kind == "pin" then Scenarios.cycle_pin(dir)
	elseif kind == "override_cycle" then Presets.cycle_override(dir)
	elseif kind == "hud_override_cycle" then HudPresets.cycle_override(dir)
	elseif kind == "color" then
		if item.hud then write(key, HudPresets.step(key, current(key), dir, S.draft and S.draft.values.kit))
		else Menu.cycle_color(key,dir) end
	elseif kind == "channel" then
		local c = { channel_values(key) }
		c[item.channel] = math.clamp(c[item.channel]+dir*CHANNEL_STEP,0,255)
		Config.set(key,Config.to_hex(c[1],c[2],c[3]))
	end
end

local function runAction(item)
	local reason = disabled(item)
	if reason then Menu.toast(reason) return end
	local id = item.action
	if id == "close" then Menu.close()
	elseif id == "drive_toggle" then Menu.toggle_drive()
	elseif id == "parking" then Menu.request_parking(item.mode)
	elseif id == "view" then
		if Menu.toggle_view then Menu.toggle_view() end
	elseif id == "reset" then
		for _, key in item.keys do Config.reset(key) end
		Menu.toast(t("toast.reset_defaults"))
	elseif id == "reset_all" then
		S.ask(t("vise.reset_all_desc"),function()
			Config.reset_all()
			Presets.reset_to_default()
			Scenarios.clear_pin()
			Menu.toast(t("toast.defaults"))
		end)
	elseif id == "picture_reset" then
		S.ask(t("desc.picture_reset"),function() Menu.toast(PicturePresets.reset_original()) end)
	else
		local fn = ({ profile_save = Profile.save, profile_load = Profile.load, profile_clear = Profile.clear,
			bug_record = Report.start, bug_stop = Report.stop, bug_send = Report.send })[id]
		local function run()
			local _, msg = fn()
			Menu.toast(msg,4.2)
			if id == "profile_load" then S.reset() end
		end
		if id == "profile_clear" or id == "profile_load" then S.ask(shown_desc(item),run) else run() end
	end
end

function Menu.request_action(target, id)
	if S.draft or S.typing or S.confirm or capture then return end
	Menu.open(target)
	focus(id)
	local item = items()[sel]
	if item.kind == "action" and item.id == id then runAction(item) end
end

function Menu.request_reset(id)
	local target = if id == "reset_all" then "saved" elseif id == "picture_reset" then "grading" else "display"
	Menu.request_action(target, id)
end

function Menu.compare()
	if S.draft or S.typing or S.confirm or capture then return end
	if S.strip == "compare" then back() return end
	Menu.open("picture")
	focus("picture_compare")
	adjust(items()[sel],1)
end

local function activate(item)
	local reason = disabled(item)
	if reason then Menu.toast(reason) return end
	if homeOverride(item) then toggleOverride()
	elseif item.kind == "page" then
		if item.page == "presets" then manage(item.scope) else push(item.page) end
	elseif item.kind == "action" then runAction(item)
	elseif item.kind == "bind" then capture = { key = item.key, stage = "release", started = clock }
	elseif item.kind == "hex" then Menu.begin_hex(item.key)
	elseif item.id == "actions" then go("presets",nil,0,true)
	elseif selector(item) or item.kind == "command" or item.id == "assign" or item.id == "clear" then
		local scope = scopeOf(item)
		command(scope, if selector(item) then "apply" else item.id, S.candidate(scope,page == "presets"))
	elseif item.hud and item.kind == "color" then
		S.name(t("hud.color"), string.gsub(current(item.key) or "#FFFFFF","#",""), function(text)
			if not Config.parse_hex("#" .. text) then Menu.toast(t("toast.hex")) return false end
			write(item.key,"#" .. text)
			return true
		end, true)
	elseif item.hud and item.kind == "number" then return
	elseif item.kind == "number" then S.strip = "tune"
	elseif item.kind ~= "info" then adjust(item,1) end
end

local function preview(item)
	if S.strip then back() return end
	if scopeOf(item) == "hud" then return end
	local reason = disabled(item)
	if reason then Menu.toast(reason) return end
	if S.draft or selector(item) then
		local scope = scopeOf(item)
		local p = S.draft or S.candidate(scope,page == "presets")
		if p then S.startPreview(scope,p,false,Menu.toast) end
	elseif item.kind == "number" then S.strip = "tune"
	elseif item.key == "picture_compare" then adjust(item,1) end
end

local function studioNumber(key,value)
	return (Config.format(key,value):gsub(" deg$", "°"))
end

-- Short, current readouts for each tool. Nothing here applies a candidate.
local function toolSummary(id)
	local function number(key) return studioNumber(key,Config.get(key)) end
	local function option(key) return enum_shown({key=key},Config.get(key)) end
	local function status(key) return t(if Config.get(key) then "enum.on" else "enum.off") end
	if id == "framing" then return number("cam_distance") .. "  /  " .. number("cam_fov")
	elseif id == "override" then return if Presets.override_key() then Presets.override_label() else t("enum.off")
	elseif id == "vehicles" then return if Scenarios.pinned() then Scenarios.label(Scenarios.pinned()) else t("pin.auto")
	elseif id == "effects" then return t("row.fx_strength") .. "  " .. number("fx_strength")
	elseif id == "camera_extras" then return option("cam_mode")
	elseif id == "combat" then return status("combat_handoff")
	elseif id == "grading" then return number("picture_temp")
	elseif id == "presets" and tab == "hud" then
		return t("studio.custom") .. "  " .. t("studio.slots",select(3,S.slots("hud",false)))
	elseif id == "hud_override" then
		return if HudPresets.override_key() then HudPresets.override_label() else t("enum.off")
	elseif id == "hud_dials" then
		local names = { t("hud.gauge.speed") }
		for _, name in { "rpm", "fuel", "nos" } do
			if Config.get("hud_" .. name) then table.insert(names,t("hud.gauge." .. name)) end
		end
		return table.concat(names,", ")
	elseif id == "presets" then return if tab == "picture" then PicturePresets.label() else Presets.label()
	elseif id == "route_style" then return t("row.arrow_count") .. "  " .. number("arrow_count")
	elseif id == "colors" then return t("page.colors")
	elseif id == "visibility" then return number("show_distance") .. "  /  " .. number("hide_distance")
	elseif id == "navigation" then return t("row.arrows") .. "  /  " .. status("arrows_enabled")
	elseif id == "signals" then return t("row.hazards") .. "  /  " .. status("hazards_enabled")
	elseif id == "input" then return option("cam_input")
	elseif id == "display" then return option("ui_layout") .. "  /  " .. option("ui_theme")
	elseif id == "regional" then return option("ui_lang") .. "  /  " .. t("enum." .. Config.measurement_system())
	elseif id == "saved" then return info_value({info="profile"})
	elseif id == "help" then return t("row.about") .. "  /  " .. t("row.bug_status") end
end

local function shown(item)
	local row = { id = item.id, kind = item.kind, label = shown_label(item), desc = shown_desc(item) or "",
		value = item.value or "", key = item.key, disabled = disabled(item) }
	local key = item.key
	if item.action == "drive_toggle" then
		row.driving = require("cinecam_drive").active()
		if page == "home" then row.label,row.value = t("row.auto_drive"),row.label end
	elseif page == "debug" and item.kind == "page" then
		local first = PAGES[item.page].items[1]
		row.summary = info_value(first):match("^[^,|]+") or ""
	elseif item.page == "smoke_left" or item.page == "smoke_right" then
		local side = item.page .. "_color"
		row.value, row.swatch = Menu.color_name(side), Config.get(side)
	elseif item.kind == "page" and PAGES[page].tools then
		row.summary = toolSummary(item.page)
		if item.page == "colors" then row.swatches = {Config.get("mission_color"),Config.get("waypoint_color")} end
	elseif page == "presets" and not S.draft and not S.actions and item.kind == "command" then
		row.summary = ""
		if item.id == "save" or item.id == "delete" then
			row.short = t("studio." .. item.id)
			row.target = S.candidate(S.scope,true).name
		elseif item.id == "new" then
			row.short,row.target = t("studio.create"),t("studio.custom")
		elseif item.id == "actions" then
			row.summary = if S.scope == "camera" then t("row.assign_class")
				elseif S.group(S.scope) == "custom" then t("studio.rename") else t("studio.restore")
		end
	elseif selector(item) then
		local scope = scopeOf(item)
		local p = S.candidate(scope,page == "presets")
		local lib = if scope == "camera" then Presets elseif scope == "hud" then HudPresets else PicturePresets
		row.value, row.active = p.name, p.active
		row.modified = p.active and lib.modified()
		if page == "home" then row.label = t(if scope == "picture" then "studio.picture_look" elseif scope == "hud" then "studio.hud_look" else "studio.camera_preset") end
		if scope == "hud" then row.modified = false end
		row.desc = if scope == "hud" then t("desc.hud_apply") elseif scope == "camera" and not Preview.context().canApply then t("desc.library") else t("desc.apply")
	elseif item.hud and item.kind == "choice" then
		row.value = if item.id == "gauge" then t("hud.gauge." .. (S.draft.gauge or "all")) else t("hud.layer." .. (S.draft.layer or "needle"))
	elseif item.hud and item.kind == "toggle" then
		row.on = current(key) ~= false
		row.value = t(if row.on then "enum.on" else "enum.off")
	elseif item.hud and item.kind == "number" then
		local lo, hi = range(key)
		local value = current(key) or 0
		row.value, row.fraction = string.format("%d%%", math.round(value*100)), math.clamp((value-lo)/(hi-lo),0,1)
	elseif item.hud and item.kind == "color" then
		row.value = current(key) or "#FFFFFF"
		row.swatch = row.value
	elseif item.hud and item.kind == "enum" then
		local part = tostring(current(key) or "")
		local name = "hud.kit." .. part:lower():gsub("-","_")
		row.value = if t(name) == name then (part:gsub("-"," ")) else t(name)
	elseif item.kind == "number" then
		local lo, hi = range(key)
		local value, saved = current(key), baseline(key)
		row.value, row.fraction = studioNumber(key,value), math.clamp((value-lo)/(hi-lo),0,1)
		row.modified = math.abs(value-saved) > .001
		row.saved = studioNumber(key,saved)
		if key == "cam_fov" then row.label = t("studio.field_of_view") end
		if row.modified and Config.get("ui_layout") ~= "sidepanel" then row.desc = t("studio.saved") .. ": " .. row.saved .. ". " .. row.desc end
	elseif item.kind == "toggle" then
		if key == "cam_enabled" and page == "home" then row.label = t("tab.camera") end
		row.on = if key == "picture_compare" then S.strip == "compare" else current(key)
		row.value = t(if row.on then "enum.on" else "enum.off")
		if homeOverride(item) then
			row.overrideChoice = Presets.override_choice()
			row.value = row.overrideChoice.name
			row.desc = t("desc.forced_preset")
		end
	elseif item.kind == "enum" then row.value = enum_shown(item,Config.enum_value(key, current))
	elseif item.kind == "color" then row.value = Menu.color_name(key)
	elseif item.kind == "hex" then
		row.value = Config.get(key)
		row.swatch = row.value
	elseif item.kind == "channel" then row.value = tostring(({channel_values(key)})[item.channel])
	elseif item.kind == "bind" then row.value = Config.bind_label(Config.get(key))
	elseif item.kind == "info" and item.info then row.value = info_value(item) row.desc = row.value
	elseif item.kind == "pin" then row.value = if Scenarios.pinned() then Scenarios.label(Scenarios.pinned()) else t("pin.auto")
	elseif item.kind == "override_cycle" then row.value = Presets.override_label()
	elseif item.kind == "hud_override_cycle" then row.value = HudPresets.override_label() end
	if item.hud and item.kind ~= "choice" then row.modified = S.draft.values[key] ~= S.draft.source.values[key] end
	return row
end

local function context()
	local ctx = Preview.context()
	if not ctx.vehicle then return t("studio.on_foot") end
	local reason = if not ctx.available then t("studio.handoff") elseif Presets.override_key() then t("studio.forced")
		elseif Presets.ride_auto() then t("studio.borrowed") elseif Presets.class_key(ctx.class) then t("studio.mapped") else t("studio.active")
	return Scenarios.label(ctx.class) .. " / " .. reason .. ": " .. Presets.label()
end

-- Scope illustrations and related fields to what the player is editing.
-- A tab alone is not enough: parking is not a route color editor, and a
-- combat or input setting doesn't describe the position of a camera.
local function inspector(item, library)
	if library == "hud" then return "hud" end
	if item.id == "drive_toggle" or page == "drive" then
		return if item.action == "parking" then "parking" else "drive"
	end
	if item.id == "arrows_enabled" or item.id == "road_enabled" or page == "route_style"
		or item.page == "colors" or item.page == "route_style" or page == "colors"
		or page == "mission" or page == "waypoint" then return "route" end
	if library == "picture" then return "picture" end
	if selector(item) or page == "home" or page == "framing" or page == "override"
		or item.page == "framing" or (page == "presets" and (not S.draft or item.id == "cam_distance"
			or item.id == "cam_height" or item.id == "cam_side" or item.id == "cam_fov" or item.id == "cam_pitch")) then return "camera" end
	return "fields"
end

local function model()
	local m = { open = open, page = page, tab = tab, tabs = {}, rows = {}, mouse = mouse, device = device,
		scroll = scroll, on_tabs = on_tabs, clock = clock, focusAge = clock - focusedAt, version = version_text(), prompts = {},
		toast = if clock < toast_until then toast_text else nil, typing = S.typing, confirm = S.confirm,
		capture = if capture then t("footer.rebind") else nil }
	if not open then
		if offerFraction then m.driveOffer, m.device = offerFraction, offerDevice end
		return m
	end
	for _, entry in TABS do table.insert(m.tabs, {id = entry.id, label = t(entry.label_key)}) end
	local list = items()
	m.sel = math.clamp(sel,1,#list)
	local item = list[m.sel]
	m.tools = PAGES[page].tools or (page == "presets" and not S.draft and not S.actions)
	for _, entry in list do table.insert(m.rows,shown(entry)) end
	if PAGES[page].support then
		m.support = true
		m.readouts = {}
		for _, entry in PAGES[page].readouts or {} do table.insert(m.readouts,shown(entry)) end
	end
	m.title = if S.draft then t("studio.edit") .. ": " .. S.draft.name else t(PAGES[page].title_key)
	m.library = scopeOf(item)
	m.inspector = inspector(item,m.library)
	if page == "presets" and not S.draft then
		m.title = t("tab." .. S.scope) .. " / " .. t("studio." .. S.group(S.scope))
	end
	m.context = context()
	local ctx = Preview.context()
	m.classLabel = if ctx.vehicle and ctx.class then Scenarios.label(ctx.class) else nil
	-- Assign and Clear can target a different vehicle, even while on foot.
	m.diagramClass = if S.actions and (item.id == "assign" or item.id == "clear") then S.class
		elseif ctx.vehicle then ctx.class else nil
	m.cameraName = Presets.active_name() or Presets.label()
	if page == "home" then
		m.title = if m.inspector == "camera" then m.rows[1].value else t("tab.home")
		if m.inspector == "drive" then
			m.context = t("row.auto_drive")
		elseif item.id == "override_enabled" then
			local row = m.rows[m.sel]
			m.context = row.label .. ": " .. t(if row.on then "enum.on" else "enum.off")
		end
	end
	if m.library == "picture" then
		m.context = t("tab.picture") .. " / " .. t("studio.active") .. ": " .. PicturePresets.label()
	end
	if m.library == "hud" then
		local worn = HudPresets.resolve(ctx.class)
		m.context = if ctx.vehicle and worn then Scenarios.label(ctx.class) .. " / " .. t("studio.active") .. ": " .. worn.name
			else t("studio.on_foot")
	elseif page == "drive" then
		m.context = t("row.auto_drive") .. " / " .. Menu.drive_label()
	elseif not S.strip and m.tools and item.kind == "page" and page ~= "presets" then
		m.context = m.title .. " / " .. m.rows[m.sel].label
	elseif not S.strip and page == "navigation" then
		m.context = t("row.arrows") .. ": " .. m.rows[1].value .. "   /   " .. t("row.road") .. ": " .. m.rows[2].value
	elseif not S.strip and page ~= tab then
		local path = {}
		for _, parent in stack do table.insert(path,t(PAGES[parent.page].title_key)) end
		table.insert(path,t(PAGES[page].title_key))
		m.context = table.concat(path," / ")
	end
	m.slots, m.slot, m.used = {},1,0
	if page == "presets" or selector(item) or page == "picture" or (page == "home" and m.inspector == "camera") then
		m.slots, m.slot, m.used = S.slots(m.library,page == "presets")
	end
	if page == "picture" then
		for _,row in m.rows do
			if row.id == "presets" then row.used = m.used end
		end
	end
	if page == "presets" and not S.draft and S.group(m.library) == "custom" then
		m.title ..= "  " .. t("studio.slots",m.used)
	end
	if S.draft then
		m.slots = {}
		m.context = t("tab." .. S.scope) .. " / " .. t("studio." .. S.group(S.scope)) .. " / " .. t("studio.edit")
	end
	local p = m.slots[m.slot]
	if S.actions and p then
		m.title = t("studio.actions") .. ": " .. p.name
		m.slots = {}
	end
	if m.inspector == "drive" then
		m.details = {
			{label=t("row.drive_profile"),value=enum_shown({key="drive_profile"},Config.get("drive_profile"))},
			{label=t("row.drive_arrival"),value=t(if Config.get("drive_arrival") then "enum.on" else "enum.off")},
		}
	elseif m.inspector == "fields" and item.kind == "page" then
		m.details = {}
		for _, child in PAGES[item.page].items do
			if child.kind ~= "action" and #m.details < 4 then
				local field = shown(child)
				table.insert(m.details,{label=field.label,value=field.value})
			end
		end
	end
	local forced = if item.kind == "override_cycle" then Presets.override_choice() else m.rows[m.sel].overrideChoice
	local candidate = S.draft or forced
	if not candidate and p and (page == "presets" or selector(item)) then
		if page ~= "home" or m.library ~= "camera" or not p.active then candidate = p end
	end
	m.values = if candidate then candidate.values else Config.values
	if m.library == "camera" then
		m.diagramKey = if candidate then candidate.key else Presets.active_key()
		m.diagramFit = Camera.diagram_fit(ctx.vehicle, m.diagramClass)
	end
	local function prompt(id, label, key)
		table.insert(m.prompts,{ id = id, label = t("studio." .. (label or id)), key = key })
	end
	if S.browser then
		local b = S.browser
		local camera = b.scope == "camera"
		local canApply = if camera then ctx.canApply and not Presets.override_key() else ctx.picture
		local desc = if camera then context() else t("studio.active") .. ": " .. PicturePresets.label()
		if b.draft then desc = t("studio.edit") .. ": " .. S.draft.name end
		m.library = b.scope
		m.strip = {
			scope = b.scope, group = b.group, key = b.item.key, index = b.index, count = b.count,
			label = t("tab." .. b.scope), value = if S.strip == "compare" then t("preset.picture_original") else b.item.name,
			desc = b.index .. " / " .. b.count .. "    " .. desc,
		}
		prompt("browse","browse","horizontal")
		if S.strip == "preset" and canApply then prompt("select","apply") end
		prompt("back","return")
	elseif S.strip then
		local row = m.rows[m.sel]
		m.strip = { label = row.label, value = row.value, desc = m.context }
		prompt("reset")
		prompt("back","return")
	elseif not S.typing and not S.confirm and not capture then
		if on_tabs then
			prompt("tabs","tabs",if Config.get("ui_layout") == "sidepanel" then "vertical" else "horizontal")
			prompt("select")
		else
			prompt("nextTab","tabs")
		end
		if not on_tabs and not disabled(item) then
			local canPreview = if m.library == "picture" then ctx.picture else ctx.available
			if m.library == "hud" then canPreview = false end
			local canApply = if m.library == "hud" then true elseif m.library == "picture" then ctx.picture
				else ctx.canApply and not Presets.override_key()
			if selector(item) or homeOverride(item) or item.kind == "choice" or item.kind == "enum" or item.kind == "number"
				or item.kind == "override_cycle" or item.kind == "hud_override_cycle" or item.kind == "pin" or item.kind == "color" or item.kind == "channel" then
				prompt("adjust",if selector(item) or homeOverride(item) then "browse" else "adjust","horizontal")
			end
			if (selector(item) or S.draft) and canPreview or (not S.draft and item.kind == "number") then prompt("preview") end
			if item.kind == "number" or item.kind == "pin" or item.hud and item.kind ~= "choice" then prompt("reset") end
			if homeOverride(item) then
				table.insert(m.prompts,{ id = "select", label = t("enum.on") .. " / " .. t("enum.off") })
			elseif item.kind ~= "info" and item.kind ~= "number" and (not selector(item) or canApply) then
				prompt("select",if selector(item) then "apply" else "select")
			end
			if page ~= "presets" and canManage(item) then
				prompt("manage","manage",if require("cinecam_menu_prompts").device(device) == "pc" then "M" else "RS")
			end
		end
		local canBack = on_tabs or #stack > 0 or S.draft or S.actions
		if canBack then prompt("back") end
		if not canBack or require("cinecam_menu_prompts").device(device) == "pc" then prompt("close") end
	end
	return m
end

function Menu.view()
	local vw, vh = viewport()
	if vw <= 0 or vh <= 0 then return nil end
	local m = model()
	return Layout.resolve(m,vw,vh), m
end

function Menu.draw()
	if not require("cinecam_hud").words_ready() then
		return
	end
	if closing and not Config.get("ui_reduce_motion") then
		closing.model.toast = if clock < toast_until then toast_text else nil
		Render.draw(closing.view,closing.model,panelProgress,closing.age)
		return
	end
	if not open and not offerFraction and clock >= toast_until then return end
	local v, m = Menu.view()
	if v then Render.draw(v,m,panelProgress,if pageStarted then clock-pageStarted else nil) end
end

local function switchTab(id, stayOnTabs)
	if id == tab and page == tab and not S.draft and not S.actions then
		on_tabs = stayOnTabs == true
		return
	end
	local leavingDraft = S.draft ~= nil
	S.leave(function()
		if leavingDraft then go("presets","edit") end
		if id == tab then
			if S.actions then go("presets","actions") end
			-- Clicking the active tab from a subpage goes to its parent list.
			local origin = stack[1]
			if origin and origin.page == tab then
				table.clear(stack)
				go(tab,origin.id,origin.scroll)
			end
		else
			rememberTab()
			local saved = tabMemory[id]
			if id == "hud" then S.scope = "hud"
			elseif S.scope == "hud" then
				S.scope = if id == "presets" and saved then saved.position.scope else "camera"
			end
			stack = if saved then table.clone(saved.parents) else {}
			local pos = saved and saved.position
			if pos then go(pos.page,pos.id,pos.scroll,pos.actions) else go(id) end
		end
		on_tabs = stayOnTabs == true
	end)
end

local function cycleTab(dir, stayOnTabs)
	switchTab(TABS[(tab_index(tab)-1+dir)%#TABS+1].id, stayOnTabs)
end

local function move(dir, scrolling)
	local nextRow = Layout.move(hit,sel,#items(),dir,scrolling)
	if nextRow then sel = nextRow else on_tabs = true end
end

local function dispatch(action)
	local item = items()[sel]
	if action == "close" then
		if S.strip then S.endPreview() end
		S.leave(function() Menu.close() end)
	elseif action == "back" then back()
	elseif action == "preview" and not on_tabs then preview(item)
	elseif action == "reset" and not on_tabs and (not S.strip or S.strip == "tune") then
		if item.kind == "number" or item.hud and item.kind ~= "choice" then resetField(item)
		elseif item.kind == "pin" then Scenarios.clear_pin() end
	elseif action == "select" then
		if on_tabs then on_tabs = false
		elseif S.strip then
			local apply = if S.strip == "preset" then S.browser else nil
			back()
			if apply then command(apply.scope,"apply",apply.item) end
		else activate(item) end
	elseif S.strip then
		if S.browser then S.movePreview(action,Menu.toast)
		elseif action == "left" or action == "right" then adjust(item,if action=="right" then 1 else -1) end
	elseif action == "manage" and not on_tabs and canManage(item) then
		manage(scopeOf(item))
	elseif action == "nextTab" or action == "previousTab" then
		cycleTab(if action=="nextTab" then 1 else -1, false)
	elseif on_tabs then
		local side = Config.get("ui_layout") == "sidepanel"
		if side and (action == "up" or action == "down") then
			cycleTab(if action == "down" then 1 else -1, true)
		elseif not side and (action == "left" or action == "right") then
			local step = if action == "right" then 1 else -1
			cycleTab(if I18n.rtl() then -step else step, true)
		elseif action == (if side then (if I18n.rtl() then "left" else "right") else "down") then
			on_tabs = false
		end
	elseif action == "up" or action == "down" then move(if action == "up" then -1 else 1)
	elseif action == "left" or action == "right" then
		local dir = if action=="right" then 1 else -1
		if item.kind == "page" or item.kind == "command" or item.kind == "info" or item.kind == "action" or item.kind == "bind" or item.kind == "hex" then
			local view = hit
			if not view then return end
			for _, b in view.rows do
				if b.index ~= sel then continue end
				local target = Layout.neighbor(view, b, action)
				if target and target.kind == "row" then sel = target.index
				elseif action == (if view.rtl then "right" else "left") and view.style == "sidepanel" then on_tabs = true
				elseif action == (if view.rtl then "left" else "right") and item.kind == "page" then activate(item) end
				break
			end
		else adjust(item,dir) end
	end
end

local function drag(b)
	local item = items()[sel]
	if not item or item.id ~= b.id or not b.bar_w or b.bar_w <= 0 then return end
	local lo, hi = range(item.key)
	write(item.key,lo+(hi-lo)*math.clamp((mouse.x-b.bar_x0)/b.bar_w,0,1))
end

local function pointer(b)
	if not b then return end
	if b.kind == "tab" then switchTab(b.id)
	elseif b.kind == "footer" then
		if b.id == "browse" then dispatch(if mouse.x < b.x+b.w/2 then "left" else "right")
		elseif b.id == "adjust" then adjust(items()[sel], if mouse.x < b.x+b.w/2 then -1 else 1)
		elseif b.id == "tabs" then cycleTab(if mouse.x < b.x+b.w/2 then -1 else 1,true)
		else dispatch(b.id) end
	elseif b.kind == "row" then
		sel, on_tabs = b.index, false
		if b.dir then adjust(items()[sel],b.dir)
		elseif b.bar_y and math.abs(mouse.y-b.bar_y) > 21*hit.scale then
			-- Clicking a tile's name selects it without jumping the value.
			return
		elseif b.bar_x0 and mouse.x >= b.bar_x0-5 and mouse.x <= b.bar_x0+b.bar_w+5 then
			mouse.drag = { id=b.id, style=hit.style, vw=hit.vw, vh=hit.vh }
			drag(b)
		else dispatch("select") end
	elseif b.kind == "slot" then
		local scope = scopeOf(items()[sel])
		S.select(scope,Actions.get(scope,b.id))
		focus(if scope == "camera" then "preset" elseif scope == "hud" then "hud_preset" else "picture_preset")
		on_tabs = false
	end
end

local function wheel()
	for _, pad in { 0, 2 } do
		for dir, hash in { up=INPUT_CURSOR_SCROLL_UP, down=INPUT_CURSOR_SCROLL_DOWN } do
			local ok, pressed = native_call("PAD::IS_CONTROL_JUST_PRESSED","i32,u32->b",pad,hash)
			if ok and pressed == true then return dir end
		end
	end
	return nil
end

local directions = { {"up",VK_UP}, {"down",VK_DOWN}, {"left",VK_LEFT}, {"right",VK_RIGHT} }
local function blockDirections()
	read_stick()
	for _, pair in directions do
		local dir = pair[1]
		if stick[dir] or vise.input.is_key_down(pair[2]) or vise.input.pad_is_down("DPAD_" .. dir:upper()) then
			held[dir] = { t = 0, next = math.huge }
		end
	end
end

local function edge(dt)
	local input = vise.input
	local sx, sy = read_stick()
	local direction
	for _, pair in directions do
		local name = pair[1]
		local pad = input.pad_is_down("DPAD_" .. name:upper()) or stick[name]
		local speed = if name == "up" or name == "down" then sy else sx
		if repeating(name,input.is_key_down(pair[2]) or pad,dt,if math.abs(speed)>STICK_FAST then STICK_FAST_SCALE else 1) then
			device = if pad then "xbox" else "pc"
			direction = name
		end
	end
	for _, pair in { {"A","select"}, {"B","back"}, {"X","reset"}, {"Y","preview"}, {"LB","previousTab"}, {"RB","nextTab"}, {"RS","manage"} } do
		if input.pad_just_pressed(pair[1]) then device = "xbox" return pair[2] end
	end
	for _, pair in { {VK_ESCAPE,"close"}, {VK_RETURN,"select"}, {VK_BACK,"back"}, {0x20,"preview"}, {0x52,"reset"},
		{0x09,if shift_down() then "previousTab" else "nextTab"}, {0x4D,"manage"} } do
		if input.just_pressed(pair[1]) then device = "pc" return pair[2] end
	end
	return direction
end

function Menu.tick(dt: number): boolean
	clock += dt
	local reduced = Config.values.ui_reduce_motion
	if reduced and (open or closing) then
		settle()
	elseif closing then
		panelProgress -= dt/.16
		if panelProgress <= 0 then settle() end
	elseif open and panelProgress < 1 then
		panelProgress = math.min(1,panelProgress + dt/.24)
	end
	if capture then hold_game_input() run_capture() return true end
	if held.capture then
		hold_game_input()
		if not any_input_down() then held.capture = nil end
		return true
	end
	if (not open or not S.typing) and Config.bind_pressed(Config.values.menu_key) then
		if open then
			if S.confirm then S.confirm = nil
			elseif S.strip == "tune" then back()
			elseif reduced or S.strip then dispatch("close")
			else
				local v,m = Menu.view()
				local progress, started = panelProgress, pageStarted
				dispatch("close")
				-- A pending draft confirmation still owns the menu.
				if not open and v then
					panelProgress = progress
					closing = { view=v, model=m, age=if started then clock-started else nil }
				end
			end
		else
			device = if Config.values.menu_key.kind == "pad" then "xbox" else "pc"
			local exit = closing
			local progress = if exit then panelProgress else 0
			Menu.open()
			if not reduced then
				panelProgress = progress
				if exit and exit.model.page == page then
					pageStarted = if exit.age then clock-exit.age else nil
				end
			end
			blockDirections()
			hold_game_input()
		end
		return true
	end
	if not open then return false end
	-- A native override toggle can remove the final Force action.
	if page == "presets" then sel = math.min(sel,#items()) end
	if S.strip and S.strip ~= "tune" and not Preview.active() then
		S.endPreview()
		Menu.toast(t("studio.stale"))
		hold_game_input()
		return true
	end
	local hadPointer = mouse.visible
	read_mouse(dt)
	local input = vise.input
	local click = mouse.visible and input.just_pressed(VK_LBUTTON)
	local right = input.just_pressed(VK_RBUTTON)
	local spin = if mouse.visible then wheel() else nil
	-- Settle before hit testing. Initial OS cursor placement isn't a move.
	if click or spin or mouse.drag or (hadPointer and mouse.moved) then settle() end
	if click or spin or right or (mouse.moved and mouse.os) then device = "pc" end
	hold_game_input()
	local action = if right then "back" else edge(dt)
	local previousPage, previousSel, previousTabs = page, sel, on_tabs
	local previousMode = S.confirm or S.typing or S.strip or S.draft
	if mouse.visible or mouse.drag or action then
		hit = Menu.view()
		if hit and not hit.modal and not hit.strip then scroll = hit.scroll end
	end
	local target = if hit and mouse.visible then hit.hit(mouse.x,mouse.y) else nil
	if mouse.drag then
		local d = mouse.drag
		if not input.is_key_down(VK_LBUTTON) or not hit or hit.style ~= d.style or hit.vw ~= d.vw or hit.vh ~= d.vh then
			mouse.drag = nil
		else
			for _, row in hit.rows do if row.id == d.id then drag(row) break end end
		end
	elseif S.confirm then
		local c = S.confirm
		if click and target and target.kind == "confirm" then c.sel,action = target.index,"select" end
		if action == "left" or action == "right" then c.sel = 3-c.sel
		elseif action == "back" or action == "close" then S.confirm = nil
		elseif action == "select" then
			S.confirm = nil
			if c.sel == 1 then c.accept() end
		end
	elseif S.typing then
		local job = S.typing
		local delta = ({left=-1,right=1,up=-job.cols,down=job.cols})[action]
		if click and target and target.kind == "grid" then job.sel = target.index S.type("grid")
		elseif action == "close" or right or input.pad_just_pressed("B") then S.type("cancel")
		elseif input.just_pressed(VK_RETURN) then S.type("confirm")
		elseif input.pad_just_pressed("A") then S.type("grid")
		elseif delta then job.sel = (job.sel-1+delta)%#job.keys+1
		elseif repeating("bs",input.is_key_down(VK_BACK),dt) then S.type("erase")
		else
			local vk = typed_vk()
			if vk then S.type("text",if job.hex then hex_char(vk) else name_char(vk)) end
		end
	elseif click then pointer(target)
	elseif spin and not action and S.browser then
		dispatch(if spin == "up" then "left" else "right")
	elseif spin and not action and not S.strip then
		local dir = if spin == "up" then -1 else 1
		if target and target.kind == "tab" then cycleTab(dir,true)
		else
			on_tabs = false
			move(dir,true)
		end
	elseif action then
		local horizontal = action == "left" or action == "right"
		local toggle = horizontal and not S.strip and not on_tabs and items()[sel].kind == "toggle" and not homeOverride(items()[sel])
		local group = S.browser and (action == "up" or action == "down")
		dispatch(action)
		if open and (group or horizontal and (toggle or sel ~= previousSel)) then blockDirections() end
	end
	-- A held direction must not repeat into a new page, tab rail, or
	-- confirmation (especially a toggle beneath a held Right).
	if open and (page ~= previousPage or on_tabs ~= previousTabs
		or previousMode ~= (S.confirm or S.typing or S.strip or S.draft)) then
		blockDirections()
	end
	if open and (page ~= previousPage or sel ~= previousSel or on_tabs ~= previousTabs) then
		focusedAt = clock
		local view = Menu.view()
		if view and not view.modal and not view.strip then scroll = view.scroll end
	end
	return true
end

return Menu
