-- Use both arms of a GPS hairpin. Vehicle motion is supplied by the
-- fixture so a steering request cannot be mistaken for a completed turn.
local drive,car = world.drive_fixture()
local cfg = {drive_profile="mad_max",drive_arrival=true}
local ctx = {in_vehicle=true,veh=VEH,ped=PED,driver_confirmed=true,drive_allowed=true,
	mission=false,steer=0,px=0,py=0,pz=30,fx=0,fy=1}
world.veh_handle,world.car,world.boxes = VEH,{x=0,y=0,z=30},{}
world.routes[0] = {{0,0,30},{0,96,30},{-5,100,30},{-10,96,30},{-10,-500,30}}
local hand,steerWrites,taps,blocked,dirt = false,0,0,false,false
natives["PATH::IS_POINT_ON_ROAD"] = function() return true end
natives["ENTITY::_IS_ANY_ENTITY_NEAR_POINT"] = function(kind,x,y)
	return blocked and kind==2 and x< -5 and y>90
end
car.material = function(x) return if dirt and x< -7 then 0x8F9CD58F else 0x5801750C end
natives["VEHICLE::_IS_VEHICLE_HANDBRAKE_ON"] = function() return hand end
natives["VEHICLE::SET_VEHICLE_HANDBRAKE"] = function(_,on)
	assert(not on or not car.footBrake)
	hand = on
	if on then taps+=1 end
end
natives["VEHICLE::SET_VEHICLE_STEER_BIAS"] = function() steerWrites+=1 end
local function tick(dt,v,rate)
	ctx.motion={speed=v,confident=true,vx=v*ctx.fx,vy=v*ctx.fy,turn_rate=rate or 0}
	Route.tick(dt,ctx,cfg,true)
	return drive.tick(dt,ctx,cfg,Route.preview())
end
local function start(dt)
	drive.stop()
	Route.reset()
	ctx.px,ctx.py,ctx.fx,ctx.fy,ctx.gas,taps = 0,44,0,1,false,0
	drive.toggle()
	assert(tick(dt,23)=="drive.started")
	local turn = Route.preview().turn
	check(turn and turn.uturn and turn.exitX< -8 and car.missionSpeed>4.5 and car.speed>11,
		"56 m approach samples the return arm and keeps braking distance")
end
local function approach(fps,rate)
	local dt = 1/fps
	start(dt)
	while ctx.py<99 do
		ctx.py+=11*dt
		assert(tick(dt,11,if ctx.py>=94 then rate or 0.25 else 0)==nil)
		if hand then return Route.preview().turn.ahead end
		assert(steerWrites==0)
	end
	return nil
end
for _,fps in {30,60,120} do
	local ahead = approach(fps)
	check(ahead and ahead>=2 and ahead<=7 and steerWrites==0 and not car.footBrake and car.missionSpeed==11,
		"one left turn-in before the apex at "..fps.." fps: "..table.concat(world.logs," | "))
	for i=1,fps do
		local theta = math.pi*i/fps
		ctx.fx,ctx.fy = -math.sin(theta),math.cos(theta)
		ctx.px,ctx.py = -5+5*math.cos(theta),95+5*math.sin(theta)
		assert(tick(1/fps,10,1)==nil)
		if i>fps/2 then assert(not hand and steerWrites==0) end
	end
	for _=1,fps do
		ctx.py-=12/fps
		assert(tick(1/fps,12)==nil)
	end
	check(taps==1 and not hand and steerWrites==0 and car.missionSpeed==60,"exit alignment restores Race without a steering write")
end
start(1/60)
local speed = 23
while ctx.py<99 and not hand do
	assert(tick(1/60,speed,if ctx.py>=94 then 0.25 else 0)==nil)
	local accel = if car.footBrake then -7.5 elseif speed>car.missionSpeed then -2 else 2
	speed+=accel/60
	ctx.py+=speed/60
end
check(hand and speed>8 and not car.footBrake,"a 23 m/s approach retains enough speed to initiate the slide")
check(not approach(60,0) and taps==0 and steerWrites==0,"a GPS reversal cannot initiate a swerve without native turn-in")
check(not approach(60,-0.2) and taps==0 and steerWrites==0,"wrong-way motion never starts a slide")
blocked = true
check(not approach(60) and taps==0 and car.missionSpeed==4.5,"occupied return lane keeps grip")
blocked,dirt = false,true
check(not approach(60) and taps==0,"unpaved return lane vetoes drift")
dirt = false
assert(approach(60))
ctx.gas = true
check(tick(1/60,11)=="drive.takeover" and not hand and steerWrites==0,"takeover immediately releases the handbrake")
assert(approach(60))
ctx.fx,ctx.fy = 0.05,0.99875
assert(tick(1/60,11,-0.3)==nil)
check(not hand and steerWrites==0,"wrong-way rotation releases the handbrake")
drive.stop()
