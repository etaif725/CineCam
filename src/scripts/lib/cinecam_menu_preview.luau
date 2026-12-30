--!nonstrict
-- A single, render-only override. Class resolution, autosave and startup profiles
-- always read committed values. Cancelling never writes a saved snapshot back.
local Config = require("cinecam_config")
local Presets = require("cinecam_presets")
local PicturePresets = require("cinecam_picture_presets")
local Picture = require("cinecam_picture")
local Profile = require("cinecam_profile")
local I18n = require("cinecam_i18n")
local Features = require("cinecam_features")

local Preview = {}
local vehicle, class, ped
local blocked, reason = true, "toast.vehicle"
local session
Features.set("preview", "idle", "ready", false, true)

function Preview.context()
	return {
		vehicle = vehicle,
		class = class,
		available = reason == nil,
		-- F3 hands the view back to the game. An explicit Auto-mode Apply
		-- may resume it, but browsing and temporary previews must not.
		canApply = reason == nil or (not blocked and reason == "studio.handoff"
			and Config.get("cam_enabled") and Config.get("cam_mode") == "auto"),
		reason = if reason then I18n.t(reason) else "",
		picture = not blocked and not Config.get("cam_framing_only") and Picture.available(),
	}
end

function Preview.stop()
	if session then Features.set("preview", "idle", "ended", false, true) end
	session = nil
end

function Preview.active(): boolean
	return session ~= nil
end

local function profile_revision()
	return if Profile.revision then Profile.revision() else 0
end

local function record(library, key)
	if key == nil then return nil end
	if library.find then return library.find(key) end
	for _, item in library.list() do
		if item.key == key then return item end
	end
	return nil
end

-- A draft can differ from the record it came from. Watch the record and
-- committed live values independently, including in-place edits from VISE.
local function snapshot(item)
	if not item then return nil end
	return { key = item.key, name = item.name, values = table.clone(item.values) }
end

local function unchanged(library, saved)
	if not saved then return true end
	local now = record(library, saved.key)
	if not now or now.name ~= saved.name then return false end
	for _, field in library.KEYS do
		if now.values[field] ~= saved.values[field] then return false end
	end
	return true
end

function Preview.start(scope: string, key: string?, values): boolean
	-- Replace the current preview only after the next one validates. A
	-- disabled camera must not kick the user out of a Picture preview.
	local camera = scope == "camera"
	if blocked or (camera and reason ~= nil) then
		Features.set("preview", "blocked", reason or "scene", scope, true)
		return false
	end
	if not camera and (Config.get("cam_framing_only") or scope ~= "picture" and scope ~= "compare" or not Picture.available()) then
		local framing = Config.get("cam_framing_only")
		Features.set("preview", "blocked", if framing then "framing_only" else "picture_unavailable", scope, framing)
		return false
	end
	local library = if camera then Presets else PicturePresets
	local item = record(library, key)
	local cfg = {}
	if scope ~= "compare" then
		if not item or type(values) ~= "table" then return false end
		for _, field in library.KEYS do
			local value = values[field]
			if value == nil then value = item.values[field] end
			if value ~= nil then
				cfg[field] = Config.validate(field, value)
				if cfg[field] == nil then return false end
			end
		end
		-- Config.validate accepts both storage bands. Never switch the live
		-- height schema to validate a different shot.
		if camera then
			local ft = 3.28084
			cfg.cam_height = if key == "b:chopper_chase"
				then math.clamp(cfg.cam_height, 85 / ft, 115 / ft)
				else math.min(cfg.cam_height, 30 / ft)
		end
	end
	if not camera then cfg.picture_compare = scope == "compare" end
	local live = {}
	for _, field in library.KEYS do live[field] = Config.get(field) end
	local active = library.active_key()
	session = {
		camera = camera, key = key, library = library,
		cfg = table.freeze(setmetatable(cfg, { __index = Config.values })),
		live = live, active = active, candidate = snapshot(item),
		source = if active ~= key then snapshot(record(library, active)) else nil,
		vehicle = vehicle, class = class, ped = ped, revision = profile_revision(),
		forced = Config.get("override_enabled"), forceKey = Config.get("override_preset"),
		mapping = Presets.class_key(class), fallback = Presets.persist_key(),
		compare = Config.get("picture_compare"), framing = Config.get("cam_framing_only"),
	}
	Features.set("preview", "active", scope, Features.preset(key), true)
	return true
end

local function valid(s)
	if blocked or (s.camera and reason) or s.vehicle ~= vehicle or s.class ~= class or s.ped ~= ped
		or s.revision ~= profile_revision() or s.active ~= s.library.active_key()
		or s.forced ~= Config.get("override_enabled") or s.forceKey ~= Config.get("override_preset")
		or s.mapping ~= Presets.class_key(class) or s.fallback ~= Presets.persist_key()
		or s.framing ~= Config.get("cam_framing_only")
		or (not s.camera and (s.compare ~= Config.get("picture_compare") or not Picture.available())) then
		return false
	end
	for field, value in s.live do
		if Config.get(field) ~= value then return false end
	end
	return unchanged(s.library, s.candidate) and unchanged(s.library, s.source)
end

-- Called before menu input and again after handoffs and class resolution.
-- Render callbacks never own input or make persistent changes.
function Preview.update(ctx, category, cameraReason, interrupted: boolean, menuOpen: boolean)
	vehicle, class, ped = ctx.veh, category, ctx.ped
	blocked = interrupted
	reason = if blocked then "toast.scene" elseif not vehicle then "toast.vehicle" else cameraReason
	if session and (not menuOpen or not valid(session)) then Preview.stop() end
end

function Preview.camera()
	if session and session.camera then return session.cfg, session.key end
	return Config.values, Presets.active_key()
end

function Preview.picture(menuOpen: boolean)
	if session and not session.camera then
		if menuOpen and valid(session) then return session.cfg end
		Preview.stop()
	end
	return Config.values
end

return Preview
