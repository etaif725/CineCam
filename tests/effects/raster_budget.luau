-- Raster budget on a close turn
start_on_route()

local row_cap, work_cap = Raster.budget()
Arrows.reset()
Config.set("cam_distance", 4)
Config.set("cam_height", 1.83)
Config.set("cam_fov", 80)
Config.set("arrow_count", 4)
Config.set("chevron_size", 2)
Config.set("glow", 2)
Config.set("hide_distance", 0)
Config.set("fade_distance", 8)
world.car.x, world.car.y, world.car.z = 0, 70, 30
world.fwd.x, world.fwd.y = 0, 1
world.boxes = { { -1.2, 100, 0, 1.2, 104, 80 } }
world.routes[0] = l_route(30, true)
tick(90)
local peak_rows, peak_work, peak_shown, peak_lights = 0, 0, 0, 0
for _ = 1, 120 do
	world.car.y += 0.3
	tick()
	local rows, work = Raster.fill_stats()
	peak_rows = math.max(peak_rows, rows)
	peak_work = math.max(peak_work, work)
	peak_shown = math.max(peak_shown, #shown("arrow"))
	peak_lights = math.max(peak_lights, #world.lights)
end
check(peak_shown == 8, string.format("close max arrows still show (%d chevrons)", peak_shown))
check(peak_rows == 0 and peak_work == 0,
	string.format("close max arrows never fill overlay spans (%d/%d rows, %d/%d edge tests)", peak_rows, row_cap, peak_work, work_cap))
check(peak_lights == 1, string.format("even four pairs share one moving light (%d)", peak_lights))
check(world.object_count <= 32, string.format("the pool stays capped with the road band on too (%d objects made)", world.object_count))
check(draws.nan == 0, "close arrows draw no NaN")
world.boxes = {}
Config.set("cam_distance", 7.5)
Config.set("cam_height", 1.9)
Config.set("cam_pitch", -6)
Config.set("cam_fov", 50)
Config.set("cam_smoothing", 2.5)
Config.set("fx_strength", 1.5)
Config.set("drift_freedom", 0.85)
Config.set("arrow_count", 2)
Config.set("chevron_size", 1)
Config.set("glow", 1)
Config.set("hide_distance", 15)
Config.set("fade_distance", 30)
Arrows.reset()
world.car.x, world.car.y, world.car.z = 0, 40, 30
world.fwd.x, world.fwd.y = 0, 1
world.routes[0] = l_route(30, true)
tick(30)
