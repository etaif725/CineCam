--!nonstrict
-- Speed, nitro and drift: how the vehicle is moving, turned into camera offsets.
--
-- Speed widens the lens a little and adds a light rumble. Nitro stacks the full set on top: a
-- FOV punch with an overshoot, a kick that drops the camera back and down, and a strong rumble.
-- A drift lets the camera lean toward where the car is travelling instead of where
-- it points, so the side of the car comes into view.
--
-- Camera.solve_pose calls Dynamics.update once per tick and adds `out` to the pose. The drawn
-- effects (cinecam_fx) read the same state.

local Config = require("cinecam_config")

local Dynamics = {}

local SNAP_DISTANCE = 30.0 -- metres moved in one tick that count as a teleport
local VEL_RATE = 6.0
-- Scripts tick faster than these builds render frames, so several ticks in a row can see the
-- car in the same spot. A sample only counts once the car has moved, over the time since the
-- last move. A car that has not moved for this long is standing still.
local STILL_TIME = 0.25
local SPEED_LOW, SPEED_HIGH = 15.0, 55.0 -- m/s where the speed effects start and peak
local SPEED_K_RATE = 1.5 -- the speed effects follow speed slowly, so the lens never pumps

local BOOST_IN, BOOST_OUT = 10.0, 2.0
local PUNCH_DECAY = 3.0 -- the overshoot after each nitro press fades at this rate
local PUNCH_ATTACK = 18.0 -- and builds this quickly, so the kick never snaps
-- Share of the FOV punch setting held while boosting, and added on top by the launch punch.
-- Their sum is clamped to 1, so nitro never widens the lens past the setting on any preset.
local NOS_HOLD = 0.65
local NOS_PUNCH = 0.55
local KICK_BACK, KICK_DOWN, HOLD_BACK = 1.8, 0.4, 0.6 -- metres
local MAX_FOV_ADD = 40.0

-- Rumble at amplitude 1 (strong nitro). Speed alone reaches SPEED_RUMBLE of it. The waves stay
-- under about 10 Hz: these builds often render at 30 to 40 fps, and anything faster turns
-- into random jumps from frame to frame.
local RUMBLE_PITCH, RUMBLE_YAW, RUMBLE_ROLL = 0.3, 0.2, 0.5 -- degrees
local RUMBLE_SIDE, RUMBLE_LIFT = 0.03, 0.025 -- metres
local SPEED_RUMBLE = 0.2
local DRIFT_SPEED = 8.0 -- m/s below which sliding is not a drift
local DRIFT_MIN, DRIFT_FULL = math.rad(12), math.rad(30) -- slip where the drift cam starts and is full
local DRIFT_K_RATE = 4.0
local DRIFT_SPIN = math.rad(120) -- beyond this the car is spinning or going backwards
local DRIFT_MAX = math.rad(22)
local DRIFT_IN, DRIFT_OUT = 1.3, 1.0
local DRIFT_YAW_RATE = math.rad(16) -- fastest the drift cam may swing, so a noisy slip cannot pop the view
local DRIFT_LOOSEN = 0.18 -- follow smoothing drops by up to this share while drifting
-- A 360 is the car rotating while it slides. 75 deg/s is a full turn in about five seconds,
-- quicker than a hard corner and slow enough that a real drift spin reaches it.
local SPIN_RATE = math.rad(75)
local SPIN_SLIP = math.rad(25)
local SPIN_SPEED = 6.0
local SPIN_IN, SPIN_OUT = 3.2, 1.8
local TRAVEL_RATE = 8.0

local s = {
	last_x = nil :: number?,
	last_y = nil :: number?,
	since_move = 0.0, -- seconds since the car's position last changed
	vx = 0.0,
	vy = 0.0,
	hx = 0.0, -- heading, smoothed exactly like the velocity, so ordinary cornering is not a slip
	hy = 1.0,
	speed = 0.0, -- m/s, planar
	slip = 0.0, -- radians, signed: travel direction minus heading (RAGE yaw)
	drift_k = 0.0, -- 0..1 how much of a drift this is
	drift = 0.0, -- radians the camera leans toward the travel direction (smoothed)
	raw_yaw = nil :: number?,
	yaw_span = 0.0,
	yaw_rate = 0.0,
	corner_rate = 0.0,
	travel = 0.0, -- smoothed travel yaw
	spin = 0.0, -- 0..1 how far the follow target has moved onto the travel direction
	nitro = false,
	boost = 0.0, -- 0..1 nitro envelope
	punch_raw = 0.0,
	punch = 0.0, -- 0..1 overshoot after a press
	speed_k = 0.0,
	t = 0.0,
}

Dynamics.out = {
	fov = 0.0,
	nos_fov = 0.0,
	dist = 0.0,
	lift = 0.0,
	side = 0.0,
	pitch = 0.0,
	yaw = 0.0,
	roll = 0.0,
	drift_yaw = 0.0, -- radians added to the follow target
	smoothing = 1.0, -- multiplier for the follow smoothing
	spin = 0.0, -- 0..1 follow the travel direction through a 360
	travel_yaw = 0.0,
	yaw_rate = 0.0, -- radians/s, positive when the nose is turning left
	corner_rate = 0.0, -- short estimate for camera-car stiffness only
	slip = 0.0,
}

local function approach(current: number, target: number, rate: number, dt: number): number
	return current + (target - current) * (1 - math.exp(-rate * dt))
end

local function smoothstep(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function wrap_pi(a: number): number
	return (a + math.pi) % (2 * math.pi) - math.pi
end

local function clear_out()
	local o = Dynamics.out
	o.nos_fov = 0
	o.fov, o.dist, o.lift, o.side, o.pitch, o.yaw, o.roll = 0, 0, 0, 0, 0, 0, 0
	o.drift_yaw, o.smoothing = 0, 1
	o.spin, o.travel_yaw = 0, 0
	o.yaw_rate, o.corner_rate, o.slip = 0, 0, 0
end

function Dynamics.reset()
	s.last_x, s.last_y = nil, nil
	s.since_move = 0
	s.vx, s.vy, s.speed, s.slip = 0, 0, 0, 0
	s.hx, s.hy = 0, 1
	s.drift_k, s.drift = 0, 0
	s.raw_yaw, s.yaw_rate, s.travel, s.spin = nil, 0, 0, 0
	s.yaw_span, s.corner_rate = 0, 0
	s.nitro = false
	s.boost, s.punch_raw, s.punch, s.speed_k = 0, 0, 0, 0
	clear_out()
end

-- ctx: px, py, fx, fy, boat, nitro. drift_ok: the vehicle is a car, bike or quad.
-- reversing: the camera has flipped to the front.
function Dynamics.update(dt: number, ctx, cfg, drift_ok: boolean, reversing: boolean)
	s.t += dt
	local flen = math.sqrt(ctx.fx * ctx.fx + ctx.fy * ctx.fy)
	local fx, fy = if flen > 1e-4 then ctx.fx / flen else 0, if flen > 1e-4 then ctx.fy / flen else 1
	local raw_yaw = math.atan2(-fx, fy)
	if s.last_x == nil then
		s.raw_yaw = raw_yaw
		s.last_x, s.last_y = ctx.px, ctx.py
		s.since_move = 0
		s.hx, s.hy = fx, fy
	else
		s.since_move += dt
		local dx, dy = ctx.px - s.last_x, ctx.py - (s.last_y :: number)
		local moved = dx * dx + dy * dy
		-- Duplicate poses are not zero-rate samples. Count their elapsed
		-- time once when either translation or rotation resumes.
		s.yaw_span += dt
		local turn = wrap_pi(raw_yaw - s.raw_yaw)
		if moved > SNAP_DISTANCE * SNAP_DISTANCE then
			s.raw_yaw, s.yaw_rate, s.corner_rate, s.yaw_span = raw_yaw, 0, 0, 0
		elseif moved > 1e-8 or math.abs(turn) > 1e-7 or s.since_move > STILL_TIME then
			local span = s.yaw_span
			local measured = turn / math.max(span, 1e-3)
			s.yaw_rate = approach(s.yaw_rate, measured, 10, span)
			-- Recognize tight turns before the boom accumulates a large error.
			-- Keep the slower rate for drift, spin and shot selection.
			s.corner_rate = approach(s.corner_rate, measured, 32, span)
			s.raw_yaw, s.yaw_span = raw_yaw, 0
		end
		if moved > SNAP_DISTANCE * SNAP_DISTANCE then
			s.vx, s.vy = 0, 0
			s.hx, s.hy = fx, fy
			s.last_x, s.last_y = ctx.px, ctx.py
			s.since_move = 0
		elseif moved > 1e-8 then
			local span = s.since_move
			s.vx = approach(s.vx, dx / span, VEL_RATE, span)
			s.vy = approach(s.vy, dy / span, VEL_RATE, span)
			s.hx = approach(s.hx, fx, VEL_RATE, span)
			s.hy = approach(s.hy, fy, VEL_RATE, span)
			s.last_x, s.last_y = ctx.px, ctx.py
			s.since_move = 0
		elseif s.since_move > STILL_TIME then
			s.vx = approach(s.vx, 0, VEL_RATE, dt)
			s.vy = approach(s.vy, 0, VEL_RATE, dt)
		end
	end
	s.speed = math.sqrt(s.vx * s.vx + s.vy * s.vy)

	local o = Dynamics.out
	if ctx.boat then
		-- Boats slide and bob all the time: none of this suits them.
		s.nitro, s.boost, s.punch_raw, s.punch, s.speed_k, s.drift_k = false, 0, 0, 0, 0, 0
		s.drift = approach(s.drift, 0, DRIFT_OUT, dt)
		s.slip = 0
		s.spin = 0
		clear_out()
		o.drift_yaw = s.drift
		return o
	end

	-- Speed and nitro.
	s.speed_k = approach(s.speed_k, smoothstep((s.speed - SPEED_LOW) / (SPEED_HIGH - SPEED_LOW)), SPEED_K_RATE, dt)
	local nitro = cfg.nos_enabled and ctx.nitro == true
	if nitro and not s.nitro then
		s.punch_raw = 1
	end
	s.nitro = nitro
	s.boost = approach(s.boost, if nitro then 1 else 0, if nitro then BOOST_IN else BOOST_OUT, dt)
	s.punch_raw *= math.exp(-PUNCH_DECAY * dt)
	s.punch = approach(s.punch, s.punch_raw, PUNCH_ATTACK, dt)

	local k = cfg.fx_strength
	local boost, punch, speed_k = s.boost, s.punch, s.speed_k
	local nos_fov = cfg.nos_fov * math.min(1, k) * math.clamp(NOS_HOLD * boost + NOS_PUNCH * punch, 0, 1)
	o.nos_fov = nos_fov
	o.fov = math.min(MAX_FOV_ADD, k * cfg.speed_fov * speed_k + nos_fov)
	if cfg.nos_kick then
		o.dist = k * (KICK_BACK * punch + HOLD_BACK * boost)
		o.lift = -k * KICK_DOWN * punch
	else
		o.dist, o.lift = 0, 0
	end

	local amp = 0
	if cfg.nos_rumble then
		amp += boost + 0.6 * punch
	end
	if cfg.speed_rumble then
		amp += SPEED_RUMBLE * speed_k
	end
	amp *= k
	if amp > 1e-4 then
		local t = s.t * 2 * math.pi
		local function wave(a: number, b: number, c: number, pa: number, pb: number, pc: number): number
			return math.sin(t * a + pa) * 0.5 + math.sin(t * b + pb) * 0.3 + math.sin(t * c + pc) * 0.2
		end
		o.pitch = amp * RUMBLE_PITCH * wave(5.3, 7.9, 9.7, 0.0, 1.9, 4.2)
		o.yaw = amp * RUMBLE_YAW * wave(4.7, 6.9, 8.3, 2.4, 0.6, 3.3)
		o.roll = amp * RUMBLE_ROLL * wave(5.1, 7.3, 9.1, 1.2, 3.8, 0.4)
		o.side = amp * RUMBLE_SIDE * wave(4.9, 6.3, 8.9, 4.6, 2.2, 1.0)
		o.lift += amp * RUMBLE_LIFT * wave(5.7, 7.7, 9.3, 0.8, 4.9, 2.7)
	else
		o.pitch, o.yaw, o.roll, o.side = 0, 0, 0, 0
	end

	-- Drift: the angle between where the car points and where it travels. Both are smoothed the
	-- same way, so a car that simply turns (its velocity lagging its nose by the same amount)
	-- shows no slip.
	local slip = 0
	if s.speed > 1 then
		local heading = math.atan2(-s.hx, s.hy)
		local travel = math.atan2(-s.vx, s.vy)
		slip = wrap_pi(travel - heading)
	end
	s.slip = slip
	local raw_k = 0
	if cfg.drift_enabled and drift_ok and not reversing and math.abs(slip) < DRIFT_SPIN then
		raw_k = smoothstep((math.abs(slip) - DRIFT_MIN) / (DRIFT_FULL - DRIFT_MIN)) * smoothstep((s.speed - DRIFT_SPEED) / 4)
	end
	s.drift_k = approach(s.drift_k, raw_k, DRIFT_K_RATE, dt)
	local drift_k = s.drift_k
	local target = math.clamp(slip * cfg.drift_freedom * drift_k, -DRIFT_MAX, DRIFT_MAX)
	local prev_drift = s.drift
	s.drift = approach(s.drift, target, if math.abs(target) > math.abs(s.drift) then DRIFT_IN else DRIFT_OUT, dt)
	local drift_step = DRIFT_YAW_RATE * dt
	s.drift = math.clamp(s.drift, prev_drift - drift_step, prev_drift + drift_step)
	o.drift_yaw = s.drift
	o.smoothing = 1 - DRIFT_LOOSEN * drift_k * cfg.drift_freedom

	local travel = if s.speed > 1 then math.atan2(-s.vx, s.vy) else raw_yaw
	if s.speed > 1 then
		s.travel = wrap_pi(s.travel + wrap_pi(travel - s.travel) * (1 - math.exp(-TRAVEL_RATE * dt)))
	else
		s.travel = travel
	end
	local spinning = drift_ok and not reversing and s.speed > SPIN_SPEED and math.abs(s.yaw_rate) > SPIN_RATE
	local spin_want = 0.0
	-- Slip has to be there to enter. Once the shot is up, a moment where the nose points along
	-- the road must not drop it.
	-- A car knocked straight backward is not in a 360. Following its travel would face the hood.
	if spinning and ((math.abs(slip) > SPIN_SLIP and math.abs(slip) < DRIFT_SPIN) or s.spin > 0.35) then
		spin_want = 1.0
	end
	s.spin = approach(s.spin, spin_want, if spin_want > s.spin then SPIN_IN else SPIN_OUT, dt)
	o.spin = s.spin
	o.travel_yaw = s.travel
	o.yaw_rate = s.yaw_rate
	o.corner_rate = s.corner_rate
	o.slip = s.slip
	if s.spin > 0.001 then
		o.smoothing *= 1 - 0.35 * s.spin
	end
	return o
end

-- Read by the drawn effects and the Debug page.
function Dynamics.state()
	return s
end

function Dynamics.status(): string
	local speed = if Config.values.units == "metric"
		then string.format("%.0f km/h", s.speed * 3.6)
		else string.format("%.0f mph", s.speed * 2.23694)
	return string.format(
		"%s, slip %.0f deg, drift %.0f%%, nitro %s, boost %.0f%%",
		speed,
		math.deg(s.slip),
		s.drift_k * 100,
		if s.nitro then "on" else "off",
		s.boost * 100
	)
end

return Dynamics
