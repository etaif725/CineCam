-- Arrows and road band are separate switches
start_on_route()

Config.set("arrows_enabled", false)
tick(60)
check(#shown("arrow") == 0 and #shown("road") >= 18, "arrows off: the road band stays")
Config.set("arrows_enabled", true)
Config.set("road_enabled", false)
tick(120)
check(#shown("road") == 0 and #shown("arrow") == 4, string.format("road band off: the arrows stay (%d shown)", #shown("arrow")))
Config.set("road_enabled", true)
tick(120)
check(#shown("road") >= 18 and #shown("arrow") == 4, "both on together")
local highlight_marks = {}
for _, f in shown() do
	highlight_marks[f.h] = { tick = f.o.highlight_tick, alpha = f.o.alpha }
end
tick(8)
local highlight_again = 0
for _, f in shown() do
	local mark = highlight_marks[f.h]
	if mark ~= nil and mark.alpha == f.o.alpha and (f.o.highlight_tick or 0) > (mark.tick or 0) then
		highlight_again += 1
	end
end
check(highlight_again > 0 and glowing("road", 3, 2, 1) and glowing("arrow", 3, 2, 1), string.format("a steady piece keeps its highlight by submitting it again (%d resubmits)", highlight_again))
Config.set("arrows_enabled", false)
Config.set("road_enabled", false)
tick(30)
world.native_counts = {}
tick(30)
local drew = false
for name in world.native_counts do
	if string.find(name, "GRAPHICS::DRAW_", 1, true) then
		drew = true
	end
end
check(#shown() == 0 and not drew and #world.lights == 0, "both off: neither overlay submits drawings or lights")
check(Route.current().source == nil or Route.preview() ~= nil, "only a preview consumer can keep the hidden route alive")
world.native_counts = nil
Config.set("arrows_enabled", true)
Config.set("road_enabled", true)
world.car.x, world.car.y = 0, 40
Arrows.reset()
tick(60)
