-- Run the real task adapter with controlled vehicle motion and lane geometry.
local drive, car = world.drive_fixture()
local lead = "TRAFFIC_CAR_0001"
world.entity_types[lead] = 2
world.veh_handle = VEH
world.car = { x=0, y=0, z=30 }
world.npcs = { {h=lead, x=0, y=20, z=30} }
world.routes[0] = { {0,0,30}, {0,500,30} }
local cfg = {drive_profile="mad_max", drive_arrival=true}
local ctx = {veh=VEH, ped=PED, driver_confirmed=true, drive_allowed=true, mission=false,
	px=0, py=0, pz=30, fx=0, fy=1, steer=0}
local gps = {source="waypoint", confident=true, complete=true, fresh=true, age=0,
	remaining=500, progress=0, destination={x=0,y=500,z=30}}
local bias, taps, boosted, brake = 0,0,0,false
local queue, blocked, median, pocket = false,false,false,false
natives["ENTITY::GET_ENTITY_FORWARD_VECTOR"] = function() return 0,1,0 end
natives["ENTITY::GET_ENTITY_VELOCITY"] = function() return 0,0,0 end
natives["VEHICLE::SET_VEHICLE_STEER_BIAS"] = function(_, b) bias = b end
natives["VEHICLE::_SET_VEHICLE_FOLLOWS_TRAFFIC_RULES"] = function() end
natives["VEHICLE::IS_VEHICLE_ON_ALL_WHEELS"] = function() return true end
natives["VEHICLE::_IS_VEHICLE_HANDBRAKE_ON"] = function() return brake end
natives["VEHICLE::SET_VEHICLE_HANDBRAKE"] = function(_, on)
	assert(not on or not car.footBrake)
	brake = on
	if on then taps += 1 end
end
natives["VEHICLE::_HAS_NITROUS"] = function() return true end
natives["PAD::SET_CONTROL_VALUE_NEXT_FRAME"] = function(_,hash,v)
	assert(hash==0xC0531F82 and v==1 and not brake and not car.footBrake)
	boosted += 1
	return true
end
natives["PATH::IS_POINT_ON_ROAD"] = function(x,y)
	if pocket and math.abs(x)>2 and y>49 then return false end
	return not (median and math.abs(x)>1 and math.abs(x)<2.6 and y>0 and y<35)
end
natives["ENTITY::_IS_ANY_ENTITY_NEAR_POINT"] = function(kind,x,y,z,r)
	if kind == 1 and blocked and math.abs(x)>6 and math.abs(y-45)<4 then return true end
	if kind == 2 and queue then
		for _, d in {20,26,32,38,44,50,56,62,68} do
			if queue == "before junction" and d >= 44 then break end
			if x*x + (y-d)^2 < r*r then return true end
		end
	end
	return false
end
local function speed(v)
	ctx.motion = {speed=v, vx=v*ctx.fx, vy=v*ctx.fy, confident=true, turn_rate=0}
end
local function ahead(d)
	world.boxes = if d then {{-1,d+2.3,29,1,d+6.9,32,lead}} else {}
end
local function frame() return drive.tick(1/60,ctx,cfg,gps) end
local function run(n)
	for _ = 1,n do assert(frame()==nil) end
end
local function start(v)
	drive.stop()
	ctx.px,ctx.py,ctx.fx,ctx.fy,ctx.nitro = 0,0,0,1,false
	gps.progress,gps.turn = 0,nil
	speed(v)
	ahead(nil)
	drive.toggle()
	assert(frame()=="drive.started")
end
local function approach(gap)
	ahead(gap+2)
	run(15)
	ahead(gap)
	run(28)
end

do
	local assist, requests, walker = false, 0, false
	local nearby = natives["ENTITY::_IS_ANY_ENTITY_NEAR_POINT"]
	natives["ENTITY::_IS_ANY_ENTITY_NEAR_POINT"] = function(kind,...)
		return (kind == 1 and walker) or nearby(kind,...)
	end
	natives["TASK::_REQUEST_AUTOPILOT_DRIVE_FLAG"] = function(veh,on)
		assert(veh == VEH and car.task)
		assist = on
		if on then requests += 1 end
	end
	natives["ENTITY::IS_ENTITY_A_VEHICLE"] = function(h) return h == lead end
	-- The lead box stays fixed. Model a task which ignores cruise speed
	-- until the vehicle request, then follows the cap with finite brakes.
	local Motion = require("cinecam_motion")
	ctx.in_vehicle = true
	for _, fps in {30,60,120} do
		start(0)
		Motion.reset()
		Route.reset()
		ahead(3.048)
		local starts, count = car.starts, requests
		local v = 0
		world.type_fail = fps == 30
		for i = 1, fps*6 do
			ctx.motion = Motion.update(1/fps,ctx)
			Route.tick(1/fps,ctx,cfg,true)
			assert(drive.tick(1/fps,ctx,cfg,Route.preview()) == nil)
			if i < fps*0.3 then assert(not assist) end
			if assist then assert(car.speed <= 1.05 and bias == 0) end
			local target = if assist and not car.footBrake then car.speed else 0
			v += math.clamp(target-v, -6/fps, 2/fps)
			ctx.py += v/fps
		end
		local gap = 3.048-ctx.py
		check(gap >= 0.3048 and gap <= 0.6096 and v == 0 and car.speed == 0,
			string.format("10 ft stop closes to %.3f m at %d fps",gap,fps))
		check(requests == count+1 and not assist and starts == car.starts and not car.footBrake,
			string.format("one queue request at %d fps, got %d, active=%s restarts=%d brake=%s",
				fps,requests-count,tostring(assist),car.starts-starts,tostring(car.footBrake)))
	end
	world.type_fail = false
	start(0)
	ahead(3.048)
	local count = requests
	run(260)
	check(requests == count+1 and not assist and string.find(table.concat(world.logs,"\n"),
		"Mad Max stop: hit=queue gap=3.05",1,true), "a task ignoring the request times out once and logs the measured gap")
	start(0)
	ahead(3.048)
	run(30)
	assert(assist)
	walker = true
	run(5)
	check(not assist and car.speed == 0, "a pedestrian between the rays cancels the roll")
	walker = false
	start(0)
	ahead(3.048)
	table.insert(world.boxes,{0.8,5,29,1.1,5.1,32})
	run(40)
	check(not assist and car.speed == 0, "a closer unidentified edge obstruction keeps its three metre buffer")
	start(0)
	ahead(3.048)
	run(30)
	assert(assist)
	ahead(nil)
	run(6)
	check(not assist and car.speed == 60, "a cleared queue drops the roll and restores open-road pace")
	start(0)
	ahead(3.048)
	run(30)
	assert(assist)
	gps.confident, gps.fallbackRemaining = false, 500
	run(1)
	check(not assist and car.speed == 0, "a lost route match withdraws the queue request immediately")
	gps.confident, gps.fallbackRemaining = true, nil
	start(0)
	ahead(3.048)
	run(30)
	assert(assist)
	cfg.drive_profile = "standard"
	run(1)
	check(not assist and drive.engaged(), "a profile change releases the queue request without ending the trip")
	cfg.drive_profile = "mad_max"
	start(0)
	ahead(3.048)
	run(30)
	assert(assist)
	natives["ENTITY::GET_ENTITY_VELOCITY"] = function() return 0,5,0 end
	run(6)
	check(not assist and car.speed > 5, "a moving lead returns to normal following")
	natives["ENTITY::GET_ENTITY_VELOCITY"] = function() return 0,0,0 end
	start(0)
	ahead(3.048)
	run(30)
	ctx.brake = true
	check(assist and frame()=="drive.takeover" and not assist and not car.task, "the pedal always cancels the queue request")
	ctx.brake = false
end

start(44)
ahead(100)
run(3)
check(car.footBrake and car.speed < 40, "a fast approach sees a stopped lead beyond 45 m and brakes on the first sweep")
ahead(5)
speed(12)
run(12)
check(car.footBrake and car.speed < 8, "keep braking as the stop closes")
speed(0)
ahead(0.46)
run(9)
check(not car.footBrake and car.speed == 0, "hold a target 1.5 feet off the bumper without latching the brake")
ahead(nil)
run(5)
check(car.speed == 60 and not car.footBrake, "the first clear sweep restores full requested pace")
speed(20)
gps.turn = {angle=90, ahead=55, entry=10, ax=0,ay=1,ex=-1,ey=0,cx=0,cy=10,z=30}
run(1)
check(car.missionSpeed==20 and car.speed==20 and not car.footBrake, "ease the approach to a square bend before braking is necessary")
speed(30)
gps.turn.ahead = 10
run(1)
check(car.footBrake and car.missionSpeed==10.5 and car.speed<=10.5, "the vehicle mission slows before a tight intersection")
speed(13)
gps.turn.ahead, ctx.motion.turn_rate = 5,0.25
run(10)
check(not car.footBrake and taps==1, "service brake hands off to one turn-in tap")
ctx.fx,ctx.fy = -1,0
speed(13)
gps.progress,gps.turn.in_progress = 13,true
local before = boosted
run(15)
check(not brake and car.speed==60 and boosted>before, "exit alignment launches before the GPS retires the turn")
ctx.nitro = true
before = boosted
run(90)
check(boosted-before==90, "confirmed nitrous stays down beyond the first second on an open exit")
gps.turn = {angle=-90, ahead=16, entry=29}
speed(28)
before = boosted
run(2)
check(boosted==before and car.footBrake, "the next corner interrupts boost immediately")
ctx.gas = true
check(frame()=="drive.takeover" and not car.footBrake and not brake, "throttle takeover releases both brakes")
ctx.gas = false

start(24)
median = true
world.npcs[1].y = 44
approach(37)
check(bias==0 and not drive.roadView(ctx).phase, "two clear lane centres do not authorize a cut across a median")
median = false
run(25)
check(bias==0 and car.missionStyle==0x0414923E, "a long straight grants GTA a checked passing lane")
queue = true
ctx.px, ctx.py = -3.6,30
ahead(nil)
before = boosted
run(20)
check(drive.roadView(ctx).phase=="alongside" and bias==0 and car.speed==60 and boosted>before,
	"boost alongside a queue on a straight route without weaving into it")
ctx.py = 80
run(16)
check(bias==0 and drive.roadView(ctx).phase=="back" and car.missionStyle==0x04109032, "return permission only beyond the last queued car")

for _, side in {-1,1} do
	start(12)
	world.npcs[1].y = 20
	gps.turn = {angle=90*side, ahead=45, entry=45, ax=0,ay=1,ex=-side,ey=0,cx=0,cy=45,z=30}
	queue = "before junction"
	blocked = true
	approach(14)
	check(bias==0 and not drive.roadView(ctx).phase, "an occupied GPS exit vetoes a turn-lane pass")
	blocked = false
	run(25)
	check(bias==0 and drive.roadView(ctx).passSide==side and car.missionStyle==0x04109032,
		"track the correct turn side without forcing steering or opposition through the turn")
	ctx.px,ctx.py = -side*3.6,18
	gps.progress,gps.turn.ahead = 18,27
	ahead(nil)
	run(12)
	check(drive.roadView(ctx).phase=="alongside" and bias==0, "stay alongside the group toward the intersection")
	ctx.py,gps.progress,gps.turn.ahead = 35,35,10
	run(10)
	check(not drive.roadView(ctx).phase and bias==0 and drive.engaged()
		and string.find(table.concat(world.logs,"\n"),"turn lane: released",1,true),
		"handoff from the turn lane instead of cutting back into the queue")
end
start(12)
pocket, blocked = true,true
approach(14)
check(bias==0 and not drive.roadView(ctx).phase,"a pedestrian across the junction rules out the disappearing lane")
blocked = false
run(25)
check(bias==0 and car.missionStyle==0x0414923E,"straight GPS route can borrow a turn pocket with a clear diagonal exit")
ctx.px,ctx.py = -3.6,18
ahead(nil)
run(12)
ctx.py = 36
run(12)
check(drive.roadView(ctx).phase=="alongside" and bias==0, "stay out until the queue ends")
before = boosted
ctx.py = 45
run(16)
check(bias==0 and car.torque==0.32 and boosted==before and drive.roadView(ctx).phase=="back",
	"unconfirmed NOS hands the burst to turbo through a checked crossing")
ctx.px,ctx.py = 0,52
run(4)
check(not drive.roadView(ctx).phase and bias==0 and car.speed==60, "resume straight ahead with no residual steering")
speed(26)
gps.turn = {angle=90, ahead=12, entry=12}
run(1)
assert(car.footBrake)
cfg.drive_profile = "standard"
run(1)
check(not car.footBrake and drive.engaged(), "changing profile releases the service brake without ending navigation")
drive.stop()
