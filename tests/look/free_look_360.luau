-- Free look turns a full circle on every preset, parked and moving
local Presets = require("cinecam_presets")
world.in_vehicle, world.skip_hud = true, true
Config.set("cam_mode", "auto")
Config.set("drunk_enabled", false)
tick(10)
if not world.cam.rendering then press(0x72) end
tick(80)
print("-- free look turns a full circle on every preset, parked and moving")
local n = 0
for _, speed in { 0, 25 } do
	for _, preset in Presets.list() do
		if preset.builtin then
			n += 1
			world.bbox, world.vclass, world.vtype = { -1.33, -2.38, 0.0, 1.33, 2.38, 0.80 }, 6, "car"
			world.veh_handle = string.format("LOOK%012d", n)
			world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
			world.speed, world.look_lr, world.gp_yaw = speed, 0, 0
			Presets.apply(preset.key)
			local function step(k) for _ = 1, k do world.car.y += speed / 60 tick() end end
			step(120)
			local total, before, largest = 0, world.cam.yaw, 0
			for _ = 1, 180 do
				world.look_lr = 1
				world.gp_yaw += 2
				step(1)
				local d = ((world.cam.yaw - before + 180) % 360) - 180
				before = world.cam.yaw
				total += d
				largest = math.max(largest, math.abs(d))
			end
			world.look_lr = 0
			step(120)
			check(math.abs(total - 360) < 6 and largest < 4, string.format("%s at %d km/h: %.0f of 360 deg, largest step %.1f", Presets.label(), speed * 3.6, total, largest))
		end
	end
end
