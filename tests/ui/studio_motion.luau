-- Trace what reaches each HUD, independently of the cached layout.
local Hud = require("cinecam_hud")
local image, text = Hud.image, Hud.text
local images, labels = {}, {}
Hud.image = function(path,x,y,w,h,c,a)
	images[path] = {x=x,y=y,a=a or 1}
	return image(path,x,y,w,h,c,a)
end
Hud.text = function(x,y,str,c,font,a)
	labels[str] = labels[str] or {x=x,y=y,a=a or 1}
	return text(x,y,str,c,font,a)
end
local function sample()
	table.clear(images)
	table.clear(labels)
	tick()
end
local f2 = 0x71
start_driving("auto")
Config.set("ui_lang","en")
Config.set("ui_layout","sidepanel")
Config.set("ui_reduce_motion",false)
check(not Config.schema("ui_surface") and not Config.set("ui_surface","dark"),"retired panel override is ignored")
for _,overlay in {true,false} do
	world.ui_overlay = overlay
	tick(3)
	local id = if overlay then "overlay" else "kit"
	press(f2)
	tick(3)
	sample()
	local v = Menu.view()
	local opening = images[v.logo]
	tick(20)
	sample()
	local resting = images[v.logo]
	check(v.kit ~= overlay and opening.a > 0 and opening.a < 1 and resting.a == 1
		and opening.y > resting.y and opening.x == resting.x,id.." F2 lifts and fades in")
	press(0x09)
	tick(2)
	sample()
	local view,m = Menu.view()
	local first, last = m.rows[1].label, m.rows[view.rows[#view.rows].index].label
	local a,b = labels[first],labels[last]
	check(images[v.logo].y == resting.y and images[v.logo].a == 1 and a and b and a.a > b.a and a.a < 1,
		id.." page shelves arrive in order under stationary chrome")
	tick(20)
	sample()
	check(a.x > labels[first].x and labels[first].a == 1 and labels[last].a == 1,id.." shelves settle")
	press(0x28)
	sample()
	check(labels[first].a == 1,id.." selection does not reload the page")
	press(f2)
	tick(3)
	sample()
	local exit = images[v.logo]
	check(not Menu.is_open() and not world.disabled[0x5B9FD4E2] and exit and exit.y > resting.y
		and exit.a > 0 and exit.a < 1,id.." exit releases input before the last frame")
	press(f2)
	sample()
	check(Menu.is_open() and images[v.logo].a > exit.a and images[v.logo].a < 1,id.." F2 reverses an exit")
	tick(20)
	press(f2)
	tick(10)
	sample()
	check(not images[v.logo],id.." exit finishes without a stale panel")
end
world.ui_overlay = true
Config.set("ui_layout","compact")
tick(3)
press(f2)
sample()
local v = Menu.view()
local dock = images[v.logo]
tick(20)
sample()
check(dock.x < images[v.logo].x and dock.y == images[v.logo].y,"Compact slides from the left")
press(f2)
Config.set("ui_reduce_motion",true)
sample()
check(not images[v.logo],"Reduce motion cancels a pending exit")
press(f2)
check(images[v.logo].a == 1,"reduced opening is instant")
if TEST_V3 then Config.set("ui_text_size", "normal") end
Menu.open("display")
sample()
local display,model = Menu.view()
local displayRows = if TEST_V3 then 6 else 5
check(#display.rows == displayRows and labels[model.rows[displayRows].label].a == 1,"reduced pages show every row immediately")
press(0x28)
press(0x28)
press(0x25)
local small = Menu.view()
check(Config.get("ui_text_size") == "small" and small.rows[3].size < display.rows[3].size
	and small.rows[3].h < display.rows[3].h,"Small is one step left of Normal and reflows the dock")
table.clear(images)
press(f2)
check(not images[v.logo] and not Menu.is_open(),"reduced close skips the exit frame")
