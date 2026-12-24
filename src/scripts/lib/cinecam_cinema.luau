--!nonstrict
-- Cinematic chase motion: how a camera car would film this drive.
--
-- The preset pose is the resting shot. Everything here is an offset on top of it, and every
-- offset returns to zero when the car settles, so distance, height, pitch and FOV stay the
-- preset's own. Launches drop the lens back and braking brings it in. A corner turns the lens
-- toward the exit and banks the horizon, so the road ahead stays on screen. Crashes and
-- landings hit the rig. While the player looks around, the moving parts step aside.
--
-- Only smoothed speeds feed this file. A raw per-frame speed jumps when a frame repeats, and
-- that jump would shake the lens.

local Cinema = {}

Cinema.KEY = "b:cinematic"

local STRENGTH_REF = 1.5 -- the preset's own Effects level counts as full motion

-- Launch and braking. The lag between the speed and a slower copy of it grows with acceleration.
local LAG_RATE = 1.2
local LAG_FULL = 5.0 -- m/s of lag for most of the travel
local DOLLY_BACK, DOLLY_IN = 0.95, 0.55 -- metres
local SPRING = 5.2 -- how firmly the rig follows, radians per second
local DAMPING = 0.86 -- just under critical, so the rig has weight and settles once

-- Speed brings the lens closer as it widens. The car keeps its size and the road rushes by.
local SPEED_LOW, SPEED_HIGH = 15.0, 55.0
local SPEED_DOLLY = 0.75 -- metres
local SPEED_RATE = 1.2

-- Corners.
local TURN_LOW, TURN_HIGH = 5.0, 14.0 -- m/s
local TURN_RATE = 3.8
local LEAD_FULL = math.rad(38) -- turn rate that reaches most of the lead
local LEAD_YAW = 15.0 -- degrees toward the corner exit
local TURN_FOLLOW = 0.45 -- the boom follows this much tighter in a hard corner, so the exit comes into view
local BANK = 2.4 -- degrees
local TRACK_OUT = 0.35 -- metres the lens tracks to the outside

-- Hits and landings.
local HIT_LAG = 3.0 -- full braking stays near 4 m/s of this lag, a crash goes far past it
local HIT_LOW, HIT_HIGH = 4.8, 10.0
local HIT_FADE = 4.2
local HIT_PITCH, HIT_YAW, HIT_ROLL = 0.9, 0.7, 1.3 -- degrees
local LAND_LOW, LAND_HIGH = 2.2, 6.0
local LAND_FADE = 3.4
local LAND_PITCH = 1.5 -- degrees
local LAND_DROP = 0.22 -- metres

local LOOK_FREE, LOOK_FULL = math.rad(2), math.rad(14)
local QUIET_IN, QUIET_OUT = 9.0, 1.6
local HOLD_IN, HOLD_OUT = 5.0, 2.0

local s = {}

Cinema.out = { dist = 0.0, side = 0.0, lift = 0.0, pitch = 0.0, yaw = 0.0, roll = 0.0, follow = 1.0 }

local function approach(current: number, target: number, rate: number, dt: number): number
	return current + (target - current) * (1 - math.exp(-rate * dt))
end

local function smoothstep(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function clear_out()
	local o = Cinema.out
	o.dist, o.side, o.lift, o.pitch, o.yaw, o.roll = 0, 0, 0, 0, 0, 0
	o.follow = 1
end

function Cinema.reset()
	s.fresh = true
	s.level = 0.0 -- 0..1 how much of this shot is up
	s.quiet = 0.0 -- 0..1 how far the player's look has taken over
	s.hold = 0.0 -- 0..1 how far another shot has taken over
	s.t = 0.0
	s.speed, s.slow, s.mid, s.fall, s.fall_slow = 0.0, 0.0, 0.0, 0.0, 0.0
	s.dolly, s.dolly_v = 0.0, 0.0
	s.speed_k, s.turn = 0.0, 0.0
	s.hit, s.land = 0.0, 0.0
	clear_out()
end

Cinema.reset()

-- Look-behind is on or off within one frame, so the motion stops within that frame too.
function Cinema.hush()
	s.quiet, s.hold = 1.0, 1.0
	clear_out()
end

-- input: on, held (look-behind, reverse or a burnout owns the shot), speed (m/s along the nose),
-- planar (m/s), vz, yaw_rate (radians/s, left is positive), look (radians), look_pitch
-- (degrees), looking, drift (0..1), strength.
function Cinema.update(dt: number, input)
	local o = Cinema.out
	if input.on ~= true and s.level < 0.002 then
		if not s.fresh then
			Cinema.reset()
		end
		return o
	end
	if s.fresh then
		s.fresh = false
		s.speed, s.slow, s.mid = input.speed, input.speed, input.speed
		s.fall, s.fall_slow = input.vz, input.vz
	end
	s.level = approach(s.level, if input.on then 1 else 0, 3.0, dt)
	s.t += dt

	s.speed = approach(s.speed, input.speed, 6.0, dt)
	s.slow = approach(s.slow, s.speed, LAG_RATE, dt)
	s.mid = approach(s.mid, s.speed, HIT_LAG, dt)
	local lag = s.speed - s.slow
	local push = math.tanh(lag / LAG_FULL)
	local want = if push > 0 then push * DOLLY_BACK else push * DOLLY_IN
	-- Small steps keep the spring steady through a long frame.
	local left = math.min(dt, 0.1)
	while left > 1e-5 do
		local h = math.min(left, 1 / 120)
		s.dolly_v += (SPRING * SPRING * (want - s.dolly) - 2 * DAMPING * SPRING * s.dolly_v) * h
		s.dolly += s.dolly_v * h
		left -= h
	end
	s.speed_k = approach(s.speed_k, smoothstep((input.planar - SPEED_LOW) / (SPEED_HIGH - SPEED_LOW)), SPEED_RATE, dt)

	local moving = smoothstep((input.speed - TURN_LOW) / (TURN_HIGH - TURN_LOW))
	-- A drift already leans the shot toward the travel direction. The corner lead makes room for it.
	s.turn = approach(s.turn, math.tanh(input.yaw_rate / LEAD_FULL) * moving * (1 - 0.7 * input.drift), TURN_RATE, dt)

	local lost = smoothstep((s.mid - s.speed - HIT_LOW) / (HIT_HIGH - HIT_LOW))
	s.hit = math.max(s.hit * math.exp(-HIT_FADE * dt), lost)
	s.fall = approach(s.fall, input.vz, 12.0, dt)
	s.fall_slow = approach(s.fall_slow, s.fall, 3.0, dt)
	local caught = if s.fall_slow < -1.5 then smoothstep((s.fall - s.fall_slow - LAND_LOW) / (LAND_HIGH - LAND_LOW)) else 0
	s.land = math.max(s.land * math.exp(-LAND_FADE * dt), caught)

	-- The player's look comes first. Aim and shake fade while the view is off centre or moving.
	local off = math.max(math.abs(input.look), math.rad(math.abs(input.look_pitch)))
	local busy = smoothstep((off - LOOK_FREE) / (LOOK_FULL - LOOK_FREE))
	if input.looking then
		busy = 1
	end
	s.hold = approach(s.hold, if input.held then 1 else 0, if input.held then HOLD_IN else HOLD_OUT, dt)
	s.quiet = approach(s.quiet, busy, if busy > s.quiet then QUIET_IN else QUIET_OUT, dt)

	local k = s.level * math.clamp(input.strength / STRENGTH_REF, 0, 1.25)
	local body = k * (1 - s.hold)
	local aim = body * (1 - s.quiet)
	local t = s.t * 2 * math.pi
	local hit = s.hit * s.hit
	-- One soft dip and a smaller rebound, not a rattle.
	local thump = s.land * s.land * math.cos((1 - s.land) * 5.0)

	o.dist = body * (s.dolly - SPEED_DOLLY * s.speed_k)
	o.follow = 1 + body * TURN_FOLLOW * math.abs(s.turn)
	o.lift = -aim * LAND_DROP * thump
	o.side = aim * TRACK_OUT * s.turn
	o.yaw = aim * (LEAD_YAW * s.turn
		+ hit * HIT_YAW * math.sin(t * 5.3 + 0.7))
	o.pitch = aim * (-LAND_PITCH * thump
		+ hit * HIT_PITCH * math.sin(t * 6.1))
	o.roll = aim * (-BANK * s.turn
		+ hit * HIT_ROLL * math.sin(t * 4.7 + 1.9))
	return o
end

function Cinema.status(): string
	return string.format("cinema %.0f%%, dolly %.2f m, turn %.0f%%, hit %.0f%%", s.level * 100, s.dolly, s.turn * 100, s.hit * 100)
end

return Cinema
