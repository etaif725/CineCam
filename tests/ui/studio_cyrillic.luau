-- A valid overlay font handle does not imply Cyrillic glyphs in VISE 0.9.8.
local Hud = require("cinecam_hud")
local I18n = require("cinecam_i18n")
local sprite = natives["GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV"]
local text = vise.ui.draw_text
local words, overlayText = {}, 0
natives["GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV"] = function(key,...)
	local code = tostring(world.pic_name[key]):match("cinecam_words_(%a%a)_")
	if code then words[code] = (words[code] or 0)+1 end
	return sprite(key,...)
end
vise.ui.draw_text = function(x,y,s,...)
	overlayText += 1
	return text(x,y,s,...)
end

local function verify(code,page)
	table.clear(words)
	overlayText = 0
	tick()
	local v,m = Menu.view()
	assert(m.page == page and I18n.lang() == code)
	assert(Hud.overlay_available() and v.kit and overlayText == 0,code.."/"..page.." used the custom overlay")
	assert((words[code] or 0) > 5 and not words.en,code.."/"..page.." missing localized sprites")
	assert(not words[if code == "ru" then "uk" else "ru"],"stale word sheet")
end

world.ui_overlay = true
Config.set("ui_lang","ru")
Menu.open("home")
verify("ru","home")
check(true,"Russian Home uses word textures on the first frame with a live overlay")
for _,style in Config.schema("ui_layout").options do
	Config.set("ui_layout",style)
	for _,code in {"ru","uk"} do
		Config.set("ui_lang",code)
		for _,page in {"home","regional","about"} do
			Menu.open(page)
			verify(code,page)
		end
	end
	check(true,style.." draws both Cyrillic languages without overlay text")
end
Menu.open("regional")
press(0x25)
verify("ru","regional")
press(0x25)
tick(2)
check(I18n.lang()=="es" and Hud.overlay() and draws.strings["Español"],"leaving Cyrillic restores the live overlay")
press(0x25)
check(I18n.lang()=="en" and draws.strings.English,"English overlay fonts still work")
press(0x27)
press(0x27)
verify("ru","regional")
press(0x27)
verify("uk","regional")
check(true,"cycling the picker switches word sheets in place")
