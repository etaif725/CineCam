-- Speed, nitro and drift
start_driving()

local Fx = require("cinecam_fx")
Presets.reset_to_default()
world.fwd.x, world.fwd.y = 0, 1
local function drive(speed: number, ticks: number)
	for _ = 1, ticks do
		world.car.y += speed / 60
		tick()
	end
end
drive(5, 120)
check(world.cam.rendering, "CineCam is showing for the speed tests")
local base_fov, base_d = world.cam.fov, behind()
check(math.abs(base_fov - 50) < 1.5, string.format("no extra lens at city speed (%.1f deg)", base_fov))
-- Long enough for the launch to settle, so the nitro numbers start from a steady cruise.
drive(55, 420)
local fast_fov, fast_d = world.cam.fov, behind()
check(math.abs(fast_fov - base_fov) < 0.01, string.format("camera-car speed holds FOV (%.1f -> %.1f deg)", base_fov, fast_fov))
check(math.abs(fast_d - base_d) < 0.03, "a sustained fast run keeps the same stand-off")
local rlo, rhi = math.huge, -math.huge
for _ = 1, 60 do
	world.car.y += 55 / 60
	tick()
	rlo, rhi = math.min(rlo, world.cam.roll or 0), math.max(rhi, world.cam.roll or 0)
end
check(rhi - rlo > 0.05 and rhi - rlo < 1, string.format("a light rumble at top speed (roll range %.2f deg)", rhi - rlo))

-- The game renders slower than scripts tick, so the car often sits still for a tick or two.
local flo, fhi, step_max, prev_roll = math.huge, -math.huge, 0, world.cam.roll or 0
for i = 1, 240 do
	if i % 2 == 0 then
		world.car.y += 2 * 55 / 60
	elseif i % 7 == 0 then
		world.car.y += 55 / 60
	end
	tick()
	if i > 60 then
		flo, fhi = math.min(flo, world.cam.fov), math.max(fhi, world.cam.fov)
		step_max = math.max(step_max, math.abs((world.cam.roll or 0) - prev_roll))
	end
	prev_roll = world.cam.roll or 0
end
check(fhi - flo < 0.3, string.format("the lens holds steady when the game skips frames (%.2f deg of FOV wobble)", fhi - flo))
check(step_max < 0.15, string.format("the speed rumble moves smoothly from tick to tick (largest roll step %.3f deg)", step_max))
check(world.blur == 0 and world.blur_calls == world.cams_made, string.format("the camera's motion blur is cleared once per camera (%d writes, %d cameras)", world.blur_calls, world.cams_made))

world.nitro = true
local peak_fov, peak_d = 0, 0
for _ = 1, 40 do
	world.car.y += 55 / 60
	tick()
	peak_fov, peak_d = math.max(peak_fov, world.cam.fov), math.max(peak_d, behind())
end
local wind_n, streak_n = Fx.counts()
check(wind_n >= 20 and streak_n >= 5, string.format("nitro draws wind and white speed lines (%d wind, %d streaks)", wind_n, streak_n))
check(world.warp_plays == 0 and world.blur == 0, "nitro plays no screen effect and adds no blur")
check(draws.glow_rects == 0, string.format("nitro draws no color grade (%d strips)", draws.glow_rects))
check(draws.glow_lines == 0, string.format("nitro speed lines have no colored glow (%d)", draws.glow_lines))
check(draws.white_lines == streak_n and draws.warm_lines == 0, "each edge streak is one straight white line")
check(draws.white_max_y > VH * 0.5, "edge streaks also reach the lower half of the screen")
check(draws.red_lines == 0, "nitro adds no red taillight trails")
Config.set("nos_streaks", false)
drive(55, 2)
wind_n, streak_n = Fx.counts()
check(wind_n > 0 and streak_n == 0 and draws.white_lines == 0, "turning off edge streaks leaves the 3D wind alone")
Config.set("nos_streaks", true)
local nan_before = draws.nan
drive(55, 2)
check(draws.nan == nan_before, "the speed lines draw no broken coordinates")
drive(55, 120)
local held_fov, held_d = world.cam.fov, behind()
check(held_fov > fast_fov + 1, string.format("the lens stays a little wider while nitro fires (%.2f -> %.2f deg)", fast_fov, held_fov))
check(peak_fov > held_fov + 0.2, string.format("the FOV punch overshoots, then settles (%.2f peak, %.2f held)", peak_fov, held_fov))
check(peak_fov - fast_fov <= 4.2, string.format("nitro adds no more than 3 deg of FOV plus the punch (+%.2f)", peak_fov - fast_fov))
check(peak_d > fast_d + 0.18 and peak_d <= fast_d + 0.33 and held_d > fast_d + 0.08 and held_d < peak_d, string.format("a soft nitro kick settles into a smaller hold (%.2f -> %.2f -> %.2f m)", fast_d, peak_d, held_d))
world.nitro = false
drive(55, 240)
wind_n, streak_n = Fx.counts()
check(math.abs(world.cam.fov - fast_fov) < 0.5 and wind_n == 0 and streak_n == 0, string.format("it all fades once nitro ends (%.1f deg, %d wind)", world.cam.fov, wind_n))

world.nitro = true
drive(55, 30)
world.driveby = true
drive(55, 60)
wind_n, streak_n = Fx.counts()
check(not world.cam.rendering and wind_n == 0 and streak_n == 0, "the drawn effects vanish while the game has the screen")
world.driveby = false
world.nitro = false
drive(55, 240)

world.vtype = "boat"
world.boat = true
world.veh_handle = "BOAT_HANDLE_0003"
world.nitro = false
drive(55, 80)
local boat_fov = world.cam.fov
world.nitro = true
drive(55, 120)
wind_n, streak_n = Fx.counts()
check(math.abs(world.cam.fov - boat_fov) < 0.5 and streak_n == 0 and wind_n == 0, string.format("boats get no speed effects (%.1f deg)", world.cam.fov))
world.nitro = false
world.vtype = "car"
world.boat = false
world.veh_handle = "VEH_HANDLE_00001"
drive(5, 120)

drive(15, 60)

-- Ordinary cornering at speed: the car goes where it points, so it is not a drift.
local Dynamics = require("cinecam_dynamics")
local heading, worst = 0, 0
for _ = 1, 150 do
	heading += math.rad(45) / 60
	world.fwd.x, world.fwd.y = -math.sin(heading), math.cos(heading)
	world.car.x += world.fwd.x * 25 / 60
	world.car.y += world.fwd.y * 25 / 60
	tick()
	worst = math.max(worst, Dynamics.state().drift_k)
end
check(worst < 0.1, string.format("a fast corner is not taken for a drift (drift %.0f%%)", worst * 100))
world.fwd.x, world.fwd.y = 0, 1
drive(5, 180)

-- Drifting: the car points 30 degrees left of where it travels (straight north).
local a = math.rad(30)
world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
drive(25, 240)
local drift_yaw = world.cam.yaw
check(drift_yaw > 4 and drift_yaw < 16, string.format("the drift cam leans toward the travel direction (camera %.1f deg, car 30, travel 0)", drift_yaw))
Config.set("drift_enabled", false)
drive(25, 360)
check(math.abs(world.cam.yaw - 30) < 4, string.format("with the drift cam off it follows the nose (%.1f deg)", world.cam.yaw))
Config.reset("drift_enabled")
world.fwd.x, world.fwd.y = 0, 1
drive(5, 180)

-- High and flight views keep following the car. A slide must not swing those shots
-- toward the travel direction or drop them onto the 360 flank.
local function slide_jitter(key: string, label: string)
	Presets.apply(key)
	world.fwd.x, world.fwd.y = 0, 1
	world.car.x, world.car.y = 0, 0
	drive(20, 90)
	local a = math.rad(32)
	world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
	local yaw_step, pos_step = 0.0, 0.0
	local prev_yaw, prev_x, prev_y, prev_z = world.cam.yaw, world.cam.x, world.cam.y, world.cam.z
	local high_before = world.cam.z - world.car.z
	for i = 1, 150 do
		world.car.y += 24 / 60
		if i % 8 == 0 then
			world.fwd.x, world.fwd.y = -math.sin(a + math.rad(6)), math.cos(a + math.rad(6))
		elseif i % 8 == 4 then
			world.fwd.x, world.fwd.y = -math.sin(a - math.rad(6)), math.cos(a - math.rad(6))
		end
		tick()
		yaw_step = math.max(yaw_step, math.abs(((world.cam.yaw - prev_yaw + 180) % 360) - 180))
		local dx, dy, dz = world.cam.x - prev_x, world.cam.y - prev_y, world.cam.z - prev_z
		pos_step = math.max(pos_step, math.sqrt(dx * dx + dy * dy + dz * dz))
		prev_yaw, prev_x, prev_y, prev_z = world.cam.yaw, world.cam.x, world.cam.y, world.cam.z
	end
	-- A drift corner keeps the drone behind the car so the road ahead stays in view.
	local yaw_lim = if key == "b:fly_drone" then 14.0 else 3.2
	local pos_lim = if key == "b:fly_drone" then 3.2 else 1.4
	check(yaw_step < yaw_lim, string.format("%s stays steady through a hard slide (%.2f deg yaw step)", label, yaw_step))
	check(pos_step < pos_lim, string.format("%s does not hitch through a hard slide (%.2f m step)", label, pos_step))
	check(car_in_frame(0.08), string.format("%s keeps the car in the slide shot (%s)", label, cam_report()))
	return high_before
end
slide_jitter("b:fly_drone", "Flying drone")
check(world.cam.z - world.car.z > 2.0, string.format("Flying drone stays off the 360 flank through the slide (%.1f m)", world.cam.z - world.car.z))
slide_jitter("b:chopper_chase", "Chopper chase")
check(world.cam.z - world.car.z > 20, string.format("Chopper chase stays high through the slide (%.1f m)", world.cam.z - world.car.z))
Presets.reset_to_default()
world.fwd.x, world.fwd.y = 0, 1
drive(5, 120)

-- A continuous 360. Heading increasing is a left spin, so the camera belongs on the car's left.
-- A right spin mirrors it. The shot eases in, the way the burnout does, instead of cutting.
Presets.apply("b:low_tight")
tick(90)
local function car_offset()
	local fx, fy = world.fwd.x, world.fwd.y
	local rx, ry = fy, -fx
	local ox, oy = world.cam.x - world.car.x, world.cam.y - world.car.y
	return ox * fx + oy * fy, ox * rx + oy * ry, world.cam.z - world.car.z
end
local heading = 0.0
local early_lift = 0.0
local along_jerk, side_jerk = 0.0, 0.0
local prev_along, prev_side = nil, nil
local spin_along, spin_side, spin_lift = 0.0, 0.0, 0.0
for i = 1, 120 do
	heading += 360 / 60
	world.fwd.x, world.fwd.y = -math.sin(math.rad(heading)), math.cos(math.rad(heading))
	world.car.y += 20 / 60
	tick()
	local along, side, lift = car_offset()
	if i == 8 then
		early_lift = lift
	end
	if i > 50 then
		if prev_along ~= nil then
			along_jerk = math.max(along_jerk, math.abs(along - prev_along))
			side_jerk = math.max(side_jerk, math.abs(side - prev_side))
		end
		prev_along, prev_side = along, side
		spin_along, spin_side, spin_lift = along, side, lift
	end
end
check(early_lift < spin_lift - 0.2, string.format("the 360 eases up into place (%.1f m, then %.1f m)", early_lift, spin_lift))
check(spin_along < -2.4 and spin_along > -4.2, string.format("the 360 sits back on the diagonal (%.1f m)", spin_along))
check(spin_side < -2.4 and spin_side > -4.4, string.format("a left spin puts the camera on the car's left (%.1f m)", spin_side))
check(spin_lift > 1.3 and spin_lift < 2.6, string.format("and looks down from above the roof (%.1f m up)", spin_lift))
check(along_jerk < 0.45 and side_jerk < 0.45, string.format("the rig stays glued to the car through the spin (%.2f m, %.2f m)", along_jerk, side_jerk))
world.fwd.x, world.fwd.y = 0, 1
drive(8, 200)
check(math.abs(((world.cam.yaw - 0 + 180) % 360) - 180) < 8, string.format("after the 360 the camera comes back behind the car (%.1f deg)", world.cam.yaw))
heading = 0.0
local right_side = 0.0
for i = 1, 120 do
	heading -= 360 / 60
	world.fwd.x, world.fwd.y = -math.sin(math.rad(heading)), math.cos(math.rad(heading))
	world.car.y += 20 / 60
	tick()
	if i > 50 then
		local _, side = car_offset()
		right_side = side
	end
end
check(right_side > 2.4 and right_side < 4.4, string.format("a right spin puts the camera on the car's right (%.1f m)", right_side))
world.fwd.x, world.fwd.y = 0, 1
drive(8, 200)

Presets.apply("b:cinematic")
check(Config.get("fx_strength") == 1.5 and Config.get("drift_freedom") == 0.85, "Cinematic chase carries the strongest effects")
drive(55, 200)
local cine_fast = world.cam.fov
world.nitro = true
local cine_peak = 0
for _ = 1, 60 do
	world.car.y += 55 / 60
	tick()
	cine_peak = math.max(cine_peak, world.cam.fov)
end
local cine_wind, cine_streaks = Fx.counts()
check(cine_wind >= 20 and cine_streaks >= 5, string.format("so nitro still hits there (%d wind, %d streaks)", cine_wind, cine_streaks))
check(cine_peak - cine_fast <= 3.01, string.format("even the strongest preset adds no more than 3 deg of nitro FOV (+%.2f)", cine_peak - cine_fast))
world.nitro = false
drive(5, 240)
world.storage["camera_presets"] = { { id = 1, name = "Old", values = { cam_distance = 6 } } }
Presets.load()
local old = Presets.find("u:1")
check(old.name == "Old" and old.values.fx_strength == 1.5 and old.values.drift_freedom == 0.85, "custom presets from 1.0 load with the default effect levels")
check(old.values.combat_handoff == true and old.values.nos_enabled == true, "and with the default combat and nitro switches")
Config.set("combat_handoff", false)
Config.set("nos_enabled", false)
local ok_user = Presets.save_new()
local saved = Presets.current()
check(ok_user and saved ~= nil and saved.values.combat_handoff == false and saved.values.nos_enabled == false,
	"a user preset stores combat and effects with the camera look")
Config.set("combat_handoff", true)
Config.set("nos_enabled", true)
Presets.apply(saved.key)
check(Config.get("combat_handoff") == false and Config.get("nos_enabled") == false, "loading that user preset restores combat and effects")
world.storage["camera_presets"] = {}
Presets.load()
Presets.reset_to_default()
tick(120)
