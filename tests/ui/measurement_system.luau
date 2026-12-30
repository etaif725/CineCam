start_driving("auto")
local I18n = require("cinecam_i18n")
local Layout = require("cinecam_menu_layout")
local Dynamics = require("cinecam_dynamics")
check(Config.get("units") == "auto","new installs follow the menu language")
local distance = Config.get("cam_distance")
for _,lang in I18n.LANGS do
	Config.set("ui_lang",lang)
	local us = lang == "en"
	assert(Config.get("units") == "auto")
	assert(Config.format_distance(3) == (if us then "10 ft" else "3 m"))
	assert(Config.format_distance(1609.344) == (if us then "1 mi" else "1.61 km"))
	assert(Config.format_speed(10) == (if us then "22 mph" else "36 km/h"))
	assert(Dynamics.status():find(if us then " mph" else " km/h",1,true))
	assert(I18n.setting_help("desc.height"):find(if us then "85 ft" else "26 m",1,true))
	assert(math.abs(Config.stepped("cam_height",0,1)-(if us then .5/3.28084 else .15)) < .00001)
	check(Config.get("cam_distance") == distance,lang.." updates labels and steps without moving the camera")
end

Config.set("ui_lang","en")
Menu.open("regional")
press(0x28)
for _,pair in {{"auto","Auto (Language Default)"},{"metric","Metric (m / km)"},{"imperial","Imperial (ft / mi)"}} do
	local _,m = Menu.view()
	assert(m.rows[m.sel].label == "Measurement System" and m.rows[m.sel].value == pair[2])
	assert(Config.get("units")==pair[1])
	press(0x27)
end
check(Config.get("units")=="auto","F2 cycles Auto, Metric, Imperial and back to Auto")
Menu.close()
for seq,mode in {"metric","imperial","auto"} do
	world.menu_cmd = require("menu_bridge").encode_json({
		session="units",seq=seq,menu_id="cinecam.arrows",item_id="units",type="action",
	})
	tick(40)
	assert(Config.get("units")==mode and world.storage.units==mode)
	assert(world.menu_json:find(I18n.units_label(),1,true))
	Config.load()
	Config.set("ui_lang",if mode=="metric" then "en" else "fr")
	check(Config.measurement_system()==(if mode=="imperial" then "imperial" else "metric"),
		"VISE choice survives reload and language changes: "..mode)
end
assert(Profile.save())
Config.set("ui_lang","en")
Config.set("units","metric")
assert(Profile.load())
check(Config.get("units")=="auto" and Config.format_distance(1000)=="3281 ft","profiles retain Auto, not a resolved unit")
Config.set("units","imperial")
Config.set("ui_lang","uk")
Config.reset("units")
check(Config.format_distance(1000)=="1 km" and Config.get("units")=="auto","reset returns to the current language")

for _,overlay in {true,false} do
	world.ui_overlay = overlay
	for _,lang in I18n.LANGS do
		Config.set("ui_lang",lang)
		for _,style in Config.schema("ui_layout").options do
			Config.set("ui_layout",style)
			for _,size in {"small","normal","large"} do
				Config.set("ui_text_size",size)
				for _,mode in Config.schema("units").options do
					Config.set("units",mode)
					Menu.open("regional")
					local _,m = Menu.view()
					local where = table.concat({lang,style,size,mode,tostring(overlay)},"/")
					for _,h in {720,1080} do
						local v = Layout.resolve(m,h*16/9,h)
						Layout.prepareFonts(v)
						v = Layout.resolve(m,h*16/9,h)
						local b,r = v.rows[2],m.rows[2]
						local value = b.reading or r.value
						assert(Layout.fit(v,value,"bold",b.size,b.right-b.valueX)==value,where.." value")
						assert(Layout.fit(v,r.label,"bold",b.size,b.labelEnd-b.x-b.pad)==r.label,where.." label")
					end
				end
			end
		end
	end
end
check(true,"measurement labels and choices fit in all layouts and languages")
