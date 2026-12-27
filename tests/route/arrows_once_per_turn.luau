-- Once per turn: pinned in place, gone before the turn
start_on_route()
world.routes[0] = nil
tick(60)
Arrows.reset()

local function corner_route(jitter: number)
	local pts = {}
	for i = 0, 25 do
		table.insert(pts, { (math.random() - 0.5) * jitter, i * 8 + (math.random() - 0.5) * jitter, 30 })
	end
	for i = 1, 15 do
		table.insert(pts, { i * 8 + (math.random() - 0.5) * jitter, 200 + (math.random() - 0.5) * jitter, 30 })
	end
	return pts
end
world.routes[0] = corner_route(0)
world.car.x, world.car.y = 0, 100
world.fwd.x, world.fwd.y = 0, 1
tick(60)
local pin_x, pin_y = track.x, track.y
local max_shift, alpha_far, alpha_near = 0, 0, 0
local frame = 0
while world.car.y < 199 do
	frame += 1
	if frame % 15 == 0 then
		world.routes[0] = corner_route(2) -- the route wobbles by up to 1 m every refresh
	end
	world.car.y += 12 / 60
	tick()
	if track.active then
		max_shift = math.max(max_shift, math.sqrt((track.x - pin_x) ^ 2 + (track.y - pin_y) ^ 2))
	end
	local d = 200 - world.car.y
	if d > 40 and d < 60 then
		alpha_far = math.max(alpha_far, track.alpha)
	elseif d <= 15 then
		alpha_near = math.max(alpha_near, track.alpha)
	end
end
check(max_shift < 0.001, string.format("arrows stay pinned while the route wobbles (moved %.3f m)", max_shift))
check(alpha_far > 0.6, string.format("shown on the approach (alpha %.2f)", alpha_far))
check(alpha_near < 0.02, string.format("gone before the turn: nothing within 15 m of it (max alpha %.3f)", alpha_near))
local alpha_after = 0
world.fwd.x, world.fwd.y = 1, 0
for _ = 1, 120 do
	world.car.x += 12 / 60
	tick()
	alpha_after = math.max(alpha_after, track.alpha)
end
world.fwd.x, world.fwd.y = 0, 1
world.car.x, world.car.y = 0, 150 -- back on the approach, 50 m out
tick(90)
alpha_after = math.max(alpha_after, track.alpha)
check(alpha_after < 0.02, string.format("never shown again during, after, or on a second approach (max alpha %.3f)", alpha_after))
world.routes[0] = l_route(30, true)
world.car.x, world.car.y = 0, 40
Arrows.reset()
tick(60)
