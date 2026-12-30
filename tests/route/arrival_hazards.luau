-- Hazard lights at the end of a GPS route
local Hazards = require("cinecam_hazards")
local Signals = require("cinecam_signals")
local sig = world.signals

check(Config.get("hazards_enabled") == true, "hazards on arrival are on by default")

local px, py, speed = 0, 0, 10
local clock = 0
local ctx = { in_vehicle = true, driver = true, boat = false, veh = world.veh_handle, motion = {} }
local cfg = { hazards_enabled = true, signals_enabled = true, show_distance = 60, road_enabled = false, arrows_enabled = false }

local function step(seconds: number?)
	for _ = 1, math.max(1, math.floor((seconds or 1 / 60) * 60 + 0.5)) do
		clock += 1 / 60
		ctx.clock = clock
		if ctx.in_vehicle then
			py += speed / 60
			ctx.px, ctx.py, ctx.pz, ctx.fx, ctx.fy, ctx.fz = px, py, 30, 0, 1, 0
			ctx.motion = { confident = true, speed = speed, vx = 0, vy = speed }
		else
			ctx.motion = nil
		end
		Route.tick(1 / 60, ctx, cfg, Signals.needed(ctx, cfg) or Hazards.needed(ctx, cfg))
		Hazards.tick(1 / 60, ctx, cfg, Route.preview(), true)
		Signals.tick(1 / 60, ctx, cfg, Route.preview(), not Hazards.on(ctx.veh))
	end
end

-- A straight road north. The destination is at y = 200.
local function straight()
	local pts = {}
	for i = 0, 25 do
		table.insert(pts, { 0, i * 8, 30 })
	end
	return pts
end

local function start(from: number, slot: number?)
	Hazards.release("test")
	Signals.release()
	-- A finished route is ignored until its slot clears, so clear it between cases.
	world.routes = {}
	cfg.hazards_enabled, ctx.in_vehicle, ctx.veh, speed = true, true, world.veh_handle, 0
	step(1)
	Route.reset()
	Hazards.release("test")
	world.routes = { [slot or 0] = straight() }
	world.junctions = {}
	sig.left, sig.right, sig.hazard, sig.dead = false, false, false, false
	px, py, speed = 0, from, 10
	cfg.hazards_enabled, ctx.in_vehicle, ctx.driver, ctx.boat = true, true, true, false
	ctx.veh = world.veh_handle
	table.clear(sig.sent)
end

local function get_out()
	ctx.in_vehicle, ctx.veh = false, nil
end

local function get_in()
	ctx.in_vehicle, ctx.veh = true, world.veh_handle
end

local function sent(): string
	return table.concat(sig.sent, ", ")
end

local function arrive(slot: number?)
	start(170, slot)
	step(1.8) -- y = 188
	speed = 3
	world.routes = {} -- the game takes the route down near the pin
	step(1)
	speed = 0
	step(1)
end

-- The whole visit, on both kinds of route.
for _, slot in { 0, 2 } do
	local kind = if slot == 0 then "waypoint" else "mission"
	arrive(slot)
	check(sent() == "hazard on" and sig.hazard, "arriving on a " .. kind .. " route switches the hazards on: " .. sent())
	get_out()
	step(30)
	check(sent() == "hazard on" and sig.hazard, "they stay on with the player out of the car: " .. sent())
	get_in()
	step(5)
	check(sig.hazard, "sitting back in the parked car leaves them on")
	speed = 3
	step(0.5)
	check(sent() == "hazard on, hazard off" and not sig.hazard, "driving it again switches them off: " .. sent())
	speed = 0
	step(5)
	get_out()
	step(1)
	check(sent() == "hazard on, hazard off", "and they stay off")
end

-- Driving through is not arriving.
start(150)
speed = 20
step(2)
world.routes = {}
step(6)
speed = 0
step(3)
check(sent() == "", "passing the destination at speed never flashes them: " .. sent())

-- Still far away.
start(20)
speed = 0
step(4)
get_out()
step(1)
check(sent() == "", "getting out far from the destination does nothing: " .. sent())
start(20)
step(1)
world.routes, speed = {}, 0
step(3)
check(sent() == "", "clearing a far waypoint does nothing: " .. sent())

-- A red light 25 m short of the pin.
start(170)
step(0.5)
speed = 0
step(10)
check(sent() == "", "waiting 25 m short is not an arrival: " .. sent())
get_out()
step(0.5)
check(sent() == "hazard on", "getting out there is: " .. sent())

-- Stopped at the pin with the route still up.
start(170)
step(2.3) -- y = 193
speed = 0
step(2)
check(sent() == "hazard on", "stopping at the pin counts while the route is still shown: " .. sent())
speed = 3
step(2)
check(sig.hazard, "parking nearby keeps them on")
speed = 12
step(1)
check(sent() == "hazard on, hazard off", "driving on without getting out ends them: " .. sent())

-- Cancelled in the car, and reset by getting out.
arrive()
sig.hazard = false
step(3)
check(sent() == "hazard on" and not sig.hazard, "hazards cancelled in the car are left off: " .. sent())
get_out()
step(2)
check(sent() == "hazard on", "getting out afterwards does not bring them back")
arrive()
get_out()
step(0.2)
sig.hazard = false
step(2)
check(sent() == "hazard on, hazard on" and sig.hazard, "lights that reset when the player gets out come back: " .. sent())

-- A blinking readback is not a cancel.
arrive()
for i = 1, 12 do
	sig.hazard = i % 2 == 0
	step(0.4)
end
check(sent() == "hazard on", "the dark half of a blink is not read as cancelled")

-- A setter that does nothing is not hammered.
start(170)
sig.dead = true
step(2.3)
speed = 0
step(10)
check(#sig.sent == 3, string.format("an unanswered light is sent %d times, then left", #sig.sent))

-- Already on: not ours to switch off.
start(170)
sig.hazard = true
step(2.3)
speed = 0
step(3)
speed = 12
step(3)
check(sent() == "" and sig.hazard, "hazards that were already on are left alone: " .. sent())

-- Scenes, seats and the toggle.
arrive()
Signals.release()
Hazards.pause()
step(1)
check(sent() == "hazard on" and sig.hazard, "a scene leaves them on: " .. sent())
start(170)
step(1.8)
speed = 0
step(0.5)
ctx.driver = false -- the seat empties before the player is out
step(0.2)
get_out()
step(0.5)
check(sent() == "hazard on", "an empty seat on the way out still counts: " .. sent())
arrive()
cfg.hazards_enabled = false
step()
check(sent() == "hazard on, hazard off", "the toggle switches them off: " .. sent())

-- Two cars.
arrive()
get_out()
step(1)
local other = string.rep("\7", 16)
world.objects[other] = { x = 0, y = 0, z = 0 }
ctx.in_vehicle, ctx.veh, speed = true, other, 15
step(2)
check(sent() == "hazard on" and sig.hazard, "driving another car leaves the parked one flashing: " .. sent())
world.objects[other] = nil

-- A script reload keeps track of the parked car.
arrive()
get_out()
step(1)
local saved = Hazards.export()
Hazards.release("test")
sig.hazard = true
table.clear(sig.sent)
Hazards.adopt(saved)
step(1)
check(sent() == "" and sig.hazard, "a reload leaves the parked car alone")
get_in()
speed = 5
step(0.5)
check(sent() == "hazard off", "and driving it afterwards switches them off: " .. sent())

-- The car is gone.
arrive()
get_out()
step(1)
local exists = natives and natives["ENTITY::DOES_ENTITY_EXIST"]
if exists then
	natives["ENTITY::DOES_ENTITY_EXIST"] = function() return false end
	step(1)
	check(not Hazards.on(world.veh_handle), "a car that despawned is forgotten")
	natives["ENTITY::DOES_ENTITY_EXIST"] = exists
end

-- The whole mod, with the camera and overlays off.
Hazards.release("test")
Signals.release()
Route.reset()
sig.left, sig.right, sig.hazard, sig.dead = false, false, false, false
table.clear(sig.sent)
start_driving()
Config.set("road_enabled", false)
Config.set("arrows_enabled", false)
Config.set("cam_enabled", false)
world.fwd.x, world.fwd.y = 0, 1
world.car.x, world.car.y, world.speed = 0, 160, 10
world.routes = { [0] = straight() }
for _ = 1, 190 do
	world.car.y += 10 / 60
	tick()
end
world.speed = 0
tick(150)
check(sent() == "hazard on", "the running mod switches them on at the pin: " .. sent())
Config.set("hazards_enabled", false)
tick(2)
check(not sig.hazard, "the menu toggle switches them off")
Config.reset("hazards_enabled")
Config.reset("cam_enabled")
Config.reset("road_enabled")
Config.reset("arrows_enabled")
