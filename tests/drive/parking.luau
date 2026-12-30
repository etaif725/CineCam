local drive, car = world.drive_fixture()
world.veh_handle, world.ground_z = VEH, 29.5
world.car = { x = 0, y = 0, z = 30 }
local ctx = {
	ped = PED, veh = VEH, drive_allowed = true, driver_confirmed = true, mission = false,
	px = 0, py = 0, pz = 30, fx = 0, fy = 1, steer = 0, motion = { speed = 0 },
}
local cfg = { drive_arrival = true, drive_profile = "standard" }
local row = { "PARKED_CAR_00001", "PARKED_CAR_00002", "PARKED_CAR_00003" }
world.npcs, world.boxes = {}, {}
for i, h in row do
	local y = (i-2)*6 + 1
	world.entity_types[h], world.ent_bbox[h] = 2, world.bbox
	table.insert(world.npcs, { h=h, x=6, y=y, z=30 })
	table.insert(world.boxes, { 3.7,y-1,29.5, 8.3,y+1,31.4,h })
end
local blocked, parked = false, true
natives["PATH::IS_POINT_ON_ROAD"] = function() return false end
natives["VEHICLE::_GET_IS_VEHICLE_PARKED"] = function() return parked end
natives["ENTITY::GET_ENTITY_FORWARD_VECTOR"] = function() return -1,0,0 end
natives["ENTITY::_IS_ANY_ENTITY_NEAR_POINT"] = function(kind)
	return blocked and kind == 1
end
local busy, mode, target, cancelled, reversed = nil, nil, nil, 0, 0
natives["TASK::GET_SCRIPT_TASK_STATUS"] = function(ped, id)
	assert(ped == PED and (id == 212 or id == 219))
	return if busy == id then 1 else 7
end
natives["TASK::_CLEAR_SCRIPT_TASK"] = function(ped, id, force)
	assert(ped == PED and busy == id and force)
	cancelled += 1
	busy = nil
end
natives["TASK::TASK_VEHICLE_PARK"] = function(ped, veh, x,y,z, heading, m, radius, engine)
	assert(ped == PED and veh == VEH and not busy and radius > 0 and engine and not car.task and not car.braking)
	target, mode, busy = { x=x,y=y,z=z,heading=heading }, m, 212
end
natives["TASK::TASK_VEHICLE_TEMP_ACTION"] = function(ped, veh, action, duration)
	assert(ped == PED and veh == VEH and action == 22 and duration <= 3000 and not busy and not car.task)
	reversed += 1
	busy = 219
end
local gps
local function frame()
	world.car.x, world.car.y = ctx.px, ctx.py
	return drive.tick(1/60,ctx,cfg,gps)
end
local function run(n)
	for _ = 1, n do assert(frame() == nil) end
end
local function command(action)
	drive.park(action)
	return frame()
end
local function markers()
	local lines = {}
	drive.drawParking({project=function(x,y,z)
		assert(z > 30)
		return 0.5+x/50,0.5+y/50
	end}, {line=function(x,y,u,v,c)
		assert(c[1]==1 and c[2]==1 and c[3]==1 and c[4]>0 and c[4]<1)
		table.insert(lines,{x,y,u,v})
	end}, 1920,1080)
	for i = 1,#lines,2 do
		local l,r = lines[i],lines[i+1]
		assert(l[2]<l[4] and r[2]>r[4] and l[3]==r[1] and l[4]==r[2])
	end
	return #lines/2
end
assert(command("scan") == nil)
ctx.gas = true
run(36)
ctx.gas = false
check(markers() == 2 and not busy and not drive.engaged(), "two empty bays produce two single translucent downward chevrons without taking control")
blocked = true
check(command("reverse") == "park.none" and not busy, "recheck a displayed bay immediately before parking")
assert(command("scan") == nil)
run(36)
check(markers() == 0, "pedestrians suppress occupied spaces")
blocked, parked = false, false
run(36)
check(markers() == 0, "a queue of cars is not a parking row")
parked = true
run(36)
check(command("reverse") == "drive.started" and mode == 2 and target.x==6 and target.y==-2
	and target.heading==90 and markers()==1, "reverse parking selects the nearest space facing the aisle")
ctx.brake = true
check(frame()=="drive.takeover" and cancelled==1 and not busy and markers()==0, "braking cancels only our parking task and hides markers")
ctx.brake = false
command("scan")
run(36)
check(command("forward")=="drive.started" and mode==1 and target.heading==270, "forward parking uses the opposite heading")
ctx.px,ctx.py,ctx.fx,ctx.fy = 6,-2,1,0
run(35)
check(frame()=="park.done" and not busy and not drive.needed(), "only an aligned sustained stop completes parking")
blocked = true
check(command("exit")=="park.blocked" and reversed==0, "blocked rear corridor prevents departure")
blocked = false
check(command("exit")=="drive.started" and reversed==1, "reverse out works without a waypoint")
ctx.px,ctx.motion.speed = 2,1
check(frame()==nil and not busy and car.braking, "reverse ends after four metres and requests a halt")
ctx.motion.speed = 0
run(35)
check(frame()=="drive.stopped" and not car.braking, "departure hands control back after stopping")
busy = 212
check(command("exit")=="drive.unavailable" and busy==212, "another parking task is never adopted or cancelled")
busy = nil

local warp, removes = false, 0
natives["VEHICLE::DOES_VEHICLE_HAVE_STUCK_VEHICLE_CHECK"] = function() return warp end
natives["VEHICLE::REMOVE_VEHICLE_STUCK_CHECK"] = function(veh)
	assert(veh==VEH and warp)
	removes += 1
	warp = false
end
ctx.px,ctx.py,ctx.fx,ctx.fy = 0,0,0,1
world.routes[0] = { {0,-500,30},{0,0.5,30} }
gps = { fresh=true, age=0, source="waypoint", complete=true, confident=true,
	progress=0,remaining=30,destination={x=0,y=0.5,z=30} }
drive.toggle()
assert(frame()=="drive.started")
warp = true
run(40)
check(removes==1 and not warp and car.starts==1 and markers()==2, "disable a trip-created warp check without restarting or moving the car")
gps.remaining = 1
run(36)
check(not car.task and not car.braking and busy==212 and mode==2, "a confirmed waypoint stop can hand off to reverse parking")
drive.stop()
check(not busy and not drive.needed(), "unload during parking releases its script task")

world.routes[0][2][2], gps.destination.y, gps.remaining = 500, 500, 500
world.boxes = { { -1, 7, 29, 1, 11, 32, row[1] } }
natives["ENTITY::GET_ENTITY_FORWARD_VECTOR"] = function() return 0,1,0 end
warp = true
drive.toggle()
assert(frame()=="drive.started")
car.red = true
run(1500)
check(command("exit")=="drive.unavailable" and reversed==1 and car.task and warp and removes==1,
	"even a long red light cannot trigger recovery or touch a pre-existing warp check")
car.red = false
run(600)
check(command("exit")=="drive.unavailable" and car.task, "ordinary queueing cannot become a recovery request")
local offered = 0
for _ = 1, 800 do
	local result = frame()
	if result == "park.wait" then offered += 1 else assert(result==nil) end
end
check(offered==1 and reversed==1 and car.task and car.starts==2, "twenty seconds blocked only offers recovery, with no automatic movement")
check(command("exit")=="drive.started" and not car.task and reversed==2, "only an explicit command backs out of a sustained blockage")
drive.stop()

-- Facing north at arrival, with the only parking row in a cross street
-- east-west behind the car. No scan command, even on a one-frame approach.
world.npcs, world.boxes = {}, {}
ctx.px,ctx.py,ctx.fx,ctx.fy = 0,4,0,1
world.routes[0][2][2], gps.destination.y = 0.5, 0.5
natives["ENTITY::GET_ENTITY_FORWARD_VECTOR"] = function() return 0,1,0 end
local function crossStreet(y, z)
	for i=1,2 do
		local x = if i == 1 then -3 else 3
		world.npcs[i] = { h=row[i], x=x, y=y, z=z }
		world.boxes[i] = { x-1,y-2.3,z-0.5, x+1,y+2.3,z+1.4,row[i] }
	end
end
local function arrive(early)
	gps.remaining = 50
	drive.toggle()
	assert(frame()=="drive.started")
	gps.remaining = if early then 19.5 else 1
	if early then
		ctx.py,ctx.motion.speed = 20,12
		assert(frame()==nil and car.braking)
		ctx.py,ctx.motion.speed = 9,0
	end
	run(35)
	check(car.braking and not car.task and not busy, "keep the car stopped while finishing the destination sweep")
	for _ = 1, 130 do
		local result = frame()
		if busy or result then return result end
	end
	error("arrival never completed")
end
local clearHalt = natives["VEHICLE::STOP_BRINGING_VEHICLE_TO_HALT"]
local delayed = 0
natives["VEHICLE::STOP_BRINGING_VEHICLE_TO_HALT"] = function(veh)
	clearHalt(veh)
	delayed = 3
end
natives["VEHICLE::IS_VEHICLE_BEING_BROUGHT_TO_HALT"] = function()
	if delayed > 0 then delayed -= 1 return true end
	return car.braking
end
crossStreet(-24.5,30)
check(arrive()==nil and busy==212 and mode==2 and target.y==-24.5 and target.x==0
	and not car.braking, "automatic reverse park at exactly 25 m from the waypoint, even 28.5 m from the car")
ctx.gas = true
check(frame()=="drive.takeover" and not busy, "pedal takeover during automatic parking")
ctx.gas = false
crossStreet(-24.7,30)
check(arrive()=="drive.arrived" and not busy and not drive.needed(), "a bay beyond the destination radius is rejected")
crossStreet(17,34)
check(arrive()=="drive.arrived" and not busy, "another floor cannot supply a bay")
crossStreet(17,30)
check(arrive(true)==nil and busy==212 and target.y==17, "an early native halt can still hand off to a nearby bay")
drive.stop()
ctx.py = 4
blocked = true
check(arrive()=="drive.arrived" and not busy and not car.task, "no clear parking leaves the car stopped at the waypoint")

-- Empty curb beside the car. No parked neighbours, no Find parking
-- command. The far side is open road and must not produce a space.
blocked = false
world.npcs,world.boxes = {},{}
ctx.px,ctx.py,ctx.fx,ctx.fy = 0,0,0,1
local side, edge = 1, 5.0
natives["PATH::IS_POINT_ON_ROAD"] = function(x,y,z,veh)
	assert(veh==VEH)
	return x*side < edge
end
local function awaitPark()
	for _=1,160 do
		local result = frame()
		if result or busy then return result end
	end
	error("parking never started or timed out")
end
for _, action in {"forward","reverse"} do
	assert(command(action)==nil and drive.active() and not busy)
	check(awaitPark()=="drive.started" and busy==212 and mode==(if action=="forward" then 1 else 2)
		and target.x*side > 3.4 and target.x*side < 3.8 and target.y==0 and target.heading==0,
		"direct "..action.." scans the empty curb on the requested frame and selects the adjacent space")
	ctx.px,ctx.fy = target.x,-1
	run(45)
	check(busy==212, "a stop facing the wrong way cannot count as parked")
	ctx.fy = 1
	run(35)
	check(frame()=="park.done" and not busy and not drive.needed(), "a sustained aligned stop completes "..action)
	ctx.px,side = 0,-side
end
assert(command("reverse")==nil)
ctx.gas = true
check(frame()=="drive.takeover" and not busy and not drive.needed(), "takeover cancels a pending direct search before it can issue a task")
ctx.gas = false
edge = 2
assert(command("forward")==nil)
check(awaitPark()=="park.none" and not busy, "an ordinary narrow travel lane leaves no room beside the car")
world.decks = {{5,-50,12,50,29.66}}
assert(command("reverse")==nil)
check(awaitPark()=="drive.started" and target.x>3 and target.x<4 and target.z==29.5,
	"the flat strip beyond the lane ends at a raised curb, not on the sidewalk")
drive.stop()
world.decks,edge = {},5
blocked = true
assert(command("reverse")==nil)
check(awaitPark()=="park.none" and not busy and not drive.needed(),
	"a pedestrian vetoes the curb and a failed direct search leaves no active trip")
blocked = false

local function finalStreet()
	ctx.px,ctx.py,ctx.fx,ctx.fy = 0,0,0,1
	world.routes[0][2][2],gps.destination.y,gps.remaining = 11.25,11.25,11.25
	drive.toggle()
	assert(frame()=="drive.started")
end
finalStreet()
check(awaitPark()==nil and busy==212 and mode==2 and not car.task and not car.braking and target.x>3,
	"37 feet from the pin, an open curb and sustained stop hand off without waiting for GPS removal")
drive.stop()
finalStreet()
local rendered = natives["PATH::_GET_RENDER_ROUTE_IN_GPS_SLOT"]
natives["PATH::_GET_RENDER_ROUTE_IN_GPS_SLOT"] = function() return false end
check(awaitPark()==nil and busy==212 and mode==2 and not car.braking,
	"retired HUD line with a still-live endpoint hands off to automatic curb parking")
natives["PATH::_GET_RENDER_ROUTE_IN_GPS_SLOT"] = rendered
busy = nil -- game declined the reverse request without starting it
check(awaitPark()==nil and busy==212 and mode==1, "only an unaccepted automatic request can try forward once")
busy = nil
check(awaitPark()=="park.blocked" and not drive.needed(), "a second inactive request returns control without retrying")
finalStreet()
car.red = true
run(150)
check(car.task and not busy and not car.braking, "a red light near the destination is not an arrival")
car.red = false
drive.stop()

local result = natives["SHAPETEST::GET_SHAPE_TEST_RESULT"]
natives["SHAPETEST::GET_SHAPE_TEST_RESULT"] = function() return 1 end
assert(command("forward")==nil)
check(awaitPark()=="drive.started" and busy==212 and mode==1, "delayed row probes cannot hide a confirmed curb")
natives["SHAPETEST::GET_SHAPE_TEST_RESULT"] = result
drive.stop()
finalStreet()
check(command("reverse")==nil and not car.task and not busy,
	"an explicit park command from a standstill releases navigation before searching")
check(awaitPark()=="drive.started" and mode==2 and busy==212, "the explicit direction survives the handoff")
drive.stop()

local bounds = natives["ENTITY::_GET_ENTITY_LOCAL_BOUNDING_BOX"]
natives["ENTITY::_GET_ENTITY_LOCAL_BOUNDING_BOX"] = function(h,lo,hi)
	bounds(h,lo,hi)
	buffer.writef32(lo,0,-1.805)
	buffer.writef32(hi,0,1.805)
end
natives["VEHICLE::_GET_VEHICLE_DIMENSIONS"] = function(h,lo,hi) bounds(h,hi,lo) end
assert(command("forward")==nil)
check(awaitPark()=="drive.started" and target.x>3.4 and target.x<3.8,
	"live 3.61 m entity envelope uses vehicle dimensions even if the bounds are reversed")
drive.stop()
natives["VEHICLE::_GET_VEHICLE_DIMENSIONS"] = nil
edge = 7
assert(command("reverse")==nil)
check(awaitPark()=="drive.started" and target.x>4.6 and target.x<5,
	"without an alternate measurement reserve the full 3.61 m width")
drive.stop()
