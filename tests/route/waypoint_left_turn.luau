-- Waypoint route, left turn
start_driving()

Config.set("arrows_enabled", true)
world.routes[0] = l_route(30, true)
tick(30)
local state = Route.current()
check(state.source == "waypoint" and state.slot == 0, "waypoint route read from slot 0: " .. Route.status())
check(state.turn ~= nil and state.turn.side == "left", "left turn detected")
if state.turn then
	check(math.abs(state.turn.y - 120) < 6, string.format("turn located at the corner (y %.1f)", state.turn.y))
	check(math.abs(state.turn.angle - 90) < 15, string.format("turn angle about 90 deg (%.1f)", state.turn.angle))
end
if state.turn then
	check(math.abs(state.turn.cx) < 1.5 and math.abs(state.turn.cy - 120) < 1.5,
		string.format("the corner is where the approach meets the exit (%.1f, %.1f)", state.turn.cx, state.turn.cy))
end
tick(120)
local arrows_now = shown("arrow")
check(#arrows_now == Config.get("arrow_count") * 2, string.format("each arrow is two chevrons, standing in the world as objects (%d shown)", #arrows_now))
check(world.object_count <= 32, string.format("the object pool stays capped (%d made)", world.object_count))
local all_frozen = true
for _, o in world.objects do
	all_frozen = all_frozen and o.frozen and not o.collision
end
check(all_frozen, "objects are frozen and have no collision")
check_turn_lights("waypoint blue", 90, 200, 250)
Config.set("glow", 0)
local dark = true
for _ = 1, 72 do
	tick()
	dark = dark and #world.lights == 0
end
check(dark and glowing("arrow", 3, 2, 1), "Glow off removes every face light but keeps the coloured chevrons")
Config.reset("glow")
local rows, work = Raster.fill_stats()
check(rows == 0 and work == 0 and draws.rects == 0, "the arrows draw nothing on the overlay")
check(world.slot_violations == 0, "no GPS slot outside 0..3 was touched")
