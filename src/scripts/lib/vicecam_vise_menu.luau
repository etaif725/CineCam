--!nonstrict
-- ViceCam pages inside VISE Menu (F4 / Insert > Extensions & Custom Menus), built on VISE's
-- own scripts/lib/menu_bridge.luau. The bridge offers toggles and actions with live labels,
-- so numbers are "-" / "+" action pairs whose labels show the current value. Key rebinding
-- needs a key capture, so that action opens the ViceCam overlay on its Hotkeys page.
--
-- Labels are refreshed from Config every tick (set_label / set_toggle only mark the bridge
-- dirty when something changed) and published at most 4 times a second.

local Config = require("vicecam_config")
local Menu = require("vicecam_menu")
local Presets = require("vicecam_presets")
local Profile = require("vicecam_profile")
local Scenarios = require("vicecam_scenarios")

local ViseMenu = {}

local SYNC_INTERVAL = 0.25

local bridge: any = nil
local status = "not loaded"
local rows: { any } = {} -- { page, id, kind = "toggle" | "label", key?, text = () -> string }
local sync_accum = 0.0
local hooks: { [string]: () -> () } = {}

local function flight_look_locked(): boolean
	local key = Presets.active_key()
	return key == "b:fly_drone" or key == "b:fly_drone_dyn" or key == "b:chopper_chase"
end

local function add_toggle(page, id: string, label: string, desc: string, key: string)
	page:add_toggle(id, label, desc, Config.get(key) == true, function(on: boolean)
		if key == "cam_look" and flight_look_locked() then
			return
		end
		Config.set(key, on)
	end)
	table.insert(rows, { page = page, id = id, kind = "toggle", key = key })
end

local function add_action(page, id: string, desc: string, text: () -> string, run: () -> ())
	page:add_action(id, text(), desc, run)
	table.insert(rows, { page = page, id = id, kind = "label", text = text })
end

local function add_number(page, key: string, label: string, desc: string)
	add_action(page, key .. ".down", desc, function()
		return string.format("%s: %s   ( - )", label, Config.format(key))
	end, function()
		Config.step(key, -1)
	end)
	add_action(page, key .. ".up", desc, function()
		return string.format("%s: %s   ( + )", label, Config.format(key))
	end, function()
		Config.step(key, 1)
	end)
end

local function add_color(page, key: string, label: string)
	add_action(page, key .. ".next", "Cycle through the preset colors. Custom RGB lives in the CineCam overlay.", function()
		return string.format("%s: %s   ( > )", label, Menu.color_name(key))
	end, function()
		Menu.cycle_color(key, 1)
	end)
end

local function build(MenuBridge)
	bridge = MenuBridge.new()

	local camera = bridge:add_menu("vicecam.camera", "CineCam: Camera", "Fully tunable driving camera. Cinematic chase look by default.")
	add_action(camera, "view", "Switch CineCam on or off for this ride (in a vehicle).", function()
		return "Toggle CineCam now"
	end, function()
		if hooks.toggle_view then
			hooks.toggle_view()
		end
	end)
	add_toggle(camera, "cam_enabled", "CineCam", "Turns the CineCam driving camera on or off.", "cam_enabled")
	add_toggle(camera, "garage_off", "Off in garages and shops", "On: CineCam stands down completely in garages, mod shops and car shops.", "garage_off")
	add_toggle(camera, "mission_off", "Off during missions", "On: CineCam stays off for every story mission. Firefights and passenger seats in a mission always stay vanilla.", "mission_off")
	add_action(camera, "override.toggle", "On: the forced preset loads on every vehicle class. Home or the pad Share button switches it.", function()
		return "Override preset: " .. (if Config.get("override_enabled") then "On" else "Off") .. "   ( > )"
	end, function()
		local _, message = Presets.toggle_override()
		Menu.toast(message)
	end)
	add_action(camera, "override.next", "Pick the preset the override loads.", function()
		return "Forced preset: " .. Presets.override_label() .. "   ( > )"
	end, function()
		Presets.cycle_override(1)
	end)
	add_action(camera, "preset.next", "Switch the named preset. Cars keep that look. Motorcycles come up on Rider far. Electric scooters come up on Scooter. Motorboats, speedboats and jet skis come up on Rider close. Each body frames that same shot.", function()
		return "Preset: " .. Presets.label() .. "   ( > )"
	end, function()
		Presets.cycle(1)
	end)
	add_action(camera, "preset.save_user", "Save the current camera, effects, combat and setup rows as a user preset.", function()
		return if Presets.can_overwrite() then "Save preset (" .. (Presets.active_name() or "preset") .. ")" else "Save preset"
	end, function()
		Menu.begin_preset_save(false)
	end)
	add_action(camera, "preset.reset", "Restore the current named preset.", function()
		return "Reset to preset"
	end, function()
		local key = Presets.active_key()
		if type(key) == "string" then
			Presets.apply(key)
			Menu.toast("Preset restored")
		else
			Presets.reset_to_default()
			Menu.toast("Cinematic chase restored")
		end
	end)
	add_action(camera, "preset.new", "Save the current camera, effects, combat and setup rows as a new user preset (up to 10).", function()
		return "Save as new preset"
	end, function()
		Menu.begin_preset_save(true)
	end)
	add_action(camera, "preset.save", "Overwrite the current custom preset with the current camera settings.", function()
		return if Presets.can_overwrite() then "Save to " .. (Presets.active_name() or "preset") else "Save to preset (custom only)"
	end, function()
		local _, message = Presets.save_active()
		Menu.toast(message)
	end)
	add_action(camera, "preset.delete", "Delete the current custom preset. The camera keeps its current settings.", function()
		return if Presets.can_overwrite() then "Delete " .. (Presets.active_name() or "preset") else "Delete preset (custom only)"
	end, function()
		local _, message = Presets.delete_active()
		Menu.toast(message)
	end)
	add_action(camera, "mode", "Hotkey: the camera key switches the view. Auto: on when you get in a vehicle.", function()
		return "Mode: " .. (if Config.get("cam_mode") == "auto" then "Auto" else "Hotkey") .. "   ( > )"
	end, function()
		Config.set("cam_mode", if Config.get("cam_mode") == "auto" then "hotkey" else "auto")
	end)
	add_number(camera, "cam_distance", "Distance", "How far behind the car the camera floats. Rider and scooter looks can sit closer than 10 ft.")
	add_number(camera, "cam_height", "Height", "How high above the car the camera floats. Rider looks can sit down at the bars. Chopper chase stays between 85 ft and 115 ft.")
	add_number(camera, "cam_side", "Side", "Shifts the camera left or right of the ride. Use it for a handlebar or cockpit angle.")
	add_number(camera, "cam_pitch", "Pitch", "How steeply the camera looks down. Positive pitch looks up from a low shot.")
	add_number(camera, "cam_fov", "Field of view", "Camera field of view.")
	add_toggle(camera, "drone_autozoom", "Drone auto-zoom", "Flying drone and Flying drone (dynamic) zoom with the road and the car speed. Off holds the preset lens.", "drone_autozoom")
	add_number(camera, "drone_fov_min", "Drone zoom in", "Tightest lens the drone may use. Lower FOV is more zoomed in.")
	add_number(camera, "drone_fov_max", "Drone zoom out", "Widest lens the drone may use. Higher FOV is more zoomed out.")
	add_number(camera, "cam_smoothing", "Smoothing", "How quickly the camera swings with the car.")
	add_toggle(camera, "cam_reverse_flip", "Reverse flip", "Swing the camera to the front while reversing. Look around and the reverse shot waits. Gas brings chase back.", "cam_reverse_flip")
	add_toggle(camera, "cam_look", "Look around", "Controller looks with the right stick. MKB holds right click and moves the mouse. Auto-center decides when the shot returns behind the car. Flying drone, Flying drone (dynamic) and Chopper chase keep this off.", "cam_look")
	add_action(camera, "cam_autocenter", "Match Keyboard vehicle controls. Console is vanilla. Off keeps the look. 1.5 s waits 1.5 seconds after you let go. MKB sets this to Off.", function()
		local names = { console = "Console", off = "Off", ["1.5"] = "1.5 s" }
		return "Auto-center: " .. (names[Config.get("cam_autocenter")] or "Console") .. "   ( > )"
	end, function()
		local options = Config.schema("cam_autocenter").options
		local i = table.find(options, Config.get("cam_autocenter")) or 1
		Config.set("cam_autocenter", options[i % #options + 1])
	end)
	local function add_family_zoom(key: string, label: string, desc: string)
		add_action(camera, key, desc, function()
			local names = { close = "Close", mid = "Mid", far = "Far" }
			return label .. ": " .. (names[Config.get(key)] or "Close") .. "   ( > )"
		end, function()
			local options = Config.schema(key).options
			local i = table.find(options, Config.get(key)) or 1
			Config.set(key, options[i % #options + 1])
		end)
	end
	add_family_zoom("burnout_zoom_close", "Close family zoom", "Burnout and 360 shot for cars and motorcycles. Default Close.")
	add_family_zoom("burnout_zoom_mid", "Mid family zoom", "Burnout and 360 shot for SUVs, vans and pickups. Default Mid.")
	add_family_zoom("burnout_zoom_far", "Far family zoom", "Burnout and 360 shot for trucks and buses. Default Far.")
	add_action(camera, "burnout_reset", "Put each family back on its own shot.", function()
		return "Reset burnout zooms"
	end, function()
		Config.reset("burnout_zoom_close")
		Config.reset("burnout_zoom_mid")
		Config.reset("burnout_zoom_far")
		Menu.toast("Burnout zooms reset")
	end)
	add_toggle(camera, "cam_collision", "Camera collision", "Keep the camera out of walls, hulls and low ceilings, with your car in the shot.", "cam_collision")
	add_toggle(camera, "drunk_enabled", "Drunk cam", "A woozy GTA IV style sway for cars and bikes.", "drunk_enabled")
	add_number(camera, "drunk_intensity", "Drunk intensity", "How far the camera sways and tilts.")
	add_number(camera, "drunk_speed", "Drunk sway speed", "How fast the sway drifts.")

	local effects = bridge:add_menu("vicecam.effects", "CineCam: Effects", "Speed, nitro and drift effects.")
	add_number(effects, "fx_strength", "Effects strength", "How strong every speed and nitro effect is. Saved with camera presets.")
	add_number(effects, "speed_fov", "Speed FOV", "How much wider the lens gets at high speed.")
	add_toggle(effects, "speed_rumble", "Speed rumble", "A light, fast rumble at high speed.", "speed_rumble")
	add_toggle(effects, "nos_enabled", "Nitro effects", "The nitro effects below kick in while nitro fires.", "nos_enabled")
	add_number(effects, "nos_fov", "FOV punch", "The most nitro widens the lens, on any preset.")
	add_toggle(effects, "nos_kick", "Camera kick", "The camera drops back and down as the car pulls away.", "nos_kick")
	add_toggle(effects, "nos_rumble", "Nitro rumble", "A strong, fast shake while boosting.", "nos_rumble")
	add_toggle(effects, "nos_streaks", "Edge streaks", "White speed lines racing past the edges of the screen.", "nos_streaks")
	add_toggle(effects, "nos_wind", "3D wind streaks", "Faint white streaks of wind in the world, rushing past the car.", "nos_wind")
	add_toggle(effects, "drift_enabled", "Drift cam", "While you slide, the camera follows where the car travels.", "drift_enabled")
	add_number(effects, "drift_freedom", "Drift freedom", "How much of the slide the camera lets show. Saved with camera presets.")

	local arrows = bridge:add_menu("vicecam.arrows", "CineCam: Arrows", "Neon turn chevrons and the road band on your GPS route.")
	add_toggle(arrows, "arrows_enabled", "Turn arrows", "Neon chevrons over the lane at the next turn.", "arrows_enabled")
	add_toggle(arrows, "road_enabled", "Road line", "Chevrons follow your GPS route and turn red near the destination.", "road_enabled")
	add_color(arrows, "mission_color", "Mission color")
	add_color(arrows, "waypoint_color", "Waypoint color")
	add_number(arrows, "arrow_opacity", "Brightness", "How bright the chevrons glow.")
	add_number(arrows, "road_opacity", "Road opacity", "How solid the road band is.")
	add_number(arrows, "show_distance", "Appear within", "Arrows start to appear when the turn is this close.")
	add_number(arrows, "fade_distance", "Fade length", "How gradually the arrows fade out on approach.")
	add_number(arrows, "hide_distance", "Hide closer than", "Arrows stay full until close, then ease out and are gone at this distance, before you start turning.")
	add_number(arrows, "arrow_count", "Arrows", "How many arrows in the row, two chevrons each.")
	add_number(arrows, "glow", "Glow", "Strength of the neon light running along the chevrons.")
	add_action(arrows, "units", "Units used for every CineCam distance.", function()
		return "Units: " .. (if Config.get("units") == "metric" then "Metric (m)" else "Imperial (ft)") .. "   ( > )"
	end, function()
		Config.set("units", if Config.get("units") == "metric" then "imperial" else "metric")
	end)
	add_action(arrows, "ui_theme", "Christmas is the 2.0 default. New Year 2027 is the gold night theme. CineCam is the regular brand theme.", function()
		local names = { xmas = "Christmas", newyear = "New Year 2027", vicecam = "CineCam" }
		return "Overlay theme: " .. (names[Config.get("ui_theme")] or "Christmas") .. "   ( > )"
	end, function()
		local order = { "xmas", "newyear", "vicecam" }
		local i = table.find(order, Config.get("ui_theme")) or 1
		Config.set("ui_theme", order[i % #order + 1])
	end)

	local input = bridge:add_menu("vicecam.input", "CineCam: Input", "Controller or mouse and keyboard.")
	add_action(input, "cam_input", "Controller looks with the right stick. MKB holds right click and moves the mouse. Left click is the controller right trigger. MKB sets Auto-center to Off.", function()
		return "Input mode: " .. (if Config.get("cam_input") == "mkb" then "MKB" else "Controller") .. "   ( > )"
	end, function()
		Config.set("cam_input", if Config.get("cam_input") == "mkb" then "controller" else "mkb")
	end)

	local more = bridge:add_menu("vicecam.combat", "CineCam: Combat & Keys", "Drive-by handoff and hotkeys.")
	add_toggle(more, "combat_handoff", "Hand off camera on aim", "Glide to the game's drive-by camera while aiming.", "combat_handoff")
	add_toggle(more, "combat_hide_arrows", "Hide arrows in combat", "Fade the arrows out while aiming or shooting.", "combat_hide_arrows")
	add_toggle(more, "aim_key_enabled", "Aim intent key", "Start the handoff the moment the aim key is pressed.", "aim_key_enabled")
	add_number(more, "blend_seconds", "Blend duration", "How long the camera glide takes.")
	add_number(more, "return_delay", "Return delay", "Quiet time before CineCam comes back.")
	add_action(more, "rebind", "Opens the CineCam overlay on its Hotkeys page, where keys can be captured.", function()
		return string.format(
			"Rebind keys (menu %s, camera %s, aim %s, override %s / %s)",
			Config.bind_label(Config.get("menu_key")),
			Config.bind_label(Config.get("cam_key")),
			Config.bind_label(Config.get("aim_key")),
			Config.bind_label(Config.get("override_key")),
			Config.bind_label(Config.get("override_pad"))
		)
	end, function()
		if hooks.open_overlay then
			hooks.open_overlay()
		end
	end)
	add_action(more, "reset_all", "Restore every CineCam setting to the Cinematic chase defaults.", function()
		return "Reset all to Cinematic chase defaults"
	end, function()
		Config.reset_all()
		Presets.reset_to_default()
		Scenarios.clear_pin()
		Menu.toast("Cinematic chase defaults restored")
	end)

	local saved = bridge:add_menu("vicecam.saved", "CineCam: Saved settings", "Save your setup and load it every time CineCam starts.")
	add_action(saved, "profile.save", "Save every CineCam setting, the live look, the active preset, family zooms, Auto-center and the overlay theme.", function()
		return "Save settings   (" .. Profile.status() .. ")"
	end, function()
		local _, message = Profile.save()
		Menu.toast(message)
	end)
	add_toggle(saved, "profile_autoload", "Load saved settings on start", "On: every game start or mod restart loads your saved settings. Off: CineCam starts where you left off.", "profile_autoload")
	add_action(saved, "profile.load", "Go back to your saved settings, dropping any changes since.", function()
		return "Load saved settings now"
	end, function()
		local _, message = Profile.load()
		Menu.toast(message)
	end)
	add_action(saved, "profile.clear", "Forget the saved settings. CineCam starts where you left off.", function()
		return "Delete saved settings"
	end, function()
		local _, message = Profile.clear()
		Menu.toast(message)
	end)

	local about = bridge:add_menu("vicecam.about", "CineCam: About", "Credits, version and the CineCam disclaimer.")
	add_action(about, "about.mod", "Driving camera for GTA VI.", function()
		return "CineCam  " .. Menu.version()
	end, function() end)
	add_action(about, "about.author", "CineCam is made by HungryBamba.", function()
		return "Made by HungryBamba (@etaif725 on GitHub)"
	end, function() end)
	add_action(about, "about.vodka", "CineCam runs inside VODKA.", function()
		return "Thanks: VODKA by skuza and contributors"
	end, function() end)
	add_action(about, "about.vise", "CineCam runs on VISE.", function()
		return "Thanks: VISE by letilav0 and contributors"
	end, function() end)
	add_action(about, "about.disclaimer", "ViceCam was created by PEVsufferer. CineCam is a separate mod.", function()
		return "ViceCam was created by PEVsufferer"
	end, function() end)
	add_action(about, "about.fan", "Fan-made for single-player. Not affiliated with Rockstar Games, Take-Two Interactive, or any vehicle manufacturer.", function()
		return "Fan-made, not affiliated with Rockstar"
	end, function() end)

	bridge:sync(true)
end

-- hooks.toggle_view(), hooks.open_overlay()
function ViseMenu.init(h)
	hooks = h or {}
	local ok, MenuBridge = pcall(require, "menu_bridge")
	if not ok or type(MenuBridge) ~= "table" then
		status = "menu_bridge.luau not found (update VISE)"
		return
	end
	if vise.menu == nil or vise.menu.sync == nil then
		status = "this VISE build has no menu bridge"
		return
	end
	local built, err = pcall(build, MenuBridge)
	if not built then
		bridge = nil
		status = "failed: " .. tostring(err)
		vise.log("vicecam: VISE Menu pages not added: " .. tostring(err))
		return
	end
	status = "Extensions & Custom Menus"
end

function ViseMenu.tick(dt: number)
	if bridge == nil then
		return
	end
	bridge:poll()
	for _, row in rows do
		if row.kind == "toggle" then
			local on = Config.get(row.key) == true
			if row.key == "cam_look" and flight_look_locked() then
				on = false
			end
			row.page:set_toggle(row.id, on)
		else
			row.page:set_label(row.id, row.text())
		end
	end
	sync_accum += dt
	if bridge:is_dirty() and sync_accum >= SYNC_INTERVAL then
		sync_accum = 0
		if not bridge:sync(false) then
			status = "publish refused (menu too large?)"
		end
	end
end

function ViseMenu.status(): string
	return status
end

return ViseMenu
