-- A drifting phase is not a dropped frame. Every getter can have a new
-- value even while the lens still trails the car by a fraction of a tick.
start_driving("auto")
world.skip_hud,world.pop_oracle = true,true
Config.set("cam_framing_only",true)
Config.set("cam_distance",4)
Config.set("cam_fov",65)
local x,y,z,yaw
natives["CAMERA::GET_GAMEPLAY_CAM_COORD"] = function() return x,y,z end
natives["CAMERA::GET_GAMEPLAY_CAM_ROT"] = function() return -.14,.02,yaw end
local car = world.car
local function sample(px,py,a,dist,up)
	x = px+math.sin(a)*dist+math.cos(a)*.35
	y = py-math.cos(a)*dist+math.sin(a)*.35
	z = car.z+up
end
local function lateral()
	return (world.cam.x-car.x)*math.cos(yaw)+(world.cam.y-car.y)*math.sin(yaw)
end
for _,fps in {30,60,120} do
	DT,world.frame_time = 1/fps,1/fps
	for _,mode in {"turn","side","orbit"} do
		world.veh_handle = string.format("FRAME_%04d_%05d",fps,#mode+(if mode=="side" then 8 else 0))
		world.axes.RX = if mode=="orbit" then .6 else 0
		local last,peak,step = .35,0,0
		for i=1,3*fps do
			local t = i/fps
			local heading = math.rad(48*t)
			world.fwd.x,world.fwd.y = -math.sin(heading),math.cos(heading)
			world.speed = 31
			local vx,vy = world.fwd.x*world.speed*DT,world.fwd.y*world.speed*DT
			car.x,car.y = car.x+vx,car.y+vy
			local rate = if mode=="turn" then 48 elseif mode=="side" then 0 else 120
			yaw = math.rad((rate*t+(if mode=="turn" then 0 else 90)+180)%360-180)
			local age = if i<=10 then 0 else ({.65,.2,0,.4,.85,0})[i%6+1]
			local dist = 6+.12*math.sin(t*2)
			sample(car.x-vx*age,car.y-vy*age,yaw-math.rad(rate*DT*age),dist,2.4)
			tick()
			assert(world.cam.rendering and math.abs((world.cam.yaw-math.deg(yaw)+180)%360-180)<.001)
			local side = lateral()
			peak,step,last = math.max(peak,math.abs(side-.35)),math.max(step,math.abs(side-last)),side
		end
		check(peak<.025 and step<.02,string.format("%s %d FPS: peak drift %.3f m, max step %.3f m",mode,fps,peak,step))
	end
end

-- A stopped pan with one repeated coordinate must not generate a yaw tick.
world.veh_handle = "FRAME_PAN_STOP01"
world.fwd.x,world.fwd.y,world.axes.RX = 0,1,.6
for i=1,15 do
	car.y += world.speed*DT
	yaw = math.rad(i*1.5)
	sample(car.x,car.y,yaw,6,2.4)
	tick()
end
world.axes.RX = 0
car.y += world.speed*DT
tick()
check(math.abs(world.cam.yaw-22.5)<.001 and math.abs(lateral()-.35)<.001,"stopping free look does not add a turn")

-- On a straight climb the horizontal skew is all in the depth axis.
world.veh_handle = "FRAME_ASCENT_001"
yaw = 0
local riseError = 0
for i=1,90 do
	car.y += world.speed*DT
	car.z += .04
	local age = if i>10 and i%2==0 then .6 else 0
	sample(car.x,car.y-world.speed*DT*age,yaw,6,2.4-.04*age)
	tick()
	riseError = math.max(riseError,math.abs(world.cam.z-car.z-2.4))
end
check(riseError<.001,string.format("climbing with asynchronous height samples: %.3f m drift",riseError))

-- A marginally clear roof must not toggle between two different distances.
world.speed,world.axes.RX,yaw = 0,0,0
world.veh_handle = "FRAME_ROOF_00001"
world.fwd.x,world.fwd.y = 0,1
world.bbox = {-1,-2.5,-.5,1,2.5,1.8}
Config.set("cam_distance",1.2)
reset_pop()
local prev,worst = nil,0
for i=1,60 do
	sample(car.x,car.y,yaw,6,1.98+(if i%2==0 then .005 else -.005))
	tick()
	local depth = car.y-world.cam.y
	if prev then worst = math.max(worst,math.abs(depth-prev)) end
	prev = depth
	assert(math.abs(world.cam.z-z)<.001 and math.abs(lateral()-.35)<.001)
end
check(worst<.04 and world.pop_count==0,string.format("roof clearance: max step %.3f m, %s",worst,pop_report()))
sample(car.x,car.y,yaw,6,2.6)
tick()
check(math.abs(car.y-world.cam.y-1.2)<.001,"a clear lens respects the requested distance")
