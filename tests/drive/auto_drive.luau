local Drive = require("cinecam_drive")
local function fixture()
	local drive, car = world.drive_fixture()
	local ctx = {
		ped = PED, veh = VEH, driver_confirmed = true, mission = false, drive_allowed = true,
		steer = 0, gas = false, brake = false, menu = false, motion = { speed = 10 },
	}
	local cfg = { drive_profile = "standard", drive_arrival = true }
	local gps = {
		source = "waypoint", age = 0.1, confident = true, complete = true, fresh = true,
		remaining = 500, progress = 0, destination = { x = 0, y = 500, z = 30 },
	}
	world.routes = { [0] = { { 0, 0, 30 }, { 0, 500, 30 } } }
	world.car = { x = 0, y = 0, z = 30 }
	world.native_counts = {}

	local function frame(dt)
		return drive.tick(dt or 1 / 60, ctx, cfg, gps)
	end
	local function start()
		drive.toggle()
		return frame()
	end
	return drive, car, ctx, cfg, gps, frame, start
end

do
	local drive, car, ctx, cfg, gps, frame = fixture()
	check(Drive.available() and drive.available() and not Drive.needed(), "supported host awaits an explicit start")
	local resolve = vise.native.resolve
	vise.native.resolve = function(name)
		return if name == "VEHICLE::_SET_AUTOPILOT_ACTIVE" then nil else resolve(name)
	end
	__cache.cinecam_drive = nil
	local unavailable = require("cinecam_drive")
	__cache.cinecam_drive, vise.native.resolve = Drive, resolve
	unavailable.toggle()
	check(not unavailable.available() and unavailable.needed() and not unavailable.active(), "missing release native disables the adapter")
	check(unavailable.tick(1 / 60, ctx, cfg, gps) == "drive.unavailable" and not unavailable.needed()
		and next(world.native_counts) == nil, "unsupported host cannot issue a drive task")
	drive.toggle()
	drive.toggle()
	check(not drive.needed() and frame() == nil, "a withdrawn start stays idle")
	drive.toggle()
	drive.stop()
	check(frame() == nil and next(world.native_counts) == nil, "an early return drops a pending start")
	drive.toggle()
	check(car.starts == 0 and frame() == "drive.started" and drive.active() and drive.needed(), "start waits for a validated frame")
	drive.toggle()
	drive.toggle()
	check(car.stops == 0 and drive.tick() == "drive.stopped" and not drive.needed(), "queued Stop wins even without another context")
	check(drive.stop() == nil and frame() == nil and car.starts == 1 and car.stops == 1, "shutdown and idle frames are idempotent")
end

local function unmatched(p)
	p.confident, p.remaining, p.fallbackRemaining = false, math.huge, 500
	p.mismatch = "motion"
end

local function reject(label, change)
	local drive, car, ctx, cfg, gps, frame, start = fixture()
	change(ctx, gps, car)
	check(start() == "drive.unavailable" and not drive.needed() and car.starts == 0 and car.stops == 0
		and frame() == nil, "decline " .. label .. " without touching a task")
end

reject("unknown mission state", function(c) c.mission = nil end)
reject("active mission", function(c) c.mission = true end)
reject("unconfirmed driver", function(c) c.driver_confirmed = false end)
reject("excluded vehicle or gameplay", function(c) c.drive_allowed = false end)
reject("missing permission", function(c) c.drive_allowed = nil end)
reject("invalid vehicle", function(c) c.veh = string.rep("\0", 16) end)
reject("missing player", function(c) c.ped = nil end)
reject("held brake", function(c) c.brake = true end)
reject("held gas", function(c) c.gas = true end)
reject("deliberate steering", function(c) c.steer = -0.5 end)
reject("old preview", function(_, p) p.age = 1 end)
reject("failed GPS refresh", function(_, p) p.fresh = false end)
reject("unmatched waypoint without a distance estimate", function(_, p) p.confident = false end)
reject("corrupt fallback distance", function(_, p) unmatched(p) p.fallbackRemaining = math.huge end)
reject("stale unmatched waypoint", function(_, p) unmatched(p) p.fresh = false end)
reject("incomplete unmatched waypoint", function(_, p) unmatched(p) p.complete = false end)
reject("changed unmatched waypoint", function(_, p) unmatched(p) world.routes[0][2][2] = 600 end)
reject("no endpoint", function(_, p) p.destination = nil end)
reject("mission preview", function(_, p) p.source = "mission" end)
reject("non-finite remaining distance", function(_, p) p.remaining = math.huge end)
reject("non-finite speed", function(c) c.motion.speed = 0 / 0 end)
reject("corrupt final node", function() world.routes[0][2][2] = 0 / 0 end)
reject("mission slot alone", function() world.routes[1], world.routes[0] = world.routes[0], nil end)
reject("same XY on another floor", function() world.routes[0][2][3] = 38 end)
reject("capped route", function(_, p) p.complete = false end)
reject("a truncated endpoint reported complete", function()
	world.routes[0] = table.create(401, { 0, 500, 30 })
	world.routes[0][401] = { 0, 750, 30 }
end)
reject("existing task", function(_, _, car) car.task = true end)
reject("existing autopilot switch", function(_, _, car) car.flag = true end)
reject("ambiguous ownership", function(_, _, car) car.id = {} end)
reject("unknown autopilot state", function(_, _, car) car.flag = nil end)
reject("missing native", function() natives["TASK::_TASK_VEHICLE_IS_AUTOPILOT_ACTIVE"] = nil end)

do
	local drive, car, ctx, _, gps, frame, start = fixture()
	unmatched(gps)
	ctx.motion.speed = 0
	gps.turn = { angle = 155, ahead = 0, in_progress = true }
	check(start() == "drive.started" and car.speed == 15, "a parked start uses the waypoint and ignores untrusted turns")
	for _ = 1, 12 do assert(frame(0.25) == nil) end
	gps.confident, gps.remaining, gps.turn = true, 510, nil
	frame(0.25)
	check(car.speed == 13 * 1.45 and car.starts == 1, "a confirmed road restores normal cruise on the same task")
	unmatched(gps)
	frame(0.25)
	check(car.speed == 15 and car.starts == 1 and drive.engaged(), "losing the camera match alone keeps the task")
	ctx.brake = true
	check(frame() == "drive.takeover" and car.stops == 1 and not drive.needed(), "takeover works during waypoint fallback")
end

do
	local drive, car, ctx, _, gps, frame, start = fixture()
	unmatched(gps)
	car.delayed = true
	assert(start() == nil)
	car.task = true
	check(frame() == "drive.started" and car.starts == 1, "delayed activation survives an unmatched preview")
	world.routes[0] = nil
	check(frame() == "drive.lost" and car.stops == 1 and not drive.needed(), "waypoint loss still releases immediately")
end

do
	local drive, car, ctx, _, gps, frame, start = fixture()
	unmatched(gps)
	assert(start() == "drive.started")
	gps.fallbackRemaining, ctx.motion.speed = 2, 0
	world.car.y = 499
	for _ = 1, 5 do assert(frame(0.1) == nil) end
	check(car.braking and not car.task and frame(0.1) == "drive.arrived" and car.stops == 1 and not drive.needed(),
		"waypoint fallback still requires a sustained stop near the endpoint")
end

for _, failure in { "start_error", "refuse" } do
	local drive, car, _, _, _, frame, start = fixture()
	car[failure] = true
	check(start() == "drive.unavailable" and frame() == nil and not drive.needed() and car.starts == 1
		and car.stops == 0 and not car.allowed, failure .. " never announces a trip or retries the task")
end

do
	local drive, car, _, _, _, frame, start = fixture()
	car.delayed = true
	assert(start() == nil)
	for _ = 1, 3 do assert(frame(0.25) == nil) end
	check(frame(0.25) == "drive.unavailable" and not drive.needed() and car.starts == 1 and car.stops == 1
		and not car.allowed, "unconfirmed start times out and rolls back both switches")
end

-- Exact live failure: the coordinate task drives for minutes with a false
-- vehicle flag. Neither turning off that flag nor withdrawing permission stops it.
for _, action in { "gas", "brake", "menu", "gps", "arrival", "override", "timeout" } do
	local _, car, ctx, cfg, gps = fixture()
	car.task_only = true
	local function tick() return Drive.tick(0.1, ctx, cfg, gps) end
	Drive.toggle()
	assert(tick() == "drive.started" and car.task and not car.flag)
	for _ = 1, 20 do assert(tick() == nil) end
	cfg.drive_profile = "mad_max"
	assert(tick() == nil)
	check(car.max == car.speed and car.missionSpeed==60 and #car.styles == 1 and car.starts == 2 and car.refreshes == 1,
		"task-only trip accepts a profile change on the next frame: " .. action)
	local expected = "drive.takeover"
	if action == "menu" then
		Drive.toggle()
		expected = "drive.stopped"
	elseif action == "gas" or action == "brake" then
		ctx[action] = true
	elseif action == "gps" then
		world.routes[0] = nil
		expected = "drive.lost"
	else
		world.car.y, gps.remaining, ctx.motion.speed = 482, 18, 6
		assert(tick() == nil)
		world.routes[0], gps = nil, nil
		check(tick() == nil and not car.task and car.braking and car.halts == 1 and Drive.active(),
			"GPS retirement cancels the task before final braking: " .. action)
		if action == "override" then
			ctx.gas = true
		elseif action == "arrival" then
			world.car.y, ctx.motion.speed = 499, 0
			for _ = 1, 5 do assert(tick() == nil) end
			expected = "drive.arrived"
		else
			local result
			for _ = 1, 55 do
				result = tick()
				if result then break end
			end
			check(result == "drive.lost" and not Drive.needed() and not car.task and not car.braking,
				"failed braking times out without reissuing the navigation task")
			continue
		end
	end
	local expectedStarts = if action=="arrival" or action=="override" then 3 else 2
	check(tick() == expected and not Drive.needed() and car.clears == 1 and car.starts == expectedStarts
		and not car.task and not car.braking and not car.allowed, "full release on " .. action)
end

-- Use the exact singleton bound to vise.native. There is no task_id on this path.
for _, action in { "confirm", "stop", "pedal", "timeout", "busy" } do
	local _, car, ctx, cfg, gps = fixture()
	local function tick_drive() return Drive.tick(0.1, ctx, cfg, gps) end
	car.delayed = true
	car.task = action == "busy"
	Drive.toggle()
	local message = tick_drive()
	if action == "busy" then
		check(message == "drive.unavailable" and car.starts == 0 and car.stops == 0 and not car.allowed,
			"live adapter leaves an existing driving task alone")
		continue
	end
	assert(message == nil and Drive.active() and not Drive.engaged() and car.allowed and car.flag and car.starts == 1)
	if action == "confirm" then
		car.task = true
		check(tick_drive() == "drive.started" and Drive.engaged(), "deferred activation confirms on both flags")
		cfg.drive_profile = "hurry"
		for _ = 1, 3 do tick_drive() end
		check(#car.requests == 1 and car.starts == 1, "live pace change does not reissue the task")
		Drive.toggle()
		message = tick_drive()
	elseif action == "stop" then
		Drive.toggle()
		message = tick_drive()
	elseif action == "pedal" then
		ctx.brake = true
		message = tick_drive()
	else
		for _ = 1, 12 do
			message = tick_drive()
			if message then break end
		end
	end
	local expected = if action == "pedal" then "drive.takeover" elseif action == "timeout" then "drive.unavailable" else "drive.stopped"
	check(message == expected and not Drive.needed() and not car.allowed and not car.flag and not car.task
		and car.stops == 1 and car.starts == 1, "live adapter releases once: " .. action)
end

local function interrupt(label, change, expected)
	local drive, car, ctx, _, gps, frame, start = fixture()
	assert(start() == "drive.started")
	change(ctx, gps, car)
	check(frame() == expected and not drive.active() and not drive.needed() and car.stops == 1
		and frame() == nil and car.starts == 1, label .. " releases the original vehicle immediately and never resumes")
end

interrupt("gas", function(c) c.gas = true end, "drive.takeover")
interrupt("brake", function(c) c.brake = true end, "drive.takeover")
interrupt("left turn", function(c) c.steer = 0.3 end, "drive.takeover")
interrupt("right turn", function(c) c.steer = -0.3 end, "drive.takeover")
interrupt("vehicle replacement", function(c) c.veh = "OTHER_HANDLE_001" end, "drive.lost")
interrupt("player replacement", function(c) c.ped = "OTHER_HANDLE_002" end, "drive.lost")
interrupt("passenger seat", function(c) c.driver_confirmed = false end, "drive.lost")
interrupt("unknown mission status", function(c) c.mission = nil end, "drive.lost")
interrupt("unsafe gameplay", function(c) c.drive_allowed = false end, "drive.lost")
interrupt("stale GPS", function(_, p) p.fresh = false end, "drive.lost")
interrupt("incomplete geometry", function(_, p) p.complete = false end, "drive.lost")
interrupt("waypoint removed between refreshes", function() world.routes[0] = nil end, "drive.lost")
interrupt("destination replaced in both sources", function(_, p)
	p.destination.y, world.routes[0][2][2] = 600, 600
end, "drive.lost")
interrupt("end node moved before the preview refreshed", function() world.routes[0][2][3] += 10 end, "drive.lost")
do
	local drive, car, ctx, cfg, gps, frame, start = fixture()
	assert(start() == "drive.started")
	world.routes[0][2][1] = 3
	check(frame() == nil and drive.active(), "minor endpoint resnap on the same level keeps the trip")
	assert(drive.tick(0.25,ctx,cfg,nil) == nil)
	check(frame(0.25) == nil and car.starts == 1 and car.stops == 0, "brief preview gap with verified endpoint does not cancel")
	assert(drive.tick(0.25,ctx,cfg,nil) == nil)
	assert(drive.tick(0.25,ctx,cfg,nil) == nil)
	check(drive.tick(0.01,ctx,cfg,nil) == "drive.lost" and car.stops == 1, "a prolonged display outage hands control back")
end
local read_point = natives["PATH::_GET_POINT_OF_ROUTE_IN_GPS_SLOT"]
interrupt("GPS read exception", function() natives["PATH::_GET_POINT_OF_ROUTE_IN_GPS_SLOT"] = function() error("lost") end end, "drive.lost")
natives["PATH::_GET_POINT_OF_ROUTE_IN_GPS_SLOT"] = read_point

for _, action in { "poll", "takeover", "unload" } do
	local drive, car, ctx, cfg, _, frame, start = fixture()
	assert(start() == "drive.started")
	car.id = {} -- Same car, same ped, both flags still true. The task changed.
	cfg.drive_profile = "mad_max"
	ctx.brake = action == "takeover"
	local message = if action == "unload" then drive.stop() else frame(0.25)
	check(message == "drive.lost" and not drive.needed() and car.stops == 0 and #car.requests == 0
		and car.task and car.flag, action .. " never modifies a replacement task")
end

do
	local drive, car, _, cfg, _, frame, start = fixture()
	assert(start() == "drive.started")
	cfg.drive_profile = "hurry"
	natives["VEHICLE::_GET_SEGMENT_SPEED_LIMIT_FOR_VEHICLE"] = function()
		car.id = {} -- a replacement between the per-frame poll and pace write
		return 13
	end
	check(frame(0.25) == "drive.lost" and car.stops == 0 and #car.requests == 0 and not drive.needed(),
		"ownership is checked again at the write boundary")
end

do
	local drive, car, _, _, _, frame, start = fixture()
	assert(start() == "drive.started")
	car.id, car.flag, car.task = nil, false, false
	check(frame() == "drive.lost" and not drive.active() and car.stops == 0 and car.starts == 1,
		"external cancellation never restarts the task or writes OFF")
end

for _, failure in { "stuck", "stop_error" } do
	local drive, car, _, _, _, frame, start = fixture()
	assert(start() == "drive.started")
	car[failure] = true
	check(drive.stop() == "drive.lost" and frame() == nil and car.stops == 1 and car.clears == 1,
		failure .. " reports a failed release and never clears again in the background")
	if car.stuck then
		car.stuck = false
		check(drive.active() and not drive.engaged() and drive.stop() == "drive.stopped" and not car.task,
			"an unconfirmed release keeps Stop available for a manual retry")
	else
		check(not car.task and not drive.needed(), "switch error cannot strand a live task")
	end
end

do
	local drive, car, _, cfg, _, frame, start = fixture()
	assert(start() == "drive.started")
	car.pace_error, cfg.drive_profile = true, "sloth"
	check(frame(0.25) == "drive.lost" and not drive.active() and car.stops == 1,
		"a failed speed request gives up the trip")
end

do
	local drive, car, ctx, cfg, gps, frame, start = fixture()
	cfg.road_enabled, cfg.arrows_enabled = false, false
	ctx.motion.speed = 0
	assert(start() == "drive.started")
	for i = 1, 1200 do
		cfg.preset = if i % 2 == 0 then "movie" else "drone"
		cfg.enabled, ctx.look, ctx.menu = i % 3 == 0, i % 4 == 0, i % 5 == 0
		ctx.steer = if ctx.menu then 1 else -0.09
		assert(frame(1 / 30) == nil)
	end
	check(drive.active() and car.starts == 1 and car.stops == 0 and #car.requests == 0,
		"40 s at a light tolerates menu sticks, drift, free look and camera changes with both overlays off")
	ctx.menu, ctx.steer, ctx.motion.speed = false, 0, 6
	for _ = 1, 60 do
		gps.remaining -= 1.5
		assert(frame(0.25) == nil)
	end
	check(drive.active() and car.starts == 1, "normal forward progress survives GPS origin resets")
	for _ = 1, 39 do
		assert(frame(0.25) == nil)
	end
	check(frame(0.25) == "drive.lost" and not drive.active() and car.stops == 1 and car.starts == 1,
		"ten moving seconds without progress hand back once, with no resets")
end

do
	local drive, car, _, cfg, gps, frame, start = fixture()
	cfg.drive_profile = "sloth"
	assert(start() == "drive.started")
	local increasing = car.speed <= car.limit
	for _, profile in { "chill", "standard", "hurry", "mad_max" } do
		local before = car.speed
		cfg.drive_profile = profile
		frame(0.25)
		increasing = increasing and car.speed > before
	end
	check(increasing and #car.requests == 4 and car.starts == 2 and car.refreshes == 1, "only entering Race replaces the vehicle pace")
	check(car.speed == 60, "Mad Max requests full open-road pace on a slow street")
	car.limit = 5
	frame(0.25)
	check(car.speed == 60, "Mad Max ignores the posted limit")
	cfg.drive_profile, car.limit = "hurry", 13
	frame(0.25)
	frame(0.25)
	local changes = #car.requests
	local normal = car.speed
	for _, bad in { 1000, -1, 0 / 0, math.huge, 32, 13.1 } do
		car.limit = bad
		frame(0.25)
	end
	check(#car.requests == changes and car.speed == normal, "invalid, isolated and tiny limit changes do not churn speed")
	car.limit = 25
	frame(0.25)
	check(car.speed == normal, "a faster road needs confirmation")
	frame(0.25)
	check(car.speed > normal, "agreed higher road limits change cruise speed")
	car.limit_error = true
	for _ = 1, 4 do
		frame(0.25)
	end
	check(car.speed == normal, "sustained loss of road data retires a fast limit")
	car.limit_error, car.limit = false, 10
	cfg.drive_profile = "sloth"
	frame(0.25)
	check(car.speed <= 10, "Sloth respects a lower speed limit on first reading")
	cfg.drive_profile, car.limit = "mad_max", 25
	frame(0.25)
	frame(0.25)
	local fast = car.speed
	gps.turn = { angle = -150, ahead = 40, eta = 2, in_progress = false }
	frame(0.25)
	local approach = car.speed
	check(car.missionSpeed==20,"the vehicle task gets a reduced approach speed before the hairpin")
	gps.turn.angle, gps.turn.in_progress = 150, true
	frame(0.25)
	check(car.speed < approach and approach < fast, "Mad Max slows for a hairpin and holds a tighter cap inside it")
	gps.turn = nil
	frame(0.25)
	check(car.speed==fast and car.starts==6 and car.missionSpeed==60 and drive.stop()=="drive.stopped",
		"one mission reduction and one release for the hairpin approach")
end

do
	local drive, car, ctx, cfg, gps, frame, start = fixture()
	cfg.drive_arrival = false
	assert(start() == "drive.started")
	ctx.motion.speed, gps.remaining = 15, 44
	check(frame() == "drive.approach" and not drive.active() and car.stops == 1 and #car.requests == 0,
		"manual arrival hands back before the endpoint without requesting a stop")
end

for _, offset in { { x = 0, y = 500, z = 37 }, { x = 8, y = 500, z = 30 } } do
	local drive, car, ctx, _, gps, frame, start = fixture()
	assert(start() == "drive.started")
	world.car, gps.remaining, ctx.motion.speed = offset, 1, 0
	check(frame() == "drive.lost" and not drive.active() and car.stops == 1,
		"wrong road level or lateral offset cannot confirm arrival")
end

for _, fps in { 30, 60, 120, 0 } do
	local drive, car, ctx, _, gps, frame, start = fixture()
	assert(start() == "drive.started")
	world.car.y, ctx.motion.speed = 499, 0
	frame(0.25)
	check(drive.active() and car.speed == 13 * 1.45, "passing the endpoint on a loop does not begin arrival")
	gps.remaining, ctx.motion.speed = 17, 8
	frame(0.25)
	check(car.speed < 13 and car.speed > 0, "road distance caps pace on final approach")
	gps.remaining = 1
	frame()
	check(car.braking and not car.task and drive.active(), "cancel navigation and brake before confirming arrival")
	ctx.motion.speed = 0
	for _ = 1, 5 do
		frame(0.1)
	end
	ctx.motion.speed = 1
	frame()
	ctx.motion.speed = 0
	local elapsed, message = 0, nil
	for i = 1, 120 do
		local dt = if fps > 0 then 1 / fps elseif i % 2 == 0 then 0.012 else 0.028
		elapsed += dt
		message = frame(dt)
		if message then
			break
		end
	end
	check(message == "drive.arrived" and elapsed >= 0.59 and elapsed < 0.65 and car.stops == 1
		and frame() == nil and not drive.needed(), "confirm a sustained stop at " .. (if fps > 0 then fps .. " FPS" else "12/28 ms"))
end
