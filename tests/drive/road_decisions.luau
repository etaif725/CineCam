-- Replay the same road decisions through the real task adapter and probe buffers.
local drive, car = world.drive_fixture()
local cfg = {drive_profile="mad_max", drive_arrival=true}
local ctx = {veh=VEH, ped=PED, driver_confirmed=true, drive_allowed=true, mission=false,
	px=0, py=0, pz=30, fx=0, fy=1, steer=0, in_vehicle=true}
local gps = {source="waypoint", confident=true, complete=true, fresh=true, age=0,
	remaining=500, progress=0, destination={x=0,y=500,z=30}}
local lead = "TRAFFIC_CAR_0001"
local heading, velocity, across, bias, rear = 1,0,0,0,false
world.veh_handle, world.car = VEH, {x=0,y=0,z=30}
world.routes[0] = {{0,0,30},{0,500,30}}
world.entity_types[lead] = 2
world.npcs = {{h=lead,x=0,y=14,z=30}}
natives["ENTITY::GET_ENTITY_FORWARD_VECTOR"] = function() return 0,heading,0 end
natives["ENTITY::GET_ENTITY_VELOCITY"] = function() return across,velocity,0 end
natives["PATH::IS_POINT_ON_ROAD"] = function() return true end
natives["ENTITY::_IS_ANY_ENTITY_NEAR_POINT"] = function(kind,x,y)
	return kind == 2 and rear and math.abs(x)>2 and math.abs(y+12)<1.6
end
natives["VEHICLE::SET_VEHICLE_STEER_BIAS"] = function(_,v) bias=v end
natives["VEHICLE::_SET_VEHICLE_FOLLOWS_TRAFFIC_RULES"] = function() end
natives["VEHICLE::_HAS_NITROUS"] = function() return false end
local function ahead(gap)
	world.boxes = if gap then {{-1,2.3+gap,29,1,6.9+gap,32,lead}} else {}
end
local function run(n)
	for _=1,n do assert(drive.tick(1/60,ctx,cfg,gps)==nil) end
end
local function start(speed)
	drive.stop()
	ctx.px,ctx.py = 0,0
	ctx.motion = {speed=speed,vx=0,vy=speed,turn_rate=0,confident=true}
	heading, velocity, across, rear = 1,0,0,false
	world.probe_wait = nil
	ahead(nil)
	drive.toggle()
	assert(drive.tick(1/60,ctx,cfg,gps)=="drive.started")
end
local function measure(delay)
	start(30)
	world.probe_wait = delay
	ahead(39)
	run(1)
	ctx.py = 3
	run(delay+1)
	assert(math.abs(drive.roadView(ctx).gap-36)<0.01)
	return car.speed
end
local immediate = measure(0)
local delayed = measure(5)
check(math.abs(immediate-delayed)<0.01, "a current bumper measurement never pays for probe latency twice")
run(5)
check(car.speed < delayed-0.5, "the measured gap ages while waiting for the next sweep")

start(15)
velocity = 5
ahead(14.6)
run(2)
check(car.footBrake and car.speed<14, "under 1.5 seconds to a slower car calls for hard braking")
heading, velocity, across = 0,0,12
ahead(11)
run(10)
check(car.footBrake and car.speed<=5 and bias==0, "a crossing car gets priority over acceleration and passing")
ahead(nil)
run(10)
check(not car.footBrake and car.speed==60, "a clear sweep retires the crossing threat")

start(28)
ctx.motion.turn_rate = 0.62
run(8)
check(car.footBrake and math.abs(car.speed-(29-11*0.2/0.75))<0.01, "measured ramp curvature applies the Race ramp target")
ctx.motion.turn_rate = 0
run(10)
check(not car.footBrake and car.speed==60, "a straight exit lifts the ramp restriction")
world.probe_wait = 100
run(26)
check(car.speed<=26, "an expired clear sweep cannot sustain open-road pace")
world.probe_wait = nil
run(24)
check(car.speed==60, "fresh clear probes restore pace")

start(0)
rear = true
ahead(10)
run(110)
check(bias==0 and not drive.roadView(ctx).phase, "cars approaching from behind veto both departures")
rear = false
run(25)
check(bias==0 and drive.roadView(ctx).phase=="out", "a clear rear approach allows only a native queue pass")
ctx.px = -1.2
velocity = 4
run(10)
check(bias<=0 and bit32.band(tonumber(car.style),512)==0, "a moving queue cancels partial stopped-car recovery")

start(12)
ahead(16)
run(16)
ahead(14)
run(25)
assert(bias==0 and drive.roadView(ctx).phase=="out" and car.missionStyle==0x0414923E)
ctx.px = -3.6
ahead(nil)
run(12)
assert(drive.roadView(ctx).phase=="alongside")
world.boxes = {{-4.6,22,29,-2.6,26,32,lead}}
heading,velocity = -1,-18
for _=1,10 do
	run(1)
	if drive.roadView(ctx).hazard=="opposing" then break end
end
check(drive.roadView(ctx).hazard=="opposing" and car.footBrake and bit32.band(tonumber(car.style),512)==0 and bias<=0,
	"oncoming traffic revokes the borrowed lane and brakes during a pass")
drive.stop()

-- The second bend is much tighter than the first. It must constrain
-- the approach even when the first one is still ahead of the car.
local profile = require("cinecam_traffic").profile("mad_max")
local function cap(points)
	Route.reset()
	ctx.px,ctx.py = 0,0
	world.routes[0] = points
	Route.tick(0.1,ctx,cfg,true)
	return Route.drivePlan(Route.preview(),30,profile).cap
end
local first = cap({{0,0,30},{0,20,30},{-20,220,30}})
local both = cap({{0,0,30},{0,20,30},{-2,40,30},{-200,40,30}})
check(both<first and both<30, "the tighter second corner moves braking ahead of the first")

world.routes[0] = {{0,0,30},{0,500,30}}
local inputs = 0
natives["PAD::SET_CONTROL_VALUE_NEXT_FRAME"] = function() inputs+=1 return false end
start(18)
local sustained = true
for i=1,330 do
	ctx.py = i*18/60
	gps.progress,gps.remaining = ctx.py,500-ctx.py
	run(1)
	sustained = sustained and car.speed==60 and not car.footBrake
end
check(sustained and inputs==0 and string.find(table.concat(world.logs,"\n"),"5s max pace",1,true),
	"five seconds of open-road demand without NOS or synthetic player input")
ctx.gas = true
check(drive.tick(1/60,ctx,cfg,gps)=="drive.takeover" and not car.task, "gas still overrides a sustained request")
ctx.gas = false
start(22)
run(30)
car.pace_error = true
gps.turn = {angle=90, ahead=6, entry=6}
check(drive.tick(1/60,ctx,cfg,gps)=="drive.lost" and not car.task and not car.footBrake,
	"a rejected corner speed ends max pace and releases the brake")

car.pace_error = false
gps.turn,gps.progress,gps.remaining = nil,0,500
local events,hand = {},false
local foot = natives["VEHICLE::SET_VEHICLE_BRAKE"]
natives["VEHICLE::SET_VEHICLE_BRAKE"] = function(veh,amount)
	local on = amount>0
	assert(not (on and hand))
	if on~=car.footBrake then table.insert(events,if on then "brake" else "lift") end
	foot(veh,amount)
end
natives["VEHICLE::_IS_VEHICLE_HANDBRAKE_ON"] = function() return hand end
natives["VEHICLE::SET_VEHICLE_HANDBRAKE"] = function(_,on)
	assert(not (on and car.footBrake))
	hand = on
	table.insert(events,if on then "tap" else "release")
end
local function turnIn()
	start(28)
	run(30)
	gps.turn = {angle=90,ahead=10,entry=10,ax=0,ay=1,ex=-1,ey=0,cx=0,cy=10,z=30}
	run(3)
	assert(car.footBrake)
	ctx.motion = {speed=13, vx=0, vy=13, turn_rate=0.28, confident=true}
	gps.turn.ahead = 4
	run(1)
	assert(hand)
end
turnIn()
ctx.motion.vx,ctx.motion.vy = -3,math.sqrt(160)
run(1)
check(table.concat(events,",")=="brake,lift,tap,release","measured rotation releases the single tap after the foot brake")
gps.turn = nil
run(3)
check(car.speed<=13 and not hand,"retiring a GPS turn during a slide does not launch the car")
ctx.fx,ctx.fy = -1,0
ctx.motion.vx,ctx.motion.vy,ctx.motion.turn_rate = -13,0,0
run(1)
check(car.speed==60 and inputs==0,"exit alignment restores full demand without NOS")
ctx.fx,ctx.fy = 0,1
turnIn()
ahead(5)
for _=1,9 do
	run(1)
	if drive.roadView(ctx).hazard then break end
end
check(not hand and car.footBrake,"an obstacle during rotation switches brakes on the first completed sweep")
drive.stop()
