--!nonstrict
-- HUD presets: nine built-in kits and up to ten custom HUDs.
-- Driving uses the HUD override on cars, then the class assignment, then the
-- class default. Apply assigns the chosen HUD to the current vehicle class.
-- On foot, Apply only selects it. Boats, planes, bikes and scooters ignore the override.

local Art = require("cinecam_hud_parts")
local Config = require("cinecam_config")
local I18n = require("cinecam_i18n")
local Scenarios = require("cinecam_scenarios")
local Utf8 = require("cinecam_utf8")

local HudPresets = {}

local MAX_USER = 10
local MAX_NAME = 32
local DEFAULT_KEY = "b:Sedan-ABS"
local KITS = {
	"Aviation", "Bike-Analog", "Bike-OLED", "Formula-Carbon", "Marine",
	"Scooter-LCD", "Sedan-ABS", "Street-Tuner", "Walnut-Classic",
}
local GAUGES = { "speed", "rpm", "fuel", "nos", "lamps" }
local LAYERS = {
	"backing", "face", "bezel", "ticks", "numbers", "unit", "redline",
	"needle", "hub", "digits", "lamps", "cover", "smudges", "wear",
}
local SHAPE_LAYERS = {
	backing = true, face = true, bezel = true, ticks = true, numbers = true,
	unit = true, redline = true, needle = true, hub = true, cover = true,
	smudges = true, wear = true,
}
local CLASS_DEFAULT = {
	["vehicle.super"] = "Formula-Carbon",
	["vehicle.sports"] = "Street-Tuner",
	["vehicle.coupe"] = "Street-Tuner",
	["vehicle.sports_classic"] = "Walnut-Classic",
	["vehicle.muscle"] = "Walnut-Classic",
	["vehicle.sedan"] = "Sedan-ABS",
	["vehicle.compact"] = "Sedan-ABS",
	["vehicle.suv"] = "Sedan-ABS",
	["vehicle.pickup"] = "Sedan-ABS",
	["vehicle.van"] = "Sedan-ABS",
	["vehicle.offroad"] = "Sedan-ABS",
	["vehicle.large"] = "Sedan-ABS",
	["vehicle.quad"] = "Bike-Analog",
	["vehicle.buggy"] = "Bike-Analog",
	["vehicle.offroad_motorcycle"] = "Bike-Analog",
	["vehicle.motorcycle"] = "Bike-OLED",
	["vehicle.scooter"] = "Scooter-LCD",
	["vehicle.electric_scooter"] = "Scooter-LCD",
	["vehicle.cart"] = "Scooter-LCD",
	["vehicle.boat"] = "Marine",
	["vehicle.aircraft"] = "Aviation",
}

-- Positions are fractions of the cluster. Size is the dial over the cluster
-- height. Speed holds the corner, the tach steps down, small dials stack at the
-- outer end, and the lamp rail carries the left block.
local ROUND_LAYOUT = {
	speed = { 0.777, 0.50, 1.00 }, rpm = { 0.366, 0.40, 0.80 },
	fuel = { 0.089, 0.60, 0.40 }, nos = { 0.089, 0.20, 0.40 }, lamps = { 0.272, 0.91, 0.14 },
}
local SCREEN_LAYOUT = {
	speed = { 0.750, 0.58, 1.12 }, rpm = { 0.335, 0.55, 0.74 },
	fuel = { 0.083, 0.69, 0.37 }, nos = { 0.083, 0.38, 0.37 }, lamps = { 0.248, 0.92, 0.124 },
}

-- The art is white on purpose. These are the inks each kit is printed in.
local INK = {
	["Aviation"] = { ink = "#F1EFE4", unit = "#A9B0B4", needle = "#FFFFFF", redline = "#E8392B", digits = "#F1EFE4" },
	["Bike-Analog"] = { ink = "#F4F6F7", unit = "#A7AEB3", needle = "#FF4A1C", redline = "#F0322A", digits = "#F4F6F7" },
	["Bike-OLED"] = { ink = "#CFEFFF", unit = "#7FB4D6", needle = "#2FC8FF", redline = "#FF3B30", digits = "#F2FBFF" },
	["Formula-Carbon"] = { ink = "#E8ECEF", unit = "#8E989F", needle = "#FFB01F", redline = "#FF3427", digits = "#FFFFFF" },
	["Marine"] = { ink = "#17283A", unit = "#4A5A68", needle = "#C5281C", redline = "#C5281C", digits = "#17283A" },
	["Scooter-LCD"] = { ink = "#1B2A22", unit = "#2E4037", needle = "#16241D", redline = "#7A1F16", digits = "#14211A" },
	["Sedan-ABS"] = { ink = "#F3F6F9", unit = "#9FB0C2", needle = "#FF4632", redline = "#F0322A", digits = "#F3F6F9" },
	["Street-Tuner"] = { ink = "#EEF0FF", unit = "#9FA6E0", needle = "#FF5A24", redline = "#FF2F3E", digits = "#FF8A3C" },
	["Walnut-Classic"] = { ink = "#F2E6CB", unit = "#B9A783", needle = "#F07A2C", redline = "#D8402A", digits = "#F2E6CB" },
}

local function factory(kit)
	local screen = Art.kits[kit].shape ~= "round"
	local ink = INK[kit]
	local values = { kit = kit, ["scale.part"] = kit }
	for gauge, place in if screen then SCREEN_LAYOUT else ROUND_LAYOUT do
		values[gauge .. ".on"] = true
		values[gauge .. ".x"], values[gauge .. ".y"], values[gauge .. ".size"] = place[1], place[2], place[3]
	end
	for _, layer in LAYERS do
		values[layer .. ".on"] = layer ~= "smudges" and layer ~= "wear"
		values[layer .. ".part"] = if layer == "cover" then "Glass-Clear" else kit
		values[layer .. ".color"] = if layer == "ticks" or layer == "numbers" then ink.ink else ink[layer] or "#FFFFFF"
		values[layer .. ".opacity"] = 1
	end
	-- Screen kits print the unlit segments on the tick layer.
	if screen then values["ticks.opacity"] = 0.14 end
	-- A printed dial needs no number on top. Street-Tuner has a panel for one.
	if not screen and kit ~= "Street-Tuner" then values["digits.on"] = false end
	return values
end

-- Swap the base kit. Anything still at the old kit's default follows, and the
-- user's own changes stay where the new kit can use them.
local function rekit(values, kit)
	local old, new = factory(values.kit), factory(kit)
	for key, value in new do
		if values[key] == nil or values[key] == old[key] or string.sub(key, -5) == ".part" and key ~= "cover.part" then
			values[key] = value
		end
	end
	for key, value in values do
		if new[key] == nil and HudPresets.validate(key, value, kit) == nil then values[key] = nil end
	end
end

local KEYS = { "kit", "scale.part" }
for _, gauge in GAUGES do
	for _, field in { "on", "x", "y", "size" } do table.insert(KEYS, gauge .. "." .. field) end
end
for _, layer in LAYERS do
	for _, field in { "on", "part", "color", "opacity" } do table.insert(KEYS, layer .. "." .. field) end
end
for _, gauge in { "speed", "rpm", "fuel", "nos" } do
	for _, layer in LAYERS do
		for _, field in { "on", "part", "color", "opacity" } do
			table.insert(KEYS, gauge .. "." .. layer .. "." .. field)
		end
	end
end
HudPresets.KEYS = KEYS
HudPresets.KITS = KITS
HudPresets.LAYERS = LAYERS
HudPresets.GAUGES = GAUGES
HudPresets.CLASS_DEFAULT = CLASS_DEFAULT

local user = {}
local builtin_overrides = {}
local classes = {}
local active = DEFAULT_KEY

local function known_kit(name)
	return type(name) == "string" and Art.kits[name] ~= nil
end

function HudPresets.shape(kit)
	local spec = Art.kits[kit]
	return spec and spec.shape or "round"
end

function HudPresets.compatible(base, part, layer)
	if not known_kit(part) then return false end
	if layer == "digits" or layer == "lamps" or not SHAPE_LAYERS[layer] then return true end
	local a, b = HudPresets.shape(base), HudPresets.shape(part)
	if a == "round" and b == "round" then return true end
	return base == part
end

local function hex(value)
	if type(value) ~= "string" then return nil end
	local clean = string.match(value, "^%s*#?(%x%x%x%x%x%x)%s*$")
	if not clean then return nil end
	return "#" .. string.upper(clean)
end

function HudPresets.validate(key, value, baseKit)
	baseKit = baseKit or DEFAULT_KEY:sub(3)
	if key == "kit" then
		return if known_kit(value) then value else nil
	end
	if key == "scale.part" then
		if known_kit(value) and HudPresets.shape(baseKit) == HudPresets.shape(value) then return value end
		return nil
	end
	local gauge, field = string.match(key, "^(%w+)%.(%w+)$")
	if gauge and table.find(GAUGES, gauge) then
		if field == "on" then return if type(value) == "boolean" then value else nil end
		if field == "x" or field == "y" then
			local n = tonumber(value)
			if n then return math.clamp(n, 0.05, 0.95) end
		elseif field == "size" then
			local n = tonumber(value)
			if n then return math.clamp(n, 0.12, 1.2) end
		end
	end
	local layer, prop = string.match(key, "^([%w]+)%.([%w]+)$")
	local overrideGauge, overrideLayer, overrideProp = string.match(key, "^(%w+)%.([%w]+)%.([%w]+)$")
	if overrideGauge then layer, prop = overrideLayer, overrideProp end
	if layer and table.find(LAYERS, layer) and prop then
		if prop == "on" then return if type(value) == "boolean" then value else nil end
		if prop == "opacity" then
			local n = tonumber(value)
			if n then return math.clamp(n, 0, 1) end
		elseif prop == "color" then
			return hex(value)
		elseif prop == "part" then
			if layer == "cover" then
				return if type(value) == "string" and table.find(Art.covers, value) then value else nil
			end
			if known_kit(value) and HudPresets.compatible(baseKit, value, layer) then return value end
		end
	end
	return nil
end

function HudPresets.clean(source, base)
	if type(source) ~= "table" then source = {} end
	if type(base) ~= "table" then base = factory("Sedan-ABS") end
	local kit = HudPresets.validate("kit", source.kit or base.kit, base.kit) or base.kit
	local out = { kit = kit }
	for _, key in KEYS do
		if key == "kit" then continue end
		local raw = source[key]
		if raw == nil then raw = base[key] end
		if raw == nil then continue end
		local clean = HudPresets.validate(key, raw, kit)
		if clean == nil and base[key] ~= nil then clean = HudPresets.validate(key, base[key], kit) end
		if clean ~= nil then out[key] = clean end
	end
	-- Keep explicit gauge overrides even when they match the shared layer.
	for key, raw in source do
		if out[key] == nil and string.match(key, "^%w+%.%w+%.%w+$") then
			local clean = HudPresets.validate(key, raw, kit)
			if clean ~= nil then out[key] = clean end
		end
	end
	return out
end

local function builtin_name(kit)
	local key = "hud.kit." .. string.lower(string.gsub(kit, "%-", "_"))
	local text = I18n.t(key)
	return if text == key then kit else text
end

local BUILTIN = {}
for _, kit in KITS do
	table.insert(BUILTIN, { key = "b:" .. kit, kit = kit, name_key = kit, values = factory(kit) })
end

local function clean_name(raw)
	if type(raw) ~= "string" then return nil end
	local name = string.gsub(string.gsub(raw, "^%s+", ""), "%s+$", "")
	local length = Utf8.len(name)
	if not length or length == 0 or length > MAX_NAME then return nil end
	return name
end

local function find(key)
	if key == nil then return nil end
	for _, p in HudPresets.list() do
		if p.key == key then return p end
	end
	return nil
end

local function persist()
	local list = {}
	for _, p in user do table.insert(list, { id = p.id, name = p.name, values = p.values }) end
	pcall(vise.storage.set, "hud_presets", list)
	pcall(vise.storage.set, "hud_preset", active or DEFAULT_KEY)
	pcall(vise.storage.set, "hud_builtin_overrides", builtin_overrides)
	pcall(vise.storage.set, "hud_class_presets", classes)
end

function HudPresets.list()
	local out = {}
	for _, p in BUILTIN do
		local over = builtin_overrides[p.key]
		local values = if type(over) == "table" and type(over.values) == "table" then over.values else p.values
		table.insert(out, { key = p.key, name = builtin_name(p.kit), builtin = true, values = values })
	end
	for _, p in user do
		table.insert(out, { key = "u:" .. tostring(p.id), name = p.name, builtin = false, values = p.values })
	end
	return out
end

local function read_users(list)
	local users = {}
	if type(list) ~= "table" then return users end
	local seen = {}
	for _, raw in list do
		if #users >= MAX_USER then break end
		if type(raw) == "table" and type(raw.id) == "number" and raw.id == math.floor(raw.id) and raw.id > 0 and not seen[raw.id] then
			local name = clean_name(raw.name)
			local values = HudPresets.clean(raw.values, factory("Sedan-ABS"))
			if name and values then
				seen[raw.id] = true
				table.insert(users, { id = raw.id, name = name, values = values })
			end
		end
	end
	return users
end

local function read_overrides(raw)
	local overrides = {}
	if type(raw) ~= "table" then return overrides end
	for key, item in raw do
		if type(key) == "string" and string.sub(key, 1, 2) == "b:" and find(key) then
			local values = HudPresets.clean(if type(item) == "table" then item.values or item else nil, HudPresets.factory_values(key))
			if values then overrides[key] = { values = values } end
		end
	end
	return overrides
end

local function read_classes(raw)
	local map = {}
	if type(raw) ~= "table" then return map end
	for class, key in raw do
		if type(class) == "string" and type(key) == "string" and find(key) and CLASS_DEFAULT[class] then
			map[class] = key
		end
	end
	return map
end

function HudPresets.load()
	local ok, list = pcall(vise.storage.get, "hud_presets")
	user = read_users(if ok then list else nil)
	local okb, over = pcall(vise.storage.get, "hud_builtin_overrides")
	builtin_overrides = read_overrides(if okb then over else nil)
	local okc, map = pcall(vise.storage.get, "hud_class_presets")
	classes = read_classes(if okc then map else nil)
	local oka, key = pcall(vise.storage.get, "hud_preset")
	active = if oka and type(key) == "string" and find(key) then key else DEFAULT_KEY
end

function HudPresets.startup()
	HudPresets.load()
end

function HudPresets.set_active(key)
	if type(key) == "string" and find(key) then active = key
	elseif find(active) == nil then active = DEFAULT_KEY end
end

function HudPresets.active_key()
	return active
end

function HudPresets.modified()
	return false
end

function HudPresets.label()
	local p = find(active)
	return if p then p.name else I18n.t("preset.unsaved")
end

function HudPresets.active_name()
	local p = find(active)
	return p and p.name or nil
end

function HudPresets.can_save()
	return find(active) ~= nil
end

function HudPresets.can_overwrite()
	local p = find(active)
	return p ~= nil and not p.builtin
end

function HudPresets.slots_full()
	return #user >= MAX_USER
end

function HudPresets.max_name()
	return MAX_NAME
end

function HudPresets.next_default_name()
	local names = {}
	for _, p in user do names[p.name] = true end
	local n = 1
	while names[I18n.t("preset.custom", n)] do n += 1 end
	return I18n.t("preset.custom", n)
end

function HudPresets.user_presets()
	local out = {}
	for _, p in user do table.insert(out, { id = p.id, name = p.name, values = table.clone(p.values) }) end
	return out
end

function HudPresets.builtin_overrides()
	local out = {}
	for key, raw in builtin_overrides do out[key] = { values = table.clone(raw.values) } end
	return out
end

function HudPresets.class_map()
	return table.clone(classes)
end

function HudPresets.class_key(class)
	return classes[class]
end

function HudPresets.default_for(class)
	local kit = CLASS_DEFAULT[class]
	return if kit then "b:" .. kit else nil
end

function HudPresets.supports(class)
	return CLASS_DEFAULT[class] ~= nil
end

function HudPresets.car_class(class)
	local kit = CLASS_DEFAULT[class]
	return kit == "Formula-Carbon" or kit == "Street-Tuner" or kit == "Walnut-Classic" or kit == "Sedan-ABS"
end

function HudPresets.override_choice()
	return find(Config.get("hud_override_preset")) or find(active) or find(DEFAULT_KEY)
end

function HudPresets.override_key()
	if Config.get("hud_override_enabled") ~= true then return nil end
	local choice = HudPresets.override_choice()
	return choice and choice.key or nil
end

function HudPresets.override_label()
	local choice = HudPresets.override_choice()
	return choice and choice.name or ""
end

function HudPresets.cycle_override(dir)
	local list = HudPresets.list()
	if #list == 0 then return end
	local current = HudPresets.override_choice().key
	local at = 0
	for i, p in list do
		if p.key == current then
			at = i
			break
		end
	end
	if at == 0 then at = if dir > 0 then 0 else 1 end
	Config.set("hud_override_preset", list[(at - 1 + dir) % #list + 1].key)
end

function HudPresets.resolve(class)
	if not HudPresets.supports(class) then return nil end
	if HudPresets.car_class(class) then
		local forced = HudPresets.override_key()
		if forced then
			local chosen = find(forced)
			if chosen then return chosen end
		end
	end
	local key = classes[class] or HudPresets.default_for(class)
	local p = find(key) or find(HudPresets.default_for(class))
	return p
end

function HudPresets.edit_state()
	return {
		active = active,
		users = HudPresets.user_presets(),
		overrides = HudPresets.builtin_overrides(),
		classes = HudPresets.class_map(),
	}
end

function HudPresets.profile_state(snap)
	local state = HudPresets.edit_state()
	if type(snap) ~= "table" then return state end
	if type(snap.hud_presets) == "table" then state.users = read_users(snap.hud_presets) end
	if type(snap.hud_builtin_overrides) == "table" then state.overrides = read_overrides(snap.hud_builtin_overrides) end
	if type(snap.hud_class_presets) == "table" then state.classes = read_classes(snap.hud_class_presets) end
	local key = snap.hud_preset or active
	state.active = DEFAULT_KEY
	if type(key) == "string" and (HudPresets.factory_values(key) or string.sub(key, 1, 2) == "u:") then
		for _, item in HudPresets.list() do
			if item.key == key then state.active = key break end
		end
		for _, item in state.users do
			if key == "u:" .. tostring(item.id) then state.active = key end
		end
	end
	return state
end

function HudPresets.publish(state)
	user, builtin_overrides, active = state.users, state.overrides, state.active or DEFAULT_KEY
	classes = state.classes or {}
end

function HudPresets.factory_values(key)
	for _, p in BUILTIN do
		if p.key == key then return HudPresets.clean(p.values, p.values) end
	end
	return nil
end

function HudPresets.default_key()
	return DEFAULT_KEY
end

function HudPresets.step(key, value, dir, baseKit)
	baseKit = baseKit or "Sedan-ABS"
	local clean = HudPresets.validate(key, value, baseKit)
	if type(value) == "boolean" then return not value end
	if type(value) == "number" then
		local step = if string.find(key, "opacity", 1, true) then 0.05 elseif string.find(key, ".size", 1, true) then 0.02 else 0.02
		return HudPresets.validate(key, value + dir * step, baseKit) or value
	end
	if type(value) == "string" and string.sub(value, 1, 1) == "#" then
		local presets = { "#FFFFFF", "#F2C14E", "#E85D4C", "#3DDC97", "#4C8DFF", "#C084FC", "#111111" }
		local at = table.find(presets, string.upper(value)) or 0
		return presets[(at + dir - 1) % #presets + 1]
	end
	local options
	if key == "kit" or key == "scale.part" or string.match(key, "%.part$") and not string.find(key, "cover.part", 1, true) then
		options = {}
		local layer = string.match(key, "([%w]+)%.part$")
		for _, kit in KITS do
			if key == "kit" or (key == "scale.part" and HudPresets.shape(baseKit) == HudPresets.shape(kit))
				or HudPresets.compatible(baseKit, kit, layer or "face") then
				table.insert(options, kit)
			end
		end
	elseif key == "cover.part" or string.match(key, "cover%.part$") then
		options = Art.covers
	end
	if options and #options > 0 then
		local at = table.find(options, value) or 1
		return options[(at - 1 + dir) % #options + 1]
	end
	return clean or value
end

function HudPresets.layer_value(values, gauge, layer, field)
	if gauge and gauge ~= "all" then
		local over = values[gauge .. "." .. layer .. "." .. field]
		if over ~= nil then return over end
	end
	return values[layer .. "." .. field]
end

HudPresets.find = find
HudPresets.persist = persist
HudPresets.factory = factory
HudPresets.rekit = rekit

-- Scenarios is required so class ids stay tied to the vehicle list.
local _ = Scenarios

return HudPresets
