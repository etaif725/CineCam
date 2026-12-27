-- Reverse flip
start_driving()

local yaw_forward = world.cam.yaw
for _ = 1, 180 do
	back_up(4)
	tick()
end
check(world.cam.rendering, "a chase preset keeps CineCam on screen while reversing")
check(world.cam.y > world.car.y, string.format("reverse flip swings the chase camera to the front (cam y %.1f, car y %.1f)", world.cam.y, world.car.y))
local reverse_cuts = 0
local reverse_was = world.cam.rendering
for i = 1, 90 do
	-- Crawl, pause and slide while reverse stays held. The preset shot stays on screen.
	if i % 3 == 0 then
		world.car.x += 0.35 / 60
	elseif i % 3 == 1 then
		back_up(0.4)
	else
		back_up(0.2)
	end
	tick()
	if world.cam.rendering ~= reverse_was then
		reverse_cuts += 1
		reverse_was = world.cam.rendering
	end
end
check(world.cam.rendering and reverse_cuts == 0, string.format("crawling and sliding in reverse keep the chase camera (%d cuts)", reverse_cuts))
world.gas = true
for _ = 1, 90 do
	world.car.y += 6 / 60
	tick()
end
check(world.cam.rendering, "gas brings the chase camera back behind the car")
local turned = math.abs(((world.cam.yaw - yaw_forward + 180) % 360) - 180)
check(turned < 40, string.format("gas eases the camera back behind the car (%.0f deg)", turned))
world.gas = false
for _ = 1, 120 do
	world.car.y += 6 / 60
	tick()
end
turned = math.abs(((world.cam.yaw - yaw_forward + 180) % 360) - 180)
check(turned < 20, string.format("camera returns behind when driving forward (%.0f deg)", turned))
Config.set("cam_reverse_flip", false)
for _ = 1, 180 do
	back_up(4)
	tick()
end
check(world.cam.rendering and world.cam.y < world.car.y, "Reverse flip Off keeps the chase camera behind the car")
world.gas = true
for _ = 1, 90 do
	world.car.y += 6 / 60
	tick()
end
world.gas = false
Config.reset("cam_reverse_flip")
tick(40)
local Presets = require("cinecam_presets")
local saved_ok = Presets.save_new("Reverse user")
check(saved_ok and Presets.active_key() ~= nil and string.sub(Presets.active_key() :: string, 1, 2) == "u:", "a user preset is active for reverse")
for _ = 1, 180 do
	back_up(4)
	tick()
end
check(world.cam.rendering and world.cam.y > world.car.y, "a saved user preset keeps CineCam reverse")
world.gas = true
for _ = 1, 90 do
	world.car.y += 6 / 60
	tick()
end
world.gas = false
Presets.delete_active()
Presets.reset_to_default()
tick(80)
