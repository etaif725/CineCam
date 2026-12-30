-- The 2.1.2 dock is height-scaled. Leave the road and minimap visible.
local Layout = require("cinecam_menu_layout")
local Render = require("cinecam_menu_render")
local Studio = require("cinecam_studio")
Config.set("ui_layout","compact")
Config.set("ui_text_size","normal")
local dim = false
vise.ui.draw_rect = function(x,y,w,h)
	if x == 0 and y == 0 and w == 1920 and h == 1080 then dim = true end
end
Menu.open("display")
tick(4)
local display, model = Menu.view()
Render.draw(display,model)
check(not dim and display.x == 32 and display.y == 38 and math.abs(display.w - 460) < .01,
	"Compact Display uses the original upper-left anchor without a screen tint")
local displayRows = if TEST_V3 then 6 else 5
check(display.h < 500 and #display.rows == displayRows and not display.hit(960,540),
	"Display fits its rows and no longer intercepts the screen center")
local height = display.h
Menu.open("help")
check(Menu.view().h < height - 60,"short pages shed empty rows")
Menu.open("home")
local home, m = Menu.view()
check(#home.rows == 8 and home.rows[2].id == "override_enabled" and home.rows[3].id == "drive_toggle"
	and not home.scrollbar and home.h > height and home.h < 540,
	"Home adds Auto Drive without scrolling down to the minimap")
local distance, heightTile, lens = home.rows[5],home.rows[6],home.rows[7]
check(distance.y == heightTile.y and heightTile.y == lens.y and distance.x+distance.w < heightTile.x
	and heightTile.x+heightTile.w < lens.x and heightTile.bar_y > heightTile.y+heightTile.h/2,
	"framing tiles share a single row with separate tracks")
check(home.rows[1].h >= 42 and home.h < 510,"a shorter banner leaves more room per row without growing the dock")
local printed = {}
vise.ui.draw_text = function(x,y,text)
	printed[text] = true
end
for _,device in {"pc","ps5","xbox"} do
	Config.set("ui_button_style",device)
	Config.set("ui_text_size","large")
	Menu.open("framing")
	tick(3)
	local view, model = Menu.view()
	table.clear(printed)
	Render.draw(view,model)
	local actions, y = {}, nil
	for _,b in view.footer do
		actions[b.id] = true
		if b.area == "bumper" then
			assert(b.y == view.tabs[1].y and b.item.path)
		else
			y = y or b.y
			assert(b.y == y and b.area == "footer" and b.y >= view.rows[#view.rows].y + view.rows[#view.rows].h)
		end
	end
	check(#view.tabs == 7 and printed["Camera"] and not printed["Home"] and actions.previousTab and actions.nextTab,
		device .. " keeps all tab targets and labels the active one")
	check(actions.back and not actions.close and actions.manage and actions.reset and actions.preview and not actions.adjust,
		device .. " has one contextual shortcut row without duplicate actions")
end
Config.set("ui_button_style","pc")
Config.set("ui_text_size","normal")
Menu.open("home")
for _, size in {"small","large","normal"} do
	Config.set("ui_text_size",size)
	for _, screen in {{1280,720},{1920,1080},{3440,1440},{3840,2160}} do
		local w,h = table.unpack(screen)
		m.safe = {x=24,y=18,w=w-48,h=h-36}
		local v = Layout.resolve(m,w,h)
		assert(#v.rows == 8 and not v.scrollbar,"all shortcuts visible at "..size)
		assert(v.x == 24+math.floor(32*(h-36)/1080) and v.y == 18+math.floor(.036*(h-36)))
		assert(v.x+v.w < w*.3 and v.y+v.h < h*.6)
		for _, b in v.targets do
			assert(b.x >= v.x and b.y >= v.y and b.x+b.w <= v.x+v.w+.01 and b.y+b.h <= v.y+v.h+.01,b.id)
			-- The left arrow for long values can lie at the row midpoint.
			-- Check the label and both nested arrows independently.
			local px = if b.prev then b.x+b.pad else b.x+b.w/2
			local hit = v.hit(px,b.y+b.h/2)
			assert(hit == b,"wrong pointer target for " .. b.id .. "/" .. tostring(b.dir))
		end
	end
end
check(Studio.layouts.compact.size[2] == 940,"dynamic heights never modify the shared design spec")
Config.set("cam_input","mkb")
tick(2)
local first = Menu.view().rows[1]
world.cursor_x = (first.next.x+first.next.w/2)/1920
world.cursor_y = (first.next.y+first.next.h/2)/1080
tick()
press(0x01)
local _, browsed = Menu.view()
check(browsed.rows[1].value ~= m.rows[1].value and not browsed.confirm,"mouse hits the docked preset chevron")
local before = Config.get("cam_height")
world.cursor_x,world.cursor_y = (heightTile.x+heightTile.w*.75)/1920,(heightTile.y+12)/1080
tick()
press(0x01)
local _, focused = Menu.view()
check(focused.rows[focused.sel].id == "cam_height" and Config.get("cam_height") == before and not focused.strip,
	"clicking a tile label selects without changing its value")
Menu.begin_preset_name("new")
local modal = Menu.view().modal
check(modal and math.abs(modal.x+modal.w/2-960)<.01 and modal.w > home.w,"naming keyboard remains full size and centered")
press(0x1B)
Menu.close()
Config.set("ui_layout","sidepanel")
Menu.open()
local side = Menu.view()
check(side.x == 200 and side.w == 1520,"Studio Sidepanel retains its own full-size geometry")
Menu.close()
