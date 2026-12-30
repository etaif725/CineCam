-- Inspect the actual HUD and world draw calls, not just effect settings.
start_driving()
world.hold_chase = true
Presets.reset_to_default()
local Raster = require("cinecam_raster")
local Fx = require("cinecam_fx")
local Dynamics = require("cinecam_dynamics")
local grounded = true
natives["VEHICLE::IS_VEHICLE_ON_ALL_WHEELS"] = function() return grounded end
local segment, image, line = Raster.segment, vise.ui.draw_image, vise.ui.draw_line
local amber, cyan, pink, ember, smoke, bad = 0, 0, 0, 0, 0, false
local left, right
Raster.segment = function(x, y, z, nx, ny, nz, rgb, alpha, width)
	if rgb[2] == .68 then amber += 1 end
	if rgb[1] == .1 then cyan += 1 left = nx end
	if rgb[3] == .64 or rgb[3] == .68 then pink += 1 right = nx end
	if rgb[3] == .06 then ember += 1 end
	segment(x, y, z, nx, ny, nz, rgb, alpha, width)
end
vise.ui.draw_image = function(path, x, y, w, h, r, g, b, a)
	if string.find(path, "cinecam_ui/cinecam_smoke_", 1, true) then
		smoke += 1
		if not (x - x == 0 and y - y == 0 and w > h * .8 and w < h * 1.2 and h > 0 and h <= VH * .42 and a > 0 and a <= 1) then bad = true end
	end
	return image(path, x, y, w, h, r, g, b, a)
end
local function drive(n, speed)
	for _ = 1, n do
		amber, cyan, pink, ember, smoke = 0, 0, 0, 0, 0
		world.car.y += speed / 60
		tick()
	end
end
local function edge_lines()
	local pulse, neon = 0, 0
	vise.ui.draw_line = function(_, _, _, _, r, g, b)
		if g == .68 or g == .86 then pulse += 1 end
		if r == .1 or b == .68 then neon += 1 end
	end
	Fx.draw_over(1920, 1080)
	vise.ui.draw_line = line
	local _, n = Fx.counts()
	return pulse, neon, n
end
world.fwd.x, world.fwd.y = 0, 1
drive(90, 35)
world.nitro = true
Config.set("nos_wind_style", "pulse")
Config.set("nos_streak_style", "neon")
drive(60, 35)
local pulse, neon, n = edge_lines()
check(amber > 0 and cyan + pink == 0 and n > 0 and neon == n * 2 and pulse == 0, "amber wind pairs and glowing neon edges mix independently")
Config.set("nos_wind_style", "neon")
Config.set("nos_streak_style", "pulse")
drive(30, 35)
pulse, neon, n = edge_lines()
check(amber == 0 and cyan + pink > 0 and n > 0 and pulse == n * 2 and neon == 0, "changing both styles works mid-boost")
world.nitro = false
Config.set("nos_enabled", false)
Config.set("drift_enabled", false)
Config.set("drift_trails", "neon")
Config.set("tire_smoke", "mist")
drive(90, 25)
check(smoke + cyan + pink == 0, "no tire effects on a straight")
world.fwd.x, world.fwd.y = -.5, math.cos(math.rad(30))
drive(120, 25)
check(Dynamics.state().drift_k == 0 and cyan > 0 and pink > 0 and right - left > 1 and smoke > 0,
	"a slide marks both rear tires with the drift camera and nitro off")
grounded = false
drive(48, 25)
check(smoke + cyan + pink == 0, "airborne wheels stop emitting and old samples expire")
grounded = true
Config.set("drift_trails", "ember")
Config.set("tire_smoke", "off")
drive(30, 25)
check(ember > 0 and smoke == 0, "ember trails work without smoke")
Config.set("drift_trails", "off")
Config.set("tire_smoke", "dense")
drive(30, 25)
check(ember == 0 and smoke > 0 and smoke <= 144, "dense smoke works without trails and stays bounded")
world.fwd.x, world.fwd.y = 0, 1
drive(120, 0)
check(smoke == 0, "smoke disperses after a slide")
world.gas, world.brake = true, true
drive(12, 0)
check(smoke == 0, "a pedal tap does not produce smoke")
drive(110, 0)
check(smoke > 0 and not bad and draws.nan == 0, "held burnout draws finite smoke sprites")
Config.set("cam_framing_only", true)
drive(2, 0)
check(smoke == 0, "framing only clears even freshly published smoke")
