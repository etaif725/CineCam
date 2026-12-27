--!nonstrict
-- Saved settings: a snapshot of every CineCam setting and the named preset library.
-- While "Load saved settings on start" is on, a fresh start comes up exactly as saved.
-- Hot reloads keep the live settings. The chosen preset stays global on cars.
--
-- Stored in vise.storage as saved_profile = { version, saved_at, preset, values }.

local Config = require("cinecam_config")
local Presets = require("cinecam_presets")
local Scenarios = require("cinecam_scenarios")

local Profile = {}

local STORAGE_KEY = "saved_profile"
local VERSION = 2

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
		vise.log("cinecam: could not build the saved settings (" .. tostring(snap) .. ")")
		return false, require("cinecam_i18n").t("toast.save_fail")
	end
	local stored = pcall(vise.storage.set, STORAGE_KEY, snap)
	if not stored then
		return false, require("cinecam_i18n").t("toast.save_fail")
	end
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
		return false, require("cinecam_i18n").t("toast.no_saved")
	end
	local n = Config.apply_snapshot(snap.values)
	-- A newer class map in storage wins over an older snapshot that never stored one.
	if type(snap.class_presets) == "table" then
		Presets.load_class_map(snap.class_presets)
	end
	if type(snap.builtin_overrides) == "table" then
		Presets.load_builtin_overrides(snap.builtin_overrides)
	end
	Presets.set_active(snap.preset)
	return n > 0, if n > 0 then require("cinecam_i18n").t("toast.loaded") else require("cinecam_i18n").t("toast.load_fail")
end

function Profile.clear(): (boolean, string)
	if read() == nil then
		return false, require("cinecam_i18n").t("toast.no_delete_saved")
	end
	pcall(vise.storage.set, STORAGE_KEY, false)
	return true, require("cinecam_i18n").t("toast.cleared")
end

-- A fresh start (call after Config.load): the saved settings when they should load, otherwise
-- the last loaded or saved camera preset over whatever was left unsaved.
function Profile.startup(): boolean
	Presets.load()
	Scenarios.startup()
	if Config.get("profile_autoload") and read() ~= nil then
		local ok = Profile.load()
		if ok then
			vise.log("cinecam: started with the saved settings")
			return true
		end
	end
	Presets.startup()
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
