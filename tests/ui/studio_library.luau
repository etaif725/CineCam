-- Drive the real Studio browser and VISE bridge, not just the storage API.
start_driving("auto")
local Actions = require("cinecam_preset_actions")
local Picture = require("cinecam_picture_presets")
local function state()
	local _, m = Menu.view()
	return m
end
local function row(id)
	for _, r in state().rows do if r.id == id then return r end end
	return nil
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
local function run(id)
	choose(id)
	press(0x0D)
end
local function yes(name)
	local c = state().confirm
	assert(c and c.sel == 2 and c.text:find(name,1,true), "wrong confirmation for " .. name)
	press(0x25)
	press(0x0D)
end
local seq = 0
local function native(scope,id)
	seq += 1
	world.menu_cmd = string.format('{"session":"library","seq":%d,"menu_id":"cinecam.%s","item_id":"%s","type":"action"}',seq,scope,id)
	tick(2)
end
local function create(scope,name)
	local ok,msg,key = Actions.run(scope,"new",nil,{name=name})
	assert(ok,msg)
	return key
end

Config.set("ui_text_size","large")
for _, layout in Config.schema("ui_layout").options do
	Config.set("ui_layout",layout)
	for scope, lib in {camera=Presets,picture=Picture} do
		local active = lib.active_key()
		local a,b,c = create(scope,"First"),create(scope,"Second"),create(scope,"Third")
		local selector = if scope == "camera" then "preset" else "picture_preset"
		Menu.open(scope)
		if scope == "picture" then run("presets") else press(0x4D) end
		assert(state().library == scope and not row("delete") and not row("rename"))
		assert(not row("override_enabled") and not row("override_cycle"))
		assert(row("group").label:find("My presets",1,true))
		run("group")
		assert(current() == selector and row(selector).value == "First")
		local visible = false
		for _, r in Menu.view().rows do if r.id == "delete" then visible = true end end
		check(visible,layout .. " " .. scope .. " shows Delete without scrolling")
		press(0x27)
		assert(row("delete").label == "Delete \"Second\"" and row("save").label == "Save to \"Second\"")
		run("delete")
		assert(state().confirm.sel == 2)
		press(0x0D)
		assert(lib.find(b) and current() == "delete")
		run("delete")
		yes("Second")
		check(not lib.find(b) and lib.active_key() == active and current() == selector and row(selector).value == "Third",
			layout .. " " .. scope .. " deletes inactive middle item and keeps the next slot")
		run("delete")
		yes("Third")
		assert(not lib.find(c) and row(selector).value == "First")
		run("delete")
		yes("First")
		check(not lib.find(a) and state().used == 0 and current() == "new" and not row("delete") and not row("save"),
			layout .. " " .. scope .. " last deletion leaves Create focused")
		local view = Menu.view()
		local createRow = view.rows[3]
		assert(createRow.id == "new" and math.abs(createRow.h - view.rows[2].h) < .01,
			layout .. " " .. scope .. " empty library uses a single row for Create")
		local below = view.hit(createRow.x + createRow.w/2, createRow.y + createRow.h + 1)
		check(not below or below.id ~= "new", layout .. " " .. scope .. " no oversized Create hit area")
		press(0x08)
		assert(state().page == scope and row(selector).active)
		Menu.close()
	end
end

Config.set("ui_layout","sidepanel")
local camera = create("camera","Night")
local other = create("camera","Dusk")
local pic = create("picture","Film")
local active = Presets.active_key()
native("camera","preset.delete")
check(current() == "preset" and row("preset").value == "Night" and not state().confirm,
	"VISE Delete on a built-in opens My presets without picking a deletion target")
press(0x27)
tick(30)
check(world.menu_json:find("Selected: Dusk",1,true) and world.menu_json:find("Delete \"Dusk\"",1,true)
	and world.menu_json:find("Preset: " .. Presets.label(),1,true), "native labels distinguish selected and active presets")
Config.set("cam_fov",66)
native("camera","preset.save")
yes("Dusk")
check(Presets.find(other).values.cam_fov == 66 and Presets.active_key() == active and not Presets.builtin_overrides()[active],
	"VISE saves to the highlighted inactive record without overwriting the active built-in")
native("camera","preset.delete")
yes("Dusk")
assert(not Presets.find(other) and Presets.find(camera))
native("picture","studio.delete")
assert(not state().confirm and row("picture_preset").value == "Film")
native("picture","studio.delete")
Config.set("override_preset",camera)
Config.set("override_enabled",true)
yes("Film")
check(not Picture.find(pic) and Presets.find(camera) and Presets.override_key() == camera,
	"Picture Delete survives a camera override change and never touches the matching camera ID")
Menu.close()
tick(3)
assert(Actions.run("camera","assign",camera,{class="vehicle.suv"}))
assert(Profile.save())
Menu.open("presets")
if not row("delete") then run("group") end
run("delete")
assert(state().confirm.text:find("References",1,true))
yes("Night")
assert(Profile.load())
check(not Presets.find(camera) and not Presets.override_key() and not Presets.class_key("vehicle.suv"),
	"deletion clears forced, class and saved profile references after reload")
Menu.close()
native("camera","preset.delete")
assert(current() == "new" and not state().confirm)
Menu.close()
Menu.open("camera")
run("override")
choose("override_cycle")
press(0x27)
local forced = Config.get("override_preset")
run("override_enabled")
check(forced ~= "" and Presets.override_key() == forced and state().page == "override" and state().tab == "camera",
	"Camera controls the global override without opening preset editing")
run("override_enabled")
Menu.close()
native("camera","preset.next")
local first = row("preset").value
native("camera","preset.next")
check(row("preset").value ~= first,"successive native Next commands keep the highlighted candidate")
local key = state().slots[state().slot].key
local live = Presets.active_key()
run("save")
yes(row("preset").value)
assert(Presets.builtin_overrides()[key] and Presets.active_key() == live and not Presets.override_key())
local restoredName = row("preset").value
run("actions")
run("restore")
yes(restoredName)
check(not Presets.builtin_overrides()[key] and not row("restore") and current() == "preset",
	"built-in Save and Restore affect only the chosen record and never force it")
Menu.close()

local film = create("picture","Warm")
assert(Actions.run("picture","apply",film,{confirmed=true}))
Menu.open("picture")
run("presets")
choose("delete")
local function pad(name)
	world.pads[name] = true
	tick()
	world.pads[name] = nil
	tick()
end
pad("A")
assert(state().confirm.sel == 2)
pad("DPAD_LEFT")
pad("A")
check(Picture.active_key() == Picture.default_key() and not Picture.find(film) and current() == "new",
	"controller confirms deletion of the active picture and restores Original")
Menu.close()
