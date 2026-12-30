--!nonstrict
-- Hazard lights at the end of a GPS route. They stay on while the player is out of the car
-- and go off when the player drives it again.
--
--   VEHICLE::_SET_LIGHTS_STATE "h,u32,b,i32,i32->": vehicle, named light, on, 0, 0
--   VEHICLE::_GET_LIGHTS_STATE "h,u32->b": whether a named light is on
--
-- The left, right and hazard lights are separate names. Setting left and right together
-- lights one side only, so hazards need their own.

local Signals = require("cinecam_signals")
local Features = require("cinecam_features")

local Hazards = {}

local LIGHT = { hazard = 0x45497C0D, left = 0xE91D4563, right = 0xF9C8D7FC }

local REACH = 30.0 -- metres from the destination that count as being there
local AT_PIN = 10.0 -- stopped this close is an arrival even with the route still up
local LEVEL = 12.0 -- metres of height: a bridge over the destination is not the destination
local STOPPED = 0.5 -- m/s
local STOP_SECONDS = 1.5
local SLOW = 4.0 -- m/s. Driving through a destination does not flash the hazards
local FORGET = 60.0 -- metres from a destination before it can count again
local SAME_GOAL = 10.0
local DRIVING = 1.0 -- m/s, once the player has been out of the car
local MOVED_ON = 40.0 -- metres. Room to park before the hazards count as driven away
local MOVED_ON_SPEED = 8.0
local POLL = 0.1
local RESEND = 0.5
local MAX_SENDS = 3
local DARK = 1.2 -- longer than the dark half of a blink
local REPORT_AFTER = 2.0

local lit: { [any]: any } = {} -- by vehicle: a second car can arrive while the first still flashes
local trip = nil :: any
local done = nil :: { x: number, y: number }? -- the destination already dealt with
local poll = 0.0
local last_event = "idle"

local function call(name: string, sig: string, ...): (boolean, any)
	return pcall(vise.native.call, name, sig, ...)
end

local function near(ax: number, ay: number, bx: number, by: number, reach: number): boolean
	return (ax - bx) ^ 2 + (ay - by) ^ 2 < reach * reach
end

local function light_on(veh, name: string): boolean
	local ok, on = call("VEHICLE::_GET_LIGHTS_STATE", "h,u32->b", veh, LIGHT[name])
	return ok and on == true
end

local function send(veh, on: boolean)
	call("VEHICLE::_SET_LIGHTS_STATE", "h,u32,b,i32,i32->", veh, LIGHT.hazard, on, 0, 0)
end

local function exists(veh): boolean
	local ok, yes = call("ENTITY::DOES_ENTITY_EXIST", "h->b", veh)
	return ok and yes == true
end

local function note(text: string)
	last_event = text
	vise.log("cinecam: hazards " .. text)
end

local function switch_off(veh, why: string)
	lit[veh] = nil
	if exists(veh) then
		send(veh, false)
	end
	note("off (" .. why .. ")")
	Features.set("hazards", if next(lit) then "active" else "idle", why, true, true)
end

local function switch_on(veh, ctx, why: string)
	done = { x = trip.goal.x, y = trip.goal.y }
	trip = nil
	if lit[veh] ~= nil or not exists(veh) then
		return
	end
	Signals.release() -- before the hazards: its own "off" must not land on top of them
	if light_on(veh, "hazard") then
		note("left alone, already on")
		Features.set("hazards", "blocked", "already_on", true, true)
		return
	end
	lit[veh] = { x = ctx.px, y = ctx.py, left = not ctx.in_vehicle, seen = false, dark = 0, sends = 1, age = 0 }
	send(veh, true)
	Features.set("hazards", "active", why, true, true)
	note("on (" .. why .. ")")
end

-- One line after switching on and one after the player gets out, for the session log.
local function report(veh, r, elapsed: number)
	r.age += elapsed
	if r.age < REPORT_AFTER or r.reported == (if r.left then "out" else "in") then
		return
	end
	r.reported = if r.left then "out" else "in"
	Features.set("hazards", if r.seen then "active" else "unconfirmed", if r.left then "outside" else "inside", true, true)
	note(string.format("%s: hazard seen=%s, now hazard=%s left=%s right=%s", if r.left then "player out" else "player in",
		tostring(r.seen), tostring(light_on(veh, "hazard")), tostring(light_on(veh, "left")), tostring(light_on(veh, "right"))))
end

local function check_light(veh, r, elapsed: number, inside: boolean)
	if not exists(veh) then
		lit[veh] = nil
		note("forgotten, the car is gone")
		Features.set("hazards", if next(lit) then "active" else "idle", "vehicle_gone", true, true)
		return
	end
	if light_on(veh, "hazard") then
		r.seen, r.dark = true, 0
	else
		r.dark += elapsed
		if r.seen and r.dark >= DARK then
			if inside or r.sends >= MAX_SENDS then
				lit[veh] = nil
				note("cancelled by the game or the player")
				Features.set("hazards", if next(lit) then "active" else "idle", "cancelled", true, true)
				return
			end
			-- Getting out can reset the car's lights.
			r.sends += 1
			r.dark = 0
			send(veh, true)
			note("back on, they went dark with the player out")
			Features.set("hazards", "active", "restored_after_exit", true, true)
		elseif not r.seen and r.sends < MAX_SENDS and r.dark >= RESEND * r.sends then
			r.sends += 1
			send(veh, true)
		end
	end
	report(veh, r, elapsed)
end

local function watch(dt: number, ctx, speed: number)
	if next(lit) == nil then
		poll = 0
		return
	end
	poll += dt
	local elapsed = poll
	if poll >= POLL then
		poll = 0
	end
	for veh, r in lit do
		local inside = ctx.in_vehicle == true and ctx.veh == veh
		if not inside and not r.left then
			r.left, r.age, r.sends = true, 0, 1
		end
		if inside and ctx.driver and r.left and speed >= DRIVING then
			switch_off(veh, "driving again")
		elseif inside and ctx.driver and not r.left
			and (speed > MOVED_ON_SPEED or not near(ctx.px, ctx.py, r.x, r.y, MOVED_ON)) then
			switch_off(veh, "drove on")
		elseif elapsed >= POLL then
			check_light(veh, r, elapsed, inside)
		end
	end
end

local function at(ctx, goal, reach: number): boolean
	return near(ctx.px, ctx.py, goal.x, goal.y, reach) and math.abs(ctx.pz - goal.z) < LEVEL
end

-- Whether the route has to be read for this driver.
function Hazards.needed(ctx, cfg): boolean
	return cfg.hazards_enabled == true and ctx.in_vehicle == true and ctx.driver == true and not ctx.boat
end

function Hazards.tick(dt: number, ctx, cfg, preview, road_vehicle: boolean)
	if cfg.hazards_enabled ~= true then
		Hazards.release("switched off in the menu")
		Features.set("hazards", "disabled", "setting", false, true)
		return
	end
	local speed = if ctx.motion then ctx.motion.speed or 0 else 0
	watch(dt, ctx, speed)
	if not next(lit) then
		Features.set("hazards", "idle", if not ctx.in_vehicle then "on_foot" elseif not road_vehicle or not ctx.driver then "no_driver_or_road_car"
			elseif trip and trip.near then "approach" elseif preview and preview.destination then "en_route" else "no_destination", true, true)
	end

	if not ctx.in_vehicle then
		-- Getting out next to the pin counts, even if the game still shows the route.
		if trip ~= nil and (trip.armed or trip.near) then
			switch_on(trip.veh, ctx, "left the car at the destination")
		end
		trip = nil
		return
	end
	if not Hazards.needed(ctx, cfg) or not road_vehicle then
		Hazards.pause() -- the seat can read as empty just before the player is out
		return
	end
	if done ~= nil and not near(ctx.px, ctx.py, done.x, done.y, FORGET) then
		done = nil
	end
	if trip == nil or trip.veh ~= ctx.veh or trip.paused then
		trip = { veh = ctx.veh, still = 0 }
	end

	local goal = preview and preview.fresh and preview.destination
	if goal then
		if trip.armed and not near(goal.x, goal.y, trip.goal.x, trip.goal.y, SAME_GOAL) then
			trip.armed = false -- the next leg has started
		end
		trip.goal = { x = goal.x, y = goal.y, z = goal.z }
		trip.near = at(ctx, goal, REACH) and not (done ~= nil and near(goal.x, goal.y, done.x, done.y, SAME_GOAL))
		trip.still = if speed < STOPPED then trip.still + dt else 0
		if trip.near and trip.still >= STOP_SECONDS and at(ctx, goal, AT_PIN) then
			trip.armed = true
		end
	elseif preview == nil and trip.goal ~= nil and not trip.armed then
		-- The game takes the route down at the destination.
		if trip.near then
			trip.armed = true
		else
			trip.goal = nil
		end
	end

	if trip.armed then
		if not at(ctx, trip.goal, FORGET) then
			trip = nil
		elseif speed <= SLOW then
			switch_on(ctx.veh, ctx, "arrived")
		end
	end
end

function Hazards.on(veh): boolean
	return veh ~= nil and lit[veh] ~= nil
end

function Hazards.indicators(veh): (boolean, boolean, boolean)
	if Hazards.on(veh) or light_on(veh, "hazard") then return true, true, true end
	local left, right = Signals.indicators(veh)
	return left, right, false
end

-- Scenes, shops and other seats. The lights stay on. Driving afterwards starts a new trip,
-- and getting out at the destination still counts as arriving.
function Hazards.pause()
	if trip ~= nil then
		trip.paused = true
	end
end

function Hazards.release(why: string)
	trip, done = nil, nil
	for veh in lit do
		switch_off(veh, why)
	end
end

function Hazards.export()
	local cars = {}
	for veh, r in lit do
		table.insert(cars, { veh = veh, x = r.x, y = r.y, left = r.left, seen = r.seen })
	end
	return { cars = cars, done = done }
end

function Hazards.adopt(saved)
	if type(saved) ~= "table" or type(saved.cars) ~= "table" then
		return
	end
	done = saved.done
	for _, r in saved.cars do
		lit[r.veh] = { x = r.x, y = r.y, left = r.left == true, seen = r.seen == true, dark = 0, sends = 1, age = 0 }
	end
end

function Hazards.status(): string
	return last_event
end

return Hazards
