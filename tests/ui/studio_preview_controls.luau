start_driving("auto")
local Actions = require("cinecam_preset_actions")
local Preview = require("cinecam_menu_preview")
local Picture = require("cinecam_picture_presets")
local S = require("cinecam_menu_session")
local function state()
	local _, m = Menu.view()
	return m
end
local function choose(id)
	for _ = 1, #state().rows do
		local m = state()
		if m.rows[m.sel].id == id then return end
		press(0x28)
	end
	error("missing " .. id)
end
local function pad(key)
	world.pads[key] = true
	tick()
	world.pads[key] = nil
	tick()
end
local function target(id)
	local v = Menu.view()
	for _, b in v.footer do
		if b.id == id then
			assert(b.item.path and v.hit(b.x+b.w/2,b.y+b.h/2) == b)
			return b
		end
	end
	error("missing prompt " .. id)
end
local function click(id, frac)
	local b = target(id)
	world.cursor_x, world.cursor_y = (b.x+b.w*(frac or .5))/1920, (b.y+b.h/2)/1080
	tick()
	press(0x01)
end
local camera, picture = Presets.active_key(), Picture.active_key()
Menu.open()
pad("Y")
pad("DPAD_UP")
check(state().strip.key == camera and state().toast and Preview.active(), "empty group keeps the current preview")
Menu.close()
for _, scope in {"camera","picture"} do
	assert(Actions.run(scope,"new",nil,{name=scope .. " one"}))
	assert(Actions.run(scope,"new",nil,{name=scope .. " two"}))
end
for _, layout in Config.schema("ui_layout").options do
	Config.set("ui_layout",layout)
	Menu.open()
	pad("Y")
	pad("DPAD_RIGHT")
	local shot = state().strip.key
	check(shot ~= camera and state().strip.group == "builtin",layout .. " cycles mod presets")
	pad("DPAD_DOWN")
	pad("DPAD_LEFT")
	local strip = state().strip
	check(strip.value == "camera two" and strip.index == 2 and strip.count == 2, "wrap within My presets")
	pad("RB")
	check(state().strip.value == "picture one" and Preview.camera() == Config.values
		and Preview.picture(true) ~= Config.values, "RB swaps the render view, not the menu tab")
	pad("DPAD_RIGHT")
	pad("DPAD_UP")
	check(state().strip.group == "builtin" and state().strip.scope == "picture", "Up reaches picture mod presets")
	pad("LB")
	check(state().strip.value == "camera two" and Preview.picture(true) == Config.values, "LB restores the previous camera cursor")
	press(0x26)
	check(state().strip.key == shot and select(2,Preview.camera()) == shot, "remember the mod preset per group")
	press(0x09)
	press(0x28)
	check(state().strip.value == "picture two", "keyboard restores picture library position")
	world.keys[0x10] = true
	press(0x09)
	world.keys[0x10] = nil
	tick()
	assert(state().strip.key == shot)
	pad("B")
	local m = state()
	check(m.page == "home" and m.sel == 1 and m.rows[1].active and not Preview.active()
		and Presets.active_key() == camera and Picture.active_key() == picture, "Back restores Home without applying")
	Menu.close()
end

Config.set("cam_input","mkb")
Config.set("ui_layout","compact")
Config.set("ui_button_style","pc")
Menu.open("presets")
press(0x20)
click("down")
click("nextTab")
click("browse",.8)
assert(state().strip.value == "picture two")
click("browse",.2)
click("previousTab")
check(state().strip.value == "camera one", "mouse targets operate on the strip only")
pad("RB")
click("select")
check(not state().confirm and not state().strip and not Preview.active(), "one Apply click exits the preview without a modal")
check(Picture.active_key() == "u:1" and Presets.active_key() == camera and state().library == "picture"
	and state().rows[state().sel].value == "picture one", "same key in two libraries applies only Picture")
pad("DPAD_RIGHT")
pad("A")
check(not state().confirm and Picture.active_key() == "u:2", "A applies directly from My presets")
Menu.close()

Menu.open("presets")
choose("edit")
press(0x0D)
choose("cam_distance")
press(0x27)
local draft, live = S.draft, Config.get("cam_distance")
press(0x20)
pad("RB")
pad("LB")
check(Preview.camera().cam_distance == draft.values.cam_distance and S.browser.draft, "returning to draft uses unsaved values")
pad("DPAD_DOWN")
pad("A")
check(S.draft == draft and not state().confirm and Config.get("cam_distance") == live and not Preview.active(),
	"browsing from the editor cannot apply another preset or discard a draft")
Menu.close()

world.in_vehicle = false
tick(10)
Menu.open("picture")
choose("picture_preset")
pad("Y")
local original = Preview.picture(true)
pad("LB")
check(state().strip.scope == "picture" and original ~= Config.values and Preview.picture(true) == original,
	"unavailable camera keeps the valid picture preview")
pad("B")
choose("picture_compare")
pad("A")
assert(Preview.picture(true).picture_compare)
pad("DPAD_RIGHT")
check(not Preview.picture(true).picture_compare and state().strip.index == 2, "Show original can browse without setting live compare")
pad("Y")
check(not state().strip and not Config.get("picture_compare") and not Preview.active(), "Y returns to Picture")
