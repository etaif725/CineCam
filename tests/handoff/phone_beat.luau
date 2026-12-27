-- Phone beat: once a second the script runs early, reads the car a frame late, then runs late
start_driving("auto")
world.skip_hud = true
world.gas = true
Config.set("speed_rumble", false)
Config.set("speed_fov", 0)

local names = { "ENTITY::GET_ENTITY_COORDS", "ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "ENTITY::GET_ENTITY_FORWARD_VECTOR", "ENTITY::GET_ENTITY_VELOCITY" }
local real = {}
for _, name in names do
	real[name] = natives[name]
end
local seen, seen_fwd, vel = nil, nil, { 0, 0, 0 }
natives[names[1]] = function(h)
	if h == world.veh_handle and seen then
		return seen.x, seen.y, seen.z
	end
	return real[names[1]](h)
end
natives[names[2]] = function(h, x, y, z)
	if h == world.veh_handle and seen then
		return seen.x, seen.y, seen.z
	end
	return real[names[2]](h, x, y, z)
end
natives[names[3]] = function(h)
	if h == world.veh_handle and seen_fwd then
		return seen_fwd.x, seen_fwd.y, seen_fwd.z
	end
	return real[names[3]](h)
end
natives[names[4]] = function()
	return vel[1], vel[2], vel[3]
end

local GAME, SPEED, CLIMB = 0.021, 25, 0.04
local heading = 0
-- One 21 ms game frame. host is what VISE reports, late repeats the last car sample.
local function frame(turn: number, host: number, late: boolean)
	local was, was_fwd = table.clone(world.car), table.clone(world.fwd)
	heading += math.rad(turn) * GAME
	local flat = math.sqrt(1 - CLIMB * CLIMB)
	world.fwd.x, world.fwd.y, world.fwd.z = -math.sin(heading) * flat, math.cos(heading) * flat, CLIMB
	world.speed = SPEED
	vel = { world.fwd.x * SPEED, world.fwd.y * SPEED, CLIMB * SPEED }
	world.car.x += vel[1] * GAME
	world.car.y += vel[2] * GAME
	world.car.z += vel[3] * GAME
	DT, world.frame_time = host, GAME
	seen, seen_fwd = if late then was else nil, if late then was_fwd else nil
	tick()
	local c = world.cam
	return { c.x - world.car.x, c.y - world.car.y, c.z - world.car.z, c.yaw }
end

-- How unevenly the camera moves around the car: the change in its step from one frame to the next.
local function chop(turn: number, frames: number, beat: boolean): (number, number)
	local last = frame(turn, GAME, false)
	local now = frame(turn, GAME, false)
	local step = { now[1] - last[1], now[2] - last[2], now[3] - last[3], ((now[4] - last[4] + 180) % 360) - 180 }
	last = now
	local worst, worst_yaw = 0, 0
	for i = 1, frames do
		local k = i % 48
		if beat and k == 10 then
			now = frame(turn, 0.012, true)
		elseif beat and k == 11 then
			now = frame(turn, 0.030, false)
		else
			now = frame(turn, GAME, false)
		end
		local s = { now[1] - last[1], now[2] - last[2], now[3] - last[3], ((now[4] - last[4] + 180) % 360) - 180 }
		worst = math.max(worst, math.sqrt((s[1] - step[1]) ^ 2 + (s[2] - step[2]) ^ 2 + (s[3] - step[3]) ^ 2))
		worst_yaw = math.max(worst_yaw, math.abs(s[4] - step[4]))
		step, last = s, now
	end
	return worst, worst_yaw
end

for _, key in { "b:street_chase", "b:rider_close", "b:cinematic", "b:low_tight" } do
	for _, turn in { 0, 30 } do
		Presets.apply(key)
		world.gp_yaw = car_yaw_deg()
		for _ = 1, 200 do
			frame(turn, GAME, false)
		end
		local calm, calm_yaw = chop(turn, 96, false)
		local rough, rough_yaw = chop(turn, 144, true)
		check(rough - calm < 0.004 and rough_yaw - calm_yaw < 0.05,
			string.format("%s %s: the phone beat leaves the camera moving evenly (%.1f mm, %.2f deg; calm %.1f mm, %.2f deg)",
				Presets.label(), if turn == 0 then "straight" else "turning", rough * 1000, rough_yaw, calm * 1000, calm_yaw))
	end
end
