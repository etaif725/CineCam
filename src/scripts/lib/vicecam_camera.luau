--!nonstrict
-- ViceCam driving camera (Coil V15 drone look by default): a scripted camera that floats behind and above the
-- vehicle like a drone, follows a smoothed heading, and swings to the front while reversing.
--
-- Rendering is owned here. Callers say whether the player wants the view (`desired`) and
-- whether combat has suspended it; this module turns that into RENDER_SCRIPT_CAMS calls with
-- the right ease time.

local Camera = {}

local CAM_HASH = vise.joaat("DEFAULT_SCRIPTED_CAMERA")
local ROT_ORDER = 2 -- ZYX, angles in radians on 1.0.2.1
local USER_BLEND_MS = 250
local SNAP_DISTANCE = 30.0 -- metres moved in one tick that count as a teleport
local REVERSE_SPEED = 1.0 -- m/s along the car's forward axis
local REVERSE_HOLD = 0.4 -- seconds a direction must last before the camera flips
local FLIP_RATE = 2.5
local HEIGHT_RATE = 6.0
local ORBIT_RATE = 14.0 -- light smoothing of the shown look angle
local LOOK_RATE = 5.0 -- how fast distance, height, pitch and FOV glide to new values
local LOOK_EPSILON = 0.0006 -- radians a tick of hidden-camera movement must exceed to be input
local RECENTER_DELAY = 1.0 -- seconds without look input before the camera swings back
local RECENTER_RATE = 2.5
local RECENTER_SPEED = 1.5 -- m/s: like vanilla, only recentre while the car is moving
local GP_RESET_IDLE = 0.25 -- seconds without look input before the hidden camera is reset
local GP_RESET_INTERVAL = 0.5
local FOLLOW_RATE = 1.5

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
-- Collision: a probe from just above the vehicle to the camera pulls the camera in front of
-- walls, hulls and low ceilings (verified SHAPETEST ABI, same as the arrows).
local COLLISION_MARGIN = 0.35
local COLLISION_IN_RATE = 12.0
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
	gp_prev = nil :: number?, -- hidden gameplay camera yaw last tick
	car_prev = nil :: number?,
	gp_skip = 0, -- ticks to ignore after resetting the hidden camera
	follow = 0.0, -- 0..1: whether the hidden camera follows the car's turning on this build
	last_input = -math.huge,
	last_gp_reset = -math.huge,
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
	-- last pose written to the camera (degrees for pitch/yaw)
	x = 0.0,
	y = 0.0,
	cz = 0.0,
	pitch = 0.0,
	view_yaw = 0.0,
	fov = 60.0,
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
	s.gp_skip = 2
	s.gp_prev = nil
end

local function destroy_now()
	if s.cam ~= nil then
		if s.rendering then
			render(false, 0)
		end
		if cam_exists() then
			call("CAMERA::SET_CAM_ACTIVE", "i32,b->", s.cam, false)
			call("CAMERA::DESTROY_CAM", "i32,b->", s.cam, false)
		end
	end
	s.cam = nil
	s.rendering = false
	s.destroy_at = nil
end

local function reset_motion()
	s.yaw = nil
	s.z = nil
	s.flip = 0.0
	s.orbit = 0.0
	s.look = 0.0
	s.gp_prev = nil
	s.car_prev = nil
	s.gp_skip = 0
	s.last_input = -math.huge
	s.probe = nil
	s.col_frac, s.col_target = 1, 1
	s.reversing = false
	s.rev_t = 0.0
	s.fwd_t = 0.0
	s.speed = 0.0
	s.last_x = nil
	s.last_y = nil
end

-- Look around. While the ViceCam view renders, the game still turns its hidden gameplay camera
-- with the mouse / right stick, but it no longer follows or recentres that camera. So only the
-- tick-to-tick movement of that camera counts (minus the car's own turning, on a build where
-- it does follow), building ViceCam's own look angle. ViceCam recentres it like vanilla, and
-- keeps the hidden camera reset behind the car whenever nobody is looking around.
local function update_look(dt: number, cfg, car_yaw: number, focus: boolean)
	local car_delta = if s.car_prev ~= nil then wrap_pi(car_yaw - (s.car_prev :: number)) else 0
	s.car_prev = car_yaw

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
				if turning > 0.002 then
					-- While the car turns, a hidden camera that turns with it is following, and one
					-- that stays still is not. Neither is the player looking around.
					if math.abs(d - car_delta) < 0.3 * turning then
						s.follow = approach(s.follow, 1, FOLLOW_RATE, dt)
						input = 0
					elseif math.abs(d) < 0.3 * turning then
						s.follow = approach(s.follow, 0, FOLLOW_RATE, dt)
						input = 0
					end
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
	if clock - s.last_input > GP_RESET_IDLE and clock - s.last_gp_reset > GP_RESET_INTERVAL then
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

-- Keeps the camera on the near side of anything between it and the vehicle: a probe runs from
-- just above the vehicle to where the camera wants to be, and the camera is pulled in front
-- of the first hit (quickly), then eases back out once the way is clear.
local function collide(dt: number, ctx, cfg, x: number, y: number, z: number): (number, number, number)
	-- Start above the vehicle and above the rider's head (jet skis and bikes are lower than the
	-- person on them), and ignore the player, so the camera is never pulled into their face.
	local px, py, pz = ctx.px, ctx.py, ctx.pz + math.max(s.top, RIDER_HEAD) + 0.4
	if not cfg.cam_collision then
		s.col_frac, s.col_target, s.probe = 1, 1, nil
		return x, y, z
	end
	if s.probe ~= nil then
		local ok, status = call("SHAPETEST::GET_SHAPE_TEST_RESULT", "i32,buf,buf,buf,buf,b->u32", s.probe, hit_buf, end_buf, normal_buf, ent_buf, false)
		if ok and status == 2 then
			s.probe = nil
			local target = 1
			if buffer.readi32(hit_buf, 0) ~= 0 and s.probe_pivot ~= nil and s.probe_len > 0.01 then
				local pv = s.probe_pivot :: { number }
				local hx, hy, hz = buffer.readf32(end_buf, 0), buffer.readf32(end_buf, 4), buffer.readf32(end_buf, 8)
				local d = math.sqrt((hx - pv[1]) ^ 2 + (hy - pv[2]) ^ 2 + (hz - pv[3]) ^ 2)
				target = math.clamp((d - COLLISION_MARGIN) / s.probe_len, 0.05, 1)
			end
			s.col_target = target
		elseif not ok or status == 0 or clock - s.probe_t > 0.5 then
			s.probe = nil -- invalid or stale: start a fresh one
		end
	end
	if s.probe == nil then
		local ok, handle = call("SHAPETEST::START_SHAPE_TEST_LOS_PROBE", "v3,v3,i32,h,i32->i32", px, py, pz, x, y, z, PROBE_FLAGS, ctx.ped or NO_ENTITY, PROBE_OPTIONS)
		if ok and type(handle) == "number" then
			s.probe = handle
			s.probe_t = clock
			s.probe_pivot = { px, py, pz }
			s.probe_len = math.sqrt((x - px) ^ 2 + (y - py) ^ 2 + (z - pz) ^ 2)
		end
	end
	local rate = if s.col_target < s.col_frac then COLLISION_IN_RATE else COLLISION_OUT_RATE
	s.col_frac = approach(s.col_frac, s.col_target, rate, dt)
	local f = s.col_frac
	return px + (x - px) * f, py + (y - py) * f, pz + (z - pz) * f
end

-- Pose from the vehicle position and forward vector, smoothed over time.
local function solve_pose(dt: number, ctx, cfg)
	local fx, fy = ctx.fx, ctx.fy
	local flen = math.sqrt(fx * fx + fy * fy)
	if flen < 1e-4 then
		fx, fy = 0.0, 1.0
	else
		fx, fy = fx / flen, fy / flen
	end
	-- RAGE yaw: 0 faces +Y, pi/2 faces -X, so forward = (-sin yaw, cos yaw).
	local target_yaw = math.atan2(-fx, fy)

	local snapped = false
	if s.last_x ~= nil and dt > 0 then
		local dx, dy = ctx.px - s.last_x, ctx.py - (s.last_y :: number)
		if dx * dx + dy * dy > SNAP_DISTANCE * SNAP_DISTANCE then
			snapped = true
		else
			s.speed = approach(s.speed, (dx * fx + dy * fy) / dt, 8.0, dt)
		end
	end
	s.last_x, s.last_y = ctx.px, ctx.py

	if s.speed < -REVERSE_SPEED then
		s.rev_t += dt
	else
		s.rev_t = 0
	end
	if s.speed > REVERSE_SPEED then
		s.fwd_t += dt
	else
		s.fwd_t = 0
	end
	if s.rev_t > REVERSE_HOLD then
		s.reversing = true
	elseif s.fwd_t > REVERSE_HOLD then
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
	local target_z = ctx.pz + s.height + s.extra_up
	if s.yaw == nil or snapped then
		s.yaw = target_yaw
		s.z = target_z
		s.flip = if cfg.cam_reverse_flip and s.reversing and not ctx.boat then 1.0 else 0.0
	else
		s.yaw = wrap_pi((s.yaw :: number) + wrap_pi(target_yaw - (s.yaw :: number)) * (1 - math.exp(-cfg.cam_smoothing * dt)))
		s.z = approach(s.z :: number, target_z, HEIGHT_RATE, dt)
		local flip_goal = if cfg.cam_reverse_flip and s.reversing and not ctx.boat then 1.0 else 0.0
		s.flip = approach(s.flip, flip_goal, FLIP_RATE, dt)
	end

	update_look(dt, cfg, target_yaw, ctx.focus == true)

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
	local view_yaw = (s.yaw :: number) + s.flip * math.pi + s.orbit
	local dir_x, dir_y = -math.sin(view_yaw), math.cos(view_yaw)
	local right_x, right_y = math.cos(view_yaw), math.sin(view_yaw)
	local dist = s.dist + s.extra_back
	s.x, s.y, s.cz = collide(
		dt,
		ctx,
		cfg,
		ctx.px - dir_x * dist + right_x * side,
		ctx.py - dir_y * dist + right_y * side,
		(s.z :: number) + lift
	)
	s.pitch = s.pitch_now + pitch_off
	s.view_yaw = math.deg(wrap_pi(view_yaw)) + yaw_off
	s.fov = s.fov_now + fov_off
	s.roll = roll
end

local function apply_pose(cfg)
	local cam = s.cam :: number
	call("CAMERA::SET_CAM_COORD", "i32,v3,b->", cam, s.x, s.y, s.cz, false)
	call("CAMERA::SET_CAM_ROT", "i32,v3,i32,b->", cam, math.rad(s.pitch), math.rad(s.roll), math.rad(s.view_yaw), ROT_ORDER, false)
	call("CAMERA::SET_CAM_FOV", "i32,f32->", cam, s.fov)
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
	apply_pose(cfg)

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
		return (if s.reversing then "ViceCam view (reverse)" else "ViceCam view") .. drunk
	end
	return if s.desired then "suspended" else "idle"
end

return Camera
