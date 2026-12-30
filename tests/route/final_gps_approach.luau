-- Final GPS approach
start_on_route()
local waypoint = world.routes[0]
world.car.y = 0
tick(30)

do
	local straight = { { 0, 0, 30 }, { 0, 100, 30 }, { 0, 100, 30 } }
	world.routes[0] = straight
	tick(60)
	local blue = Config.color("waypoint_color")
	check(glowing("road", 3, 2, 1),
		"the end of the visible band is not a destination")
	world.car.y = 52
	tick(60)
	local mid = Route.current().color
	check(mid[1] > blue[1] + 0.2 and mid[1] < 0.8 and mid[3] > 0.3 and mid[3] < 0.7,
		"waypoint blue blends gradually towards red")
	-- A previous turn can still be fading out when the GPS changes slots.
	-- Its pulse is separate from the retired lamp at the endpoint (0, 100).
	local function no_sign()
		for _, lamp in world.lights do
			if math.abs(lamp[1]) < 1 and math.abs(lamp[2] - 100) < 1 then
				return false
			end
		end
		return draws.lines == 0 and draws.rects == 0 and draws.texts == 0
	end
	check(no_sign() and #shown("road") > 0, "waypoint approach keeps chevrons without a STOP overlay or endpoint light")
	world.car.y = 20
	tick(45)
	local smooth_red, prev_red = true, Route.current().color[1]
	local prev_emission = world.highlight[1]
	for _ = 1, 54 do
		world.car.y += 1.2 -- 72 m/s, from 80 m to 15.2 m remaining
		tick()
		local red = Route.current().color[1]
		smooth_red = smooth_red and red >= prev_red - 0.001 and red - prev_red < 0.04
		local emission = world.highlight[1]
		smooth_red = smooth_red and emission >= prev_emission - 0.001 and emission - prev_emission < 4
		prev_emission = emission
		prev_red = red
	end
	check(smooth_red, "at speed the red fade advances between GPS refreshes without jumps")
	check(no_sign() and #shown("road") > 0 and world.highlight[1] > 12 and world.highlight[3] < 0.1,
		"the final road pieces are red before the car runs out of band")
	for _ = 1, 7 do
		world.car.y += 1.2
		tick()
	end
	check(#shown("road") > 0, "the final pieces keep fading when no more can be laid")
	for _ = 1, 10 do
		world.car.y += 1.2
		tick()
	end
	check(no_sign() and #shown() == 0 and Route.current().source == nil,
		"a GPS slot left active after arrival leaves no chevrons behind")
	world.car.y = 93
	tick(60)
	check(#shown() == 0 and Route.current().source == nil, "backing up does not resurrect a completed waypoint")
	world.routes[0] = nil
	tick(20)
	world.routes[0] = straight
	world.fwd.x, world.fwd.y = 0.6, 0.8
	tick(45)
	check(#shown("road") > 0, "a short diagonal approach still has a final road chevron")
	world.fwd.x, world.fwd.y = 0, 1
	world.car.y = 52
	world.routes[0] = { { 0, 0, 30 }, { 0, 100, 30 }, { 0, 0, 0 } }
	tick(75)
	check(glowing("road", 3, 2, 1), "invalid GPS tail cannot trigger arrival")
	local capped = table.create(401, { 0, 100, 30 })
	capped[1], capped[401] = { 0, 0, 30 }, { 0, 500, 30 }
	world.routes[0] = capped
	tick(20)
	check(Route.current().remaining == math.huge, "the 400-point read cap is not a destination")
	world.routes[0] = { { 0, 0, 30 }, { 0, 200, 30 }, { 8, 200, 30 }, { 8, 80, 30 } }
	tick(20)
	check(Route.current().remaining > 200 and glowing("road", 3, 2, 1), "passing near the destination on a loop stays blue")
	world.routes[0], world.routes[2] = nil, straight
	world.car.y = 85
	tick(90)
	check(no_sign() and #shown("road") > 0 and Arrows.color()[3] < 0.1, "mission approach keeps red chevrons without an overlay or endpoint light")
	Config.set("road_enabled", false)
	tick(2)
	check(no_sign() and #shown("road") == 0, "turn arrows alone add no endpoint sign")
	Config.set("arrows_enabled", false)
	tick()
	check(no_sign() and #shown() == 0, "both GPS switches off clear visible guidance immediately")
	Config.set("road_enabled", true)
	tick(20)
	check(no_sign() and #shown("road") > 0, "road band alone keeps the final chevrons")
	Config.set("arrows_enabled", true)
	world.cutscene = true
	tick()
	check(#shown() == 0 and no_sign(), "the final chevrons disappear on the first cutscene frame")
	world.cutscene = false
	tick(150)
	check(#shown("road") > 0 and no_sign(), "only the road chevrons return with gameplay")
	-- The mission disappears a few metres early. Another GPS slot passes right
	-- through the car, but was never the destination on the minimap.
	world.routes[3] = { { 0, 85, 30 }, { 0, 200, 30 }, { 100, 200, 30 } }
	world.routes[2] = nil
	tick(120)
	check(#shown() == 0 and Route.current().source == nil,
		"mission completion clears the road instead of switching to another nearby slot")
	world.routes[3][1] = { 0, 90, 30 }
	world.routes[3][3] = { 101, 201, 30 }
	tick(60)
	check(#shown() == 0, "a refreshed start and slight endpoint jitter do not revive stale arrows")
	world.routes[3] = { { 0, 85, 30 }, { 0, 200, 30 }, { -100, 200, 30 } }
	tick(120)
	check(Route.current().slot == 3 and #shown("road") > 0 and #shown("arrow") > 0,
		"a new mission destination in the same slot restores guidance")
	world.routes[3] = nil
	tick(20)
	check(#shown() == 0, "clearing a route removes standing arrows without the missed-turn delay")
	world.routes[0] = straight
	world.routes[1] = { { 0, 85, 30 }, { 0, 210, 30 } }
	tick(40)
	check(Route.current().slot == 0 and #shown("road") > 0, "the waypoint owns the approach before arrival")
	world.routes[0] = nil
	tick(45)
	check(Route.current().source == nil and #shown() == 0, "early waypoint auto-clear never falls through to a stale mission")
	world.routes[0] = straight
	tick(40)
	check(Route.current().slot == 0 and #shown("road") > 0, "setting the same waypoint again starts a new trip")
	world.car.y = 100
	world.routes[0] = nil
	tick()
	check(#shown() == 0 and Route.current().source == nil,
		"the exact waypoint arrival frame clears all GPS visuals")
	tick(120)
	check(#shown() == 0 and Route.current().source == nil, "a nearby mission slot cannot take over after waypoint arrival")
	world.routes[1] = nil
	tick(20)
	world.car.y = 85
	world.routes[1] = straight
	tick(50)
	world.car.y = 100
	tick(45)
	check(#shown() == 0 and Route.current().source == nil,
		"a mission left active at its endpoint stays finished")
	world.routes[1] = nil
	world.car.y = 0
	Arrows.reset()
end

world.routes[0] = waypoint
tick(30)
check(Route.current().source == "waypoint", "back to the waypoint")

world.routes[0] = { { 0, 0, 30 }, { 0, 100, 30 } }
world.car.y, world.car.z = 100, 36
tick(30)
check(Route.current().source == "waypoint" and Route.current().remaining == math.huge,
	"passing directly over the destination never triggers arrival")
world.car.z = 30
tick(2)
check(Route.current().source == nil and Route.current().ignored == "arrived", "arrival requires the destination road level")
