-- Replay the live Mad Max stop: a 5.47 m bumper gap, no centre hit,
-- asphalt at the queue and the GPS continuing straight through a red.
local drive,car = world.drive_fixture()
local Motion = require("cinecam_motion")
local cfg = {drive_profile="mad_max",drive_arrival=true}
local ctx = {veh=VEH,ped=PED,driver_confirmed=true,drive_allowed=true,in_vehicle=true,
	mission=false,px=0,py=0,pz=30,fx=0,fy=1,steer=0}
local lead = "TRAFFIC_CAR_0001"
local npc = {h=lead,x=1.3,y=10.07,z=30}
world.veh_handle,world.car,world.npcs = VEH,{x=0,y=0,z=30},{npc}
world.entity_types[lead] = 2
world.routes[0] = {{0,0,30},{0,2662,30}}
local rules,assist,blocked,steer = true,false,false,0
car.red,car.leadRed = true,true
car.material = function(_,y) return if y>2 then 0x5801750C else 0x03A8480D end
natives["VEHICLE::_SET_VEHICLE_FOLLOWS_TRAFFIC_RULES"] = function(veh,on)
	assert(veh==VEH and car.task)
	rules = on
end
natives["TASK::_REQUEST_AUTOPILOT_DRIVE_FLAG"] = function(_,on) assist = on end
natives["VEHICLE::SET_VEHICLE_STEER_BIAS"] = function() steer+=1 end
natives["ENTITY::GET_ENTITY_FORWARD_VECTOR"] = function() return 0,1,0 end
natives["ENTITY::GET_ENTITY_VELOCITY"] = function() return 0,0,0 end
natives["PATH::IS_POINT_ON_ROAD"] = function() return true end
natives["ENTITY::_IS_ANY_ENTITY_NEAR_POINT"] = function(kind,x,y,_,r)
	if kind~=2 then return false end
	return (blocked and math.abs(x)>2 and math.abs(y-13)<2) or (x-npc.x)^2+(y-npc.y)^2<r*r
end
local function tick()
	ctx.motion = Motion.update(1/60,ctx)
	Route.tick(1/60,ctx,cfg,true)
	return drive.tick(1/60,ctx,cfg,Route.preview())
end
local function run(n)
	for _=1,n do assert(tick()==nil) end
	return drive.roadView(ctx)
end
local function start(x)
	npc.x = x
	world.boxes = {{x-0.95,7.77,29,x+0.95,12.37,32,lead}}
	drive.toggle()
	assert(tick()=="drive.started")
end
start(1.3)
local view = run(12)
check(view.asphalt and view.hazard=="queue" and math.abs(view.gap-5.47)<0.01 and not view.phase,
	"live pavement and offset queue are detected before departure")
view = run(32)
check(view.phase=="out" and view.passSide==1 and not rules and assist and car.missionStyle==0x0414923E
	and car.missionSpeed==60 and car.speed>0 and not car.footBrake and steer==0,
	"a red light does not pin the car behind an offset queue")
ctx.brake = true
check(tick()=="drive.takeover" and rules and not assist,"takeover restores traffic rules and releases the drive request")
ctx.brake = false
start(-1.3)
view = run(48)
check(view.passSide==-1 and car.missionStyle==0x0414903E and not rules and assist,
	"right-side pass enables overtaking without opposing traffic")
drive.stop()
blocked = true
start(1.3)
view = run(60)
check(not view.phase and not rules and car.missionStyle==0x04109032,"physical lane blockage still prevents departure")
blocked = false
view = run(23)
check(view.phase=="out" and assist and not rules,"lane opening releases the queue without waiting for a green")
local attempts = car.refreshes
run(230)
check(car.refreshes==attempts+2 and drive.roadView(ctx).phase=="out","a stationary failed departure can retry the same car once")
run(320)
check(car.refreshes==attempts+3 and not drive.roadView(ctx).phase,"no repeated mission churn behind a stationary car")
drive.stop()
start(1.85)
view = run(80)
check(not view.phase and not assist and steer==0,"a neighbouring vehicle alone cannot authorize a pass")
drive.stop()
