-- Road band: the route on the road, the whole way
start_on_route()

world.fwd.x, world.fwd.y = 0, 1
require("cinecam_road").reset() -- pieces laid during the jitter tests stay where they were put
tick(150)
local function on_l_route(f): boolean
	return (math.abs(f.x) < 0.3 and f.y <= 120.3) or (math.abs(f.y - 120) < 0.3 and f.x <= 0.3)
end
local band = shown("road")
check(#band >= 18 and #band <= 24, string.format("the band lies along the route ahead (%d pieces)", #band))
local nearest, see_through = math.huge, 0
for _, f in band do
	nearest = math.min(nearest, f.y - world.car.y)
	if f.o.alpha < 255 then
		see_through += 1
	end
end
check(nearest >= 8, string.format("the band starts a few car lengths ahead (%.1f m)", nearest))
check(Config.get("road_opacity") == 1 and see_through == 0,
	string.format("every settled piece is solid, never dithered (%d see-through)", see_through))
local flat, along_route, ahead, tips = true, true, true, true
for _, f in band do
	flat = flat and f.fz > 0.99 and f.bottom >= world.ground_z and f.bottom <= world.ground_z + 0.06
	along_route = along_route and on_l_route(f)
	ahead = ahead and (f.y > world.car.y or f.x < -1.0)
	local north = math.abs(f.x) < 0.3 and f.y < 117
	local west = f.x < -3
	tips = tips and ((north and f.ty > 0.99) or (west and f.tx < -0.99) or not (north or west))
end
check(flat, "every piece lies flat on the asphalt, just above it")
check(along_route and tips, "the pieces follow the route, tips along it")
check(ahead, "the band starts just ahead of the car")
check(#world.lights <= Config.get("arrow_count"), "the band adds no lights")

local laid = {}
for _, f in band do
	laid[f.h] = { moves = f.o.moves, x = f.o.x, y = f.o.y }
end
tick(60) -- four route refreshes of the same route
local kept = true
for h, l in laid do
	kept = kept and obj(h) ~= nil and obj(h).moves == l.moves
end
check(kept, "route refreshes leave the band where it is")
for _ = 1, 50 do
	world.car.y += 0.2 -- 10 m forward
	tick()
end
local stayed, gone_behind = 0, true
for _, f in shown("road") do
	local l = laid[f.h]
	if l ~= nil and f.o.moves == l.moves then
		stayed += 1
	end
	gone_behind = gone_behind and (f.y > world.car.y or f.x < -1.0)
end
check(stayed >= 15, string.format("driving on keeps the pieces still ahead in place (%d stayed)", stayed))
check(gone_behind, "pieces the car has passed are picked up")
-- High speed used to delete the near piece at full brightness, because the band is laid out
-- every frame and the piece was dropped the moment the car reached it.
local near_y, near_h = math.huge, nil
for _, f in shown("road") do
	if f.o.alpha >= 250 and f.y < near_y then
		near_y, near_h = f.y, f.h
	end
end
local saved_y = world.car.y
world.car.y = near_y - 9
tick()
local fade_from = if near_h ~= nil and obj(near_h) ~= nil then obj(near_h).alpha else 0
for _ = 1, 10 do
	world.car.y += 1.2
	tick()
end
local still = near_h ~= nil and obj(near_h) ~= nil and obj(near_h).visible
local fade_mid = if still then obj(near_h).alpha else 0
check(fade_from >= 250 and (not still or fade_mid >= 250),
	string.format("the piece in front stays solid until it is gone (alpha %d -> %d, still there %s)", fade_from, fade_mid, tostring(still)))
world.car.y = saved_y
tick(5)
check(#shown("road") >= 18, string.format("and new ones are laid at the far end (%d)", #shown("road")))
local far_solid = true
for _, f in shown("road") do
	far_solid = far_solid and f.o.alpha >= 250
end
check(far_solid, "new pieces stay solid at any distance")
