--!nonstrict
-- ViceCam driving camera (Cinematic chase look by default): a scripted camera that floats behind and above the
-- vehicle like a drone, follows a smoothed heading, and swings to the front while reversing.
--
-- Rendering is owned here. Callers say whether the player wants the view (`desired`) and
-- whether combat has suspended it. Leaving a vanilla camera starts on the shot already on
-- screen and glides to ViceCam. Handing the screen back still uses RENDER_SCRIPT_CAMS ease.

local Dynamics = require("vicecam_dynamics")
local Collision = require("vicecam_collision")

local Camera = {}

local CAM_HASH = vise.joaat("DEFAULT_SCRIPTED_CAMERA")
local ROT_ORDER = 2 -- ZYX, angles in radians on 1.0.2.1
local USER_BLEND_MS = 250
local SNAP_DISTANCE = 30.0 -- metres moved in one tick that count as a teleport
local REVERSE_SPEED = 2.2 -- m/s along the car's forward axis
local REVERSE_HOLD = 1.0 -- seconds of backing up before the camera swings to the front
local FORWARD_SPEED = 1.0 -- m/s: once the car is rolling forward again, the reverse shot lets go
local FORWARD_HOLD = 0.12 -- seconds of forward travel before the camera starts coming back
-- Hold RS while stopped or rolling forward, and the rear view is on that same frame. It does
-- not swing around the car. Backing up keeps the slow reverse flip.
local LOOK_BEHIND_DEADZONE = 0.3
local LOOK_DEADZONE = 0.12
-- Used only when the hidden camera is frozen or still returning, so a look control still moves the shot.
local LOOK_FALLBACK_YAW = 2.8 -- radians per second at a full push
local LOOK_FALLBACK_PITCH = 70 -- degrees per second at a full push
local INPUT_LOOK_LR = 0xA987235F
local INPUT_LOOK_UD = 0xD2047988
local GP_CENTER_TOLERANCE = math.rad(2)
local LOOK_PITCH_MAX = 40
local FLIP_RATE = 0.9 -- the reverse swing, slow enough that a tap of reverse does not whip the view
local FLIP_BACK = 1.8 -- coming home when gas is pressed, without snapping the shot
local HEADING_RATE = 9.0 -- heading follows the car, without copying every small twitch
local YAW_CATCHUP = math.rad(1.2) -- extra camera turn allowed past the car's own turn, per frame
local STILL_TIME = 0.25
local MAX_PREDICTION = 1 / 30 -- bridge a missing position update, not a quarter-second of driving
local MAX_LEAD = 0.65 -- metres, even at highway speeds
local HEIGHT_RATE = 8.0 -- vertical follow, slow enough that a hill does not snap the shot
local HEIGHT_RISE = 22.0 -- a bump lifts the car faster than the follow, and the roof can reach the lens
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
-- Gas and reverse can twitch the hidden camera. That is not the player looking around.
local IDLE_LOOK_YAW = math.rad(0.45)
local IDLE_LOOK_PITCH = math.rad(0.30)
local IDLE_PITCH_SNAP = math.rad(2.0) -- a idle pitch jump is the game camera, not the mouse
local GP_CENTER_IDLE = 0.25 -- seconds the hidden camera must sit behind the car after look-behind
local GP_CENTER_MAX = 0.70 -- give up waiting if the hidden camera never comes home
local GP_RESET_SKIP = 4 -- ticks to ignore after a camera handoff, while the hidden camera settles
local FOLLOW_RATE = 1.5
-- While ViceCam renders, the hidden gameplay camera often sits still and never runs its own
-- auto-center. Follow that camera when it does swing back. When it stays put, return the
-- chase shot after the Auto-center delay, and only while the car is moving. Off leaves the look.
local RECENTER_DELAY = 1.0 -- Console / vanilla
local RECENTER_HOLD = 1.5 -- launcher 1.5 s hold
local RECENTER_RATE = 2.5
local RECENTER_SPEED = 1.5 -- m/s
local RECENTER_SYNC = math.rad(12) -- hidden camera and chase look still agree
-- Every preset: gas and brake together for half a second
-- drops the camera to a low rear three-quarter shot of the tires and smoke.
local BURNOUT_HOLD = 0.5
local BURNOUT_IN = 2.6
local BURNOUT_OUT = 3.0
local SPIN_CAM_IN = 1.6 -- the 360 flank shot eases in slower than the burnout drop
local SPIN_CAM_OUT = 2.2
local BURNOUT_SPEED = 8.0 -- m/s: a burnout is a standing or crawling spin, not a highway stop
-- Three burnout zooms. Close is the original tire shot for cars and motorcycles. Mid pulls
-- back for SUVs, vans and pickups. Far is for trucks, buses and other big bodies.
-- The 360 diagonal uses the same family, so a large vehicle stays in that shot too.
local BURN_RIG = {
	close = {
		back = 2.15, side = 2.45, height = 0.36, aim_back = 1.05, aim_side = 0.82, aim_up = 0.22, fov = 56.0,
		spin_back = 3.2, spin_side = 3.3, spin_height = 1.85, spin_aim = 0.55, spin_fov = 60.0,
	},
	mid = {
		back = 2.85, side = 3.25, height = 0.52, aim_back = 1.35, aim_side = 1.05, aim_up = 0.32, fov = 58.0,
		spin_back = 4.15, spin_side = 4.25, spin_height = 2.35, spin_aim = 0.75, spin_fov = 62.0,
	},
	far = {
		back = 3.70, side = 4.15, height = 0.70, aim_back = 1.70, aim_side = 1.30, aim_up = 0.42, fov = 60.0,
		spin_back = 5.20, spin_side = 5.30, spin_height = 2.95, spin_aim = 1.00, spin_fov = 64.0,
	},
}
-- GTA VI eVehicleClass. Close: compact, sedan, coupe, muscle, classics, sport, super,
-- motorcycle, cycle. Mid: SUV, off-road, van, buggy, pickup. Far: industrial, utility,
-- service, military, commercial, rail.
local CLOSE_CLASS = { [0] = true, [1] = true, [3] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true, [13] = true }
local MID_CLASS = { [2] = true, [9] = true, [12] = true, [22] = true, [29] = true }
local FAR_CLASS = { [10] = true, [11] = true, [17] = true, [19] = true, [20] = true, [21] = true }
-- The scripted camera's default near plane cuts through the car on the closer and wider views.
-- Cinematic chase sits far enough back on a long lens that the body never reaches it.
local NEAR_CLIP = 0.05
-- Keep the occupied car on its detailed model. A high or wide shot would otherwise drop a LOD
-- and the body flickers. Cinematic chase is close enough that this already happens on its own.
local VEHICLE_LOD = 800
-- A script camera does not move the game's streaming focus. At speed the car's HD model
-- then drops and pops back, especially in town and when a turn or drift swings the camera.
local HD_RADIUS = 80.0

-- Vehicle size: presets are tuned for a car whose origin sits about this far from its back
-- and its roof. Bigger vehicles (boats, buses, trucks) push the camera out by the difference,
-- so it frames them from outside instead of sitting inside the hull.
local CAR_BACK = 2.3
local CAR_TOP = 1.5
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
local box_min, box_max = buffer.create(16), buffer.create(16)

local s = {
	cam = nil :: number?,
	rendering = false,
	desired = false,
	destroy_at = nil :: number?,
	yaw = nil :: number?,
	z = nil :: number?,
	flip = 0.0,
	behind = false, -- RS held: the low-camera look-behind shot
	rs_down = false, -- a standalone RS press, never the Focus chord
	gp_center_time = nil :: number?, -- after RS, wait for the hidden camera to settle behind the car
	look_pitch = 0.0, -- degrees of vertical look relative to the preset
	orbit = 0.0, -- shown look angle around the car (radians, smoothed toward `look`)
	look = 0.0, -- look angle built from the player's mouse / stick movement only
	reverse_view = false, -- reverse flip is on, or still easing home
	car_pitch = 0.0, -- smoothed road pitch, radians, positive when the nose is up
	pitch_prev = 0.0,
	dip = 0.0, -- suspension compression when a climb starts
	climb_lift = 0.0, -- extra height that lets the camera see over a rise
	burn_t = 0.0, -- seconds gas and brake have been held together
	burnout = 0.0, -- 0..1 how far the burnout shot has blended in
	burn_spin = 0.0, -- 0..1 blend from the tire shot into the held-stick 360
	burn_sign = 1.0, -- +1 camera on the right of the car, -1 on the left
	spin_k = 0.0, -- 0..1 blend into the 360 shot, eased like the burnout
	spin_sign = 1.0, -- +1 camera on the car's right (a right drift), -1 on the left
	gp_prev = nil :: number?, -- hidden gameplay camera yaw last tick
	gp_prev_pitch = nil :: number?, -- hidden gameplay camera pitch last tick
	car_prev = nil :: number?,
	gp_skip = 0, -- ticks to ignore after resetting the hidden camera
	follow = 0.0, -- 0..1: whether the hidden camera follows the car's turning on this build
	last_input = -math.huge,
	ac_mode = "console", -- Console / Off / 1.5 s
	ac_logged = nil :: string?,
	last_gp_reset = -math.huge,
	last_turn = -math.huge, -- last tick the car was turning, so a reset waits until the turn ends
	veh = nil :: string?, -- the vehicle the size below belongs to
	extra_back = 0.0, -- metres the vehicle reaches further back than a car
	extra_up = 0.0, -- metres it reaches higher than a car
	top = CAR_TOP, -- metres from the origin to the roof (or deck, or mast)
	length = 0.0, -- metres nose to tail, from the bounding box
	width = 0.0,
	vclass = nil :: number?, -- GET_VEHICLE_CLASS, or nil when the native is missing
	big = false, -- IS_BIG_VEHICLE
	bike = false, -- motorcycle, not a bicycle
	family = "close", -- close, mid or far: which burnout zoom this vehicle uses
	zoom_now = "close", -- the zoom actually in use, after the menu override
	drunk_ok = false, -- the current vehicle is a car, motorbike, quad or bicycle
	drunk = 0.0, -- 0..1 how much of the drunk sway is applied (fades in and out)
	drunk_t = 0.0,
	roll = 0.0, -- degrees
	dist = 7.5, -- distance, height, pitch and FOV as currently shown (gliding to the settings)
	height = 1.9,
	pitch_now = -6.0,
	fov_now = 50.0,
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
	blur_cleared = false, -- a camera from an older build may still carry motion blur
	needs_detach = false, -- a hot-reloaded camera may still be attached to the car
	settled_at = 0.0, -- when the last render ease ends
	-- Leaving a vanilla camera: start from the shot on screen and glide to the chase pose.
	-- The start pose is stored in the car's frame so a moving car does not leave it behind.
	blend_t = 0.0,
	blend_dur = 0.0,
	from_lx = 0.0,
	from_ly = 0.0,
	from_lz = 0.0,
	from_yaw = 0.0, -- degrees relative to the car
	from_pitch = 0.0,
	from_roll = 0.0,
	from_fov = 50.0,
	lod_veh = nil :: string?,
	lod_prev = nil :: number?,
	lod_held = false, -- GET confirmed the detailed model, so a later drop can be put back
	stream_on = false, -- streaming focus and the HD area are held on the car
	stream_logged = false,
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

local function smoothstep(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function lerp_deg(a: number, b: number, k: number): number
	local d = (b - a + 180) % 360 - 180
	return a + d * k
end

local function cam_exists(): boolean
	if s.cam == nil then
		return false
	end
	local ok, exists = call("CAMERA::DOES_CAM_EXIST", "i32->b", s.cam)
	return ok and exists == true
end

local clock = 0.0

local function autocenter_mode(cfg): string
	local mode = cfg.cam_autocenter
	if mode ~= "off" and mode ~= "1.5" then
		mode = "console"
	end
	s.ac_mode = mode
	if s.ac_logged ~= mode then
		s.ac_logged = mode
		vise.log("vicecam: auto-center " .. mode)
	end
	return mode
end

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


local function release_stream()
	if not s.stream_on then
		return
	end
	call("STREAMING::CLEAR_FOCUS", "->")
	call("STREAMING::CLEAR_HD_AREA", "->")
	s.stream_on = false
end

local function release_detail()
	release_stream()
	if s.lod_veh ~= nil and s.lod_prev ~= nil then
		call("ENTITY::SET_ENTITY_LOD_DIST", "h,i32->", s.lod_veh, s.lod_prev)
	end
	s.lod_veh = nil
	s.lod_prev = nil
	s.lod_held = false
end

-- Keep the world streaming around the car while ViceCam's camera is the one on screen.
local function hold_stream(veh, ctx)
	if not s.stream_logged then
		s.stream_logged = true
		vise.log("vicecam: stream hold uses STREAMING::SET_FOCUS_ENTITY")
	end
	call("STREAMING::SET_FOCUS_ENTITY", "h->", veh)
	if ctx ~= nil then
		call("STREAMING::SET_HD_AREA", "v3,f32->", ctx.px, ctx.py, ctx.pz, HD_RADIUS)
	end
	s.stream_on = true
end

-- While this view is on screen, hold the car's detailed model out far enough for every preset.
-- The game can put the streaming LOD back every few seconds, especially at speed in a city.
-- SET is only called when GET shows the detail distance actually dropped, never every tick.
local function hold_detail(veh, on: boolean, ctx)
	if not on or veh == nil then
		release_detail()
		return
	end
	hold_stream(veh, ctx)
	if s.lod_veh == veh then
		local ok, dist = call("ENTITY::GET_ENTITY_LOD_DIST", "h->i32", veh)
		if ok and type(dist) == "number" then
			if dist >= VEHICLE_LOD then
				s.lod_held = true
			elseif s.lod_held then
				call("ENTITY::SET_ENTITY_LOD_DIST", "h,i32->", veh, VEHICLE_LOD)
			end
		end
		return
	end
	release_detail()
	hold_stream(veh, ctx)
	local ok, dist = call("ENTITY::GET_ENTITY_LOD_DIST", "h->i32", veh)
	if ok and type(dist) == "number" then
		s.lod_veh = veh
		s.lod_prev = dist
		s.lod_held = dist >= VEHICLE_LOD
		if dist < VEHICLE_LOD then
			call("ENTITY::SET_ENTITY_LOD_DIST", "h,i32->", veh, VEHICLE_LOD)
		end
	end
end

local function destroy_now()
	release_detail()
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
	s.blend_t = 0.0
	s.blend_dur = 0.0
end

local function reset_motion()
	s.yaw = nil
	s.z = nil
	s.flip = 0.0
	s.behind = false
	s.rs_down = false
	s.gp_center_time = nil
	s.look_pitch = 0.0
	s.orbit = 0.0
	s.look = 0.0
	s.reverse_view = false
	s.car_pitch = 0.0
	s.pitch_prev = 0.0
	s.dip = 0.0
	s.climb_lift = 0.0
	s.burn_t = 0.0
	s.burnout = 0.0
	s.burn_spin = 0.0
	s.burn_sign = 1.0
	s.spin_k = 0.0
	s.spin_sign = 1.0
	s.gp_prev = nil
	s.gp_prev_pitch = nil
	s.car_prev = nil
	s.gp_skip = 0
	s.last_turn = -math.huge
	s.last_input = -math.huge
	Collision.reset()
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
	s.blend_t = 0.0
	s.blend_dur = 0.0
	Dynamics.reset()
end

local function pad_axis(name: string): number
	local input = vise.input
	if input == nil or input.pad_axis == nil then
		return 0
	end
	local ok, v = pcall(input.pad_axis, name)
	return if ok and type(v) == "number" and v == v then v else 0
end

local function gameplay_angles(): (number?, number?)
	local ok, pitch, _, yaw = call("CAMERA::GET_GAMEPLAY_CAM_ROT", "i32->v3", ROT_ORDER)
	if not ok or type(yaw) ~= "number" or yaw - yaw ~= 0 then
		return nil, nil
	end
	if type(pitch) ~= "number" or pitch - pitch ~= 0 then
		pitch = nil
	end
	-- VISE reports radians. A heading past a full turn is still radians. Degrees show up as
	-- values a radian pitch or yaw cannot reach, such as -18 or 90.
	local degrees = (pitch ~= nil and math.abs(pitch) > math.pi / 2 + 0.2)
		or (math.abs(yaw) > 2 * math.pi + 0.1 and (pitch == nil or math.abs(pitch) > math.pi / 2 + 0.2))
	if degrees then
		return math.rad(yaw), if pitch then math.rad(pitch) else nil
	end
	return yaw, pitch
end

local function control_axis(hash: number): number
	for _, pad in { 0, 2 } do
		local ok, v = call("PAD::GET_CONTROL_NORMAL", "i32,u32->f32", pad, hash)
		if ok and type(v) == "number" and math.abs(v) > LOOK_EPSILON then
			return math.clamp(v, -1, 1)
		end
	end
	return 0
end

-- Right / up positive. Rear view uses a wider dead zone so the RS click itself does not look.
local function look_axes(): (number, number)
	local dead = if s.rs_down then LOOK_BEHIND_DEADZONE else LOOK_DEADZONE
	local rx, ry = pad_axis("RX"), pad_axis("RY")
	local lr = if math.abs(rx) > dead then rx else control_axis(INPUT_LOOK_LR)
	-- Stick up is positive. INPUT_LOOK_UD is down-positive, so flip it.
	local ud = if math.abs(ry) > dead then ry else -control_axis(INPUT_LOOK_UD)
	if math.abs(lr) <= dead then
		lr = 0
	end
	if math.abs(ud) <= dead then
		ud = 0
	end
	return lr, ud
end

local function apply_look(yaw_delta: number, pitch_delta: number)
	if math.abs(yaw_delta) > LOOK_EPSILON then
		s.look = wrap_pi(s.look + yaw_delta)
		s.last_input = clock
	end
	if math.abs(pitch_delta) > LOOK_EPSILON then
		s.look_pitch = math.clamp(s.look_pitch + math.deg(pitch_delta), -LOOK_PITCH_MAX, LOOK_PITCH_MAX)
		s.last_input = clock
	end
end

local function update_look(dt: number, cfg, car_yaw: number, ctx_menu: boolean, rs_released: boolean, driving_input: boolean)
	local car_delta = if s.car_prev ~= nil then wrap_pi(car_yaw - (s.car_prev :: number)) else 0
	s.car_prev = car_yaw
	if math.abs(car_delta) > 0.002 then
		s.last_turn = clock
	end

	if not s.rendering or rs_released then
		s.gp_prev = nil
		s.gp_prev_pitch = nil
		s.look = 0
		s.orbit = 0
		s.look_pitch = 0
		return
	end

	-- The hidden camera jumps as directors change. Leave look alone until the return glide ends.
	if s.blend_dur > 0 then
		local gp_yaw, gp_pitch = gameplay_angles()
		s.gp_prev, s.gp_prev_pitch = gp_yaw, gp_pitch
		s.orbit = wrap_pi(s.orbit + wrap_pi(s.look - s.orbit) * (1 - math.exp(-ORBIT_RATE * dt)))
		return
	end

	local gp_yaw, gp_pitch = gameplay_angles()
	local look_x, look_y = look_axes()
	local looking = look_x ~= 0 or look_y ~= 0
	local gp_moved = false
	local ac = autocenter_mode(cfg)

	if s.rs_down or s.gp_center_time ~= nil or s.reverse_view then
		-- The return can start several frames after the reset. Only resume
		-- yaw deltas once the hidden camera has settled behind the car.
		if s.gp_center_time ~= nil and not s.rs_down and not s.reverse_view then
			s.gp_center_time += dt
			local settled = gp_yaw ~= nil and math.abs(wrap_pi(gp_yaw - car_yaw)) < GP_CENTER_TOLERANCE
			if (settled and s.gp_center_time >= GP_CENTER_IDLE) or s.gp_center_time >= GP_CENTER_MAX then
				s.gp_center_time = nil
				s.gp_skip = GP_RESET_SKIP
			end
		end
		if cfg.cam_look and not ctx_menu then
			local yaw_delta, pitch_delta = 0.0, 0.0
			if looking and gp_yaw and s.gp_prev ~= nil then
				local d = wrap_pi(gp_yaw - (s.gp_prev :: number))
				if math.abs(d) > LOOK_EPSILON and math.abs(d) <= LOOK_SNAP then
					yaw_delta = d
					gp_moved = true
				end
			end
			if looking and gp_pitch and s.gp_prev_pitch ~= nil then
				local d = gp_pitch - (s.gp_prev_pitch :: number)
				if math.abs(d) > LOOK_EPSILON and math.abs(d) <= LOOK_SNAP then
					pitch_delta = d
					gp_moved = true
				end
			end
			-- Hidden camera frozen or still playing the rear-view swing: follow the look controls.
			if yaw_delta == 0 and look_x ~= 0 then
				yaw_delta = -look_x * LOOK_FALLBACK_YAW * dt
			end
			if pitch_delta == 0 and look_y ~= 0 then
				pitch_delta = look_y * math.rad(LOOK_FALLBACK_PITCH) * dt
			end
			apply_look(yaw_delta, pitch_delta)
		else
			s.look = 0
			s.look_pitch = 0
		end
		s.gp_prev, s.gp_prev_pitch = gp_yaw, gp_pitch
	elseif cfg.cam_look then
		-- Normal chase copies the game's mouse and stick sensitivity from the hidden camera.
		if gp_yaw then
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
				local pitch_input = 0.0
				if gp_pitch and s.gp_prev_pitch ~= nil then
					pitch_input = gp_pitch - (s.gp_prev_pitch :: number)
					if math.abs(pitch_input) > LOOK_SNAP then
						pitch_input = 0
					end
				end
				if ctx_menu then
					-- The sticks are driving the ViceCam menu: that is not looking around.
					input = 0
					pitch_input = 0
				end
				-- Idle throttle and reverse move the hidden camera. Count that as look
				-- only when the player is actually moving the mouse or stick.
				if not looking and not ctx_menu then
					if driving_input or math.abs(input) < IDLE_LOOK_YAW then
						input = 0
					end
					if driving_input or math.abs(pitch_input) < IDLE_LOOK_PITCH or math.abs(pitch_input) > IDLE_PITCH_SNAP then
						pitch_input = 0
					end
				end
				-- After ViceCam has already centered, the hidden camera can still be swung
				-- out. Its return must not drag the chase shot past center.
				-- Off keeps the look, so a hidden-camera swing home is ignored.
				if not looking and not ctx_menu then
					local rel_prev = wrap_pi((s.gp_prev or gp_yaw) - (car_yaw - car_delta))
					local rel_now = wrap_pi(gp_yaw - car_yaw)
					local synced = math.abs(wrap_pi(s.look - rel_prev)) <= RECENTER_SYNC
					local returning = math.abs(rel_now) + 1e-4 < math.abs(rel_prev)
					-- Follow the hidden camera home only while the chase look is still out with it.
					if returning and (ac == "off" or math.abs(s.look) < math.rad(2) or not synced) then
						input = 0
					end
					if math.abs(pitch_input) > LOOK_EPSILON then
						local next_pitch = s.look_pitch + math.deg(pitch_input)
						local pitch_returning = math.abs(next_pitch) <= math.abs(s.look_pitch) + 0.05
						if ac == "off" and pitch_returning then
							pitch_input = 0
						elseif math.abs(s.look_pitch) < 1 and pitch_returning then
							pitch_input = 0
						end
					end
				end
				gp_moved = math.abs(input) > LOOK_EPSILON or math.abs(pitch_input) > LOOK_EPSILON
				apply_look(input, pitch_input)
			end
			s.gp_prev, s.gp_prev_pitch = gp_yaw, gp_pitch
		end
	else
		s.look = 0
		s.look_pitch = 0
	end

	-- The hidden camera's own return wins when it is moving. When it sits still, ViceCam
	-- brings the chase shot back itself. The hidden camera is never reset.
	-- Console waits 1.0 s, 1.5 s waits 1.5 s, Off leaves the look where it is.
	if cfg.cam_look and not looking and not gp_moved and not ctx_menu and not s.rs_down then
		local delay = if ac == "off" then nil elseif ac == "1.5" then RECENTER_HOLD else RECENTER_DELAY
		if delay ~= nil and clock - s.last_input > delay and math.abs(s.speed) > RECENTER_SPEED then
			s.look = approach(s.look, 0, RECENTER_RATE, dt)
			s.look_pitch = approach(s.look_pitch, 0, RECENTER_RATE, dt)
			if math.abs(s.look) < 0.002 then
				s.look = 0
			end
			if math.abs(s.look_pitch) < 0.05 then
				s.look_pitch = 0
			end
		end
	end
	s.orbit = wrap_pi(s.orbit + wrap_pi(s.look - s.orbit) * (1 - math.exp(-ORBIT_RATE * dt)))
end

-- Picks the burnout zoom for this vehicle. Cars and motorcycles keep the original close shot.
-- Size only decides when the class is missing or mixed, and only for a clearly larger body.
local function classify_family(): string
	if s.bike or (s.vclass ~= nil and CLOSE_CLASS[s.vclass]) then
		return "close"
	end
	if s.vclass ~= nil and FAR_CLASS[s.vclass] then
		return "far"
	end
	if s.vclass ~= nil and MID_CLASS[s.vclass] then
		if s.length >= 6.8 or s.top >= 2.6 then
			return "far"
		end
		return "mid"
	end
	if s.big or s.length >= 6.8 or s.top >= 2.6 or s.width >= 2.7 then
		return "far"
	end
	if s.length >= 5.5 or s.top >= 2.05 or s.width >= 2.35 or s.extra_back >= 0.7 or s.extra_up >= 0.5 then
		return "mid"
	end
	return "close"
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
	s.length, s.width, s.vclass, s.big, s.bike, s.family = 0, 0, nil, false, false, "close"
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
				if check == "VEHICLE::IS_THIS_MODEL_A_BIKE" then
					s.bike = true
				end
				break
			end
		end
	end
	local ok_class, vclass = call("VEHICLE::GET_VEHICLE_CLASS", "h->i32", veh)
	if ok_class and type(vclass) == "number" and vclass == vclass and vclass >= 0 and vclass <= 31 then
		s.vclass = vclass
	end
	local ok_big, big = call("VEHICLE::IS_BIG_VEHICLE", "h->b", veh)
	s.big = ok_big and big == true
	for _, name in { "ENTITY::_GET_ENTITY_LOCAL_BOUNDING_BOX", "VEHICLE::_GET_VEHICLE_DIMENSIONS" } do
		buffer.fill(box_min, 0, 0)
		buffer.fill(box_max, 0, 0)
		local ok = call(name, "h,buf,buf->", veh, box_min, box_max)
		if ok then
			local lo_x = math.min(buffer.readf32(box_min, 0), buffer.readf32(box_max, 0))
			local hi_x = math.max(buffer.readf32(box_min, 0), buffer.readf32(box_max, 0))
			local lo_y = math.min(buffer.readf32(box_min, 4), buffer.readf32(box_max, 4))
			local hi_y = math.max(buffer.readf32(box_min, 4), buffer.readf32(box_max, 4))
			local hi_z = math.max(buffer.readf32(box_min, 8), buffer.readf32(box_max, 8))
			local back, top = -lo_y, hi_z
			local length, width = hi_y - lo_y, hi_x - lo_x
			if back - back == 0 and top - top == 0 and back > 0.2 and top > 0.2 and back < MAX_EXTENT and top < MAX_EXTENT then
				s.extra_back = math.max(0, back - CAR_BACK)
				s.extra_up = math.max(0, top - CAR_TOP)
				s.top = top
				if length - length == 0 and length > 0.4 and length < MAX_EXTENT then
					s.length = length
				end
				if width - width == 0 and width > 0.3 and width < MAX_EXTENT then
					s.width = width
				end
				break
			end
		end
	end
	s.family = classify_family()
end

local function burn_family(cfg): string
	local mode = cfg.burnout_zoom
	if mode == "close" or mode == "mid" or mode == "far" then
		return mode
	end
	return s.family
end

-- Collision moved the camera off the spot the shot was framed from (wx, wy, wz). Turn the lens
-- by the angle the car's middle moved, so the car keeps its place in the frame. Straight over
-- the car the heading means nothing, so the yaw correction fades out there.
local function reaim(wx: number, wy: number, wz: number)
	local dx, dy, dz = s.x - wx, s.y - wy, s.cz - wz
	if dx * dx + dy * dy + dz * dz < 1e-6 then
		return
	end
	local fx, fy, fz = Collision.focus()
	local wdx, wdy = fx - wx, fy - wy
	local cdx, cdy = fx - s.x, fy - s.y
	local wh, ch = math.sqrt(wdx * wdx + wdy * wdy), math.sqrt(cdx * cdx + cdy * cdy)
	local pitch_w = math.deg(math.atan2(fz - wz, math.max(wh, 1e-3)))
	local pitch_c = math.deg(math.atan2(fz - s.cz, math.max(ch, 1e-3)))
	s.pitch = math.clamp(s.pitch + pitch_c - pitch_w, -89, 89)
	local k = math.clamp((math.min(wh, ch) - 0.2) / 0.8, 0, 1)
	if k > 0 then
		local yaw_w = math.atan2(-wdx, wdy)
		local yaw_c = math.atan2(-cdx, cdy)
		s.view_yaw += math.deg(wrap_pi(yaw_c - yaw_w)) * k
	end
end

-- The burnout placement. `k` blends the chase camera onto a point beside the car, looking at
-- `aim_*`. Back and side are metres in the car's own frame.
local function blend_rig(k: number, fx: number, fy: number, rx: number, ry: number, back: number, side: number, height: number, aim_back: number, aim_side: number, aim_up: number, fov: number, want_x: number, want_y: number, want_z: number): (number, number, number)
	local bx = s.ax - fx * back + rx * side
	local by = s.ay - fy * back + ry * side
	local bz = s.az + height
	local tx = s.ax - fx * aim_back + rx * aim_side
	local ty = s.ay - fy * aim_back + ry * aim_side
	local tz = s.az + aim_up
	local dx, dy, dz = tx - bx, ty - by, tz - bz
	local horiz = math.sqrt(dx * dx + dy * dy)
	local rig_yaw = math.deg(math.atan2(-dx, dy))
	local rig_pitch = math.deg(math.atan2(dz, math.max(horiz, 1e-3)))
	want_x += (bx - want_x) * k
	want_y += (by - want_y) * k
	want_z += (bz - want_z) * k
	s.pitch += (rig_pitch - s.pitch) * k
	s.view_yaw += wrap_pi(math.rad(rig_yaw - s.view_yaw)) * k * (180 / math.pi)
	s.fov += (fov - s.fov) * k
	s.roll *= 1 - k
	return want_x, want_y, want_z
end

-- Keep collision adjustments out of the player's orbit. Reapplying the corrected
-- lens angle as input would move the camera again every time it touched a wall.
local function orbit_angles(): (number, number)
	return (s.yaw or 0) + s.orbit + s.flip * math.pi, s.pitch_now + math.deg(s.car_pitch) * SLOPE_LOOK + s.look_pitch
end

-- Pose from the vehicle position and forward vector, smoothed over time.
local function solve_pose(dt: number, ctx, cfg)
	local focusing = ctx.focus == true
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
			-- Fall with the road at the usual rate. A rise is followed faster, so a bump does
			-- not leave the camera inside the car for a frame.
			local height_rate = if ctx.pz > s.az then HEIGHT_RISE else HEIGHT_RATE
			s.az = approach(s.az, ctx.pz, height_rate, span)
			s.since_move = 0
		else
			-- Bridge sparse position updates, then bring the entire pivot back
			-- to the vehicle. A stale forward offset is most visible side-on.
			if s.since_move <= MAX_PREDICTION then
				local speed = math.sqrt(s.vel_x ^ 2 + s.vel_y ^ 2 + s.vel_z ^ 2)
				local remaining = MAX_LEAD / math.max(speed, 1) - (s.since_move - dt)
				local step = math.clamp(remaining, 0, dt)
				s.ax += s.vel_x * step
				s.ay += s.vel_y * step
				s.az += s.vel_z * step
			else
				s.ax = approach(s.ax, ctx.px, ORBIT_RATE, dt)
				s.ay = approach(s.ay, ctx.py, ORBIT_RATE, dt)
				s.az = approach(s.az, ctx.pz, HEIGHT_RATE, dt)
			end
			if s.since_move > STILL_TIME then
				s.speed = approach(s.speed, 0, 8.0, dt)
				s.vel_x, s.vel_y, s.vel_z = 0, 0, 0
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
	-- Gas takes the shot back even if the car is still rolling backward.
	if s.reversing and ctx.gas == true then
		s.reversing = false
		s.rev_t = 0
		s.fwd_t = 0
	end

	-- Hold RS while stopped or rolling forward and this is the reverse shot, on every preset.
	-- While actually backing up the slow reverse flip stays in charge.
	local rs_held = ctx.rear_button == true
	local rs_released = s.rs_down and not rs_held
	s.rs_down = rs_held
	if rs_released then
		s.gp_center_time = 0
	end
	local was_behind = s.behind
	s.behind = rs_held and s.speed >= -0.4 and not ctx.boat and ctx.menu ~= true and ctx.focus ~= true
	if was_behind ~= s.behind then
		s.look, s.orbit, s.look_pitch = 0, 0, 0
	end
	if s.behind then
		-- A previous automatic flip can still be latched when parked.
		s.reversing = false
		s.rev_t = 0
		s.fwd_t = 0
		s.flip = 0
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
	s.zoom_now = burn_family(cfg)
	-- Speed, nitro and drift. A drift moves the follow target toward the travel direction and
	-- loosens the follow, so the car turns inside the frame.
	-- Focus hands the screen to the game. While that flag is still up, reverse, drift
	-- and the 360 stay off so a leftover shot does not swing as the view comes back.
	if focusing then
		s.behind = false
	end
	local dyn = Dynamics.update(dt, ctx, cfg, s.drunk_ok, s.reversing)
	local follow_yaw = if focusing then target_yaw else target_yaw + dyn.drift_yaw
	-- A 360 turns the nose faster than a chase cam can follow. Stay with the path so the car
	-- spins in the shot instead of the whole picture hitching after it.
	if not focusing and dyn.spin > 0.001 then
		follow_yaw = wrap_pi(follow_yaw + wrap_pi(dyn.travel_yaw - follow_yaw) * dyn.spin)
	end
	if s.yaw == nil or snapped then
		s.yaw = target_yaw
		s.z = s.az + s.height + s.extra_up
		s.flip = if cfg.cam_reverse_flip and s.reversing and not ctx.boat then 1.0 else 0.0
		s.reverse_view = not s.behind and (s.vel_x * fx + s.vel_y * fy < -0.8 or s.speed < -0.8 or s.reversing or s.flip > 0.04)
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
		local height_rate = if base > (s.z :: number) then HEIGHT_RISE else HEIGHT_RATE
		s.z = approach(s.z :: number, base, height_rate, dt)
		local look_x, look_y = look_axes()
		local looking_now = look_x ~= 0 or look_y ~= 0
		-- Look stays in charge. Reverse waits until the player lets go and the shot is centred.
		local look_busy = looking_now or math.abs(s.look) > math.rad(10) or math.abs(s.look_pitch) > 5
		local flip_goal = if focusing then s.flip elseif cfg.cam_reverse_flip and s.reversing and not ctx.boat and not look_busy then 1.0 else 0.0
		s.flip = approach(s.flip, flip_goal, if flip_goal > s.flip then FLIP_RATE else FLIP_BACK, dt)
	end

	local was_reverse_view = s.reverse_view
	-- Backing up starts before the reverse shot. Ignore the game's reverse swing from the first roll back.
	local along = s.vel_x * fx + s.vel_y * fy
	s.reverse_view = not s.behind and (along < -0.8 or s.speed < -0.8 or s.reversing or s.flip > 0.04)
	if was_reverse_view and not s.reverse_view and not s.rs_down then
		-- The hidden camera may still be swinging home from the game's reverse view.
		s.gp_center_time = 0
	end

	update_look(dt, cfg, target_yaw, ctx.menu == true, rs_released, ctx.gas == true or ctx.brake == true)
	-- Gas brings the chase shot home, including any look left over from reverse.
	-- A look the player chose stays until they move the camera again.
	if not focusing and ctx.gas == true and not s.behind and (was_reverse_view or s.flip > 0.02) and math.abs(s.look) < math.rad(8) then
		local look_x, look_y = look_axes()
		if look_x == 0 and look_y == 0 then
			s.look = approach(s.look, 0, FLIP_BACK, dt)
			s.look_pitch = approach(s.look_pitch, 0, FLIP_BACK, dt)
			if math.abs(s.look) < 0.002 then
				s.look = 0
			end
			if math.abs(s.look_pitch) < 0.05 then
				s.look_pitch = 0
			end
		end
	end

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

	-- Backing up eases the camera around the car. RS does not: the rear view is fully there,
	-- or fully gone, on the frame the button changes.
	-- The camera sits behind the car along the road's slope, so a hill lifts or drops it
	-- instead of leaving it at a fixed world height.
	local facing = if s.behind then 1.0 else s.flip
	local view_yaw = (s.yaw :: number) + facing * math.pi + s.orbit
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
	local want_z = (s.z :: number) + hill_lift + s.climb_lift - s.dip + lift + dyn.lift
	if not s.behind and math.abs(s.look_pitch) > 0.001 then
		-- Tilt the boom around the same point collision uses. Preserve the
		-- preset's radius, even when the player looks up from a low camera.
		local pivot = s.az + Collision.focus_height(s.top)
		local dz = want_z - pivot
		local radius = math.sqrt(dist * dist + dz * dz)
		local floor = math.asin(math.clamp((s.az + 0.3 - pivot) / radius, -1, 1))
		local base = math.atan2(dz, dist)
		local elevation = math.clamp(base - math.rad(s.look_pitch), math.min(base, floor), math.max(base, math.rad(80)))
		-- Stop the lens with the boom. Otherwise looking up at ground level
		-- loses the car and builds a dead stretch when the stick reverses.
		s.look_pitch = math.deg(base - elevation)
		dist = radius * math.cos(elevation)
		want_z = pivot + radius * math.sin(elevation)
	end
	local want_x = s.ax - look_x * dist + right_x * side
	local want_y = s.ay - look_y * dist + right_y * side
	s.pitch = s.pitch_now + math.deg(s.car_pitch) * SLOPE_LOOK + s.look_pitch + pitch_off + dyn.pitch
	s.view_yaw = math.deg(wrap_pi(view_yaw)) + yaw_off + dyn.yaw
	s.fov = math.min(MAX_FOV, s.fov_now + fov_off + dyn.fov)
	s.roll = roll + dyn.roll

	-- Ease the 360 shot in and out at the same rate as the burnout, so a drift, a spin and the
	-- chase cam hand off without a pop. The side is chosen as the shot comes in and then held,
	-- so a full rotation does not throw the camera to the other flank halfway round.
	local want_spin = if focusing then 0 elseif dyn.spin > 0.45 then 1 else 0
	s.spin_k = approach(s.spin_k, want_spin, if want_spin > s.spin_k then SPIN_CAM_IN else SPIN_CAM_OUT, dt)
	if s.spin_k < 0.3 and math.abs(dyn.yaw_rate) > math.rad(40) then
		-- Positive yaw rate is a left turn. A right drift (negative rate) keeps the camera on the right.
		s.spin_sign = if dyn.yaw_rate < 0 then 1 else -1
	end
	if s.spin_k > 0.001 then
		local nlen = math.sqrt(ctx.fx * ctx.fx + ctx.fy * ctx.fy)
		local nfx, nfy = if nlen > 1e-4 then ctx.fx / nlen else 0, if nlen > 1e-4 then ctx.fy / nlen else 1
		local nrx, nry = nfy, -nfx
		local k = s.spin_k * s.spin_k * (3 - 2 * s.spin_k)
		local rig = BURN_RIG[burn_family(cfg)]
		want_x, want_y, want_z = blend_rig(k, nfx, nfy, nrx, nry, rig.spin_back, s.spin_sign * rig.spin_side, rig.spin_height, 0, 0, rig.spin_aim, rig.spin_fov, want_x, want_y, want_z)
	end

	local both = not focusing and ctx.gas == true and ctx.brake == true and not ctx.boat and math.abs(s.speed) < BURNOUT_SPEED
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
		-- A burnout with the stick held left or right is the 360. Right (positive) keeps the
		-- camera on the car's right. Left mirrors it. No stick stays on the low tire shot.
		local function axis(name: string): number
			local input = vise.input
			if input == nil or input.pad_axis == nil then
				return 0
			end
			local ok, v = pcall(input.pad_axis, name)
			if ok and type(v) == "number" then
				return v
			end
			return 0
		end
		local lx, rx_axis = axis("LX"), axis("RX")
		local stick = if math.abs(lx) >= math.abs(rx_axis) then lx else rx_axis
		local held = math.abs(stick) > 0.4
		if held then
			s.burn_sign = approach(s.burn_sign, if stick > 0 then 1 else -1, BURNOUT_IN, dt)
		end
		s.burn_spin = approach(s.burn_spin, if held then 1 else 0, if held then SPIN_CAM_IN else SPIN_CAM_OUT, dt)
		local u = s.burn_spin
		local rig = BURN_RIG[burn_family(cfg)]
		local back = rig.back + (rig.spin_back - rig.back) * u
		local flank = rig.side + (rig.spin_side - rig.side) * u
		local side_sign = if u > 0.02 then s.burn_sign else 1
		local height = rig.height + (rig.spin_height - rig.height) * u
		local aim_back = rig.aim_back * (1 - u)
		local aim_side = rig.aim_side * (1 - u) * side_sign
		local aim_up = rig.aim_up + (rig.spin_aim - rig.aim_up) * u
		local fov = rig.fov + (rig.spin_fov - rig.fov) * u
		local k = s.burnout * s.burnout * (3 - 2 * s.burnout)
		want_x, want_y, want_z = blend_rig(k, fx, fy, rx, ry, back, flank * side_sign, height, aim_back, aim_side, aim_up, fov, want_x, want_y, want_z)
	end
	-- Collision runs on the finished pose, so the low burnout shot still stays out of walls.
	s.x, s.y, s.cz = Collision.solve(dt, ctx, cfg, s.ax, s.ay, s.az, s.top, want_x, want_y, want_z)
	reaim(want_x, want_y, want_z)
end

local function stop_return_blend()
	s.blend_t = 0.0
	s.blend_dur = 0.0
end

-- VISE reports radians. A pitch past a right angle, a roll past a right angle, or a
-- heading past a full turn can only be degrees.
local function angles_to_deg(pitch: number, roll: number, yaw: number): (number, number, number)
	local degrees = math.abs(pitch) > math.pi / 2 + 0.2
		or math.abs(roll) > math.pi / 2 + 0.2
		or math.abs(yaw) > 2 * math.pi + 0.1
	if degrees then
		return pitch, roll, yaw
	end
	return math.deg(pitch), math.deg(roll), math.deg(yaw)
end

local function fov_to_deg(fov: number): number
	if fov > 0 and fov < 3.2 then
		return math.deg(fov)
	end
	return fov
end

-- The camera currently on screen. Vanilla may be the gameplay, phone, aim, shop or
-- cinematic camera, so the final rendered pose is the one the player is looking through.
local function rendered_pose(): (boolean, number, number, number, number, number, number, number)
	local ok_c, x, y, z = call("CAMERA::GET_FINAL_RENDERED_CAM_COORD", "->v3")
	local ok_r, pitch, roll, yaw = call("CAMERA::GET_FINAL_RENDERED_CAM_ROT", "i32->v3", ROT_ORDER)
	local ok_f, fov = call("CAMERA::GET_FINAL_RENDERED_CAM_FOV", "->f32")
	if not (ok_c and ok_r and ok_f) then
		return false, 0, 0, 0, 0, 0, 0, 50
	end
	if type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" then
		return false, 0, 0, 0, 0, 0, 0, 50
	end
	if type(pitch) ~= "number" or type(yaw) ~= "number" or type(fov) ~= "number" then
		return false, 0, 0, 0, 0, 0, 0, 50
	end
	if x ~= x or y ~= y or z ~= z or pitch ~= pitch or yaw ~= yaw or fov ~= fov then
		return false, 0, 0, 0, 0, 0, 0, 50
	end
	if type(roll) ~= "number" or roll ~= roll then
		roll = 0
	end
	local pitch_d, roll_d, yaw_d = angles_to_deg(pitch, roll, yaw)
	return true, x, y, z, pitch_d, roll_d, yaw_d, fov_to_deg(fov)
end

local function car_axes(ctx): (number, number, number, number, number)
	local fx, fy = ctx.fx, ctx.fy
	local len = math.sqrt(fx * fx + fy * fy)
	if len < 1e-4 then
		fx, fy = 0.0, 1.0
	else
		fx, fy = fx / len, fy / len
	end
	return fx, fy, fy, -fx, math.deg(math.atan2(-fx, fy))
end

-- Remember the vanilla shot in the car's frame, then take the screen on that same pose.
local function begin_return_blend(ctx, ease_ms: number): boolean
	local ok, x, y, z, pitch, roll, yaw, fov = rendered_pose()
	if not ok then
		stop_return_blend()
		return false
	end
	local fx, fy, rx, ry, car_yaw = car_axes(ctx)
	local dx, dy = x - ctx.px, y - ctx.py
	s.from_lx = dx * rx + dy * ry
	s.from_ly = dx * fx + dy * fy
	s.from_lz = z - ctx.pz
	s.from_yaw = (yaw - car_yaw + 180) % 360 - 180
	s.from_pitch = pitch
	s.from_roll = roll
	s.from_fov = fov
	s.blend_t = 0.0
	s.blend_dur = math.max(ease_ms, 1) / 1000
	return true
end

local function return_blend_pose(ctx): (number, number, number, number, number, number, number)
	local fx, fy, rx, ry, car_yaw = car_axes(ctx)
	local from_x = ctx.px + rx * s.from_lx + fx * s.from_ly
	local from_y = ctx.py + ry * s.from_lx + fy * s.from_ly
	local from_z = ctx.pz + s.from_lz
	local from_yaw = car_yaw + s.from_yaw
	local k = if s.blend_dur > 0 then smoothstep(s.blend_t / s.blend_dur) else 1
	return from_x + (s.x - from_x) * k,
		from_y + (s.y - from_y) * k,
		from_z + (s.cz - from_z) * k,
		s.from_pitch + (s.pitch - s.from_pitch) * k,
		s.from_roll + (s.roll - s.from_roll) * k,
		lerp_deg(from_yaw, s.view_yaw, k),
		s.from_fov + (s.fov - s.from_fov) * k
end

-- Place the camera in the world every tick. Attaching it to the vehicle made the whole
-- driving picture smear, so the camera stays free and DETACH_CAM clears any leftover attach
-- from a hot reload. ("i32->" and "i32,v3,b->", verified.)
local function write_pose(x: number, y: number, z: number, pitch: number, roll: number, yaw: number, fov: number)
	local cam = s.cam :: number
	if s.needs_detach then
		call("CAMERA::DETACH_CAM", "i32->", cam)
		s.needs_detach = false
	end
	call("CAMERA::SET_CAM_COORD", "i32,v3,b->", cam, x, y, z, false)
	call("CAMERA::SET_CAM_ROT", "i32,v3,i32,b->", cam, math.rad(pitch), math.rad(roll), math.rad(yaw), ROT_ORDER, false)
	call("CAMERA::SET_CAM_FOV", "i32,f32->", cam, fov)
	-- A fat near plane slices the car on every view except the long cinematic lens.
	call("CAMERA::SET_CAM_NEAR_CLIP", "i32,f32->", cam, NEAR_CLIP)
	if not s.blur_cleared then
		call("CAMERA::SET_CAM_MOTION_BLUR_STRENGTH", "i32,f32->", cam, 0.0)
		s.blur_cleared = true
	end
end

local function apply_pose()
	write_pose(s.x, s.y, s.cz, s.pitch, s.roll, s.view_yaw, s.fov)
end

local function apply_return_blend(ctx, dt: number, first: boolean)
	if not first then
		s.blend_t += dt
	end
	write_pose(return_blend_pose(ctx))
	if s.blend_t >= s.blend_dur then
		stop_return_blend()
		s.gp_skip = GP_RESET_SKIP
		apply_pose()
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
	s.blur_cleared = false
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
		s.blur_cleared = false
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

function Camera.handle(): number?
	return s.cam
end

-- Releases the camera right away (restore_all, script removal).
function Camera.shutdown()
	destroy_now()
	reset_motion()
	s.desired = false
end

-- A cutscene or scripted scene has the screen. Drops the camera at once and keeps `desired`,
-- so the view comes back after the scene. foreign: another script's camera is on screen.
-- RENDER_SCRIPT_CAMS false would cut that camera off too, so it is left alone.
function Camera.yield_to_scene(foreign: boolean)
	if s.rendering and not foreign then
		render(false, 0)
	end
	s.rendering = false
	destroy_now()
	reset_motion()
end

-- ctx: in_vehicle, px, py, pz, fx, fy, clock. cfg: Config.values.
-- suspended: combat has the view. ease_ms: ease for a suspend change made this tick, or nil.
-- A return from vanilla uses that ease as the glide from the camera on screen.
function Camera.tick(dt: number, ctx, cfg, suspended: boolean, ease_ms: number?)
	clock = ctx.clock
	if s.destroy_at ~= nil and ctx.clock >= s.destroy_at then
		destroy_now()
	end

	if not ctx.in_vehicle or not cfg.cam_enabled then
		if s.cam ~= nil and s.destroy_at == nil then
			if s.rendering then
				render(false, USER_BLEND_MS)
			end
			s.destroy_at = ctx.clock + USER_BLEND_MS / 1000 + 0.1
		end
		reset_motion()
		hold_detail(nil, false)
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
			hold_detail(nil, false)
			return
		end
		if not create(cfg) then
			s.desired = false
			hold_detail(nil, false)
			return
		end
	end
	s.destroy_at = nil

	local should = s.desired and not suspended
	if should and not s.rendering then
		-- Leaving vanilla: match the shot on screen, then glide to ViceCam.
		local ms = ease_ms or USER_BLEND_MS
		if ms > 0 and begin_return_blend(ctx, ms) then
			apply_return_blend(ctx, dt, true)
			render(true, 0)
			s.settled_at = clock + ms / 1000 + 0.1
		else
			stop_return_blend()
			apply_pose()
			render(true, ms)
		end
	elseif not should and s.rendering then
		stop_return_blend()
		apply_pose()
		render(false, ease_ms or USER_BLEND_MS)
	elseif should and s.blend_dur > 0 then
		apply_return_blend(ctx, dt, false)
	else
		stop_return_blend()
		apply_pose()
	end
	hold_detail(ctx.veh, s.rendering, ctx)
end

function Camera.status(): string
	if s.cam == nil then
		return if s.desired then "wanted (no camera)" else "off"
	end
	if s.rendering then
		local drunk = if s.drunk > 0.01 then string.format(", drunk %.0f%%", s.drunk * 100) else ""
		local burn = if s.burnout > 0.2 then ", burnout " .. s.zoom_now else ""
		local label = if s.behind then "ViceCam view (behind)" elseif s.reversing then "ViceCam view (reverse)" else "ViceCam view"
		local center = if s.ac_mode == "off" then ", center off" elseif s.ac_mode == "1.5" then ", center 1.5 s" else ", center console"
		return label .. drunk .. burn .. center
	end
	return if s.desired then "suspended" else "idle"
end

return Camera
