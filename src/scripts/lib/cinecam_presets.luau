--!nonstrict
-- Camera presets: built-in looks (Vanilla close is the default) and up to MAX_USER saved custom
-- presets. A player pick is remembered for the current vehicle class. Built-ins can be saved
-- in place. Classes without a remembered pick keep the old defaults: cars the global preset,
-- motorboats, speedboats and jet skis Rider close, motorcycles and bicycles Rider far,
-- electric scooters Scooter.
--
-- Stored in vise.storage next to the settings:
--   camera_preset   "b:coil_v15" or "u:<id>" (the global fallback)
--   camera_presets  { { id = 1, name = "Custom 1", values = { cam_distance = 9, ... } }, ... }
--   camera_class_presets  { ["vehicle.sedan"] = "b:street_chase", ... }
--   camera_builtin_overrides  { ["b:cinematic"] = { values = { ... } }, ... }
-- Names can be typed in the F2 menu, or edited in scripts/.data/cinecam.json while the game is closed.

local Config = require("cinecam_config")
local I18n = require("cinecam_i18n")
local Vanilla = require("cinecam_vanilla")

local Presets = {}

-- Camera look keys stay on the live global preset. User presets also store effects, combat
-- and the other setup rows. Vehicle bodies never swap the chosen look. The camera frames
-- that same look for the detected body at pose time.
Presets.LOOK_KEYS = {
	"cam_distance",
	"cam_height",
	"cam_side",
	"cam_pitch",
	"cam_fov",
	"cam_smoothing",
	"corner_strength",
	"cam_reverse_flip",
	"cam_look",
	"fx_strength",
	"drift_freedom",
}

Presets.KEYS = {
	"cam_distance",
	"cam_height",
	"cam_side",
	"cam_pitch",
	"cam_fov",
	"cam_smoothing",
	"corner_strength",
	"cam_reverse_flip",
	"cam_look",
	"cam_collision",
	"cam_autocenter",
	"burnout_zoom_close",
	"burnout_zoom_mid",
	"burnout_zoom_far",
	"drunk_enabled",
	"drunk_intensity",
	"drunk_speed",
	"fx_strength",
	"speed_fov",
	"speed_rumble",
	"nos_enabled",
	"nos_fov",
	"nos_kick",
	"nos_rumble",
	"nos_streaks",
	"nos_streak_style",
	"nos_wind",
	"nos_wind_style",
	"nos_tint",
	"nos_palette",
	"drift_enabled",
	"spin_roof",
	"drift_trails",
	"tire_smoke",
	"drift_freedom",
	"combat_handoff",
	"combat_hide_arrows",
	"blend_seconds",
	"return_delay",
	"aim_key_enabled",
}

local MAX_USER = 10
local MAX_NAME = 32
local DEFAULT_KEY = "b:vanilla_close"
-- Movie edit became Cinematic chase. Old picks and saved tweaks follow it. Keys with no
-- successor, such as Low and tight, fall back to the global preset.
local RENAMED = { ["b:movie_edit"] = "b:cinematic" }
local FT_PER_M = 3.28084

-- fx: how strong the speed and nitro effects are. drift: how much of a slide the camera lets
-- show (0 follows the nose, 1 follows the travel direction). side: metres right of the
-- vehicle, negative is left.
local function look(distance: number, height: number, pitch: number, fov: number, smoothing: number, fx: number, drift: number, side: number?)
	return {
		cam_distance = distance,
		cam_height = height,
		cam_side = side or 0.0,
		cam_pitch = pitch,
		cam_fov = fov,
		cam_smoothing = smoothing,
		corner_strength = 0.65, -- Non-vanilla looks retain their corner follow.
		cam_reverse_flip = true,
		cam_look = true,
		fx_strength = fx,
		drift_freedom = drift,
	}
end

local function cinematic_home()
	return look(7.5, 1.9, -6, 50, 2.5, 1.5, 0.85)
end

local function stock(distance, height, pitch, fov, side: number?)
	local values = look(distance, height, pitch, fov, 6, 0, 0, side)
	values.corner_strength = 0
	return values
end

local BUILTIN = {
	{ key = "b:coil_v15", name = "Coil V15", values = look(9.0, 5.5, -18, 62, 4.0, 0.7, 0.35) },
	{ key = "b:street_chase", name = "Street chase", values = look(4.0, 6 / FT_PER_M, -13, 80, 4.0, 1.0, 0.6) },
	-- Motorcycles: eye-level behind the helmet. Distance scales with the measured bike.
	-- Just over the shoulder, a touch left, long lens, quick follow.
	{ key = "b:rider_close", name = "Rider close", values = look(9 / FT_PER_M, 4 / FT_PER_M, -10, 45, 8.0, 1.0, 0.3, -0.2 / FT_PER_M) },
	-- Low and level, well back, so the whole bike and the road ahead stay in frame.
	{ key = "b:rider_far", name = "Rider far", values = look(18 / FT_PER_M, 4.5 / FT_PER_M, 0, 55, 8.0, 1.0, 0.3) },
	-- Electric scooters: eye-level at the helmet, close enough to keep most of the deck in frame.
	{ key = "b:scooter", name = "Scooter", values = look(7 / FT_PER_M, 5 / FT_PER_M, -4, 62, 7.0, 1.0, 0.3) },
	-- Low camera car. It cuts away on clear stretches and returns to chase.
	{ key = "b:cinematic", name = "Cinematic chase", values = cinematic_home() },
	-- Flight views keep rest-pose slider seeds. The solver owns live height, stand-off and look-at.
	{ key = "b:fly_drone", name = "Flying drone", values = look(6.5, 2.5, -12, 64, 3.5, 0.45, 0.35) },
	{ key = "b:fly_drone_dyn", name = "Dynamic drone", values = look(6.5, 2.5, -12, 64, 3.5, 0.45, 0.35) },
	{ key = "b:chopper_chase", name = "Chopper chase", values = look(16.0, 100 / FT_PER_M, -38, 62, 2.2, 0.4, 0.3) },
	-- Provisional geometry until the player samples all three game views.
	{ key = "b:vanilla_close", name = "Vanilla close", values = stock(17 / FT_PER_M, 6 / FT_PER_M, -12, 50) },
	{ key = "b:vanilla_normal", name = "Vanilla normal", values = stock(19 / FT_PER_M, 7.5 / FT_PER_M, -10, 58) },
	{ key = "b:vanilla_far", name = "Vanilla far", values = stock(22 / FT_PER_M, 8.5 / FT_PER_M, -13, 64) },
}

local user: { any } = {} -- { id, name, values }
local active: string? = nil
local saved: string? = nil -- the persisted global fallback, kept while a ride borrows a default view
local ride_on = false
local ride_auto = false
local borrowed: string? = nil
local DEFAULT_CLASSES = {
	["vehicle.large"] = "b:chopper_chase",
	["vehicle.motorcycle"] = "b:street_chase",
	["vehicle.muscle"] = "b:street_chase",
	["vehicle.offroad"] = "b:street_chase",
	["vehicle.sports"] = "b:vanilla_close",
}
local class_map: { [string]: string } = {}
local builtin_overrides: { [string]: any } = {}
local stock_values = {}
local class_sync_pending = true
local live_class: () -> string?
local class_now: string? = nil

local function clean_name(raw: any): string?
	if type(raw) ~= "string" then
		return nil
	end
	local name = string.gsub(raw, "[%c]", "")
	name = string.match(name, "^%s*(.-)%s*$") or ""
	if #name == 0 then
		return nil
	end
	local chars, i = 0, 1
	while i <= #name and chars < MAX_NAME do
		local b = string.byte(name, i)
		local width = if b >= 240 then 4 elseif b >= 224 then 3 elseif b >= 192 then 2 else 1
		i += width
		chars += 1
	end
	return string.sub(name, 1, i - 1)
end

local function builtin_name(p): string
	local id = string.sub(p.key, 3)
	local text = I18n.t("preset." .. id)
	return if text ~= "preset." .. id then text else p.name
end

function Presets.max_name(): number
	return MAX_NAME
end

function Presets.slots_full(): boolean
	return #user >= MAX_USER
end

function Presets.next_default_name(): string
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
			if fallback == nil then
				local entry = Config.schema(key)
				fallback = if entry ~= nil then entry.default else nil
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
	pcall(vise.storage.set, "camera_preset", saved)
	pcall(vise.storage.set, "camera_class_presets", class_map)
	pcall(vise.storage.set, "camera_builtin_overrides", builtin_overrides)
end

-- Every preset, built-ins first: { key, name, builtin, values }.
function Presets.list()
	local out = {}
	for _, p in BUILTIN do
		local over = builtin_overrides[p.key]
		local values = if type(over) == "table" and type(over.values) == "table" then over.values else stock_values[p.key] or p.values
		table.insert(out, { key = p.key, name = builtin_name(p), builtin = true, values = values })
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

local function current_key(key: any): any
	return RENAMED[key] or key
end

local function read_class_map(raw)
	local map = {}
	for id, saved_key in raw do
		local key = current_key(saved_key)
		if type(id) == "string" and type(key) == "string" and find(key) ~= nil then
			map[id] = key
		end
	end
	return map
end

local function read_overrides(raw)
	local overrides = {}
	for saved_key, item in raw do
		local key = current_key(saved_key)
		-- The renamed preset is the one that stayed, so its tweaks win over the old key's.
		local superseded = false
		for old, new in RENAMED do
			superseded = superseded or (saved_key == new and raw[old] ~= nil)
		end
		if type(key) == "string" and string.sub(key, 1, 2) == "b:" and not superseded and find(key) ~= nil then
			local source = if type(item) == "table" then item.values or item else nil
			local values = clean_values(source)
			if values ~= nil then
				-- An edit of a factory look need not capture unrelated combat/effect settings.
				if item.look_only == true then
					values = Presets.copy_values(values)
				end
				overrides[key] = { values = values, look_only = item.look_only == true or nil }
			end
		end
	end
	return overrides
end

-- An Override preset that is gone turns off, the same as deleting it.
local function read_forced()
	local saved_key = Config.get("override_preset")
	if type(saved_key) ~= "string" or saved_key == "" then
		return
	end
	local key = current_key(saved_key)
	if find(key) == nil then
		Config.set("override_preset", "")
		Config.set("override_enabled", false)
	elseif key ~= saved_key then
		Config.set("override_preset", key)
	end
end

Presets.validate_forced = read_forced

function Presets.find(key: string?)
	return find(key)
end

function Presets.default_key(): string
	return DEFAULT_KEY
end

function Presets.copy_values(values)
	local out = {}
	for _, key in Presets.LOOK_KEYS do
		out[key] = values[key]
	end
	return out
end

function Presets.live_values()
	local values = {}
	for _, key in Presets.LOOK_KEYS do
		values[key] = Config.get(key)
	end
	return values
end

local function sync_height_mode(key: string?)
	Config.set_chopper_height(key == "b:chopper_chase")
end

function Presets.sync_height_mode()
	sync_height_mode(active)
end

function Presets.apply_values(values)
	if type(values) ~= "table" then
		return
	end
	for _, key in Presets.KEYS do
		if values[key] ~= nil then
			Config.set(key, values[key])
		end
	end
end

local function matches(values): boolean
	for _, key in Presets.KEYS do
		local b = values[key]
		if b ~= nil then
			local a = Config.get(key)
			if type(a) == "number" and type(b) == "number" then
				if math.abs(a - b) > 1e-3 then
					return false
				end
			elseif a ~= b then
				return false
			end
		end
	end
	return true
end

function Presets.matches_values(values): boolean
	return type(values) == "table" and matches(values)
end

-- Reads saved presets and the active choice (call after Config.load).
function Presets.load(resume: boolean?)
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
	table.clear(class_map)
	local ok_c, raw_map = pcall(vise.storage.get, "camera_class_presets")
	if ok_c and type(raw_map) == "table" then
		class_map = read_class_map(raw_map)
	else
		for id, key in DEFAULT_CLASSES do
			class_map[id] = key
		end
	end
	table.clear(builtin_overrides)
	local ok_b, raw_over = pcall(vise.storage.get, "camera_builtin_overrides")
	if ok_b and type(raw_over) == "table" then
		builtin_overrides = read_overrides(raw_over)
	end
	local ok_a, key = pcall(vise.storage.get, "camera_preset")
	key = current_key(key)
	active = if ok_a and type(key) == "string" and find(key) ~= nil then key else DEFAULT_KEY
	read_forced()
	saved = active
	ride_on = false
	ride_auto = false
	borrowed = nil
	class_sync_pending = true
	-- A class-only or forced camera can own the autosaved values without being
	-- the global fallback. Never pair them with a different vehicle's preset.
	local got, live = pcall(vise.storage.get, "camera_live_preset")
	if resume ~= false and got and type(live) == "table" and live.fallback == saved and find(live.key) then
		active = live.key
		ride_on = live.ride == true
		ride_auto = live.auto == true
		borrowed = active
	end
	sync_height_mode(active)
end

-- The active preset is the look CineCam starts with: apply it over whatever was left unsaved.
function Presets.startup()
	Presets.load(false)
	local p = find(active)
	if p ~= nil then
		sync_height_mode(active)
		Presets.apply_values(p.values)
	end
end

-- Resolve lazily: Actions uses both libraries, but neither needs it at module load.
local function legacy(op, key, name, id)
	return require("cinecam_preset_actions").legacy("camera", op, key, name, id)
end

function Presets.apply(key: string): boolean
	local ok = legacy("apply", key)
	return ok
end

local function remember_live()
	pcall(vise.storage.set, "camera_live_preset", { key = active, fallback = saved, ride = ride_on, auto = ride_auto })
end

-- Every vehicle comes up on its class default. Cars load the global preset. Motorcycles
-- and bicycles come up on Rider far, electric scooters on Scooter, and motorboats,
-- speedboats and jet skis on Rider close. A look picked on one of those rides stays for
-- that ride only. `want` is the borrowed preset key, or nil when the ride ends.
function Presets.sync_ride_borrow(want: string?)
	if want == nil then
		if not ride_on then
			return
		end
		ride_on = false
		borrowed = nil
		ride_auto = false
		local p = find(saved)
		if p ~= nil then
			sync_height_mode(saved)
			Presets.apply_values(p.values)
			active = saved
			remember_live()
		end
		return
	end
	-- Same ride: keep the default, or the look picked on it.
	if ride_on and borrowed == want then
		return
	end
	local p = find(want)
	if p == nil then
		return
	end
	ride_on = true
	borrowed = want
	sync_height_mode(want)
	Presets.apply_values(p.values)
	active = want
	ride_auto = true
	remember_live()
end

function Presets.sync_rider_boat(want: boolean)
	Presets.sync_ride_borrow(if want then "b:rider_close" else nil)
end

-- Override preset: while on, one preset loads on every vehicle class and replaces the
-- Rider, Scooter and boat defaults. Turning it off brings the usual look back.
function Presets.override_key(): string?
	if Config.get("override_enabled") ~= true then
		return nil
	end
	local key = Config.get("override_preset")
	return if find(key) ~= nil then key else nil
end

-- Show the same choice that Home will enable, even before the first pick.
function Presets.override_choice()
	return find(Config.get("override_preset")) or find(saved) or find(DEFAULT_KEY)
end

function Presets.override_label(): string
	return Presets.override_choice().name
end

-- With no forced preset picked yet, the global look on screen becomes the override.
function Presets.toggle_override(): (boolean, string)
	if Config.get("override_enabled") == true then
		Config.set("override_enabled", false)
		return false, I18n.t("toast.override_off")
	end
	local choice = Presets.override_choice()
	if Config.get("override_preset") ~= choice.key then Config.set("override_preset", choice.key) end
	Config.set("override_enabled", true)
	return true, I18n.t("toast.override_on", choice.name)
end

function Presets.cycle_override(dir: number)
	local list = Presets.list()
	local current = Presets.override_choice().key
	local at = 0
	for i, p in list do
		if p.key == current then
			at = i
			break
		end
	end
	if at == 0 then
		at = if dir > 0 then 0 else 1
	end
	Config.set("override_preset", list[(at - 1 + dir) % #list + 1].key)
end

function Presets.persist_key(): string?
	return saved
end

-- True while a bike, scooter or boat has its own look on screen instead of the global preset.
function Presets.ride_auto(): boolean
	return ride_auto
end

-- A different vehicle: the next sync loads that vehicle's class default again, even when
-- it is the same class as the last ride.
function Presets.new_vehicle()
	borrowed = nil
	class_sync_pending = true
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

function Presets.refresh_stock()
	local reload = Vanilla.active(active) and not builtin_overrides[active] and not Presets.modified()
	table.clear(stock_values)
	for _, p in BUILTIN do
		local v = Vanilla.pose(p.key)
		if v then stock_values[p.key] = stock(v.cam_distance, v.cam_height, v.cam_pitch, v.cam_fov) end
	end
	if reload then Presets.apply_values(find(active).values) end
end

function Presets.measured_stock()
	return stock_values[active] ~= nil and not builtin_overrides[active]
end

function Presets.stock_status()
	if not Vanilla.active(active) then return nil end
	if Vanilla.native(active) then return I18n.t("vanilla.native") end
	return I18n.t(if Presets.measured_stock() then "vanilla.calibrated" else "vanilla.fallback")
end

function Presets.label(): string
	local p = Presets.current()
	if p == nil then
		return I18n.t("preset.unsaved")
	end
	local name = if p.builtin then builtin_name(p) else p.name
	if not matches(p.values) then
		return I18n.t("preset.modified", name)
	end
	return name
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
	-- A forced look wins on the next class sync. Change that look itself
	-- instead of briefly applying a class preset that will snap back.
	if Presets.override_key() then
		Config.set("override_preset", list[nxt].key)
	else
		Presets.apply(list[nxt].key)
	end
	return list[nxt].name
end

-- Saves the current camera, effects, combat and setup rows as a new user preset.
-- `raw_name` is optional. Empty or missing names become Custom 1, Custom 2, and so on.
function Presets.save_new(raw_name: string?): (boolean, string)
	return legacy("new", nil, clean_name(raw_name) or Presets.next_default_name())
end

function Presets.can_overwrite(): boolean
	local p = find(active)
	return p ~= nil and not p.builtin
end

-- Built-ins and custom presets can both be saved in place.
function Presets.can_save(): boolean
	return find(active) ~= nil
end

function Presets.active_name(): string?
	local p = Presets.current()
	if p == nil then
		return nil
	end
	return if p.builtin then builtin_name(p) else p.name
end

-- Renames the active custom preset. Built-ins keep their names.
function Presets.rename_active(raw_name: string): (boolean, string)
	return legacy("rename", active, clean_name(raw_name))
end

-- Overwrites the active preset with the current camera rows. Built-ins keep their key.
function Presets.save_active(): (boolean, string)
	return legacy("save", active)
end

function Presets.restore_factory(): (boolean, string)
	return legacy("restore", active)
end

-- Deletes the active custom preset. The current camera settings stay as they are.
function Presets.delete_active(): (boolean, string)
	return legacy("delete", active)
end

-- The active preset key (for the saved snapshot).
function Presets.active_key(): string?
	return active
end

-- The look Save settings should keep: the global preset while a ride is borrowing its default view.
function Presets.save_values()
	if not ride_auto then
		return Presets.live_values()
	end
	local p = find(saved)
	if p ~= nil then
		return Presets.copy_values(p.values)
	end
	return Presets.live_values()
end

-- Marks a preset active without touching the camera settings (the saved snapshot carries its
-- own). Unknown keys clear the choice.
function Presets.set_active(key: any)
	key = current_key(key)
	active = if type(key) == "string" and find(key) ~= nil then key else nil
	saved = active
	read_forced()
	ride_on = false
	ride_auto = false
	borrowed = nil
	persist()
	remember_live()
end

function Presets.reset_to_default()
	Presets.apply(DEFAULT_KEY)
end

function Presets.note_class(id: string?)
	class_now = if type(id) == "string" then id else nil
end

-- The camera tick updates the class. A menu pick can happen before that tick, so read
-- the vehicle that is on screen now.
function live_class(): string?
	local ok, camera = pcall(require, "cinecam_camera")
	if ok and type(camera) == "table" and type(camera.refresh_class) == "function" then
		local id = camera.refresh_class()
		if type(id) == "string" and id ~= "" then
			class_now = id
		end
	end
	return class_now
end

function Presets.class_key(id: string?): string?
	if type(id) ~= "string" then
		return nil
	end
	local key = class_map[id]
	return if find(key) ~= nil then key else nil
end

function Presets.assign_class(id: string, key: string): boolean
	local ok = legacy("assign", key, nil, id)
	return ok
end

function Presets.clear_class(id: string?)
	legacy("clear", nil, nil, id)
end

function Presets.clear_classes()
	table.clear(class_map)
	persist()
end

function Presets.class_map()
	local out = {}
	for id, key in class_map do
		out[id] = key
	end
	return out
end

function Presets.load_class_map(raw: any)
	if type(raw) ~= "table" then
		return
	end
	class_map = read_class_map(raw)
	persist()
end

function Presets.builtin_overrides()
	local out = {}
	for key, raw in builtin_overrides do
		out[key] = { values = table.clone(raw.values), look_only = raw.look_only }
	end
	return out
end

function Presets.load_builtin_overrides(raw: any)
	if type(raw) ~= "table" then
		return
	end
	builtin_overrides = read_overrides(raw)
	persist()
end

local function ride_class(id: string?): boolean
	return id == "vehicle.motorcycle"
		or id == "vehicle.offroad_motorcycle"
		or id == "vehicle.scooter"
		or id == "vehicle.bicycle"
		or id == "vehicle.boat"
end

-- Actions works on a detached copy and publishes it only after storage succeeds.
function Presets.edit_state()
	local users = {}
	for _, u in user do
		table.insert(users, { id = u.id, name = u.name, values = table.clone(u.values) })
	end
	return {
		users = users, overrides = Presets.builtin_overrides(), classes = Presets.class_map(),
		active = active, fallback = saved or DEFAULT_KEY, ride = ride_on, auto = ride_auto,
		borrowed = borrowed, pending = class_sync_pending,
	}
end

function Presets.profile_state(snap)
	local state = Presets.edit_state()
	local key = current_key(snap.preset or state.fallback)
	state.fallback = if find(key) then key else DEFAULT_KEY
	state.active = state.fallback
	state.ride, state.auto, state.borrowed, state.pending = false, false, nil, true
	if type(snap.class_presets) == "table" then state.classes = read_class_map(snap.class_presets) end
	if type(snap.builtin_overrides) == "table" then state.overrides = read_overrides(snap.builtin_overrides) end
	return state
end

function Presets.publish(state)
	user, builtin_overrides, class_map = state.users, state.overrides, state.classes
	active, saved, ride_on, ride_auto = state.active, state.fallback, state.ride, state.auto
	borrowed, class_sync_pending = state.borrowed, state.pending
end

function Presets.factory_values(key)
	for _, p in BUILTIN do
		if p.key == key then return table.clone(stock_values[key] or p.values) end
	end
	return nil
end

Presets.live_class = live_class
Presets.ride_class = ride_class
Presets.canonical = current_key

-- Remembered class choice, otherwise the old class or global fallback. Never writes the map.
function Presets.sync_class(id: string?, fallback: string?)
	Presets.note_class(id)
	local remembered = Presets.class_key(id)
	local override = Presets.override_key()
	local want = override or remembered or fallback
	-- No remembered pick and no ride default: the global preset.
	if want == nil then
		want = if find(saved) ~= nil then saved else DEFAULT_KEY
	end
	-- A deleted preset leaves the live camera unsaved until the next vehicle or pick.
	if active == nil and not class_sync_pending then
		return
	end
	class_sync_pending = false
	local auto = override == nil and remembered == nil and fallback ~= nil
	-- Already on the wanted look. Keep unsaved slider edits instead of reloading the preset.
	if active == want then
		borrowed = want
		ride_on = ride_class(id) or override ~= nil
		if not auto then
			ride_auto = false
		end
		return
	end
	local p = find(want)
	if p ~= nil then
		sync_height_mode(want)
		Presets.apply_values(p.values)
		active = want
		ride_on = ride_class(id) or override ~= nil or auto
		borrowed = want
		ride_auto = auto
		remember_live()
	end
end

return Presets
