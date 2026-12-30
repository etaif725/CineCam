-- Exercise the same selection, live providers and draw paths as F2.
start_driving("auto")
local Layout = require("cinecam_menu_layout")
local Render = require("cinecam_menu_render")
local Hud = require("cinecam_hud")
local Report = require("cinecam_report")
local I18n = require("cinecam_i18n")
local supportPages = {"help","about","debug","reports","camera_debug","route_debug"}
local groups = if TEST_V3 then require("cinecam_menu_pages").debug_groups else {}
for _, group in groups do table.insert(supportPages, group.id) end
local function model()
	local _,m = Menu.view()
	return m
end
local function click(b)
	world.cursor_x = (b.x+b.w/2)/1920
	world.cursor_y = (b.y+b.h/2)/1080
	tick()
	press(0x01)
end
Config.set("cam_input","mkb")
for _, style in Config.schema("ui_layout").options do
	Config.set("ui_layout",style)
	Menu.open("help")
	tick(3)
	click(Menu.view().rows[2])
	check(model().page == "debug" and #model().readouts == 3 and #model().rows == 2+#groups,
		style.." live readouts stay outside the Debug focus order")
	press(0x0D)
	press(0x28)
	press(0x28)
	local original = Config.get("cam_probe_foliage")
	press(0x0D)
	check(model().page == "camera_debug" and Config.get("cam_probe_foliage") ~= original,style.." Camera probe toggle")
	press(0x0D)
	press(0x08)
	press(0x28)
	press(0x0D)
	check(model().page == "route_debug",style.." Route link after Back")
	press(0x08)
	for _, group in groups do
		press(0x28)
		press(0x0D)
		check(model().page == group.id, style.." opens "..group.id.." from Debug")
		press(0x08)
	end
	press(0x08)
	check(model().page == "help" and model().sel == 2,style.." Back restores the Debug link")
	press(0x28)
	press(0x0D)
	check(model().page == "reports" and model().rows[1].id == "bug_record" and model().rows[3].disabled,
		style.." Bug report opens on Record, not status")
	click(Menu.view().rows[3])
	check(world.storage.bug_send == nil and not Report.recording(),style.." disabled Send is inert")
	click(Menu.view().rows[1])
	Report.note("test","preserve me")
	press(0x0D)
	check(Report.recording() and #Report.export().events >= 2 and model().readouts[1].value == Report.status(),
		style.." repeated Record cannot discard the ride")
	Menu.open("reports")
	press(0x0D)
	check(Report.state() == "saved" and not world.storage.bug_send and not model().rows[3].disabled,
		style.." Stop leaves the report local")
	press(0x28)
	press(0x0D)
	check(Report.state() == "sent" and world.storage.bug_send and model().rows[3].disabled,
		style.." only explicit Send queues the recording")
	Report.clear_saved()
	Menu.close()
end

Config.set("ui_layout","compact")
Menu.open("about")
tick(2)
click(Menu.view().rows[2])
check(model().sel == 2,"Compact disclosure can be opened directly with the mouse")
press(0x26)
check(model().sel == 1,"Compact credits are reachable again with Up")
Menu.close()

local count,peak = 0,0
local printed = {}
local text = Hud.text
Hud.text = function(x,y,str,...)
	printed[str] = true
	return text(x,y,str,...)
end
local function inspect(v,m,where)
	table.clear(printed)
	world.ticks += 1
	Hud.begin(1/60)
	Render.draw(v,m)
	peak = math.max(peak,Hud.sprite_count())
	Hud.finish()
	v = Layout.resolve(m,v.vw,v.vh)
	assert(v.support and v.h+v.y <= v.vh,where)
	local bottom = v.y+v.spec.footer[2]*v.scale
	for _,b in v.rows do
		assert(v.hit(b.x+b.w/2,b.y+b.h/2) == b and b.y+b.h <= bottom+.01,where.."/"..b.id)
		assert(b.tool or b.icon,where..": missing icon "..b.id)
	end
	local content = {}
	for _,line in v.support.lines do
		assert(line.y+line.h <= bottom+.01,where..": footer overlap "..line.text)
		assert(printed[line.text],where..": lost "..line.text)
		table.insert(content,line.text)
	end
	local all = table.concat(content," ")
	local flat = table.concat(content,""):gsub("%s+","")
	local row = m.rows[m.sel]
	if m.page == "about" then
		local avatar = v.support.avatar
		if not v.compactList or m.sel == 1 then
			assert(all:find("HungryBamba",1,true) and all:find(m.version,1,true),where)
			assert(avatar and avatar.w == avatar.h and avatar.y+avatar.h < bottom,where.."/portrait")
			local split = v.support.divider
			local splitAt = if split then split.x+split.w else v.x+v.w/2
			local onRight = avatar.x >= splitAt
			local onLeft = avatar.x+avatar.w <= (if split then split.x else v.x+v.w/2)
			assert(v.compactList or (if v.rtl then onLeft else onRight),where.."/author side")
			local nextBlock = 1
			for _,key in {"bio","note","feedback","share"} do
				local needle = (I18n.t("about."..key):gsub("%s+",""))
				local _,last = flat:find(needle,nextBlock,true)
				assert(last,where.."/"..key)
				nextBlock = last+1
			end
			for _,line in v.support.lines do
				assert(line.y >= avatar.y+avatar.h or line.y+line.h <= avatar.y
					or line.x >= avatar.x+avatar.w or line.x+line.w <= avatar.x,where.."/portrait overlap: "..line.text)
			end
		else
			assert(not avatar,where.."/portrait on notes")
		end
		if not v.compactList or m.sel == 2 then
			local pos = 1
			for _,key in {"mkb","thanks","vise","vicecam","disclaimer","fan"} do
				local needle = (I18n.t("about."..key):gsub("%s+",""))
				local _,last = flat:find(needle,pos,true)
				assert(last,where.."/"..key)
				pos = last+1
			end
		end
	elseif row.kind == "info" then
		local function flat(s) return (s:gsub("[,|%s]","")) end
		assert(flat(all) == flat(row.value),where..": incomplete reading "..all)
	end
	count += 1
end
for _,overlay in {true,false} do
	world.ui_overlay = overlay
	tick(2)
	for _,lang in I18n.LANGS do
		Config.set("ui_lang",lang)
		for _,size in {"small","normal","large"} do
			Config.set("ui_text_size",size)
			for _,style in Config.schema("ui_layout").options do
				Config.set("ui_layout",style)
				for _,page in supportPages do
					Menu.open(page)
					local m = model()
					for i=1,#m.rows do
						m.sel = i
						for j,theme in Config.schema("ui_theme").options do
							Config.set("ui_theme",theme)
							local v = Layout.resolve(m,1920,1080)
							local where = table.concat({lang,size,style,page,i,theme,tostring(v.kit)},"/")
							inspect(v,m,where)
							if page == "about" and j == 1 and size == "large" then
								inspect(Layout.resolve(m,1280,720),m,where.."/720")
							end
						end
					end
				end
			end
		end
	end
end
check(count > 13000 and peak > 0 and peak < 360, count.." support views, peak "..peak.." sprites")
Config.set("ui_layout","sidepanel")
local token = string.rep("камера",12)
Menu.set_info("camera",function() return token end)
Menu.open("camera_debug")
local v = Menu.view()
local rebuilt = ""
for _,line in v.support.lines do
	assert(line.text ~= "" and line.y+line.h <= v.y+v.spec.footer[2]*v.scale)
	rebuilt ..= line.text
end
check(rebuilt == token,"unbroken diagnostic tokens wrap without splitting UTF-8 or losing characters")
