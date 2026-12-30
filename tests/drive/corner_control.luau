-- The vehicle task can ignore the ped cruise setter. Model that explicitly
-- on the approach, with a brake input that lasts for only one frame.
local drive,car = world.drive_fixture()
local cfg = {drive_profile="mad_max",drive_arrival=true}
local ctx = {veh=VEH,ped=PED,driver_confirmed=true,drive_allowed=true,in_vehicle=true,
	mission=false,px=0,py=0,pz=30,fx=0,fy=1,steer=0}
world.veh_handle,world.car,world.boxes = VEH,{x=0,y=0,z=30},{}
local flag,pressure = false,0
natives["TASK::_REQUEST_AUTOPILOT_DRIVE_FLAG"] = function(_,on) flag=on end
natives["PATH::IS_POINT_ON_ROAD"] = function() return true end
natives["ENTITY::_IS_ANY_ENTITY_NEAR_POINT"] = function() return false end
local brake = natives["VEHICLE::SET_VEHICLE_BRAKE"]
natives["VEHICLE::SET_VEHICLE_BRAKE"] = function(veh,value)
	pressure = value
	brake(veh,value)
end
local function tick(v,dt)
	ctx.motion = {speed=v,confident=true,vx=v*ctx.fx,vy=v*ctx.fy,turn_rate=0}
	pressure = 0
	Route.tick(dt,ctx,cfg,true)
	return drive.tick(dt,ctx,cfg,Route.preview())
end
local function start(v)
	drive.stop()
	Route.reset()
	ctx.px,ctx.py,ctx.fx,ctx.fy = 0,0,0,1
	drive.toggle()
	assert(tick(v,1/60)=="drive.started")
end
world.routes[0] = {{0,0,30},{0,86,30},{52,86,30},{52,-400,30}}
for _,fps in {30,60,120} do
	local v,dt = 27.5,1/fps
	start(v)
	local renew,entry,cycles = true,nil,car.refreshes
	for _=1,8*fps do
		if ctx.py>=80 then break end
		assert(tick(v,dt)==nil)
		if car.missionSpeed==10.5 and not entry then entry=86-ctx.py end
		if car.footBrake and (pressure~=1 or flag) then renew=false end
		local a = if pressure>0 then -7.5 elseif v>car.missionSpeed then -2 else 2
		v += a*dt
		ctx.py += v*dt
	end
	check(entry and entry>55 and ctx.py>=80 and v<12 and renew and not flag,
		"99 km/h approach brakes before the right turn at "..fps.." fps, entry="..tostring(entry).." speed="..v)
	check(car.refreshes==cycles+1 and car.missionSpeed==10.5 and car.speed<=10.5,
		"one mission reduction, no restarts during deceleration")
	ctx.py = 85
	assert(tick(7,dt)==nil)
	check(car.speed<=10.5 and car.missionSpeed==10.5 and not flag,"falling below 9 m/s never restores full throttle")
	ctx.fx,ctx.fy,ctx.px,ctx.py = 1,0,7,86
	local maxMission = 0
	for _=1,fps/2 do
		assert(tick(12,dt)==nil)
		maxMission = math.max(maxMission,car.missionSpeed)
	end
	check(car.speed<26 and car.speed>10 and maxMission<=26,
		"no 60 m/s mission between two right turns 52 m apart, got "..car.missionSpeed)
end

-- An early arrow retirement, especially on a GPS rebuild, is not a
-- completed turn. The car must finish rotating before the next launch.
world.routes[0] = {{0,0,30},{0,20,30},{400,20,30}}
start(14)
local gps = {source="waypoint",fresh=true,age=0,progress=21,remaining=399,
	confident=true,complete=true,destination={x=400,y=20,z=30}}
local starts = car.starts
for _=1,35 do assert(drive.tick(1/60,ctx,cfg,gps)==nil) end
check(car.missionSpeed==10.5 and not flag and car.starts==starts,"retired arrow does not release a rotating car")
ctx.fx,ctx.fy = 1,0
ctx.motion.vx,ctx.motion.vy = 14,0
assert(drive.tick(1/60,ctx,cfg,gps)==nil)
check(car.missionSpeed==60 and flag and car.starts==starts+1,"one release once the nose and travel agree")

world.routes[0] = {{0,0,30},{0,600,30}}
world.boxes = {{0.38,33,29,0.62,33.24,33}}
start(23)
local cyclesBeforeWall = car.refreshes
for _=1,10 do assert(tick(23,1/60)==nil) end
check(drive.roadView(ctx).hazard=="obstacle" and car.footBrake and pressure==1 and not flag,
	"a pole between the original centre and edge rays gets sustained braking")
world.boxes = {{-4,14,29,4,15,33}}
for _=1,24 do assert(tick(23,1/60)==nil) end
check(car.speed<5 and pressure==1 and not flag,"a wall inside the reaction margin commands emergency braking")
check(car.missionSpeed==7 and car.refreshes==cyclesBeforeWall+1,"a driver that ignores braking gets one lower vehicle mission")
world.boxes = {}
for _=1,6 do assert(tick(12,1/60)==nil) end
check(car.missionSpeed==7,"a single lost hit cannot immediately restore Race pace")
for _=1,20 do assert(tick(12,1/60)==nil) end
check(car.missionSpeed==60 and flag,"sustained clearance restores open-road control")
world.boxes = {{-4,14,29,4,15,33}}
for _=1,10 do assert(tick(23,1/60)==nil) end
drive.stop()
check(not car.footBrake and pressure==0 and not flag,"stop releases pressure and the drive flag")

local other = "TRAFFIC_CAR_0001"
world.npcs = {{h=other,x=0,y=35,z=30}}
world.entity_types[other] = 2
natives["ENTITY::GET_ENTITY_FORWARD_VECTOR"] = function() return 0,1,0 end
natives["ENTITY::GET_ENTITY_VELOCITY"] = function() return 0,8,0 end
world.boxes = {{-1,33,29,1,37,32,other}}
start(30)
for _=1,16 do assert(tick(30,1/60)==nil) end
world.boxes[1][2],world.npcs[1].y = 30,32
for _=1,24 do assert(tick(30,1/60)==nil) end
check(car.missionSpeed==7 and pressure==1 and not flag and not drive.roadView(ctx).phase,
	"a car closing at 22 m/s with no response to the brakes cannot begin a late pass")
drive.stop()
