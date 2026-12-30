-- Smoke must leave the wheels that slip, and must never outlive the running world.
start_driving()
world.hold_chase = true
Presets.reset_to_default()
local Fx = require("cinecam_fx")
local Smoke = require("cinecam_smoke")
local Drivetrain = require("cinecam_drivetrain")
local Raster = require("cinecam_raster")

local function near(a, b) return math.abs(a - b) < 1e-6 end
local function slips(model, body, ...)
	Drivetrain.identify("car-" .. tostring(model) .. tostring(body), model, body)
	return Drivetrain.slip(...)
end

-- slide, speed, burnout, gas, handbrake
local f, r = slips("sugoi", "sports", 0, 0, true, true, false)
check(f == 1 and r == 0, "a front-wheel-drive burnout smokes the front tires only")
f, r = slips("banshee", "sports", 0, 0, true, true, false)
check(f == 0 and r == 1, "a rear-wheel-drive burnout smokes the rear tires only")
f, r = slips("sultan", "sports", 0, 0, true, true, false)
check(f > .5 and r == 1, "an all-wheel-drive burnout smokes all four")
f, r = slips("banshee", "sports", 1, 20, false, true, false)
check(f == 0 and r == 1, "a rear-wheel-drive slide stays on the rear axle")
f, r = slips("sugoi", "sports", 1, 20, false, true, false)
check(f > r and r > 0, "a powered front-wheel-drive slide smokes most at the front")
f, r = slips("sugoi", "sports", 0, 20, false, false, true)
check(f == 0 and r == 1, "the handbrake locks the rear tires on front-wheel drive")
f, r = slips("banshee", "sports", 0, 2, false, false, true)
check(f == 0 and r == 0, "a parked handbrake makes no smoke")

local kind, assumed = Drivetrain.identify("a", "sultan", "sports")
check(kind == "awd" and not assumed, "a listed model has a known layout")
kind, assumed = Drivetrain.identify("b", "not_a_model", "compact")
check(kind == "fwd" and assumed and Drivetrain.status() == "FWD (assumed)", "an unlisted model says its layout is assumed")
for _, body in { "sedan", "suv", "muscle", "nonsense" } do
	kind, assumed = Drivetrain.identify(body, nil, body)
	check((kind == "fwd" or kind == "rwd" or kind == "awd") and assumed, body .. " falls back to a layout")
end

-- Direct pool checks: camera 6 m behind and 2 m above a car that faces north.
local axles = { back = 2.3, nose = 2.3, rear = 1.4, front = 1.4, half = .95, track = .8, top = 1.3, bottom = -.4 }
local car = { x = 0, y = 0, z = 0, fx = 0, fy = 1, fz = 0, rx = 1, ry = 0, ux = 0, uy = 0, uz = 1, vx = 0, vy = 0 }
local cam = Raster.camera()
local function look_from(x, y, z)
	local flat = math.sqrt(x * x + y * y)
	cam.ok, cam.x, cam.y, cam.z = true, x, y, z
	cam.fx, cam.fy, cam.fz = -x / flat, -y / flat, 0
	cam.rx, cam.ry, cam.rz = cam.fy, -cam.fx, 0
	cam.ux, cam.uy, cam.uz = 0, 0, 1
	cam.tx, cam.ty = 1, .5625
end
local hour = 12
natives["CLOCK::GET_CLOCK_HOURS"] = function() return hour end
natives["CLOCK::GET_CLOCK_MINUTES"] = function() return 0 end
local image = vise.ui.draw_image
local function collect(wheel_slips, mode, steps)
	Smoke.reset()
	for _ = 1, steps do Smoke.build(1 / 60, car, axles, wheel_slips, mode, 1) end
	local out = { n = 0, alpha = 0, left = 0, right = 0, low = 1, high = 0, light = 0 }
	vise.ui.draw_image = function(_, x, _, w, h, red, _, _, a)
		out.n += 1
		out.alpha += a
		out.light = red
		local middle = (x + w / 2) / 1920
		if middle < .5 then out.left += a else out.right += a end
		check(a > 0 and a <= 1 and h <= 1080 * .42 + .01, "a puff stays inside its limits")
	end
	Smoke.draw(1920, 1080)
	vise.ui.draw_image = image
	return out
end
local real_check, quiet_bad = check, 0
check = function(ok, text) if text == "a puff stays inside its limits" then if not ok then quiet_bad += 1 end else real_check(ok, text) end end

look_from(0, -6, 2)
local rear = collect({ 0, 0, 1, 1 }, "dense", 90)
check(rear.left > 0 and rear.right > 0, "both rear tires smoke")
local one = collect({ 0, 0, 1, 0 }, "dense", 90)
check(one.left > one.right * 2, "one slipping wheel smokes on its own side")
local hidden = collect({ 1, 1, 0, 0 }, "dense", 90)
look_from(0, 6, 2)
local open = collect({ 1, 1, 0, 0 }, "dense", 90)
check(hidden.alpha < open.alpha * .6, "the body hides front-wheel smoke from behind")
look_from(0, -6, 2)
collect({ 1, 1, 1, 1 }, "dense", 400)
check(Smoke.live() > 20 and Smoke.live() <= 72, "four burning tires stay inside the pool")
local thin = collect({ 0, 0, 1, 1 }, "mist", 90)
check(thin.n > 0 and thin.alpha < rear.alpha * .7, "mist is lighter than dense")
local noon = thin.light
hour = 1
for _ = 1, 130 do Smoke.build(1 / 60, car, axles, nil, "mist", 1) end
local night = collect({ 0, 0, 1, 1 }, "mist", 30)
check(night.light < noon * .6, "smoke darkens at night")
hour = 12
for _ = 1, 130 do Smoke.build(1 / 60, car, axles, nil, "mist", 1) end
local function shade(wheel_slips)
	local seen
	Smoke.reset()
	for _ = 1, 30 do Smoke.build(1 / 60, car, axles, wheel_slips, "dense", 1) end
	vise.ui.draw_image = function(_, _, _, _, _, r, g, b) seen = { r, g, b } end
	Smoke.draw(1920, 1080)
	vise.ui.draw_image = image
	return seen
end
local plain = shade({ 0, 0, 1, 0 })
Smoke.paint({ 1, 0, 0 }, { 0, 0, 1 }, .6)
local l, r2 = shade({ 0, 0, 1, 0 }), shade({ 0, 0, 0, 1 })
check(l[1] >= plain[1] and l[2] > l[1] * .38 and l[2] < l[1] * .43 and l[3] < l[1] * .43, "the left tire mixes 60% color with 40% white")
check(r2[3] >= plain[3] and r2[1] > r2[3] * .37 and r2[1] < r2[3] * .42, "the right tire uses its own color")
Smoke.paint({ 1, 0, 0 }, { 0, 0, 1 }, 0)
l = shade({ 0, 0, 1, 0 })
check(near(l[1], plain[1]) and near(l[2], plain[2]), "a zero mix is plain white smoke")
Smoke.paint({ 1, 0, 0 }, { 0, 0, 1 }, 1)
l = shade({ 0, 0, 1, 0 })
check(near(l[2], 0) and l[1] >= plain[1], "a full mix is the player's color alone")
-- The game's white smoke shows through whatever the colored puffs leave open.
local function cover(strength)
	Smoke.reset()
	for _ = 1, 90 do Smoke.build(1 / 60, car, axles, { 0, 0, 1, 1 }, "dense", strength, 1) end
	local open, biggest, sum = 1, 0, 0
	vise.ui.draw_image = function(_, x, y, w, h, _, _, _, a)
		biggest = math.max(biggest, h)
		sum += a
		local dx, dy = (x + w / 2 - 760) / (w / 2), (y + h / 2 - 700) / (h / 2)
		if dx * dx + dy * dy < .5 then open *= 1 - a end
	end
	Smoke.draw(1920, 1080)
	vise.ui.draw_image = image
	return 1 - open, biggest, sum
end
local full, size = cover(1)
local soft = cover(.45)
check(full > .85, "a full color hides what is behind it")
check(math.abs(full - soft) < .1, "a low effect strength leaves the color thick")
check(size <= 1080 * .62 + .01, "a colored puff stays inside its size limit")
Smoke.paint({ 1, 0, 0 }, { 0, 0, 1 }, 0)
local _, _, strong = cover(1)
local _, _, weak = cover(.45)
check(weak < strong * .5, "effect strength still softens white smoke")
Smoke.paint({ 1, 1, 1 }, { 1, 1, 1 }, .6)
check(quiet_bad == 0, "every puff stayed inside its limits")
check = real_check
Smoke.reset()

-- The whole mod: smoke hides when game time stops and when ticks stop.
local grounded = true
natives["VEHICLE::IS_VEHICLE_ON_ALL_WHEELS"] = function() return grounded end
local smoke, tinted = 0, false
vise.ui.draw_image = function(path, ...)
	if string.find(path, "cinecam_smoke_", 1, true) then
		smoke += 1
		local _, _, _, _, red, green = ...
		tinted = green < red * .5
	end
	return image(path, ...)
end
Config.set("tire_smoke", "dense")
world.gas, world.brake = true, true
Config.set("smoke_left_color", "#FF0000")
Config.set("smoke_right_color", "#FF0000")
local function run(n) for _ = 1, n do smoke = 0 tick() end end
run(120)
check(smoke > 0, "a held burnout smokes in the running game")
check(tinted, "the saved colors reach the smoke on screen")
check(string.find(Fx.status(), "WD", 1, true) ~= nil, "the effects status names the driven wheels")
local time_was = world.frame_time
world.frame_time = 0
run(2)
check(smoke == 0, "smoke hides while game time stands still")
world.frame_time = time_was
run(30)
check(smoke > 0, "smoke comes back when the game resumes")

local function clear_smoke()
	world.gas, world.brake, world.handbrake, world.burnout = false, false, false, false
	run(150)
end
clear_smoke()
check(smoke == 0, "released pedals let the smoke die")
world.gas, world.burnout = true, true
run(40)
check(smoke > 0 and tinted, "the game burnout flag colors the smoke without the foot brake")
clear_smoke()
world.gas, world.handbrake = true, true
run(20)
check(smoke == 0, "a short handbrake tap does not produce smoke")
run(80)
check(smoke > 0 and tinted, "a handbrake burnout colors the smoke")
clear_smoke()
Config.set("fx_strength", 0)
world.gas, world.brake = true, true
run(120)
check(smoke > 0 and tinted, "smoke colors stay on when Effects strength is zero")
Config.set("fx_strength", 1.5)
clear_smoke()
world.fwd.x, world.fwd.y = 0, 1
for _ = 1, 90 do
	smoke = 0
	world.car.y += 25 / 60
	tick()
end
check(smoke == 0, "straight driving leaves the smoke off")
world.fwd.x, world.fwd.y = -.5, math.cos(math.rad(30))
for _ = 1, 120 do
	smoke = 0
	world.car.y += 25 / 60
	tick()
end
check(smoke > 0 and tinted, "a slide colors the smoke without the handbrake")

local perf, now = vise.perf, 1000
vise.perf = { now_ms = function() return now end }
run(1)
check(smoke > 0, "a fresh tick draws")
smoke = 0
now += 1000
hud_fn()
check(smoke == 0, "smoke hides once ticks stop behind the pause menu")
vise.perf = perf