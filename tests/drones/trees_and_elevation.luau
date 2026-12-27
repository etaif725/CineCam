-- Trees and drone elevation
start_driving()

world.boxes = {}
Presets.apply("b:cinematic")
tick(90)
local cine_back = world.car.y - world.cam.y
local cine_z = world.cam.z
local tree = { world.car.x - 0.35, world.car.y - cine_back * 0.55 - 0.35, world.car.z - 0.2, world.car.x + 0.35, world.car.y - cine_back * 0.55 + 0.35, world.car.z + 8.0 }
world.boxes = { tree }
tick(90)
check(math.abs((world.car.y - world.cam.y) - cine_back) < 0.45, string.format("a tree does not yank Cinematic chase in (%.1f m, was %.1f m)", world.car.y - world.cam.y, cine_back))
check(math.abs(world.cam.z - cine_z) < 1.05, string.format("and the tree does not hop the camera (%.2f m)", math.abs(world.cam.z - cine_z)))
check(car_in_frame(), string.format("Cinematic chase keeps the car in frame past a tree (%s)", cam_report()))
Presets.apply("b:fly_drone")
tick(100)
local fly_back = world.car.y - world.cam.y
world.boxes = { { world.car.x - 0.4, world.car.y - fly_back * 0.5 - 0.4, world.car.z - 0.2, world.car.x + 0.4, world.car.y - fly_back * 0.5 + 0.4, world.car.z + 10.0 } }
tick(90)
check(math.abs((world.car.y - world.cam.y) - fly_back) < 0.7, string.format("a tree does not yank Flying drone in (%.1f m, was %.1f m)", world.car.y - world.cam.y, fly_back))
world.boxes = {}
tick(40)

local function canopy_dodge(key: string, label: string)
	Presets.apply(key)
	tick(120)
	local home_x, home_y = world.cam.x, world.cam.y
	local canopy = {}
	for i = -2, 2 do
		for j = -2, 2 do
			table.insert(canopy, {
				world.cam.x + i * 0.7 - 0.28,
				world.cam.y + j * 0.7 - 0.28,
				world.car.z + 1.2,
				world.cam.x + i * 0.7 + 0.28,
				world.cam.y + j * 0.7 + 0.28,
				world.car.z + 40.0,
			})
		end
	end
	world.boxes = canopy
	local step = 0.0
	local prev_x, prev_y = world.cam.x, world.cam.y
	for _ = 1, 140 do
		tick()
		step = math.max(step, math.sqrt((world.cam.x - prev_x) ^ 2 + (world.cam.y - prev_y) ^ 2))
		prev_x, prev_y = world.cam.x, world.cam.y
	end
	local moved = math.sqrt((world.cam.x - home_x) ^ 2 + (world.cam.y - home_y) ^ 2)
	check(moved > 2.4, string.format("%s slides out of a tree canopy (%.1f m)", label, moved))
	check(car_in_frame(0.08), string.format("%s still shows the car from the canopy dodge (%s)", label, cam_report()))
	check(step < 0.85, string.format("%s canopy dodge stays smooth (%.2f m)", label, step))
	world.boxes = {}
	step = 0.0
	prev_x, prev_y = world.cam.x, world.cam.y
	for _ = 1, 160 do
		tick()
		step = math.max(step, math.sqrt((world.cam.x - prev_x) ^ 2 + (world.cam.y - prev_y) ^ 2))
		prev_x, prev_y = world.cam.x, world.cam.y
	end
	local back = math.sqrt((world.cam.x - home_x) ^ 2 + (world.cam.y - home_y) ^ 2)
	check(back < 2.2, string.format("%s eases back after the canopy (%.1f m)", label, back))
	check(step < 0.85, string.format("%s canopy return stays smooth (%.2f m)", label, step))
end
canopy_dodge("b:fly_drone", "Flying drone")
canopy_dodge("b:chopper_chase", "Chopper chase")

Presets.apply("b:fly_drone")
tick(80)
local fly_lo, fly_hi = world.cam.z, world.cam.z
for _ = 1, 720 do
	tick()
	fly_lo = math.min(fly_lo, world.cam.z)
	fly_hi = math.max(fly_hi, world.cam.z)
	if fly_hi - fly_lo > 0.12 then
		break
	end
end
check(fly_hi - fly_lo < 0.22, string.format("Flying drone holds elevation without a random wander (%.2f m)", fly_hi - fly_lo))
