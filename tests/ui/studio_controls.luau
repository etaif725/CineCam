-- Reproduce the on-foot New Year screenshot. Overlay font IDs need not be
-- pixel sizes, and an overlay may only measure its small default font.
local Layout = require("cinecam_menu_layout")
local Render = require("cinecam_menu_render")
local loaded, images, printed = {}, {}, {}
vise.ui.load_font = function(path, px)
	table.insert(loaded, {path=path, px=px})
	return #loaded + 6
end
vise.ui.measure_text = function(text) return #text*4, 8 end
local imageOrder = {}
vise.ui.draw_image = function(path, x, y, w, h, r, g, b, a)
	images[path] = true
	table.insert(imageOrder, {path=path, a=a or 1})
	return true
end
vise.ui.draw_text = function(x,y,text,r,g,b,a,font)
	table.insert(printed, {x=x, y=y, text=text, font=loaded[font-6]})
end
Config.set("ui_theme","newyear")
Config.set("ui_layout","sidepanel")
Config.set("ui_button_style","pc")
assert(Presets.apply("b:street_chase"))
Config.set("cam_height",2.25)
Menu.open("presets")
tick(2)
local v,m = Menu.view()
table.clear(printed)
table.clear(images)
table.clear(imageOrder)
Render.draw(v,m)
local function has(key)
	return images[require("cinecam_studio").path(key)] == true
end
local inkIcons = "black"
for _, key in {"icons/white/camera","icons/" .. inkIcons .. "/presets","icons/" .. inkIcons .. "/create","icons/" .. inkIcons .. "/edit",
	"icons/" .. inkIcons .. "/save","icons/" .. inkIcons .. "/settings","prompts/pc/horizontal"} do
	check(has(key), "draws " .. key)
end
if TEST_V3 then
	local function platePasses()
		local picture, veiled = nil, nil
		for i, draw in imageOrder do
			if draw.path == "cinecam_ui/studio/welcome/sidepanel_newyear.png" then picture = i end
			if draw.path == v.plate and draw.a < 1 then veiled = i end
		end
		return picture ~= nil and veiled ~= nil and picture < veiled
	end
	local pictureAlpha, veilAlpha = nil, nil
	for _, draw in imageOrder do
		if draw.path == "cinecam_ui/studio/welcome/sidepanel_newyear.png" then pictureAlpha = draw.a end
		if draw.path == v.plate and draw.a < 1 then veilAlpha = draw.a end
	end
	check(images["cinecam_ui/studio/welcome/sidepanel_newyear.png"] == true and platePasses()
		and pictureAlpha == 0.5 and veilAlpha == 0.85,
		"New Year draws the background image under a translucent white panel")
	for _, theme in {"cinecam", "xmas"} do
		Config.set("ui_theme", theme)
		table.clear(images)
		table.clear(imageOrder)
		v, m = Menu.view()
		Render.draw(v, m)
		check(images["cinecam_ui/studio/welcome/sidepanel_" .. theme .. ".png"] == true, theme .. " draws its own background image")
	end
	Config.set("ui_theme", "newyear")
	Config.set("ui_welcome", false)
	table.clear(images)
	table.clear(imageOrder)
	v, m = Menu.view()
	Render.draw(v, m)
	check(images["cinecam_ui/studio/welcome/sidepanel_newyear.png"] ~= true, "Background image off leaves the plain panel")
	Config.set("ui_welcome", true)
end
local function beam(name)
	return images["cinecam_ui/studio/common/beam_" .. name .. ".png"]
end
check(beam("half_up") and beam("half_down"), "Street chase draws both halves of the gradient")
for _, b in v.rows do
	if not b.prev then continue end
	local value = m.rows[b.index].value
	local drawn
	for _, p in printed do
		if p.text == value and p.x < b.x+b.w and p.y >= b.y and p.y < b.y+b.h then drawn = p break end
	end
	assert(drawn, "missing value " .. value)
	local w = Layout.measure(v,value,"bold",b.size)
	check(drawn.x > b.prev.x+b.prev.w and drawn.x+w < b.next.x and b.next.x+b.next.w <= b.x+b.w,
		"rendered value stays between button targets: " .. value)
	check(math.abs(drawn.y+drawn.font.px/2-b.y-b.h/2) <= 1, "value shares the button centerline: " .. value)
end
check(Layout.measure(v,"Street chase","bold",24) > 130,"overlay does not misinterpret a handle as the font size")
Menu.close()
start_driving("auto")
Config.set("ui_button_style","ps5")
Menu.open()
for _=1,8 do
	local _, home = Menu.view()
	if home.rows[home.sel].id == "cam_height" then break end
	press(0x28)
end
table.clear(images)
Menu.draw()
check(has("icons/white/height") and has("common/white_thumb"),"focused Height uses contrasting artwork")
check(has("prompts/ps5/horizontal") and has("prompts/ps5/triangle") and has("prompts/ps5/square"),"controller prompts show adjust, preview and reset")
press(0x4D)
check(select(2,Menu.view()).page == "presets","Manage works from a Home slider")
press(0x08)
local _,returned = Menu.view()
check(returned.rows[returned.sel].id == "cam_height","Manage returns to the same control")
Menu.close()
