-- Feed the actual GPS reader to Auto Drive. No synthetic turn metadata.
local Traffic = require("cinecam_traffic")
local profile = Traffic.profile("mad_max")
local drive, car = world.drive_fixture()
local cfg = {drive_profile="mad_max", drive_arrival=true}
local ctx = {in_vehicle=true, veh=VEH, ped=PED, driver_confirmed=true, drive_allowed=true, mission=false,
	px=0, py=0, pz=30, fx=0, fy=1, steer=0}
world.veh_handle = VEH
world.car = {x=0,y=0,z=30}
local straight = {{0,0,30},{0,500,30}}
local shallow = {{0,0,30},{0,15.24,30},{-30,75.24,30},{0,500,30}}
local function sample(speed,dt)
	ctx.motion = {speed=speed, confident=true, vx=0, vy=speed, turn_rate=0}
	Route.tick(dt, ctx, cfg, true)
	return Route.preview()
end
local function run(n,speed)
	for _=1,n do
		assert(drive.tick(1/60,ctx,cfg,sample(speed,1/60)) == nil)
	end
end
local bias, boost = 0, 0
natives["PATH::IS_POINT_ON_ROAD"] = function() return true end
natives["ENTITY::_IS_ANY_ENTITY_NEAR_POINT"] = function() return false end
natives["VEHICLE::_SET_VEHICLE_FOLLOWS_TRAFFIC_RULES"] = function() end
natives["VEHICLE::IS_VEHICLE_ON_ALL_WHEELS"] = function() return true end
natives["VEHICLE::_HAS_NITROUS"] = function() return true end
natives["VEHICLE::SET_VEHICLE_STEER_BIAS"] = function(_,v) bias=v end
natives["PAD::SET_CONTROL_VALUE_NEXT_FRAME"] = function() boost+=1 return true end
world.routes[0] = {{0,0,30},{0,3.81,30},{-30,63.81,30},{0,500,30}}
local first = sample(0,0.25)
local plan = Route.drivePlan(first,0,profile)
check(plan.horizon >= 7.62 and plan.straight < 7.62 and plan.cap < profile.max,
	"a stopped car can see a bend inside the nearest 25 feet")
world.routes[0] = shallow
local p = sample(46,0.25)
world.native_counts = {}
plan = Route.drivePlan(p,46,profile)
check(next(world.native_counts)==nil and not p.turn and plan.straight < 16 and plan.horizon > 200,
	"the cached polyline covers braking and detects a shallow kink below the turn threshold")
check(not Route.drivePlan(first,0,profile), "a replaced snapshot cannot read the new polyline")
ctx.py = 8
local closer = Route.drivePlan(sample(46,1/60),46,profile)
check(closer.straight < plan.straight and closer.cap < plan.cap, "the plan advances between GPS refreshes")
ctx.pz = 40
check(not Route.drivePlan(sample(20,1/60),20,profile), "a wrong-level match drops the plan")
ctx.py,ctx.pz = 0,30
world.native_counts = nil
drive.toggle()
assert(drive.tick(1/60,ctx,cfg,sample(28,0.25))=="drive.started")
run(10,28)
check(car.speed < 28 and car.missionSpeed==20 and car.footBrake, "a bend without an arrow lowers the task limit before entry")
run(20,12)
check(boost==0 and not car.footBrake, "a short GPS straight vetoes NOS even with an empty probe")
local lead = "TRAFFIC_CAR_0001"
world.npcs = {{h=lead,x=0,y=19,z=30}}
natives["ENTITY::GET_ENTITY_VELOCITY"] = function() return 0,0,0 end
natives["ENTITY::GET_ENTITY_FORWARD_VECTOR"] = function() return 0,1,0 end
world.boxes = {{-1,18.3,29,1,23,32,lead}}
run(16,12)
world.boxes[1][2] = 16.3
run(30,12)
check(bias==0 and not drive.roadView(ctx).phase, "no straight pass across the bend before a merge slot")
world.routes[0] = straight
run(32,12)
check(bias==0 and car.refreshes==2 and car.missionSpeed==60 and car.missionStyle==0x0414923E,
	"a straight path releases the bend limit and then grants a single checked pass")
drive.stop()
world.boxes = {}
drive.toggle()
assert(drive.tick(1/60,ctx,cfg,sample(20,0.25))=="drive.started")
run(20,20)
check(car.speed==60 and boost>0, "a clear GPS runway still allows full pace and boost")
drive.stop()
