-- Gentle curve is not a turn
start_on_route()

world.car.x, world.car.y = 0, 0
local curve = {}
for i = 0, 40 do
	local a = math.rad(30) * i / 40 -- 30 degrees over 200 m
	table.insert(curve, { -math.sin(a) * 380 + 0, math.sin(a) * 0 + i * 5, 30 })
end
world.routes[0] = curve
tick(30)
check(Route.current().turn == nil, "a 30 degree sweep over 200 m shows no arrows")
