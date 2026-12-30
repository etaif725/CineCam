-- Simulate the positions of both cars. Steering belongs to the native
-- driver, so feed its lane change back as a smooth, measured trajectory.
local drive,car = world.drive_fixture()
local cfg = {drive_profile="mad_max",drive_arrival=true}
local ctx = {in_vehicle=true,veh=VEH,ped=PED,driver_confirmed=true,drive_allowed=true,
	mission=false,steer=0,px=0,py=0,pz=30,fx=0,fy=1}
local lead = "TRAFFIC_CAR_0001"
local npc = {h=lead,x=0,y=94,z=30}
world.veh_handle,world.car,world.npcs = VEH,{x=0,y=0,z=30},{npc}
world.entity_types[lead] = 2
world.routes[0] = {{0,0,30},{0,900,30}}
local writes,blocked = 0,false
natives["VEHICLE::SET_VEHICLE_STEER_BIAS"] = function() writes+=1 end
natives["ENTITY::APPLY_FORCE_TO_ENTITY_CENTER_OF_MASS"] = function() writes+=1 end
natives["ENTITY::GET_ENTITY_FORWARD_VECTOR"] = function() return 0,1,0 end
natives["ENTITY::GET_ENTITY_VELOCITY"] = function() return 0,12,0 end
natives["PATH::IS_POINT_ON_ROAD"] = function() return true end
natives["ENTITY::_IS_ANY_ENTITY_NEAR_POINT"] = function(kind,x,y,_,radius)
	return kind==2 and ((blocked and math.abs(x)>2) or x^2+(y-npc.y)^2<radius^2)
end
local function frame(dt,x)
	local vx = (x-ctx.px)/dt
	ctx.px,ctx.py = x,ctx.py+30*dt
	ctx.fx,ctx.fy = vx/30,math.sqrt(1-(vx/30)^2)
	ctx.motion = {speed=30,vx=vx,vy=30*ctx.fy,turn_rate=0,confident=true}
	npc.y += 12*dt
	world.boxes = {{-1,npc.y-2.3,29,1,npc.y+2.3,32,lead}}
	Route.tick(dt,ctx,cfg,true)
	local result = drive.tick(dt,ctx,cfg,Route.preview())
	assert(result==nil or result=="drive.started")
	return drive.roadView(ctx)
end
local function start()
	drive.stop()
	table.clear(world.logs)
	Route.reset()
	ctx.px,ctx.py,npc.y = 0,0,94
	drive.toggle()
end
for _,fps in {30,60,120} do
	car.material = if fps==60 then function() return 0xA50FE0B2 end else nil
	start()
	local out,along,back,early,braked = nil,false,false,false,false
	for i=1,8*fps do
		local u = if out then math.clamp((i-out)/fps/1.65,0,1) else 0
		if back then u = 1-math.clamp((i-back)/fps/1.4,0,1) end
		local view = frame(1/fps,-3.6*u*u*(3-2*u))
		if view.phase=="out" and not out then
			out,early = i,view.gap and view.gap>55
		elseif view.phase=="alongside" then
			along = true
		elseif view.phase=="back" and not back then
			back = i
		end
		braked = braked or car.footBrake or car.speed<29.99
	end
	check(early and along and back and not drive.roadView(ctx).phase,
		"early departure, measured clearance and return at "..fps.." fps: "..table.concat(world.logs," | "))
	check(not braked and writes==0 and car.speed==60 and car.missionStyle==0x04109032,
		"no scripted steering or unnecessary braking behind a moving car at "..fps.." fps")
end
for _,reason in {"no lateral progress","both lanes occupied","dirt shoulders"} do
	start()
	blocked = reason=="both lanes occupied"
	car.material = function(x)
		return if reason=="dirt shoulders" and math.abs(x)>2 then 0x8F9CD58F else 0xA50FE0B2
	end
	local attempted = false
	for _=1,185 do
		local view = frame(1/60,0)
		attempted = attempted or view.phase=="out"
	end
	check(attempted==(reason=="no lateral progress") and car.footBrake and car.speed<30
		and car.missionStyle==0x04109032 and writes==0,reason.." restores following")
end
drive.stop()
