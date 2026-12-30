-- Exercise real input edges, including transitions where the same key could
-- also change a value on the destination page.
start_driving("auto")
local function state()
	local _, m = Menu.view()
	return m
end
local function current()
	local m = state()
	return m.rows[m.sel].id
end
local function pad(name)
	world.pads[name] = true
	tick()
	world.pads[name] = nil
	tick()
end
local function choose(id)
	for _ = 1, #state().rows do
		if current() == id then return end
		press(0x28)
	end
	error("cannot reach " .. id .. " in " .. state().page)
end
local function previousTab()
	world.keys[0x10] = true
	press(0x09)
	world.keys[0x10] = nil
	tick()
end
local function click(b)
	world.cursor_x = (b.x+b.w/2)/1920
	world.cursor_y = (b.y+b.h/2)/1080
	tick()
	press(0x01)
end
local function target(kind,id)
	for _, b in Menu.view().targets do
		if b.kind == kind and not b.dir and b.id == id then return b end
	end
	error("missing " .. kind .. " " .. id)
end

for _, layout in Config.schema("ui_layout").options do
	Config.set("ui_layout",layout)
	Config.set("cam_input","controller")
	local side = layout == "sidepanel"
	press(0x71)
	press(0x26)
	check(state().on_tabs and state().page == "home",layout .. " Up focuses tabs")
	pad(if side then "DPAD_UP" else "DPAD_LEFT")
	check(state().on_tabs and state().page == "settings",layout .. " previous wraps along the rendered axis")
	pad(if side then "DPAD_DOWN" else "DPAD_RIGHT")
	pad(if side then "DPAD_DOWN" else "DPAD_RIGHT")
	local candidate = state().rows[1].value
	local enter = if side then 0x27 else 0x28
	world.keys[enter] = true
	tick(40)
	world.keys[enter] = nil
	tick()
	check(not state().on_tabs and current() == "preset" and state().rows[1].value == candidate,
		layout .. " entering a page cannot browse a preset or skip a row on hold")
	press(0x26)
	press(0x08)
	check(Menu.is_open() and not state().on_tabs and current()=="preset",layout .. " Back leaves tab focus")
	pad("RB")
	choose("camera_extras")
	local parentScroll = Menu.view().scroll
	pad("A")
	choose("drone")
	pad("A")
	pad("DPAD_DOWN")
	local field = current()
	press(0x09)
	check(state().page == "picture" and not state().on_tabs,layout .. " Tab opens Picture controls")
	previousTab()
	check(state().page == "drone" and current() == field,layout .. " Shift+Tab restores subpage and field")
	pad("B")
	check(state().page == "camera_extras" and current() == "drone",layout .. " Back restores inner link")
	pad("B")
	check(state().page == "camera" and current() == "camera_extras" and Menu.view().scroll == parentScroll,
		layout .. " Back restores scrolled parent")
	press(0x09)
	choose("grading")
	pad("A")
	choose("picture_temp")
	press(0x4D)
	pad("RB")
	pad("LB")
	check(state().page == "presets" and state().library == "picture",layout .. " remembers the Picture library")
	press(0x08)
	check(state().page == "grading" and current() == "picture_temp",layout .. " Manage retains the return field across tabs")
	pad("B")
	check(state().page == "picture" and current()=="grading",layout .. " grading returns to its Picture tool")
	press(0x1B)

	Menu.open("hotkeys")
	press(0x08)
	check(state().page == "input" and current() == "hotkeys",layout .. " direct open restores its real parent")
	press(0x08)
	check(state().page == "settings" and current() == "input",layout .. " direct open returns to Settings")
	if layout == "apex" or layout == "contact_sheet" then
		local first = target("row","input")
		press(0x28)
		local below = target("row",current())
		check(below.x == first.x and below.y > first.y,layout .. " Down follows a column")
	end
	Menu.close()
	Config.set("cam_input","mkb")
	Menu.open("display")
	tick()
	click(target("tab","settings"))
	check(state().page == "settings" and current()=="display",layout .. " clicking the parent tab restores its link")
	click(target("row","display"))
	click(target("footer","nextTab"))
	check(state().page == "home",layout .. " footer tabs wrap")
	previousTab()
	check(state().page == "display" and current()=="ui_layout",layout .. " tab history survives mouse to keyboard switch")
	press(0x02)
	check(state().page == "settings" and current()=="display",layout .. " right click returns exactly one page")
	Menu.close()
end

Config.set("ui_layout","sidepanel")
Menu.open("navigation")
tick()
local function scroll(hash)
	local original = natives["PAD::IS_CONTROL_JUST_PRESSED"]
	natives["PAD::IS_CONTROL_JUST_PRESSED"] = function(_,key) return key == hash end
	tick()
	natives["PAD::IS_CONTROL_JUST_PRESSED"] = original
	tick()
end
local first = target("row","arrows_enabled")
world.cursor_x, world.cursor_y = (first.x+100)/1920, (first.y+10)/1080
local arrows = Config.get("arrows_enabled")
scroll(0x62800C92)
check(not state().on_tabs and current()=="arrows_enabled","wheel at first row stays in the list")
scroll(0x8BDE7443)
check(current()=="road_enabled" and Config.get("arrows_enabled")==arrows,"wheel moves without toggling")
choose("colors")
world.keys[0x27] = true
local color = Config.get("mission_color")
tick(40)
world.keys[0x27] = nil
tick()
check(state().page == "colors" and Config.get("mission_color")==color,"held Right opens a link without editing the first value")
Menu.close()

Config.set("cam_input","controller")
world.axes.LX = .8
press(0x71)
local candidate = state().rows[1].value
tick(45)
check(state().rows[1].value==candidate,"a held steering stick cannot browse on F2 open")
world.axes.LX = 0
tick()
choose("cam_enabled")
local enabled = Config.get("cam_enabled")
world.pads.DPAD_RIGHT = true
tick()
local changed = Config.get("cam_enabled")
tick(25)
check(changed ~= enabled and Config.get("cam_enabled")==changed,"holding a direction toggles only once")
world.pads.DPAD_RIGHT = nil
tick()
press(0x0D)
press(0x09)
choose("edit")
press(0x0D)
press(0x27)
local draftField = current()
pad("RB")
check(state().confirm and state().confirm.sel == 2,"leaving a dirty draft still requires confirmation")
pad("B")
check(state().page == "presets" and current()==draftField,"cancelled tab switch preserves the draft")
pad("RB")
pad("DPAD_LEFT")
pad("A")
pad("LB")
check(state().page == "presets" and current()=="edit","return after discard restores Edit, not a removed draft field")
Menu.close()
