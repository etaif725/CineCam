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

local ViseMenu = {}

local SYNC_INTERVAL = 0.25

local bridge: any = nil
local status = "not loaded"
local rows: { any } = {} -- { page, id, kind = "toggle" | "label", key?, text = () -> string }
local sync_accum = 0.0
local hooks: { [string]: () -> () } = {}

local function add_toggle(page, id: string, label: string, desc: string, key: string)
	page:add_toggle(id, label, desc, Config.get(key) == true, function(on: boolean)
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
	add_action(page, key .. ".next", "Cycle through the preset colors. Custom RGB lives in the ViceCam overlay.", function()
		return string.format("%s: %s   ( > )", label, Menu.color_name(key))
	end, function()
		Menu.cycle_color(key, 1)
	end)
end

local function build(MenuBridge)
	bridge = MenuBridge.new()

	local camera = bridge:add_menu("vicecam.camera", "ViceCam: Camera", "Fully tunable driving camera. Cinematic chase look by default.")
	add_action(camera, "view", "Switch ViceCam on or off for this ride (in a vehicle).", function()
		return "Toggle ViceCam now"
	end, function()
		if hooks.toggle_view then
			hooks.toggle_view()
		end
	end)
	add_toggle(camera, "cam_enabled", "ViceCam", "Turns the ViceCam driving camera on or off.", "cam_enabled")
	add_toggle(camera, "shop_vicecam", "ViceCam in mod shops", "Off: car shops and mod shops keep the game camera. On: ViceCam stays on while you customize.", "shop_vicecam")
	add_action(camera, "preset.next", "Switch to the next camera preset. The preset you load or save is the one ViceCam starts with.", function()
		return "Preset: " .. Presets.label() .. "   ( > )"
	end, function()
		Presets.cycle(1)
	end)
	add_action(camera, "preset.new", "Save the current camera settings as a new custom preset (up to 10).", function()
		return "Save as new preset"
	end, function()
		local _, message = Presets.save_new()
		Menu.toast(message)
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
	add_number(camera, "cam_distance", "Distance", "How far behind the car the camera floats.")
	add_number(camera, "cam_height", "Height", "How high above the car the camera floats.")
	add_number(camera, "cam_pitch", "Pitch", "How steeply the camera looks down.")
	add_number(camera, "cam_fov", "Field of view", "Camera field of view.")
	add_number(camera, "cam_smoothing", "Smoothing", "How quickly the camera swings with the car.")
	add_toggle(camera, "cam_reverse_flip", "Reverse flip", "Swing the camera to the front while reversing. Look around and the reverse shot waits. Gas brings chase back.", "cam_reverse_flip")
	add_toggle(camera, "cam_look", "Look around", "Mouse or right stick swings the camera around the car. Auto-center decides when the shot returns behind the car.", "cam_look")
	add_action(camera, "cam_autocenter", "Match Keyboard vehicle controls. Console is vanilla. Off keeps the look. 1.5 s waits 1.5 seconds after you let go.", function()
		local names = { console = "Console", off = "Off", ["1.5"] = "1.5 s" }
		return "Auto-center: " .. (names[Config.get("cam_autocenter")] or "Console") .. "   ( > )"
	end, function()
		local options = Config.schema("cam_autocenter").options
		local i = table.find(options, Config.get("cam_autocenter")) or 1
		Config.set("cam_autocenter", options[i % #options + 1])
	end)
	add_action(camera, "burnout_zoom", "Auto picks a burnout zoom for the vehicle. Close, Mid and Far force one.", function()
		local names = { auto = "Auto", close = "Close", mid = "Mid", far = "Far" }
		return "Burnout zoom: " .. (names[Config.get("burnout_zoom")] or "Auto") .. "   ( > )"
	end, function()
		local options = Config.schema("burnout_zoom").options
		local i = table.find(options, Config.get("burnout_zoom")) or 1
		Config.set("burnout_zoom", options[i % #options + 1])
	end)
	add_toggle(camera, "cam_collision", "Camera collision", "Keep the camera out of walls, hulls and low ceilings, with your car in the shot.", "cam_collision")
	add_toggle(camera, "drunk_enabled", "Drunk cam", "A woozy GTA IV style sway for cars and bikes.", "drunk_enabled")
	add_number(camera, "drunk_intensity", "Drunk intensity", "How far the camera sways and tilts.")
	add_number(camera, "drunk_speed", "Drunk sway speed", "How fast the sway drifts.")

	local effects = bridge:add_menu("vicecam.effects", "ViceCam: Effects", "Speed, nitro and drift effects.")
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

	local arrows = bridge:add_menu("vicecam.arrows", "ViceCam: Arrows", "Neon turn chevrons and the road band on your GPS route.")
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
	add_action(arrows, "units", "Units used for every ViceCam distance.", function()
		return "Units: " .. (if Config.get("units") == "metric" then "Metric (m)" else "Imperial (ft)") .. "   ( > )"
	end, function()
		Config.set("units", if Config.get("units") == "metric" then "imperial" else "metric")
	end)

	local more = bridge:add_menu("vicecam.combat", "ViceCam: Combat & Keys", "Drive-by handoff and hotkeys.")
	add_toggle(more, "combat_handoff", "Hand off camera on aim", "Glide to the game's drive-by camera while aiming.", "combat_handoff")
	add_toggle(more, "combat_hide_arrows", "Hide arrows in combat", "Fade the arrows out while aiming or shooting.", "combat_hide_arrows")
	add_toggle(more, "aim_key_enabled", "Aim intent key", "Start the handoff the moment the aim key is pressed.", "aim_key_enabled")
	add_number(more, "blend_seconds", "Blend duration", "How long the camera glide takes.")
	add_number(more, "return_delay", "Return delay", "Quiet time before ViceCam comes back.")
	add_action(more, "rebind", "Opens the ViceCam overlay on its Hotkeys page, where keys can be captured.", function()
		return string.format(
			"Rebind keys (menu %s, camera %s, aim %s, shop preview %s)",
			Config.bind_label(Config.get("menu_key")),
			Config.bind_label(Config.get("cam_key")),
			Config.bind_label(Config.get("aim_key")),
			Config.bind_label(Config.get("shop_preview_key"))
		)
	end, function()
		if hooks.open_overlay then
			hooks.open_overlay()
		end
	end)
	add_action(more, "reset_all", "Restore every ViceCam setting to the Cinematic chase defaults.", function()
		return "Reset all to Cinematic chase defaults"
	end, function()
		Config.reset_all()
		Presets.reset_to_default()
		Menu.toast("Cinematic chase defaults restored")
	end)

	local saved = bridge:add_menu("vicecam.saved", "ViceCam: Saved settings", "Save your setup and load it every time ViceCam starts.")
	add_action(saved, "profile.save", "Save every ViceCam setting and the current preset. ViceCam starts with them every time.", function()
		return "Save settings   (" .. Profile.status() .. ")"
	end, function()
		local _, message = Profile.save()
		Menu.toast(message)
	end)
	add_toggle(saved, "profile_autoload", "Load saved settings on start", "On: every game start or mod restart loads your saved settings. Off: ViceCam starts where you left off.", "profile_autoload")
	add_action(saved, "profile.load", "Go back to your saved settings, dropping any changes since.", function()
		return "Load saved settings now"
	end, function()
		local _, message = Profile.load()
		Menu.toast(message)
	end)
	add_action(saved, "profile.clear", "Forget the saved settings. ViceCam starts where you left off.", function()
		return "Delete saved settings"
	end, function()
		local _, message = Profile.clear()
		Menu.toast(message)
	end)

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
			row.page:set_toggle(row.id, Config.get(row.key) == true)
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
