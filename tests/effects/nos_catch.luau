-- Measure the complete rendered shot, including flight smoothing and collision.
start_driving()
world.hold_chase = true
local Fx = require("cinecam_fx")
local Catch = require("cinecam_catch")
Config.set("drunk_enabled", false)
Config.set("nos_enabled", true)
Config.set("speed_rumble", false)
world.fwd.x, world.fwd.y = 0, 1

local function drive(speed: number, ticks: number)
	for _ = 1, ticks do
		world.car.y += speed / 60
		tick()
	end
end

local function along(): number
	return world.car.y - world.cam.y
end

assert(Presets.apply("b:street_chase"))
assert(Presets.save_new("NOS custom"))
local shots = {
	{ Presets.active_key(), "Custom", 1.6, 0.1 },
	{ "b:street_chase", "Street chase", 1.6, 0.1 },
	{ "b:cinematic", "Cinematic chase", 1.6, 0.1 },
	{ "b:coil_v15", "Coil V15", 1.2, 0.1 },
	{ "b:rider_close", "Rider close", 0.9, 0.1 },
	{ "b:rider_far", "Rider far", 1.6, 0.1 },
	{ "b:scooter", "Scooter", 0.9, 0.1 },
	{ "b:vanilla_close", "Vanilla close", 1.2, 0.55 },
	{ "b:vanilla_normal", "Vanilla normal", 1.4, 0.55 },
	{ "b:vanilla_far", "Vanilla far", 1.6, 0.55 },
	{ "b:fly_drone", "Flying drone", 1.6, 0.55 },
	{ "b:fly_drone_dyn", "Dynamic drone", 1.4, 0.85 },
	{ "b:chopper_chase", "Chopper chase", 3.0, 2.0 },
}

for _, shot in shots do
	local key, label, min_gap, home_tol = shot[1], shot[2], shot[3], shot[4]
	assert(Presets.apply(key))
	world.nitro = false
	world.car.x, world.car.y = 0, 0
	-- Dynamic drone needs a long hold before the pursuit stand-off settles.
	drive(28, if key == "b:fly_drone_dyn" then 520 else 240)
	local rest = along()
	if key == "b:chopper_chase" then
		-- The news heli drifts along the car. Average that hover before boost.
		local sum = 0.0
		for _ = 1, 180 do
			world.car.y += 28 / 60
			tick()
			sum += along()
		end
		rest = sum / 180
	end
	check(world.cam.rendering and car_in_frame(0.08), string.format("%s is settled before boost (%s)", label, cam_report()))

	world.nitro = true
	local base_fov = world.cam.fov
	local max_roll, max_fov = 0, base_fov
	local peak, peak_at = rest, 0
	local early_cam, late_cam = 0.0, 0.0
	local prev_cam = world.cam.y
	for i = 1, 150 do
		world.car.y += 28 / 60
		tick()
		local gap = along()
		max_roll = math.max(max_roll, math.abs(world.cam.roll))
		max_fov = math.max(max_fov, world.cam.fov)
		if gap > peak then
			peak, peak_at = gap, i
		end
		local cam_step = world.cam.y - prev_cam
		if i <= 18 then
			early_cam += cam_step
		elseif i >= 90 then
			late_cam += cam_step
		end
		prev_cam = world.cam.y
	end
	local early_rate, late_rate = early_cam / 18, late_cam / 61
	check(peak > rest + min_gap, string.format("%s lets the car pull ahead on nitro (%.2f -> %.2f m)", label, rest, peak))
	check(if key == "b:chopper_chase" then peak_at <= 50 else peak_at < 15, string.format("%s starts chasing within 250 ms (tick %d)", label, peak_at))
	check(late_rate > early_rate + 0.04, string.format("%s speeds up to catch the car (%.2f -> %.2f m/tick)", label, early_rate, late_rate))
	check(car_in_frame(0.06), string.format("%s keeps the car in frame while catching up (%s)", label, cam_report()))

	if key ~= "b:chopper_chase" then
		local wind, streaks = Fx.counts()
		check(max_roll > .08 and max_fov > base_fov + .5 and wind > 0 and streaks > 0,
			string.format("%s keeps rumble %.2f, FOV +%.2f, wind %d, streaks %d",label,max_roll,max_fov-base_fov,wind,streaks))
		check(along() > rest + .3 and along() < peak - .2, label .. " closes without reaching home while held")
	end
	world.nitro = false
	drive(28, if key == "b:chopper_chase" then 102 else 30)
	local returned = along()
	drive(28, 3)
	local shift = along() - returned
	drive(28, 12)
	if key ~= "b:chopper_chase" then
		check(not Catch.active() and Catch.lag() == 0 and math.abs(shift) < .025 and math.abs(along() - returned) < .06,
			string.format("%s settles without a rebound (%.3f m)", label, shift))
	else
		check(Catch.lag() < .01 and math.abs(shift) < .07, "Chopper keeps its pursuit without the gear kick")
	end
	drive(28, 243)
	local home = along()
	if key == "b:chopper_chase" then
		local sum = 0.0
		for _ = 1, 180 do
			world.car.y += 28 / 60
			tick()
			sum += along()
		end
		home = sum / 180
	end
	check(math.abs(home - rest) < home_tol, string.format("%s returns to the preset stand-off after nitro (%.2f -> %.2f m)", label, rest, home))
	check(car_in_frame(0.08), string.format("%s is framed again after boost (%s)", label, cam_report()))
end

-- A new burst starts from the current point in the return.
Presets.apply("b:street_chase")
world.nitro = false
world.car.x, world.car.y = 0, 0
drive(28, 240)
local street_rest = along()
world.nitro = true
drive(28, 40)
world.nitro = false
drive(28, 8)
local partial = along()
world.nitro = true
drive(28, 1)
check(partial > street_rest + .4 and math.abs(along() - partial) < .08, "re-press starts from visible gap")
drive(28, 30)
local last = along()
for _ = 1, 60 do
	drive(28, 1)
	assert(along() <= last + .001, "the gap keeps closing during the new burst")
	last = along()
end
world.nitro = false
drive(28, 10)
Presets.apply("b:vanilla_close")
drive(28, 35)
check(not Catch.active() and Catch.lag() == 0, "preset change cancels the old return")
Config.set("nos_kick", false)
world.nitro = true
drive(28, 60)
check(Catch.lag() == 0 and Fx.counts() > 0, "turning off the kick keeps the wind")
Config.set("nos_rumble", false)
drive(28, 10)
check(math.abs(world.cam.roll) < .001 and Fx.counts() > 0, "rumble has its own switch")
Config.set("nos_kick", true)
Config.set("nos_rumble", true)
world.nitro = false
drive(28, 120)

Presets.apply("b:vanilla_normal")
world.nitro = false
drive(28, 180)
local rest = along()
Config.set("nos_enabled", false)
world.nitro = true
local held = rest
for _ = 1, 90 do
	world.car.y += 28 / 60
	tick()
	held = math.max(held, along())
end
check(held < rest + 0.35, string.format("nitro effects off leaves Vanilla normal in place (%.2f -> %.2f m)", rest, held))
Config.set("nos_enabled", true)
world.nitro = false
Presets.reset_to_default()
tick(60)

-- A live cinematic cut must yield to the burst and stay out through the return.
local Director = require("cinecam_director")
world.hold_chase, world.speed = false, 28
Director.reset()
drive(28, 220)
check(Director.shot() ~= "home", "cinematic cut is live before NOS")
world.nitro = true
drive(28, 60)
check(Director.shot() == "home" and along() > 8 and car_in_frame(), "NOS brings the shot back behind the car")
for i = 1, 300 + 30 do -- five seconds of boost, then the full 500 ms return at 60 FPS
	if i == 301 then world.nitro = false end
	drive(28, 1)
	assert(Director.shot() == "home", "no cut during NOS or its return")
end
local resumed = false
for _ = 1, 240 do
	drive(28, 1)
	if Director.shot() ~= "home" then resumed = true break end
end
check(resumed, "cinematic cuts resume after NOS: " .. Director.status())

-- Boost acceleration used to stack drone cruise lag on top of the NOS gap.
for _, shot in { { "b:fly_drone", "Flying drone" }, { "b:fly_drone_dyn", "Dynamic drone" } } do
	local key, label = shot[1], shot[2]
	assert(Presets.apply(key))
	world.nitro = false
	world.car.x, world.car.y = 0, 0
	world.speed = 28
	drive(28, if key == "b:fly_drone_dyn" then 520 else 280)
	local rest = along()
	world.nitro = true
	local speed, peak, peak_at = 28.0, rest, 0
	for i = 1, 120 do
		speed = math.min(55, speed + 18 / 60)
		world.speed = speed
		world.car.y += speed / 60
		tick()
		local gap = along()
		if gap > peak then
			peak, peak_at = gap, i
		end
	end
	check(peak_at <= 50, string.format("%s starts catching while boost is still building (tick %d)", label, peak_at))
	check(along() < peak - 0.25, string.format("%s closes during accelerating boost (%.2f -> %.2f m)", label, peak, along()))
	check(car_in_frame(0.06), string.format("%s keeps the car in frame on accelerating boost (%s)", label, cam_report()))
	world.nitro = false
	drive(speed, 90)
end

-- Every burst waits its own random time, always under 250 ms on screen.
for _, fps in { 30, 60, 144 } do
	Catch.reset()
	local seen, spread, low, high = {}, 0, 1, 0
	for _ = 1, 24 do
		local peak, at = 0, 0
		for i = 1, fps do
			local lag = Catch.update(1 / fps, 40, "b:street_chase", true, false, 1)
			if lag > peak then peak, at = lag, i / fps end
		end
		for _ = 1, fps do Catch.update(1 / fps, 40, "b:street_chase", false, false, 1) end
		low, high = math.min(low, at), math.max(high, at)
		if not seen[at] then seen[at], spread = true, spread + 1 end
	end
	check(high < .25 and low >= .09 and spread >= 3,
		string.format("%d FPS: random chase delays from %.0f to %.0f ms, %d different", fps, low * 1000, high * 1000, spread))
end
