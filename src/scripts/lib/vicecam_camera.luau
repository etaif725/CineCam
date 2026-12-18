--!nonstrict
-- ViceCam driving camera (Coil V15 drone look by default): a scripted camera that floats behind and above the
-- vehicle like a drone, follows a smoothed heading, and swings to the front while reversing.
--
-- Rendering is owned here. Callers say whether the player wants the view (`desired`) and
-- whether combat has suspended it; this module turns that into RENDER_SCRIPT_CAMS calls with
-- the right ease time.

local Dynamics = require("vicecam_dynamics")

local Camera = {}

local CAM_HASH = vise.joaat("DEFAULT_SCRIPTED_CAMERA")
local ROT_ORDER = 2 -- ZYX, angles in radians on 1.0.2.1
local USER_BLEND_MS = 250
local SNAP_DISTANCE = 30.0 -- metres moved in one tick that count as a teleport
local REVERSE_SPEED = 2.2 -- m/s along the car's forward axis
local REVERSE_HOLD = 0.7 -- seconds of backing up before the camera swings to the front
local FORWARD_SPEED = 1.0 -- m/s: once the car is rolling forward again, the reverse shot lets go
local FORWARD_HOLD = 0.12 -- seconds of forward travel before the camera starts coming back
local FLIP_RATE = 1.35 -- the reverse swing, slow enough that a tap of reverse does not whip the view
local FLIP_BACK = 4.8 -- coming home when gas is pressed, finished well under a second
local HEADING_RATE = 9.0 -- heading follows the car, without copying every small twitch
local YAW_CATCHUP = math.rad(1.2) -- extra camera turn allowed past the car's own turn, per frame
local STILL_TIME = 0.25
local HEIGHT_RATE = 8.0 -- vertical follow, slow enough that a hill does not snap the shot
local CLIMB_LEAD = 0.22 -- seconds of climb speed fed forward, so the camera does not sink under the car
local CLIMB_LIFT = 0.7 -- extra height on a climb, as a share of distance, so the view clears the crest
local CLIMB_LIFT_RATE = 2.4 -- how fast that extra height comes in after the first dip
local SUSP_DIP = 0.42 -- metres the camera compresses when the nose first lifts
local SUSP_GAIN = 4.0
local SUSP_RECOVER = 4.0
local SLOPE_RATE = 3.4 -- how fast the camera leans with the road
local SLOPE_MAX = math.rad(28)
local SLOPE_LOOK = 0.9 -- share of the road pitch added to the camera's own pitch
local ORBIT_RATE = 14.0 -- light smoothing of the shown look angle
local LOOK_RATE = 5.0 -- how fast distance, height, pitch and FOV glide to new values
local LOOK_EPSILON = 0.0006 -- radians a tick of hidden-camera movement must exceed to be input
local LOOK_SNAP = math.rad(18) -- a bigger jump is a reset or a glitch, not the player looking
local LOOK_TURN_SLACK = math.rad(1.5) -- extra hidden-camera motion a turn may drag along
local RECENTER_DELAY = 1.0 -- seconds without look input before the camera swings back
local RECENTER_RATE = 2.5
local RECENTER_SPEED = 1.5 -- m/s: like vanilla, only recentre while the car is moving
local GP_RESET_IDLE = 0.25 -- seconds without look input before the hidden camera is reset
local GP_RESET_INTERVAL = 0.5
local GP_RESET_SKIP = 4 -- ticks to ignore after a reset, while the hidden camera settles
local TURN_HOLD = 0.2 -- seconds after the car stops turning before the hidden camera may reset
local FOLLOW_RATE = 1.5
-- Street chase, Low and tight, and Cinematic chase: gas and brake together for half a second
-- drops the camera to a low rear three-quarter shot of the tires and smoke.
local BURNOUT_HOLD = 0.5
local BURNOUT_IN = 2.6
local BURNOUT_OUT = 3.0
local BURNOUT_SPEED = 8.0 -- m/s: a burnout is a standing or crawling spin, not a highway stop
local BURNOUT_BACK = 2.15
local BURNOUT_SIDE = 2.45
local BURNOUT_HEIGHT = 0.36
local BURNOUT_AIM_BACK = 1.05
local BURNOUT_AIM_SIDE = 0.82
local BURNOUT_AIM_UP = 0.22
local BURNOUT_FOV = 56.0

-- Vehicle size: presets are tuned for a car whose origin sits about this far from its back
-- and its roof. Bigger vehicles (boats, buses, trucks) push the camera out by the difference,
-- so it frames them from outside instead of sitting inside the hull.
local CAR_BACK = 2.3
local CAR_TOP = 1.5
local RIDER_HEAD = 1.7 -- metres above a vehicle's origin a seated rider's head reaches
-- Drunk cam: a slow, woozy sway (GTA IV style) built from layered sine waves on roll, pitch,
-- yaw, position and FOV, so it never repeats visibly. Amplitudes are at intensity 1.0.
local DRUNK_BLEND_RATE = 1.2 -- how quickly the sway fades in and out
local DRUNK_ROLL = 7.0 -- degrees
local DRUNK_PITCH = 2.5
local DRUNK_YAW = 3.5
local DRUNK_SIDE = 0.35 -- metres
local DRUNK_LIFT = 0.18
local DRUNK_FOV = 3.0 -- degrees
local MAX_EXTENT = 150.0
local MAX_FOV = 115.0 -- the lens with every speed effect stacked on top
local BLUR_EPSILON = 0.01
-- Collision: a probe from just above the vehicle to the camera pulls the camera in front of
-- walls, hulls and low ceilings (verified SHAPETEST ABI, same as the arrows).
local COLLISION_MARGIN = 0.55
local COLLISION_KEEP = 0.6 -- metres past the back of a car the camera always stays
local COLLISION_LOOKAHEAD = 0.9 -- metres past the camera the probe looks, so a wall is caught early
local COLLISION_OUT_RATE = 2.5
local PROBE_FLAGS = -1
local PROBE_OPTIONS = 7
local NO_ENTITY = string.rep("\0", 16)
local box_min, box_max = buffer.create(16), buffer.create(16)
local hit_buf, end_buf, normal_buf, ent_buf = buffer.create(16), buffer.create(16), buffer.create(16), buffer.create(16)

local s = {
	cam = nil :: number?,
	rendering = false,
	desired = false,
	destroy_at = nil :: number?,
	yaw = nil :: number?,
	z = nil :: number?,
	flip = 0.0,
	orbit = 0.0, -- shown look angle around the car (radians, smoothed toward `look`)
	look = 0.0, -- look angle built from the player's mouse / stick movement only
	car_pitch = 0.0, -- smoothed road pitch, radians, positive when the nose is up
	pitch_prev = 0.0,
	dip = 0.0, -- suspension compression when a climb starts
	climb_lift = 0.0, -- extra height that lets the camera see over a rise
	burn_t = 0.0, -- seconds gas and brake have been held together
	burnout = 0.0, -- 0..1 how far the burnout shot has blended in
	gp_prev = nil :: number?, -- hidden gameplay camera yaw last tick
	car_prev = nil :: number?,
	gp_skip = 0, -- ticks to ignore after resetting the hidden camera
	follow = 0.0, -- 0..1: whether the hidden camera follows the car's turning on this build
	last_input = -math.huge,
	last_gp_reset = -math.huge,
	last_turn = -math.huge, -- last tick the car was turning, so a reset waits until the turn ends
	veh = nil :: string?, -- the vehicle the size below belongs to
	extra_back = 0.0, -- metres the vehicle reaches further back than a car
	extra_up = 0.0, -- metres it reaches higher than a car
	top = CAR_TOP, -- metres from the origin to the roof (or deck, or mast)
	probe = nil :: number?,
	probe_t = 0.0,
	probe_pivot = nil :: { number }?,
	probe_len = 0.0,
	drunk_ok = false, -- the current vehicle is a car, motorbike, quad or bicycle
	drunk = 0.0, -- 0..1 how much of the drunk sway is applied (fades in and out)
	drunk_t = 0.0,
	roll = 0.0, -- degrees
	col_target = 1.0, -- fraction of the way from the pivot to the camera that is clear
	col_frac = 1.0,
	dist = 9.0, -- distance, height, pitch and FOV as currently shown (gliding to the settings)
	height = 5.5,
	pitch_now = -18.0,
	fov_now = 62.0,
	reversing = false,
	rev_t = 0.0,
	fwd_t = 0.0,
	speed = 0.0,
	last_x = nil :: number?,
	last_y = nil :: number?,
	last_z = nil :: number?,
	since_move = 0.0,
	vel_x = 0.0,
	vel_y = 0.0,
	vel_z = 0.0,
	ax = 0.0, -- camera anchor: the car position the camera follows
	ay = 0.0,
	az = 0.0,
	hx = 0.0, -- smoothed heading
	hy = 1.0,
	heading_prev = nil :: number?,
	-- last pose written to the camera (degrees for pitch/yaw)
	x = 0.0,
	y = 0.0,
	cz = 0.0,
	pitch = 0.0,
	view_yaw = 0.0,
	fov = 60.0,
	blur = 0.0, -- motion blur wanted on the camera
	blur_sent = -1.0, -- last value written to it. -1 forces a clear on the first pose
	needs_detach = false, -- a hot-reloaded camera may still be attached to the car
	settled_at = 0.0, -- when the last render ease ends
}

local function call(name: string, sig: string, ...): (boolean, ...any)
	return pcall(vise.native.call, name, sig, ...)
end

local function wrap_pi(a: number): number
	return (a + math.pi) % (2 * math.pi) - math.pi
end

local function approach(current: number, target: number, rate: number, dt: number): number
	return current + (target - current) * (1 - math.exp(-rate * dt))
end

local function cam_exists(): boolean
	if s.cam == nil then
		return false
	end
	local ok, exists = call("CAMERA::DOES_CAM_EXIST", "i32->b", s.cam)
	return ok and exists == true
end

local clock = 0.0

local function render(on: boolean, ease_ms: number)
	local ms = math.max(0, math.floor(ease_ms + 0.5))
	if s.cam ~= nil then
		-- The minimap turns with this camera while it renders, not with the hidden gameplay
		-- camera ("i32,b->", verified at 0x03CD64F0).
		call("CAMERA::SET_CAM_CONTROLS_MINI_MAP_HEADING", "i32,b->", s.cam, on)
	end
	call("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", on, ms > 0, ms, true, false, 0)
	s.rendering = on
	s.settled_at = clock + ms / 1000 + 0.1
end

-- Puts the game's own (hidden) gameplay camera back behind the car and level ("->", verified
-- at 0x03CD6210). While the ViceCam view renders, that camera neither follows nor recentres,
-- so mouse movement would leave it pointing anywhere, including straight down, and the
-- game's drive-by and Dead Eye cameras would start from there.
local function reset_gameplay()
	call("CAMERA::_RESET_GAMEPLAY_CAM_HEADING_AND_PITCH", "->")
	s.last_gp_reset = clock
	s.gp_skip = GP_RESET_SKIP
	s.gp_prev = nil
end

local function destroy_now()
	if s.cam ~= nil then
		if s.rendering then
			render(false, 0)
		end
		if cam_exists() then
			call("CAMERA::DETACH_CAM", "i32->", s.cam)
			call("CAMERA::SET_CAM_ACTIVE", "i32,b->", s.cam, false)
			call("CAMERA::DESTROY_CAM", "i32,b->", s.cam, false)
		end
	end
	s.cam = nil
	s.rendering = false
	s.destroy_at = nil
	s.needs_detach = false
end

local function reset_motion()
	s.yaw = nil
	s.z = nil
	s.flip = 0.0
	s.orbit = 0.0
	s.look = 0.0
	s.car_pitch = 0.0
	s.pitch_prev = 0.0
	s.dip = 0.0
	s.climb_lift = 0.0
	s.burn_t = 0.0
	s.burnout = 0.0
	s.gp_prev = nil
	s.car_prev = nil
	s.gp_skip = 0
	s.last_turn = -math.huge
	s.last_input = -math.huge
	s.probe = nil
	s.col_frac, s.col_target = 1, 1
	s.reversing = false
	s.rev_t = 0.0
	s.fwd_t = 0.0
	s.speed = 0.0
	s.last_x = nil
	s.last_y = nil
	s.last_z = nil
	s.since_move = 0.0
	s.vel_x, s.vel_y, s.vel_z = 0, 0, 0
	s.heading_prev = nil
	s.blur = 0.0
	Dynamics.reset()
end

-- Look around. While the ViceCam view renders, the game still turns its hidden gameplay camera
-- with the mouse / right stick, but it no longer follows or recentres that camera. So only the
-- tick-to-tick yaw of that camera counts (minus the car's own turning, on a build where it
-- does follow), building ViceCam's own look angle. Height stays automatic: hills move it, the
-- mouse and right stick do not. ViceCam recentres like vanilla, and keeps the hidden camera
-- reset behind the car whenever nobody is looking around.
local function update_look(dt: number, cfg, car_yaw: number, focus: boolean, ctx_menu: boolean)
	local car_delta = if s.car_prev ~= nil then wrap_pi(car_yaw - (s.car_prev :: number)) else 0
	s.car_prev = car_yaw
	if math.abs(car_delta) > 0.002 then
		s.last_turn = clock
	end

	if focus and s.rendering then
		-- Focus mode / Dead Eye turns the hidden camera toward targets on its own. That is not
		-- the player looking around, and resetting it would fight the game, so ViceCam holds
		-- its view exactly as it is and picks up again from where the hidden camera ends up.
		s.gp_prev = nil
		s.last_input = clock
		return
	end

	if not s.rendering then
		-- The game's own camera is on screen (combat, toggled off): leave it alone, and come
		-- back centred.
		s.gp_prev = nil
		s.look = 0
		s.orbit = 0
		return
	end

	if cfg.cam_look then
		local ok, _, _, gp_yaw = call("CAMERA::GET_GAMEPLAY_CAM_ROT", "i32->v3", ROT_ORDER)
		if ok and type(gp_yaw) == "number" and gp_yaw - gp_yaw == 0 then
			if math.abs(gp_yaw) > 2 * math.pi + 0.1 then
				gp_yaw = math.rad(gp_yaw) -- degrees on a build that reports them
			end
			if s.gp_skip > 0 then
				s.gp_skip -= 1
			elseif s.gp_prev ~= nil then
				local d = wrap_pi(gp_yaw - (s.gp_prev :: number))
				local turning = math.abs(car_delta)
				local input = d - s.follow * car_delta
				if math.abs(d) > LOOK_SNAP then
					-- The hidden camera jumped. A reset, a handoff, or a unit glitch, not a look.
					input = 0
				elseif turning > 0.002 then
					-- While the car turns, a hidden camera that turns with it is following, and one
					-- that stays still is not. Neither is the player looking around. A turn can also
					-- drag the hidden camera part way, and that drag used to swing the chase cam.
					if math.abs(d - car_delta) < 0.3 * turning then
						s.follow = approach(s.follow, 1, FOLLOW_RATE, dt)
						input = 0
					elseif math.abs(d) < 0.3 * turning then
						s.follow = approach(s.follow, 0, FOLLOW_RATE, dt)
						input = 0
					elseif math.abs(d) < turning + LOOK_TURN_SLACK then
						input = 0
					end
				end
				if ctx_menu then
					-- The sticks are driving the ViceCam menu: that is not looking around.
					input = 0
				end
				if math.abs(input) > LOOK_EPSILON then
					s.look = wrap_pi(s.look + input)
					s.last_input = clock
				end
			end
			s.gp_prev = gp_yaw
		end
	else
		s.look = 0
	end

	if clock - s.last_input > RECENTER_DELAY and math.abs(s.speed) > RECENTER_SPEED then
		s.look = approach(s.look, 0, RECENTER_RATE, dt)
	end
	-- A reset snaps the hidden camera back behind the car. During a turn that snap is large,
	-- and reading it as look input swings the chase cam off the car. Wait until the turn ends.
	if clock - s.last_turn > TURN_HOLD and clock - s.last_input > GP_RESET_IDLE and clock - s.last_gp_reset > GP_RESET_INTERVAL then
		reset_gameplay()
	end
	s.orbit = wrap_pi(s.orbit + wrap_pi(s.look - s.orbit) * (1 - math.exp(-ORBIT_RATE * dt)))
end

-- Reads how far the vehicle reaches back and up from its origin (once per vehicle).
-- "h,buf,buf->" for both natives (verified on 1.0.2.1): two vectors, taken as min and max per
-- axis whichever order they come in.
local function measure_vehicle(veh: string?)
	if veh == s.veh then
		return
	end
	s.veh = veh
	s.extra_back, s.extra_up, s.top = 0, 0, CAR_TOP
	s.drunk_ok = false
	if veh == nil then
		return
	end
	-- Drunk cam is for cars and bikes only ("h->u64" model id, "u64->b" checks; verified).
	local ok_m, model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", veh)
	if ok_m and model ~= nil then
		for _, check in { "VEHICLE::IS_THIS_MODEL_A_CAR", "VEHICLE::IS_THIS_MODEL_A_BIKE", "VEHICLE::IS_THIS_MODEL_A_QUADBIKE", "VEHICLE::IS_THIS_MODEL_A_BICYCLE" } do
			local ok_c, is = call(check, "u64->b", model)
			if ok_c and is == true then
				s.drunk_ok = true
				break
			end
		end
	end
	for _, name in { "ENTITY::_GET_ENTITY_LOCAL_BOUNDING_BOX", "VEHICLE::_GET_VEHICLE_DIMENSIONS" } do
		buffer.fill(box_min, 0, 0)
		buffer.fill(box_max, 0, 0)
		local ok = call(name, "h,buf,buf->", veh, box_min, box_max)
		if ok then
			local lo_y = math.min(buffer.readf32(box_min, 4), buffer.readf32(box_max, 4))
			local hi_z = math.max(buffer.readf32(box_min, 8), buffer.readf32(box_max, 8))
			local back, top = -lo_y, hi_z
			if back - back == 0 and top - top == 0 and back > 0.2 and top > 0.2 and back < MAX_EXTENT and top < MAX_EXTENT then
				s.extra_back = math.max(0, back - CAR_BACK)
				s.extra_up = math.max(0, top - CAR_TOP)
				s.top = top
				return
			end
		end
	end
end

-- Cars and people passing between the vehicle and the camera (overtaking, near misses) are
-- not obstacles: pulling the camera in for every one of them makes it jump about. Entity type
-- ("h->u32", verified on 1.0.2.1): 1 ped, 2 vehicle, 3 object.
local function passing_traffic(): boolean
	local hit = buffer.readstring(ent_buf, 0, 16)
	if not vise.native.handle_valid(hit) then
		return false
	end
	local ok, kind = call("ENTITY::GET_ENTITY_TYPE", "h->u32", hit)
	return ok and (kind == 1 or kind == 2)
end

-- Keeps the camera on the near side of anything between it and the vehicle: a probe runs from
-- just above the vehicle to where the camera wants to be, and the camera is pulled in front
-- of the first hit (quickly), then eases back out once the way is clear.
local function collide(dt: number, ctx, cfg, x: number, y: number, z: number): (number, number, number)
	-- Start above the vehicle and above the rider's head (jet skis and bikes are lower than the
	-- person on them), and ignore the player, so the camera is never pulled into their face.
	local px, py, pz = s.ax, s.ay, s.az + math.max(s.top, RIDER_HEAD) + 0.65
	if not cfg.cam_collision then
		s.col_frac, s.col_target, s.probe = 1, 1, nil
		return x, y, z
	end
	if s.probe ~= nil then
		local ok, status = call("SHAPETEST::GET_SHAPE_TEST_RESULT", "i32,buf,buf,buf,buf,b->u32", s.probe, hit_buf, end_buf, normal_buf, ent_buf, false)
		if ok and status == 2 then
			s.probe = nil
			local target = 1
			if buffer.readi32(hit_buf, 0) ~= 0 and s.probe_pivot ~= nil and s.probe_len > 0.01 and not passing_traffic() then
				local pv = s.probe_pivot :: { number }
				local hx, hy, hz = buffer.readf32(end_buf, 0), buffer.readf32(end_buf, 4), buffer.readf32(end_buf, 8)
				local d = math.sqrt((hx - pv[1]) ^ 2 + (hy - pv[2]) ^ 2 + (hz - pv[3]) ^ 2)
				-- Never right on top of the vehicle: that close, the car flickers in and out of the
				-- near clip. (Bigger vehicles are fine closer in: the pivot sits high above them.)
				local floor = math.min(1, (CAR_BACK + COLLISION_KEEP) / s.probe_len)
				-- A hit just past the camera still counts, so the camera pulls in before it enters the wall.
				if d < s.probe_len + COLLISION_MARGIN then
					target = math.clamp((d - COLLISION_MARGIN) / s.probe_len, floor, 1)
				end
			end
			s.col_target = target
			-- Pull in at once. Easing in left the camera inside the wall for several frames.
			if target < s.col_frac then
				s.col_frac = target
			end
		elseif not ok or status == 0 or clock - s.probe_t > 0.5 then
			s.probe = nil -- invalid or stale: start a fresh one
		end
	end
	if s.probe == nil then
		local dx, dy, dz = x - px, y - py, z - pz
		local len = math.sqrt(dx * dx + dy * dy + dz * dz)
		local ex, ey, ez = x, y, z
		if len > 0.01 then
			local k = (len + COLLISION_LOOKAHEAD) / len
			ex, ey, ez = px + dx * k, py + dy * k, pz + dz * k
		end
		local ok, handle = call("SHAPETEST::START_SHAPE_TEST_LOS_PROBE", "v3,v3,i32,h,i32->i32", px, py, pz, ex, ey, ez, PROBE_FLAGS, ctx.ped or NO_ENTITY, PROBE_OPTIONS)
		if ok and type(handle) == "number" then
			s.probe = handle
			s.probe_t = clock
			s.probe_pivot = { px, py, pz }
			s.probe_len = len
		end
	end
	if s.col_target >= s.col_frac then
		s.col_frac = approach(s.col_frac, s.col_target, COLLISION_OUT_RATE, dt)
	end
	local f = s.col_frac
	return px + (x - px) * f, py + (y - py) * f, pz + (z - pz) * f
end

-- Pose from the vehicle position and forward vector, smoothed over time.
local function solve_pose(dt: number, ctx, cfg)
	local fx, fy, fz = ctx.fx, ctx.fy, ctx.fz or 0
	local flen = math.sqrt(fx * fx + fy * fy + fz * fz)
	if flen < 1e-4 then
		fx, fy, fz = 0.0, 1.0, 0.0
	else
		fx, fy, fz = fx / flen, fy / flen, fz / flen
	end
	local road_pitch = math.clamp(math.asin(math.clamp(fz, -1, 1)), -SLOPE_MAX, SLOPE_MAX)
	-- RAGE yaw: 0 faces +Y, pi/2 faces -X, so forward = (-sin yaw, cos yaw).
	local snapped = false
	if s.last_x == nil then
		s.ax, s.ay, s.az = ctx.px, ctx.py, ctx.pz
		s.hx, s.hy = fx, fy
		s.car_pitch = road_pitch
		s.pitch_prev = road_pitch
		s.dip = 0.0
		s.climb_lift = 0.0
		s.since_move = 0
	else
		s.since_move += dt
		local dx, dy = ctx.px - s.last_x, ctx.py - (s.last_y :: number)
		local dz = ctx.pz - (s.last_z or ctx.pz)
		local moved = dx * dx + dy * dy + dz * dz
		if moved > SNAP_DISTANCE * SNAP_DISTANCE then
			snapped = true
			s.ax, s.ay, s.az = ctx.px, ctx.py, ctx.pz
			s.vel_x, s.vel_y, s.vel_z = 0, 0, 0
			s.hx, s.hy = fx, fy
			s.car_pitch = road_pitch
			s.pitch_prev = road_pitch
			s.dip = 0.0
			s.climb_lift = 0.0
			s.since_move = 0
		elseif moved > 1e-8 then
			local span = math.max(s.since_move, dt)
			s.vel_x, s.vel_y, s.vel_z = dx / span, dy / span, dz / span
			s.speed = approach(s.speed, (dx * fx + dy * fy) / span, 8.0, span)
			s.ax, s.ay = ctx.px, ctx.py
			-- Rise and fall with the road, eased so a hill does not pop the car in the frame.
			s.az = approach(s.az, ctx.pz, HEIGHT_RATE, span)
			s.since_move = 0
		else
			-- The car has not published a new spot yet. Keep the camera moving with it so the
			-- picture does not freeze and then jump.
			s.ax += s.vel_x * dt
			s.ay += s.vel_y * dt
			s.az += s.vel_z * dt
			if s.since_move > STILL_TIME then
				s.speed = approach(s.speed, 0, 8.0, dt)
				s.vel_x, s.vel_y, s.vel_z = 0, 0, 0
				-- The car has stopped. Ease the anchor back onto it, so a climb does not leave
				-- the camera hanging above the roof after the car comes to rest.
				s.az = approach(s.az, ctx.pz, HEIGHT_RATE, dt)
			end
		end
		s.hx = approach(s.hx, fx, HEADING_RATE, dt)
		s.hy = approach(s.hy, fy, HEADING_RATE, dt)
		s.car_pitch = approach(s.car_pitch, road_pitch, SLOPE_RATE, dt)
		local hlen = math.sqrt(s.hx * s.hx + s.hy * s.hy)
		if hlen > 1e-4 then
			s.hx, s.hy = s.hx / hlen, s.hy / hlen
		end
	end
	s.last_x, s.last_y, s.last_z = ctx.px, ctx.py, ctx.pz
	local target_yaw = math.atan2(-s.hx, s.hy)

	if s.speed < -REVERSE_SPEED then
		s.rev_t += dt
	else
		s.rev_t = 0
	end
	-- Leaving reverse is quicker than entering it. Gas, or a clear forward roll, starts the
	-- return as soon as the car is no longer backing up.
	local going_forward = if s.reversing
		then s.speed > FORWARD_SPEED or (ctx.gas == true and s.speed > 0.2)
		else s.speed > REVERSE_SPEED
	if going_forward then
		s.fwd_t += dt
	else
		s.fwd_t = 0
	end
	if not s.reversing and s.rev_t > REVERSE_HOLD then
		s.reversing = true
	elseif s.reversing and s.fwd_t > FORWARD_HOLD then
		s.reversing = false
	end

	-- Distance, height, pitch and FOV glide to new values (preset switches, slider changes).
	if s.yaw == nil or snapped then
		s.dist, s.height, s.pitch_now, s.fov_now = cfg.cam_distance, cfg.cam_height, cfg.cam_pitch, cfg.cam_fov
	else
		s.dist = approach(s.dist, cfg.cam_distance, LOOK_RATE, dt)
		s.height = approach(s.height, cfg.cam_height, LOOK_RATE, dt)
		s.pitch_now = approach(s.pitch_now, cfg.cam_pitch, LOOK_RATE, dt)
		s.fov_now = approach(s.fov_now, cfg.cam_fov, LOOK_RATE, dt)
	end

	measure_vehicle(ctx.veh)
	-- Speed, nitro and drift. A drift moves the follow target toward the travel direction and
	-- loosens the follow, so the car turns inside the frame.
	local dyn = Dynamics.update(dt, ctx, cfg, s.drunk_ok, s.reversing)
	local follow_yaw = target_yaw + dyn.drift_yaw
	-- A 360 turns the nose faster than a chase cam can follow. Stay with the path so the car
	-- spins in the shot instead of the whole picture hitching after it.
	if dyn.spin > 0.001 then
		follow_yaw = wrap_pi(follow_yaw + wrap_pi(dyn.travel_yaw - follow_yaw) * dyn.spin)
	end
	if s.yaw == nil or snapped then
		s.yaw = target_yaw
		s.z = s.az + s.height + s.extra_up
		s.flip = if cfg.cam_reverse_flip and s.reversing and not ctx.boat then 1.0 else 0.0
		s.heading_prev = target_yaw
	else
		local rate = cfg.cam_smoothing * dyn.smoothing
		local want = wrap_pi(follow_yaw - (s.yaw :: number))
		local step = want * (1 - math.exp(-rate * dt))
		local car_turn = if s.heading_prev ~= nil then math.abs(wrap_pi(target_yaw - (s.heading_prev :: number))) else 0
		local limit = car_turn + YAW_CATCHUP
		if step > limit then
			step = limit
		elseif step < -limit then
			step = -limit
		end
		s.yaw = wrap_pi((s.yaw :: number) + step)
		s.heading_prev = target_yaw
		-- Height eases with the car. A climb also feeds the vertical speed forward, so the
		-- camera does not sink under the car while the follow catches up.
		local base = s.az + s.height + s.extra_up + math.max(0, s.vel_z) * CLIMB_LEAD
		s.z = approach(s.z :: number, base, HEIGHT_RATE, dt)
		local flip_goal = if cfg.cam_reverse_flip and s.reversing and not ctx.boat then 1.0 else 0.0
		s.flip = approach(s.flip, flip_goal, if flip_goal > s.flip then FLIP_RATE else FLIP_BACK, dt)
	end

	update_look(dt, cfg, target_yaw, ctx.focus == true, ctx.menu == true)

	-- Drunk cam sway (cars and bikes only), fading in and out.
	local want_drunk = cfg.drunk_enabled and s.drunk_ok
	s.drunk = approach(s.drunk, if want_drunk then 1 else 0, DRUNK_BLEND_RATE, dt)
	s.drunk_t += dt * cfg.drunk_speed
	local k = s.drunk * cfg.drunk_intensity
	local roll, pitch_off, yaw_off, side, lift, fov_off = 0, 0, 0, 0, 0, 0
	if k > 1e-4 then
		local t = s.drunk_t
		local function wave(a: number, b: number, c: number, pa: number, pb: number, pc: number): number
			return math.sin(t * a + pa) * 0.5 + math.sin(t * b + pb) * 0.3 + math.sin(t * c + pc) * 0.2
		end
		roll = k * DRUNK_ROLL * wave(0.83, 1.71, 2.9, 0.0, 1.3, 4.1)
		pitch_off = k * DRUNK_PITCH * wave(0.61, 1.37, 2.3, 2.1, 0.4, 5.0)
		yaw_off = k * DRUNK_YAW * wave(0.47, 1.13, 2.03, 4.4, 2.6, 0.7)
		side = k * DRUNK_SIDE * wave(0.53, 1.29, 2.47, 1.1, 3.3, 0.2)
		lift = k * DRUNK_LIFT * wave(0.71, 1.53, 2.61, 3.7, 0.9, 2.2)
		fov_off = k * DRUNK_FOV * wave(0.39, 0.97, 1.83, 0.6, 2.9, 4.7)
	end

	-- The flip orbits the camera half a turn around the car, through its side.
	-- The camera sits behind the car along the road's slope, so a hill lifts or drops it
	-- instead of leaving it at a fixed world height.
	local view_yaw = (s.yaw :: number) + s.flip * math.pi + s.orbit
	local look_x, look_y = -math.sin(view_yaw), math.cos(view_yaw)
	local right_x, right_y = math.cos(view_yaw), math.sin(view_yaw)
	local dist = s.dist + s.extra_back + dyn.dist
	side += dyn.side
	-- Nose-down on a descent means the road behind the car is higher. Lift the camera so it
	-- stays above that road. A climb first compresses like suspension, then rises so the
	-- view can see over the crest.
	local hill_lift = math.max(0, -math.sin(s.car_pitch)) * dist * 0.45
	local pitch_step = s.car_pitch - s.pitch_prev
	s.pitch_prev = s.car_pitch
	if pitch_step > 0 then
		s.dip = math.min(SUSP_DIP, s.dip + pitch_step * SUSP_GAIN)
	end
	s.dip = approach(s.dip, 0, SUSP_RECOVER, dt)
	local climb_goal = math.max(0, math.sin(s.car_pitch)) * dist * CLIMB_LIFT
	-- Hold the extra height back until the suspension dip has mostly recovered.
	if s.dip > 0.05 then
		climb_goal = 0
	end
	s.climb_lift = approach(s.climb_lift, climb_goal, CLIMB_LIFT_RATE, dt)
	local want_x = s.ax - look_x * dist + right_x * side
	local want_y = s.ay - look_y * dist + right_y * side
	local want_z = (s.z :: number) + hill_lift + s.climb_lift - s.dip + lift + dyn.lift
	s.pitch = s.pitch_now + math.deg(s.car_pitch) * SLOPE_LOOK + pitch_off + dyn.pitch
	s.view_yaw = math.deg(wrap_pi(view_yaw)) + yaw_off + dyn.yaw
	s.fov = math.min(MAX_FOV, s.fov_now + fov_off + dyn.fov)
	s.roll = roll + dyn.roll
	s.blur = dyn.blur

	local both = ctx.burnout == true and ctx.gas == true and ctx.brake == true and not ctx.boat and math.abs(s.speed) < BURNOUT_SPEED
	if both then
		s.burn_t += dt
	else
		s.burn_t = 0
	end
	local want_burn = both and s.burn_t >= BURNOUT_HOLD
	s.burnout = approach(s.burnout, if want_burn then 1 else 0, if want_burn then BURNOUT_IN else BURNOUT_OUT, dt)
	if s.burnout > 0.001 and s.yaw ~= nil then
		local yaw = s.yaw :: number
		local fx, fy = -math.sin(yaw), math.cos(yaw)
		local rx, ry = math.cos(yaw), math.sin(yaw)
		local bx = s.ax - fx * BURNOUT_BACK + rx * BURNOUT_SIDE
		local by = s.ay - fy * BURNOUT_BACK + ry * BURNOUT_SIDE
		local bz = s.az + BURNOUT_HEIGHT
		local tx = s.ax - fx * BURNOUT_AIM_BACK + rx * BURNOUT_AIM_SIDE
		local ty = s.ay - fy * BURNOUT_AIM_BACK + ry * BURNOUT_AIM_SIDE
		local tz = s.az + BURNOUT_AIM_UP
		local dx, dy, dz = tx - bx, ty - by, tz - bz
		local horiz = math.sqrt(dx * dx + dy * dy)
		local burn_yaw = math.deg(math.atan2(-dx, dy))
		local burn_pitch = math.deg(math.atan2(dz, math.max(horiz, 1e-3)))
		local k = s.burnout * s.burnout * (3 - 2 * s.burnout)
		want_x += (bx - want_x) * k
		want_y += (by - want_y) * k
		want_z += (bz - want_z) * k
		s.pitch += (burn_pitch - s.pitch) * k
		s.view_yaw += wrap_pi(math.rad(burn_yaw - s.view_yaw)) * k * (180 / math.pi)
		s.fov += (BURNOUT_FOV - s.fov) * k
		s.roll *= 1 - k
	end
	-- Collision runs on the finished pose, so the low burnout shot still stays out of walls.
	s.x, s.y, s.cz = collide(dt, ctx, cfg, want_x, want_y, want_z)
end

-- Place the camera in the world every tick. Attaching it to the vehicle made the whole
-- driving picture smear, so the camera stays free and DETACH_CAM clears any leftover attach
-- from a hot reload. ("i32->" and "i32,v3,b->", verified.)
local function apply_pose()
	local cam = s.cam :: number
	if s.needs_detach then
		call("CAMERA::DETACH_CAM", "i32->", cam)
		s.needs_detach = false
	end
	call("CAMERA::SET_CAM_COORD", "i32,v3,b->", cam, s.x, s.y, s.cz, false)
	call("CAMERA::SET_CAM_ROT", "i32,v3,i32,b->", cam, math.rad(s.pitch), math.rad(s.roll), math.rad(s.view_yaw), ROT_ORDER, false)
	call("CAMERA::SET_CAM_FOV", "i32,f32->", cam, s.fov)
	-- Keep the blur at the wanted strength. A fresh or adopted camera starts at -1 so 0 is
	-- written once and any leftover blur from an earlier build is cleared.
	if math.abs(s.blur - s.blur_sent) > BLUR_EPSILON then
		call("CAMERA::SET_CAM_MOTION_BLUR_STRENGTH", "i32,f32->", cam, s.blur)
		s.blur_sent = s.blur
	end
end

local function create(cfg): boolean
	local ok, cam = call(
		"CAMERA::CREATE_CAMERA_WITH_PARAMS",
		"u32,v3,v3,f32,b,i32->i32",
		CAM_HASH,
		s.x,
		s.y,
		s.cz,
		math.rad(s.pitch),
		math.rad(s.roll),
		math.rad(s.view_yaw),
		s.fov,
		true,
		ROT_ORDER
	)
	if not ok or type(cam) ~= "number" or cam == 0 then
		vise.log("vicecam: CREATE_CAMERA_WITH_PARAMS failed (" .. tostring(cam) .. ")")
		return false
	end
	s.cam = cam
	s.rendering = false
	s.blur_sent = -1
	s.needs_detach = false
	call("CAMERA::SET_CAM_ACTIVE", "i32,b->", cam, true)
	return true
end

-- Hot reload --------------------------------------------------------------------------------

function Camera.export()
	return {
		cam = s.cam,
		rendering = s.rendering,
		desired = s.desired,
	}
end

function Camera.adopt(state)
	if type(state) ~= "table" then
		return
	end
	if type(state.cam) == "number" then
		s.cam = state.cam
		s.rendering = state.rendering == true
		s.needs_detach = true
		s.blur_sent = -1
	end
	s.desired = state.desired == true
end

-- Control -----------------------------------------------------------------------------------

function Camera.desired(): boolean
	return s.desired
end

function Camera.set_desired(on: boolean)
	s.desired = on
end

function Camera.toggle(): boolean
	s.desired = not s.desired
	return s.desired
end

function Camera.rendering(): boolean
	return s.rendering
end

-- The pose written this tick, when the ViceCam view is fully on screen (no ease running).
function Camera.settled_pose(): (boolean, number, number, number, number, number, number, number)
	local settled = s.cam ~= nil and s.rendering and clock >= s.settled_at
	return settled, s.x, s.y, s.cz, s.pitch, s.view_yaw, s.fov, s.roll
end

-- Releases the camera right away (restore_all, script removal).
function Camera.shutdown()
	destroy_now()
	reset_motion()
	s.desired = false
end

-- ctx: in_vehicle, px, py, pz, fx, fy, clock. cfg: Config.values.
-- suspended: combat has the view. ease_ms: ease for a suspend change made this tick, or nil.
function Camera.tick(dt: number, ctx, cfg, suspended: boolean, ease_ms: number?)
	clock = ctx.clock
	if s.destroy_at ~= nil and ctx.clock >= s.destroy_at then
		destroy_now()
	end

	if not ctx.in_vehicle or not cfg.cam_enabled then
		if s.cam ~= nil and s.destroy_at == nil then
			if s.rendering then
				reset_gameplay()
				render(false, USER_BLEND_MS)
			end
			s.destroy_at = ctx.clock + USER_BLEND_MS / 1000 + 0.1
		end
		reset_motion()
		return
	end

	if s.cam ~= nil and not cam_exists() then
		-- The game released it (cutscene, load screen): start again cleanly.
		s.cam = nil
		s.rendering = false
		s.destroy_at = nil
	end

	solve_pose(dt, ctx, cfg)

	if s.cam == nil then
		if not s.desired then
			return
		end
		if not create(cfg) then
			s.desired = false
			return
		end
	end
	s.destroy_at = nil
	apply_pose()

	local should = s.desired and not suspended
	if should ~= s.rendering then
		if not should and not ctx.focus then
			-- Handing the screen back (drive-by, phone, toggled off): start the game's camera
			-- from behind the car and level, the way vanilla would have it. Not during focus
			-- mode, where the game's camera is aiming at its targets.
			reset_gameplay()
		end
		render(should, ease_ms or USER_BLEND_MS)
	end
end

function Camera.status(): string
	if s.cam == nil then
		return if s.desired then "wanted (no camera)" else "off"
	end
	if s.rendering then
		local drunk = if s.drunk > 0.01 then string.format(", drunk %.0f%%", s.drunk * 100) else ""
		local burn = if s.burnout > 0.2 then ", burnout" else ""
		return (if s.reversing then "ViceCam view (reverse)" else "ViceCam view") .. drunk .. burn
	end
	return if s.desired then "suspended" else "idle"
end

return Camera
