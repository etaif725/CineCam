--!nonstrict
-- Saved settings: a snapshot of every ViceCam setting and the named preset library.
-- While "Load saved settings on start" is on, a fresh start comes up exactly as saved.
-- Hot reloads keep the live settings. The chosen preset stays global on cars.
--
-- Stored in vise.storage as saved_profile = { version, saved_at, preset, values }.

local Config = require("vicecam_config")
local Presets = require("vicecam_presets")
local Scenarios = require("vicecam_scenarios")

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
		vise.log("vicecam: could not build the saved settings (" .. tostring(snap) .. ")")
		return false, "Could not save the settings"
	end
	local stored = pcall(vise.storage.set, STORAGE_KEY, snap)
	if not stored then
		return false, "Could not save the settings"
	end
	if not Config.get("profile_autoload") then
		return true, "Settings saved. Turn on Load on start to use them every time"
	end
	return true, "Settings saved. CineCam starts with them every time"
end

-- Applies the saved snapshot now. Old 2.0 category looks are ignored. The saved
-- global preset and live look win.
function Profile.load(): (boolean, string)
	local snap = read()
	if snap == nil then
		return false, "No saved settings yet"
	end
	local n = Config.apply_snapshot(snap.values)
	Presets.set_active(snap.preset)
	return n > 0, if n > 0 then "Saved settings loaded" else "The saved settings could not be read"
end

function Profile.clear(): (boolean, string)
	if read() == nil then
		return false, "No saved settings to delete"
	end
	pcall(vise.storage.set, STORAGE_KEY, false)
	return true, "Saved settings deleted"
end

-- A fresh start (call after Config.load): the saved settings when they should load, otherwise
-- the last loaded or saved camera preset over whatever was left unsaved.
function Profile.startup(): boolean
	Presets.load()
	Scenarios.startup()
	if Config.get("profile_autoload") and read() ~= nil then
		local ok = Profile.load()
		if ok then
			vise.log("vicecam: started with the saved settings")
			return true
		end
	end
	Presets.startup()
	return false
end

function Profile.status(): string
	local snap = read()
	if snap == nil then
		return "Nothing saved yet"
	end
	local when = if type(snap.saved_at) == "string" then "Saved " .. snap.saved_at else "Saved"
	return when .. (if Config.get("profile_autoload") then ", loads on start" else ", not loaded on start")
end

return Profile
