-- Reproduce the reported 65 km/h straight. Movement is fixture input,
-- independent of both the vehicle mission and the ped's cruise demand.
local drive,car = world.drive_fixture()
local cfg = {drive_profile="mad_max",drive_arrival=true}
local ctx = {in_vehicle=true,veh=VEH,ped=PED,driver_confirmed=true,drive_allowed=true,
	mission=false,steer=0,px=0,py=0,pz=30,fx=0,fy=1,
	motion={speed=18,vx=0,vy=18,turn_rate=0,confident=true}}
local reported,unknown,dirt = 0xA50FE0B2,0x12345678,0x8F9CD58F
local id,mapped,wide,flag,requests = reported,true,true,false,0
world.veh_handle,world.car,world.boxes = VEH,{x=0,y=0,z=30},{}
world.routes[0] = {{0,0,30},{0,2116,30}}
car.material = function() return id end
car.limit = 9
natives["PATH::IS_POINT_ON_ROAD"] = function(x) return mapped and (wide or math.abs(x)<2) end
natives["ENTITY::_IS_ANY_ENTITY_NEAR_POINT"] = function() return false end
natives["TASK::_REQUEST_AUTOPILOT_DRIVE_FLAG"] = function(_,on) flag = on end
natives["VEHICLE::_HAS_NITROUS"] = function() return true end
natives["PAD::SET_CONTROL_VALUE_NEXT_FRAME"] = function(_,hash,amount)
	assert(hash==vise.joaat("input_veh_nitrous") and amount==1)
	requests+=1
	return true
end
local function tick(dt)
	Route.tick(dt,ctx,cfg,true)
	local result = drive.tick(dt,ctx,cfg,Route.preview())
	ctx.py+=ctx.motion.speed*dt
	return result
end
local function start(fps)
	drive.stop()
	Route.reset()
	ctx.py,ctx.nitro,requests = 0,false,0
	drive.toggle()
	assert(tick(1/fps)=="drive.started")
end
local function run(n)
	for _=1,n do assert(tick(1/60)==nil) end
end
for _,fps in {30,60,120} do
	start(fps)
	local braked,limited,confirmed,fallback = false,false,false,false
	for i=1,fps*5 do
		ctx.nitro = requests>0 and i<fps
		local before = requests
		assert(tick(1/fps)==nil)
		if ctx.nitro and requests>before and car.torque~=0.32 then confirmed = true end
		if i>fps and car.torque==0.32 then fallback = true end
		limited = limited or car.missionSpeed~=60 or (i>fps/2 and (not flag or car.speed~=60))
		braked = braked or car.footBrake
	end
	check(not limited and not braked,"no off-road mission or service brake on mapped 0xA50FE0B2 at "..fps.." fps")
	check(confirmed and requests>fps/2,"simulated active NOS sustains the request at "..fps.." fps")
	check(fallback,"unconfirmed second burst falls back to torque at "..fps.." fps")
end

id = unknown
ctx.motion.speed,ctx.motion.vy = 36,36
start(60)
run(9)
check(car.missionSpeed==60 and not car.footBrake and requests==0,"confirm a new mapped surface without a brake pulse or early boost")
run(30)
check(car.missionSpeed==60 and requests>0,"a continuous mapped straight releases boost after confirmation")
id = reported
ctx.motion.speed,ctx.motion.vy = 18,18
-- An initial motion mismatch must not permanently latch the first read.
ctx.motion.confident = false
start(60)
run(12)
check(car.missionSpeed==18 and requests==0,"unmatched GPS cannot infer pavement")
ctx.motion.confident = true
run(36)
check(flag and car.missionSpeed==60 and car.speed==60 and requests>0,"full pace returns after GPS reacquisition")
mapped = false
run(16)
check(car.missionSpeed==18 and not flag and car.torque~=0.32,"same ID off the route cannot retain permission")
mapped,id,wide = true,unknown,false
run(42)
check(car.missionSpeed==18,"a narrow mapped path cannot promote an unseen material")
wide = true
run(42)
check(car.missionSpeed==60 and flag,"consistent unfamiliar road across two lanes can recover")
id = dirt
run(45)
check(car.missionSpeed==18 and not flag and car.torque~=0.32,"known dirt overrides repeated wide road evidence")
drive.stop()
