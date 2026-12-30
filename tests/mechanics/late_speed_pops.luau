-- Late car samples during a launch, a hard stop and a high-speed crest.
-- A fast velocity change on the same road is not a crash, so the missing
-- step still has to be carried or the car pops forward in the shot.
local Presets = require("cinecam_presets")
world.in_vehicle, world.skip_hud = true, true
Config.set("cam_mode", "auto")
Config.set("drunk_enabled", false)
Config.set("speed_rumble", false)
Config.set("speed_fov", 0)
tick(10)
if not world.cam.rendering then press(0x72) end
tick(80)
world.hold_chase = true

local names = { "ENTITY::GET_ENTITY_COORDS", "ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "ENTITY::GET_ENTITY_VELOCITY", "ENTITY::GET_ENTITY_FORWARD_VECTOR" }
local real = {}
for _, name in names do
	real[name] = natives[name]
end
local seen, slow, heading, offset_late = nil, nil, nil, true
natives[names[1]] = function(h)
	if h == world.veh_handle and seen then
		return seen.x, seen.y, seen.z
	end
	return real[names[1]](h)
end
natives[names[2]] = function(h, x, y, z)
	if h == world.veh_handle and seen then
		if offset_late then
			return seen.x, seen.y, seen.z
		end
		return world.car.x, world.car.y, world.car.z
	end
	return real[names[2]](h, x, y, z)
end
natives[names[3]] = function(veh, bone)
	if veh == world.veh_handle and slow then
		return slow[1], slow[2], slow[3]
	end
	return real[names[3]](veh, bone)
end
natives[names[4]] = function(veh)
	if veh == world.veh_handle and heading then
		return heading[1], heading[2], heading[3]
	end
	return real[names[4]](veh)
end

local function rel()
	local c = final_cam()
	return c.x - world.car.x, c.y - world.car.y, c.z - world.car.z
end

local function face(pitch)
	world.fwd.x, world.fwd.y, world.fwd.z = 0, math.cos(pitch), math.sin(pitch)
end

local function ride(speed, pitch)
	face(pitch)
	world.speed = speed
	world.car.y += math.cos(pitch) * speed * DT
	world.car.z += math.sin(pitch) * speed * DT
	world.ground_z = world.car.z - 0.55
end

local function sample_now()
	return {
		pos = table.clone(world.car),
		vel = { world.fwd.x * world.speed, world.fwd.y * world.speed, (world.fwd.z or 0) * world.speed },
		fwd = { world.fwd.x, world.fwd.y, world.fwd.z or 0 },
	}
end

local function drive(ticks, late_at, step, coords_only)

	local prev = sample_now()
	local frozen = nil
	local px, py, pz = rel()
	local worst, gap = 0, 0
	for i = 1, ticks do
		step(i)
		local kind = if late_at ~= nil then late_at(i) else nil
		if kind == "hold" then
			frozen = frozen or prev
			seen, slow, heading = frozen.pos, frozen.vel, frozen.fwd
		elseif kind then
			frozen = nil
			seen = prev.pos
			slow, heading = if coords_only then nil else prev.vel, if coords_only then nil else prev.fwd
		else
			frozen = nil
			seen, slow, heading = nil, nil, nil
		end
		tick()
		local x, y, z = rel()
		if i > 12 then
			worst = math.max(worst, math.sqrt((x - px) ^ 2 + (y - py) ^ 2 + (z - pz) ^ 2))
			gap = math.max(gap, math.abs(y - py))
		end
		px, py, pz = x, y, z
		prev = sample_now()
	end
	seen, slow, heading = nil, nil, nil
	return worst, gap
end

local function reset_car(preset, speed)
	Presets.apply(preset)
	world.car.x, world.car.y, world.car.z = 0, 0, 30.55
	world.ground_z = 30
	face(0)
	world.speed = speed
	world.gas, world.brake = speed > 1, false
	seen, slow, heading = nil, nil, nil
	for _ = 1, 160 do
		ride(speed, 0)
		tick()
	end
end

for _, preset in { "b:cinematic", "b:street_chase", "b:coil_v15", "b:vanilla_close" } do
	local function accel_step(speed)
		return function()
			world.gas, world.brake = true, false
			speed[1] = math.min(50, speed[1] + 18 * DT)
			ride(speed[1], math.rad(math.min(7, speed[1] * 0.18)))
		end
	end
	reset_car(preset, 12)
	local usual_accel = drive(160, nil, accel_step({ 12 }))
	reset_car(preset, 12)
	local late_accel, accel_gap = drive(160, function(i)
		return i % 37 == 11
	end, accel_step({ 12 }))
	check(late_accel - usual_accel < 0.12 and accel_gap < 0.12,
		string.format("%s: a late read during heavy acceleration keeps the car still in the shot (%.3f m, %.3f m without them)", Presets.label(), late_accel, usual_accel))

	local function brake_step(speed)
		return function()
			world.gas, world.brake = false, true
			speed[1] = math.max(10, speed[1] - 22 * DT)
			ride(speed[1], math.rad(-math.min(8, (50 - speed[1]) * 0.22)))
		end
	end
	reset_car(preset, 50)
	local usual_brake = drive(120, nil, brake_step({ 50 }))
	reset_car(preset, 50)
	local late_brake, brake_gap = drive(120, function(i)
		return i % 29 == 8
	end, brake_step({ 50 }))
	check(late_brake - usual_brake < 0.12 and brake_gap < 0.12,
		string.format("%s: a late read during hard braking keeps the car still in the shot (%.3f m, %.3f m without them)", Presets.label(), late_brake, usual_brake))

	local function crest_step(pitch)
		return function(i)
			world.gas = true
			if i < 26 then
				pitch[1] = math.rad(18)
			elseif i < 38 then
				pitch[1] = math.rad(18) * (1 - (i - 26) / 12)
			else
				pitch[1] = math.rad(-16)
			end
			ride(44, pitch[1])
		end
	end
	reset_car(preset, 44)
	local usual_crest = drive(90, nil, crest_step({ 0 }))
	reset_car(preset, 44)
	local late_crest, crest_gap = drive(90, function(i)
		return i % 17 == 5 or (i >= 34 and i <= 36)
	end, crest_step({ 0 }))
	check(late_crest - usual_crest < 0.12 and crest_gap < 0.12,
		string.format("%s: a late read over a high-speed crest keeps the car still in the shot (%.3f m, %.3f m without them)", Presets.label(), late_crest, usual_crest))

	reset_car(preset, 44)
	local usual_hold = drive(90, nil, crest_step({ 0 }))
	reset_car(preset, 44)
	local late_hold, hold_gap = drive(90, function(i)
		return if i >= 34 and i <= 36 then "hold" else nil
	end, crest_step({ 0 }))
	check(late_hold - usual_hold < 0.12 and hold_gap < 0.12,
		string.format("%s: a three-frame stall over a high-speed crest keeps the car still in the shot (%.3f m, %.3f m without them)", Presets.label(), late_hold, usual_hold))
end

-- A sharp crest at speed changes pitch in one frame. The coordinate read can
-- stay late while the transform offset has already moved, and that newer pose
-- has to be used or the car jumps when the nose drops.
offset_late = false
reset_car("b:street_chase", 48)
local usual_bump = drive(80, nil, function(i)
	local pitch = if i >= 20 and i < 28 then math.rad(24) elseif i >= 28 and i < 36 then math.rad(-20) else 0
	ride(48, pitch)
end)
reset_car("b:street_chase", 48)
local late_bump, bump_gap = drive(80, function(i)
	return if i >= 24 and i <= 30 then "late" else nil
end, function(i)
	local pitch = if i >= 20 and i < 28 then math.rad(24) elseif i >= 28 and i < 36 then math.rad(-20) else 0
	ride(48, pitch)
end, true)
check(late_bump - usual_bump < 0.12 and bump_gap < 0.12,
	string.format("Street chase: late reads through a high-speed bump keep the car still in the shot (%.3f m, %.3f m without them)", late_bump, usual_bump))
check(usual_bump < 0.12, string.format("Street chase: a high-speed bump keeps the car still in the shot (%.3f m)", usual_bump))

-- Coordinates can stall for two or three frames while the transform has
-- already moved. The live pose has to win, including through a launch and
-- a hard stop, or the car pops forward by the missed steps.
offset_late = false
for _, preset in { "b:cinematic", "b:street_chase" } do
	local function accel_step(speed)
		return function()
			world.gas, world.brake = true, false
			speed[1] = math.min(50, speed[1] + 18 * DT)
			ride(speed[1], math.rad(math.min(7, speed[1] * 0.18)))
		end
	end
	reset_car(preset, 12)
	local usual_accel_hold = drive(160, nil, accel_step({ 12 }))
	reset_car(preset, 12)
	local late_accel_hold, accel_hold_gap = drive(160, function(i)
		return if i % 41 == 9 or i % 41 == 10 or i % 41 == 11 then "hold" else nil
	end, accel_step({ 12 }))
	check(late_accel_hold - usual_accel_hold < 0.12 and accel_hold_gap < 0.12,
		string.format("%s: a three-frame stall during heavy acceleration keeps the car still in the shot (%.3f m, %.3f m without them)", Presets.label(), late_accel_hold, usual_accel_hold))

	local function brake_step(speed)
		return function()
			world.gas, world.brake = false, true
			speed[1] = math.max(10, speed[1] - 22 * DT)
			ride(speed[1], math.rad(-math.min(8, (50 - speed[1]) * 0.22)))
		end
	end
	reset_car(preset, 50)
	local usual_brake_hold = drive(120, nil, brake_step({ 50 }))
	reset_car(preset, 50)
	local late_brake_hold, brake_hold_gap = drive(120, function(i)
		return if i % 31 == 7 or i % 31 == 8 or i % 31 == 9 then "hold" else nil
	end, brake_step({ 50 }))
	check(late_brake_hold - usual_brake_hold < 0.12 and brake_hold_gap < 0.12,
		string.format("%s: a three-frame stall during hard braking keeps the car still in the shot (%.3f m, %.3f m without them)", Presets.label(), late_brake_hold, usual_brake_hold))

	reset_car(preset, 52)
	local usual_cruise_hold = drive(90, nil, function()
		world.gas = true
		ride(52, 0)
	end)
	reset_car(preset, 52)
	local late_cruise_hold, cruise_hold_gap = drive(90, function(i)
		return if i % 29 == 6 or i % 29 == 7 or i % 29 == 8 then "hold" else nil
	end, function()
		world.gas = true
		ride(52, 0)
	end)
	check(late_cruise_hold - usual_cruise_hold < 0.12 and cruise_hold_gap < 0.12,
		string.format("%s: a three-frame stall at speed keeps the car still in the shot (%.3f m, %.3f m without them)", Presets.label(), late_cruise_hold, usual_cruise_hold))
end
offset_late = true

-- A real impact still drops the carry, even if the next sample is late.
reset_car("b:street_chase", 40)
local rest_y = final_cam().y - world.car.y
seen = table.clone(world.car)
slow = { 0, 0, 0 }
heading = { 0, 1, 0 }
world.speed = 0
tick()
tick()
check(math.abs(final_cam().y - world.car.y - rest_y) < 0.4, string.format("a crash to a stop still carries nothing forward (%.2f m)", final_cam().y - world.car.y - rest_y))

for _, name in names do
	natives[name] = real[name]
end
seen, slow, heading = nil, nil, nil
world.speed, world.gas, world.brake = 0, false, false
face(0)
world.car.z = 30.55
Presets.reset_to_default()
