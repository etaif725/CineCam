local drive,car = world.drive_fixture()
local cfg = {drive_profile="mad_max",drive_arrival=true}
local ctx = {in_vehicle=true,veh=VEH,ped=PED,driver_confirmed=true,drive_allowed=true,
	mission=false,steer=0,px=0,py=0,pz=30,fx=0,fy=1,
	motion={speed=23,vx=0,vy=23,turn_rate=0,confident=true}}
local asphalt,dirt,gravel,concrete = 0x10DD5498,0x8F9CD58F,0x38BBD00C,0x46CA81E8
local surface,equipped,actions = asphalt,false,0
world.veh_handle,world.car,world.boxes = VEH,{x=0,y=0,z=30},{}
world.routes[0] = {{0,0,30},{0,800,30}}
car.material = function() return surface end
natives["PATH::IS_POINT_ON_ROAD"] = function() return true end
natives["ENTITY::_IS_ANY_ENTITY_NEAR_POINT"] = function() return false end
natives["VEHICLE::_HAS_NITROUS"] = function() return equipped end
natives["PAD::SET_CONTROL_VALUE_NEXT_FRAME"] = function(_,hash)
	assert(hash==vise.joaat("input_veh_nitrous"))
	actions+=1
	return false
end
local function tick()
	Route.tick(1/60,ctx,cfg,true)
	return drive.tick(1/60,ctx,cfg,Route.preview())
end
local function run(n)
	for _=1,n do assert(tick()==nil) end
end
local function start()
	drive.stop()
	Route.reset()
	drive.toggle()
	assert(tick()=="drive.started")
end
start()
run(20)
check(car.torque==0.32 and car.torqueWrites==1 and actions==0,"turbo uses a single additive torque write")
for _,id in {dirt,gravel,concrete,0x12345678} do
	surface = id
	run(12)
	check(drive.roadView(ctx).asphalt==false and car.speed==18 and car.missionSpeed==18
		and car.footBrake and car.torque==0,"non-asphalt overrides mapped road: "..tostring(id))
end
surface = nil
run(12)
check(drive.roadView(ctx).asphalt==nil and car.speed==18,"a missing read cannot clear an off-road latch")
surface = 0xB26EEFB0
for _=1,12 do
	run(1)
	if drive.roadView(ctx).asphalt==true then break end
end
check(drive.roadView(ctx).asphalt==true and car.speed==18,"one painted tarmac reading cannot flicker the mission")
surface = 0x70726A55
run(10)
check(car.missionSpeed==60 and not car.footBrake,"two asphalt samples release the surface cap")
car.material = function(_,y) return if y>5 then gravel else asphalt end
run(12)
check(car.speed==22 and car.torque==0,"a gravel transition ahead cuts acceleration before leaving asphalt")
car.material = nil
world.probe_wait = 100
run(32)
check(drive.roadView(ctx).asphalt==nil and car.torque==0,"expired material reads do not permit a burst")
world.probe_wait = nil
equipped = true
start()
run(12)
check(actions==1 and car.torque==0.32,"a rejected NOS action hands off to torque without retries")
ctx.gas = true
check(tick()=="drive.takeover" and car.torque==0,"takeover restores the stock torque delta")
ctx.gas = false
natives["PAD::_GET_INPUT_ACTION_FOR_SCRIPT"] = function() error("unsupported action lookup") end
start()
run(12)
check(actions==1 and car.torque==0.32,"unavailable NOS lookup never falls back to horn")
ctx.nitro = true
run(1)
check(car.torque==0,"actual nitrous and turbo never stack")
ctx.nitro = false
start()
run(12)
cfg.drive_profile = "standard"
run(1)
check(car.torque==0 and drive.engaged(),"profile change removes torque on the same tick")
drive.stop()

-- Use the GPS reader's actual turn data. A car on the straight extension
-- behind the kerb is outside the path of the left turn.
cfg.drive_profile = "mad_max"
world.routes[0] = {{0,-50,30},{0,10,30},{-400,10,30}}
ctx.motion = {speed=14,vx=0,vy=14,turn_rate=0.28,confident=true}
local taps,hand,exit = 0,false,dirt
car.material = function(x) return if x < -5 then exit else asphalt end
natives["ENTITY::_IS_ANY_ENTITY_NEAR_POINT"] = function(kind,x,y,_,r)
	return kind==2 and x*x+(y-18)^2<r*r
end
natives["VEHICLE::_IS_VEHICLE_HANDBRAKE_ON"] = function() return hand end
natives["VEHICLE::SET_VEHICLE_HANDBRAKE"] = function(_,on)
	assert(not on or not car.footBrake)
	hand = on
	if on then taps+=1 end
end
start()
run(16)
check(taps==0 and car.footBrake,"a mapped dirt exit requires grip and braking")
exit = asphalt
run(12)
check(taps==1 and hand and not car.footBrake,"a paved turning arc permits rotation even when the straight extension is occupied")
run(20)
check(taps==1 and not hand,"one bounded tap per GPS turn")
drive.stop()
