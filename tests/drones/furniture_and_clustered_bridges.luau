-- Drone furniture, clustered bridges and dynamic blend
start_driving()

world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
world.car.x, world.car.y = 0, 0
world.boxes = {}
world.speed = 16
for _, shot in { { "b:fly_drone", "Flying drone" }, { "b:fly_drone_dyn", "Dynamic drone" } } do
	world.car.x, world.car.y = 0, 0
	world.boxes = {}
	Presets.apply(shot[1])
	tick(100)
	local open_h = world.cam.z - world.car.z
	local open_back = world.car.y - world.cam.y
	-- The dynamic drone drifts on its own, so it gets a wider band.
	local drift = if shot[1] == "b:fly_drone_dyn" then 0.9 else 0.0
	-- A street sign over the lane is local, not a deck.
	world.boxes = { { world.car.x - 1.1, world.car.y + 6.0, world.car.z + 4.6, world.car.x + 1.1, world.car.y + 6.35, world.car.z + 5.3 } }
	tick(80)
	check((world.cam.z - world.car.z) > open_h - 0.35 - drift and (world.cam.z - world.car.z) > 1.55, string.format("%s ignores a street sign (%.2f m, was %.2f m)", shot[2], world.cam.z - world.car.z, open_h))
	check(math.abs((world.car.y - world.cam.y) - open_back) < 1.4 + drift * 1.4, string.format("%s does not pull in for a street sign (%.1f m)", shot[2], world.car.y - world.cam.y))
	world.boxes = { { world.car.x - 0.7, world.car.y + 5.4, world.car.z + 5.0, world.car.x + 0.7, world.car.y + 5.7, world.car.z + 6.4 } }
	tick(70)
	check((world.cam.z - world.car.z) > open_h - 0.35 - drift and (world.cam.z - world.car.z) > 1.55, string.format("%s ignores a traffic lamp (%.2f m, was %.2f m)", shot[2], world.cam.z - world.car.z, open_h))
	world.boxes = { { world.car.x + 1.6, world.car.y - open_back * 0.45 - 0.18, world.car.z - 0.2, world.car.x + 1.96, world.car.y - open_back * 0.45 + 0.18, world.car.z + 8.5 } }
	tick(80)
	check(math.abs((world.car.y - world.cam.y) - open_back) < 1.4 + drift * 1.4, string.format("%s does not pull in for a street light pole (%.1f m)", shot[2], world.car.y - world.cam.y))
	check((world.cam.z - world.car.z) > open_h - 1.15 - drift, string.format("%s ignores a street light pole (%.2f m, was %.2f m)", shot[2], world.cam.z - world.car.z, open_h))
	world.boxes = {}
	tick(40)
end
world.car.x, world.car.y = 0, 0
world.boxes = {}
Presets.apply("b:fly_drone")
tick(90)
world.boxes = {
	{ -30, 18, world.car.z + 4.0, 30, 30, world.car.z + 5.6 },
	{ -30, 36, world.car.z + 4.0, 30, 48, world.car.z + 5.6 },
}
local gap_h = math.huge
for _ = 1, 170 do
	world.car.y += 16 / 60
	tick()
	if world.car.y > 31 and world.car.y < 35 then
		gap_h = math.min(gap_h, world.cam.z - world.car.z)
	end
end
check(gap_h < 2.6, string.format("two short decks keep the bridge camera through the gap (%.2f m)", gap_h))
world.boxes = {}
world.speed = 0
tick(80)

world.vmodel, world.vtype, world.boat = "stanier", "car", false
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.boxes = {}
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
world.speed = 0
Presets.apply("b:fly_drone_dyn")
tick(120)
local dyn_slow_back = world.car.y - world.cam.y
local dyn_slow_h = world.cam.z - world.car.z
world.speed = 32
for _ = 1, 200 do
	world.car.y += 32 / 60
	tick()
end
check(world.car.y - world.cam.y > dyn_slow_back + 0.6, string.format("dynamic flying drone opens from the slow car shot (%.1f -> %.1f m)", dyn_slow_back, world.car.y - world.cam.y))
check(world.cam.z - world.car.z > dyn_slow_h + 0.15, string.format("dynamic flying drone lifts from the slow car shot (%.1f -> %.1f m)", dyn_slow_h, world.cam.z - world.car.z))
check(car_in_frame(0.06), string.format("dynamic flying drone keeps the car in the fast shot (%s)", cam_report()))
world.speed = 0
world.vmodel, world.vtype = "carbonrs", "bike"
world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
Presets.apply("b:fly_drone_dyn")
tick(140)
if Presets.active_key() ~= "b:fly_drone_dyn" then
	Presets.apply("b:fly_drone_dyn")
	tick(40)
end
world.speed = 4
for _ = 1, 80 do
	world.car.y += 4 / 60
	tick()
end
local bike_slow_h = world.cam.z - world.car.z
world.speed = 30
for _ = 1, 180 do
	world.car.y += 30 / 60
	tick()
end
check(world.cam.z - world.car.z > bike_slow_h + 0.12, string.format("dynamic flying drone lifts from Rider close toward the top view (%.1f -> %.1f m)", bike_slow_h, world.cam.z - world.car.z))
check(car_in_frame(0.06), string.format("dynamic flying drone keeps the motorcycle in frame (%s)", cam_report()))
world.speed = 18
world.boxes = { { world.car.x - 30, world.car.y + 8, world.car.z + 4.0, world.car.x + 30, world.car.y + 48, world.car.z + 5.6 } }
local dyn_bridge_h = world.cam.z - world.car.z
for _ = 1, 140 do
	world.car.y += 18 / 60
	tick()
	dyn_bridge_h = math.min(dyn_bridge_h, world.cam.z - world.car.z)
end
check(dyn_bridge_h < 4.0 - 0.25, string.format("dynamic flying drone stays under the bridge (%.2f m)", dyn_bridge_h))
world.boxes = {}
world.speed = 0
