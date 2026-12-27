-- A mission slot the car is nowhere near is left over, not a route
start_on_route()
world.routes[0] = nil
world.routes[2] = l_route(30, false)
tick(60)
local state

local stale = l_route(30, true)
for _, p in stale do
	p[1] += 600
end
world.routes[1] = stale
tick(30)
state = Route.current()
check(state.source == "mission" and state.slot == 2, "a left-over route in slot 1 does not hide the live one in slot 2: " .. Route.status())
world.routes[2] = nil
tick(180)
state = Route.current()
check(state.source == nil, "with only a left-over mission route there is no route: " .. Route.status())
check(string.find(Route.status(), "slot 1", 1, true) ~= nil, "the status says which slot was ignored: " .. Route.status())
check(#shown("arrow") == 0 and not Arrows.state().active, "and no arrows: " .. Arrows.status())
world.routes[1] = nil
