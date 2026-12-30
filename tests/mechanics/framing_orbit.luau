-- Native position, rotation and vehicle transforms need not advance together.
-- Measure the car in the lens frame, not just how smooth the yaw looks.
start_driving("auto")
world.skip_hud = true
Config.set("cam_framing_only",true)
Config.set("cam_distance",4)
Config.set("cam_fov",65)
local lens = {}
natives["CAMERA::GET_GAMEPLAY_CAM_COORD"] = function() return lens.x,lens.y,lens.z end
natives["CAMERA::GET_GAMEPLAY_CAM_ROT"] = function() return lens.pitch,.03,lens.yaw end
local function sample(x,y,angle)
	lens.x = x + 6*math.sin(angle) + .35*math.cos(angle)
	lens.y = y - 6*math.cos(angle) + .35*math.sin(angle)
	lens.z = world.car.z + 2.5
end
local function errorInShot()
	local c = world.cam
	local a = lens.yaw
	local dx,dy = c.x-world.car.x,c.y-world.car.y
	assert(c.rendering and math.abs(c.fov-65)<.001 and math.abs(c.z-lens.z)<.001)
	assert(math.abs(c.pitch-math.deg(lens.pitch))<.001 and math.abs(c.roll-math.deg(.03))<.001)
	return math.max(math.abs(dx*math.cos(a)+dy*math.sin(a)-.35),
		math.abs(dx*math.sin(a)-dy*math.cos(a)-4)),
		math.abs((c.yaw-math.deg(a)+180)%360-180)
end

for _,fps in {30,60,120} do
	DT,world.frame_time = 1/fps,1/fps
	for _,mode in {"held","orbit","parked","turn"} do
		world.speed = if mode=="parked" then 0 else 32
		world.axes.RX = if mode=="orbit" then .65 else 0
		world.look_lr = if mode=="parked" then -.4 else 0
		local worst,angle = 0,0
		local previous = 0
		for i = 1,3*fps do
			local t = i/fps
			local heading = math.rad(42*t)
			world.fwd.x,world.fwd.y = -math.sin(heading),math.cos(heading)
			local x,y = world.car.x,world.car.y
			world.car.x += world.fwd.x*world.speed*DT
			world.car.y += world.fwd.y*world.speed*DT
			local a = if mode=="held" then math.rad(95) elseif mode=="turn" then heading
				else math.rad((120+105*t+180)%360-180)
			lens.yaw,lens.pitch = a,-.15+.07*math.sin(3*t)
			local late = i>12 and i%9>=4
			if late and mode=="held" then
				sample(x,y,a)
			elseif late and mode=="turn" then
				sample(x,y,previous)
			elseif late then
				sample(world.car.x,world.car.y,previous)
			else
				sample(world.car.x,world.car.y,a)
			end
			previous = a
			tick()
			local drift,rotation = errorInShot()
			worst,angle = math.max(worst,drift),math.max(angle,rotation)
		end
		check(worst<.005 and angle<.001,string.format("%s at %d FPS: %.4f m lateral/depth error, %.3f deg look error",mode,fps,worst,angle))
	end
end

-- Stop a pan to look up as the vehicle keeps turning. The position getter
-- repeats the previous pose, but the vertical look is live.
DT,world.frame_time = 1/60,1/60
local function advance()
	world.car.x += world.fwd.x*world.speed*DT
	world.car.y += world.fwd.y*world.speed*DT
end
for i=1,20 do
	lens.yaw = math.rad(i)
	world.fwd.x,world.fwd.y = -math.sin(lens.yaw),math.cos(lens.yaw)
	advance()
	sample(world.car.x,world.car.y,lens.yaw)
	tick()
end
world.axes.RY, lens.pitch = .5, -.08
world.fwd.x,world.fwd.y = -math.sin(math.rad(21)),math.cos(math.rad(21))
advance()
tick()
local offset,angle = errorInShot()
check(offset < .001 and angle < .001,"vertical look does not continue the previous horizontal pan")
world.axes.RY = 0
advance()
sample(world.car.x,world.car.y,lens.yaw)
tick()

-- Some builds briefly echo the last script write instead of the hidden
-- gameplay pose. The car must not drive away from the lens during that gap.
local coord,rot,fov = "CAMERA::GET_GAMEPLAY_CAM_COORD","CAMERA::GET_GAMEPLAY_CAM_ROT","CAMERA::GET_GAMEPLAY_CAM_FOV"
local getCoord,getRot,getFov = natives[coord],natives[rot],natives[fov]
natives[coord] = function() return world.cam.x,world.cam.y,world.cam.z end
natives[rot] = function() return math.rad(world.cam.pitch),math.rad(world.cam.roll),math.rad(world.cam.yaw) end
natives[fov] = function() return world.cam.fov end
for i=1,3 do
	advance()
	tick()
	offset,angle = errorInShot()
	check(offset < .001 and angle < .001,"brief echo stays with the vehicle, frame "..i)
end
natives[coord],natives[rot],natives[fov] = getCoord,getRot,getFov
advance()
lens.yaw = math.rad(-55)
sample(world.car.x,world.car.y,lens.yaw)
tick()
offset,angle = errorInShot()
check(offset < .001 and angle < .001,"first independent native pose resumes immediately")
