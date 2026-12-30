-- HUD Studio is its own tab. The route tools have their own inspector
-- under the same tab.
start_driving("auto")
local Layout = require("cinecam_menu_layout")
local Render = require("cinecam_menu_render")
local Hud = require("cinecam_hud")
local HudPresets = require("cinecam_hud_presets")
local Session = require("cinecam_menu_session")
local Pages = require("cinecam_menu_pages").build(Menu)

local function state()
	local _, m = Menu.view()
	return m
end
local function current()
	local m = state()
	return m.rows[m.sel].id
end
local function choose(id)
	for _ = 1, #state().rows do
		if current() == id then return end
		press(0x28)
	end
	error("cannot reach " .. id .. " in " .. state().page)
end
local function edit()
	Session.command("hud", "edit", Session.candidate("hud", true), function() end, function() end)
end

-- All HUD settings live in HUD Studio.
local outside = {}
for name, page in Pages do
	if page.tab == "hud" then continue end
	for _, item in page.items do
		local key = item.key or ""
		if key:find("^hud_") or key:find("^drive_hud") or item.scope == "hud" or item.kind == "hud_preset_cycle" or item.page == "hud_dials" then
			table.insert(outside, name .. "/" .. item.id)
		end
	end
end
check(#outside == 0, "no HUD controls outside the studio: " .. table.concat(outside, ", "))

Menu.open("hud")
check(state().tab == "hud" and state().library == "hud" and current() == "drive_hud_enabled", "HUD Studio is a tab")
local studioView = select(1, Menu.view())
check(studioView.hudPreview == nil, "HUD Studio has no preview panel")
choose("navigation")
press(0x0D)
check(state().tab == "hud" and current() == "arrows_enabled" and state().inspector == "route",
	"Navigation opens with the route preview inside HUD Studio")
press(0x08)
check(current() == "navigation" and state().library == "hud", "Back restores HUD Studio at the same control")
Menu.open("hud")
choose("hud_preset")
local first = HudPresets.resolve("vehicle.sedan").values.kit
local firstLabel = state().rows[state().sel].value
press(0x27)
check(state().rows[state().sel].value ~= firstLabel, "browsing HUDs changes the highlighted kit")
check(HudPresets.resolve("vehicle.sedan").values.kit == first, "browsing changes nothing on the road")

-- The switches for optional dials still apply on the road.
Menu.open("hud_dials")
choose("hud_fuel")
local shown = Config.get("hud_fuel")
press(0x0D)
check(state().tab == "hud" and Config.get("hud_fuel") ~= shown, "a dial switch updates the saved HUD")
press(0x0D)
Menu.close()

-- The library opens inside HUD Studio and never mixes with the other two.
Menu.open("hud")
choose("presets")
press(0x0D)
local lib = state()
check(lib.page == "presets" and lib.tab == "hud" and lib.library == "hud", "the HUD library stays under HUD Studio")
check(select(1, Menu.view()).hudPreview == nil, "the HUD library has no preview panel")
for _, r in lib.rows do check(r.id ~= "library" and r.id ~= "save", "HUD library row " .. r.id) end
press(0x09) press(0x09) press(0x09)
check(state().page == "home" and state().tab == "home", "tabs step on from the library")
press(0x09)
check(state().page == "presets" and state().tab == "presets" and state().library == "camera",
	"the Presets tab opens on cameras")
choose("library")
press(0x27)
check(state().library == "picture", "Presets switches to picture")
press(0x27)
check(state().library == "camera" and state().tab == "presets", "Presets never steps into HUDs")
press(0x09) press(0x09) press(0x09)
check(state().tab == "hud" and state().page == "presets" and state().library == "hud", "HUD Studio remembers its library")
press(0x08)
check(state().page == "hud" and current() == "presets", "Back returns to the HUD Studio link")
Menu.close()

-- HUD Studio and its library never place a preview panel.
local views = 0
local function geometry(label)
	for _, screen in { { 1280, 720 }, { 1920, 1080 }, { 3440, 1440 }, { 3840, 2160 } } do
		local model = state()
		local v = Layout.resolve(model, screen[1], screen[2])
		views += 1
		assert(v.hudPreview == nil, label .. " still has a preview")
		assert(#v.rows > 0, label .. " has no rows")
		for _, b in v.targets do
			assert(b.x >= 0 and b.y >= 0 and b.x + b.w <= screen[1] + .5 and b.y + b.h <= screen[2] + .5, label .. " leaves the screen")
		end
	end
end
for _, layout in Config.schema("ui_layout").options do
	Config.set("ui_layout", layout)
	for _, size in { "small", "normal", "large" } do
		Config.set("ui_text_size", size)
		for _, lang in Config.schema("ui_lang").options do
			Config.set("ui_lang", lang)
			local label = layout .. "/" .. size .. "/" .. lang
			Menu.open("hud")
			geometry(label .. "/studio")
			choose("presets")
			press(0x0D)
			geometry(label .. "/library")
			edit()
			for section = 1, 3 do
				Session.draft.section, Session.draft.sections = section, nil
				geometry(label .. "/section " .. section)
			end
			Session.draft = nil
			Menu.close()
		end
	end
	check(true, layout .. " keeps HUD Studio without a preview panel")
end
print("hud studio views", views)
Config.set("ui_lang", "en")
Config.set("ui_text_size", "normal")

local clips, atlases = 0, 0
local push, draw = vise.ui.push_clip_rect, vise.ui.draw_image
vise.ui.push_clip_rect = function(...)
	clips += 1
	if push then return push(...) end
end
vise.ui.draw_image = function(path, ...)
	if type(path) == "string" and string.find(path, "hud_parts", 1, true) then atlases += 1 end
	return if draw then draw(path, ...) else true
end
for _, layout in Config.schema("ui_layout").options do
	Config.set("ui_layout", layout)
	Menu.open("hud")
	local view, model = Menu.view()
	clips, atlases = 0, 0
	world.ticks += 1
	Hud.begin(1 / 60)
	Render.draw(view, model)
	Hud.finish()
	local welcomeClip = TEST_V3 and Config.get("ui_welcome") == true and layout == "blueprint"
	check(view.hudPreview == nil and clips == (if welcomeClip then 1 else 0) and atlases == 0, layout .. " studio draws without a preview panel")
	Menu.close()
end
vise.ui.push_clip_rect, vise.ui.draw_image = push, draw

-- The editor: every layer row edits the draft.
Config.set("ui_layout", "sidepanel")
Menu.open("hud")
choose("presets")
press(0x0D)
edit()
Session.draft.section, Session.draft.gauge, Session.draft.sections = 3, "speed", nil
choose("speed.needle.color")
press(0x27)
local color = Session.draft.values["speed.needle.color"]
check(color ~= nil and Session.draft.values["speed.needle.color"] == color and state().rows[state().sel].swatch == color,
	"a layer colour goes to the draft and its swatch")
check(state().rows[state().sel].modified, "a changed layer is marked")
press(0x52)
check(Session.draft.values["speed.needle.color"] == nil, "Reset removes a gauge override")
press(0x0D)
check(state().typing ~= nil, "Select types a colour")
for _, vk in { 0x31, 0x32, 0x41, 0x42, 0x33, 0x34 } do press(vk) end
press(0x0D)
check(Session.draft.values["speed.needle.color"] == "#12AB34", "a typed colour lands on the layer")
choose("speed.needle.opacity")
press(0x25)
check(state().rows[state().sel].value == "95%", "opacity reads as a percentage")

Session.draft.section, Session.draft.gauge, Session.draft.sections = 2, "speed", nil
choose("speed.size")
local size = state().rows[state().sel]
check(size.fraction >= 0 and size.fraction <= 1, "size stays on its slider")
choose("gauge")
Session.draft.gauge, Session.draft.sections = "all", nil
local switches = 0
for _, r in state().rows do if r.on ~= nil then switches += 1 end end
check(switches == 5, "all five gauges can be switched from one page")

Session.draft.section, Session.draft.gauge, Session.draft.sections = 3, "lamps", nil
local label
for _, r in state().rows do if r.id == "layer" then label = r.value end end
check(label == "Lamps", "the lamp rail edits its own layer")
Session.draft = nil
Menu.close()

-- A new HUD copies the one on show, whatever the vehicle wears.
Menu.open("hud")
choose("presets")
press(0x0D)
choose("hud_preset")
press(0x27)
local kit = Session.candidate("hud", true).values.kit
choose("new")
press(0x0D)
press(0x0D)
local made = HudPresets.user_presets()[1]
check(made and made.values.kit == kit, "Save as new HUD copies the HUD on show")
Menu.close()

-- Fallback mode shares the 360 sprite frame with the menu.
world.ui_overlay = false
tick(2)
local peak = 0
for _, layout in Config.schema("ui_layout").options do
	Config.set("ui_layout", layout)
	Menu.open("hud")
	tick(2)
	local view, model = Menu.view()
	world.ticks += 1
	Hud.begin(1 / 60)
	Render.draw(view, model)
	local count = Hud.sprite_count()
	Hud.finish()
	peak = math.max(peak, count)
	check(count < Hud.SPRITE_LIMIT, layout .. " fallback stays under the sprite cap: " .. count)
	print("fallback", layout, count)
	Menu.close()
end
