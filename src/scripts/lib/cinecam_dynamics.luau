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
local Features = require("cinecam_features")
local Presets = require("cinecam_presets")
local Vehicles = require("cinecam_vehicles")
local Vanilla = require("cinecam_vanilla")
local Catch = require("cinecam_catch")

local Dynamics = {}

local SNAP_DISTANCE = 30.0 -- metres moved in one tick that count as a teleport
local VEL_RATE = 6.0
-- Scripts tick faster than these builds render frames, so several ticks in a row can see the
-- car in the same spot. A sample only counts once the car has moved, over the time since the
-- last move. A car that has not moved for this long is standing still.
local STILL_TIME = 0.25
local SPEED_LOW, SPEED_HIGH = 15.0, 55.0 -- m/s where the speed effects start and peak
local SPEED_K_RATE = 1.5 -- the speed effects follow speed slowly, so the lens never pumps
local BRAKE_ON, BRAKE_OFF = 4.5, 2.0 -- m/s² of road speed lost
local BRAKE_HOLD = 0.12 -- seconds of fresh evidence before changing the lens
local BRAKE_SHARE = 0.45 -- fraction of the speed widening to ease away

local BOOST_IN, BOOST_OUT = 10.0, 2.0
local PUNCH_DECAY = 3.0 -- the overshoot after each nitro press fades at this rate
local PUNCH_ATTACK = 18.0 -- and builds this quickly, so the kick never snaps
-- Share of the FOV punch setting held while boosting, and added on top by the launch punch.
-- Their sum is clamped to 1, so nitro never widens the lens past the setting on any preset.
local NOS_HOLD = 0.65
local NOS_PUNCH = 0.55
local KICK_DOWN = 0.4 -- metres
local MAX_FOV_ADD = 40.0

-- Rumble at amplitude 1 (strong nitro). Speed alone reaches SPEED_RUMBLE of it. The waves stay
-- under about 10 Hz: these builds often render at 30 to 40 fps, and anything faster turns
-- into random jumps from frame to frame.
local RUMBLE_PITCH, RUMBLE_YAW, RUMBLE_ROLL = 0.3, 0.2, 0.5 -- degrees
local RUMBLE_SIDE, RUMBLE_LIFT = 0.03, 0.025 -- metres
local SPEED_RUMBLE = 0.2
local RETURN_RUMBLE_RATE = 14.0 -- quick rise against the fading NOS envelope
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
	slide = 0.0, -- physical slip signal, independent of the drift camera switch
	drift_k = 0.0, -- 0..1 how much of a drift this is
	drift = 0.0, -- radians the camera leans toward the travel direction (smoothed)
	raw_yaw = nil :: number?,
	yaw_span = 0.0,
	yaw_rate = 0.0,
	corner_rate = 0.0,
	steer = 0.0,
	anticipation = 0.0,
	brake_time = 0.0,
	brake_k = 0.0,
	travel = 0.0, -- smoothed travel yaw
	spin = 0.0, -- 0..1 how far the follow target has moved onto the travel direction
	nitro = false,
	nos_strength = 0.0,
	catching = false,
	boost = 0.0, -- 0..1 nitro envelope
	return_rumble = 0.0,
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
	anticipation = 0.0, -- signed corner cue, positive left, already scaled by corner_strength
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
	o.anticipation = 0
end

function Dynamics.reset()
	s.solved_at = nil
	s.last_x, s.last_y = nil, nil
	s.since_move = 0
	s.vx, s.vy, s.speed, s.slip = 0, 0, 0, 0
	s.hx, s.hy = 0, 1
	s.slide, s.drift_k, s.drift = 0, 0, 0
	s.raw_yaw, s.yaw_rate, s.travel, s.spin = nil, 0, 0, 0
	s.yaw_span, s.corner_rate = 0, 0
	s.steer, s.anticipation, s.brake_time, s.brake_k = 0, 0, 0, 0
	Catch.reset()
	s.nitro, s.catching, s.nos_strength = false, false, 0
	s.return_rumble = 0
	s.boost, s.punch_raw, s.punch, s.speed_k = 0, 0, 0, 0
	clear_out()
end

local function corner_cue(dt, ctx, cfg, reversing, slip)
	local m = ctx.motion
	local strength = math.clamp(cfg.corner_strength or 0.65, 0, 1)
	if strength == 0 or cfg.fx_strength <= 0 or not m or not m.confident or reversing or cfg.cam_framing_only
		or math.abs(slip) >= DRIFT_MIN or (ctx.gas and ctx.brake) then
		s.steer, s.anticipation = 0, 0
		return 0
	end

	-- Filter the signed input before the dead zone so opposing jabs cancel.
	-- Steering is positive right, whereas both angular rates are positive left.
	s.steer = approach(s.steer, -(ctx.steer or 0), 8, dt)
	local steer = math.sign(s.steer) * smoothstep((math.abs(s.steer) - 0.15) / 0.65)
	local rider = ctx.two_wheel or Vehicles.rider_preset(ctx.camera_key or Presets.active_key())
	local travel = m.turn_rate or 0
	local yaw = s.yaw_rate
	-- A nose correction with no change of path deserves little lead. On
	-- two wheels, the path also wins over countersteering and handlebar wobble.
	local agree = if yaw * travel > 0 then math.sign(yaw) * math.min(math.abs(yaw), math.abs(travel)) else 0
	local rate = if rider then 0.85 * travel + 0.15 * agree else 0.45 * travel + 0.45 * agree + 0.1 * yaw
	local bend = math.sign(rate) * smoothstep((math.abs(rate) - math.rad(5)) / math.rad(36))
	local target = bend + (if rider then 0.025 else 0.16) * steer

	-- GPS may reinforce an observed bend. It never chooses the side or
	-- contributes anything while the driver continues straight.
	local preview = ctx.preview
	local turn = preview and preview.fresh and preview.confident and preview.turn
	if turn and turn.angle * bend > 0 and steer * bend >= 0 then
		local eta = if turn.in_progress then 0 else turn.eta
		if eta and eta >= 0 and eta < 2 then
			local near = smoothstep(1 - eta / 2)
			target += 0.3 * bend * near * smoothstep(math.abs(turn.angle) / 60)
		end
	end
	local moving = smoothstep((m.speed - 3) / 8)
	target = math.clamp(target, -1, 1) * moving
	local entering = s.anticipation * target >= 0 and math.abs(target) > math.abs(s.anticipation)
	s.anticipation = approach(s.anticipation, target, if entering then 6 else 4, dt)
	return strength * s.anticipation
end

local function brake_lens(dt, ctx, cfg, reversing)
	if not cfg.brake_fov or not ctx.brake_fov_allowed or cfg.cam_framing_only
		or cfg.fx_strength <= 0 or cfg.speed_fov <= 0 then
		local why = if not cfg.brake_fov then "setting" elseif cfg.cam_framing_only then "framing"
			elseif cfg.fx_strength <= 0 or cfg.speed_fov <= 0 then "no_widening" else "shot"
		Features.set("braking", if cfg.brake_fov then "blocked" else "disabled", why, cfg.brake_fov, true)
		s.brake_time, s.brake_k = 0, 0
		return 1
	end

	local m = ctx.motion
	local intent = (ctx.brake or ctx.autodrive) and not ctx.gas
	if not m or not m.confident or not intent or reversing or m.speed < DRIFT_SPEED
		or m.vx * ctx.fx + m.vy * ctx.fy < 0.8 * m.speed then
		s.brake_time = 0
	elseif m.fresh then
		-- A single sharp loss belongs to crash detection. Neither it nor
		-- repeated coordinates can accumulate a sustained braking interval.
		local loss = -m.accel
		local threshold = if s.brake_time >= BRAKE_HOLD then BRAKE_OFF else BRAKE_ON
		if loss >= threshold and loss <= 22 and m.span <= 0.1 then
			s.brake_time += m.span
		else
			s.brake_time = 0
		end
	end
	local braking = s.brake_time >= BRAKE_HOLD
	Features.set("braking", if braking then "active" else "idle", if braking then "lens" else "ready", true, true)
	s.brake_k = approach(s.brake_k, if braking then 1 else 0, if braking then 7 else 1.4, dt)
	return 1 - BRAKE_SHARE * s.brake_k
end

-- ctx: px, py, fx, fy, boat, nitro. drift_ok: the vehicle is a car, bike or quad.
-- reversing: the camera has flipped to the front.
function Dynamics.update(dt: number, ctx, cfg, drift_ok: boolean, reversing: boolean, forwardSpeed: number?, blockCatch: boolean?)
	s.solved_at = ctx.clock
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
	local rumble = cfg.speed_rumble or (cfg.nos_enabled and cfg.nos_rumble)
	if ctx.boat then
		-- Boats slide and bob all the time: none of this suits them.
		Features.set("braking", "unsupported", "boat", cfg.brake_fov, false)
		Features.set("rumble", "unsupported", "boat", rumble, false)
		Features.set("drift", "unsupported", "boat", cfg.drift_enabled, false)
		Catch.reset()
		s.catching, s.nos_strength = false, 0
		s.return_rumble = 0
		s.nitro, s.boost, s.punch_raw, s.punch, s.speed_k, s.drift_k = false, 0, 0, 0, 0, 0
		s.steer, s.anticipation, s.brake_time, s.brake_k = 0, 0, 0, 0
		s.drift = approach(s.drift, 0, DRIFT_OUT, dt)
		s.slip, s.slide = 0, 0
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
	-- Vanilla presets use zero to keep ordinary driving neutral. Their NOS
	-- switches still control the burst independently of cruise effects.
	local key = ctx.camera_key
	local nos_k = if k == 0 and Vanilla.active(key) then 1 else k
	s.nos_strength = nos_k
	local boost, punch, speed_k = s.boost, s.punch, s.speed_k
	local nos_fov = cfg.nos_fov * math.min(1, nos_k) * math.clamp(NOS_HOLD * boost + NOS_PUNCH * punch, 0, 1)
	o.nos_fov = nos_fov
	local speed_fov = k * cfg.speed_fov * speed_k * brake_lens(dt, ctx, cfg, reversing)
	o.fov = math.min(MAX_FOV_ADD, speed_fov + nos_fov)
	o.dist = Catch.update(dt, forwardSpeed or s.speed, key, nitro, blockCatch or reversing,
		if cfg.nos_enabled and cfg.nos_kick then nos_k else 0)
	s.catching = Catch.active()
	o.lift = if cfg.nos_kick then -nos_k * KICK_DOWN * punch else 0

	local amp = 0
	if cfg.nos_rumble then
		amp += nos_k * (boost + 0.6 * punch)
	end
	if cfg.speed_rumble then
		amp += k * SPEED_RUMBLE * speed_k
	end
	if s.catching and cfg.speed_rumble and cfg.nos_rumble then
		-- Swell the existing waves as the gap closes. Squaring boost softens
		-- short taps and fades the extra rumble well before the camera settles.
		local target = if Catch.returning() then boost * boost else 0
		s.return_rumble = approach(s.return_rumble, target, RETURN_RUMBLE_RATE, dt)
		amp += nos_k * (0.75 + 0.25 * speed_k) * s.return_rumble
	else
		s.return_rumble = 0
	end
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
	if not rumble then
		Features.set("rumble", "disabled", "setting", false, true)
	elseif ctx.rear_button and not ctx.menu then
		Features.set("rumble", "blocked", "look_behind", true, true)
	elseif amp > 1e-4 then
		Features.set("rumble", "active", if cfg.nos_rumble and boost > .01 then "nitro" else "motion", true, true)
	else
		Features.set("rumble", "idle", "ready", true, true)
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
	if drift_ok and not reversing and math.abs(slip) < DRIFT_SPIN then
		raw_k = smoothstep((math.abs(slip) - DRIFT_MIN) / (DRIFT_FULL - DRIFT_MIN)) * smoothstep((s.speed - DRIFT_SPEED) / 4)
	end
	s.slide = raw_k
	s.drift_k = approach(s.drift_k, if cfg.drift_enabled then raw_k else 0, DRIFT_K_RATE, dt)
	if not drift_ok then
		Features.set("drift", "unsupported", "vehicle", cfg.drift_enabled, false)
	elseif not cfg.drift_enabled then
		Features.set("drift", "disabled", "setting", false, true)
	elseif cfg.drift_freedom <= 0 or reversing or ctx.two_wheel then
		Features.set("drift", "blocked", if reversing then "reverse" elseif ctx.two_wheel then "two_wheel" else "freedom", true, true)
	elseif raw_k > 0 then
		Features.set("drift", "active", "slide", true, true)
	else
		Features.set("drift", "idle", "no_slide", true, true)
	end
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
	o.anticipation = corner_cue(dt, ctx, cfg, reversing, slip)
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
	return string.format(
		"%s, slip %.0f deg, drift %.0f%%, nitro %s, boost %.0f%%",
		Config.format_speed(s.speed),
		math.deg(s.slip),
		s.drift_k * 100,
		if s.nitro then "on" else "off",
		s.boost * 100
	)
end

return Dynamics
