--!nonstrict
-- Vehicle body tracking for framing, burnout family and the debug label.
-- A player pick is remembered for the current class. With no remembered pick,
-- motorcycles come up on Rider far, electric scooters on Scooter, and
-- motorboats, speedboats and jet skis on Rider close. Cars keep the global look.
-- Entering another car never swaps Cinematic chase, Street chase
-- or any other chosen look unless that class already remembers one.
--
-- Pin this vehicle can correct a wrong body. It does not change the preset.
-- Old 2.0 camera_scenarios saves are left unused for the live camera.

local Presets = require("cinecam_presets")
local Vehicles = require("cinecam_vehicles")

local Scenarios = {}

local DEFAULT_ID = "vehicle.sedan"

Scenarios.VEHICLE = {}
for _, body in Vehicles.BODIES do
	table.insert(Scenarios.VEHICLE, Vehicles.category_id(body))
end

Scenarios.RESERVED = {
	"foot.explore",
	"foot.safezone",
	"foot.aim_pistol",
	"foot.aim_shotgun",
	"foot.aim_rifle",
	"fp.explore",
	"fp.aim",
}

Scenarios.LABELS = {}
for _, body in Vehicles.BODIES do
	Scenarios.LABELS[Vehicles.category_id(body)] = Vehicles.label(body)
end

local current: string? = nil
local pin: string? = nil

local function known(id: string?): boolean
	return type(id) == "string" and Scenarios.LABELS[id] ~= nil
end

function Scenarios.ids()
	local ids = {}
	for _, id in Scenarios.VEHICLE do
		table.insert(ids, id)
	end
	for _, id in Scenarios.RESERVED do
		table.insert(ids, id)
	end
	return ids
end

function Scenarios.vehicle_ids()
	return Scenarios.VEHICLE
end

function Scenarios.label(id: string?): string
	local I18n = require("cinecam_i18n")
	if id == nil then
		return I18n.t("body.sedan")
	end
	local body = string.match(id, "^vehicle%.(.+)$")
	if body ~= nil then
		local text = I18n.t("body." .. body)
		if text ~= "body." .. body then
			return text
		end
	end
	return Scenarios.LABELS[id] or id
end

function Scenarios.current(): string
	return current or DEFAULT_ID
end

function Scenarios.slot(_id: string?)
	return { preset = Presets.active_key() or Presets.default_key(), values = Presets.live_values() }
end

function Scenarios.snapshot()
	return {}
end

function Scenarios.load()
	current = nil
end

function Scenarios.adopt_legacy(_values: any, _preset: any)
end

function Scenarios.apply_map(_raw: any)
end

function Scenarios.capture_live()
end

function Scenarios.apply_live(id: string, _force: boolean?)
	if known(id) then
		current = id
	end
end

-- Called when the player enters a vehicle or the detected body changes.
-- Records the body only. The live camera and the active preset stay as they are.
function Scenarios.sync(id: string)
	if not known(id) or string.sub(id, 1, 8) ~= "vehicle." then
		id = DEFAULT_ID
	end
	current = id
end

function Scenarios.leave()
	current = nil
end

function Scenarios.modified(): boolean
	return Presets.modified()
end

function Scenarios.slot_preset_label(_id: string?): string
	return Presets.label()
end

function Scenarios.preset_label(): string
	return Presets.label()
end

function Scenarios.class_preset_label(id: string?): string
	local key = Presets.class_key(id or Scenarios.current())
	local p = Presets.find(key)
	if p == nil then
		return require("cinecam_i18n").t("preset.fallback")
	end
	return p.name
end

function Scenarios.cycle_preset(dir: number): string
	return Presets.cycle(dir)
end

function Scenarios.assign_preset(id: string, key: string): boolean
	return Presets.assign_class(id, key)
end

function Scenarios.use_preset_here(key: string?): boolean
	local use = key or Presets.active_key()
	if type(use) ~= "string" then
		return false
	end
	return Presets.apply(use)
end

function Scenarios.use_preset_all(key: string?): boolean
	return Scenarios.use_preset_here(key)
end

function Scenarios.save_current(): (boolean, string)
	return true, "Saved"
end

function Scenarios.restore_factory()
	pin = nil
end

function Scenarios.reset_current(): (boolean, string)
	local key = Presets.active_key()
	if type(key) == "string" then
		Presets.apply(key)
		return true, "Preset restored"
	end
	Presets.reset_to_default()
	return true, require("cinecam_i18n").t("toast.defaults")
end

function Scenarios.save_all()
end

function Scenarios.pin_current(id: string?)
	if known(id) then
		pin = id
	else
		pin = nil
	end
end

function Scenarios.pinned(): string?
	return pin
end

function Scenarios.cycle_pin(dir: number): string
	local ids = Scenarios.VEHICLE
	local now = pin or current or DEFAULT_ID
	local index = 1
	for i, id in ids do
		if id == now then
			index = i
			break
		end
	end
	local nxt = (index - 1 + dir) % #ids + 1
	pin = ids[nxt]
	current = pin
	return Scenarios.label(pin)
end

function Scenarios.clear_pin()
	pin = nil
end

function Scenarios.startup()
	Scenarios.load()
end

function Scenarios.flush()
end

return Scenarios
