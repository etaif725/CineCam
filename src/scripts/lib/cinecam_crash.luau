--!nonstrict
-- Shared crash timing. Chopper tilts its lens, Cinematic uses one compression.
--
-- The game clock is the one thing CineCam changes outside its own camera, so it is held tightly:
--   * it only starts from normal speed, so a mission's or another mod's slow motion is left alone
--   * it ends after SLOW_MAX real seconds, whatever the car is doing
--   * if someone else changes the clock meanwhile, CineCam lets go without writing over it
--   * Crash.guard gives normal speed back on the first tick the active shot did not ask for it

local Crash = {}

local SLOW = 0.35 -- game speed at the bottom of the slow motion
local SLOW_IN, SLOW_OUT = 14.0, 3.5
local SLOW_MAX = 4.0 -- real seconds
local COOLDOWN = 2.5 -- real seconds between two slow motions
local SCALE_EPS = 0.001

local HIT_DROP = 5.5 -- m/s lost against a recent average. Full braking stays near 2.
local HIT_RATE = 7.0
local FLIP_UP = 0.35 -- the roof is tipped about 70 degrees from the sky
local FLIP_SPEED = 3.0 -- m/s, so a car lying on its roof is not a flip
local ENGINE_YELLOW, ENGINE_RED = 0.70, 0.35
local HOLD_HIT, HOLD_FLIP = 1.6, 0.7 -- real seconds after the last sign of a crash

local ZOOM_IN, ZOOM_OUT = 5.0, 2.0
local TILT = 5.0 -- degrees

local s = {
	vehicle = nil,
	grounded = false,
	impact_at = -math.huge,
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
	return if ok and type(v) == "number" and v - v == 0 then v else nil
end

local function set_speed(v: number): boolean
	return (call("MISC::SET_TIME_SCALE", "f32->", v))
end

-- Check even the first write. The game may take over before we ever
-- see a matching readback. A different clock belongs to someone else.
function Crash.release()
	s.slow = 0.0
	s.slow_on = false
	if s.wrote ~= nil then
		local now = game_speed()
		-- If a native is temporarily unavailable, keep only the last write
		-- for the next guard tick. Never restore without a matching read.
		if now == nil or (math.abs(now - s.wrote) < SCALE_EPS and not set_speed(1.0)) then
			return
		end
		s.wrote = nil
		s.slow_ready = s.clock + COOLDOWN
	end
end

function Crash.reset()
	Crash.release()
	s.vehicle = nil
	s.impact_at = -math.huge
	s.speed, s.health, s.real = nil, nil, nil
	s.hot_until = -math.huge
	s.zoom = 0.0
end

local function sign_of_crash(ctx, dt: number): (string?, number)
	local why: string?, hold = nil, 0.0
	local ok_speed, speed = call("ENTITY::GET_ENTITY_SPEED", "h->f32", ctx.veh)
	if not ok_speed or type(speed) ~= "number" or speed - speed ~= 0 or speed < 0 then
		-- A missed read is not a stop. Seed a new average on the next sample.
		s.speed = nil
		return nil, 0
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

local function slow_motion(dt: number, crashing: boolean, allowed: boolean, start: boolean)
	if not allowed or (s.wrote ~= nil and s.slow == 0) then
		Crash.release()
		return
	end
	if s.wrote ~= nil then
		local now = game_speed()
		if now == nil then
			Crash.release()
			return
		elseif math.abs(now - s.wrote) >= SCALE_EPS then
			s.wrote = nil
			s.slow_ready = s.clock + COOLDOWN
			Crash.release()
			return
		end
	end
	if start and crashing and not s.slow_on and s.wrote == nil and s.clock >= s.slow_ready then
		local now = game_speed()
		if now ~= nil and math.abs(now - 1) < SCALE_EPS then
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

-- Only the ground shot supplies a camera handle. Verify rendering when
-- there's an actual incident, not on every ordinary driving tick.
function Crash.tick(dt: number, ctx, live: boolean, strength: number, chase_cam: number?): (number, number, number)
	local grounded = chase_cam ~= nil
	if ctx.veh ~= s.vehicle or grounded ~= s.grounded then
		Crash.reset()
		s.vehicle, s.grounded = ctx.veh, grounded
	end
	s.seen = true
	local step = real_step(dt)
	s.clock += step
	local why, hold = sign_of_crash(ctx, step)
	if grounded and (why ~= nil or s.clock < s.hot_until or s.wrote ~= nil) then
		local ok, showing = call("CAMERA::IS_CAM_RENDERING", "i32->b", chase_cam)
		if not ok or showing ~= true then
			Crash.reset()
			return 0, 0, 0
		end
	end
	local start = why ~= nil and live and s.clock >= s.hot_until
	if why ~= nil and live then
		if start then
			s.impact_at = s.clock
			s.side = -s.side
			vise.log("cinecam: " .. (if grounded then "cinematic" else "chopper") .. " crash shot (" .. why .. ")")
		end
		s.hot_until = math.max(s.hot_until, s.clock + hold)
	end
	local crashing = live and s.clock < s.hot_until
	slow_motion(step, crashing, live and strength > 0.001 and ctx.focus ~= true and ctx.phone_first ~= true, start)
	s.zoom = approach(s.zoom, if crashing then 1 else 0, if crashing then ZOOM_IN else ZOOM_OUT, step)
	if s.zoom < 0.002 then
		s.zoom = 0.0
	end
	local k = smoothstep(s.zoom)
	if grounded then
		local phase = math.min(1, (s.clock - s.impact_at) / 0.36)
		return k, 0, 16 * phase^2 * (1 - phase)^2
	end
	return k, if strength > 0.001 then k * TILT * s.side else 0.0, 0
end

-- Runs every tick in its own callback, so an error or an early return in the main tick can never
-- leave the game slowed down.
function Crash.guard()
	if not s.seen and (s.vehicle ~= nil or s.wrote ~= nil) then
		-- Also discard the old speed and lens envelope across a handoff.
		Crash.reset()
	end
	s.seen = false
end

return Crash
