local Hud = require("cinecam_hud")
local attempts, defaults = 0,0
local words = 0
local sprite = natives["GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV"]
natives["GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV"] = function(key,...)
	if tostring(world.pic_name[key]):find("cinecam_words",1,true) then words += 1 end
	return sprite(key,...)
end
vise.ui.load_font = function()
	attempts += 1
	return if attempts%2 == 1 then nil else 0
end
vise.ui.draw_text = function() defaults += 1 end
Config.set("ui_layout","sidepanel")
Menu.open("picture")
tick(16)
local view = Menu.view()
check(view.kit and Hud.sprites() and Hud.overlay_available(),"font exhaustion moves the menu to the kit without disabling the overlay")
check(defaults == 0 and words > 5 and draws.rects > 5,"no tiny default text, scaled word sheets draw instead")
local settled = attempts
press(0x28)
tick(5)
check(attempts == settled and select(2,Menu.view()).sel == 2,"no retry storm or input loss after fallback")
Menu.close()
