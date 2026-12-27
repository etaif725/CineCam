-- Dynamic flying drone moods from speed and time
start_driving()
-- Already cruising on the dynamic drone, so the fast run is not a launch from a standstill.
Presets.apply("b:fly_drone_dyn")
world.speed = 18
for _ = 1, 120 do
	world.car.y += 18 / 60
	tick()
end

do
	local FlightMod = require("cinecam_flight")
	world.vmodel, world.vtype, world.boat = "stanier", "car", false
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "FLIGHTMOOD_00001"
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	world.car.x, world.car.y = 0, 0
	world.speed = 30
	Presets.apply("b:fly_drone_dyn")
	for _ = 1, 90 do
		world.car.y += 30 / 60
		tick()
	end
	local early_h, early_back, early_fov = world.cam.z - world.car.z, world.car.y - world.cam.y, world.cam.fov
	local early_pursuit = select(1, FlightMod.dynamic_mood())
	local max_step = 0
	local px, py, pz = world.cam.x - world.car.x, world.cam.y - world.car.y, world.cam.z - world.car.z
	for _ = 1, 420 do
		world.car.y += 30 / 60
		tick()
		local x, y, z = world.cam.x - world.car.x, world.cam.y - world.car.y, world.cam.z - world.car.z
		max_step = math.max(max_step, math.sqrt((x - px) ^ 2 + (y - py) ^ 2 + (z - pz) ^ 2))
		px, py, pz = x, y, z
	end
	local pursuit = select(1, FlightMod.dynamic_mood())
	local late_h, late_back, late_fov = world.cam.z - world.car.z, world.car.y - world.cam.y, world.cam.fov
	check(early_pursuit < 0.1 and pursuit > 0.6, string.format("a long high-speed run starts the pursuit shot (%.2f -> %.2f)", early_pursuit, pursuit))
	check(late_h > early_h + 0.3, string.format("the pursuit shot climbs (%.2f -> %.2f m)", early_h, late_h))
	check(late_back > early_back + 1.0, string.format("the pursuit shot pulls back (%.1f -> %.1f m)", early_back, late_back))
	check(late_fov > early_fov + 2.0, string.format("the pursuit shot opens the lens (%.1f -> %.1f deg)", early_fov, late_fov))
	check(max_step < 0.25, string.format("the pursuit shot animates in smoothly (largest step %.3f m)", max_step))
	check(car_in_frame(0.06), string.format("and the car stays in the pursuit shot (%s)", cam_report()))
	world.speed = 0
	tick(420)
	local after_pursuit, _, showcase = FlightMod.dynamic_mood()
	check(after_pursuit < 0.3 and showcase > 0.5, string.format("a long stop eases out of pursuit into the showcase shot (pursuit %.2f, showcase %.2f)", after_pursuit, showcase))
	check(world.car.y - world.cam.y < late_back - 1.0, string.format("the showcase shot comes in closer (%.1f m, pursuit %.1f m)", world.car.y - world.cam.y, late_back))
	check(car_in_frame(0.06), string.format("and the car stays in the showcase shot (%s)", cam_report()))
	world.speed = 16
	local glide_lo, glide_hi = math.huge, -math.huge
	for i = 1, 1200 do
		world.car.y += 16 / 60
		tick()
		if i > 600 then
			local back = world.car.y - world.cam.y
			glide_lo, glide_hi = math.min(glide_lo, back), math.max(glide_hi, back)
		end
	end
	local _, glide = FlightMod.dynamic_mood()
	check(glide > 0.9 and glide_hi - glide_lo > 1, string.format("a long cruise glides in and out (%.3f m)", glide_hi - glide_lo))
	-- Measure over more than one full cycle of the cruise zoom.
	local fov_lo, fov_hi = math.huge, -math.huge
	local n, sum_z, sum_b, sum_zb, sum_zz = 0, 0, 0, 0, 0
	local side_lo, side_hi, z_lo, z_hi = math.huge, -math.huge, math.huge, -math.huge
	local move_step = 0
	local mx, my, mz = world.cam.x - world.car.x, world.cam.y - world.car.y, world.cam.z - world.car.z
	for _ = 1, 900 do
		world.car.y += 16 / 60
		tick()
		local side = world.cam.x - world.car.x
		local z = world.cam.z - world.car.z
		local back = world.car.y - world.cam.y
		fov_lo, fov_hi = math.min(fov_lo, world.cam.fov), math.max(fov_hi, world.cam.fov)
		side_lo, side_hi = math.min(side_lo, side), math.max(side_hi, side)
		z_lo, z_hi = math.min(z_lo, z), math.max(z_hi, z)
		n += 1
		sum_z += z
		sum_b += back
		sum_zb += z * back
		sum_zz += z * z
		local x, y = world.cam.x - world.car.x, world.cam.y - world.car.y
		move_step = math.max(move_step, math.sqrt((x - mx) ^ 2 + (y - my) ^ 2 + (z - mz) ^ 2))
		mx, my, mz = x, y, z
	end
	local cov = sum_zb / n - (sum_z / n) * (sum_b / n)
	local var = sum_zz / n - (sum_z / n) ^ 2
	local slope = if var > 1e-6 then cov / var else 0
	check(fov_hi - fov_lo > 3, "the dynamic drone cycles its cruise lens")
	check(side_hi - side_lo > 1, string.format("the dynamic drone drifts across the lane (%.3f m)", side_hi - side_lo))
	check(z_hi - z_lo < 0.35, string.format("the dynamic drone holds its height (%.2f m)", z_hi - z_lo))
	check(math.abs(slope) < 0.8 or z_hi - z_lo < 0.35, string.format("height no longer drives the dynamic stand-off (%.2f m back per m up)", slope))
	check(move_step < 0.02, string.format("cruise glides smoothly (largest step %.3f m)", move_step))
	check(car_in_frame(0.06), string.format("and the car stays in the cruise shot (%s)", cam_report()))
	-- The lens opens as speed climbs.
	world.speed = 8
	for _ = 1, 300 do
		world.car.y += 8 / 60
		tick()
	end
	local slow_fov = world.cam.fov
	world.speed = 38
	for _ = 1, 300 do
		world.car.y += 38 / 60
		tick()
	end
	check(world.cam.fov > slow_fov + 4.0, string.format("the dynamic drone lens opens with speed (%.1f -> %.1f deg)", slow_fov, world.cam.fov))
	world.speed = 0
	tick(60)
end
