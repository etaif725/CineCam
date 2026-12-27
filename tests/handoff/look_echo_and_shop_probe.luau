-- 0.9.2 look echo, shop probe and scene yield logs
local Presets_ = require("cinecam_presets")
start_driving()

local function yaw_offset(): number
	return ((world.cam.yaw - car_yaw_deg() + 180) % 360) - 180
end
Presets_.apply("b:cinematic")
world.fwd.x, world.fwd.y = 0, 1
world.gp_echo = false
world.gp_yaw = car_yaw_deg()
world.gp_pitch = Config.get("cam_pitch")
world.look_lr, world.look_ud = 0, 0
world.axes.RX, world.axes.RY = 0, 0
tick(80)
check(world.cam.rendering, "CineCam is rendering for the echo look check")
world.gp_echo = true
tick(8)
local still_from = yaw_offset()
for _ = 1, 24 do
	world.car.y += 10 / 60
	tick()
end
check(math.abs(yaw_offset() - still_from) < 6, string.format("echoed gameplay getters do not copy the script camera as look (%.1f deg)", yaw_offset() - still_from))
local stick_from = yaw_offset()
world.relative_yaw, world.relative_pitch = 0, 0
-- Leave room above the ground stop for the mouse pitch check below.
world.axes.RX, world.axes.RY = 1, 0.32
local frozen_pitch = world.cam.pitch
tick(15)
check(math.abs(yaw_offset() - stick_from + math.deg(0.6)) < 0.5
	and math.abs(world.cam.pitch - frozen_pitch - math.deg(0.32 * 1.4 * 0.25)) < 0.5,
	"the stick still orbits and tilts Cinematic chase when both game angles freeze under echo")
stick_from = yaw_offset()
world.axes.RY = 0
for _ = 1, 20 do
	world.axes.RX = 0.85
	world.relative_yaw -= 1
	world.car.y += 10 / 60
	tick()
end
world.axes.RX = 0
tick(6)
check(math.abs(yaw_offset() - stick_from + 20) < 0.5, string.format("echo follows the game's relative angle (%.0f deg)", yaw_offset() - stick_from))
check(yaw_offset() < stick_from, "and pushing right turns the view right")
local mouse_from, pitch_from = yaw_offset(), world.cam.pitch
for _ = 1, 20 do
	world.look_lr, world.look_ud = 0.6, -0.4
	world.relative_yaw -= 0.75
	world.relative_pitch += 0.2
	world.car.y += 10 / 60
	tick()
end
world.look_lr, world.look_ud = 0, 0
tick(6)
check(yaw_offset() < mouse_from - 10, string.format("the mouse turns the view right there too (%.0f deg)", yaw_offset() - mouse_from))
check(world.cam.pitch > pitch_from + 2, string.format("and mouse up looks up (%.1f -> %.1f deg)", pitch_from, world.cam.pitch))
world.relative_yaw, world.relative_pitch = nil, nil
world.gp_echo = false
world.gp_yaw = car_yaw_deg()
tick(20)

world.speed = 0.2
tick(4)
local probes = 0
for _, line in world.logs do
	if string.find(line, "cinecam: shop probe", 1, true) then
		probes += 1
	end
end
world.speed = 0.35
tick(4)
world.speed = 0.1
tick(4)
local probes_after = 0
for _, line in world.logs do
	if string.find(line, "cinecam: shop probe", 1, true) then
		probes_after += 1
	end
end
check(probes_after == probes, string.format("shop probe stays quiet while only speed ticks (%d -> %d)", probes, probes_after))
world.speed = 12
tick(10)

local yields = 0
for _, line in world.logs do
	if string.find(line, "cinecam: scene yield (cutscene)", 1, true) then
		yields += 1
	end
end
world.cutscene = true
tick(2)
world.cutscene = false
tick(90)
local yields_after = 0
for _, line in world.logs do
	if string.find(line, "cinecam: scene yield (cutscene)", 1, true) then
		yields_after += 1
	end
end
check(yields_after == yields + 1, string.format("a cutscene logs one scene yield (%d -> %d)", yields, yields_after))
check(world.cam.rendering, "CineCam comes back after the logged cutscene")
