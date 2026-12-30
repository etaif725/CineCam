--!nonstrict
-- Picture presets: built-in looks and up to MAX_USER saved custom looks.
-- Live sliders still write to cinecam.json as they change. The named preset
-- updates only when the player saves. "(modified)" means the live picture
-- differs from that named preset.
--
-- Stored in vise.storage:
--   picture_preset              "b:original" or "u:<id>"
--   picture_presets             { { id = 1, name = "Custom 1", values = { ... } }, ... }
--   picture_builtin_overrides   { ["b:night_drive"] = { values = { ... } }, ... }

local Config = require("cinecam_config")
local I18n = require("cinecam_i18n")
local Utf8 = require("cinecam_utf8")

local PicturePresets = {}

PicturePresets.KEYS = {
	"picture_enabled",
	"picture_temp",
	"picture_sat",
	"picture_exposure",
	"picture_contrast",
	"picture_tint",
	"picture_shadows",
	"picture_highlights",
	"picture_hdr",
	"picture_filmmaker",
}

local MAX_USER = 10
local MAX_NAME = 32
local DEFAULT_KEY = "b:original"
local EPS = 0.0005

-- Original is the V3 startup look and the neutral baseline.
-- Night drive is a cooler brighter night. The One follows the 1999 Matrix
-- simulation: a green cast, muted color and white highlights, not the blue
-- grade of the film's real world.
local BUILTIN = {
	{
		key = "b:original",
		name_key = "preset.picture_original",
		values = {
			picture_enabled = false,
			picture_temp = 6500,
			picture_sat = 1.0,
			picture_exposure = 0.0,
			picture_contrast = 1.0,
			picture_tint = 0,
			picture_shadows = 0,
			picture_highlights = 0,
			picture_hdr = 0,
			picture_filmmaker = false,
		},
	},
	{
		key = "b:vanilla_enhanced",
		name_key = "preset.picture_vanilla",
		values = {
			picture_enabled = true,
			picture_temp = 5500,
			picture_sat = 1.25,
			picture_exposure = -0.3,
			picture_contrast = 1.10,
			picture_filmmaker = false,
		},
	},
	{
		key = "b:night_drive",
		name_key = "preset.picture_night",
		values = {
			picture_enabled = true,
			picture_temp = 7800,
			picture_sat = 1.05,
			picture_exposure = 0.8,
			picture_contrast = 0.92,
			picture_filmmaker = false,
		},
	},
	{
		key = "b:the_one", name_key = "preset.picture_the_one",
		values = {
			picture_enabled = true, picture_temp = 6500, picture_sat = 0.80,
			picture_exposure = -0.20, picture_contrast = 1.22, picture_tint = -1.0,
			picture_shadows = 0, picture_highlights = 0, picture_hdr = 0,
		},
	},
	{
		key = "b:saturday_hue", name_key = "preset.picture_saturday_hue",
		values = {
			picture_enabled = true, picture_temp = 5200, picture_sat = 1.90,
			picture_exposure = 0.3, picture_contrast = 1.05, picture_tint = 0.20,
			picture_shadows = -0.20, picture_highlights = 0.30, picture_hdr = 0.5,
		},
	},
	{
		key = "b:quarter_mile", name_key = "preset.picture_quarter_mile",
		values = {
			picture_enabled = true, picture_temp = 5900, picture_sat = 1.35,
			picture_exposure = -0.2, picture_contrast = 1.45, picture_tint = -0.10,
			picture_shadows = -0.95, picture_highlights = 0.90, picture_hdr = 0.25,
		},
	},
	{
		key = "b:cape_hour", name_key = "preset.picture_cape_hour",
		values = {
			picture_enabled = true, picture_temp = 6600, picture_sat = 1.65,
			picture_exposure = 0.1, picture_contrast = 1.35, picture_tint = 0.15,
			picture_shadows = -0.50, picture_highlights = 0.60, picture_hdr = 0.45,
		},
	},
	{
		key = "b:neon_after_dark", name_key = "preset.picture_neon_after_dark",
		values = {
			picture_enabled = true, picture_temp = 8900, picture_sat = 1.60,
			picture_exposure = 0.4, picture_contrast = 1.25, picture_tint = 0.65,
			picture_shadows = -0.80, picture_highlights = -0.10, picture_hdr = 0.60,
		},
	},
}

-- Preview and Apply must replace every channel, even when a look predates it.
local NEUTRAL = BUILTIN[1].values
for _, preset in BUILTIN do
	for key, value in NEUTRAL do
		if preset.values[key] == nil then preset.values[key] = value end
	end
end

local user: { any } = {}
local builtin_overrides: { [string]: any } = {}
local active: string? = nil

local function builtin_name(p): string
	return I18n.t(p.name_key)
end

local function clean_name(raw: any): string?
	if type(raw) ~= "string" then
		return nil
	end
	local name = string.gsub(raw, "^%s+", "")
	name = string.gsub(name, "%s+$", "")
	local length = Utf8.len(name)
	if not length or length == 0 or length > MAX_NAME then
		return nil
	end
	return name
end

local function clean_values(raw: any)
	if type(raw) ~= "table" then
		return nil
	end
	local out = {}
	for _, key in PicturePresets.KEYS do
		local v = Config.validate(key, raw[key])
		if v == nil then
			v = NEUTRAL[key]
		end
		out[key] = v
	end
	return out
end

local function same_value(a, b): boolean
	if type(a) == "number" and type(b) == "number" then
		return math.abs(a - b) <= EPS
	end
	return a == b
end

local function matches(values): boolean
	for _, key in PicturePresets.KEYS do
		if not same_value(Config.get(key), values[key]) then
			return false
		end
	end
	return true
end

-- Earlier development builds stored the day and night looks under another name.
local RENAMED = {
	["b:golden_vice"] = "b:vanilla_enhanced",
	["b:golden_vice_night"] = "b:night_drive",
	["b:amber_day"] = "b:vanilla_enhanced",
	["b:amber_night"] = "b:night_drive",
	["b:sunset"] = "b:vanilla_enhanced",
	["b:filmmaker"] = "b:vanilla_enhanced",
	["b:high_beam"] = "b:vanilla_enhanced",
}

local function canon_key(key: any): any
	if type(key) == "string" and RENAMED[key] ~= nil then
		return RENAMED[key]
	end
	return key
end

local function find(key: string?)
	key = canon_key(key)
	if key == nil then
		return nil
	end
	for _, p in PicturePresets.list() do
		if p.key == key then
			return p
		end
	end
	return nil
end

local function persist()
	local list = {}
	for _, p in user do
		table.insert(list, { id = p.id, name = p.name, values = p.values })
	end
	pcall(vise.storage.set, "picture_presets", list)
	pcall(vise.storage.set, "picture_preset", active or DEFAULT_KEY)
	pcall(vise.storage.set, "picture_builtin_overrides", builtin_overrides)
end

local function apply_values(values)
	for _, key in PicturePresets.KEYS do
		if values[key] ~= nil then
			Config.set(key, values[key])
		end
	end
	Config.set("picture_compare", false)
end

function PicturePresets.list()
	local out = {}
	for _, p in BUILTIN do
		local over = builtin_overrides[p.key]
		local values = if type(over) == "table" and type(over.values) == "table" then over.values else p.values
		table.insert(out, { key = p.key, name = builtin_name(p), builtin = true, values = values })
	end
	for _, p in user do
		table.insert(out, { key = "u:" .. tostring(p.id), name = p.name, builtin = false, values = p.values })
	end
	return out
end

local function read_users(list)
	local users = {}
	if type(list) == "table" then
		local seen = {}
		for _, raw in list do
			if #users >= MAX_USER then
				break
			end
			if type(raw) == "table" and type(raw.id) == "number" and raw.id == math.floor(raw.id) and raw.id > 0 and not seen[raw.id] then
				local name = clean_name(raw.name)
				local values = clean_values(raw.values)
				if name ~= nil and values ~= nil then
					seen[raw.id] = true
					table.insert(users, { id = raw.id, name = name, values = values })
				end
			end
		end
	end
	return users
end

local DROPPED = {
	["b:sunset"] = true,
	["b:filmmaker"] = true,
	["b:high_beam"] = true,
	["b:golden_vice"] = true,
	["b:amber_day"] = true,
}

local function read_overrides(raw_over)
	local overrides = {}
	if type(raw_over) == "table" then
		for key, raw in raw_over do
			if DROPPED[key] then
				continue
			end
			key = canon_key(key)
			if type(key) == "string" and string.sub(key, 1, 2) == "b:" and find(key) ~= nil then
				local values = clean_values(if type(raw) == "table" then raw.values or raw else nil)
				if values ~= nil then
					overrides[key] = { values = values }
				end
			end
		end
	end
	return overrides
end

-- The first The One used a cold blue grade. Replace that factory look when
-- the live sliders still match it, including after a script reload.
local OLD_THE_ONE = {
	picture_enabled = true,
	picture_temp = 7400,
	picture_sat = 0.65,
	picture_exposure = -0.5,
	picture_contrast = 1.55,
	picture_tint = -0.8,
	picture_shadows = -0.65,
	picture_highlights = -0.20,
	picture_hdr = 0,
	picture_filmmaker = false,
}

local function live_matches(values): boolean
	for _, key in PicturePresets.KEYS do
		if not same_value(Config.get(key), values[key]) then
			return false
		end
	end
	return true
end

function PicturePresets.load()
	local ok, list = pcall(vise.storage.get, "picture_presets")
	user = read_users(if ok then list else nil)
	local ok_b, raw_over = pcall(vise.storage.get, "picture_builtin_overrides")
	builtin_overrides = read_overrides(if ok_b then raw_over else nil)
	local ok_a, key = pcall(vise.storage.get, "picture_preset")
	key = canon_key(key)
	active = if ok_a and type(key) == "string" and find(key) ~= nil then key else DEFAULT_KEY
	local over = builtin_overrides["b:the_one"]
	if type(over) == "table" and type(over.values) == "table" then
		local old = true
		for _, field in PicturePresets.KEYS do
			if not same_value(over.values[field], OLD_THE_ONE[field]) then
				old = false
				break
			end
		end
		if old then
			builtin_overrides["b:the_one"] = nil
		end
	end
	if active == "b:the_one" and live_matches(OLD_THE_ONE) then
		local fresh = PicturePresets.factory_values("b:the_one")
		if fresh ~= nil then
			apply_values(fresh)
		end
	end
end

function PicturePresets.startup()
	PicturePresets.load()
	local p = find(active)
	if p ~= nil then
		apply_values(p.values)
	end
end

local function legacy(op, key, name)
	return require("cinecam_preset_actions").legacy("picture", op, canon_key(key), name)
end

function PicturePresets.apply(key: string): boolean
	local ok = legacy("apply", key)
	return ok
end

function PicturePresets.cycle(dir: number): string
	local list = PicturePresets.list()
	local at = 1
	for i, p in list do
		if p.key == active then
			at = i
			break
		end
	end
	local nxt = list[(at - 1 + dir) % #list + 1]
	PicturePresets.apply(nxt.key)
	return PicturePresets.label()
end

function PicturePresets.set_active(key: any)
	key = canon_key(key)
	if type(key) == "string" and find(key) ~= nil then
		active = key
	elseif find(active) == nil then
		active = DEFAULT_KEY
	end
end

function PicturePresets.active_key(): string?
	return active
end

function PicturePresets.modified(): boolean
	local p = find(active)
	return p == nil or not matches(p.values)
end

function PicturePresets.label(): string
	local p = find(active)
	if p == nil then
		return I18n.t("preset.unsaved")
	end
	if not matches(p.values) then
		return I18n.t("preset.modified", p.name)
	end
	return p.name
end

function PicturePresets.active_name(): string?
	local p = find(active)
	return if p ~= nil then p.name else nil
end

function PicturePresets.can_save(): boolean
	return find(active) ~= nil
end

function PicturePresets.can_overwrite(): boolean
	local p = find(active)
	return p ~= nil and not p.builtin
end

function PicturePresets.slots_full(): boolean
	return #user >= MAX_USER
end

function PicturePresets.max_name(): number
	return MAX_NAME
end

function PicturePresets.next_default_name(): string
	local names = {}
	for _, p in user do
		names[p.name] = true
	end
	local n = 1
	while names[I18n.t("preset.custom", n)] do
		n += 1
	end
	return I18n.t("preset.custom", n)
end

function PicturePresets.save_active(): (boolean, string)
	return legacy("save", active)
end

function PicturePresets.save_new(raw_name: any): (boolean, string)
	return legacy("new", nil, clean_name(raw_name) or PicturePresets.next_default_name())
end

function PicturePresets.restore_factory(): (boolean, string)
	return legacy("restore", active)
end

function PicturePresets.rename_active(raw_name: any): (boolean, string)
	return legacy("rename", active, raw_name)
end

function PicturePresets.delete_active(): (boolean, string)
	return legacy("delete", active)
end

function PicturePresets.reset_original(): string
	local _, message = legacy("reset", DEFAULT_KEY)
	return message
end

function PicturePresets.user_presets()
	local out = {}
	for _, p in user do
		table.insert(out, { id = p.id, name = p.name, values = table.clone(p.values) })
	end
	return out
end

function PicturePresets.builtin_overrides()
	local out = {}
	for key, raw in builtin_overrides do
		out[key] = { values = table.clone(raw.values) }
	end
	return out
end

function PicturePresets.load_user(raw: any)
	if type(raw) ~= "table" then
		return
	end
	pcall(vise.storage.set, "picture_presets", raw)
	PicturePresets.load()
end

function PicturePresets.load_builtin_overrides(raw: any)
	if type(raw) ~= "table" then
		return
	end
	builtin_overrides = read_overrides(raw)
	persist()
end

function PicturePresets.edit_state()
	return { active = active, users = PicturePresets.user_presets(), overrides = PicturePresets.builtin_overrides() }
end

function PicturePresets.profile_state(snap)
	local state = PicturePresets.edit_state()
	if type(snap.picture_presets) == "table" then state.users = read_users(snap.picture_presets) end
	if type(snap.picture_builtin_overrides) == "table" then
		state.overrides = read_overrides(snap.picture_builtin_overrides)
	end
	local key = canon_key(snap.picture_preset or active)
	state.active = DEFAULT_KEY
	if PicturePresets.factory_values(key) then state.active = key end
	for _, u in state.users do
		if key == "u:" .. tostring(u.id) then state.active = key end
	end
	return state
end

function PicturePresets.publish(state)
	user, builtin_overrides, active = state.users, state.overrides, state.active
end

function PicturePresets.factory_values(key)
	for _, p in BUILTIN do
		if p.key == key then return table.clone(p.values) end
	end
	return nil
end

function PicturePresets.default_key()
	return DEFAULT_KEY
end

PicturePresets.find = find
PicturePresets.canonical = canon_key

return PicturePresets
