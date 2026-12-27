-- Drone tunnel shot
start_driving()

local function tunnel_shot(key: string, label: string, roof_max: number)
	world.boxes = {}
	world.fwd.x, world.fwd.y = 0, 1
	world.car.x, world.car.y = 0, 0
	world.speed = 12
	Presets.apply(key)
	tick(100)
	local open_z = world.cam.z - world.car.z
	local open_fov = world.cam.fov
	world.boxes = { { -18, -8, world.car.z + 4.4, 18, 56, world.car.z + 5.8 } }
	tick(140)
	check(world.cam.z - world.car.z < roof_max, string.format("%s drops just over the roof in a tunnel (%.1f m, was %.1f m)", label, world.cam.z - world.car.z, open_z))
	check(require("cinecam_collision").tunnel() > 0.5, string.format("%s marks the tunnel (%.2f)", label, require("cinecam_collision").tunnel()))
	check(math.abs(open_fov - world.cam.fov) < 3.5, string.format("%s keeps its own lens in a tunnel (%.1f -> %.1f)", label, open_fov, world.cam.fov))
	check(truth_project(world.car.x, world.car.y + 8, world.car.z + 0.35), label .. " keeps the road ahead in the tunnel shot")
	check(cam_clear(), string.format("%s stays out of the tunnel ceiling (%s)", label, cam_report()))
	world.boxes = {}
	tick(80)
end
tunnel_shot("b:fly_drone_dyn", "Dynamic drone", 3.8)
tunnel_shot("b:fly_drone", "Flying drone", 3.7)
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
world.car.x, world.car.y = 0, 0
Presets.apply("b:chopper_chase")
tick(120)
local chop_open = world.cam.z - world.car.z
world.boxes = { { -18, -8, world.car.z + 4.4, 18, 56, world.car.z + 5.8 } }
local chop_step = 0.0
local prev_z = world.cam.z
for _ = 1, 160 do
	tick()
	chop_step = math.max(chop_step, math.abs(world.cam.z - prev_z))
	prev_z = world.cam.z
end
check(world.cam.z - world.car.z > 20, string.format("Chopper chase keeps its elevation in a tunnel (%.1f m, was %.1f m)", world.cam.z - world.car.z, chop_open))
check(math.abs((world.cam.z - world.car.z) - chop_open) < 1.2, string.format("and the tunnel does not move the heli height (%.1f -> %.1f m)", chop_open, world.cam.z - world.car.z))
check(car_in_frame(0.06), string.format("and the tunnel chopper still shows the car (%s)", cam_report()))
check(chop_step < 1.15, string.format("and the tunnel hold stays smooth (%.2f m)", chop_step))
world.boxes = {}
chop_step = 0.0
prev_z = world.cam.z
for _ = 1, 160 do
	tick()
	chop_step = math.max(chop_step, math.abs(world.cam.z - prev_z))
	prev_z = world.cam.z
end
check(world.cam.z - world.car.z > 20, string.format("Chopper chase stays high after the tunnel (%.1f m)", world.cam.z - world.car.z))
check(chop_step < 1.15, string.format("and leaving the tunnel stays smooth (%.2f m)", chop_step))
