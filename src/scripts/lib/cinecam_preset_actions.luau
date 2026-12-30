--!nonstrict
-- Commands operate on detached library state. Publish only after every storage
-- write succeeds. Never change the live camera to inspect or edit another shot.
local Config = require("cinecam_config")
local Camera = require("cinecam_presets")
local Picture = require("cinecam_picture_presets")
local HudLib = require("cinecam_hud_presets")
local Scenarios = require("cinecam_scenarios")
local t = require("cinecam_i18n").t
local libraries = { camera = Camera, picture = Picture, hud = HudLib }
local Actions = {}

function Actions.get(scope, key)
	local lib = libraries[scope]
	local p = lib and lib.find(key)
	if not p then return nil end
	return { key = p.key, name = p.name, builtin = p.builtin, values = table.clone(p.values) }
end

function Actions.live(scope)
	local lib = libraries[scope]
	if lib.clean then
		local p = lib.find(lib.active_key())
		return p and table.clone(p.values) or {}
	end
	local out = {}
	for _, field in lib.KEYS do out[field] = Config.get(field) end
	return out
end

local function copy(value)
	if type(value) ~= "table" then return value end
	local out = {}
	for k, v in value do out[k] = copy(v) end
	return out
end

function Actions.write(changes)
	if not Config.stage_choices(changes) then return false end
	local previous, written = {}, {}
	for k in changes do
		local ok, v = pcall(vise.storage.get, k)
		if not ok then return false end
		previous[k] = v
	end
	for k, v in changes do
		if previous[k] == v then continue end
		local ok, result = pcall(vise.storage.set, k, copy(v))
		if not ok or result == false then
			for _, id in written do pcall(vise.storage.set, id, previous[id]) end
			return false
		end
		table.insert(written, k)
	end
	return true
end

local function cleanProfile(snap, scope, key)
	if type(snap) ~= "table" then return false end
	local changed = false
	if scope == "camera" then
		if snap.preset == key then snap.preset, changed = Camera.default_key(), true end
		if type(snap.class_presets) == "table" then
			for class, id in snap.class_presets do
				if id == key then snap.class_presets[class], changed = nil, true end
			end
		end
		if type(snap.values) == "table" and snap.values.override_preset == key then
			snap.values.override_preset, snap.values.override_enabled, changed = "", false, true
		end
	elseif scope == "hud" then
		if snap.hud_preset == key then snap.hud_preset, changed = HudLib.default_key(), true end
		if type(snap.hud_presets) == "table" then
			for i = #snap.hud_presets, 1, -1 do
				local u = snap.hud_presets[i]
				if type(u) == "table" and "u:" .. tostring(u.id) == key then
					table.remove(snap.hud_presets, i)
					changed = true
				end
			end
		end
		if type(snap.hud_class_presets) == "table" then
			for class, id in snap.hud_class_presets do
				if id == key then snap.hud_class_presets[class], changed = nil, true end
			end
		end
		if type(snap.values) == "table" and snap.values.hud_override_preset == key then
			snap.values.hud_override_preset, snap.values.hud_override_enabled, changed = "", false, true
		end
	else
		if snap.picture_preset == key then snap.picture_preset, changed = Picture.default_key(), true end
		if type(snap.picture_presets) == "table" then
			for i = #snap.picture_presets, 1, -1 do
				local u = snap.picture_presets[i]
				if type(u) == "table" and "u:" .. tostring(u.id) == key then
					table.remove(snap.picture_presets, i)
					changed = true
				end
			end
		end
	end
	return changed
end

function Actions.references(scope, key)
	local refs = {}
	if libraries[scope].active_key() == key then table.insert(refs, t("studio.active")) end
	if scope == "camera" then
		if Camera.persist_key() == key then table.insert(refs, t("studio.fallback")) end
		for class, id in Camera.class_map() do
			if id == key then table.insert(refs, Scenarios.label(class)) end
		end
		if Config.get("override_preset") == key then table.insert(refs, t("studio.forced")) end
	elseif scope == "hud" then
		for class, id in HudLib.class_map() do
			if id == key then table.insert(refs, Scenarios.label(class)) end
		end
	end
	local ok, snap = pcall(vise.storage.get, "saved_profile")
	if ok and cleanProfile(copy(snap), scope, key) then table.insert(refs, t("row.saved")) end
	return refs
end

local function validated(lib, source, base)
	if lib.clean then return lib.clean(source, base) end
	local values = {}
	for _, field in lib.KEYS do
		local v = source[field]
		if v == nil then v = base[field] end
		if v ~= nil then
			values[field] = Config.validate(field, v)
			if values[field] == nil then return nil end
		end
	end
	return values
end

local function execute(scope, op, key, opts, legacy)
	local lib = libraries[scope]
	if not lib then return false, t("studio.unavailable") end
	local camera = lib == Camera
	local hud = lib == HudLib
	local item = Actions.get(scope, key)
	if op ~= "new" and op ~= "clear" and not item then return false, t("toast.readonly") end
	if not opts.confirmed and (op == "delete" or op == "restore" or op == "save" or op == "force"
		or (op == "apply" and lib.modified())) then return false, t("studio.confirm") end
	local state, writes = lib.edit_state(), {}
	local index, nextID = nil, 1
	for i, u in state.users do
		if "u:" .. u.id == key then index = i end
		nextID = math.max(nextID, u.id + 1)
	end
	local name = opts.name
	if op == "new" or op == "rename" then
		if op == "new" and #state.users >= 10 then return false, t("toast.slots_full", 10) end
		if op == "rename" and not index then return false, t("toast.builtin_names") end
		if type(name) ~= "string" then return false, t("toast.type_name") end
		name = name:match("^%s*(.-)%s*$")
		local count = 0
		for _ in name:gmatch("[^\128-\191]") do count += 1 end
		if count == 0 or count > lib.max_name() or name:find("%c") then return false, t("toast.type_name") end
		for i, u in state.users do
			if (op == "new" or i ~= index) and u.name:lower() == name:lower() then return false, t("toast.name_taken", name) end
		end
	end
	local message, apply
	if op == "apply" or (op == "reset" and not camera and not hud) then
		if hud then
			local class = opts.class
			if class and HudLib.supports(class) then state.classes[class] = key end
			state.active, apply, message = key, nil, item.name
		else
			if camera then
				local class = opts.class
				if legacy then class = Camera.live_class()
				elseif not class or class ~= Camera.live_class() or Camera.override_key() then
					return false, t("studio.stale")
				end
				if class then state.classes[class] = key end
				state.ride, state.auto, state.pending = Camera.ride_class(class), false, false
				if not state.ride then state.fallback = key end
			elseif op == "reset" then
				state.overrides[key] = nil
				item.values = lib.factory_values(key)
			end
			state.active, apply, message = key, item.values, item.name
		end
	elseif op == "new" or op == "save" then
		local live = Actions.live(scope)
		local values = validated(lib, opts.values or live, if item and item.builtin then item.values else live)
		if not values then return false, t("toast.readonly") end
		if op == "new" then
			key = "u:" .. nextID
			table.insert(state.users, { id = nextID, name = name, values = values })
			if legacy then
				state.active = key
				if camera then
					state.fallback, state.auto, state.ride = key, false, false
					local class = Camera.live_class()
					if class then state.classes[class] = key end
				end
			end
			message = t("toast.saved_as", name)
		else
			if index then state.users[index].values = values
			else state.overrides[key] = { values = values, look_only = camera and values.cam_collision == nil or nil } end
			message = t("toast.saved", item.name)
		end
	elseif op == "restore" then
		if not item.builtin then return false, t("toast.readonly") end
		state.overrides[key] = nil
		if state.active == key and not hud then apply = lib.factory_values(key) end
		message = t("toast.factory", item.name)
	elseif op == "rename" then
		state.users[index].name = name
		message = t("toast.renamed", name)
	elseif op == "delete" then
		if not index then return false, t("toast.no_delete") end
		local ok, profile = pcall(vise.storage.get, "saved_profile")
		if not ok then return false, t("toast.save_fail") end
		local snap = copy(profile)
		if cleanProfile(snap, scope, key) then writes.saved_profile = snap end
		table.remove(state.users, index)
		if camera then
			for class, id in state.classes do if id == key then state.classes[class] = nil end end
			if state.fallback == key then state.fallback = lib.default_key() end
			if state.borrowed == key then state.borrowed = nil end
			if Config.get("override_preset") == key then writes.override_preset, writes.override_enabled = "", false end
			if state.active == key then state.active, state.auto, state.pending = nil, false, false end
		elseif hud then
			for class, id in state.classes do if id == key then state.classes[class] = nil end end
			if state.active == key then state.active = lib.default_key() end
			if Config.get("hud_override_preset") == key then writes.hud_override_preset, writes.hud_override_enabled = "", false end
		elseif state.active == key then
			state.active = lib.default_key()
			apply = lib.find(state.active).values
		end
		message = t("toast.deleted", item.name)
	elseif (camera or hud) and (op == "assign" or op == "clear") then
		local class = opts.class
		if not class or not table.find(Scenarios.vehicle_ids(), class) then return false, t("studio.unavailable") end
		if hud and not HudLib.supports(class) then return false, t("studio.unavailable") end
		state.classes = state.classes or {}
		state.classes[class] = if op == "clear" then nil else key
		message = if op == "clear" then t("toast.class_cleared", Scenarios.label(class)) else t("toast.class_assigned", item.name, Scenarios.label(class))
	elseif camera and op == "force" then
		writes.override_enabled, writes.override_preset = true, key
		message = t("toast.override_on", item.name)
	else
		return false, t("studio.unavailable")
	end
	if camera then
		writes.camera_presets, writes.camera_builtin_overrides = state.users, state.overrides
		writes.camera_preset, writes.camera_class_presets = state.fallback, state.classes
		writes.camera_live_preset = { key = state.active, fallback = state.fallback, ride = state.ride, auto = state.auto }
	elseif hud then
		writes.hud_presets, writes.hud_builtin_overrides = state.users, state.overrides
		writes.hud_preset, writes.hud_class_presets = state.active, state.classes
	else
		writes.picture_presets, writes.picture_builtin_overrides = state.users, state.overrides
		writes.picture_preset = state.active
		writes.picture_live_preset = state.active
	end
	-- A reload can occur before the next slider autosave. Commit the look and
	-- its source in the same batch so a rejected field also cancels Apply.
	if apply then
		for _, field in lib.KEYS do
			if apply[field] ~= nil then writes[field] = apply[field] end
		end
	end
	if not Actions.write(writes) then return false, t("toast.save_fail") end
	lib.publish(state)
	if writes.override_preset ~= nil then
		Config.set("override_preset", writes.override_preset)
		Config.set("override_enabled", writes.override_enabled)
	end
	if writes.hud_override_preset ~= nil then
		Config.set("hud_override_preset", writes.hud_override_preset)
		Config.set("hud_override_enabled", writes.hud_override_enabled)
	end
	if apply and not hud then
		if camera then Camera.sync_height_mode() else Config.set("picture_compare", false) end
		for _, field in lib.KEYS do
			if apply[field] ~= nil then Config.set(field, apply[field]) end
		end
	end
	return true, message, key
end

function Actions.legacy(scope, op, key, name, class)
	return execute(scope, op, key, { confirmed = true, name = name, class = class }, true)
end

function Actions.run(scope, op, key, opts)
	return execute(scope, op, key, opts or {}, false)
end

return Actions
