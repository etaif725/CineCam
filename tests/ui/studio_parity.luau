-- Check the page graph independently of layout, then exercise the real F2 and
-- VISE capability gates. A page merely existing in the module is not enough.
start_driving()
local Pages = require("cinecam_menu_pages")
local pages, tabs = Pages.build(Menu)
local roots = { "home", "presets", "camera", "picture", "hud", "drive", "settings" }
local reached, rows = {}, {}

local function visit(name, root)
	local page = assert(pages[name], "dangling link to " .. name)
	assert(page.tab == root and page.title_key, "wrong parent tab or missing title: " .. name)
	local cap = if TEST_V3 and name == "grading" then 10 else 8
	-- Overview readouts occupy the reader, not the selectable list.
	assert(#(page.controls or page.items) <= cap, "oversized editor: " .. name)
	if reached[name] then return end
	reached[name] = true
	rows[name] = {}
	for _, item in page.items do
		local id = item.id
		assert(type(id) == "string" and id ~= "" and not rows[name][id], "invalid or duplicate ID: " .. name .. "/" .. tostring(id))
		rows[name][id] = item
		local path = name .. "/" .. id
		assert(item.label_key or type(item.label_fn) == "function", "missing label: " .. path)
		assert(item.kind == "info" or item.desc_key, "missing help: " .. path)
		if item.kind == "page" then
			assert(id == item.page, "link ID changed: " .. path)
			if item.page == "presets" then
				assert((root == "camera" or root == "picture" or root == "hud") and item.scope == root, "wrong library: " .. path)
			else
				visit(item.page, root)
			end
		elseif item.kind == "action" then
			assert(id == (if item.action == "parking" then "park_" .. item.mode else item.action), "wrong action: " .. path)
		elseif item.kind == "info" then
			assert(item.info == id, "wrong readout: " .. path)
		elseif item.kind == "channel" or item.kind == "hex" then
			local suffix = if item.kind == "hex" then "hex" else ({ "red", "green", "blue" })[item.channel]
			assert(id == item.key .. "_" .. suffix, "wrong color binding: " .. path)
		elseif item.kind == "override_cycle" then
			assert(name == "override" and id == "override_cycle", "wrong forced preset path: " .. path)
		elseif item.kind == "hud_override_cycle" then
			assert(name == "hud_override" and id == "hud_override_cycle", "wrong forced HUD path: " .. path)
		elseif item.key then
			local schema = assert(Config.schema(item.key), "unknown setting: " .. path)
			local kind = if schema.kind == "bool" then "toggle" else schema.kind
			assert(id == item.key and item.kind == kind, "wrong setting binding: " .. path)
		else
			assert(item.kind == "pin" and id == "pin" or item.kind == id .. "_cycle", "unknown selector: " .. path)
		end
	end
end

assert(#tabs == #roots)
for i, root in roots do
	local label = if root == "drive" then "row.auto_drive" else "tab." .. root
	assert(tabs[i].id == root and tabs[i].label_key == label, "wrong tab " .. i)
	visit(root, root)
end
check(rows.hud.navigation and not rows.navigation.drive, "route tools belong exclusively to HUD Studio")
check(#pages.presets.items == 0 and pages.about.credits, "library and credits use their dedicated content")
check(rows.camera.override and rows.override.override_enabled and rows.override.override_cycle and not rows.picture.override_enabled,
	"global override controls belong to Camera")

local function ids(name)
	local result = {}
	for _, item in pages[name].items do table.insert(result, item.id) end
	return table.concat(result, " ")
end

check(ids("home") == "preset override_enabled cam_enabled cam_distance cam_height cam_fov picture_preset",
	"Home contains exactly the seven quick controls")
check(ids("navigation") == "arrows_enabled road_enabled route_style colors visibility signals",
	"Navigation has two master switches plus four focused tools")
check(ids("signals") == "signals_enabled hazards_enabled", "the HUD switch is not duplicated under signals")
check(ids("camera") == "preset framing override effects vehicles camera_extras combat",
	"Camera opens on the shot with six tools and no nested fields")
check(ids("camera_extras") == "cam_mode cam_enabled view look drone",
	"Camera controls ends at Drone zoom without a preset library link")

-- Test real entry points instead of inserting a test-only link into the graph.
local ViseMenu = require("cinecam_vise_menu")
local available, trips, parked = false, 0, nil
__cache.cinecam_drive = {
	available = function() return available end,
	active = function() return false end,
	toggle = function() trips += 1 end,
	park = function(mode) parked = mode end,
}

local function publish(supported)
	available = supported
	__cache.menu_bridge = nil -- the bridge registers menu IDs once per VM
	ViseMenu.init({})
	local published = {}
	for _, page in require("menu_bridge").new()._shared do
		published[page.id] = page._items_by_id
	end
	local arrows = assert(published["cinecam.arrows"], "HUD Studio was not registered")
	local drive = published["cinecam.drive"]
	assert((drive ~= nil) == supported)
	for _, id in { "drive_toggle", "drive_profile", "drive_arrival", "park_scan", "park_reverse", "park_forward", "park_exit" } do
		assert(not arrows[id] and (not supported or drive[id]), "VISE capability mismatch: " .. id)
	end
	return published
end

publish(false)
Config.set("arrows_enabled", false)
Menu.open("drive")
tick(2)
local _, unsupported = Menu.view()
for _, entry in unsupported.tabs do assert(entry.id ~= "drive") end
Menu.request_parking("scan")
check(not Config.get("arrows_enabled") and trips == 0 and parked == nil and unsupported.page == "home",
	"unsupported direct entry cannot start a trip, park or change navigation")
local published = publish(true)
Menu.open("drive")
tick(2)
check(trips == 0, "entering Drive never starts a trip")
press(0x0D)
check(trips == 1, "the first row of Auto Drive reaches the real drive command")
for _ = 1, 3 do press(0x28) end
press(0x0D)
check(parked == "scan", "the supported Drive page reaches parking")
Menu.close()
check(ids("drive") == "drive_toggle drive_profile drive_arrival park_scan park_reverse park_forward park_exit",
	"Drive retains all four distinct parking commands in order")

-- This list is independent of the page definitions. Check the target reached
-- from its tab, not a global list of keys (Home repeats several Camera fields).
local required = {
	camera = "preset framing override vehicles camera_extras effects combat",
	framing = "cam_distance cam_height cam_side cam_pitch cam_fov cam_smoothing cam_framing_only",
	vehicles = "category pin garage_off passenger_cam burnout",
	look = "cam_reverse_flip cam_collision cam_look cam_autocenter",
	drone = "drone_autozoom drone_fov_min drone_fov_max",
	burnout = "burnout_zoom_close burnout_zoom_mid burnout_zoom_far reset",
	drunk = "drunk_enabled drunk_intensity drunk_speed",
	effects = "crash_slowmo crash_strength crash_seconds speed_effects nitro drift drunk",
	speed_effects = "fx_strength speed_fov brake_fov speed_rumble",
	nitro = "nos_enabled nos_fov nos_kick nos_rumble nos_streak_style nos_wind_style",
	drift = "drift_enabled spin_roof drift_freedom corner_strength drift_trails tire_smoke smoke_colors",
	smoke_colors = "smoke_mix smoke_left smoke_right reset",
	smoke_left = "smoke_left_color smoke_left_color_red smoke_left_color_green smoke_left_color_blue smoke_left_color_hex",
	smoke_right = "smoke_right_color smoke_right_color_red smoke_right_color_green smoke_right_color_blue smoke_right_color_hex",
	combat = "combat_handoff combat_hide_arrows blend_seconds return_delay aim_key_enabled aim_key",
	picture = "picture_enabled picture_preset grading picture_compare presets",
	grading = "picture_temp picture_sat picture_exposure picture_contrast picture_filmmaker picture_reset",
	route_style = "arrow_opacity arrow_count glow road_opacity",
	visibility = "show_distance fade_distance hide_distance",
	signals = "signals_enabled hazards_enabled",
	hud = "drive_hud_enabled hud_preset drive_hud_size drive_hud_height presets hud_override hud_dials navigation",
	hud_override = "hud_override_enabled hud_override_cycle",
	hud_dials = "hud_rpm hud_fuel hud_nos",
	colors = "mission waypoint reset",
	mission = "mission_color mission_color_red mission_color_green mission_color_blue mission_color_hex",
	waypoint = "waypoint_color waypoint_color_red waypoint_color_green waypoint_color_blue waypoint_color_hex",
	settings = "input display regional saved help",
	regional = "ui_lang units",
	input = "cam_input ui_button_style hotkeys",
	display = if TEST_V3 then "ui_layout ui_theme ui_text_size ui_reduce_motion ui_welcome reset" else "ui_layout ui_theme ui_text_size ui_reduce_motion reset",
	hotkeys = "menu_key cam_key override_key picture_key reset vise_menu",
	saved = "profile_save profile_autoload profile_load profile_clear reset_all",
	help = "about debug reports",
	debug = "keys scene vise_menu camera_debug route_debug",
	camera_debug = "camera collision cam_probe_foliage motion fx picture combat",
	route_debug = "route turn road objects projection raster",
	reports = "report bug_record bug_stop bug_send",
}
local extraGrade = if TEST_V3 then " picture_tint picture_shadows picture_highlights picture_hdr" else ""
required.grading ..= extraGrade
for name in pages do assert(reached[name], "orphan page: " .. name) end
for name, fields in required do
	for id in string.gmatch(fields, "%S+") do
		assert(rows[name] and rows[name][id], "unreachable: " .. name .. "/" .. id)
	end
	check(true, "reachable Studio controls: " .. name)
end
for name, expected in {
	burnout = "burnout_zoom_close burnout_zoom_mid burnout_zoom_far",
	colors = "mission_color waypoint_color",
	smoke_colors = "smoke_left_color smoke_right_color smoke_mix",
	hotkeys = "menu_key cam_key override_key picture_key",
	display = if TEST_V3 then "ui_layout ui_theme ui_text_size ui_reduce_motion ui_welcome" else "ui_layout ui_theme ui_text_size ui_reduce_motion",
} do
	check(table.concat(rows[name].reset.keys, " ") == expected, "reset affects only " .. name)
end

-- Existing integrations address the pair (menu ID, command ID). Expand +/-
-- pairs against the actual native registration, including the library aliases.
local function commands(menu, names, numbers)
	local items = assert(published["cinecam." .. menu], "missing native page: " .. menu)
	for id in string.gmatch(names, "%S+") do
		assert(items[id], "missing VISE command: " .. menu .. "/" .. id)
	end
	for key in string.gmatch(numbers or "", "%S+") do
		assert(items[key .. ".down"] and items[key .. ".up"], "missing VISE pair: " .. menu .. "/" .. key)
	end
	check(true, "native command IDs: cinecam." .. menu)
end
commands("camera", "view cam_enabled garage_off passenger_cam override.toggle override.next preset.next preset.save_user cam_framing_only preset.factory class.assign preset.reset preset.new preset.save preset.delete mode drone_autozoom cam_reverse_flip cam_look cam_autocenter burnout_zoom_close burnout_zoom_mid burnout_zoom_far burnout_reset cam_collision drunk_enabled",
	"cam_distance cam_height cam_side cam_pitch cam_fov drone_fov_min drone_fov_max cam_smoothing drunk_intensity drunk_speed")
commands("effects", "crash_slowmo brake_fov speed_rumble nos_enabled nos_kick nos_rumble nos_streak_style nos_wind_style drift_enabled spin_roof drift_trails tire_smoke smoke_left_color.next smoke_right_color.next",
	"crash_strength crash_seconds fx_strength speed_fov nos_fov drift_freedom corner_strength smoke_mix")
check(not published["cinecam.effects"].nos_wind and not published["cinecam.effects"].nos_streaks,
	"VISE uses a single selector per streak effect")
commands("picture", "picture_enabled picture_preset.next picture_compare picture_preset.save picture_preset.new picture_preset.factory picture_reset",
	"picture_temp picture_sat picture_exposure picture_contrast" .. extraGrade)
commands("arrows", "arrows_enabled road_enabled signals_enabled hazards_enabled drive_hud_enabled drive_hud_size drive_hud_height hud_override_enabled hud_override.next hud_rpm hud_fuel hud_nos mission_color.next waypoint_color.next units ui_theme",
	"arrow_opacity road_opacity show_distance fade_distance hide_distance arrow_count glow")
for id in published["cinecam.arrows"] do
	assert(not id:match("^nos_"), "nitro effect under navigation: " .. id)
end
commands("input", "cam_input ui_lang")
commands("combat", "combat_handoff combat_hide_arrows aim_key_enabled rebind reset_all", "blend_seconds return_delay")
commands("saved", "profile.save profile_autoload profile.load profile.clear")
commands("debug", "bug.record bug.stop bug.send")
commands("about", "about.mod about.author about.vise about.disclaimer about.mkb about.fan")
