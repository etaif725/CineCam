local Handling = require("cinecam_handling")
local Traffic = require("cinecam_traffic")
local profile = Traffic.profile("mad_max")
local _,car = world.drive_fixture()
local ctx = {veh=VEH,in_vehicle=true,px=0,py=0,pz=30,fx=0,fy=1}
local m = {confident=true,fresh=true,span=0.04,speed=25,vx=0,vy=25,turn_rate=0,accel=-5}
ctx.motion = m
local function sample(t,n)
	for _=1,n do Handling.update(t,ctx,vise.native.call,m.span) end
end
local function trip()
	return {veh=VEH,profile=profile,footBrake=true,speed=10}
end
local weak, strong = trip(),trip()
sample(weak,8)
check(weak.handling.brake==profile.brake,"brief deceleration does not redefine braking distance")
m.fresh = false
sample(weak,20)
check(weak.handling.brake==profile.brake,"duplicate render ticks are not motion samples")
m.fresh = true
sample(weak,25)
m.accel = -12
sample(strong,33)
check(weak.handling.brake<profile.brake and strong.handling.brake>profile.brake and profile.brake==7.6,
	"two vehicles learn different stopping distances without changing the shared profile")
world.veh_handle, world.car = VEH,{x=0,y=0,z=30}
world.routes[0] = {{0,0,30},{0,50,30},{-300,50,30}}
Route.tick(0.1,ctx,{},true)
local function bend(h)
	return Route.drivePlan(Route.preview(),m.speed,h).cap
end
check(bend(weak.handling)<bend(strong.handling),"weaker brakes move the lift point earlier on the same bend")
local launch = trip()
launch.speed,launch.footBrake,m.accel = profile.max,false,6
sample(launch,35)
check(launch.handling.pull>0 and bend(launch.handling)<bend(profile),"strong acceleration reserves extra braking room")

for _,reason in {"hit","airborne","nitro","handbrake","offroad","turbo"} do
	local t = trip()
	car.hit,car.airborne = reason=="hit",reason=="airborne"
	ctx.nitro,t.handbrake = reason=="nitro",reason=="handbrake"
	t.offroad,t.boost = reason=="offroad",reason=="turbo"
	m.accel = -13
	sample(t,40)
	check(t.handling.brake==profile.brake,reason.." never teaches inflated braking ability")
end
ctx.nitro = false
local turn = trip()
turn.footBrake,m.accel,m.turn_rate = false,0,0.48
sample(turn,40)
check(turn.handling.corner>profile.corner,"sustained clean cornering establishes grip")
m.vx,m.vy,m.turn_rate = 5,math.sqrt(600),0.32
sample(turn,40)
check(turn.handling.corner<profile.corner,"persistent slip reduces the next corner speed")
turn.profile = Traffic.profile("hurry")
sample(turn,1)
check(not turn.handling,"switching profile discards Mad Max handling state")

world.native_counts = {}
sample(trip(),40)
check(not world.native_counts["ENTITY::APPLY_FORCE_TO_ENTITY_CENTER_OF_MASS"]
	and not world.native_counts["VEHICLE::SET_VEHICLE_STEER_BIAS"],"handling estimates never write lateral controls")
