--!nonstrict
-- ViceCam settings: schema, validation, persistence through vise.storage, colors and key bindings.
--
-- Each setting is stored under its own key, so scripts/.data/vicecam.json stays a flat,
-- hand-editable object ({ "mission_color": "#FF69B4", ... }).

local Config = {}

export type Bind = { kind: string, code: number?, name: string? }

local VK_RBUTTON = 0x02
local VK_PRIOR = 0x21
local VK_NEXT = 0x22
local VK_HOME = 0x24

local SAVE_DELAY = 0.5

Config.PRESETS = {
	{ name = "Barbie Pink", hex = "#FF69B4" },
	{ name = "Light Blue", hex = "#5AC8FA" },
	{ name = "Coil Blue", hex = "#3E6AE1" },
	{ name = "White", hex = "#FFFFFF" },
	{ name = "Cyan", hex = "#00E5FF" },
	{ name = "Lime", hex = "#A4FF3C" },
	{ name = "Orange", hex = "#FF9F1C" },
	{ name = "Red", hex = "#FF3B30" },
	{ name = "Purple", hex = "#AF52DE" },
	{ name = "Gold", hex = "#FFD60A" },
}

local SCHEMA = {
	{ key = "cam_enabled", kind = "bool", default = true },
	{ key = "cam_mode", kind = "enum", default = "auto", options = { "hotkey", "auto" }, was = { "hotkey" } },
	-- Off: mod shops and car shops keep the game camera. On: ViceCam stays in the shop.
	{ key = "shop_vicecam", kind = "bool", default = false },
	{ key = "cam_distance", kind = "number", default = 7.5, min = 3.0, max = 20.0, was = { 9.0 } },
	-- 30 ft at most: higher, the camera clips through bridges and overpasses.
	{ key = "cam_height", kind = "number", default = 1.9, min = 1.5, max = 30 / 3.28084, was = { 5.5 } },
	{ key = "cam_pitch", kind = "number", default = -6.0, min = -45.0, max = 0.0, was = { -18.0 } },
	{ key = "cam_fov", kind = "number", default = 50.0, min = 40.0, max = 90.0, was = { 62.0 } },
	{ key = "cam_smoothing", kind = "number", default = 2.5, min = 1.0, max = 12.0, was = { 4.0 } },
	{ key = "cam_reverse_flip", kind = "bool", default = true },
	{ key = "cam_look", kind = "bool", default = true },
	-- Console is vanilla. Off keeps the look. 1.5 s waits like the PC hold.
	{ key = "cam_autocenter", kind = "enum", default = "console", options = { "console", "off", "1.5" } },
	-- Auto picks close, mid or far from the vehicle class and size. The other three force a zoom.
	{ key = "burnout_zoom", kind = "enum", default = "auto", options = { "auto", "close", "mid", "far" } },
	{ key = "cam_collision", kind = "bool", default = true },
	-- Debug: off, the collision probes skip foliage (not yet confirmed in game).
	{ key = "cam_probe_foliage", kind = "bool", default = true },
	-- Drunk cam (global, not part of camera presets): cars, motorbikes, quads and bicycles only.
	{ key = "drunk_enabled", kind = "bool", default = true, was = { false } },
	-- `was`: earlier defaults. A saved value that still equals one of them was never chosen by
	-- the player, so it moves to the current default.
	{ key = "drunk_intensity", kind = "number", default = 0.5, min = 0.1, max = 2.0, was = { 1.0 } },
	{ key = "drunk_speed", kind = "number", default = 0.5, min = 0.3, max = 2.0, was = { 1.0 } },
	-- Speed, nitro and drift effects. fx_strength and drift_freedom are part of camera presets.
	{ key = "fx_strength", kind = "number", default = 1.5, min = 0.0, max = 2.0, was = { 0.7 } },
	{ key = "speed_fov", kind = "number", default = 6.0, min = 0.0, max = 15.0 },
	{ key = "speed_rumble", kind = "bool", default = true },
	{ key = "nos_enabled", kind = "bool", default = true },
	-- The most degrees nitro ever adds, at the peak of the punch, on any preset.
	{ key = "nos_fov", kind = "number", default = 3.0, min = 0.0, max = 25.0, was = { 14.0 } },
	{ key = "nos_kick", kind = "bool", default = true },
	{ key = "nos_rumble", kind = "bool", default = true },
	{ key = "nos_streaks", kind = "bool", default = true },
	{ key = "nos_wind", kind = "bool", default = true },
	{ key = "nos_tint", kind = "bool", default = true },
	{ key = "nos_palette", kind = "enum", default = "street", options = { "street", "ice" } },
	{ key = "drift_enabled", kind = "bool", default = true },
	{ key = "drift_freedom", kind = "number", default = 0.85, min = 0.0, max = 1.0, was = { 0.5, 0.35 } },

	{ key = "arrows_enabled", kind = "bool", default = false, was = { true } },
	{ key = "mission_color", kind = "color", default = "#FF69B4" },
	{ key = "waypoint_color", kind = "color", default = "#5AC8FA" },
	-- Arrows in the row, two chevrons each. `from`: an older key a save may still hold instead.
	{ key = "arrow_count", kind = "number", default = 2, min = 1, max = 4, integer = true,
		from = { key = "chevron_count", map = function(n: number): number
			return math.ceil(n / 2)
		end } },
	-- No longer used (replaced by arrow_count): kept so saved files still load.
	{ key = "chevron_count", kind = "number", default = 4, min = 2, max = 6, integer = true },
	-- No longer used (game objects have one size): kept so saved files still load.
	{ key = "chevron_size", kind = "number", default = 1.0, min = 0.5, max = 2.0 },
	{ key = "arrow_opacity", kind = "number", default = 0.72, min = 0.2, max = 1.0 },
	{ key = "show_distance", kind = "number", default = 180, min = 30, max = 500 },
	{ key = "fade_distance", kind = "number", default = 30, min = 3, max = 120 },
	{ key = "hide_distance", kind = "number", default = 15, min = 0, max = 60 },
	{ key = "glow", kind = "number", default = 1.0, min = 0.0, max = 2.0 },
	-- No longer used (the arrows are game objects now, and the game hides them): kept so
	-- saved files still load.
	{ key = "occlusion", kind = "bool", default = true },
	-- The GPS route laid on the road. Below 100% the game draws it dithered.
	{ key = "road_enabled", kind = "bool", default = true },
	{ key = "road_opacity", kind = "number", default = 1.0, min = 0.3, max = 1.0, was = { 0.6 } },
	{ key = "units", kind = "enum", default = "imperial", options = { "imperial", "metric" } },

	{ key = "combat_handoff", kind = "bool", default = true },
	{ key = "combat_hide_arrows", kind = "bool", default = true },
	{ key = "blend_seconds", kind = "number", default = 0.6, min = 0.3, max = 1.5 },
	{ key = "return_delay", kind = "number", default = 0.8, min = 0.3, max = 3.0 },
	{ key = "aim_key_enabled", kind = "bool", default = true },
	{ key = "aim_key", kind = "bind", default = { kind = "key", code = VK_RBUTTON } },

	{ key = "menu_key", kind = "bind", default = { kind = "key", code = VK_PRIOR } },
	{ key = "cam_key", kind = "bind", default = { kind = "key", code = VK_NEXT } },
	-- In a mod shop the game camera takes over. This key brings ViceCam back as a preview.
	{ key = "shop_preview_key", kind = "bind", default = { kind = "key", code = VK_HOME } },

	-- Saved settings: whether the saved snapshot is loaded every time ViceCam starts.
	{ key = "profile_autoload", kind = "bool", default = true },
}

-- Settings that are about the saved snapshot itself, so they are never part of it.
local NOT_IN_SNAPSHOT = { profile_autoload = true }

local by_key = {}
for _, entry in SCHEMA do
	by_key[entry.key] = entry
end

local values = {}
local dirty = {}
local dirty_count = 0
local quiet = 0
local color_cache = {}

-- Colors ------------------------------------------------------------------------------------

-- "#RRGGBB" or "RRGGBB" -> r, g, b in 0..255, or nil.
function Config.parse_hex(text: any): (number?, number?, number?)
	if type(text) ~= "string" then
		return nil, nil, nil
	end
	local hex = string.match(text, "^%s*#?(%x%x%x%x%x%x)%s*$")
	if hex == nil then
		return nil, nil, nil
	end
	return tonumber(string.sub(hex, 1, 2), 16), tonumber(string.sub(hex, 3, 4), 16), tonumber(string.sub(hex, 5, 6), 16)
end

function Config.to_hex(r: number, g: number, b: number): string
	local function byte(v: number): number
		return math.clamp(math.floor(v + 0.5), 0, 255)
	end
	return string.format("#%02X%02X%02X", byte(r), byte(g), byte(b))
end

-- Preset index for a hex color, or nil when it is a custom color.
function Config.preset_index(hex: string): number?
	local upper = string.upper(hex)
	for i, preset in Config.PRESETS do
		if preset.hex == upper then
			return i
		end
	end
	return nil
end

-- The color stored under `key` as { r, g, b } in 0..1.
function Config.color(key: string): { number }
	local hex = values[key]
	local cached = color_cache[key]
	if cached ~= nil and cached.hex == hex then
		return cached.rgb
	end
	local r, g, b = Config.parse_hex(hex)
	local rgb = { (r or 255) / 255, (g or 255) / 255, (b or 255) / 255 }
	color_cache[key] = { hex = hex, rgb = rgb }
	return rgb
end

-- Validation --------------------------------------------------------------------------------

local function copy_bind(bind: Bind): Bind
	return { kind = bind.kind, code = bind.code, name = bind.name }
end

local function valid_bind(v: any): boolean
	if type(v) ~= "table" then
		return false
	end
	if v.kind == "key" then
		return type(v.code) == "number" and v.code >= 1 and v.code <= 254 and v.code == math.floor(v.code)
	elseif v.kind == "pad" then
		return type(v.name) == "string" and #v.name > 0 and #v.name <= 16
	end
	return false
end

-- A valid value for `entry`, or nil when `v` cannot be used.
local function sanitize(entry, v: any): any
	local kind = entry.kind
	if kind == "bool" then
		if type(v) == "boolean" then
			return v
		end
	elseif kind == "number" then
		local n = tonumber(v)
		if n ~= nil and n - n == 0 then
			n = math.clamp(n, entry.min, entry.max)
			if entry.integer then
				n = math.floor(n + 0.5)
			end
			return n
		end
	elseif kind == "enum" then
		if type(v) == "string" and table.find(entry.options, v) ~= nil then
			return v
		end
	elseif kind == "color" then
		local r, g, b = Config.parse_hex(v)
		if r ~= nil then
			return Config.to_hex(r, g :: number, b :: number)
		end
	elseif kind == "bind" then
		if valid_bind(v) then
			return copy_bind(v)
		end
	end
	return nil
end

local function default_of(entry): any
	if entry.kind == "bind" then
		return copy_bind(entry.default)
	end
	return entry.default
end

-- A saved value, moved to the current default when it is an earlier default.
local function from_save(entry, v: any): any
	local clean = sanitize(entry, v)
	if clean ~= nil and entry.was ~= nil then
		for _, old in entry.was do
			if type(clean) == "number" and type(old) == "number" then
				if math.abs(clean - old) < 1e-4 then
					return default_of(entry)
				end
			elseif clean == old then
				return default_of(entry)
			end
		end
	end
	return clean
end

-- The value carried over from the older key a setting replaced (entry.from), or nil.
local function from_older(entry, read: (string) -> any): any
	local from = entry.from
	local old_entry = if from ~= nil then by_key[from.key] else nil
	if old_entry == nil then
		return nil
	end
	local old = sanitize(old_entry, read(from.key))
	if type(old) ~= "number" then
		return nil
	end
	return sanitize(entry, from.map(old))
end

-- Access ------------------------------------------------------------------------------------

function Config.schema(key: string)
	return by_key[key]
end

-- The clean value `v` would be stored as for `key`, or nil when it cannot be used.
function Config.validate(key: string, v: any): any
	local entry = by_key[key]
	if entry == nil then
		return nil
	end
	return sanitize(entry, v)
end

function Config.get(key: string): any
	return values[key]
end

-- Sets a value (clamped / validated). Returns true when the stored value changed.
function Config.set(key: string, v: any): boolean
	local entry = by_key[key]
	if entry == nil then
		return false
	end
	local clean = sanitize(entry, v)
	if clean == nil then
		return false
	end
	local old = values[key]
	if entry.kind == "bind" then
		if old ~= nil and old.kind == clean.kind and old.code == clean.code and old.name == clean.name then
			return false
		end
	elseif old == clean then
		return false
	end
	values[key] = clean
	if not dirty[key] then
		dirty[key] = true
		dirty_count += 1
	end
	quiet = 0
	return true
end

-- Read-only view used by the other modules every tick.
Config.values = values

function Config.load()
	for _, entry in SCHEMA do
		local stored = nil
		local ok, v = pcall(vise.storage.get, entry.key)
		if ok then
			stored = from_save(entry, v)
		end
		if stored == nil then
			stored = from_older(entry, function(key)
				local got, old = pcall(vise.storage.get, key)
				return if got then old else nil
			end)
		end
		values[entry.key] = if stored ~= nil then stored else default_of(entry)
	end
end

function Config.reset(key: string)
	local entry = by_key[key]
	if entry ~= nil then
		Config.set(key, default_of(entry))
	end
end

function Config.reset_all()
	for _, entry in SCHEMA do
		Config.set(entry.key, default_of(entry))
	end
end

-- A copy of every setting (for the saved snapshot).
function Config.snapshot(): { [string]: any }
	local out = {}
	for _, entry in SCHEMA do
		if not NOT_IN_SNAPSHOT[entry.key] then
			local v = values[entry.key]
			out[entry.key] = if entry.kind == "bind" then copy_bind(v) else v
		end
	end
	return out
end

-- Applies a snapshot. Unknown keys and bad values are skipped, missing ones keep their value.
-- Returns how many settings were applied.
function Config.apply_snapshot(snap: any): number
	if type(snap) ~= "table" then
		return 0
	end
	local n = 0
	for _, entry in SCHEMA do
		if not NOT_IN_SNAPSHOT[entry.key] then
			local clean = nil
			if snap[entry.key] ~= nil then
				clean = from_save(entry, snap[entry.key])
			else
				clean = from_older(entry, function(key)
					return snap[key]
				end)
			end
			if clean ~= nil then
				Config.set(entry.key, clean)
				n += 1
			end
		end
	end
	return n
end

-- Writes changed keys once they have been quiet for SAVE_DELAY seconds (sliders held down
-- would otherwise rewrite the file every tick).
function Config.flush(dt: number, force: boolean?)
	if dirty_count == 0 then
		return
	end
	quiet += dt
	if not force and quiet < SAVE_DELAY then
		return
	end
	for key in dirty do
		pcall(vise.storage.set, key, values[key])
	end
	table.clear(dirty)
	dirty_count = 0
end

-- Number formatting and stepping (shared by the overlay menu and the VISE Menu pages) ------

local FT_PER_M = 3.28084

-- Distances are stored in metres and shown in the chosen units.
local STEPS = {
	cam_distance = { distance = true, metric = 0.5, imperial = 1, fmt_m = "%.1f m" },
	cam_height = { distance = true, metric = 0.25, imperial = 1, fmt_m = "%.2f m" },
	show_distance = { distance = true, metric = 5, imperial = 10 },
	fade_distance = { distance = true, metric = 1, imperial = 5 },
	hide_distance = { distance = true, metric = 1, imperial = 5, zero_off = true },
	cam_pitch = { step = 1, fmt = "%.0f deg" },
	cam_fov = { step = 1, fmt = "%.0f deg" },
	cam_smoothing = { step = 0.5, fmt = "%.1f" },
	arrow_count = { step = 1, fmt = "%d" },
	chevron_count = { step = 1, fmt = "%d" },
	chevron_size = { step = 0.05, fmt = "%.2fx" },
	arrow_opacity = { step = 0.05, percent = true },
	road_opacity = { step = 0.05, percent = true },
	glow = { step = 0.1, fmt = "%.1f" },
	blend_seconds = { step = 0.05, fmt = "%.2f s" },
	return_delay = { step = 0.1, fmt = "%.1f s" },
	drunk_intensity = { step = 0.1, fmt = "%.1fx" },
	drunk_speed = { step = 0.1, fmt = "%.1fx" },
	fx_strength = { step = 0.1, fmt = "%.1fx" },
	speed_fov = { step = 1, fmt = "+%.0f deg", zero_off = true },
	nos_fov = { step = 1, fmt = "+%.0f deg", zero_off = true },
	drift_freedom = { step = 0.05, percent = true },
}

local function imperial(): boolean
	return values.units ~= "metric"
end

function Config.format_distance(m: number, fmt_m: string?): string
	if imperial() then
		return string.format("%d ft", math.floor(m * FT_PER_M + 0.5))
	end
	if fmt_m ~= nil then
		return string.format(fmt_m, m)
	end
	return string.format("%d m", math.floor(m + 0.5))
end

-- Display text for a number setting.
function Config.format(key: string): string
	local v = values[key]
	local step = STEPS[key]
	if type(v) ~= "number" or step == nil then
		return tostring(v)
	end
	if step.distance then
		if step.zero_off and v <= 0 then
			return "Off"
		end
		return Config.format_distance(v, step.fmt_m)
	end
	if step.percent then
		return string.format("%d%%", math.floor(v * 100 + 0.5))
	end
	if step.zero_off and v <= 0 then
		return "Off"
	end
	return string.format(step.fmt, v :: number)
end

-- Moves a number setting one step up (dir = 1) or down (dir = -1), snapped to the step grid
-- of the units it is shown in.
function Config.step(key: string, dir: number): boolean
	local v = values[key]
	local step = STEPS[key]
	if type(v) ~= "number" or step == nil then
		return false
	end
	if step.distance then
		if imperial() then
			local ft = v * FT_PER_M
			ft = math.floor(ft / step.imperial + 0.5) * step.imperial + dir * step.imperial
			return Config.set(key, ft / FT_PER_M)
		end
		v = math.floor(v / step.metric + 0.5) * step.metric + dir * step.metric
		return Config.set(key, v)
	end
	v = math.floor(v / step.step + 0.5) * step.step + dir * step.step
	return Config.set(key, v)
end

-- Key bindings ------------------------------------------------------------------------------

local VK_NAMES = {
	[0x01] = "Left Mouse", [0x02] = "Right Mouse", [0x04] = "Middle Mouse",
	[0x05] = "Mouse 4", [0x06] = "Mouse 5", [0x08] = "Backspace", [0x09] = "Tab",
	[0x0D] = "Enter", [0x10] = "Shift", [0x11] = "Ctrl", [0x12] = "Alt", [0x13] = "Pause",
	[0x14] = "Caps Lock", [0x1B] = "Esc", [0x20] = "Space", [0x21] = "Page Up",
	[0x22] = "Page Down", [0x23] = "End", [0x24] = "Home", [0x25] = "Left", [0x26] = "Up",
	[0x27] = "Right", [0x28] = "Down", [0x2D] = "Insert", [0x2E] = "Delete",
	[0x5B] = "Left Win", [0x5C] = "Right Win", [0x5D] = "Menu",
	[0x6A] = "Num *", [0x6B] = "Num +", [0x6D] = "Num -", [0x6E] = "Num .", [0x6F] = "Num /",
	[0x90] = "Num Lock", [0x91] = "Scroll Lock",
	[0xA0] = "Left Shift", [0xA1] = "Right Shift", [0xA2] = "Left Ctrl", [0xA3] = "Right Ctrl",
	[0xA4] = "Left Alt", [0xA5] = "Right Alt",
	[0xBA] = ";", [0xBB] = "=", [0xBC] = ",", [0xBD] = "-", [0xBE] = ".", [0xBF] = "/",
	[0xC0] = "`", [0xDB] = "[", [0xDC] = "\\", [0xDD] = "]", [0xDE] = "'",
}

function Config.bind_label(bind: Bind?): string
	if bind == nil then
		return "None"
	end
	if bind.kind == "pad" then
		return "Pad " .. tostring(bind.name)
	end
	local code = bind.code or 0
	local name = VK_NAMES[code]
	if name ~= nil then
		return name
	end
	if (code >= 0x30 and code <= 0x39) or (code >= 0x41 and code <= 0x5A) then
		return string.char(code)
	end
	if code >= 0x60 and code <= 0x69 then
		return "Num " .. tostring(code - 0x60)
	end
	if code >= 0x70 and code <= 0x87 then
		return "F" .. tostring(code - 0x6F)
	end
	return string.format("Key 0x%02X", code)
end

function Config.bind_down(bind: Bind?): boolean
	if bind == nil then
		return false
	end
	if bind.kind == "pad" then
		return vise.input.pad_is_down(bind.name :: string)
	end
	return vise.input.is_key_down(bind.code :: number)
end

function Config.bind_pressed(bind: Bind?): boolean
	if bind == nil then
		return false
	end
	if bind.kind == "pad" then
		return vise.input.pad_just_pressed(bind.name :: string)
	end
	return vise.input.just_pressed(bind.code :: number)
end

return Config
