local drive,car = world.drive_fixture()
local cfg = {drive_profile="mad_max",drive_arrival=true}
local ctx = {in_vehicle=true,veh=VEH,ped=PED,driver_confirmed=true,drive_allowed=true,
	mission=false,steer=0,px=0,py=0,pz=30,fx=0,fy=1,
	motion={speed=16,vx=0,vy=16,turn_rate=0,confident=true}}
local ped = "PEDESTRIAN_00001"
world.veh_handle,world.car = VEH,{x=0,y=0,z=30}
world.routes[0] = {{0,0,30},{0,5832,30}}
world.entity_types[ped] = 1
world.npcs = {{h=ped,x=0,y=3,z=30}}
world.boxes = {{-0.4,2.7,29,0.4,3.3,32,ped}}
natives["PATH::IS_POINT_ON_ROAD"] = function() return true end
natives["ENTITY::_IS_ANY_ENTITY_NEAR_POINT"] = function() return false end
local read = natives["SHAPETEST::GET_SHAPE_TEST_RESULT"]
local cast = natives["SHAPETEST::START_SHAPE_TEST_LOS_PROBE"]
local rejected,limit,traffic,vertical = {},9,0,0
natives["SHAPETEST::START_SHAPE_TEST_LOS_PROBE"] = function(x,y,z,a,b,c,...)
	local ray = cast(x,y,z,a,b,c,...)
	if x==a and y==b then
		vertical+=1
		rejected[ray] = vertical>1
	else
		traffic+=1
		rejected[ray] = traffic>limit
	end
	return ray
end
natives["SHAPETEST::GET_SHAPE_TEST_RESULT"] = function(ray,...)
	if rejected[ray] then return 0 end
	return read(ray,...)
end
local ground = natives["SHAPETEST::GET_SHAPE_TEST_RESULT_INCLUDING_MATERIAL"]
natives["SHAPETEST::GET_SHAPE_TEST_RESULT_INCLUDING_MATERIAL"] = function(ray,...)
	if rejected[ray] then return 0 end
	return ground(ray,...)
end
local function tick()
	traffic,vertical = 0,0
	Route.tick(1/60,ctx,cfg,true)
	return drive.tick(1/60,ctx,cfg,Route.preview())
end
local function run(n)
	for _=1,n do assert(tick()==nil) end
end
drive.toggle()
assert(tick()=="drive.started")
run(30)
check(car.speed==0 and car.footBrake and car.missionSpeed==7 and drive.roadView(ctx).hazard=="pedestrian",
	"repeated real pedestrian contact still commands an emergency stop")
limit = 0
ctx.motion.speed,ctx.motion.vy = 7,7
run(8)
check(car.speed==0 and car.footBrake,"short dropouts retain the last real hazard")
run(40)
check(car.missionSpeed==26 and car.speed==26 and not car.footBrake and not drive.roadView(ctx).clear,
	"an expired contact cannot renew zero cruise or a 7 m/s mission, missing probes cannot authorize Race")
limit = 1
run(22)
check(car.speed==0 and car.footBrake,"a fresh pedestrian immediately restores braking under a limited probe budget")
world.boxes = {}
ctx.motion.speed,ctx.motion.vy = 16,16
run(52)
check(car.missionSpeed==60 and car.speed==60 and not car.footBrake and drive.roadView(ctx).clear,
	"fresh split sweeps restore Race after the pedestrian leaves")
check(car.torque==0.32,"serial road samples restore boost even when only one material ray succeeds per frame")
drive.stop()
