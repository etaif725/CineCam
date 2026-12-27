-- Your waypoint wins over a mission route
start_on_route()
local state

world.routes[2] = l_route(30, false)
tick(30)
state = Route.current()
check(state.source == "waypoint" and state.slot == 0, "a mission route in slot 2 does not take over your waypoint: " .. Route.status())
check(state.turn ~= nil and state.turn.side == "left", "the arrows stay on your waypoint's left turn")
local waypoint = world.routes[0]
world.routes[0] = nil -- no waypoint set
tick(30)
state = Route.current()
check(state.source == "mission" and state.slot == 2, "without a waypoint the mission route is used: " .. Route.status())
check(state.turn ~= nil and state.turn.side == "right", "right turn on the mission route")
tick(150) -- let the replacement row finish its startup flicker
check_turn_lights("mission pink", 255, 105, 180)
