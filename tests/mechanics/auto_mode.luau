-- Auto mode
start_on_route("auto")
world.in_vehicle = false
tick(40)
local made = world.object_count

world.in_vehicle = true
tick(10)
check(world.cam.exists and world.cam.rendering, "auto mode starts the CineCam view on entry")
Config.set("arrows_enabled", true)
world.routes[0] = l_route(30, true)
world.car.x, world.car.y, world.car.z = 0, 40, 30
world.fwd.x, world.fwd.y = 0, 1
tick(150)
check(#shown("arrow") == 4 and #shown("road") >= 18 and world.object_count == made,
	string.format("the next drive reuses the same objects (%d made, %d before)", world.object_count, made))

for _, f in shown() do
	f.o.visible, f.o.highlight = false, false
end
tick(100)
check(#shown("arrow") == 4 and #shown("road") >= 18 and world.object_count == made,
	"game-side visibility resets recover without spawning extra props")

-- Simulate the engine streaming the entire pool out with a route still active.
table.clear(world.objects)
tick(230)
check(#shown("arrow") == 4 and #shown("road") >= 18 and require("cinecam_props").count() <= 32,
	"both the standing arrows and road band reacquire missing objects without a route change")
