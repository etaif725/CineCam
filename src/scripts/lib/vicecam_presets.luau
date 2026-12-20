--!nonstrict
-- Camera presets: built-in looks (Cinematic chase is the default) and up to MAX_USER saved custom
-- presets. The preset last loaded or saved is the active one, and it is applied on every
-- start, so it is the look ViceCam comes up with.
--
-- Stored in vise.storage next to the settings:
--   camera_preset   "b:coil_v15" or "u:<id>" (the active preset)
--   camera_presets  { { id = 1, name = "Custom 1", values = { cam_distance = 9, ... } }, ... }
-- Names can be edited by hand in scripts/.data/vicecam.json while the game is closed.

local Config = require("vicecam_config")

local Presets = {}

Presets.KEYS = {
	"cam_distance",
	"cam_height",
	"cam_pitch",
	"cam_fov",
	"cam_smoothing",
	"cam_reverse_flip",
	"cam_look",
	"fx_strength",
	"drift_freedom",
}

local MAX_USER = 10
local MAX_NAME = 32
local DEFAULT_KEY = "b:cinematic"
local FT_PER_M = 3.28084

-- fx: how strong the speed and nitro effects are. drift: how much of a slide the camera lets
-- show (0 follows the nose, 1 follows the travel direction).
local function look(distance: number, height: number, pitch: number, fov: number, smoothing: number, fx: number, drift: number)
	return {
		cam_distance = distance,
		cam_height = height,
		cam_pitch = pitch,
		cam_fov = fov,
		cam_smoothing = smoothing,
		cam_reverse_flip = true,
		cam_look = true,
		fx_strength = fx,
		drift_freedom = drift,
	}
end

local BUILTIN = {
	{ key = "b:coil_v15", name = "Coil V15", values = look(9.0, 5.5, -18, 62, 4.0, 0.7, 0.35) },
	{ key = "b:street_chase", name = "Street chase", values = look(4.0, 6 / FT_PER_M, -13, 80, 4.0, 1.0, 0.6) },
	-- Motorcycles: just above the helmet with a narrow lens, so the rider fills the frame.
	{ key = "b:rider_close", name = "Rider close", values = look(10 / FT_PER_M, 5 / FT_PER_M, -5, 60, 7.0, 1.0, 0.3) },
	{ key = "b:rider_far", name = "Rider far", values = look(18 / FT_PER_M, 7 / FT_PER_M, -8, 60, 6.0, 1.0, 0.3) },
	-- Low, long lens, lazy follow: the showcase for the speed effects and the drift cam.
	{ key = "b:cinematic", name = "Cinematic chase", values = look(7.5, 1.9, -6, 50, 2.5, 1.5, 0.85) },
	{ key = "b:high_drone", name = "High drone", values = look(12.0, 30 / FT_PER_M, -32, 70, 4.0, 0.5, 0.4) },
	{ key = "b:arcade", name = "Arcade racer", values = look(7.0, 3.0, -12, 80, 6.0, 1.2, 0.7) },
	{ key = "b:low_tight", name = "Low and tight", values = look(4.5, 1.5, -4, 75, 8.0, 1.0, 0.6) },
}

local user: { any } = {} -- { id, name, values }
local active: string? = nil

local function clean_name(raw: any): string?
	if type(raw) ~= "string" then
		return nil
	end
	local name = string.gsub(raw, "[%c]", "")
	name = string.match(name, "^%s*(.-)%s*$") or ""
	if #name == 0 then
		return nil
	end
	return string.sub(name, 1, MAX_NAME)
end

local function clean_values(raw: any)
	if type(raw) ~= "table" then
		return nil
	end
	local out = {}
	for _, key in Presets.KEYS do
		local v = Config.validate(key, raw[key])
		if v == nil then
			local fallback = BUILTIN[1].values[key]
			for _, preset in BUILTIN do
				if preset.key == DEFAULT_KEY then
					fallback = preset.values[key]
					break
				end
			end
			v = Config.validate(key, fallback)
		end
		out[key] = v
	end
	return out
end

local function persist()
	local list = {}
	for _, p in user do
		table.insert(list, { id = p.id, name = p.name, values = p.values })
	end
	pcall(vise.storage.set, "camera_presets", list)
	pcall(vise.storage.set, "camera_preset", active)
end

-- Every preset, built-ins first: { key, name, builtin, values }.
function Presets.list()
	local out = {}
	for _, p in BUILTIN do
		table.insert(out, { key = p.key, name = p.name, builtin = true, values = p.values })
	end
	for _, p in user do
		table.insert(out, { key = "u:" .. tostring(p.id), name = p.name, builtin = false, values = p.values })
	end
	return out
end

local function find(key: string?)
	if key == nil then
		return nil
	end
	for _, p in Presets.list() do
		if p.key == key then
			return p
		end
	end
	return nil
end

local function matches(values): boolean
	for _, key in Presets.KEYS do
		local a, b = Config.get(key), values[key]
		if type(a) == "number" and type(b) == "number" then
			if math.abs(a - b) > 1e-3 then
				return false
			end
		elseif a ~= b then
			return false
		end
	end
	return true
end

-- Reads saved presets and the active choice (call after Config.load).
function Presets.load()
	table.clear(user)
	local ok, list = pcall(vise.storage.get, "camera_presets")
	if ok and type(list) == "table" then
		local seen = {}
		for _, raw in list do
			if #user >= MAX_USER then
				break
			end
			if type(raw) == "table" and type(raw.id) == "number" and raw.id == math.floor(raw.id) and raw.id > 0 and not seen[raw.id] then
				local name = clean_name(raw.name)
				local values = clean_values(raw.values)
				if name ~= nil and values ~= nil then
					seen[raw.id] = true
					table.insert(user, { id = raw.id, name = name, values = values })
				end
			end
		end
	end
	local ok_a, key = pcall(vise.storage.get, "camera_preset")
	active = if ok_a and type(key) == "string" and find(key) ~= nil then key else nil
end

-- The active preset is the look ViceCam starts with: apply it over whatever was left unsaved.
function Presets.startup()
	Presets.load()
	local p = find(active)
	if p ~= nil then
		for _, key in Presets.KEYS do
			Config.set(key, p.values[key])
		end
	end
end

function Presets.apply(key: string): boolean
	local p = find(key)
	if p == nil then
		return false
	end
	for _, k in Presets.KEYS do
		Config.set(k, p.values[k])
	end
	active = key
	persist()
	return true
end

-- The active preset, or (with nothing chosen yet) the built-in the current values match.
function Presets.current()
	local p = find(active)
	if p ~= nil then
		return p
	end
	for _, b in Presets.list() do
		if matches(b.values) then
			return b
		end
	end
	return nil
end

function Presets.modified(): boolean
	local p = Presets.current()
	return p == nil or not matches(p.values)
end

function Presets.label(): string
	local p = Presets.current()
	if p == nil then
		return "Unsaved look"
	end
	if not matches(p.values) then
		return p.name .. " (modified)"
	end
	return p.name
end

-- Loads the next (dir = 1) or previous (dir = -1) preset in the list.
function Presets.cycle(dir: number): string
	local list = Presets.list()
	local p = Presets.current()
	local index = 0
	if p ~= nil then
		for i, q in list do
			if q.key == p.key then
				index = i
				break
			end
		end
	end
	local nxt
	if index == 0 then
		nxt = if dir > 0 then 1 else #list
	else
		nxt = (index - 1 + dir) % #list + 1
	end
	Presets.apply(list[nxt].key)
	return list[nxt].name
end

local function snapshot()
	local values = {}
	for _, key in Presets.KEYS do
		values[key] = Config.get(key)
	end
	return values
end

-- Saves the current camera settings as a new custom preset and makes it the active one.
function Presets.save_new(): (boolean, string)
	if #user >= MAX_USER then
		return false, string.format("All %d custom slots are used. Delete one first", MAX_USER)
	end
	local id = 0
	local names = {}
	for _, p in user do
		id = math.max(id, p.id)
		names[p.name] = true
	end
	id += 1
	local n = 1
	while names["Custom " .. tostring(n)] do
		n += 1
	end
	local name = "Custom " .. tostring(n)
	table.insert(user, { id = id, name = name, values = snapshot() })
	active = "u:" .. tostring(id)
	persist()
	return true, "Saved as " .. name
end

local function active_user()
	local p = Presets.current()
	if p == nil or p.builtin then
		return nil
	end
	local id = tonumber(string.sub(p.key, 3))
	for i, u in user do
		if u.id == id then
			return u, i
		end
	end
	return nil
end

function Presets.can_overwrite(): boolean
	return active_user() ~= nil
end

function Presets.active_name(): string?
	local p = Presets.current()
	return if p ~= nil then p.name else nil
end

-- Overwrites the active custom preset with the current camera settings.
function Presets.save_active(): (boolean, string)
	local u = active_user()
	if u == nil then
		return false, "Built-in presets are read-only. Use Save as new preset"
	end
	u.values = snapshot()
	active = "u:" .. tostring(u.id)
	persist()
	return true, "Saved " .. u.name
end

-- Deletes the active custom preset. The current camera settings stay as they are.
function Presets.delete_active(): (boolean, string)
	local u, i = active_user()
	if u == nil then
		return false, "Built-in presets cannot be deleted"
	end
	table.remove(user, i)
	active = nil
	persist()
	return true, "Deleted " .. u.name
end

-- The active preset key (for the saved snapshot).
function Presets.active_key(): string?
	return active
end

-- Marks a preset active without touching the camera settings (the saved snapshot carries its
-- own). Unknown keys clear the choice.
function Presets.set_active(key: any)
	active = if type(key) == "string" and find(key) ~= nil then key else nil
	persist()
end

function Presets.reset_to_default()
	Presets.apply(DEFAULT_KEY)
end

return Presets
