-- 2.1.2: held heading, framing only, class memory
start_driving()

local dt_was = DT
for _, fps in { 30, 60, 120 } do
	DT = 1 / fps
	world.gp_follow = false
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	world.gp_yaw = 0
	Presets.apply("b:cinematic")
	tick(math.max(1, math.floor(40 * fps / 60)))
	for _ = 1, math.max(1, math.floor(20 * fps / 60)) do
		mouse_look(4.5 * 60 / fps)
		tick()
	end
	local held_world = world.cam.yaw
	for _ = 1, math.max(1, math.floor(90 * fps / 60)) do
		local a = math.atan2(-world.fwd.x, world.fwd.y) + math.rad(0.8 * 60 / fps)
		world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
		world.car.x += world.fwd.x * 12 * DT
		world.car.y += world.fwd.y * 12 * DT
		tick()
	end
	check(math.abs(((world.cam.yaw - held_world + 180) % 360) - 180) < 10, string.format("steering does not pull a held gameplay heading at %d FPS (%.1f -> %.1f)", fps, held_world, world.cam.yaw))
end
DT = dt_was
Config.set("cam_framing_only", true)
world.gp_follow = true
tick(30)
check(world.cam.rendering, "Framing only stays on screen while gameplay samples are independent")
check(math.abs(world.cam.fov - Config.get("cam_fov")) < 2, string.format("Framing only uses the preset FOV (%.1f)", world.cam.fov))
world.gp_echo = true
tick(12)
check(not world.cam.rendering, "Framing only yields when gameplay samples persistently echo CineCam")
world.gp_echo = false
Config.set("cam_framing_only", false)
tick(40)
Presets.apply("b:street_chase")
check(world.storage.camera_class_presets ~= nil, "a preset pick is stored for the current class")
local before = Presets.active_key()
Config.set("cam_distance", 5.5)
local saved_ok = Presets.save_active()
check(saved_ok and Presets.active_key() == before, "saving a built-in keeps its key")
Presets.apply("b:cinematic")
Presets.apply(before)
check(math.abs(Config.get("cam_distance") - 5.5) < 0.05, "the saved built-in look comes back")
Presets.restore_factory()
local class_ids = require("cinecam_scenarios").vehicle_ids()
check(#class_ids == 21, string.format("class memory covers every vehicle class (%d)", #class_ids))
Presets.clear_classes()
local class_miss = 0
for _, id in class_ids do
	if not Presets.assign_class(id, "b:street_chase") or Presets.class_key(id) ~= "b:street_chase" then
		class_miss += 1
	end
end
check(class_miss == 0, string.format("every class can keep its own preset (%d misses)", class_miss))
Presets.clear_classes()
