-- Stability: route jitter does not reset the arrows
start_on_route()

local base_route = l_route(30, true)
local min_alpha, resets = math.huge, 0
local matched = true
local last_vis = track.vis
local placed = {}
for _, f in shown("arrow") do
	placed[f.h] = f.o.moves
end
for frame = 1, 240 do
	if frame % 15 == 0 then
		local jittered = {}
		for _, p in base_route do
			table.insert(jittered, { p[1] + (math.random() - 0.5) * 2, p[2] + (math.random() - 0.5) * 2, p[3] })
		end
		world.routes[0] = jittered
	end
	tick()
	local route = Route.current()
	matched = matched and math.abs(route.s - world.car.y) < 4 and route.turn ~= nil and route.turn.side == "left"
	min_alpha = math.min(min_alpha, track.alpha)
	if track.vis < last_vis - 0.2 then
		resets += 1
	end
	last_vis = track.vis
end
check(matched, "routine GPS jitter keeps the matched progress and left turn")
check(resets == 0 and min_alpha > 0.6 * Config.get("arrow_opacity"),
	string.format("arrows hold steady under 1 m route jitter (min alpha %.2f, resets %d)", min_alpha, resets))
local unmoved, n_placed = true, 0
for h, moves in placed do
	n_placed += 1
	unmoved = unmoved and obj(h) ~= nil and obj(h).moves == moves
end
check(n_placed == 4 and unmoved, string.format("the jitter never moves a placed chevron (%d checked)", n_placed))
world.routes[0] = base_route
