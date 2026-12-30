local drive, car = world.drive_fixture()
world.veh_handle = VEH
world.car = { x = 0, y = 0, z = 30 }
world.routes[0] = { { 0, 0, 30 }, { 0, 500, 30 } }
world.boxes = {}
car.task_only = true
local ctx = {
	veh = VEH, ped = PED, driver_confirmed = true, drive_allowed = true, mission = false,
	px = 0, py = 0, pz = 30, fx = 0, fy = 1, steer = 0,
	motion = { speed = 0, vx = 0, vy = 0, turn_rate = 0, confident = false },
}
local cfg = { drive_profile = "standard", drive_arrival = true }
local gps = {
	source = "waypoint", age = 0, confident = true, complete = true, fresh = true,
	remaining = 500, progress = 0, destination = { x = 0, y = 500, z = 30 },
}
local occupant, narrow, airborne, equipped, rules, brake = nil, false, false, false, true, false
local taps, releases, boosts = 0, 0, 0
natives["ENTITY::_IS_ANY_ENTITY_NEAR_POINT"] = function(kind, x, y, z, radius)
	assert(kind == 1 or kind == 2)
	if occupant == "missing" then return nil end
	if not occupant or occupant[1] ~= kind then return false end
	return (x-occupant[2])^2 + (y-occupant[3])^2 < radius^2
end
natives["PATH::IS_POINT_ON_ROAD"] = function(x, y, z, veh)
	assert(veh == VEH)
	return not narrow or math.abs(x) <= 3
end
natives["VEHICLE::_SET_VEHICLE_FOLLOWS_TRAFFIC_RULES"] = function(veh, on)
	assert(veh == VEH and car.task)
	rules = on
end
natives["VEHICLE::IS_VEHICLE_ON_ALL_WHEELS"] = function() return not airborne end
natives["VEHICLE::_IS_VEHICLE_HANDBRAKE_ON"] = function() return brake end
natives["VEHICLE::SET_VEHICLE_HANDBRAKE"] = function(veh, on)
	assert(veh == VEH and car.task)
	brake = on
	if on then taps += 1 else releases += 1 end
end
natives["VEHICLE::_HAS_NITROUS"] = function() return equipped end
natives["PAD::SET_CONTROL_VALUE_NEXT_FRAME"] = function(pad, hash, value)
	assert(pad == 0 and hash == 0xC0531F82 and value == 1)
	boosts += 1
	return true
end
local function frame() return drive.tick(1/60, ctx, cfg, gps) end
local function run(n)
	for _ = 1, n do assert(frame() == nil) end
end
local function obey()
	return rules and bit32.band(tonumber(car.style), 131) == 131
end
local function start()
	drive.toggle()
	assert(frame() == "drive.started")
end

car.red = true
start()
run(4)
check(obey(), "one clear reading is not enough to pass a signal")
run(24)
check(not rules and bit32.band(tonumber(car.style), 131) == 3 and car.speed <= 8.5,
	"empty red crossing relaxes signal compliance but keeps pedestrian and vehicle avoidance")
for _, obstacle in { { 2, -19, 14 }, { 2, 19, 14 }, { 1, 4, 8 }, "missing" } do
	occupant = obstacle
	run(8)
	check(obey(), "cross traffic, pedestrians or missing readings restore normal rules")
	occupant = nil
	run(16)
end
check(drive.stop() == "drive.stopped" and rules, "manual Stop restores the vehicle's normal traffic rules")

car.red = false
ctx.motion = { speed = 12, vx = 0, vy = 12, turn_rate = 0.22, confident = true }
gps.turn = { angle = 90, ahead = 4, entry = 4, cx = 0, cy = 4, z = 30, ax = 0, ay = 1, ex = -1, ey = 0 }
start()
run(24)
check(taps == 0, "Standard uses grip on a wide bend")
cfg.drive_profile, narrow = "mad_max", true
run(18)
check(taps == 0, "narrow roads exclude a handbrake turn")
narrow, gps.turn.angle, gps.turn.uturn = false, 155, true
run(20)
check(taps == 0 and car.speed <= 4.5, "hairpins demand braking and grip instead of a slide")
gps.turn.angle, gps.turn.uturn, airborne = 90, false, true
run(10)
check(taps == 0, "all wheels must be on the road")
airborne, ctx.motion.turn_rate = false, -0.22
run(10)
check(taps == 0, "opposite yaw never initiates a drift")
ctx.motion.turn_rate = 0.22
run(1)
check(taps == 1 and brake, "wide clear Mad Max bend triggers one handbrake tap at turn-in")
ctx.motion.vx, ctx.motion.vy = 6, 10
run(1)
check(not brake and releases == 1, "slip releases the handbrake next frame")
ctx.motion.vx, ctx.motion.vy = 0, 12
run(60)
check(taps == 1, "no repeated taps during recovery")
drive.stop()
start()
run(10)
ctx.brake = true
check(brake and frame() == "drive.takeover" and not brake and rules and not car.task,
	"pedal takeover during a slide releases the handbrake and restores traffic rules")

ctx.brake, gps.turn = false, nil
ctx.motion.speed, ctx.motion.vy, ctx.motion.turn_rate = 15, 15, 0
start()
run(30)
check(boosts == 0 and car.torque==0.32, "no nitrous kit uses torque without a PAD request")
equipped, occupant = true, { 2, 0, 65 }
run(25)
check(boosts == 0 and car.torque==0, "traffic beyond the immediate intersection interrupts turbo")
occupant = nil
gps.turn = { angle = 65, ahead = 45, entry = 45 }
run(25)
check(boosts==0 and car.missionSpeed==20, "a bend inside the braking horizon prevents NOS and slows the mission")
gps.turn = nil
run(135)
check(boosts > 0, "an equipped car requests NOS on a long, empty straight")
local count = boosts
cfg.drive_profile = "chill"
run(24)
check(boosts == count and car.starts-car.refreshes == 4 and car.refreshes==4, "one approach and release, then changing to Chill ends boost")
drive.stop()

-- 58 ft to a left turn, red signal, adjacent parked car, pedestrians off the lane.
cfg.drive_profile, car.red = "mad_max", true
ctx.motion = { speed = 0, vx = 0, vy = 0, turn_rate = 0, confident = false }
gps.turn = { angle = 90, ahead = 17.68, entry = 17.68, ex=-1,ey=0 }
occupant = { 2, 6, 12 }
start()
check(not rules and tonumber(car.style)==0x04109032 and car.speed==10.5 and car.missionSpeed==10.5,
	"Mad Max ignores the red without launching at Race speed into the left turn")
local styles, requests = #car.styles, #car.requests
for _ = 1, 3 do
	occupant = nil
	run(22)
	occupant = { 1, -5, 14 }
	run(16)
end
check(#car.styles == styles + 1 and #car.requests == requests + 1 and not rules,
	"first red signal reasserts the style once, pedestrian scans do not shorten the hold timer")
run(21)
check(#car.styles == styles + 2 and #car.requests == requests + 2 and not rules
	and bit32.band(tonumber(car.style), 128) == 0 and car.max==10.5 and car.starts-car.refreshes == 5,
	"stationary Mad Max reasserts pace without a restart or a sidewalk-triggered hold")
cfg.drive_profile = "standard"
run(1)
check(obey(), "leaving Mad Max restores normal traffic behavior on an occupied crossing")
cfg.drive_profile = "mad_max"
run(1)
check(not rules and tonumber(car.style)==0x04109032, "switching back immediately disables traffic compliance")
check(drive.stop() == "drive.stopped" and rules, "Stop restores rules even with a pedestrian in the crossing scan")

-- An actor well outside the path should not block acceleration or turn-in.
car.red, occupant, gps.turn = false, {1, -10, 14}, nil
ctx.motion = { speed=12, vx=0, vy=12, turn_rate=0.065, confident=true }
gps.remaining = 85
start()
local before = boosts
run(12)
ctx.nitro = true
run(30)
check(boosts-before >= 35 and string.find(table.concat(world.logs,"\n"),"NOS active confirmed",1,true),
	"Mad Max holds the boost after activation on a shorter straight")
ctx.nitro = false
run(30)
local after = boosts
run(60)
check(boosts==after, "the burst ends even if the car stays on a clear straight")
run(85)
check(boosts>after, "Mad Max can boost again in under four seconds")
local tapsBefore = taps
ctx.motion.speed,ctx.motion.vy,ctx.motion.turn_rate = 23,23,0.18
gps.turn = { angle=50, ahead=0, entry=10, cx=0, cy=3, z=30, ax=0, ay=1, ex=-1, ey=0 }
gps.progress = 13
run(1)
check(car.footBrake and not brake,"Race brakes before trying to rotate a fast car")
ctx.motion.speed,ctx.motion.vy = 13,13
run(3)
check(brake and taps==tapsBefore+1, "a recent boost does not lock out a wide bend just past turn-in")
run(130)
check(not brake and taps==tapsBefore+1, "the same corner cannot trigger two handbrake taps")
gps.turn = nil
gps.progress, gps.remaining = 0,500
ctx.motion.turn_rate = 0
occupant = {1,0,10}
before = boosts
run(240)
check(boosts==before, "a pedestrian in the actual runway prevents NOS")
drive.stop()
