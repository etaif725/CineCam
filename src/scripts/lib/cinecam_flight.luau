--!nonstrict
-- Flying drone, Flying drone (dynamic) and chopper chase. These views place a free camera
-- from speed, heading and turns, then look at the car and zoom so the body stays in frame.
--
-- Flying drone trails with delayed speed and smooth lift, even on a straight road.
-- Hard turns, drifts and close traffic keep the lens on the road ahead.
-- Height and pitch follow the sliders. RS look-behind keeps those values and only flips the view.
-- Flying drone (dynamic) eases between Street chase and the road drone on cars, and between
-- Rider close, Rider far and a lower top view on motorcycles.
-- Chopper chase holds a news-heli stand-off. Height stays on the slider, 85 to 115 ft,
-- default 100. Elevation stays put unless that band is crossed. Pitch stays on the slider.

local Flight = {}

Flight.DRONE_KEY = "b:fly_drone"
Flight.DYN_KEY = "b:fly_drone_dyn"
Flight.CHOPPER_KEY = "b:chopper_chase"

local FT_PER_M = 3.28084
local CHOPPER_MIN = 85 / FT_PER_M -- metres: lowest news-heli height
local CHOPPER_MAX = 115 / FT_PER_M -- metres: highest news-heli height
local CHOPPER_DEFAULT = 100 / FT_PER_M -- metres: default news-heli height
local SPEED_LOW, SPEED_HIGH = 12.0, 46.0
-- Signs, signal arms and most underpasses start about 4.5 m over the road. The road drone
-- stays under that band, so street furniture and bridges never meet the lens.
local DRONE_CLIMB = 0.30
local DRONE_ROAD_HEIGHT = 2.5
local DRONE_MIN_HEIGHT = 2.20 -- metres over the car origin, about one metre over a sedan roof
local DRONE_BIKE_MIN = 1.95
local DRONE_BIKE_HEIGHT = 2.25
local DRONE_CEILING = 3.0 -- metres over the car: lift, bob and wander never take the lens above this
local CHOPPER_SIDE = 16.0
local TURN_SIDE = 7.5
local DRONE_TURN_SIDE = 3.0
local CHOPPER_TURN_SIDE = 2.2
local TURN_FULL = math.rad(55)
local BANK = 11.0
local DRONE_BANK = 5.0
local CHOPPER_BANK = 3.2
local WING = 3.4
local HOVER_SIDE = 1.1
local HOVER_ALONG = 1.4
local REF_BACK = 2.3
local REF_TOP = 1.5
local REF_LENGTH = 4.6
local FOLLOW_HEADING = 2.6
local DRONE_HEADING = 1.45
local CHOPPER_HEADING = 1.15
local DRONE_AIM = 3.0
local CHOPPER_AIM = 2.3
local FOLLOW_XY = 2.4
local FOLLOW_Z = 1.35
local CRUISE_RATE = 1.15
local LIFT_RATE = 1.05
-- Flying drone (dynamic) moods. Holding a speed band for a while animates the shot.
local MOOD_FAST = 24.0 -- m/s, about 54 mph
local MOOD_FAST_HOLD = 2.5 -- seconds over that speed before the pursuit shot starts
local MOOD_FAST_RAMP = 3.0 -- seconds it takes to reach the full pursuit shot
local MOOD_CRUISE_LO = 11.0 -- m/s, about 25 mph
local MOOD_CRUISE_HOLD = 4.0
local MOOD_CRUISE_RAMP = 4.0
local MOOD_SLOW = 4.0 -- m/s: a crawl or a stop
local MOOD_SLOW_HOLD = 2.0
local MOOD_SLOW_RAMP = 2.0
local MOOD_RATE = 0.7 -- moods ease in and out, so a speed change never steps the shot
local MOOD_DECAY = 2.0 -- a held timer drains this many times faster than it fills
local PURSUIT_UP = 0.75 -- metres of climb on a long high-speed run
local PURSUIT_BACK = 2.4
local PURSUIT_FOV = 6.0
local GLIDE_UP = 0.2
local GLIDE_BACK = 0.9 -- metres of slow push in and out on a long cruise
local GLIDE_FOV = 2.5
local GLIDE_PERIOD = 14.0 -- seconds for one push in and out
local SHOWCASE_BACK = 0.9 -- metres closer once the car has crawled or stopped for a while
local SHOWCASE_DOWN = 0.15
local SHOWCASE_FOV = 4.0
-- Flying drone (dynamic) live motion, always on.
local DYN_SWAY = 1.2 -- metres of left-right drift
local DYN_SWAY_PERIOD = 11.0 -- seconds for one drift across and back
local DYN_RISE = 0.6 -- metres of up-down drift
local DYN_RISE_PERIOD = 8.5
local DYN_RISE_BACK = 2.2 -- metres pulled back per metre of climb, and in per metre of drop
local DYN_SPEED_FOV = 8.0 -- degrees the lens opens from a crawl to highway speed
local DYN_FOV_FROM = 8.0 -- m/s
local DYN_FOV_TO = 40.0
local DRONE_SLOPE_SHARE = 0.4 -- share of the road slope behind the car a drone follows
local DRONE_SLOPE_MAX = 1.2 -- metres
local RIDER_HELMET = 1.7 -- metres over a two-wheeler's origin a seated rider's head reaches
local DYN_HELMET_UP = 0.12 -- the dynamic drone's low Rider blend still sits just over the helmet
local DRONE_VZ_RATE = 4.0 -- the carried climb speed is smoothed, so bumps do not bounce the drone

local s = {
	key = nil :: string?,
	ready = false,
	x = 0.0,
	y = 0.0,
	z = 0.0,
	along = 0.0,
	side = 0.0,
	height = 0.0,
	phase = "trail",
	lead_t = 0.0,
	speed_k = 0.0,
	lift_k = 0.0,
	cruise = 0.0,
	fhx = 0.0,
	fhy = 1.0,
	fov = 68.0,
	t = 0.0,
	behind = false,
	hold_pitch = nil :: number?,
	hold_fov = nil :: number?,
	hold_height = nil :: number?,
	hold_along = nil :: number?, -- a drone's distance and side, held while RS is down
	hold_side = 0.0,
	hold_roll = 0.0,
	roll = 0.0,
	pitch_bias = 0.0,
	aim_yaw = 0.0,
	aim_pitch = -18.0,
	aim_ax = 0.0,
	aim_ay = 0.0,
	aim_az = 0.0,
	aim_hx = 0.0,
	aim_hy = 1.0,
	aim_speed = 0.0,
	aim_focus = 0.9,
	aim_kind = "drone",
	wander_t = 0.0,
	wander_hold = 0.0,
	wander_deg = 0.0,
	wander_goal = 0.0,
	wander_seed = 17,
	chopper_z = nil :: number?,
	chopper_rest = nil :: number?,
	chopper_settle = false,
	chopper_pitch = -38.0,
	chopper_flip = false, -- true: the news heli is on the left side of the car
	chopper_snap_aim = false, -- the next aim takes the new side at once
	vz = 0.0, -- smoothed climb speed the drone carries
	fast_t = 0.0, -- seconds held in each dynamic speed band
	cruise_t = 0.0,
	slow_t = 0.0,
	pursuit_k = 0.0, -- 0..1 dynamic moods
	glide_k = 0.0,
	showcase_k = 0.0,
	glide_t = 0.0,
}

local wander = {
	wander_t = 0.0,
	wander_hold = 0.0,
	wander_deg = 0.0,
	wander_goal = 0.0,
	wander_seed = 29,
}

local function approach(current: number, target: number, rate: number, dt: number): number
	return current + (target - current) * (1 - math.exp(-rate * dt))
end

local function smoothstep(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

function Flight.active(key: string?): boolean
	return key == Flight.DRONE_KEY or key == Flight.DYN_KEY or key == Flight.CHOPPER_KEY
end

function Flight.kind(key: string?): string?
	if key == Flight.DRONE_KEY or key == Flight.DYN_KEY then
		return "drone"
	end
	if key == Flight.CHOPPER_KEY then
		return "chopper"
	end
	return nil
end

function Flight.dynamic(key: string?): boolean
	return key == Flight.DYN_KEY
end

function Flight.reset()
	s.key = nil
	s.ready = false
	s.phase = "trail"
	s.lead_t = 0.0
	s.speed_k = 0.0
	s.lift_k = 0.0
	s.cruise = 0.0
	s.fhx, s.fhy = 0.0, 1.0
	s.t = 0.0
	s.behind = false
	s.hold_pitch = nil
	s.hold_fov = nil
	s.hold_height = nil
	s.hold_along = nil
	s.roll = 0.0
	s.pitch_bias = 0.0
	s.aim_yaw = 0.0
	s.aim_pitch = -18.0
	s.wander_t = 0.0
	s.wander_hold = 0.0
	s.wander_deg = 0.0
	s.wander_goal = 0.0
	-- Every flight session starts on the same drift, whatever ran before it.
	s.wander_seed = 17
	s.chopper_z = nil
	s.chopper_rest = nil
	s.chopper_settle = false
	s.chopper_pitch = -38.0
	s.chopper_flip = false
	s.chopper_snap_aim = false
	s.vz = 0.0
	s.fast_t, s.cruise_t, s.slow_t = 0.0, 0.0, 0.0
	s.pursuit_k, s.glide_k, s.showcase_k = 0.0, 0.0, 0.0
	s.glide_t = 0.0
end

-- Height slider to a live chopper stand-off. Config converts old 30 ft seeds
-- before the solver sees them. Live height stays inside 85 to 115 ft.
function Flight.chopper_height(slider: number?): number
	local height = if type(slider) == "number" then slider else CHOPPER_DEFAULT
	return math.clamp(height, CHOPPER_MIN, CHOPPER_MAX)
end

function Flight.chopper_z(): number?
	return s.chopper_z
end

function Flight.chopper_flipped(): boolean
	return s.chopper_flip == true
end

-- News cut to the other side of the car. The next solve stays on that side.
function Flight.cut_chopper_side()
	s.chopper_flip = not s.chopper_flip
	s.side = -s.side
end

-- A news cut lands on the other side. The lens looks at the car on that same frame.
function Flight.snap_chopper_aim()
	s.chopper_snap_aim = true
end

-- Mirror a chopper pose through the car, same height and along-track, other side.
function Flight.chopper_mirror(wx: number, wy: number, ax: number, ay: number, hx: number, hy: number): (number, number)
	local hlen = math.sqrt(hx * hx + hy * hy)
	if hlen < 1e-4 then
		hx, hy = 0.0, 1.0
	else
		hx, hy = hx / hlen, hy / hlen
	end
	local rx, ry = hy, -hx
	local side = (wx - ax) * rx + (wy - ay) * ry
	return wx - 2 * side * rx, wy - 2 * side * ry
end

local function next_rand(state): number
	state.wander_seed = (state.wander_seed * 1103515245 + 12345) % 2147483648
	return state.wander_seed / 2147483648
end

local function step_wander(state, dt: number): number
	state.wander_t += dt
	if state.wander_hold <= 0 or state.wander_t >= state.wander_hold then
		state.wander_t = 0.0
		state.wander_hold = 2.2 + next_rand(state) * 1.6
		local mag = 1.0 + next_rand(state) * 3.0
		state.wander_goal = if next_rand(state) < 0.5 then -mag else mag
	end
	state.wander_deg = approach(state.wander_deg, state.wander_goal, 0.85, dt)
	return state.wander_deg
end

-- Flight.reset runs every tick that view is not a flight preset.
function Flight.reset_wander()
	wander.wander_t = 0.0
	wander.wander_hold = 0.0
	wander.wander_deg = 0.0
	wander.wander_goal = 0.0
	wander.wander_seed = 29
end

-- Camera up or down by 1 to 4 degrees, converted to metres at this stand-off.
function Flight.elevation_offset(dt: number, dist: number): number
	local deg = step_wander(wander, dt)
	return math.max(dist, 4.0) * math.tan(math.rad(deg))
end

local function body_scale(fit): (number, number)
	local back = if type(fit) == "table" and type(fit.back) == "number" and fit.back > 0.2 then fit.back else REF_BACK
	local top = if type(fit) == "table" and type(fit.top) == "number" and fit.top > 0.2 then fit.top else REF_TOP
	local length = if type(fit) == "table" and type(fit.length) == "number" and fit.length > 0.4 then fit.length else REF_LENGTH
	local dist_scale = math.clamp(math.max(back / REF_BACK, length / REF_LENGTH), 0.45, 10)
	local height_scale = math.clamp(top / REF_TOP, 0.45, 8)
	return dist_scale, height_scale
end

local function axes(hx: number, hy: number): (number, number, number, number)
	local hlen = math.sqrt(hx * hx + hy * hy)
	if hlen < 1e-4 then
		hx, hy = 0.0, 1.0
	else
		hx, hy = hx / hlen, hy / hlen
	end
	return hx, hy, hy, -hx
end

local function look_at(cx: number, cy: number, cz: number, fx: number, fy: number, fz: number): (number, number)
	local dx, dy, dz = fx - cx, fy - cy, fz - cz
	local horiz = math.sqrt(dx * dx + dy * dy)
	local yaw = math.deg(math.atan2(-dx, dy))
	local pitch = math.deg(math.atan2(dz, math.max(horiz, 1e-3)))
	return yaw, pitch
end

local function wrap_deg(a: number): number
	return (a + 180) % 360 - 180
end

local function lerp_deg(a: number, b: number, t: number): number
	return a + wrap_deg(b - a) * t
end

-- Road driving needs the lane ahead, not a top-down stare at the roof.
-- RS look-behind aims at the car. Every other shot looks down the lane ahead.
local function road_aim(cx: number, cy: number, cz: number, ax: number, ay: number, az: number, hx: number, hy: number, speed: number, focus: number, kind: string, behind: boolean): (number, number)
	hx, hy = axes(hx, hy)
	local cam_along = (cx - ax) * hx + (cy - ay) * hy
	local aim_x, aim_y, aim_z = ax, ay, az + focus
	local horiz = math.sqrt((cx - ax) ^ 2 + (cy - ay) ^ 2)
	local close_high = horiz < math.max(7.0, (cz - az) * 0.42)
	if behind then
		-- RS look-behind keeps the car in the shot.
		aim_x = ax
		aim_y = ay
		aim_z = az + focus
	elseif kind == "chopper" then
		-- A news heli still looks along the road, but the car has to stay in frame
		-- from 100 ft up. Aim between the car and a short stretch of lane ahead.
		local ahead = 6.0 + math.clamp(speed, 0, 42) * 0.10
		local road_x = ax + hx * ahead
		local road_y = ay + hy * ahead
		aim_x = ax * 0.84 + road_x * 0.16
		aim_y = ay * 0.84 + road_y * 0.16
		aim_z = az + focus
	else
		-- Road driving looks down the lane ahead, including hard turns, drifts
		-- and a close pull-in. The car sits in the lower frame.
		local ahead = 16.0 + math.clamp(speed, 0, 42) * 0.42
		if cam_along > -2.0 or horiz < 6.0 then
			ahead += 6.0
		end
		aim_x = ax + hx * ahead
		aim_y = ay + hy * ahead
		aim_z = az + 0.55
	end
	local yaw, pitch = look_at(cx, cy, cz, aim_x, aim_y, aim_z)
	if kind == "chopper" then
		pitch = math.clamp(pitch, if close_high or horiz < 12.0 then -68.0 else -62.0, -10.0)
	elseif horiz < 6.0 then
		-- A wall can pull the drone in close. Look down enough to keep the car,
		-- still short of a top-down stare.
		pitch = math.clamp(pitch, -52.0, -7.0)
	else
		pitch = math.clamp(pitch, -20.0, -7.0)
	end
	if kind == "drone" and not behind then
		-- A low body can sit on the bottom edge when the lens looks down the lane.
		local _, car_pitch = look_at(cx, cy, cz, ax, ay, az + focus)
		local keep = if horiz < 7.0 then math.max(car_pitch + 8.0, -50.0) else math.max(car_pitch + 12.0, -22.0)
		pitch = math.min(pitch, keep)
	end
	return yaw, pitch
end

function Flight.aim_lens(cx: number, cy: number, cz: number): (number, number)
	local yaw, pitch = road_aim(cx, cy, cz, s.aim_ax, s.aim_ay, s.aim_az, s.aim_hx, s.aim_hy, s.aim_speed, s.aim_focus, s.aim_kind, s.behind)
	if s.behind and s.hold_pitch ~= nil then
		-- RS only flips the view. Collision may move the lens, but pitch stays put.
		pitch = s.hold_pitch
		s.aim_yaw = yaw
		s.aim_pitch = pitch
		return yaw, pitch
	end
	-- Chopper chase keeps the Pitch slider. Look-at still yaws, but elevation stays put.
	if s.aim_kind == "chopper" then
		pitch = s.chopper_pitch
		if s.chopper_snap_aim then
			s.aim_yaw = yaw
			s.chopper_snap_aim = false
		else
			s.aim_yaw = lerp_deg(s.aim_yaw, yaw, 0.16)
		end
		s.aim_pitch = pitch
		return s.aim_yaw, s.aim_pitch
	end
	local horiz = math.sqrt((cx - s.aim_ax) ^ 2 + (cy - s.aim_ay) ^ 2)
	local floor = if s.aim_kind == "drone" and horiz < 7.0 then -54.0 else -45.0
	pitch = math.clamp(pitch + s.pitch_bias, floor, 18.0)
	-- Flight views pan slowly. A hard yaw snap through a turn is what makes the shot swim.
	local yaw_k = if s.aim_kind == "drone" then 0.22 else 0.35
	s.aim_yaw = lerp_deg(s.aim_yaw, yaw, yaw_k)
	local pitch_rate = if s.aim_kind == "drone" then 4.2 else 6.0
	s.aim_pitch = approach(s.aim_pitch, pitch, pitch_rate, 1 / 60)
	return s.aim_yaw, s.aim_pitch
end

local function fov_limits(fov_min: number?, fov_max: number?): (number, number)
	local lo = if type(fov_min) == "number" then fov_min else 48.0
	local hi = if type(fov_max) == "number" then fov_max else 82.0
	if lo > hi then
		lo, hi = hi, lo
	end
	return math.clamp(lo, 40.0, 90.0), math.clamp(hi, 40.0, 90.0)
end

-- Auto-zoom for the drone shots. A straight opens with speed. A curve tightens on the car.
-- A hard turn or drift opens again so the car and the bend stay in frame.
function Flight.drone_fov(base: number, range: number, speed: number, yaw_rate: number, drift_k: number, auto: boolean?, fov_min: number?, fov_max: number?): number
	local lo, hi = fov_limits(fov_min, fov_max)
	local fov = math.clamp(base, lo, hi)
	if auto == false then
		return fov
	end
	local speed_k = smoothstep((speed - 8.0) / 32.0)
	local turn = math.abs(yaw_rate)
	local curve_k = smoothstep((turn - math.rad(8)) / math.rad(18))
	local hard_k = smoothstep((turn - math.rad(28)) / math.rad(30))
	local slide_k = math.clamp(drift_k, 0.0, 1.0)
	fov += speed_k * (1.0 - curve_k) * 6.0
	fov -= curve_k * (1.0 - hard_k) * 3.5
	fov += math.max(hard_k, slide_k) * 7.0
	fov -= math.clamp((range - 18.0) * 0.22, 0.0, 8.0)
	fov += math.clamp((12.0 - range) * 0.30, 0.0, 5.0)
	return math.clamp(fov, lo, hi)
end

local function zoom_fov(base: number, range: number, speed_k: number, turn_k: number): number
	local fov = base
	-- Farther out, tighten the lens so the car stays readable. Close in, open it.
	fov -= math.clamp((range - 18.0) * 0.32, 0.0, 14.0)
	fov += math.clamp((12.0 - range) * 0.45, 0.0, 8.0)
	fov += speed_k * 3.5
	fov -= turn_k * 3.0
	return math.clamp(fov, 40.0, 90.0)
end

local function rider_body(fit, body: string?): boolean
	if body == "motorcycle" or body == "offroad_motorcycle" then
		return true
	end
	local length = if type(fit) == "table" and type(fit.length) == "number" then fit.length else REF_LENGTH
	return length < 3.4
end

local function drone_floor(fit, body: string?): number
	return if rider_body(fit, body) then DRONE_BIKE_MIN else DRONE_MIN_HEIGHT
end

-- Dynamic flying drone eases between named anchors. Cars mix Street chase with the
-- corrected Flying drone. Motorcycles mix Rider close, Rider far and a lower top view.
local function dynamic_pose(speed: number, yaw_rate: number, fit, body: string?): (number, number, number, number, number)
	local bike = rider_body(fit, body)
	local slow_k = 1.0 - smoothstep((speed - 4.0) / 10.0)
	local fast_k = smoothstep((speed - 22.0) / 18.0)
	local cruise_k = math.clamp(1.0 - slow_k - fast_k, 0.0, 1.0)
	local dist, height, pitch, fov
	if bike then
		dist = 3.05 * slow_k + 5.0 * cruise_k + 5.8 * fast_k
		height = 1.52 * slow_k + 1.95 * cruise_k + DRONE_BIKE_HEIGHT * fast_k
		pitch = -5.0 * slow_k + -7.0 * cruise_k + -9.0 * fast_k
		fov = 60.0 * slow_k + 60.0 * cruise_k + 62.0 * fast_k
	else
		dist = 4.0 * slow_k + 6.8 * cruise_k + 7.8 * fast_k
		height = 1.83 * slow_k + DRONE_ROAD_HEIGHT * cruise_k + 2.8 * fast_k
		pitch = -13.0 * slow_k + -10.0 * cruise_k + -10.0 * fast_k
		fov = 80.0 * slow_k + 64.0 * cruise_k + 66.0 * fast_k
	end
	local turn_k = math.clamp(math.abs(yaw_rate) / TURN_FULL, 0.0, 1.0)
	dist = math.max(2.8, dist - turn_k * 0.8)
	height += turn_k * 0.18
	return dist, height, pitch, fov, turn_k
end

local function hold_band(t: number, inside: boolean, dt: number): number
	if inside then
		return t + dt
	end
	return math.max(0.0, t - dt * MOOD_DECAY)
end

-- Time in each speed band drives a mood. A long high-speed run climbs, pulls back and
-- opens the lens. A long cruise pushes in and out slowly. A long crawl or stop comes in
-- closer with a wider lens. Returns extra distance, height and FOV.
local function dynamic_mood(dt: number, speed: number, bike: boolean): (number, number, number)
	s.fast_t = hold_band(s.fast_t, speed >= MOOD_FAST, dt)
	s.cruise_t = hold_band(s.cruise_t, speed >= MOOD_CRUISE_LO and speed < MOOD_FAST, dt)
	s.slow_t = hold_band(s.slow_t, speed < MOOD_SLOW, dt)
	local pursuit = smoothstep((s.fast_t - MOOD_FAST_HOLD) / MOOD_FAST_RAMP)
	local glide = smoothstep((s.cruise_t - MOOD_CRUISE_HOLD) / MOOD_CRUISE_RAMP)
	local showcase = smoothstep((s.slow_t - MOOD_SLOW_HOLD) / MOOD_SLOW_RAMP)
	s.pursuit_k = approach(s.pursuit_k, pursuit, MOOD_RATE, dt)
	s.glide_k = approach(s.glide_k, glide, MOOD_RATE, dt)
	s.showcase_k = approach(s.showcase_k, showcase, MOOD_RATE, dt)
	s.glide_t += dt * s.glide_k
	local wave = math.sin(s.glide_t * 2 * math.pi / GLIDE_PERIOD)
	local wave_fov = math.sin(s.glide_t * 2 * math.pi / GLIDE_PERIOD + 1.3)
	local scale = if bike then 0.65 else 1.0
	local extra_back = (PURSUIT_BACK * s.pursuit_k + GLIDE_BACK * wave * s.glide_k - SHOWCASE_BACK * s.showcase_k) * scale
	local extra_up = (PURSUIT_UP * s.pursuit_k + GLIDE_UP * s.glide_k - SHOWCASE_DOWN * s.showcase_k) * scale
	local extra_fov = PURSUIT_FOV * s.pursuit_k + GLIDE_FOV * wave_fov * s.glide_k + SHOWCASE_FOV * s.showcase_k
	return extra_back, extra_up, extra_fov
end

function Flight.dynamic_mood(): (number, number, number)
	return s.pursuit_k, s.glide_k, s.showcase_k
end

local function drone_targets(dt: number, speed: number, back: number, rest_h: number, turn_side: number, min_h: number): (number, number, number)
	-- Cruise lags the car, so a speed change first opens or closes the gap, then settles.
	local lag = math.clamp((speed - s.cruise) * 0.20, -3.2, 4.5)
	local along = -(back + 1.2) - lag
	-- A road drone sits above the car, not over it. Speed lifts the shot a
	-- little. The stand-off stays long enough that the lens still looks down the lane.
	-- Height follows the slider, then the same lift and wander ride on top.
	local height = rest_h + s.lift_k * DRONE_CLIMB
	height += math.sin(s.t * 0.58) * (0.06 + 0.05 * s.lift_k)
	height += math.sin(s.t * 1.07 + 0.8) * 0.03
	-- A faint random elevation drift, eased so the lens does not hop.
	height += math.max(math.abs(along), 4.0) * math.tan(math.rad(step_wander(s, dt) * 0.25))
	height = math.max(height, min_h)
	-- The road drone never climbs into the sign and bridge band. A taller slider
	-- height still holds, it just does not grow on top.
	height = math.min(height, math.max(rest_h + 0.35, DRONE_CEILING))
	-- Hard turns, drifts and slides stay behind the car so the road ahead stays in view.
	s.phase = "trail"
	local side = turn_side
	-- A light wing sway. A wide one swings the lens into roadside poles.
	side += math.sin(s.t * 0.73) * (0.06 + 0.12 * s.lift_k)
	return along, side, height
end

local function chopper_targets(dt: number, back: number, rest_h: number, turn_side: number): (number, number, number)
	s.phase = "hover"
	-- Height stays on the slider. Speed and hover never lift or drop the heli.
	local height = rest_h
	local along = -back * 1.15 - s.speed_k * 8.0
	-- A slow news-heli drift. The chopper stays behind the car so a turn still shows the road ahead.
	along += math.sin(s.t * 0.37) * HOVER_ALONG * (0.45 + 0.55 * s.speed_k)
	along = math.min(along, -math.max(back * 0.9, 10.0))
	local side = CHOPPER_SIDE + s.speed_k * 6.0 + turn_side
	side += math.sin(s.t * 0.29 + 1.1) * HOVER_SIDE
	s.along = approach(s.along, along, 1.6, dt)
	return s.along, side, height
end

-- Places the flight camera and aims it at the car focus.
-- input: key, ax, ay, az, hx, hy, vx, vy, speed, yaw_rate, drift_k, slip, dist, height, pitch, fov,
--         smoothing, behind, focus_z, fit, snapped
function Flight.solve(dt: number, input)
	local key = input.key
	local kind = Flight.kind(key)
	if kind == nil then
		Flight.reset()
		return nil
	end
	if s.key ~= key then
		Flight.reset()
		s.key = key
	end
	s.t += dt
	-- Distance is already scaled by Vehicles.adapt_look. Scale it once.
	local back = math.max(input.dist or 8.8, 5.0)
	local top = if input.fit and type(input.fit.top) == "number" then input.fit.top else REF_TOP
	local body = if type(input.body) == "string" then input.body else nil
	-- Each preset carries its own Height. A drone floor never lifts the shot over it,
	-- but a drone always stays over a rider's helmet.
	local want_h = input.height or DRONE_ROAD_HEIGHT
	local clear_top = if rider_body(input.fit, body) then math.max(top, RIDER_HELMET) else top
	local min_h = math.min(drone_floor(input.fit, body), math.max(want_h, clear_top + 0.3))
	local rest_h = if kind == "drone"
		then math.max(want_h, min_h, clear_top + 0.3)
		else Flight.chopper_height(input.height)
	local speed = math.max(0.0, input.speed or 0.0)
	local yaw_rate = input.yaw_rate or 0.0
	local dyn_pitch = input.pitch
	local dyn_fov = input.fov
	if Flight.dynamic(key) then
		local dyn_dist, dyn_h, dyn_p, dyn_f = dynamic_pose(speed, yaw_rate, input.fit, body)
		local mood_back, mood_up, mood_fov = dynamic_mood(dt, speed, rider_body(input.fit, body))
		back = math.max(dyn_dist + mood_back, 2.8)
		local height_delta = (input.height or DRONE_ROAD_HEIGHT) - DRONE_ROAD_HEIGHT
		rest_h = math.max(dyn_h + height_delta + mood_up, top + 0.35, if clear_top > top then clear_top + DYN_HELMET_UP else 0.0)
		min_h = math.min(min_h, rest_h)
		dyn_pitch = dyn_p
		-- The lens opens as speed climbs.
		dyn_fov = dyn_f + mood_fov + smoothstep((speed - DYN_FOV_FROM) / (DYN_FOV_TO - DYN_FOV_FROM)) * DYN_SPEED_FOV
	end
	local want_k = smoothstep((speed - SPEED_LOW) / (SPEED_HIGH - SPEED_LOW))
	s.speed_k = approach(s.speed_k, want_k, 1.6, dt)
	s.cruise = approach(s.cruise, speed, CRUISE_RATE, dt)
	s.lift_k = approach(s.lift_k, s.speed_k, LIFT_RATE, dt)
	local drift_k = input.drift_k or 0.0
	local turn_k = math.clamp(math.abs(yaw_rate) / TURN_FULL, 0.0, 1.0)
	-- Positive yaw rate is a left turn. Sit on the outside so the car stays in frame.
	-- Flight views keep that swing small, so a corner does not whip the view around.
	local side_span = if kind == "chopper" then CHOPPER_TURN_SIDE elseif kind == "drone" then DRONE_TURN_SIDE else TURN_SIDE
	local turn_side = math.clamp(yaw_rate / TURN_FULL, -1.0, 1.0) * side_span * (0.35 + 0.65 * turn_k)

	local along, side, height
	if kind == "drone" then
		along, side, height = drone_targets(dt, speed, back, rest_h, turn_side, min_h)
		if Flight.dynamic(key) then
			-- Hard turns swivel a little farther out so the road ahead stays in frame.
			side += math.clamp(yaw_rate / TURN_FULL, -1.0, 1.0) * 1.4 * turn_k
			-- A live drone drifts left and right and up and down. Climbing pulls it
			-- back and dropping brings it in, so the shot breathes with its height.
			local move_k = 0.55 + 0.45 * s.speed_k
			side += math.sin(s.t * 2 * math.pi / DYN_SWAY_PERIOD) * DYN_SWAY * move_k
			local rise = math.sin(s.t * 2 * math.pi / DYN_RISE_PERIOD + 0.9) * DYN_RISE * move_k
			height = math.clamp(height + rise, min_h, math.max(rest_h + DYN_RISE + 0.35, DRONE_CEILING + DYN_RISE))
			along -= (height - rest_h) * DYN_RISE_BACK
		end
	else
		along, side, height = chopper_targets(dt, back, rest_h, turn_side)
		if s.chopper_flip then
			side = -side
		end
	end

	local hx, hy = input.hx or 0.0, input.hy or 1.0
	local _, _, rx, ry = axes(hx, hy)
	-- Lag the placement heading. Flight views hold their line through a turn
	-- instead of yawing the whole shot with the car.
	local heading_rate = if kind == "chopper" then CHOPPER_HEADING elseif kind == "drone" then DRONE_HEADING else FOLLOW_HEADING
	s.fhx = approach(s.fhx, hx, heading_rate, dt)
	s.fhy = approach(s.fhy, hy, heading_rate, dt)
	hx, hy, rx, ry = axes(s.fhx, s.fhy)

	local behind = input.behind == true
	-- Keep the rest pose unmirrored. RS only flips the placed shot, so release
	-- can snap straight back behind the car.
	local rest_along, rest_side, rest_height = along, side, height
	local place_along, place_side, place_height = rest_along, rest_side, rest_height
	if behind then
		-- RS look-behind is instant. Mirror the flight target through the car so a
		-- side-biased chopper still flips about 180 degrees. Height stays the live shot.
		-- A drone's target follows the car's speed from frame to frame. Placing the lens
		-- straight on it shook the car, so the distance and side stay as they were on the press.
		if kind == "drone" then
			if s.hold_along == nil then
				s.hold_along = if s.ready then s.along else rest_along
				s.hold_side = if s.ready then s.side else rest_side
				s.hold_roll = s.roll
			end
			rest_along, rest_side = s.hold_along :: number, s.hold_side
		end
		place_along = -rest_along
		place_side = -rest_side
		if math.abs(place_along) < back * 0.55 then
			place_along = if place_along >= 0 then back else -back
		end
		if s.hold_height == nil then
			s.hold_height = if s.ready then s.height else rest_height
		end
		place_height = s.hold_height
	else
		s.hold_height = nil
	end

	-- RS is instant on the press and on the release, same as the chase boom.
	local was_ready = s.ready
	local snap = (not was_ready) or input.snapped == true or behind or s.behind
	s.behind = behind
	local rate = math.clamp(input.smoothing or 3.5, 1.0, 12.0)
	if kind == "chopper" then
		rate *= 0.72
	end

	if snap then
		if s.hold_along ~= nil then
			-- Let go and the drone starts from the shot it had, then eases on from there.
			s.along, s.side = s.hold_along :: number, s.hold_side
			if not behind then
				s.hold_along = nil
			end
		else
			s.along, s.side = rest_along, rest_side
		end
		if not behind then
			s.height = rest_height
		end
		s.ready = true
		s.fhx, s.fhy = input.hx or 0.0, input.hy or 1.0
		hx, hy, rx, ry = axes(s.fhx, s.fhy)
	else
		s.along = approach(s.along, rest_along, rate, dt)
		s.side = approach(s.side, rest_side, rate, dt)
		if kind ~= "chopper" then
			s.height = approach(s.height, rest_height, FOLLOW_Z, dt)
		end
	end
	local out_along = if behind then place_along else s.along
	local out_side = (if behind then place_side else s.side) + (if type(input.side) == "number" then input.side else 0.0)
	local out_height = if behind then place_height else s.height
	local tx = input.ax + hx * out_along + rx * out_side
	local ty = input.ay + hy * out_along + ry * out_side
	local tz = input.az + out_height
	if kind == "drone" and type(input.road_pitch) == "number" then
		-- On a descent the road under a trailing drone sits higher than the car. Follow
		-- part of that slope so the drone does not drop onto the asphalt behind it.
		-- A climb keeps the height over the car.
		local slope_dz = out_along * math.tan(math.clamp(input.road_pitch, -0.35, 0.35)) * DRONE_SLOPE_SHARE
		tz += math.clamp(slope_dz, 0.0, DRONE_SLOPE_MAX)
	end
	if kind == "chopper" then
		-- Hold world elevation. Height over the car may drift from 85 to 115 ft.
		-- The camera only climbs or drops when that band would be crossed, or when
		-- the Height slider itself moves. RS keeps the held elevation.
		local height_snap = (not was_ready) or input.snapped == true
		local slider_moved = s.chopper_rest ~= nil and math.abs(rest_height - (s.chopper_rest :: number)) > 0.02
		if height_snap or s.chopper_z == nil then
			s.chopper_z = input.az + rest_height
			s.chopper_settle = false
		elseif slider_moved and not behind then
			s.chopper_settle = true
		end
		if not (height_snap or s.chopper_z == nil) then
			if s.chopper_settle and not behind then
				-- Keep easing until the Height slider rest is reached. Stopping as soon
				-- as the slider value settles left the heli short of 100 ft.
				local goal = input.az + rest_height
				s.chopper_z = approach(s.chopper_z :: number, goal, rate * 0.85, dt)
				if math.abs((s.chopper_z :: number) - goal) < 0.03 then
					s.chopper_z = goal
					s.chopper_settle = false
				end
			else
				local rel = (s.chopper_z :: number) - input.az
				if rel < CHOPPER_MIN then
					s.chopper_z = input.az + CHOPPER_MIN
				elseif rel > CHOPPER_MAX then
					s.chopper_z = input.az + CHOPPER_MAX
				end
			end
		end
		s.chopper_rest = rest_height
		s.height = (s.chopper_z :: number) - input.az
		tz = s.chopper_z :: number
		out_height = s.height
	end
	if kind == "drone" and not snap then
		-- Carry the last pose with the car, then ease onto the delayed slot.
		s.x += (input.vx or 0.0) * dt
		s.y += (input.vy or 0.0) * dt
		-- Ride the car's climb or descent too. Easing height alone left the drone far
		-- under the car on a long climb and far over it on the way down.
		s.vz = approach(s.vz, input.vz or 0.0, DRONE_VZ_RATE, dt)
		s.z += s.vz * dt
		s.x = approach(s.x, tx, FOLLOW_XY, dt)
		s.y = approach(s.y, ty, FOLLOW_XY, dt)
		s.z = approach(s.z, tz, FOLLOW_Z, dt)
	else
		s.x, s.y, s.z = tx, ty, tz
	end
	-- A close pull-in or a hard turn must not put the drone over the roof or
	-- ahead of the car. Ease it back behind so the road ahead stays in view.
	if kind == "drone" and not behind then
		local hx_n, hy_n = axes(input.hx or 0.0, input.hy or 1.0)
		local along_now = (s.x - input.ax) * hx_n + (s.y - input.ay) * hy_n
		local need = math.max(if Flight.dynamic(key) then 3.4 else 6.2, (s.z - input.az) * 0.55)
		if along_now > -need then
			local want_x = input.ax - hx_n * need
			local want_y = input.ay - hy_n * need
			s.x = approach(s.x, want_x, 3.2, dt)
			s.y = approach(s.y, want_y, 3.2, dt)
		end
	end
	local focus_z = input.focus_z or (input.az + REF_TOP * 0.6)
	local focus_h = focus_z - input.az
	s.aim_ax, s.aim_ay, s.aim_az = input.ax, input.ay, input.az
	s.aim_hx, s.aim_hy = input.hx or 0.0, input.hy or 1.0
	s.aim_speed = speed
	s.aim_focus = focus_h
	s.aim_kind = kind
	local yaw, pitch = road_aim(s.x, s.y, s.z, input.ax, input.ay, input.az, s.aim_hx, s.aim_hy, speed, focus_h, kind, behind)
	local seed_pitch = if kind == "chopper" then -38.0 else -12.0
	local slider_pitch
	if Flight.dynamic(key) and type(dyn_pitch) == "number" then
		local tilt = if type(input.pitch) == "number" then input.pitch - (-12.0) else 0.0
		slider_pitch = math.clamp(dyn_pitch + tilt, -45.0, 18.0)
	elseif type(input.pitch) == "number" then
		slider_pitch = math.clamp(input.pitch, -45.0, 18.0)
	else
		slider_pitch = seed_pitch
	end
	s.pitch_bias = slider_pitch - seed_pitch
	if kind == "chopper" then
		s.chopper_pitch = slider_pitch
		if not behind then
			pitch = slider_pitch
		end
	elseif not behind then
		pitch += s.pitch_bias
	end
	if behind then
		if s.hold_pitch == nil then
			s.hold_pitch = s.aim_pitch
			s.hold_fov = s.fov
		end
		pitch = s.hold_pitch
	else
		s.hold_pitch = nil
		s.hold_fov = nil
	end
	if snap and not behind then
		s.aim_yaw, s.aim_pitch = yaw, pitch
	elseif behind then
		s.aim_yaw, s.aim_pitch = yaw, pitch
	else
		local aim_rate = if kind == "chopper" then CHOPPER_AIM elseif kind == "drone" then DRONE_AIM else 5.5
		s.aim_yaw = lerp_deg(s.aim_yaw, yaw, 1 - math.exp(-aim_rate * dt))
		s.aim_pitch = approach(s.aim_pitch, pitch, if kind == "chopper" then 2.6 elseif kind == "drone" then 3.2 else 4.2, dt)
	end
	yaw, pitch = s.aim_yaw, s.aim_pitch
	if not behind then
		if kind == "chopper" then
			pitch = s.chopper_pitch
		else
			local horiz = math.sqrt((s.x - input.ax) ^ 2 + (s.y - input.ay) ^ 2)
			local floor = if horiz < 7.0 then -54.0 else -45.0
			pitch = math.clamp(pitch, floor, -2.0)
		end
	end
	local dx, dy, dz = input.ax - s.x, input.ay - s.y, focus_z - s.z
	local range = math.sqrt(dx * dx + dy * dy + dz * dz)
	local fov
	if behind and s.hold_fov ~= nil then
		fov = s.hold_fov
	elseif kind == "drone" then
		fov = Flight.drone_fov(dyn_fov or input.fov or 64.0, range, speed, yaw_rate, drift_k, input.autozoom, input.fov_min, input.fov_max)
	else
		fov = zoom_fov(input.fov or 68.0, range, s.speed_k, turn_k)
	end
	s.fov = if behind then fov elseif snap then fov else approach(s.fov, fov, 2.4, dt)
	local bank = if kind == "chopper" then CHOPPER_BANK elseif kind == "drone" then DRONE_BANK else BANK
	local roll = -math.clamp(yaw_rate / TURN_FULL, -1.0, 1.0) * bank * turn_k
	if kind == "drone" then
		roll += math.sin(s.t * 0.81) * WING * (0.25 + 0.75 * s.lift_k)
	elseif kind == "chopper" then
		roll += math.sin(s.t * 0.31) * 0.45
	end
	if behind and s.hold_along ~= nil then
		roll = s.hold_roll
	end
	s.roll = roll
	return {
		x = s.x,
		y = s.y,
		z = s.z,
		yaw = yaw,
		pitch = pitch,
		fov = s.fov,
		roll = roll,
		phase = s.phase,
		along = (s.x - input.ax) * hx + (s.y - input.ay) * hy,
		height = s.z - input.az,
		rest = rest_h, -- the preset's own height over the car, before lift and drift
	}
end

function Flight.status(): string
	if not s.ready then
		return "flight idle"
	end
	if Flight.dynamic(s.key) then
		return string.format("flight %s, %.1f m along, %.1f m up | pursuit %.2f, glide %.2f, showcase %.2f", s.phase, s.along, s.height, s.pursuit_k, s.glide_k, s.showcase_k)
	end
	if s.key == Flight.CHOPPER_KEY then
		return string.format("flight %s, %.1f m along, %.1f m up, %s side", s.phase, s.along, s.height, if s.chopper_flip then "left" else "right")
	end
	return string.format("flight %s, %.1f m along, %.1f m up", s.phase, s.along, s.height)
end

return Flight
