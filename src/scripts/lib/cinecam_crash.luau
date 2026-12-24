--!nonstrict
-- Chopper chase crash shot. A hard hit, a roll, or an engine that drops into the yellow or red
-- warning zooms the heli's lens in with a slight tilt while the game runs in slow motion.
--
-- The game clock is the one thing CineCam changes outside its own camera, so it is held tightly:
--   * it only starts from normal speed, so a mission's or another mod's slow motion is left alone
--   * it ends after SLOW_MAX real seconds, whatever the car is doing
--   * if someone else changes the clock meanwhile, CineCam lets go without writing over it
--   * Crash.guard gives normal speed back on the first tick the chopper shot did not ask for it

local Crash = {}

local SLOW = 0.35 -- game speed at the bottom of the slow motion
local SLOW_IN, SLOW_OUT = 14.0, 3.5
local SLOW_MAX = 4.0 -- real seconds
local COOLDOWN = 2.5 -- real seconds between two slow motions

local HIT_DROP = 5.5 -- m/s lost against a recent average. Full braking stays near 2.
local HIT_RATE = 7.0
local FLIP_UP = 0.35 -- the roof is tipped about 70 degrees from the sky
local FLIP_SPEED = 3.0 -- m/s, so a car lying on its roof is not a flip
local ENGINE_YELLOW, ENGINE_RED = 0.70, 0.35
local HOLD_HIT, HOLD_FLIP = 1.6, 0.7 -- real seconds after the last sign of a crash

local ZOOM_IN, ZOOM_OUT = 5.0, 2.0
local TILT = 5.0 -- degrees

local s = {
	clock = 0.0,
	real = nil :: number?,
	speed = nil :: number?, -- recent average speed
	health = nil :: number?,
	hot_until = -math.huge,
	zoom = 0.0,
	side = 1.0,
	slow = 0.0, -- 0..1 how far the slow motion is in
	slow_on = false,
	slow_at = 0.0,
	slow_ready = -math.huge,
	wrote = nil :: number?, -- the game speed CineCam last set, or nil while it holds nothing
	trust = false, -- the game has reported back a speed CineCam set
	seen = false,
}

local function call(name: string, sig: string, ...): (boolean, ...any)
	return pcall(vise.native.call, name, sig, ...)
end

local function approach(current: number, target: number, rate: number, dt: number): number
	return current + (target - current) * (1 - math.exp(-rate * dt))
end

local function smoothstep(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Real seconds since the last call. The tick's own dt may slow down with the game.
local function real_step(dt: number): number
	local api = vise.time
	if api == nil or api.clock == nil then
		return dt
	end
	local ok, now = pcall(api.clock)
	if not ok or type(now) ~= "number" then
		return dt
	end
	local was = s.real
	s.real = now
	if was == nil or now < was or now - was > 0.25 then
		return dt
	end
	return now - was
end

local function game_speed(): number?
	local ok, v = call("MISC::_GET_SCRIPT_TIME_SCALE", "->f32")
	return if ok and type(v) == "number" and v == v then v else nil
end

local function set_speed(v: number): boolean
	return (call("MISC::SET_TIME_SCALE", "f32->", v))
end

-- Someone else changed the clock since CineCam's last write.
local function taken(): boolean
	local wrote = s.wrote
	if wrote == nil then
		return false
	end
	local now = game_speed()
	if now == nil then
		return false
	end
	if math.abs(now - wrote) < 0.02 then
		s.trust = true
		return false
	end
	return s.trust
end

-- Gives the game its normal speed back at once.
function Crash.release()
	if s.wrote ~= nil then
		if not taken() then
			set_speed(1.0)
		end
		s.wrote = nil
		s.slow_ready = s.clock + COOLDOWN
	end
	s.slow = 0.0
	s.slow_on = false
end

function Crash.reset()
	Crash.release()
	s.speed, s.health, s.real = nil, nil, nil
	s.hot_until = -math.huge
	s.zoom = 0.0
end

local function sign_of_crash(ctx, dt: number): (string?, number)
	local why: string?, hold = nil, 0.0
	local ok_speed, speed = call("ENTITY::GET_ENTITY_SPEED", "h->f32", ctx.veh)
	if not ok_speed or type(speed) ~= "number" then
		speed = 0.0
	end
	local average = s.speed or speed
	if average - speed > HIT_DROP then
		why, hold = "hit", HOLD_HIT
		average = speed -- one hit counts once
	end
	s.speed = approach(average, speed, HIT_RATE, dt)

	-- The world height of the car's roof direction, from its right and nose directions.
	local ok_right, rx, ry = call("ENTITY::_GET_ENTITY_RIGHT_VECTOR", "h->v3", ctx.veh)
	if why == nil and ok_right and type(rx) == "number" and type(ry) == "number" and not ctx.boat then
		if rx * ctx.fy - ry * ctx.fx < FLIP_UP and speed > FLIP_SPEED then
			why, hold = "roll", HOLD_FLIP
		end
	end

	-- Only the drop into a warning counts. Bullets chipping at a damaged engine do not.
	local ok_health, health = call("VEHICLE::GET_VEHICLE_ENGINE_HEALTH", "h->f32", ctx.veh)
	if ok_health and type(health) == "number" then
		local prev = s.health
		s.health = health
		if prev ~= nil then
			local yellow = prev > ENGINE_YELLOW and health <= ENGINE_YELLOW
			local red = prev > ENGINE_RED and health <= ENGINE_RED
			if yellow or red then
				why, hold = why or "engine", HOLD_HIT
			end
		end
	end
	return why, hold
end

local function slow_motion(dt: number, crashing: boolean, allowed: boolean)
	if not allowed or taken() then
		Crash.release()
		return
	end
	if crashing and not s.slow_on and s.wrote == nil and s.clock >= s.slow_ready then
		local now = game_speed()
		if now == nil or now > 0.98 then
			s.slow_on = true
			s.slow_at = s.clock
		end
	end
	if s.slow_on and (not crashing or s.clock - s.slow_at >= SLOW_MAX) then
		s.slow_on = false
	end
	if not s.slow_on and s.wrote == nil then
		return
	end
	s.slow = approach(s.slow, if s.slow_on then 1 else 0, if s.slow_on then SLOW_IN else SLOW_OUT, dt)
	if not s.slow_on and s.slow < 0.03 then
		Crash.release()
		return
	end
	local want = 1 - (1 - SLOW) * smoothstep(s.slow)
	if s.wrote == nil or math.abs(want - s.wrote) > 0.004 then
		if set_speed(want) then
			s.wrote = want
		else
			Crash.release()
		end
	end
end

-- ctx: this tick's vehicle. live: CineCam's chopper shot is the one on screen. strength: the
-- Effects slider, where zero keeps the zoom and drops the tilt and the slow motion.
-- Returns the zoom from 0 to 1, and the tilt in degrees.
function Crash.tick(dt: number, ctx, live: boolean, strength: number): (number, number)
	s.seen = true
	local step = real_step(dt)
	s.clock += step
	local why, hold = sign_of_crash(ctx, step)
	if why ~= nil and live then
		if s.clock >= s.hot_until then
			s.side = -s.side
			vise.log("cinecam: chopper crash shot (" .. why .. ")")
		end
		s.hot_until = math.max(s.hot_until, s.clock + hold)
	end
	local crashing = live and s.clock < s.hot_until
	slow_motion(step, crashing, live and strength > 0.001 and ctx.focus ~= true)
	s.zoom = approach(s.zoom, if crashing then 1 else 0, if crashing then ZOOM_IN else ZOOM_OUT, step)
	if s.zoom < 0.002 then
		s.zoom = 0.0
	end
	local k = smoothstep(s.zoom)
	return k, if strength > 0.001 then k * TILT * s.side else 0.0
end

-- Runs every tick in its own callback, so an error or an early return in the main tick can never
-- leave the game slowed down.
function Crash.guard()
	if s.wrote ~= nil and not s.seen then
		Crash.release()
	end
	s.seen = false
end

return Crash
