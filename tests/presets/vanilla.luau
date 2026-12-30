local Vanilla = require("cinecam_vanilla")
local Camera = require("cinecam_camera")
start_driving()
world.skip_hud = true
local close, normal, far = "b:vanilla_close", "b:vanilla_normal", "b:vanilla_far"
local last = 0
for _, key in { close, normal, far } do
	assert(Presets.apply(key))
	tick(150)
	local d = math.abs(world.cam.y - world.car.y)
	check(world.cam.rendering and car_in_frame() and d > last + 0.4 and not Vanilla.pose(key)
		and Config.get("fx_strength") == 0, Presets.label() .. " has distinct neutral fallback framing")
	last = d
end
check(Presets.class_key("vehicle.sedan") == far, "class remembers the far view")
Presets.apply(normal)
press(0x72)
tick(100)
local coord = natives["CAMERA::GET_FINAL_RENDERED_CAM_COORD"]
natives["CAMERA::GET_FINAL_RENDERED_CAM_COORD"] = function() error("no pose") end
tick(65)
check(not world.cam.rendering and not Vanilla.pose(normal), "unavailable camera readback leaves gameplay untouched")
natives["CAMERA::GET_FINAL_RENDERED_CAM_COORD"] = coord
local function sample(distance, height, pitch, fov)
	world.gp_distance, world.gp_height, world.gp_pitch, world.gp_fov = distance, height, pitch, fov
	tick(72)
end
world.speed = 0
world.look = 0.3
sample(9, 3, -12, 60)
world.look = 0
sample(8, 3, -13, 64)
world.gp_distance = 0
tick(10)
sample(5, 1.8, -10, 68)
check(not Vanilla.pose(close) and not world.cam.rendering, "off-axis and incomplete captures don't replace the factory set")
sample(6.2, 2.1, -11, 66)
check(Vanilla.pose(normal) and math.abs(Config.get("cam_distance") - 6.2) < 0.01
	and world.storage.camera_vanilla ~= nil, "three distinct settled views are ordered and stored")
press(0x72)
tick(60)
check(Camera.desired() and Vanilla.native(normal) and not world.cam.rendering, "F3 keeps the matching stock mode on screen")
world.gp_distance = 8
tick(15)
check(not world.cam.rendering and world.gp_distance == 8, "the player can still change native modes")
world.speed = 25
tick(180)
world.speed = 0
tick(30)
check(Vanilla.native(normal) and not world.cam.rendering and world.time_scale < .4,
	"global crash slow-mo works in measured Vanilla without taking the gameplay camera")
tick(180)
check(world.time_scale == 1, "measured Vanilla returns the game clock after impact")
Presets.apply(close)
tick(120)
check(world.cam.rendering and not Vanilla.native(normal) and math.abs(world.cam.y - world.car.y + 5) < 0.05
	and math.abs(world.cam.z - world.car.z - 1.8) < 0.05 and math.abs(world.cam.fov - 68) < 0.1,
	"switching to another measured preset uses raw vehicle-relative framing")
Config.set("cam_distance", 7.1)
Presets.save_active()
Presets.apply(far)
Presets.apply(close)
check(Config.get("cam_distance") == 7.1, "saved edits win over measurements")
Presets.restore_factory()
check(math.abs(Config.get("cam_distance") - 5) < 0.05, "restore returns to the sampled close view")
world.vmodel, world.veh_handle = "stanier", "OTHER_CAR_000001"
tick(120)
check(not Vanilla.pose(close) and not Presets.measured_stock(), "another model never borrows this car's samples")
