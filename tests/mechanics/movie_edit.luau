-- Exercise the director independently of route scan cadence and the home spring.
local Director = require("cinecam_director")
local ctx = { veh = VEH, ped = PED, clock = 0, steer = 0 }
local rig = {
	ax = 0, ay = 0, az = 30, hx = 0, hy = 1, car_pitch = 0,
	length = 4.6, width = 2, top = 1.4, bottom = -0.5, speed = 30,
	look = 0, look_pitch = 0, flip = 0, burnout = 0, spin_k = 0,
}
local dynamics = { yaw_rate = 0, slip = 0 }
local dt = 1 / 30
world.in_vehicle, world.rider = true, true

local function turn(seconds, angle)
	return { fresh = true, confident = true,
		turn = { ahead = seconds * rig.speed, eta = seconds, angle = angle, in_progress = false } }
end

local function step(n, interrupted)
	for _ = 1, n do
		ctx.clock += dt
		rig.ay += dt * rig.speed
		world.car.y = rig.ay
		rig.x, rig.y, rig.cz = 0, rig.ay - 7.5, 31.9
		rig.view_yaw, rig.pitch, rig.roll, rig.fov = 0, -6, 0.5, 50
		Director.update(dt, ctx, rig, dynamics, interrupted == true)
		if Director.shot() == "home" then
			assert(rig.x == 0 and rig.y == rig.ay - 7.5 and rig.cz == 31.9
				and rig.view_yaw == 0 and rig.pitch == -6 and rig.roll == 0.5 and rig.fov == 50,
				"home must be the current solved chase")
		end
	end
	return Director.shot()
end

local function skipped(why)
	return Director.shot() == "home" and string.find(Director.status(), why, 1, true) ~= nil
end

local function open(preview)
	Director.reset()
	ctx.preview = preview
	return step(76)
end

check(open(turn(6, 45)) == "quarter", "six seconds before a soft bend fits a quarter move")
for _, angle in { -160, 160 } do
	check(open(turn(6, angle)) == "side", "six seconds before a hairpin fits only a shorter move")
	ctx.preview = nil
	check(step(83) == "side" and step(1) == "home", "route loss keeps the original 2.8 second move")
end
check(open(turn(5.6, 160)) == "front", "a 2.6 second window fits the front shot on a straight")
ctx.steer = -0.2
step(1)
check(skipped("straight"), "even a gentle bend ends a front shot")
check(open(turn(5.6, 160)) == "home", "no front shot on a curve")
ctx.steer = 0
check(open(turn(5.4, -180)) == "home" and skipped("window"), "stay home when no shot fits")
ctx.preview.turn.in_progress = true
step(20)
ctx.preview = turn(3, 90)
check(step(60) == "home", "a second close bend keeps chase through the exit")
ctx.preview = nil
check(step(2) == "quarter", "a skipped move is still next when the road opens")
ctx.preview = turn(1, 100)
check(step(1) == "home" and skipped("turn"), "a new imminent turn ends a live shot")

for _, field in { "fresh", "confident" } do
	local preview = turn(1, 90)
	preview[field] = false
	check(open(preview) == "quarter", "ignore a turn without " .. field .. " GPS data")
end
local uncertain = turn(6.3, 160)
uncertain.turn.eta = math.huge
check(open(uncertain) == "front", "unknown ETA uses distance and extra braking allowance")

Director.reset()
ctx.preview = turn(6.3, 160)
check(step(75) == "home" and skipped("quarter probe"), "never cut on a pending first answer")
ctx.preview = turn(6, 160)
check(step(1) == "home" and skipped("side probe"), "a shorter window requires a new probe")
check(step(1) == "side", "only the replacement angle's own answer clears it")
ctx.brake = true
check(step(1) == "home" and skipped("braking"), "brake input wins on the same frame")
ctx.brake = false
ctx.preview = nil
check(step(107) == "home" and step(2) == "wide", "wait 3.6 seconds plus a clear probe before the wide shot")
ctx.steer = 0.8
check(step(1) == "home" and skipped("steering"), "hard steering wins without waiting for rotation")
ctx.steer = 0
open(nil)
ctx.motion = { confident = true, fresh = true, turn_rate = math.rad(-22), accel = 0 }
check(step(1) == "home" and skipped("steering"), "a turning path vetoes the shot before the nose catches up")
ctx.motion.turn_rate = 0
open(nil)
ctx.autodrive, ctx.motion.accel = true, -6
check(step(1) == "home" and skipped("braking"), "automatic braking needs no pedal input")
ctx.autodrive, ctx.motion = false, nil
open(nil)
rig.looking_lr = true
check(step(1) == "home" and skipped("look"), "manual look takes over immediately")
rig.looking_lr = false
open(nil)
check(step(1, true) == "home" and skipped("interrupted"), "gameplay handoff cancels the move")
ctx.boat = true
check(open(nil) == "home" and step(120) == "home", "boats stay home")
ctx.boat = false

-- The driver's own body ends a successful sight line. A wall in front
-- of the driver, on the other hand, must veto even an already live shot.
world.boxes = { { 2, -10000, 25, 3, 10000, 40 } }
check(open(nil) == "home" and skipped("blocked"), "reject a blocked opening angle")
world.boxes = {}
check(step(25) == "side", "retry on the other flank with a fresh probe")
world.boxes = { { -4, -10000, 25, -2, 10000, 40 } }
check(step(1) == "home" and skipped("blocked"), "a live occlusion cuts straight back to chase")
world.boxes = {}
-- Keep the mock rider in the same place between launch and poll.
local Collision = require("cinecam_collision")
Collision.clear_movie()
local function sight()
	return Collision.movie_clearance(ctx, rig, 6, rig.ay, 32)
end
check(sight() == nil and sight() == 1, "visible driver is part of the subject")
world.boxes = { { 2, rig.ay - 1, 30, 3, rig.ay + 1, 33 } }
local fraction = sight()
check(fraction and fraction > 0 and fraction < 1, "a nearer wall reports only the clear fraction of the line")
world.boxes = {}
open(nil)
local result = natives["SHAPETEST::GET_SHAPE_TEST_RESULT"]
natives["SHAPETEST::GET_SHAPE_TEST_RESULT"] = function() return 1 end
check(step(8) == "home" and skipped("expired"), "a stalled replacement cannot authorize a shot forever")
natives["SHAPETEST::GET_SHAPE_TEST_RESULT"] = result

ctx.roadView = { fresh = true, clear = true }
ctx.motion = { fresh = true, confident = true, turn_rate = 0, accel = 0 }
for _, sign in { -1, 1 } do
	ctx.autodrive = false
	local preview = turn(1.4, sign * 45)
	preview.progress, preview.turn.start, preview.turn.finish = 20, 50, 105
	check(open(preview) == "home", "manual driving stays behind the car before the bend")
	ctx.autodrive = true
	check(open(preview) == "bend" and rig.x * sign > 0, "Auto Drive takes the outside of the bend")
	preview.progress, preview.turn.in_progress = 65, true
	ctx.motion.turn_rate = math.rad(12) * sign
	check(step(6) == "bend", "travel agrees with the route through the bend")
	ctx.motion.turn_rate = 0
	check(step(1) == "home", "going straight instead of turning cancels the move")
	ctx.roadView.phase, ctx.roadView.passSide = "alongside", sign
	local straight = { confident = true, fresh = true }
	check(open(straight) == "pass" and rig.x * sign < 0, "the tracking shot stays on the passing flank")
	ctx.roadView.abort = true
	check(step(1) == "home" and skipped("aborted"), "a failed pass reveals chase immediately")
	ctx.roadView.abort, ctx.roadView.phase = nil, nil
end
ctx.autodrive = false
for _, field in { "arrival", "signal", "hazard" } do
	assert(open(nil) == "quarter")
	ctx.roadView[field] = if field == "hazard" then "pedestrian" else true
	check(step(1) == "home" and step(150) == "home", field .. " vetoes both live and pending shots")
	ctx.roadView[field] = nil
	check(step(10) == "home", "wait for sustained clearance after " .. field)
end
ctx.roadView.fresh = false
check(open(nil) == "home" and skipped("waiting for road"), "expired traffic data cannot clear a new shot")
