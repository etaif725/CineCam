--!nonstrict
-- NOS displacement in metres relative to the moving shot.

local Catch = {}

local LAG_MAX = {
	["b:vanilla_close"] = 2.6,
	["b:vanilla_normal"] = 3.2,
	["b:vanilla_far"] = 3.6,
	["b:fly_drone"] = 5.0,
	["b:fly_drone_dyn"] = 4.5,
	["b:rider_close"] = 1.4,
	["b:scooter"] = 1.4,
	["b:street_chase"] = 2.2,
}

local SPEED_MIN = 6.0 -- m/s: a crawl keeps the preset stand-off
-- Seconds the car runs ahead before the camera chases. Every burst draws its own delay. The
-- top leaves room for one 30 FPS frame below 250 ms.
local PULL_MIN, PULL_MAX = 0.12, 0.21
local PULL_SHARE = 0.55 -- share of the car's travel in that time that opens as a gap
local CATCH_TIME = 0.24
local HOLD_SHARE = 0.32
local RETURN = 0.50

-- Chopper chase retains its speed-driven pursuit.
local DROP = 0.48 -- camera speed share kept when boost starts
local ACCEL_LO, ACCEL_HI = 1.15, 5.2 -- catch-up rate, ramps with hold time
local HOLD_RAMP = 1.35 -- seconds to reach the faster catch
local RETURN_RATE = 2.6 -- how quickly leftover lag eases home after boost
local CLOSE_LO, CLOSE_HI = 1.1, 2.4 -- extra camera speed per metre of lag

local s = {
	lag = 0.0,
	start_lag = 0.0,
	peak_lag = 0.0,
	cam_speed = 0.0,
	hold = 0.0,
	pull = PULL_MAX,
	on = false,
	release = nil :: number?,
	key = nil :: string?,
}

-- Its own sequence, so a burst never disturbs the random stream the wind streaks use.
local seed = 4021
local function next_pull(): number
	seed = (seed * 16807) % 2147483647
	return PULL_MIN + (PULL_MAX - PULL_MIN) * seed / 2147483647
end

local function approach(current: number, target: number, rate: number, dt: number): number
	return current + (target - current) * (1 - math.exp(-rate * dt))
end

local function smoothstep(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

function Catch.reset()
	s.lag, s.cam_speed, s.hold, s.on, s.key = 0.0, 0.0, 0.0, false, nil
	s.start_lag, s.peak_lag = 0.0, 0.0
	s.release = nil
end

function Catch.lag(): number
	return s.lag
end

function Catch.active(): boolean
	return s.on or s.release ~= nil
end

function Catch.returning(): boolean
	return s.release ~= nil
end

function Catch.wants(key: string?, nos: boolean, speed: number): boolean
	return key ~= nil and nos and speed >= SPEED_MIN
end

local function magnetic(dt, speed, cap, nos, strength)
	if nos and (s.on or speed >= SPEED_MIN) then
		if not s.on then
			-- A second press starts at the current gap.
			s.on, s.release, s.hold = true, nil, 0
			s.pull = next_pull()
			s.start_lag = s.lag
			s.peak_lag = math.max(s.lag, math.min(cap * strength, speed * s.pull * PULL_SHARE))
		end
		s.hold += dt
		if s.hold < s.pull then
			s.lag = s.start_lag + (s.peak_lag - s.start_lag) * smoothstep(s.hold / s.pull)
		else
			-- The camera gains on the car even under sustained acceleration.
			-- Keep some tension until the game says nitrous has stopped.
			local t = (s.hold - s.pull) / CATCH_TIME
			s.lag = s.peak_lag * (HOLD_SHARE + (1 - HOLD_SHARE) / (1 + t * t))
		end
		return s.lag
	end
	if s.on then
		s.start_lag, s.release, s.on = s.lag, 0, false
	end
	if s.release == nil then return 0 end
	s.release += dt
	-- Don't add a frame when elapsed time rounds just below the end.
	if s.release < RETURN - 1e-9 then
		s.lag = s.start_lag * (1 - smoothstep(s.release / RETURN))
	else
		s.lag, s.release = 0, nil
	end
	return s.lag
end

function Catch.update(dt: number, speed: number, key: string?, nos: boolean, blocked: boolean, strength: number): number
	if s.key ~= key then
		Catch.reset()
		s.key = key
	end
	if key ~= "b:chopper_chase" then
		if blocked or strength <= 0 then
			-- A manual look, handoff or disabled effect isn't a NOS release.
			s.on, s.release = false, nil
			s.lag *= math.exp(-14 * dt)
			if s.lag < 0.001 then s.lag = 0 end
			return s.lag
		end
		return magnetic(dt, speed, LAG_MAX[key] or 2.5, nos, math.min(1, strength))
	end
	local cap = 11.0
	speed = math.max(0.0, speed)
	local want = nos and not blocked and speed >= SPEED_MIN
	if not want then
		s.on = false
		s.hold = 0.0
		s.cam_speed = speed
		s.lag = approach(s.lag, 0.0, RETURN_RATE, dt)
		if s.lag < 0.01 then
			s.lag = 0.0
		end
		return s.lag
	end
	if not s.on then
		s.on = true
		s.hold = 0.0
		s.cam_speed = speed * DROP
	end
	s.hold += dt
	local ramp = smoothstep(s.hold / HOLD_RAMP)
	local accel = ACCEL_LO + (ACCEL_HI - ACCEL_LO) * ramp
	local close = CLOSE_LO + (CLOSE_HI - CLOSE_LO) * ramp
	-- Stay faster than the car once a gap exists, so the camera keeps trying to catch up.
	local target = speed + math.min(cap, s.lag) * close
	s.cam_speed = approach(s.cam_speed, target, accel, dt)
	s.lag += (speed - s.cam_speed) * dt
	s.lag = math.clamp(s.lag, 0.0, cap)
	return s.lag
end

return Catch
