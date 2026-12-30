-- Look behind
start_driving()
world.hold_chase = true -- measures the steady shot between cutaways

for _, key in { "b:coil_v15", "b:street_chase", "b:rider_close", "b:rider_far", "b:scooter", "b:cinematic", "b:fly_drone", "b:fly_drone_dyn", "b:chopper_chase" } do
	Presets.apply(key)
	tick(80)
	local base = world.cam.yaw
	world.pads.RS = true
	tick(3)
	check(yaw_off(base) > 160, string.format("%s cuts to the rear view on RS (%.0f deg)", Presets.label(), yaw_off(base)))
	world.pads.RS = nil
	tick(1)
	check(yaw_off(base) < 15, string.format("%s is back behind the car the moment RS is released (%.0f deg)", Presets.label(), yaw_off(base)))
end
local function shot_vals()
	local dx, dy = world.cam.x - world.car.x, world.cam.y - world.car.y
	return math.sqrt(dx * dx + dy * dy), world.cam.z - world.car.z, world.cam.pitch, world.cam.fov
end
for _, key in { "b:cinematic", "b:fly_drone", "b:fly_drone_dyn", "b:chopper_chase" } do
	Presets.apply(key)
	tick(90)
	local d0, h0, p0, f0 = shot_vals()
	world.pads.RS = true
	tick(3)
	local d1, h1, p1, f1 = shot_vals()
	check(math.abs(d1 - d0) < 0.35, string.format("%s RS keeps the same distance (%.2f -> %.2f)", Presets.label(), d0, d1))
	check(math.abs(h1 - h0) < 0.25, string.format("%s RS keeps the same height (%.2f -> %.2f)", Presets.label(), h0, h1))
	check(math.abs(p1 - p0) < 1.2, string.format("%s RS keeps the same pitch (%.1f -> %.1f)", Presets.label(), p0, p1))
	check(math.abs(f1 - f0) < 0.6, string.format("%s RS keeps the same FOV (%.1f -> %.1f)", Presets.label(), f0, f1))
	world.pads.RS = nil
	tick(1)
end
Presets.apply("b:cinematic")
-- The previous shot can still be turning back. Wait until Cinematic chase is behind the car.
tick(90)
for _ = 1, 40 do
	world.car.y += 14 / 60
	tick()
end
local drive_yaw = world.cam.yaw
world.pads.RS = true
tick(36)
check(yaw_off(drive_yaw) > 140, string.format("RS looks behind while driving forward (%.0f deg)", yaw_off(drive_yaw)))
-- The game rotates its hidden camera BOTH ways. The return can start well
-- after the release, and every step is small enough to look like mouse input.
for _, moving in { true, false } do
	local label = if moving then "driving forward" else "parked"
	if not moving then
		tick(90)
	end
	local function rear_tick(yaw: number)
		world.gp_yaw = car_yaw_deg() + yaw
		if moving then
			world.car.y += 12 / 60
		end
		tick()
	end
	world.pads.RS = true
	for i = 1, 36 do
		rear_tick(i * 5)
	end
	check(yaw_off(drive_yaw) > 160, label .. ": the game's own 180 degree swing cannot cancel the RS shot")
	world.pads.RS = nil
	rear_tick(180)
	check(yaw_off(drive_yaw) < 10 and world.cam.y < world.car.y, label .. ": RS release restores chase on the first frame")
	local worst = 0
	for i = 1, 120 do
		rear_tick(math.clamp(180 - (i - 12) * 5, 0, 180))
		worst = math.max(worst, yaw_off(drive_yaw))
	end
	check(worst < 10, string.format("%s: no rear-view rebound after release (worst %.1f deg)", label, worst))
	-- Live, the hidden camera can stay on the rear heading after RS. Chase must not take that shot.
	world.pads.RS = true
	for i = 1, 36 do
		rear_tick(i * 5)
	end
	world.pads.RS = nil
	local stuck = 0.0
	for _ = 1, 150 do
		rear_tick(180)
		stuck = math.max(stuck, yaw_off(drive_yaw))
	end
	check(stuck < 10, string.format("%s: RS release stays in chase while the hidden camera remains reversed (worst %.1f deg)", label, stuck))
	world.gp_yaw = car_yaw_deg()
	tick(20)
end
world.relative_yaw, world.relative_pitch = 0, 0
world.pads.RS = true
tick(3)
local front = world.cam.yaw
world.axes.RX = -1
for _ = 1, 18 do
	world.relative_yaw += 3
	mouse_look(3)
	tick()
end
world.axes.RX = 0
check(yaw_off(front) > 25, string.format("the stick still looks left and right (%.0f deg)", yaw_off(front)))
local pitched = world.cam.pitch
world.axes.RY = 0.2 -- the press of RS nudges the stick
for _ = 1, 30 do
	world.gp_pitch = if world.gp_pitch > -10 then -25 else -5 -- the hidden camera's pitch keeps being reset
	tick()
end
check(math.abs(world.cam.pitch - pitched) < 0.3, string.format("the rear view holds steady while RS is held (%.1f -> %.1f deg)", pitched, world.cam.pitch))
world.axes.RY = 1
for _ = 1, 16 do
	world.relative_pitch += 1
	mouse_look(0, 1.0)
	tick()
end
world.axes.RY = 0
check(world.cam.pitch > pitched + 8, string.format("and the right stick still aims it up and down (%.1f -> %.1f deg)", pitched, world.cam.pitch))
world.pads.RS = nil
tick()
check(yaw_off(drive_yaw) < 10 and math.abs(world.cam.pitch - pitched) < 1, "release clears both rear-view stick offsets")
world.look_lr = 1
for _ = 1, 18 do
	world.relative_yaw -= 2
	world.gp_yaw = car_yaw_deg() + 160
	tick()
end
world.look_lr = 0
check(yaw_off(drive_yaw) > 25, "mouse look works while the hidden camera is still returning")
world.relative_yaw, world.relative_pitch = nil, nil
world.gp_yaw = car_yaw_deg()
world.gp_pitch = -5
tick(10)
-- Release gives the earlier look back, so start the next presses from a centred one.
Config.set("cam_look", false)
tick(2)
Config.set("cam_look", true)
tick(2)
check(yaw_off(drive_yaw) < 10, string.format("the look is centred before the next press (%.0f deg)", yaw_off(drive_yaw)))
world.pads.RS = true
tick(3)
check(yaw_off(drive_yaw) > 160, "a new RS press starts centred even during the last return")
world.pads.RS = nil
tick()
check(yaw_off(drive_yaw) < 10, "a second tap releases immediately")
for _ = 1, 90 do
	world.car.y += 10 / 60
	tick()
end
for _ = 1, 12 do
	back_up(4)
	tick()
end
world.pads.RS = true
for _ = 1, 50 do
	back_up(4)
	tick()
end
check(world.cam.rendering and yaw_off(drive_yaw) > 150, "RS still looks behind while backing up")
check(yaw_off(drive_yaw) > 150, "and that rear view stays put while the car keeps rolling back")
local rs_rel0 = math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
local rs_worst = 0.0
for i = 1, 90 do
	world.pads.RS = true
	if i < 30 then
		world.car.y += 8 / 60
	elseif i < 60 then
		back_up(3)
	else
		world.car.x += 4 / 60
	end
	tick()
	local rel = math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
	rs_worst = math.max(rs_worst, math.abs(rel - rs_rel0))
end
check(world.cam.rendering and yaw_off(drive_yaw) > 150 and rs_worst < 1.2, string.format("RS reverse stays locked on the car while it drives (%.2f m)", rs_worst))
world.pads.RS = nil
world.gp_yaw = car_yaw_deg()
world.gp_pitch = -5
tick(10)
for _ = 1, 240 do
	back_up(4)
	tick()
end
check(world.cam.rendering, "sustained backing keeps the chase camera after RS")
world.gas = true
for _ = 1, 80 do
	world.car.y += 8 / 60
	tick()
end
world.gas = false
tick(40)
check(world.cam.rendering, "chase returns after that reverse")
world.pads.RS = true
tick(3)
world.pads.RS = nil
tick()
check(yaw_off(drive_yaw) < 10, "a parked RS release clears a previous automatic reverse shot")
world.gas = true
for _ = 1, 70 do
	world.car.y += 8 / 60
	tick()
end
world.gas = false
world.gp_pitch = -5
world.gp_yaw = car_yaw_deg()
Presets.reset_to_default()
for _ = 1, 40 do
	world.car.y += 0.002
	tick()
end
