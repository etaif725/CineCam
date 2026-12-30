-- Exercise the menu contract independently of native Auto Drive support.
start_driving()
local ViseMenu = require("cinecam_vise_menu")
local I18n = require("cinecam_i18n")
local available, active, toggles = false, false, 0
local parking
__cache.cinecam_drive = {
	available = function() return available end,
	active = function() return active end,
	park = function(mode) parking = mode end,
	toggle = function(...)
		check(select("#", ...) == 0, "the drive action takes no arguments")
		active = not active
		toggles += 1
	end,
}

local function publish(supported)
	available = supported
	-- VISE registers page IDs once per VM. Give each capability case a fresh registry.
	__cache.menu_bridge = nil
	ViseMenu.init({})
	Menu.open("drive")
	tick(2)
end

local function published(text)
	return string.find(world.menu_json, text, 1, true) ~= nil
end

local seq = 0
local function dispatch(page, id, value)
	seq += 1
	world.menu_cmd = require("menu_bridge").encode_json({
		session = "drive", seq = seq, menu_id = "cinecam." .. page, item_id = id,
		type = if value == nil then "action" else "toggle", value = value,
	})
	tick(20)
end

publish(false)
check(not draws.strings["Auto Drive"] and not published("drive_toggle") and not published("drive_profile")
	and not published("drive_arrival"), "both menus hide drive controls on unsupported builds")
Menu.open("home")
local plain,home = Menu.view()
check(#home.rows == 7 and #plain.rows == 7 and home.rows[2].id == "override_enabled"
	and home.rows[3].id == "cam_enabled","unsupported Home keeps Override without a trip shortcut or gap")
dispatch("drive", "drive_toggle")
check(toggles == 0, "an unavailable VISE action cannot engage a trip")

publish(true)
local _, trip = Menu.view()
check(trip.tab == "drive" and trip.rows[1].id == "drive_toggle" and published("Auto Drive: Start drive")
	and published("Speed profile: Sloth"), "supported builds open Auto Drive directly in its own tab")
check(draws.strings["Start drive"] and draws.strings["Stop at destination"] and toggles == 0, "opening Auto Drive never starts it")
press(0x0D)
check(toggles == 1 and draws.strings["Stop drive"], "F2 starts one trip and shows Stop")
press(0x28)
press(0x25)
press(0x28)
press(0x0D)
check(Config.get("drive_profile") == "mad_max" and not Config.get("drive_arrival"), "F2 cycles profiles and selects early handover")
Presets.apply("b:cinematic")
Profile.save()
Profile.load()
tick(20)
check(toggles == 1 and published("Auto Drive: Stop drive") and published("Speed profile: Mad Max"),
	"VISE follows the live trip across camera changes and profile loads")
dispatch("drive", "drive_toggle")
check(toggles == 2 and draws.strings["Start drive"] and published("Auto Drive: Start drive"), "VISE stops the trip and F2 follows")
dispatch("drive", "drive_profile")
dispatch("drive", "drive_arrival", true)
check(Config.get("drive_profile") == "sloth" and Config.get("drive_arrival") and toggles == 2, "VISE changes preferences without engaging a trip")

for _, mode in { "scan", "reverse", "forward", "exit" } do
	press(0x28)
	press(0x0D)
	check(parking == mode and published(I18n.t("park." .. mode)), "F2 selects and VISE publishes parking action " .. mode)
	parking = nil
	dispatch("drive", "park_" .. mode)
	check(parking == mode and toggles == 2, "VISE dispatches the matching parking command: " .. mode)
end
for _ = 1, 4 do press(0x26) end

-- Capture the label before the HUD turns Cyrillic words into sprites.
local Hud = require("cinecam_hud")
local text, labels = Hud.text, {}
Hud.text = function(x,y,label,...)
	labels[label] = true
	return text(x,y,label,...)
end
for _, code in I18n.LANGS do
	Config.set("ui_lang", code)
	tick(19)
	table.clear(labels)
	tick()
	check(labels[I18n.t("row.drive_start")] and published(I18n.t("enum.sloth"))
		and Presets.label() == I18n.t("preset.cinematic"), code .. " translates the action, profile and Cinematic chase")
end
Hud.text = text
Config.set("ui_lang", "en")
Menu.open("effects")
press(0x0D)
press(0x28)
press(0x27)
press(0x28)
for _ = 1, 5 do press(0x25) end
check(not Config.get("crash_slowmo") and Config.format("crash_strength") == "70%" and Config.format("crash_seconds") == "1 s",
	"F2 adjusts the global crash switch, strength and lower time limit directly on Effects")
dispatch("effects", "crash_slowmo", true)
dispatch("effects", "crash_strength.down")
dispatch("effects", "crash_seconds.up")
check(Config.get("crash_slowmo") and Config.format("crash_strength") == "65%" and Config.get("crash_seconds") == 2,
	"VISE edits the same global crash settings")
press(0x28) -- Speed effects
press(0x0D)
press(0x28)
press(0x28)
press(0x0D)
press(0x08)
press(0x28) -- Drift
press(0x0D)
press(0x28)
press(0x28) -- Corner strength
press(0x27)
check(Config.get("brake_fov") and Config.format("corner_strength") == "70%", "F2 changes braking FOV and corner strength")
dispatch("effects", "brake_fov", false)
dispatch("effects", "corner_strength.down")
check(not Config.get("brake_fov") and Config.format("corner_strength") == "65%", "VISE edits the same effects")

local function pad(key)
	world.pads[key] = true
	tick()
	world.pads[key] = nil
	tick()
end
Config.set("cam_input","mkb")
for _,style in Config.schema("ui_layout").options do
	Config.set("ui_layout",style)
	local before = toggles
	Menu.open()
	tick(2)
	pad("DPAD_DOWN")
	local view,model = Menu.view()
	local override = view.rows[2]
	check(model.sel == 2 and override.id == "override_enabled" and model.rows[2].label == "Override preset"
		and override.y >= view.rows[1].y+view.rows[1].h-.01 and model.inspector == "camera",
		style.." Down reaches Override preset under Camera preset")
	local arrows = Config.get("arrows_enabled")
	pad("A")
	check(Presets.override_key() ~= nil and select(2,Menu.view()).rows[2].on,style.." A enables the global override")
	pad("A")
	check(not Config.get("override_enabled") and Config.get("arrows_enabled") == arrows and toggles == before,
		style.." switching the override back off leaves navigation alone")
	pad("DPAD_DOWN")
	local v,m = Menu.view()
	local b = v.rows[3]
	assert(b.id == "drive_toggle" and m.sel == b.index and v.hit(b.x+b.w/2,b.y+b.h/2) == b)
	check(m.inspector == "drive" and #v.slots == 0 and m.rows[m.sel].value == "Start drive"
		and not active and toggles == before,style.." Home focuses Auto Drive in two steps")
	press(0x4D)
	assert(select(2,Menu.view()).page == "home" and toggles == before)
	pad("A")
	local _,running = Menu.view()
	check(active and toggles == before+1 and running.rows[3].value == "Stop drive",style.." A starts exactly once")
	world.cursor_x,world.cursor_y = (b.x+b.w/2)/1920,(b.y+b.h/2)/1080
	tick(2)
	press(0x01)
	check(not active and toggles == before+2,style.." pointer stops the trip at the same position")
	press(0x27)
	local _, after = Menu.view()
	check(after.rows[after.sel].id == (if style == "contact_sheet" then "cam_fov" else "drive_toggle")
		and toggles == before+2,style.." Right moves only to an adjacent column and never engages Drive")
	Menu.open("drive")
	local driveView = Menu.view()
	assert(driveView.parkTitle and #driveView.rows == 7)
	for i=1,7 do
		local view,model = Menu.view()
		local control = view.rows[i]
		assert(model.sel == i and view.hit(control.x+control.pad,control.y+control.h/2).id == control.id)
		assert(model.inspector == (if i <= 3 then "drive" else "parking"))
		press(0x28)
	end
	check(toggles == before+2,style.." browsing both driving groups changes no trip")
end
