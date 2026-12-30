-- Exercise the same tool tiles with mouse, keyboard and controller navigation.
start_driving("auto")
local Actions = require("cinecam_preset_actions")
local S = require("cinecam_menu_session")
local function state()
	local _,m = Menu.view()
	return m
end
local function selected()
	local m = state()
	return m.rows[m.sel].id
end
local function choose(id)
	for _=1,#state().rows do
		if selected() == id then return end
		press(0x28)
	end
	error("missing " .. id)
end
local function click(b)
	world.cursor_x,world.cursor_y = (b.x+b.w/2)/1920,(b.y+b.h/2)/1080
	tick()
	press(0x01)
end
Config.set("cam_input","mkb")
for _,style in Config.schema("ui_layout").options do
	Config.set("ui_layout",style)
	for _,page in {"camera","navigation","picture","settings"} do
		Menu.open(page)
		tick(3)
		local view,m = Menu.view()
		assert(#m.rows <= 7 and #view.rows == #m.rows and not view.scrollbar,style .. "/" .. page)
		for _,b in view.rows do
			if not b.tool then continue end
			local r = m.rows[b.index]
			assert(r.summary and not r.label:match("^row%.") and not r.desc:match("^desc%."),r.id)
			click(b)
			assert(state().page == r.id,style .. "/" .. r.id .. " click reached " .. state().page)
			press(0x08)
			assert(state().page == page and selected() == r.id,style .. "/" .. r.id .. " Back")
		end
		check(true,style .. "/" .. page .. " workspace tools open and return in place")
	end
	Menu.open("camera")
	choose("framing")
	if style ~= "compact" then
		press(0x27)
		assert(selected()=="override" and state().page == "camera")
		press(0x25)
		assert(selected()=="framing" and not state().on_tabs)
	end
	press(0x0D)
	local before = Config.get("cam_distance")
	press(0x27)
	press(0x08)
	local m = state()
	check(Config.get("cam_distance") ~= before and m.rows[m.sel].summary:find(Config.format("cam_distance"),1,true),
		style .. " framing readout reflects live tuning")
	Config.set("cam_distance",before)
	Menu.close()
	for _,case in {
		{"home","override_enabled","camera"}, {"home","picture_preset","picture"},
		{"navigation","arrows_enabled","route"},
		{"navigation","signals","fields"}, {"navigation","colors","route"},
		{"camera","effects","fields"}, {"camera","framing","camera"},
		{"nitro","nos_enabled","fields"}, {"settings","help","fields"},
		{"display","ui_layout","fields"}, {"picture","grading","picture"},
	} do
		local page,id,expected = table.unpack(case)
		Menu.open(page)
		choose(id)
		local view,current = Menu.view()
		assert(current.inspector == expected,style.."/"..id.." shows "..current.inspector)
		if expected == "fields" or expected == "route" then
			assert(#view.slots == 0)
			for _,p in current.prompts do assert(p.id ~= "manage",id) end
			press(0x4D)
			assert(state().page == page and selected() == id,id.." opened an unrelated preset library")
		end
	end
	check(true,style.." contextual diagrams, filmstrips and shortcuts match the selected tool")
	Menu.close()
end

Config.set("ui_layout","sidepanel")
Config.set("cam_input","controller")
local ok,_,key = Actions.run("camera","new",nil,{name="Draft test"})
assert(ok)
local live = Config.get("cam_distance")
Menu.preset_command("camera","delete") -- pick the inactive custom group
choose("edit")
press(0x0D)
assert(selected()=="cam_distance")
press(0x27)
local distance = S.draft.values.cam_distance
local seen = {}
for _=1,#S.draft.sections do
	local m = state()
	assert(#m.rows <= 7)
	for _,r in m.rows do
		if r.key then
			assert(not seen[r.key],"duplicate draft field " .. r.key)
			seen[r.key] = true
		end
	end
	choose("section")
	press(0x27)
end
for _,name in {"cam_height","cam_smoothing","drift_freedom","nos_enabled","burnout_zoom_far","drunk_speed","combat_handoff"} do
	assert(seen[name],"lost draft field " .. name)
end
check(distance ~= live and S.draft.values.cam_distance == distance and Config.get("cam_distance") == live,
	"tool switching leaves the inactive draft intact and isolated")
choose("save")
press(0x0D)
press(0x25)
press(0x0D)
check(Presets.find(key).values.cam_distance == distance and Presets.active_key() ~= key and Config.get("cam_distance") == live,
	"Save commits the complete draft without activation")
choose("actions")
press(0x0D)
assert(selected()=="rename")
press(0x08)
check(selected()=="actions" and not S.actions,"Actions returns to its selected library record")
Menu.close()
