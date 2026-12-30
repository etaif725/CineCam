-- Draw the actual controls, not just their hit boxes. Exercise both ink
-- directions, the route preview, and a missing texture on the overlay.
local Render = require("cinecam_menu_render")
local images, lines = {}, {}
local missing = false
local turn = "cinecam_ui/cinecam_turn_pair.png"
local road = "cinecam_ui/cinecam_road_pair.png"
local left = "cinecam_ui/cinecam_chevron_left.png"
local right = "cinecam_ui/cinecam_chevron_right.png"
vise.ui.draw_image = function(path,x,y,w,h,r,g,b)
	if missing and (path == turn or path == road) then return false end
	images[path] = images[path] or {}
	table.insert(images[path],{x=x,y=y,w=w,h=h,r=r,g=g,b=b})
	return true
end
vise.ui.draw_line = function(x,y,u,v)
	table.insert(lines,{x=x,y=y,u=u,v=v})
end
local function draw()
	local v,m = Menu.view()
	table.clear(images)
	table.clear(lines)
	Render.draw(v,m)
	return v,m
end
Config.set("arrow_count",4)
Config.set("mission_color","#FF0088")
Config.set("waypoint_color","#00FF88")
for _,style in Config.schema("ui_layout").options do
	Config.set("ui_layout",style)
	for _,theme in Config.schema("ui_theme").options do
		Config.set("ui_theme",theme)
		for _,size in Config.schema("ui_text_size").options do
			Config.set("ui_text_size",size)
			Menu.open("navigation")
			tick(2)
			local v = draw()
			local first = v.rows[1]
			local pair = images[turn][1]
			local id = style.."/"..theme.."/"..size
			check(first.icon.id == "turn_pair" and pair.x == first.icon.x and pair.x+pair.w < first.x+first.pad
				and math.abs(pair.y+pair.h/2-first.y-first.h/2)<.01, id.." centered turn pair")
			check(images[road] and images[right], id.." separate road and tool icons")
			if style == "sidepanel" or style == "blueprint" then
				local hints = images[turn]
				check(#hints == 9 and hints[2].r == 1 and hints[5].g == 0
					and hints[6].r == 0 and hints[9].g == 1,id.." two color previews use four pairs each")
			end
			press(0x28)
			draw()
			local unselected = images[turn][1]
			local dark = style ~= "sidepanel" and style ~= "blueprint"
			-- Compact uses a bright focus gradient.
			local selectedLight = not dark and style ~= "compact"
			check((pair.r > .9) == selectedLight and (unselected.r > .9) == dark,id.." ink contrasts with both backgrounds")
			Menu.open("mission")
			draw()
			check(images[left] and images[right],id.." palette selector has both chevrons")
			Menu.open("home")
			draw()
			check(images[turn] == nil and images[road] == nil,id.." Home has no route controls")
		end
	end
end
Config.set("ui_layout","sidepanel")
Menu.open("navigation")
missing = true
local view = draw()
local icon = view.rows[1].icon
local strokes = 0
for _,line in lines do
	if line.x >= icon.x and line.x < icon.x+icon.w and line.y >= icon.y and line.y < icon.y+icon.h then
		assert(line.u > line.x and math.abs(line.v-icon.y-icon.h/2) < .01)
		strokes += 1
	end
end
check(strokes == 4,"two right-facing chevrons remain while the sprite loads")
Menu.close()
