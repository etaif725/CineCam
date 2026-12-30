-- Use a deliberately off-center, banked native pose. Copying just heading
-- or rebuilding a chase rig around the car cannot satisfy these checks.
local Camera = require("cinecam_camera")
local Fx = require("cinecam_fx")
local Drive = require("cinecam_drive")
local _,task = world.drive_fixture()
start_on_route("auto")
local exposure = vise.joaat("postfx_exposure")
world.timecycle[exposure] = 0
Config.set("picture_enabled",true)
Config.set("picture_exposure",.4)
tick(4)
check(world.timecycle_hold[exposure] ~= nil,"picture grade is live before framing")
local yaw,pitch,roll,up,side = 31,-12,7,3.5,.75
local coord = "CAMERA::GET_GAMEPLAY_CAM_COORD"
local rot = "CAMERA::GET_GAMEPLAY_CAM_ROT"
local function point(distance)
	local a = math.rad(yaw)
	return world.car.x+math.sin(a)*distance+math.cos(a)*side,
		world.car.y-math.cos(a)*distance+math.sin(a)*side,world.car.z+up
end
natives[coord] = function() return point(6) end
natives[rot] = function() return math.rad(pitch),math.rad(roll),math.rad(yaw) end
local function matches()
	local x,y,z = point(Config.get("cam_distance"))
	local c = world.cam
	return c.rendering and math.abs(c.x-x)<.001 and math.abs(c.y-y)<.001 and math.abs(c.z-z)<.001
		and math.abs(c.pitch-pitch)<.001 and math.abs(c.roll-roll)<.001 and math.abs(c.yaw-yaw)<.001
		and math.abs(c.fov-Config.get("cam_fov"))<.001
end
local calls = 0
local function watch(lib,key)
	local fn = assert(lib[key])
	lib[key] = function(...)
		calls += 1
		return fn(...)
	end
end
for _,key in {"solve","clear_lens","guide_drone","hold_bridge"} do watch(require("cinecam_collision"),key) end
watch(require("cinecam_dynamics"),"update")
watch(Fx,"build")
watch(natives,"CAMERA::SET_CAM_MOTION_BLUR_STRENGTH")
world.near_clip = .6
Config.set("cam_framing_only",true)
Config.set("cam_distance",4.75)
Config.set("cam_fov",77)
tick()
check(matches() and not last_render().ease and not world.minimap_cam,"first tick bypasses blends and minimap control")
check(world.near_clip == .05,"fresh framing handle uses the safe near plane")
check(not next(world.timecycle_hold) and Config.get("picture_enabled"),"grade clears without losing settings")
Config.set("cam_distance",6)
Config.set("cam_fov",50)
tick(15)
check(matches(),"matching the native shot is not a feedback loop")
Config.set("cam_distance",6.1)
tick(15)
check(matches(),"small distance changes at native FOV remain live")
world.nitro,world.speed = true,42
for _,key in {"b:fly_drone_dyn","b:chopper_chase","b:cinematic","b:street_chase"} do
	Config.set("override_preset",key)
	Config.set("override_enabled",true)
	tick(3)
	check(Presets.active_key()==key and matches() and world.cam.fov==Presets.find(key).values.cam_fov,
		key.." override supplies distance and FOV only")
end
Config.set("cam_height",8)
Config.set("cam_pitch",-40)
Config.set("cam_side",-1)
Config.set("cam_smoothing",12)
Config.set("drunk_enabled",true)
Config.set("fx_strength",2)
Config.set("cam_distance",1.2)
Config.set("cam_fov",60)
yaw,pitch,roll,up,side = -142,8,-5,2.45,-.35
tick()
check(matches(),"new game pose and slider changes take effect without smoothing or body fit")
tick(30)
check(calls==0 and string.find(Fx.status(),"^wind 0, streaks 0, .*smoke 0$"),"no chase, world probes, blur or NOS effects")
check(#shown("arrow")>0 and #shown("road")>0,"both navigation overlays remain visible")
world.nitro,world.speed = false,0
Menu.open("framing")
local _,m = Menu.view()
for _,r in m.rows do
	local allowed = r.id=="cam_distance" or r.id=="cam_fov" or r.id=="cam_framing_only"
	assert((r.disabled==nil)==allowed,r.id)
end
press(0x28)
local height = Config.get("cam_height")
press(0x27)
press(0x0D)
check(not select(2,Menu.view()).strip and Config.get("cam_height")==height,"inactive height cannot be edited live")
Menu.close()
Config.set("combat_handoff",false)
world.aimcam = true
tick()
check(not world.cam.exists,"aim returns directly to gameplay even with custom handoff disabled")
world.aimcam = false
tick(5)
check(matches(),"framing resumes from the current native pose")
world.phone_first_person = true
tick()
check(not world.cam.exists,"first person remains native")
world.phone_first_person = false
tick(4)
world.routes[0] = {{0,0,30},{0,500,30}}
tick(50)
Drive.toggle()
tick(30)
check(Drive.engaged() and task.starts==1 and matches(),"Auto Drive stays independent of the camera")
Drive.toggle()
local live = natives[coord]
natives[coord] = function() return 0/0,0,0 end
tick()
natives[coord] = live
tick(15)
check(not world.cam.exists and Camera.status():find("yielded"),"invalid sample returns to gameplay without retrying")
press(0x72)
press(0x72)
check(matches() and calls==0,"explicit F3 retry restores framing without reactivating effects")
Config.set("cam_framing_only",false)
tick(80)
check(calls>0 and world.cam.rendering and world.timecycle_hold[exposure]~=nil,"normal camera and saved effects resume")
