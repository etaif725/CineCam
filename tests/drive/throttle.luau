-- Hold the vehicle's own input every frame. PAD remains the player's.
local drive,car = world.drive_fixture()
local cfg = {drive_profile="mad_max",drive_arrival=true}
local ctx = {in_vehicle=true,veh=VEH,ped=PED,driver_confirmed=true,drive_allowed=true,
	mission=false,steer=0,px=0,py=0,pz=30,fx=0,fy=1,
	motion={speed=18,vx=0,vy=18,turn_rate=0,confident=true}}
world.veh_handle,world.car,world.boxes = VEH,{x=0,y=0,z=30},{}
world.routes[0] = {{0,0,30},{0,2070,30}}
natives["PATH::IS_POINT_ON_ROAD"] = function() return true end
natives["ENTITY::_IS_ANY_ENTITY_NEAR_POINT"] = function() return false end
local cast = natives["SHAPETEST::START_SHAPE_TEST_LOS_PROBE"]
local shape = natives["SHAPETEST::GET_SHAPE_TEST_RESULT"]
local ground = natives["SHAPETEST::GET_SHAPE_TEST_RESULT_INCLUDING_MATERIAL"]
local frame,synchronous,channels = 0,{},true
local demand,writes,pad,steer,wrong,peak = 0,0,0,0,false,0
local vertical,forward = 0,0
local brake = natives["VEHICLE::SET_VEHICLE_BRAKE"]
natives["VEHICLE::SET_VEHICLE_BRAKE"] = function(veh,amount)
	if amount>0 and demand~=0 then wrong=true end
	brake(veh,amount)
end
-- Reproduce handles that never survive to the following frame.
natives["SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE"] = function(x,y,z,a,b,c,...)
	local ray = cast(x,y,z,a,b,c,...)
	if x==a and y==b then vertical+=1 else forward+=1 end
	synchronous[ray]=frame
	return ray
end
natives["SHAPETEST::GET_SHAPE_TEST_RESULT"] = function(ray,...)
	if synchronous[ray]~=frame then return 0 end
	return shape(ray,...)
end
natives["SHAPETEST::GET_SHAPE_TEST_RESULT_INCLUDING_MATERIAL"] = function(ray,...)
	if synchronous[ray]~=frame then return 0 end
	return ground(ray,...)
end
car.material = function() return 0xCA9A8278 end
natives["VEHICLE::_TRY_GET_VEHICLE_CONTROL_INPUT_VALUE"] = function(veh,key,out)
	if not channels or veh~=VEH or key~="0x0000000011BF27D6" then return false end
	buffer.writef32(out,0,demand)
	return true
end
natives["VEHICLE::_SET_VEHICLE_CONTROL_INPUT_FLOAT"] = function(veh,key,v,mode)
	if veh~=VEH or key~="0x0000000011BF27D6" or mode~=0 or (v~=0 and v~=1) or not car.task then wrong=true end
	demand=v
	if v==1 then writes+=1 end
end
natives["PAD::SET_CONTROL_VALUE_NEXT_FRAME"] = function() pad+=1 return false end
natives["VEHICLE::SET_VEHICLE_STEER_BIAS"] = function() steer+=1 end
local function tick(fps)
	frame+=1
	vertical,forward=0,0
	ctx.py+=ctx.motion.speed/fps
	Route.tick(1/fps,ctx,cfg,true)
	local result=drive.tick(1/fps,ctx,cfg,Route.preview())
	peak=math.max(peak,vertical,forward)
	return result
end
local function run(fps,n)
	for _=1,n do assert(tick(fps)==nil) end
end
local function start(fps)
	drive.stop()
	Route.reset()
	ctx.py,ctx.gas,writes = 0,false,0
	drive.toggle()
	assert(tick(fps)=="drive.started")
	run(fps,2*fps)
end
for _,fps in {30,60,120} do
	start(fps)
	check(demand==1 and car.missionSpeed==60 and drive.roadView(ctx).clear,
		"same-frame probes recover the logged 18/26 m/s caps at "..fps.." fps: "..table.concat(world.logs," | "))
	local before=writes
	run(fps,6*fps)
	check(writes-before==6*fps and demand==1 and not wrong and pad==0 and steer==0,
		"100% requested on every clear frame across turbo cooldowns at "..fps.." fps")
	ctx.gas=true
	check(tick(fps)=="drive.takeover" and demand==0 and not car.task,"real accelerator wins on the same tick")
end
check(peak==1,"at most one synchronous forward and one synchronous ground probe per frame")
start(60)
ctx.menu=true
run(60,1)
check(demand==0,"menu releases throttle")
ctx.menu=false
run(60,4)
check(demand==1,"clear road resumes demand")
world.boxes={{-4,ctx.py+13,29,4,ctx.py+16,33}}
run(60,12)
check(demand==0 and car.footBrake and not wrong,"a wall cuts acceleration before service braking")
world.boxes={}
run(60,40)
check(demand==1,"acceleration resumes after the obstacle clears")
ctx.motion.turn_rate=0.65
run(60,1)
check(demand==0,"turn-in cancels the pedal immediately")
ctx.motion.turn_rate=0
run(60,5)
ctx.brake=true
check(demand==1 and tick(60)=="drive.takeover" and demand==0,"brake takeover neutralizes the vehicle input")
ctx.brake=false
start(60)
cfg.drive_profile="standard"
run(60,1)
check(demand==0,"mode change releases the pedal")
cfg.drive_profile="mad_max"
start(60)
check(demand==1 and drive.stop()=="drive.stopped" and demand==0,"Stop neutralizes the vehicle channel")
start(60)
channels=false
run(60,330)
check(demand==0 and drive.engaged(),"losing input readback releases the request without ending navigation")
start(60)
check(writes==0 and demand==0 and pad==0 and car.speed==60,"no readable channel leaves the native driver in charge")
drive.stop()
