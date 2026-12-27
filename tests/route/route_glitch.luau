-- Stability: a one-refresh glitch does not switch turns
start_on_route()
local base_route = l_route(30, true)

local glitch = {}
for i = 0, 8 do
	table.insert(glitch, { 0, i * 8, 30 })
end
for i = 1, 10 do
	table.insert(glitch, { i * 8, 64, 30 }) -- a right turn at y = 64 that is not real
end
world.routes[0] = glitch
tick(15)
world.routes[0] = base_route
tick(45)
check(track.side == "left" and not track.switching and math.abs(track.y - 120) < 4, "glitch ignored, the real left turn stays")
