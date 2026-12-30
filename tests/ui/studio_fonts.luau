-- 4K Picture page with only three free VISE font slots. A nonzero handle
-- that is not ready yet would also draw at the host's tiny default size.
local Hud = require("cinecam_hud")
local Layout = require("cinecam_menu_layout")
local pool, printed = {}, {}
local ready, depth, attempts = false, 0, 0
vise.ui.viewport_size = function() return 3840,2160 end
vise.ui.load_font = function(path,px)
	attempts += 1
	if #pool == 3 then return nil end
	table.insert(pool,{path=path,px=px})
	return #pool
end
vise.ui.push_font = function(id)
	if not ready or not pool[id] then return false end
	depth += 1
	return true
end
vise.ui.pop_font = function() depth -= 1 end
vise.ui.measure_text = function() return 0,0 end
vise.ui.draw_text = function(x,y,str,r,g,b,a,id)
	assert(ready and pool[id],"default or pending font used for "..str)
	table.insert(printed,{x=x,y=y,text=str,px=pool[id].px})
end
Config.set("ui_layout","sidepanel")
Config.set("ui_text_size","normal")
Menu.open("picture")
Menu.view()
check(attempts == 0,"pointer layout cannot consume overlay font slots")
tick(2)
check(#printed == 0 and #pool == 3,"pending faces wait for atlas upload")
ready = true
tick(16)
local settled = attempts
table.clear(printed)
Menu.draw()
check(depth == 0 and attempts == settled,"readiness probes are balanced and failed requests stop")
local view,model = Menu.view()
local title,context,smallest = nil,nil,math.huge
for _, p in printed do
	smallest = math.min(smallest,p.px)
	if p.text == model.title and p.x > view.x + 600 then title = p.px end
	if p.text == model.context then context = p.px end
end
check(not Hud.sprites() and title == 92 and context == 48 and smallest >= 48,"4K header and context retain readable sizes")
for _, b in view.rows do
	local label
	for _, p in printed do
		if p.y >= b.y and p.y < b.y+b.h and p.x >= b.x and p.x < (b.labelEnd or b.x+b.w)
			and p.text == model.rows[b.index].label then label=p break end
	end
	check(label and label.px == 48 and (if b.tool then label.y+label.px <= b.y+b.h else math.abs(label.y+label.px/2-b.y-b.h/2) <= 1),
		"4K label is full-size and centered: " .. b.id)
end
local _,h,id = Layout.measure(view,"Color temperature","regular",24)
check(pool[id].px == h and h == 48,"measurement and actual draw handle use the same pixel size")
Menu.close()
