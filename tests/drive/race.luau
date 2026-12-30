-- Compare the vehicle task (not just the UI or the ped's cruise setter)
-- with Race on a short straight, a curve and the final approach.
local drive, car = world.drive_fixture()
local cfg = {drive_profile="mad_max", drive_arrival=true}
local ctx = {veh=VEH,ped=PED,driver_confirmed=true,drive_allowed=true,mission=false,
	px=0,py=0,pz=30,fx=0,fy=1,steer=0,in_vehicle=true,
	motion={speed=30,vx=0,vy=30,turn_rate=0,confident=true}}
local gps = {source="waypoint",confident=true,complete=true,fresh=true,age=0,
	remaining=300,progress=0,destination={x=0,y=300,z=30}}
world.veh_handle,world.car = VEH,{x=0,y=0,z=30}
world.routes[0] = {{0,0,30},{0,300,30}}
world.boxes = {}
local flag, ability, aggression, writes, kicks = false,nil,nil,0,0
local sideways,force = 0,0
natives["ENTITY::GET_ENTITY_SPEED_VECTOR"] = function() return sideways,ctx.motion.speed,0 end
natives["ENTITY::GET_ENTITY_SPEED"] = function() return ctx.motion.speed end
natives["ENTITY::GET_ENTITY_FORWARD_VECTOR"] = function() return 0,1,0 end
natives["VEHICLE::_IS_VEHICLE_HANDBRAKE_ON"] = function() return false end
natives["MISC::GET_RAIN_LEVEL"] = function() return 0 end
natives["ENTITY::APPLY_FORCE_TO_ENTITY_CENTER_OF_MASS"] = function(veh,mode,x,y,z)
	assert(veh==VEH and mode==0 and y==0 and z==0)
	force=x
end
natives["TASK::_REQUEST_AUTOPILOT_DRIVE_FLAG"] = function(veh,on)
	assert(veh==VEH and car.task)
	flag = on
	writes += 1
end
natives["PED::SET_DRIVER_ABILITY"] = function(ped,v) assert(ped==PED) ability=v end
natives["PED::SET_DRIVER_AGGRESSIVENESS"] = function(ped,v) assert(ped==PED) aggression=v end
natives["PATH::IS_POINT_ON_ROAD"] = function() return true end
natives["ENTITY::_IS_ANY_ENTITY_NEAR_POINT"] = function() return false end
natives["VEHICLE::SET_VEHICLE_STEER_BIAS"] = function(_,v) if v~=0 then kicks+=1 end end
natives["VEHICLE::_SET_VEHICLE_FOLLOWS_TRAFFIC_RULES"] = function() end
local function run(n)
	for _=1,n do assert(drive.tick(1/60,ctx,cfg,gps)==nil) end
end
car.limit = 5
drive.toggle()
assert(drive.tick(1/60,ctx,cfg,gps)=="drive.started")
check(car.missionSpeed==60 and car.missionStyle==0x04109032 and flag,"60 m/s without steer-around, wait-behind or light compliance")
check(ability==1 and aggression==1,"Race uses full driver ability and open-road aggression")
run(70)
check(car.speed==60 and flag and writes==1 and kicks==0 and force==0 and not drive.roadView(ctx).phase,
	"empty lanes do not oscillate the drive flag or generate a passing command")
sideways = 1.5
run(1)
check(force==0,"natural slip under four degrees never nudges the car")
sideways = 5
run(1)
check(force==0 and kicks==0,"rightward slip never triggers a lateral shove")
sideways = -5
run(1)
check(force==0 and kicks==0,"leftward slip never triggers a lateral shove")
car.hit,force = true,0
run(1)
car.hit = false
run(26)
check(force==0 and kicks==0,"no scripted steering after a collision")
sideways = 0
gps.turn = {angle=35,ahead=105,entry=105}
run(1)
check(aggression==0.6,"the speed-dependent lookahead eases aggression before the bend")
gps.turn = nil
run(28)
check(aggression==0.6,"curve hold survives a brief GPS dropout")
run(4)
check(aggression==1 and car.speed==60,"the exit restores Race pace and aggression")
local target = "TRAFFIC_CAR_0001"
world.entity_types[target] = 2
-- Leave more than two seconds to pass at a closing speed of 22 m/s.
-- Shorter gaps with no brake response are covered by corner_control.
world.npcs = {{h=target,x=0,y=70,z=30}}
natives["ENTITY::GET_ENTITY_VELOCITY"] = function() return 0,8,0 end
world.boxes = {{-1,68,29,1,72,32,target}}
run(16)
world.boxes[1][2] = 65
world.npcs[1].y = 67
run(24)
check(car.missionStyle==0x0414923E and car.missionSpeed==60 and kicks==0,"a confirmed slower car grants checked native passing without scripted steering")
ctx.fx,ctx.fy = -0.1,0.995
world.boxes = {}
run(12)
check(tonumber(car.style)==0x04109032 and kicks==0 and not drive.roadView(ctx).phase,
	"a disappearing target while yawed cannot pull the car toward the shoulder")
ctx.fx,ctx.fy = 0,1
ctx.motion.speed,ctx.motion.vy = 60,60
world.boxes = {{-1,223,29,1,228,32,target}}
run(12)
check(car.footBrake and car.speed<60,"a 60 m/s car sees an obstruction beyond the old 180 m probe")
world.boxes = {}
ctx.motion.speed,ctx.motion.vy = 20,20
run(12)
check(car.speed==60 and not car.footBrake and flag,"the first clear stretch returns to Race pace")
gps.remaining = 110
run(1)
check(math.abs(car.speed-(12+26*82/92))<0.01,"arrival ramp starts at 120 m")
gps.remaining = 78
run(1)
check(car.speed==11.1 and car.missionSpeed==11.1,"the final 80 m enter the Race slow zone")
gps.remaining = 96
run(1)
check(car.speed==11.1,"GPS jitter cannot unlatch the slow zone")
gps.remaining = 135
run(1)
check(car.speed==60,"a genuine detour releases the slow zone")
cfg.drive_profile = "standard"
run(1)
check(not flag and aggression==0 and car.starts==6 and car.refreshes==5 and car.stops==0,
	"leaving Mad Max withdraws Race settings, with mission updates only for passing, slow zone and mode edges")
cfg.drive_profile = "mad_max"
run(1)
ctx.gas = true
check(flag and drive.tick(1/60,ctx,cfg,gps)=="drive.takeover" and not flag and not car.task,
	"gas takeover releases the vehicle flag before ending navigation")
