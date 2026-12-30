-- Loop ramp: arrows fade once the turn starts and do not repeat
start_on_route()

-- North 60 m, a 270 deg left loop of radius 20 m climbing 6 m, then east over the approach.
local loop = {}
for i = 0, 12 do
	table.insert(loop, { 0, i * 5, 30 })
end
for i = 1, 54 do
	local a = math.rad(i * 5)
	table.insert(loop, { -20 + 20 * math.cos(a), 60 + 20 * math.sin(a), 30 + 6 * i / 54 })
end
for i = 1, 16 do
	table.insert(loop, { -20 + i * 5, 40, 36 })
end
check(Config.get("arrows_enabled") == true, "arrows stay on before the loop")
world.routes[0] = loop
world.car.x, world.car.y, world.car.z = 0, -60, 30
world.fwd.x, world.fwd.y = 0, 1
tick(30)
local shown_before = 0
for _ = 1, 150 do -- drive up to the loop at 12 m/s
	world.car.y += 12 / 60
	tick()
	shown_before = math.max(shown_before, track.alpha)
end
check(shown_before > 0.5, string.format("arrows shown before the loop (peak alpha %.2f)", shown_before))
-- Drive the loop itself.
local s_into, max_inside, inside_frames = 0, 0, 0
local done_at: number? = nil
local path = {}
for i = 13, 13 + 54 do
	table.insert(path, loop[i])
end
for k = 1, #path - 1 do
	local a, b = path[k], path[k + 1]
	local seg = math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
	local steps = math.max(1, math.floor(seg / (12 / 60)))
	for step = 1, steps do
		local t = step / steps
		world.car.x, world.car.y, world.car.z = a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t
		world.fwd.x, world.fwd.y = (b[1] - a[1]) / seg, (b[2] - a[2]) / seg
		s_into += seg / steps
		tick()
		if track.done and done_at == nil then
			done_at = s_into
		end
		if s_into > 15 then
			inside_frames += 1
			max_inside = math.max(max_inside, track.alpha)
		end
	end
end
check(done_at ~= nil and (done_at :: number) < 12, string.format("turn marked as begun %.1f m into the loop", done_at or -1))
check(inside_frames > 100 and max_inside < 0.02,
	string.format("no arrows anywhere inside the loop after the first 15 m (max alpha %.3f over %d frames)", max_inside, inside_frames))
-- Exit over the approach (the overpass crosses it 6 m higher).
local max_exit, upper = 0, true
for _ = 1, 300 do
	world.car.x += 12 / 60
	world.fwd.x, world.fwd.y = 1, 0
	tick()
	if math.abs(world.car.x) < 5 then
		upper = upper and Route.current().s > 150 and Route.current().turn == nil
	end
	max_exit = math.max(max_exit, track.alpha)
end
check(upper, "the overpass never jumps to the approach below or reports its turn")
check(max_exit < 0.05, string.format("no repeat on the exit or over the overpass (max alpha %.2f)", max_exit))
world.fwd.x, world.fwd.y = 0, 1
world.car.x, world.car.y, world.car.z = 0, 40, 30
world.routes[0] = l_route(30, true)
tick(60)
