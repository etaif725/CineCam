-- Actual failure pattern: repeated invalid forward rays, a 26 m/s
-- fallback and no physical hit, followed by a stationary native task.
local drive,car = world.drive_fixture()
local cfg = {drive_profile="mad_max",drive_arrival=true}
local ctx = {in_vehicle=true,veh=VEH,ped=PED,driver_confirmed=true,drive_allowed=true,
	mission=false,steer=0,px=0,py=0,pz=30,fx=0,fy=1}
local gps = {source="waypoint",confident=true,complete=true,fresh=true,age=0,
	remaining=3179,progress=0,destination={x=0,y=3179,z=30}}
world.veh_handle,world.car,world.boxes = VEH,{x=0,y=0,z=30},{}
world.routes[0] = {{0,0,30},{0,3179,30}}
local clear,blocked,writes,pulses = false,false,0,0
local read = natives["SHAPETEST::GET_SHAPE_TEST_RESULT"]
natives["SHAPETEST::GET_SHAPE_TEST_RESULT"] = function(...)
	if not clear then return 0 end
	return read(...)
end
natives["VEHICLE::SET_VEHICLE_STEER_BIAS"] = function() writes+=1 end
natives["VEHICLE::SET_VEHICLE_HANDBRAKE"] = function() writes+=1 end
natives["ENTITY::APPLY_FORCE_TO_ENTITY_CENTER_OF_MASS"] = function() writes+=1 end
natives["PATH::IS_POINT_ON_ROAD"] = function() return true end
natives["ENTITY::_IS_ANY_ENTITY_NEAR_POINT"] = function() return blocked end
local function tick(speed,rate)
	ctx.motion={speed=speed,vx=0,vy=speed,turn_rate=rate,confident=true}
	ctx.py+=speed/60
	gps.remaining,gps.progress=3179-ctx.py,ctx.py
	local result=drive.tick(1/60,ctx,cfg,gps)
	if car.footBrake then pulses+=1 end
	assert(bit32.band(car.missionStyle,0x4020C)==0)
	return result
end
drive.toggle()
assert(tick(19.5,0)=="drive.started")
for i=1,1800 do
	clear = i%180<5
	assert(tick(25.3+1.7*math.sin(i*0.25),0.6*math.sin(i*0.2))==nil)
end
check(car.refreshes==1 and car.missionSpeed==26 and writes==0,
	"no steering or alternating mission restarts during a 30 s sensor outage")
check(pulses==0,"no brake pulses for speed or yaw jitter without a hazard")
clear,blocked=false,true
for _=1,200 do assert(tick(0,0)==nil) end
check(car.refreshes==1,"no restart in an occupied junction")
blocked=false
for _=1,300 do assert(tick(0,0)==nil) end
check(car.refreshes==2 and car.speed>0 and not car.footBrake,"one confirmed-clear native restart despite missing rays")
clear=true
for _=1,70 do assert(tick(18,0)==nil) end
check(car.refreshes==3 and car.missionSpeed==60 and car.speed==60 and writes==0,"stable sweep recovery restores Race once")
drive.stop()
