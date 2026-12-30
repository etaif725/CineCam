-- Two close carriageways double back. The return arm is geometrically nearer.
local cfg = { arrows_enabled = true, road_enabled = true, show_distance = 180 }
local ctx = {
	in_vehicle = true, veh = "car", px = 3.5, py = 40, pz = 30, fx = 0, fy = 1,
	motion = { confident = true, vx = 0, vy = 12, speed = 12 },
}
local function sample(dt)
	Route.tick(dt, ctx, cfg, true)
	return Route.preview()
end
local function folded(start, offset)
	return { { 0, start, 30 }, { 0, 100, 30 }, { 2.5, 103, 30 }, { 5 + offset, 100, 30 }, { 5 + offset, 0, 30 } }
end

for _, step in { 1/30, 1/60, 1/120, 0 } do
	Route.tick(0, { in_vehicle = false }, cfg, true)
	world.routes[0] = folded(0, 0)
	ctx.px, ctx.py = 3.5, 40
	local p = sample(0.01)
	local stable = Route.project(ctx.px, ctx.py, ctx.pz) > 100 and p.progress == 40
	local t, frame = 0, 0
	while t < 2 do
		frame += 1
		local dt = if step > 0 then step elseif frame % 2 == 0 then 0.012 else 0.028
		t += dt
		ctx.px, ctx.py = 3.5 + math.sin(frame) * 0.6, 40 + t * 12
		world.routes[0] = folded(math.floor(t * 12), 0.4 * math.cos(frame))
		p = sample(dt)
		local _, y = Route.point_at(p.progress)
		stable = stable and math.abs(y - ctx.py) < 0.01 and p.remaining > 130 and p.confident
			and p.turn and p.turn.uturn and p.turn.angle < 0 and Route.current().turn.side == "right"
	end
	check(stable, "jitter and trimmed prefixes keep the correct turn and band on the outbound arm at dt=" .. step)
end

ctx.motion.vy, ctx.motion.speed = 0, 0
ctx.px = 3.8
local p = sample(0.25)
check(p.progress < 80 and p.turn.uturn, "a stop keeps the established branch across a refresh")
ctx.motion.vy, ctx.motion.speed = -5, 5
ctx.py -= 1
local reverse = sample(0.05)
check(reverse.progress < p.progress and not reverse.confident, "reverse allows decreasing progress without snapping to the return road")
ctx.fx, ctx.fy = 1, 0
check(sample(0.05).progress < 80, "a slide cannot force a branch change")
ctx.fx, ctx.fy = 0, -1
check(sample(0.05).progress > 100, "a real reversal can win over branch history")

-- Replace the route with one crossing the old branch. The player is stopped.
ctx.motion.vy, ctx.motion.speed = 0, 0
world.routes[0] = { { -60, ctx.py, 30 }, { 80, ctx.py, 30 }, { 80, 10, 30 }, { 4, 10, 30 }, { 4, 100, 30 } }
p = sample(0.25)
check(math.abs(p.progress - 63.8) < 0.01, "replacement at an intersection does not inherit the old branch")
world.routes[0] = { { 0, 0, 30 }, { 0, 100, 30 }, { 0, 140, 36 }, { 0, 0, 36 } }
ctx.px, ctx.pz, ctx.py = 0, 36, 20
ctx.fy, ctx.motion.vy, ctx.motion.speed = 1, 15, 15
p = sample(0.01)
check(p.progress > 200 and not p.confident, "teleport reacquires on the correct level despite opposing motion")
ctx.pz = 30
p = sample(0.01)
check(p.progress == 20 and p.confident, "the lower crossing wins immediately when the road level changes")
