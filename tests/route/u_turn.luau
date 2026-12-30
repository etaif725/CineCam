-- U-turn
start_on_route()

local u = {}
for i = 0, 12 do
	table.insert(u, { 0, i * 8, 30 })
end
table.insert(u, { -5, 100, 30 })
for i = 12, 0, -1 do
	table.insert(u, { -10, i * 8, 30 })
end
world.routes[0] = u
tick(30)
local ut = Route.current().turn
check(ut ~= nil and ut.uturn == true and ut.side == "left", "U-turn detected to the left: " .. Arrows.status())
Arrows.reset()
tick(120)
local sign = shown("arrow")
table.sort(sign, function(a, b)
	return a.x > b.x
end)
local n_sign = #sign
local u_shape = n_sign == 4
if u_shape then
	local first, last = sign[1], sign[n_sign]
	u_shape = first.tz > 0.3 and last.tz < -0.3 -- rising on the right, falling on the left
		and math.abs(first.bottom - last.bottom) < 0.01
		and math.abs(first.bottom - world.ground_z - 2.6) < 0.05
	for i, f in sign do
		u_shape = u_shape and f.tx < -0.3 and (i == 1 or f.tz < sign[i - 1].tz) -- over to the west, turning down
	end
	u_shape = u_shape and sign[2].bottom > first.bottom + 0.2 and sign[3].bottom > last.bottom + 0.2
	-- every face looks back down the approach, and the sign stands in one upright plane
	local plane = first.x * first.fx + first.y * first.fy
	for _, f in sign do
		u_shape = u_shape and f.fy < -0.9 and math.abs(f.fx - first.fx) < 1e-3 and math.abs(f.fz) < 1e-3
			and math.abs(f.x * first.fx + f.y * first.fy - plane) < 0.01
	end
end
check(u_shape, string.format("a U-turn arcs its two arrows over the top, rising then falling to the left (%d chevrons): %s", n_sign, Arrows.status()))
Config.set("arrow_count", 1)
tick(5)
local one = shown("arrow")
table.sort(one, function(a, b)
	return a.x > b.x
end)
check(#one == 2 and one[1].tx < -0.9 and one[2].tx < -0.9 and one[1].tz > 0 and one[2].tz < 0,
	string.format("one arrow on a U-turn sits at the top of the arc, pointing over (%d chevrons)", #one))
Config.reset("arrow_count")

local last = 0
local follows = true
for i = 11, #u do
	local a, b = u[i - 1], u[i]
	local dx, dy = b[1] - a[1], b[2] - a[2]
	local len = math.sqrt(dx * dx + dy * dy)
	local ctx = {
		in_vehicle = true, veh = "hairpin", px = b[1], py = b[2], pz = b[3], fx = dx / len, fy = dy / len,
		motion = { confident = true, speed = len, vx = dx, vy = dy },
	}
	Route.tick(0.1, ctx, Config.values, true)
	local p = Route.preview()
	if i < #u then
		follows = follows and p ~= nil and p.progress > last and (last == 0 or p.progress - last <= 8.01)
		last = p and p.progress or last
	else
		follows = follows and p == nil and Route.current().ignored == "arrived"
	end
end
check(follows, "the real U-turn follows both arms and finishes only at the end of the return road")
