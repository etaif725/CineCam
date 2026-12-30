local Studio = require("cinecam_studio")
local I18n = require("cinecam_i18n")
local Render = require("cinecam_menu_render")
local Layout = require("cinecam_menu_layout")
local Hud = require("cinecam_hud")
local texts, images, bars = {}, {}, {}
start_driving("auto")
assert(Presets.apply("b:coil_v15"))
world.routes[0] = {{0,0,30},{0,500,30}}
tick(30)
-- Record at the shared HUD boundary. Cyrillic uses the game's sprite
-- renderer even when an overlay font is available.
Hud.image = function(path) images[path] = true return true end
Hud.text = function(x,y,text) texts[text] = x end
Hud.rect = function(x,y,w,h,c)
	if h==5 then table.insert(bars,{width=w,r=c[1],g=c[2],b=c[3]}) end
end
Config.set("ui_text_size","large")
for _,lang in Config.schema("ui_lang").options do
	Config.set("ui_lang",lang)
	for _,style in {"pc","xbox","ps5"} do
		local theme = ({pc="cinecam",xbox="xmas",ps5="newyear"})[style]
		Config.set("ui_theme",theme)
		Config.set("ui_button_style",style)
		local _,m = Menu.view()
		assert(m.driveOffer and not m.open)
		local v = Layout.resolve(m,1920,1080)
		table.clear(texts)
		table.clear(images)
		table.clear(bars)
		Render.draw(v,m)
		local question = I18n.t("drive.offer")
		local yes,no = I18n.t("studio.yes"), I18n.t("studio.no")
		local tag = lang.." "..style
		check(texts[question] and texts[yes] and texts[no] and texts[question]<texts[yes] and texts[yes]<texts[no]
			and Hud.covers(question),tag.." full localized question and answers")
		check(images[Studio.prompt(style,"select")] and images[Studio.prompt(style,"back")],tag.." matching button art")
		local r,g,b = Config.parse_hex(Studio.themes[theme].accent)
		check(#bars==2 and math.abs(bars[2].width/bars[1].width-m.driveOffer)<.001
			and bars[2].r==r/255 and bars[2].g==g/255 and bars[2].b==b/255,tag.." themed countdown")
	end
end
Config.set("ui_button_style","auto")
natives["PAD::IS_USING_KEYBOARD_AND_MOUSE"] = function() return false end
tick()
check(Menu.view().device=="xbox","Auto follows controller outside the menu")
natives["PAD::IS_USING_KEYBOARD_AND_MOUSE"] = function() return true end
tick()
check(Menu.view().device=="pc","Auto returns to keyboard outside the menu")
