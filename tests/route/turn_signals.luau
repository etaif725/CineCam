-- Automatic turn signals ahead of GPS turns
local Signals = require("cinecam_signals")
local sig = world.signals

check(Config.get("signals_enabled") == true, "turn signals are on by default")

local px, py, fx, fy, speed = 0, 0, 0, 1, 15
local clock = 0
local ctx = { in_vehicle = true, driver = true, boat = false, veh = world.veh_handle, motion = {} }
local cfg = { signals_enabled = true, show_distance = 60, road_enabled = false, arrows_enabled = false }

local function step(seconds: number?, road: boolean?)
	for _ = 1, math.max(1, math.floor((seconds or 1 / 60) * 60 + 0.5)) do
		px += fx * speed / 60
		py += fy * speed / 60
		clock += 1 / 60
		ctx.px, ctx.py, ctx.pz, ctx.fx, ctx.fy, ctx.fz, ctx.clock = px, py, 30, fx, fy, 0, clock
		ctx.motion = { confident = true, speed = speed, vx = fx * speed, vy = fy * speed }
		Route.tick(1 / 60, ctx, cfg, Signals.needed(ctx, cfg))
		Signals.tick(1 / 60, ctx, cfg, Route.preview(), road ~= false)
	end
end

local function start(route, slot: number?, from: number?)
	Signals.release()
	Route.reset()
	world.routes = { [slot or 0] = route }
	world.junctions = {}
	sig.left, sig.right, sig.dead = false, false, false
	table.clear(sig.sent)
	px, py, fx, fy, speed = 0, from or 0, 0, 1, 15
	cfg.signals_enabled, ctx.in_vehicle, ctx.driver, ctx.boat = true, true, true, false
	ctx.veh = world.veh_handle
end

local function until_on(limit: number?): boolean
	for _ = 1, (limit or 6) * 60 do
		step()
		if #sig.sent > 0 then
			return true
		end
	end
	return false
end

local function sent(): string
	return table.concat(sig.sent, ", ")
end

-- Left, right, waypoint and mission routes. The corner is at y = 120.
for _, case in { { true, 0, "left", "waypoint" }, { false, 0, "right", "waypoint" }, { true, 2, "left", "mission" }, { false, 2, "right", "mission" } } do
	start(l_route(30, case[1]), case[2])
	until_on()
	local lead = 120 - py
	check(sent() == case[3] .. " on" and lead > 55 and lead < 72,
		string.format("a %s turn on a %s route signals %.0f m ahead: %s", case[3], case[4], lead, sent()))
	while py < 119 do
		step()
	end
	check(sent() == case[3] .. " on", "the signal is switched on once and stays through the approach")
	fx, fy = if case[1] then -1 else 1, 0
	step(1.5)
	check(sent() == case[3] .. " on, " .. case[3] .. " off" and not sig.left and not sig.right,
		"it goes off once the car is on the exit road: " .. sent())
end

-- Waiting at the line: no arrival time, still signalling.
start(l_route(30, true), 0, 95)
speed = 0
step(6)
check(sent() == "left on" and sig.left, "stopped 25 m before the turn, the signal stays on: " .. sent())

-- A slower car signals later.
start(l_route(30, true), 0, 60)
speed = 5
until_on(10)
check(120 - py < 32 and 120 - py > 26, string.format("in slow traffic the signal starts %.0f m ahead", 120 - py))

-- Not taking the turn.
start(l_route(30, true))
until_on()
while py < 175 do
	step()
end
check(sent() == "left on, left off", "driving straight on ends the signal: " .. sent())

-- U-turns are always to the left, whichever way the line bends.
for _, west in { true, false } do
	local u = {}
	for i = 0, 12 do
		table.insert(u, { 0, i * 8, 30 })
	end
	local k = if west then -1 else 1
	table.insert(u, { k * 5, 100, 30 })
	for i = 12, 0, -1 do
		table.insert(u, { k * 10, i * 8, 30 })
	end
	start(u, 0, 20)
	until_on()
	check(Route.preview().turn.uturn and sent() == "left on", "a U-turn signals left: " .. sent())
end

-- A bend in the road is quiet. The same angle at a junction signals.
local function bend_route()
	local pts = {}
	for i = 0, 15 do
		table.insert(pts, { 0, i * 8, 30 })
	end
	local a = math.rad(45)
	for i = 1, 15 do
		table.insert(pts, { -math.sin(a) * i * 8, 120 + math.cos(a) * i * 8, 30 })
	end
	return pts
end
start(bend_route())
check(not until_on(7), "a 45 degree road bend does not signal: " .. sent())
start(bend_route())
world.junctions = { { 0, 120, 30 } }
until_on()
check(sent() == "left on", "a 45 degree turn at a junction signals: " .. sent())
start(bend_route())
world.junctions = { { 0, 80, 30 } }
check(not until_on(7), "a junction 40 m before a bend does not make the bend a turn")

-- The player's own signal, and a cancelled one.
start(l_route(30, true))
sig.right = true
step(4)
check(sent() == "" and sig.right, "a signal that is already on is left alone")
start(l_route(30, true))
until_on()
step(0.3)
sig.left = false
step(1.5)
check(sent() == "left on" and not sig.left, "a cancelled signal is not switched back on: " .. sent())

-- A blinking readback is not a cancel.
start(l_route(30, true), 0, 95)
speed = 0
step(0.1)
for i = 1, 12 do
	sig.left = i % 2 == 0
	step(0.4)
end
check(sent() == "left on", "the dark half of a blink is not read as cancelled")

-- A setter that does nothing is not hammered.
start(l_route(30, true), 0, 95)
sig.dead, speed = true, 0
step(8)
check(#sig.sent == 3, string.format("an unanswered signal is sent %d times, then left", #sig.sent))

-- Route changes.
start(l_route(30, true))
until_on()
world.routes[0] = nil
step(1.5)
check(sent() == "left on, left off", "clearing the waypoint ends the signal: " .. sent())
start(l_route(30, true))
until_on()
world.routes[0] = l_route(30, false)
step(1.2)
check(sent() == "left on, left off, right on" and sig.right and not sig.left, "a reroute the other way switches sides: " .. sent())

-- Two lefts through a median, 24 m apart: one signal.
local median = {}
for i = 0, 15 do
	table.insert(median, { 0, i * 8, 30 })
end
for i = 1, 3 do
	table.insert(median, { -i * 8, 120, 30 })
end
for i = 1, 15 do
	table.insert(median, { -24, 120 - i * 8, 30 })
end
start(median)
until_on()
while py < 119 do
	step()
end
fx, fy, speed = -1, 0, 8
while px > -23 do
	step()
end
check(sent() == "left on", "two lefts across a median share one signal: " .. sent())
fx, fy = 0, -1
step(2)
check(sent() == "left on, left off", "and it ends after the second: " .. sent())

-- Release paths.
for _, case in { "toggle", "seat", "exit", "boat", "scene" } do
	start(l_route(30, true))
	until_on()
	if case == "toggle" then
		cfg.signals_enabled = false
	elseif case == "seat" then
		ctx.driver = false
	elseif case == "exit" then
		ctx.in_vehicle = false
	elseif case == "scene" then
		Signals.release()
	end
	if case ~= "scene" then
		step(1 / 60, case ~= "boat")
	end
	check(sent() == "left on, left off", "released on " .. case .. ": " .. sent())
end
start(l_route(30, true))
cfg.signals_enabled = false
world.native_counts = {}
step(5)
check(#sig.sent == 0 and next(world.native_counts) == nil, "switched off, it reads and sends nothing")
world.native_counts = nil

-- The whole mod: on by default, with the camera off, and gone after the toggle.
Signals.release()
Route.reset()
table.clear(sig.sent)
sig.left, sig.right = false, false
start_driving()
Config.set("road_enabled", false)
Config.set("arrows_enabled", false)
Config.set("cam_enabled", false)
world.fwd.x, world.fwd.y = 0, 1
world.car.x, world.car.y, world.speed = 0, 40, 15
world.routes = { [0] = l_route(30, true) }
for _ = 1, 150 do
	world.car.y += 15 / 60
	tick()
end
check(sig.sent[1] == "left on" and sig.left, "the running mod signals with the camera, band and arrows off: " .. sent())
Config.set("signals_enabled", false)
tick(2)
check(not sig.left, "the menu toggle turns the signal off")
Config.reset("signals_enabled")
Config.reset("cam_enabled")
Config.reset("road_enabled")
