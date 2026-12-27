--!nonstrict
-- Continuous camera car for Cinematic chase.
local Follow = require("cinecam_follow")
local Cinema = {}

Cinema.KEY = "b:cinematic"
local STRENGTH_REF = 1.5
local spring = {}

-- Crashes have their own hold and cooldown in cinecam_crash.
local LAND_LOW, LAND_HIGH = 2.2, 6.0
local LAND_FADE = 3.4
local LAND_PITCH = 1.5 -- degrees
local LAND_DROP = 0.22 -- metres

local LOOK_FREE, LOOK_FULL = math.rad(2), math.rad(14)
local QUIET_IN, QUIET_OUT = 9.0, 1.6
local HOLD_IN, HOLD_OUT = 5.0, 2.0

local s = {}

Cinema.out = { dist = 0, lift = 0, pitch = 0, pan = 0, roll = 0 }

local function approach(current: number, target: number, rate: number, dt: number): number
	return current + (target - current) * (1 - math.exp(-rate * dt))
end

local function smoothstep(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function clear_out()
	local o = Cinema.out
	o.dist, o.lift, o.pitch, o.pan, o.roll = 0, 0, 0, 0, 0
end

function Cinema.reset()
	s.fresh = true
	s.level = 0.0 -- 0..1 how much of this shot is up
	s.quiet = 0.0 -- 0..1 how far the player's look has taken over
	s.hold = 0.0 -- 0..1 how far another shot has taken over
	s.fall, s.fall_slow, s.land = 0, 0, 0
	s.drop, s.turn, s.kick, s.corner = 0, 0, 0, 0
	s.path_rate, s.path_dt, s.lead = 0, 0, 0
	Follow.reset(spring)
	clear_out()
end

Cinema.reset()

-- Look-behind is on or off within one frame, so the motion stops within that frame too.
function Cinema.hush()
	Cinema.reset()
	s.quiet, s.hold = 1.0, 1.0
end

function Cinema.steer(dt, current, target, smoothing, yaw_rate, fresh_sample)
	if spring.target == nil then Follow.reset(spring, current) end
	-- A stick jab can swing the nose quickly while the path hardly turns.
	-- Tighten only when the shot and the vehicle agree about the turn.
	s.path_dt += dt
	if fresh_sample then
		local change = (target - spring.target + math.pi) % (2 * math.pi) - math.pi
		s.path_rate = approach(s.path_rate, change / s.path_dt, 32, s.path_dt)
		s.path_dt = 0
	end
	local corner = math.min(math.abs(yaw_rate), math.sign(yaw_rate) * s.path_rate)
	local tight = smoothstep((math.deg(corner) - 26) / 16)
	local w = 5.3 * math.sqrt(smoothing / 2.5)
	local yaw, rate = Follow.step(spring, target, dt, w + (13 - w) * tight)
	-- Look through a tight bend by turning the entire rig around the car.
	local lead = 3.8 * math.sign(rate) * smoothstep(math.abs(rate) / math.rad(36))
	local next_lead = approach(s.lead, lead, 4.5, dt)
	-- A tightening spring can spend its accumulated lag in a burst. Budget
	-- the pan and lead together, but allow recovery from a large heading change.
	local lag = (target - current + math.pi) % (2 * math.pi) - math.pi
	local limit = math.max(math.rad(46), corner + math.rad(4), math.abs(lag) * 3) * dt
	local step = (yaw - current + math.pi) % (2 * math.pi) - math.pi
	local pan = step + math.rad(next_lead - s.lead)
	if math.abs(pan) > limit then
		step += math.clamp(pan, -limit, limit) - pan
		yaw = current + step
		spring.yaw, spring.rate = yaw, step / dt
	end
	s.lead = next_lead
	return yaw
end

function Cinema.update(dt: number, input)
	local o = Cinema.out
	if s.fresh then
		s.fresh = false
		s.fall, s.fall_slow = input.vz, input.vz
	end
	s.level = approach(s.level, 1, 3, dt)
	-- Track lower to the pavement on a fast run. Keep the focal length and
	-- stand-off fixed through shifts, braking and slides. Only NOS kicks back.
	local low = smoothstep((input.speed - 22) / 20)
	s.drop = approach(s.drop, 0.32 * low, 1.6, dt)
	s.kick = approach(s.kick, math.min(0.32, input.kick * 0.16), 6, dt)
	-- Drift already aims along the slide, so ease off the bank.
	local moving = smoothstep((input.speed - 5) / 9)
	-- Don't bank for a nose twitch or for countersteering out of a slide.
	local agreement = math.sign(input.yaw_rate) * spring.rate
	local corner = smoothstep(agreement / math.rad(25))
	local turn = math.tanh(input.yaw_rate / math.rad(38)) * moving * (1 - 0.7 * input.drift)
	-- Ease into a bend. Shed the bank a little faster on the way out
	-- so a lane change doesn't carry the previous bank across center.
	s.corner = approach(s.corner, turn * corner, 9, dt)
	local unwind = 1 - smoothstep(math.abs(input.yaw_rate) / math.rad(24))
	s.turn = approach(s.turn, s.corner, 3.8 + 2.6 * unwind, dt)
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
	-- One soft dip and a smaller rebound, not a rattle.
	local thump = s.land * s.land * math.cos((1 - s.land) * 5.0)

	local drop = math.min(aim * s.drop, math.max(0, input.room))
	o.dist = (1 - s.hold) * s.kick
	o.lift = -drop - aim * LAND_DROP * thump
	-- The boom and lens share this angle. Separate lateral tracking and
	-- lens yaw shifted the car across the frame on every direction change.
	o.pan = math.min(aim, 1) * s.lead * (1 - input.drift)
	o.roll = -aim * 2.4 * s.turn
	o.pitch = math.deg(math.atan2(drop, input.distance)) - aim * LAND_PITCH * thump
	return o
end

function Cinema.status(): string
	return string.format("cinema %.0f%%, lift %.2f m, lead %.1f deg", s.level * 100, Cinema.out.lift, Cinema.out.pan)
end

return Cinema
