-- The script reads the car a frame late: every preset, against the car the game has
local Presets = require("cinecam_presets")
local Combat_ = require("cinecam_combat")
local Collision = require("cinecam_collision")
local Director = require("cinecam_director")
world.in_vehicle, world.skip_hud = true, true
Config.set("cam_mode", "auto")
Config.set("drunk_enabled", false)
tick(10)
if not world.cam.rendering then press(0x72) end
tick(80)
;(function()
	print("-- the script reads the car a frame late: every preset, against the car the game has")
	local names = { "ENTITY::GET_ENTITY_COORDS", "ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "ENTITY::GET_ENTITY_VELOCITY" }
	local real = {}
	for _, name in names do real[name] = natives[name] end
	local old_dt, old_frame, old_hud = DT, world.frame_time, world.skip_hud
	local seen, was, slow = nil, nil, { 0, 0, 0 }
	natives[names[1]] = function(h)
		if h == world.veh_handle and seen then return seen.x, seen.y, seen.z end
		return real[names[1]](h)
	end
	natives[names[2]] = function(h, x, y, z)
		if h == world.veh_handle and seen then return seen.x, seen.y, seen.z end
		return real[names[2]](h, x, y, z)
	end
	natives[names[3]] = function() return slow[1], slow[2], slow[3] end
	world.skip_hud, world.gas, world.brake = true, true, false
	Config.set("drunk_enabled", false)
	Config.set("speed_rumble", false)
	Config.set("speed_fov", 0)
	local heading = 0
	local function frame(ms, late, turn, speed)
		heading += math.rad(turn or 0) * ms / 1000
		world.fwd.x, world.fwd.y, world.fwd.z = -math.sin(heading), math.cos(heading), 0
		world.speed = speed
		slow = { world.fwd.x * speed, world.fwd.y * speed, 0 }
		was = table.clone(world.car)
		world.car.x += slow[1] * ms / 1000
		world.car.y += slow[2] * ms / 1000
		DT, world.frame_time = ms / 1000, ms / 1000
		seen = if late then was else table.clone(world.car)
		tick()
		local cam = final_cam()
		return cam.x - world.car.x, cam.y - world.car.y, cam.z - world.car.z
	end
	-- Milliseconds and lateness as recorded at 162 km/h, then the once-a-second beat of an open phone.
	for _, preset in Presets.list() do
		if preset.builtin then
			for _, turn in { 0, 25 } do
				world.fwd.x, world.fwd.y, heading = 0, 1, 0
				Presets.apply(preset.key)
				world.gp_yaw = car_yaw_deg()
				for _ = 1, 240 do frame(17, false, turn, 45) end
				local lx, ly, lz = frame(17, false, turn, 45)
				local shot = Director.shot()
				local worst, usual = 0, 0
				local function step(x, y, z)
					local distance = math.sqrt((x - lx)^2 + (y - ly)^2 + (z - lz)^2)
					lx, ly, lz = x, y, z
					-- A deliberate edit changes the boom in one frame. Measure
					-- late-read jitter within each shot, including moving cutaways.
					if shot ~= Director.shot() then
						shot = Director.shot()
						return 0
					end
					return distance
				end
				-- A turning flight shot swings by itself. Only count what the late reads add.
				for _ = 1, 90 do
					local x, y, z = frame(17, false, turn, 45)
					usual = math.max(usual, step(x, y, z))
				end
				for i = 1, 180 do
					local late = i % 59 == 20 or (i >= 100 and i <= 102)
					local x, y, z = frame(if i == 101 then 20 else 17, late, turn, 45)
					worst = math.max(worst, step(x, y, z))
				end
				check(worst - usual < 0.12, string.format("%s %s: late reads never move the car in the shot (%.2f m, %.2f m without them)", Presets.label(), if turn == 0 then "straight" else "turning", worst, usual))
			end
		end
	end
	Presets.apply("b:rider_close")
	heading = 0
	for _ = 1, 200 do frame(17, false, 0, 45) end
	-- A car that really stops, crashes or is moved elsewhere must not leave the lens ahead of it.
	local _, rest = frame(17, false, 0, 45)
	slow = { 0, 0, 0 }
	for _ = 1, 3 do seen = table.clone(world.car) world.speed = 0 tick() end
	check(math.abs(final_cam().y - world.car.y - rest) < 0.35, string.format("a crash to a stop carries nothing forward (%.2f m)", final_cam().y - world.car.y - rest))
	for _ = 1, 200 do frame(17, false, 0, 45) end
	slow = { 0, 45, 0 }
	for _ = 1, 4 do seen = table.clone(world.car) tick() end
	check(math.abs(final_cam().y - world.car.y - rest) < 0.35, string.format("a car held still with a leftover speed carries nothing (%.2f m)", final_cam().y - world.car.y - rest))
	seen = nil
	for _, name in names do natives[name] = real[name] end
	world.speed, world.gas, world.skip_hud = 0, false, old_hud
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	DT, world.frame_time = old_dt, old_frame
	Config.set("speed_fov", 1)
end)()
