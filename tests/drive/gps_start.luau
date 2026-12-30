-- Use the shared reader, including its quarter-second overlay cache.
local drive, car = world.drive_fixture()
local cfg = {drive_profile="standard", drive_arrival=true}
local ctx = {in_vehicle=true,veh=VEH,ped=PED,drive_allowed=true,driver_confirmed=true,mission=false,
	px=0,py=0,pz=30,fx=0,fy=1,steer=0,motion={speed=0,vx=0,vy=0,confident=true}}
world.veh_handle = VEH
world.car = {x=0,y=0,z=30}
local function tick()
	Route.tick(1/60,ctx,cfg,true)
	return drive.tick(1/60,ctx,cfg,Route.preview())
end
world.routes[0] = {{0,0,30},{0,100,30}}
tick()
world.routes[0][2][2] = 500
drive.toggle()
check(tick()=="drive.started" and Route.preview().destination.y==500 and car.starts==1,
	"start refreshes an old pin immediately even if the camera already has a preview")
drive.stop()

local visible = true
natives["PATH::_GET_RENDER_ROUTE_IN_GPS_SLOT"] = function() return visible end
local function waitForGPS()
	visible = false
	drive.toggle()
	assert(tick()==nil and drive.active() and not drive.engaged() and not car.allowed)
end
waitForGPS()
for _=1,6 do assert(tick()==nil) end
visible = true
local result
for _=1,20 do
	result = tick()
	if result then break end
end
check(result=="drive.started" and car.starts==2, "one click survives a temporary HUD line gap")
drive.stop()
waitForGPS()
drive.toggle()
check(tick()=="drive.stopped" and not drive.needed(), "Stop cancels acquisition without a task")
waitForGPS()
ctx.brake = true
check(tick()=="drive.takeover" and not drive.needed(), "pedals cancel even while waiting for a fresh route")
ctx.brake = false
waitForGPS()
world.routes[0][2][2] = 600
check(tick()=="drive.stopped" and not drive.needed(), "a replacement pin cannot inherit a pending start")
waitForGPS()
for _=1,60 do
	result = tick()
	if result then break end
end
check(result=="drive.unavailable" and not drive.needed() and car.starts==2
	and string.find(table.concat(world.logs,"\n"),"GPS rejected: points=2 rendered=false",1,true),
	"a persistent missing line times out without ever issuing a task and records the reason")
visible = true
local long = {}
for i=1,480 do long[i]={0,(i-1)*5,30} end
world.routes[0] = long
drive.toggle()
check(tick()=="drive.started" and car.starts==3 and not Route.preview().complete
	and Route.preview().remaining==math.huge and Route.preview().driveEstimate==2395,
	"an intact 400-node prefix can start toward the separately verified true endpoint")
ctx.autodrive = true
ctx.py,world.car.y = 1995,1995
check(tick()==nil and drive.engaged() and not car.braking and Route.preview().driveEstimate==400,
	"the last cached sample cannot trigger arrival")
world.routes[0] = {{0,1995,30},{0,2395,30}}
for _=1,20 do assert(tick()==nil) end
check(Route.preview().complete and drive.engaged() and car.starts==3, "route trimming keeps the original task")
drive.stop()
world.routes[0] = long
long[80]={0,0,0}
drive.toggle()
for _=1,60 do
	result = tick()
	if result then break end
end
check(result=="drive.unavailable" and car.starts==3 and not drive.needed(),
	"an invalid interior point cannot masquerade as an intact capped route")
