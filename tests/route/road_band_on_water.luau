-- Road band on water
start_on_route()

world.water_z = 30.0
require("cinecam_road").reset()
tick(90)
local wet = shown("road")
local lifted = #wet > 0
local wet_bottom = wet[1] and wet[1].bottom or 0
for _, f in wet do
	lifted = lifted and f.fz > 0.99 and f.bottom >= 30.04 and f.bottom <= 30.15
	wet_bottom = math.min(wet_bottom, f.bottom)
end
check(lifted, string.format("on water the band sits just above the surface (bottom %.2f m)", wet_bottom))
world.ground_z = 10.0 -- seabed under the route
require("cinecam_road").reset()
tick(90)
local seabed = shown("road")
local on_water = #seabed > 0
local seabed_bottom = seabed[1] and seabed[1].bottom or 0
for _, f in seabed do
	on_water = on_water and f.bottom >= 30.04 and f.bottom <= 30.15
	seabed_bottom = math.min(seabed_bottom, f.bottom)
end
check(on_water, string.format("a seabed under the route does not pull the band down (bottom %.2f m)", seabed_bottom))
world.ground_z = 30.0
world.water_z = 24.0 -- water under a road, not the surface the band lies on
require("cinecam_road").reset()
tick(90)
local dry = shown("road")
local on_road = #dry > 0
for _, f in dry do
	on_road = on_road and f.bottom >= world.ground_z and f.bottom <= world.ground_z + 0.06
end
check(on_road, "water under the road leaves the band on the asphalt")
world.water_z = nil
require("cinecam_road").reset()
world.car.x, world.car.y = 0, 40
Arrows.reset()
tick(60)
