-- A consumer can request a road preview without creating navigation objects.
local ctx = {
	in_vehicle = true, veh = "car", px = 0, py = 40, pz = 30, fx = 0, fy = 1,
	motion = { confident = true, vx = 0, vy = 20, speed = 20 },
}
local cfg = { show_distance = 30, road_enabled = false, arrows_enabled = false }
local point = "PATH::_GET_POINT_OF_ROUTE_IN_GPS_SLOT"
local function sample(dt)
	Route.tick(dt, ctx, cfg, true)
	return Route.preview()
end

world.routes[0] = l_route(30, true)
world.native_counts = {}
Route.tick(0.01, ctx, cfg, false)
check(next(world.native_counts) == nil and Route.preview() == nil, "no consumers, no GPS calls")
local p = sample(0.01)
check(p.fresh and p.confident and p.complete and p.source == "waypoint" and p.destination.x == -120,
	"the hidden waypoint has a reliable endpoint")
check(table.isfrozen(p) and table.isfrozen(p.turn) and table.isfrozen(p.destination) and Route.preview() == p,
	"all consumers share an immutable snapshot")
check(p.turn.angle == 90 and p.turn.ay == 1 and p.turn.ex == -1 and math.abs(p.turn.eta - 4) < 0.1,
	"entry and exit vectors, signed angle and ETA survive a short arrow range")
local identical = true
for i = 1, 4 do
	cfg.arrows_enabled, cfg.road_enabled = i % 2 == 0, i >= 3
	cfg.show_distance = if i % 2 == 0 then 500 else 30
	ctx.py += 1
	local next_p = sample(0.05)
	identical = identical and next_p.progress == 40 + i and next_p.remaining == 200 - i
		and next_p.turn.ahead == p.turn.ahead - i and math.abs(next_p.turn.eta - (p.turn.eta - i / 20)) < 0.001
		and math.abs(next_p.age - i * 0.05) < 0.001
end
check(identical and p.progress == 40 and world.native_counts[point] == #world.routes[0],
	"all overlay combinations update progress between reads without another scan or mutating the old snapshot")
ctx.motion.vy, ctx.motion.speed = 0, 0
check(sample(0.01).turn.eta == math.huge, "no turn time at a stop")
ctx.motion.vy, ctx.motion.speed = 20, 20
ctx.motion.confident = false
check(not sample(0.01).confident and Route.preview().turn == nil, "unreliable motion cannot predict a turn")
ctx.motion.confident = true
ctx.px = 10
check(not sample(0.01).confident and Route.preview().remaining == math.huge, "off-route guidance is untrusted")
ctx.px, ctx.pz = 0, 36
check(not sample(0.01).confident and Route.preview().turn == nil, "the road underneath is untrusted")
ctx.pz = 30
world.routes[0] = l_route(30, false)
p = sample(0.25)
check(p.turn.angle == -90 and p.destination.x == 120, "replacement destination changes the prediction on the next read")
world.routes[0][8] = { 0, 0, 0 }
p = sample(0.25)
check(not p.fresh and not p.confident and not p.complete and not p.turn, "a missing interior point cannot bridge a false turn")
world.routes[0] = nil
check(sample(0.25) == nil, "GPS loss clears the prediction")
world.routes[2] = l_route(30, true)
p = sample(0.25)
check(p.source == "mission" and p.fresh and p.turn.angle > 0, "a live mission reacquires normally")
ctx.veh = "replacement"
world.routes[2] = nil
check(sample(0.01) == nil, "a different car cannot inherit the previous route")

local long = l_route(30, true)
for i = #long + 1, 430 do
	long[i] = { -8 * (i - 16), 120, 30 }
end
world.routes[0] = long
world.native_counts = {}
p = sample(0.25)
check(p.fresh and p.confident and not p.complete and p.remaining == math.huge and p.turn.angle > 0
	and p.destination.x == long[430][1] and world.native_counts[point] == 401,
	"one extra endpoint read identifies a long route without treating the cap as arrival")
long[430] = { 0, 0, 0 }
p = sample(0.25)
check(not p.confident and not p.destination and not p.turn, "an unreadable endpoint never falls back to the cap")
world.native_counts = nil

ctx.veh = "parked"
ctx.motion = { confident = false, speed = 0, vx = 0, vy = 0 }
world.routes[0] = l_route(30, true)
check(not sample(0.01).confident, "a new vehicle needs a confirmed sample")
for _ = 1, 16 do
	Route.tick(1/60, ctx, {}, false)
end
p = sample(0.01)
check(p.confident and p.turn.eta == math.huge and p.remaining == 196,
	"a stationary consumer can start with a matched road and no travel direction")
ctx.motion = nil
check(not sample(0.01).confident, "a missing motion sample is not a confirmed stop")
ctx.pz = nil
check(sample(0.01) == nil, "missing elevation invalidates the match immediately")
