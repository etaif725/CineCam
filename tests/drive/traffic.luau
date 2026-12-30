-- Use actual asynchronous probe buffers and independent vehicle/task flags.
local drive, car = world.drive_fixture()
local lead = "TRAFFIC_CAR_0001"
local other = "TRAFFIC_CAR_0002"
world.veh_handle = VEH
world.entity_types[lead] = 2
world.entity_types[other] = 2
world.routes[0] = { { 0, 0, 30 }, { 0, 500, 30 } }
world.car = { x = 0, y = 0, z = 30 }
local ctx = {
	veh = VEH, ped = PED, driver_confirmed = true, drive_allowed = true, mission = false,
	px = 0, py = 0, pz = 30, fx = 0, fy = 1, steer = 0, motion = { speed = 0 },
}
local cfg = { drive_profile = "standard", drive_arrival = true }
local gps = {
	source = "waypoint", age = 0, confident = true, complete = true, fresh = true,
	remaining = 500, progress = 0, destination = { x = 0, y = 500, z = 30 },
}
local heading, velocity, across = 1, 0, 0
local group, directions = nil, {}
local bias, leftBusy, rightBusy = 0, false, false
natives["PATH::IS_POINT_ON_ROAD"] = function(x,y,z,veh) return veh == VEH end
natives["ENTITY::_IS_ANY_ENTITY_NEAR_POINT"] = function(kind,x,y)
	if kind ~= 2 then return false end
	if group and math.abs(x)<1 then
		for _, pos in group do
			if math.abs(y-pos)<1.7 then return true end
		end
	end
	return (x < -2 and leftBusy) or (x > 2 and rightBusy)
end
natives["ENTITY::GET_ENTITY_FORWARD_VECTOR"] = function(h)
	assert(h == lead or h == other)
	return 0, heading, 0
end
natives["ENTITY::GET_ENTITY_VELOCITY"] = function(h)
	assert(h == lead or h == other)
	return across, velocity, 0
end
local function ahead(gap)
	world.boxes = { { -1, gap + 2.3, 29, 1, gap + 6.9, 32, lead } }
end
local function run(seconds)
	for _ = 1, math.floor(seconds * 60) do
		gps.progress += ctx.motion.speed/60
		gps.remaining = 500-gps.progress
		assert(drive.tick(1/60, ctx, cfg, gps) == nil)
	end
end
local function flags(bits)
	return bit32.band(tonumber(car.style), bits) == bits
end

car.task_only = true
drive.toggle()
assert(drive.tick(1/60, ctx, cfg, gps) == "drive.started")
ahead(8)
car.red = true
run(45)
check(car.resets >= 175 and car.starts == 1 and car.stops == 0 and not car.braking and flags(131)
	and not flags(0x80000), "45 seconds at red keeps the original task, clears only jam time and never tries to pass")
car.red, car.leadRed = false, true
run(10)
local view = drive.roadView(ctx)
check(table.isfrozen(view) and view.signal and view.hazard == "queue" and math.abs(view.gap - 8) < 0.01,
	"camera can read the queued lead and confirmed light without owning the trip")
check(flags(131) and not flags(0x80000), "a queue whose leader is at a red signal is not a roadblock")
car.leadRed = false
run(1)
check(car.speed > 0 and car.speed <= 1.4 and flags(130) and not flags(1), "a large stationary gap requests a controlled crawl")
ahead(3)
run(0.5)
check(flags(131), "normal stopping behavior returns before touching the bumper")
run(6)
check(flags(0x80008) and not flags(512) and car.starts == 1, "a sustained blockage requests an adjacent lane without entering opposing traffic")
world.boxes = {}
run(0.75)
check(car.speed == 13 * 1.45 and not flags(8), "a cleared lane restores the original style and pace")
heading, velocity = -1, -6
ahead(10)
run(1.75)
check(flags(0x80008) and flags(131) and car.speed < 5, "a wrong-way vehicle triggers earlier avoidance and a lower speed")
heading, velocity = 1, 12
run(0.75)
check(car.speed > 12 and car.speed < 13 * 1.45 and not flags(8), "moving traffic does not inherit a blocked lane")
world.boxes = { { 2.5, 6, 29, 4, 10, 32, lead } }
run(1)
check(car.speed == 13 * 1.45 and car.starts == 1 and drive.engaged(), "an adjacent lane cannot hold the trip")
cfg.drive_profile, car.red, velocity = "mad_max", true, 0
run(0.5)
check(car.speed == 60 and car.missionStyle==0x04109032 and not drive.roadView(ctx).phase,
	"Mad Max passes the red without asking for a lane change for a car beside it")
ahead(1)
run(0.35)
check(car.speed > 0 and car.speed < 1, "Mad Max closes the last metre at a crawl")
ahead(0.46)
run(0.4)
check(car.speed == 0 and flags(2) and not flags(1) and not flags(128), "a real obstruction stops Mad Max without enabling traffic compliance")
world.boxes = {}
run(0.75)
check(car.speed == 60 and car.starts == 2 and not flags(128), "Mad Max resumes as soon as the lane clears")
check(drive.stop() == "drive.stopped" and car.clears == 1, "the original vehicle task releases exactly once")

-- The controller grants permission. Only the game's driver may steer
-- while moving, including when the bumper ray clears mid-departure.
natives["VEHICLE::SET_VEHICLE_STEER_BIAS"] = function(veh, value)
	assert(veh == VEH and car.task and math.abs(value) <= 0.34)
	if value ~= 0 and math.sign(value) ~= math.sign(bias) then table.insert(directions,math.sign(value)) end
	bias = value
end
world.npcs = {{ h=lead,x=0,y=20,z=30 }}
car.red = false
ctx.motion = { speed=12, vx=0, vy=12, turn_rate=0, confident=true }
local function closing(gap)
	ahead(gap+2)
	run(0.28)
	ahead(gap)
	run(0.42)
end
drive.toggle()
assert(drive.tick(1/60,ctx,cfg,gps) == "drive.started")
run(0.5)
local function following()
	return #directions==0 and not flags(512) and not drive.roadView(ctx).phase
end
check(following(), "no steering requests on an open road")
ahead(16)
velocity = 15
run(0.6)
check(following(), "a faster car pulling away never triggers a swerve")
velocity = 0
run(0.8)
check(following(), "a constant gap cannot start a pass even when velocity readings suggest it should")
world.boxes = {{0.7,13,29,2.7,17,32,lead}}
run(1)
check(following() and car.speed<12, "repeated edge-only hits can slow the car but never steer it")
world.npcs[1].x = 1.45
closing(10)
check(following(), "a wide vehicle centred outside the lane cannot trigger a swerve")
world.npcs[1].x = 0
ctx.motion.turn_rate = 0.22
closing(12)
check(following(), "no steering toward a car seen along the tangent of a bend")
ctx.motion.turn_rate = 0
across = 1.4
closing(12)
check(following(), "a car changing lanes does not authorize a pass")
across = 0
for _,gap in {14,12,10} do
	world.boxes = {{-0.6,gap+2.3,29,0.6,gap+6.9,32,lead}, {0.7,20,29,2.7,24,32,other}}
	run(0.3)
end
check(following(), "conflicting centre and edge targets never authorize steering")
ahead(14)
run(0.14)
ahead(12)
run(0.14)
world.boxes = {}
run(0.35)
check(following(), "a brief closing hit cannot authorize steering")
closing(16)
check(bias == 0 and car.missionStyle==0x0414923E and car.speed < 16,
	"confirmed pass grants native passing without competing scripted steering")
ctx.px = -1.25
world.boxes = {}
run(0.4)
check(car.speed < 16 and bias == 0 and flags(512), "losing the bumper ray before lateral clearance cannot trigger full throttle")
ctx.px,ctx.fx,ctx.fy = -2.4,-0.16,0.987
run(0.1)
ctx.fx,ctx.fy = 0,1
run(0.15)
check(bias==0 and #directions==0, "steering cannot pulse after the outward move tapers off")
ctx.px, ctx.py = -3.6, 8
run(0.35)
view = drive.roadView(ctx)
check(view.phase == "alongside" and view.passSide == 1 and view.clear, "confirmed left pass exports the clear flank")
check(car.speed == 60 and flags(512) and flags(4) and bias==0, "lateral clearance releases the following cap and retains native avoidance")
group = {35,48}
ctx.py = 29
run(0.5)
ctx.py = 41
run(0.5)
check(bias==0 and #directions==0 and not flags(512) and drive.roadView(ctx).phase=="alongside",
	"1.5 seconds of clear road retires opposing permission without steering between queued cars")
ctx.py = 59
run(0.35)
check(bias==0 and #directions==0 and drive.roadView(ctx).phase=="back",
	"track one return only after the last car and two clear readings")
ctx.px,ctx.py = -0.2,65
run(0.2)
check(not drive.roadView(ctx).phase and view.phase == "alongside", "return ends the camera cue without mutating earlier snapshots")
check(bias == 0 and not flags(512) and not flags(4) and car.starts-car.refreshes == 2
	and string.find(table.concat(world.logs,"\n"), "pass complete: back in lane",1,true),
	"measured lane return releases steering and retains the same route")
group = nil
run(1.7)
leftBusy = true
ctx.px,ctx.py = 0,0
closing(16)
check(bias == 0 and drive.roadView(ctx).passSide==-1 and not flags(512), "an occupied left lane selects an open right lane")
rightBusy = true
run(0.4)
check(bias == 0 and not flags(512) and car.speed < 16, "new traffic aborts a pass and reinstates following")
leftBusy, rightBusy = false, false
run(1.25)
check(following(), "a failed attempt cannot keep flicking the wheel at the same car")
world.boxes = {}
run(1.8)
closing(16)
cfg.drive_profile = "standard"
run(0.1)
check(bias == 0 and not flags(512) and flags(128), "leaving Mad Max clears steering and opposite-lane permission")
cfg.drive_profile = "mad_max"
run(1.1)
closing(14)
ctx.brake = true
check(flags(512) and drive.tick(1/60,ctx,cfg,gps)=="drive.takeover" and bias == 0 and not car.task,
	"pedal takeover clears pass steering before releasing the vehicle")
ctx.brake = false
drive.toggle()
assert(drive.tick(1/60,ctx,cfg,gps)=="drive.started")
closing(16)
ctx.px,ctx.py = -3.6,8
world.boxes = {}
run(0.2)
ctx.py = 31
run(0.4)
check(bias==0 and drive.roadView(ctx).phase=="back" and not flags(512), "a single-car overtake also returns to base style")
ctx.px = 0
run(0.25)
check(bias==0 and not flags(512), "single-car return ends at the original lane")
drive.stop()

local assist, assists = false, 0
natives["TASK::_REQUEST_AUTOPILOT_DRIVE_FLAG"] = function(veh,on)
	assert(veh==VEH and car.task)
	assist = on
	if on then assists += 1 end
end
local function restart()
	drive.stop()
	ctx.px,ctx.py = 0,0
	gps.progress,gps.remaining = 0,500
	drive.toggle()
	assert(drive.tick(1/60,ctx,cfg,gps)=="drive.started")
end

-- 148 ft before a right turn. A queue fills the home lane and there
-- is traffic coming the other way. The pass must fit *before* the turn.
gps.turn = {angle=-90,ahead=45.11,entry=45.11}
group = {24,31,38}
leftBusy = true
restart()
closing(12)
check(following() and car.footBrake and not assist, "a blocked turn approach brakes without a no-limit request")
group,leftBusy = nil,false
run(0.7)
check(bias==0 and drive.roadView(ctx).passSide==-1 and not flags(512) and not assist and car.footBrake,
	"the native driver gets the opening without overriding a required brake")
drive.stop()
check(not assist and bias==0, "manual stop withdraws the vehicle drive flag and steering")

gps.turn = nil
heading,velocity = -1,-7
world.boxes = {{0.68,6,29,2.7,11,32,lead}}
restart()
run(0.65)
check(bias==0 and not flags(512) and car.speed<4, "oncoming car clipping only the bumper edge is not a pass target")
heading,velocity = 0,0
run(0.65)
check(following() and car.speed<4, "cross traffic is not a stopped car to pass")
heading = 1
closing(12)
check(bias==0 and flags(512) and not assist and car.footBrake, "a checked opening cannot override the lead braking distance")
ctx.px,ctx.py = -1.5,3
leftBusy = true
group = {3}
run(0.25)
check(bias==0 and not flags(512) and car.speed==0 and not assist, "if both sides close, yield without steering into the queue")
group = nil
run(0.25)
check(bias==0 and drive.roadView(ctx).phase=="back" and car.speed<=4 and not flags(512), "a blocked partial pass returns behind the queue when space opens")
ctx.px = 0
run(0.2)
check(following() and not assist and car.footBrake, "early return respects the remaining bumper gap")
ctx.motion.speed,ctx.motion.vy = 8,8
run(0.15)
check(assist and not car.footBrake,"a measured slowdown releases the brake and restores normal Race control")
ctx.motion.speed,ctx.motion.vy = 12,12

leftBusy = false
restart()
closing(12)
assert(flags(512) and bias==0)
world.boxes = {}
run(0.25)
check(bias==0 and not flags(512), "a disappearing lead cancels steering before the car has moved sideways")
restart()
closing(12)
assert(flags(512) and bias==0)
world.npcs[1].x = 3.5
run(0.2)
check(bias==0 and not flags(512), "a target turning away releases steering even if a stale hit remains")
world.npcs[1].x = 0
restart()
closing(12)
assert(flags(512) and bias==0)
velocity = 16
run(0.2)
check(bias==0 and not flags(512), "a target pulling away cancels departure")
velocity = 0
ctx.motion.speed,ctx.motion.vy = 0,0
restart()
ahead(10)
run(0.3)
check(following() and bias==0, "a brief pause behind a car does not trigger a stationary pass")
run(0.4)
check(bias==0 and #directions==0 and flags(512) and assist, "a confirmed queue gets native passing and drive assist before one second")

-- Reproduce the live stationary loop. Side traffic can move off after
-- several seconds. The task should get one bounded request, not a restart.
world.boxes = {}
leftBusy = true
restart()
local before, starts, writes = assists,car.starts,#car.styles
run(3)
check(not assist and assists==before, "a clear centre ray alone does not override an occupied crossing")
leftBusy = false
run(1.1)
check(assist and assists==before+1, "two clear cross-street scans allow a vehicle-scoped request after a long wait")
run(5)
check(not assist and assists==before+1 and car.starts==starts and #car.styles<=writes+2,
	"no repeated two-second reassertions or route restarts at a stationary junction")
drive.stop()
