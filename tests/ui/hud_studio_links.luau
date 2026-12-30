-- HUD Studio links share one list with the controls: same size, same arrow column, no overlap.
local Layout = require("cinecam_menu_layout")
start_driving("auto")
Config.set("ui_reduce_motion", true)
for _, lang in { "en", "de", "ru" } do
	Config.set("ui_lang", lang)
	for _, size in { "small", "normal", "large" } do
		Config.set("ui_text_size", size)
		for _, layout in Config.schema("ui_layout").options do
			Config.set("ui_layout", layout)
			Menu.open("hud")
			tick(3)
			local v, m = Menu.view()
			local links, clean, height, last = 0, true, nil, nil
			local arrows = {}
			for _, b in v.rows do
				local row = m.rows[b.index]
				local column = math.floor(b.x + 0.5)
				if b.next then arrows[column] = b.next.x + b.next.w / 2 end
				height = height or b.h
				if (v.columns or 1) == 1 and last and b.y < last - 0.01 then clean = false end
				last = b.y + b.h
				if row.kind == "page" then
					links += 1
					local name = Layout.measure(v, row.label, "bold", b.size)
					local arrow = arrows[column]
					if b.tool or math.abs(b.h - height) > 0.01 or b.x + b.pad + name > b.labelEnd + 0.01
						or arrow and math.abs(b.arrowX + 12 * v.scale - arrow) > 0.5
						or b.summary and b.summary.x + b.summary.w > b.arrowX then clean = false end
				end
			end
			local where = lang .. " " .. size .. " " .. layout
			check(clean and (links == 4 or v.scrollbar ~= nil), where .. " lines its links up with the controls")
			local bottom = v.rows[#v.rows]
			check(bottom.y + bottom.h <= v.y + v.spec.footer[2] * v.scale + 0.01, where .. " keeps the links above the footer")
			Menu.close()
			tick(2)
		end
	end
end
