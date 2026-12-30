-- One Home row: the chevrons pick a saved target and Select toggles it.
start_driving("auto")
Config.set("ui_lang","en")
Config.set("ui_reduce_motion",true)
local function pad(key)
	world.pads[key] = true
	tick()
	world.pads[key] = nil
	tick()
end
local function click(x,y)
	world.cursor_x, world.cursor_y = x/1920, y/1080
	tick(2)
	press(0x01)
end
local function row()
	local v,m = Menu.view()
	local b,r = v.rows[2],m.rows[2]
	assert(r.id == "override_enabled" and b.prev and b.next and b.switchX)
	assert(b.prev.x+b.prev.w < b.valueX and b.right < b.next.x)
	assert(b.next.x+b.next.w < b.switchX and b.switchX+55*v.scale <= b.x+b.w)
	assert(v.hit(b.switchX+26*v.scale,b.y+b.h/2) == b)
	return v,m,b,r
end
assert(Presets.apply("b:street_chase"))
assert(Presets.save_new("Custom override"))
local custom = Presets.active_key()
assert(Presets.apply("b:street_chase"))
local original = Presets.active_key()
for _,style in Config.schema("ui_layout").options do
	Config.set("cam_input","controller")
	Config.set("ui_layout",style)
	Config.set("override_enabled",false)
	Config.set("override_preset","b:vanilla_far")
	Menu.open("home")
	tick(2)
	pad("DPAD_DOWN")
	pad("DPAD_RIGHT")
	local v,m,b,r = row()
	check(m.sel == 2 and not r.on and r.value == "Custom override" and m.diagramKey == custom
		and Config.get("override_preset") == custom and Presets.active_key() == original,
		style .. " D-pad chooses a custom target while off without changing the camera")
	pad("A")
	check(Presets.override_key() == custom and Presets.active_key() == custom, style .. " A enables the chosen preset")
	press(0x25)
	check(Presets.override_key() == "b:vanilla_far" and Presets.active_key() == "b:vanilla_far",
		style .. " Left changes the active override without switching it off")
	press(0x0D)
	check(not Presets.override_key() and Presets.active_key() == original, style .. " Enter restores the previous view")
	Config.set("cam_input","mkb")
	tick(2)
	v,m,b,r = row()
	click(b.next.x+b.next.w/2,b.y+b.h/2)
	v,m,b,r = row()
	check(not r.on and r.value == "Custom override",style .. " clicking an arrow only changes the target")
	click(b.switchX+26*v.scale,b.y+b.h/2)
	check(Presets.override_key() == custom and Presets.active_key() == custom,style .. " switch enables the target")
	Menu.close()
	press(0x24)
	check(not Presets.override_key() and Config.get("override_preset") == custom and Presets.active_key() == original,
		style .. " keyboard Home shares the same switch and retains the choice")
end
