--!nonstrict
-- Saved settings: a snapshot of every CineCam setting and the named preset library.
-- While "Load saved settings on start" is on, a fresh start comes up exactly as saved.
-- Hot reloads keep the live settings. The chosen preset stays global on cars.
--
-- Stored in vise.storage as saved_profile = { version, saved_at, preset, values }.

local Config = require("cinecam_config")
local Presets = require("cinecam_presets")
local PicturePresets = require("cinecam_picture_presets")
local HudPresets = require("cinecam_hud_presets")
local Scenarios = require("cinecam_scenarios")
local Features = require("cinecam_features")

local Profile = {}
local outcome, source = "idle", "live"
local function note(state, reason)
	outcome, source = state, reason
	Features.set("profile", state, reason, Config.get("profile_autoload"), true)
end

function Profile.observe()
	note(outcome, source)
end
local revision = 0
function Profile.revision()
	return revision
end

local STORAGE_KEY = "saved_profile"
local VERSION = 3 -- Explicit choices can equal historical defaults.

local function read()
	local ok, v = pcall(vise.storage.get, STORAGE_KEY)
	if ok and type(v) == "table" and type(v.values) == "table" then
		return v
	end
	return nil
end

local function stamp(): string?
	-- VISE does not provide the os library. Reading os.date throws before pcall can catch it.
	if type(os) ~= "table" or type(os.date) ~= "function" then
		return nil
	end
	local ok, text = pcall(os.date, "%b %d, %H:%M")
	return if ok and type(text) == "string" then text else nil
end

function Profile.exists(): boolean
	return read() ~= nil
end

function Profile.save(): (boolean, string)
	local ok, snap = pcall(function()
		return {
			version = VERSION,
			saved_at = stamp(),
			preset = Presets.persist_key(),
			class_presets = Presets.class_map(),
			builtin_overrides = Presets.builtin_overrides(),
			picture_preset = PicturePresets.active_key(),
			picture_presets = PicturePresets.user_presets(),
			picture_builtin_overrides = PicturePresets.builtin_overrides(),
			hud_preset = HudPresets.active_key(),
			hud_presets = HudPresets.user_presets(),
			hud_builtin_overrides = HudPresets.builtin_overrides(),
			hud_class_presets = HudPresets.class_map(),
			values = (function()
				local snap = Config.snapshot()
				if Presets.ride_auto() then
					for key, value in Presets.save_values() do
						snap[key] = value
					end
				end
				return snap
			end)(),
		}
	end)
	if not ok or type(snap) ~= "table" then
		note("failed", "snapshot")
		vise.log("cinecam: could not build the saved settings (" .. tostring(snap) .. ")")
		return false, require("cinecam_i18n").t("toast.save_fail")
	end
	local stored, result = pcall(vise.storage.set, STORAGE_KEY, snap)
	if not stored or result == false then
		note("failed", "save")
		return false, require("cinecam_i18n").t("toast.save_fail")
	end
	note("active", "saved")
	if not Config.get("profile_autoload") then
		return true, require("cinecam_i18n").t("toast.saved_manual")
	end
	return true, require("cinecam_i18n").t("toast.saved_auto")
end

-- Applies the saved snapshot now. Old 2.0 category looks are ignored. The saved
-- global preset and live look win.
function Profile.load(): (boolean, string)
	local snap = read()
	if snap == nil then
		note("blocked", "no_saved_profile")
		return false, require("cinecam_i18n").t("toast.no_saved")
	end
	local resolved = Config.resolve_snapshot(snap.values, snap.version == VERSION)
	-- Before Studio the profile could pin a seasonal default indefinitely.
	-- Keep the theme already migrated from the player's current preferences.
	if snap.version ~= VERSION then resolved.ui_theme = nil end
	if next(resolved) == nil then
		note("failed", "invalid_profile")
		return false, require("cinecam_i18n").t("toast.load_fail")
	end
	-- A saved Picture from before split tone must not inherit the current grade.
	if resolved.picture_enabled ~= nil then
		for _, key in { "picture_tint", "picture_shadows", "picture_highlights", "picture_hdr" } do
			if resolved[key] == nil then resolved[key] = 0 end
		end
	end
	-- Stage both libraries before replacing either live view. Missing fields in
	-- old snapshots keep the player's newer settings and assignments.
	local camera, picture, hud = Presets.profile_state(snap), PicturePresets.profile_state(snap), HudPresets.profile_state(snap)
	local changes = table.clone(resolved)
	changes.camera_preset, changes.camera_class_presets = camera.fallback, camera.classes
	changes.camera_builtin_overrides = camera.overrides
	changes.camera_live_preset = { key = camera.active, fallback = camera.fallback }
	changes.picture_preset, changes.picture_live_preset = picture.active, picture.active
	changes.picture_presets, changes.picture_builtin_overrides = picture.users, picture.overrides
	changes.hud_preset = hud.active
	changes.hud_presets, changes.hud_builtin_overrides, changes.hud_class_presets = hud.users, hud.overrides, hud.classes
	if not require("cinecam_preset_actions").write(changes) then
		note("failed", "restore")
		return false, require("cinecam_i18n").t("toast.load_fail")
	end
	revision += 1
	Presets.publish(camera)
	PicturePresets.publish(picture)
	HudPresets.publish(hud)
	Presets.sync_height_mode()
	Config.apply_snapshot(resolved, true)
	Presets.validate_forced()
	note("active", "loaded")
	return true, require("cinecam_i18n").t("toast.loaded")
end

function Profile.clear(): (boolean, string)
	if read() == nil then
		return false, require("cinecam_i18n").t("toast.no_delete_saved")
	end
	local ok, result = pcall(vise.storage.set, STORAGE_KEY, false)
	if not ok or result == false then
		note("failed", "clear")
		return false, require("cinecam_i18n").t("toast.save_fail")
	end
	note("idle", "cleared")
	return true, require("cinecam_i18n").t("toast.cleared")
end

-- A pinned profile takes priority over the last live settings.
function Profile.startup(): boolean
	Presets.load()
	PicturePresets.load()
	HudPresets.load()
	Scenarios.startup()
	if Config.get("profile_autoload") and read() ~= nil then
		local ok = Profile.load()
		if ok then
			note("active", "autoload")
			vise.log("cinecam: started with the saved settings")
			return true
		end
	end
	-- A Studio save pairs the autosaved sliders with their source even when
	-- a ride has borrowed a different camera. Older saves lack that marker.
	local ok, source = pcall(vise.storage.get, "camera_live_preset")
	if not ok or type(source) ~= "table" or source.key ~= Presets.active_key() or source.fallback ~= Presets.persist_key() then
		Presets.startup()
	end
	local pictureOK, picture = pcall(vise.storage.get, "picture_live_preset")
	if not pictureOK or picture ~= PicturePresets.active_key() then PicturePresets.startup() end
	return false
end

function Profile.status(): string
	local snap = read()
	if snap == nil then
		return require("cinecam_i18n").t("profile.none")
	end
	local I18n = require("cinecam_i18n")
	local when = if type(snap.saved_at) == "string" then I18n.t("profile.saved", snap.saved_at) else I18n.t("profile.saved_plain")
	return when .. (if Config.get("profile_autoload") then I18n.t("profile.autoload") else I18n.t("profile.manual"))
end

return Profile
