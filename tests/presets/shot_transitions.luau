-- Watch the rendered lens relative to the moving vehicle, including
-- interruptions where the previous solver target was never on screen.
local Camera = require("cinecam_camera")
local Preview = require("cinecam_menu_preview")
start_driving("auto")
world.hold_chase, world.skip_hud = true, true
world.fwd.x, world.fwd.y, world.speed = 0, 1, 22
local street, heli = "b:street_chase", "b:chopper_chase"
assert(Presets.apply(street))
Config.set("cam_height",9)
Config.set("cam_distance",14)
Config.set("cam_pitch",-30)
Config.set("cam_fov",47)
assert(Presets.save_new("High tracking shot"))
local custom = Presets.active_key()
assert(Presets.apply(street))

local function drive(n)
	for i=1,n do
		world.car.y += world.speed * DT
		tick()
	end
end
local function pose()
	local c = world.cam
	return c.x-world.car.x,c.y-world.car.y,c.z-world.car.z,c.pitch,c.roll,c.yaw,c.fov
end
local function glide(label,seconds)
	local x,y,z,p,r,a,f = pose()
	local first,peak,angle,visible = 0,0,0,true
	for i=1,math.floor(seconds/DT+.5) do
		drive(1)
		local nx,ny,nz,np,nr,na,nf = pose()
		local step = math.sqrt((nx-x)^2+(ny-y)^2+(nz-z)^2)
		if i==1 then first = step end
		peak = math.max(peak,step)
		angle = math.max(angle,math.abs(np-p),math.abs(nr-r),math.abs((na-a+180)%360-180),math.abs(nf-f))
		visible = visible and world.cam.rendering and car_in_frame(.03)
		x,y,z,p,r,a,f = nx,ny,nz,np,nr,na,nf
	end
	check(first < 120*DT^2 and peak < 75*DT and angle < 115*DT and visible,
		string.format("%s: first %.3f m, peak %.3f m, angle/lens %.2f°, framed %s",label,first,peak,angle,tostring(visible)))
	return z
end

for _,fps in {30,60,120} do
	DT,world.frame_time = 1/fps,1/fps
	drive(2*fps)
	local tag = fps.." FPS "
	Config.set("override_preset",heli)
	assert(Presets.toggle_override())
	local high = glide(tag.."enter Chopper override",1.6)
	check(high>25 and Camera.settled_pose(),tag.."Chopper reaches its live hover")
	Presets.toggle_override()
	local low = glide(tag.."leave Chopper override",1.6)
	check(low<4 and Presets.active_key()==street and Camera.settled_pose(),tag.."original shot restored")
	Presets.toggle_override()
	glide(tag.."partial climb",.7)
	Config.set("override_preset","b:fly_drone_dyn")
	glide(tag.."retarget midway to Dynamic drone",.25)
	Presets.toggle_override()
	glide(tag.."release during second glide",1.6)
	assert(Presets.apply(custom))
	check(glide(tag.."custom high",1.6)>7,tag.."custom shot reaches full height")
	assert(Presets.apply("b:fly_drone"))
	glide(tag.."custom to Flying drone",1.6)
	assert(Presets.apply(street))
	glide(tag.."Flying drone to low chase",1.6)
end

Menu.open("presets")
drive(2)
assert(Preview.start("camera",heli,Presets.find(heli).values))
glide("preview Chopper",1.6)
Preview.stop()
glide("cancel preview",1.6)
check(Camera.settled_pose() and Presets.active_key()==street and world.cam.z-world.car.z<4,
	"preview exit restores the committed camera")
