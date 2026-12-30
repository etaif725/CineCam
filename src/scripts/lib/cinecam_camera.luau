--!nonstrict
-- CineCam driving camera (Vanilla close look by default): a scripted camera that floats behind and above the
-- vehicle like a drone and follows a smoothed heading. Backing up keeps that preset shot.
--
-- Rendering is owned here. Callers say whether the player wants the view (`desired`) and
-- whether combat has suspended it. Leaving a vanilla camera starts on the shot already on
-- screen and glides to CineCam. Handing the screen back uses the same glide toward the
-- game camera, so a drive-by leaves as smoothly as it returns. The game handles the Focus entry blend.

local Config = require("cinecam_config")
local Dynamics = require("cinecam_dynamics")
local Collision = require("cinecam_collision")
local Scenarios = require("cinecam_scenarios")
local Vehicles = require("cinecam_vehicles")
local Presets = require("cinecam_presets")
local Vanilla = require("cinecam_vanilla")
local Flight = require("cinecam_flight")
local Cinema = require("cinecam_cinema")
local Director = require("cinecam_director")
local Crash = require("cinecam_crash")
local Catch = require("cinecam_catch")

local Camera = {}

local CAM_HASH = vise.joaat("DEFAULT_SCRIPTED_CAMERA")
local ROT_ORDER = 2 -- ZYX, angles in radians on 1.0.2.1
local LEAVE_VEHICLE_MS = 250
local SNAP_DISTANCE = 30.0 -- metres moved in one tick that count as a teleport
local REVERSE_SPEED = 2.2 -- m/s along the car's forward axis
local REVERSE_HOLD = 1.0 -- seconds of backing up before the camera swings to the front
local FORWARD_SPEED = 1.0 -- m/s: once the car is rolling forward again, the reverse shot lets go
local FORWARD_HOLD = 0.12 -- seconds of forward travel before the camera starts coming back
-- Hold RS and the rear view is on that same frame, forward or backward. It does
-- not swing around the car. The automatic reverse flip waits until RS is released.
local INPUT_LOOK_LR = 0xA987235F
local INPUT_LOOK_UD = 0xD2047988
local LOOK_PITCH_MAX = 40
local FLIP_RATE = 0.9 -- the reverse swing, slow enough that a tap of reverse does not whip the view
local FLIP_BACK = 1.8 -- coming home when gas is pressed, without snapping the shot
local HEADING_RATE = 9.0 -- heading follows the car, without copying every small twitch
local TWO_WHEEL_HEADING = 7.5 -- bikes, scooters and bicycles: heading still ignores a tiny bar twitch
local TWO_WHEEL_FOLLOW = 4.6 -- chase yaw rate: the rider leads, then the lens comes round
local TWO_WHEEL_CATCH = 11.0 -- a hard turn tightens so the boom does not swing wide into a wall
local TWO_WHEEL_LAG_LOOSE = math.rad(7.0) -- lag that still follows at the loose rate
local TWO_WHEEL_LAG_TIGHT = math.rad(18.0) -- lag that follows at the catch rate
local TWO_WHEEL_TRAVEL = 1.6 -- m/s: from here the shot follows the path the bike is riding
local TWO_WHEEL_ROLL_SHARE = 0.22 -- share of the bike's lean the horizon takes
local TWO_WHEEL_ROLL_MAX = 7.0 -- degrees
local TWO_WHEEL_ROLL_RATE = 3.2 -- the horizon leans after the bike, not with it
local YAW_CATCHUP = math.rad(72) -- extra camera turn allowed past the car's own turn, per second
local YAW_SETTLE = 3.4 -- after a turn, leftover lag eases home instead of stepping at a fixed rate
local YAW_STRAIGHT = math.rad(2) -- turning slower than this per second, the turn is over
local YAW_TURNING = math.rad(14) -- turning faster than this per second, the car is in a turn
local YAW_TURN_RATE = 8.0 -- how quickly the measured turn follows the car, so one late frame is no straight
local STILL_TIME = 0.25
local HEIGHT_RATE = 8.0 -- vertical follow, slow enough that a hill does not snap the shot
local HEIGHT_RISE = 16.0 -- a bump lifts the car faster than the follow, and the roof can reach the lens
-- Street chase only. Every other preset keeps its own height on a hill.
local RISE_KEY = "b:street_chase"
local RISE_LOOK = 14.0 -- metres ahead Street chase looks for a short bridge or ramp
local RISE_LIFT_MAX = 1.35 -- metres the lens rises before a short bridge or crest
local RISE_IN = 3.4
local RISE_OUT = 1.35
local CLIMB_LEAD = 0.12 -- seconds of climb speed fed forward, so the camera does not sink under the car
local HILL_CLEAR = 0.75 -- metres a chase lens keeps over the road behind the car on a descent
local HILL_CLEAR_MIN = 0.45 -- a preset set lower than HILL_CLEAR keeps at least this
local DESCENT_LIFT_MAX = 0.72 -- extra sightline over the roof, independent of speed and descent length
local CLIMB_LIFT = 0.16 -- small extra height on a continuous climb, as a share of distance
local CLIMB_CREST = 0.38 -- extra height as the slope eases, so the view clears the crest
local CLIMB_LIFT_OFFROAD = 0.08 -- dirt bikes: a smaller lift so rough ground does not park the camera over the bars
local CLIMB_HOLD_RATE = 1.6 -- how slowly the remembered climb slope falls, so a crest still counts
local CLIMB_LIFT_RATE = 1.5 -- how fast that extra height eases in and out
local SUSP_DIP = 0.12 -- metres the camera compresses when the nose first lifts
local SUSP_GAIN = 2.2
local SUSP_RECOVER = 3.2
local SLOPE_RATE = 3.4 -- how fast the camera leans with the road
local SLOPE_MAX = math.rad(28)
local ATTITUDE_RATE = 6.0 -- motorcycle wheelie and stoppie follow
local WHEELIE_IN = math.rad(12)
local WHEELIE_FULL = math.rad(28)
local WHEELIE_DROP = 0.48 -- metres the camera lowers on a full wheelie
local STOPPIE_LIFT = 0.62 -- metres the camera rises on a full front-wheel stop
local LOOK_RATE = 5.0 -- how fast distance, height, pitch and FOV glide to new values
local LOOK_EPSILON = 0.0006 -- radians a tick of hidden-camera movement must exceed to count as a move
local MKB_CENTER_IDLE = 1.5 -- MKB may follow a game return only after the mouse has been still this long
local LOOK_GRACE = 0.15 -- brief gaps in an orbit are not a request to recenter
local HOME_TRAVEL = math.rad(2) -- the hidden camera must head home this far before the shot follows
local HOME_TRAVEL_PITCH = 1.0 -- degrees
local HOME_NEAR = math.rad(1.5)
local HOME_RATE = 8.0
local HOME_SPEED = math.rad(240) -- fastest the shot may come home, per second
-- The game turns its hidden camera around for look-behind, and back on release. None of that
-- turn is the player's look. Use only changes in the game's relative look during the swing.
local SWING_TURN = math.rad(150) -- the hidden camera has gone around by here
local SWING_REAR = math.rad(120) -- further out than this it is still on the rear heading
local SWING_STILL = 0.3 -- seconds without movement that end the turn
local SWING_OUT_MAX = 1.5
local LOOK_CUT = math.rad(60) -- a step this large in one tick is a game cut, even mid-look
local REVERSE_SPIN = math.rad(60) -- a car turning faster than this is spinning, not backing up
-- Chase presets: gas and brake together for half a second
-- drops the camera to a low rear three-quarter shot of the tires and smoke.
-- Flying drone keeps its own shot.
local BURNOUT_HOLD = 0.5
local BURNOUT_IN = 2.0
local BURNOUT_OUT = 2.2
local SPIN_CAM_IN = 1.25 -- the 360 flank shot eases in slower than the burnout drop
local SPIN_CAM_OUT = 1.6
-- Optional roof 360. The camera holds a world station above the car's side and looks down
-- at the roof. The car may move inside ROOF_RADIUS of the spot where the shot began.
local ROOF_IN = 1.35
local ROOF_OUT = 1.7
local ROOF_BACK = 0.35
local ROOF_FOV = 58.0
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
-- The scripted camera's default near plane cuts through the car on the closer and wider views.
-- Cinematic chase sits far enough back on a long lens that the body never reaches it.
local NEAR_CLIP = 0.05
-- The game streams the world from the player. CineCam only writes the lens.
local FLIGHT_NEAR_CLIP = 0.22
local DRONE_BRIDGE_HOLD = 0.0 -- drones keep their stand-off under a deck. Only height changes
local RIDER_HELMET = 1.7 -- metres over a two-wheeler's origin a seated rider's head reaches
local DRONE_OPEN_FLOOR = 2.30 -- metres over the car: under signs, signal arms and most decks
local DRONE_BIKE_FLOOR = 2.00
local DRONE_DUCK_FLOOR = 1.85
local DRONE_HELMET_FLOOR = 1.70

-- Vehicle size: presets are tuned for a car whose origin sits about this far from its back
-- and its roof. Bigger vehicles (boats, buses, trucks) push the camera out by the difference,
-- so it frames them from outside instead of sitting inside the hull.
local CAR_BACK = 2.3
local CAR_TOP = 1.5
local CAR_WIDTH = 2.0
local CAR_LENGTH = 4.6
-- Close burnout and 360 sit beside the tires. Small bodies scale that rig so the shot
-- stays next to a bike, bicycle, quad or cart instead of a sedan-sized flank.
local SMALL_BURN = {
	motorcycle = true,
	offroad_motorcycle = true,
	bicycle = true,
	scooter = true,
	quad = true,
	cart = true,
}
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
local ground_z_buf, ground_n_buf = buffer.create(16), buffer.create(16)

local s = {
	cam = nil :: number?,
	rendering = false,
	desired = false,
	destroy_at = nil :: number?,
	yaw = nil :: number?,
	z = nil :: number?,
	flip = 0.0,
	behind = false, -- look-behind is held
	rear_hold = false, -- look-behind is down, including the chord wait
	keep_look = 0.0, -- the look to give back when look-behind is released
	keep_pitch = 0.0,
	swing_t = nil :: number?, -- seconds into the game's own look-behind turn, or nil
	swing_from = nil :: number?, -- hidden camera heading against the car when it started
	swing_still = 0.0,
	mouse = false, -- the last look came from the mouse
	behind_logs = 0,
	echo_at = -math.huge, -- clock of the last echoed gameplay getter
	looking_lr = false,
	looking_ud = false,
	rel_yaw = nil :: number?,
	rel_pitch = nil :: number?,
	look_pitch = 0.0, -- degrees of vertical look relative to the preset
	orbit = 0.0, -- look angle around the car, copied from the gameplay camera
	look = 0.0, -- look angle copied from the gameplay camera around the car
	look_src = "idle", -- game, held, or idle: last look while the menu was closed
	echo_logged = false, -- gameplay getters followed the script camera
	look_logged = false,
	look_probe = false, -- one driving tick of the hidden camera
	gp_still = 0.0, -- seconds the hidden camera has stayed put
	gp_pitch0 = nil :: number?, -- gameplay pitch when look tracking starts
	look_at = -math.huge, -- clock of the last stick or mouse input
	gp_follow = 0.0, -- 0..1 how much the hidden camera turns with the car on its own
	gp_world = nil :: number?, -- gameplay yaw in radians, used for free-look shots
	look_hold_release = false, -- ignore a still-reversed gameplay camera after look-behind
	echo_live = false, -- gameplay getters currently match the script camera
	framing = false,
	framing_adjusted = false,
	framing_echo_time = 0,
	framing_why = "", -- why Framing only yielded to the game
	home_yaw = 0.0, -- radians the hidden camera has travelled back toward the car
	home_pitch = 0.0, -- degrees
	home_out = 0.0, -- radians it has travelled away again
	homing = false, -- the game is bringing its camera home, and the shot follows
	homing_pitch = false,
	lod_check_at = 0.0,
	stream_at = -math.huge,
	stream_x = nil :: number?,
	stream_y = nil :: number?,
	stream_z = nil :: number?,
	input_mode = "controller",
	reverse_view = false, -- reverse flip is on, or still easing home
	car_pitch = 0.0, -- smoothed road pitch, radians, positive when the nose is up
	pitch_prev = 0.0,
	attitude = 0.0, -- motorcycle pitch minus the road, positive on a wheelie
	wheelie_z = 0.0, -- metres added to camera height for a wheelie or a stoppie
	dip = 0.0, -- suspension compression when a climb starts
	rise_lift = 0.0, -- extra Street chase height before a short bridge or ramp
	climb_lift = 0.0, -- extra height that lets the camera see over a rise
	climb_hold = 0.0, -- recent climb slope, so a crest can lift after a continuous hill
	burn_t = 0.0, -- seconds gas and brake have been held together
	burnout = 0.0, -- 0..1 how far the burnout shot has blended in
	burn_spin = 0.0, -- 0..1 blend from the tire shot into the held-stick 360
	burn_sign = 1.0, -- +1 camera on the right of the car, -1 on the left
	burn_ang = 0.8, -- radians from straight behind, positive on the car's right
	spin_k = 0.0, -- 0..1 blend into the 360 shot, eased like the burnout
	spin_sign = 1.0, -- +1 camera on the car's right (a right drift), -1 on the left
	roof_k = 0.0, -- 0..1 blend into the optional roof 360
	roof_hold = false, -- the roof station is still allowed to stay
	roof_lost = false, -- the car left the radius, so this spin stays on the chase
	roof_ax = 0.0, -- car position when the roof shot locked
	roof_ay = 0.0,
	roof_sx = 0.0, -- held camera station
	roof_sy = 0.0,
	roof_sz = 0.0,
	roof_radius = 4.5,
	gp_prev = nil :: number?, -- hidden gameplay camera yaw last tick
	gp_prev_pitch = nil :: number?, -- hidden gameplay camera pitch last tick
	car_prev = nil :: number?,
	ac_mode = "console", -- Console / Off / 1.5 s
	ac_logged = nil :: string?,
	last_gp_reset = -math.huge,
	veh = nil :: string?, -- the vehicle the size below belongs to
	pin_seen = nil :: string?, -- last pin used for body framing
	extra_back = 0.0, -- metres the vehicle reaches further back than a car
	extra_up = 0.0, -- metres it reaches higher than a car
	back = CAR_BACK, -- metres from the origin to the tail
	top = CAR_TOP, -- metres from the origin to the roof (or deck, or mast)
	bottom = -0.5, -- metres from the origin to the belly
	sized = false, -- the bounding box was read for this vehicle
	length = 0.0, -- metres nose to tail, from the bounding box
	width = 0.0,
	vclass = nil :: number?, -- GET_VEHICLE_CLASS, or nil when the native is missing
	vanilla_only = false,
	big = false, -- IS_BIG_VEHICLE
	bike = false, -- motorcycle, not a bicycle
	quad = false,
	bicycle = false,
	boat = false,
	rider_boat = false, -- motorboat, speedboat or jet ski: Rider close is the default view
	rider_bike = false, -- motorcycle: Rider far is the default view
	rider_scooter = false, -- electric scooter: Scooter is the default view
	heli = false,
	plane = false,
	family = "close", -- close, mid or far: which burnout zoom this vehicle uses
	zoom_now = "close", -- the zoom actually in use, after the family choice
	category = "vehicle.sedan", -- body label for this vehicle
	measured_category = nil :: string?, -- physical vehicle before camera overrides
	body = "sedan", -- catalog / native / class body
	model = nil :: any, -- GET_ENTITY_MODEL
	coil = false, -- actual vehicle, independent of the camera preset
	display = nil :: number?, -- GET_DISPLAY_NAME_FROM_VEHICLE_MODEL hash
	drunk_ok = false, -- the current vehicle is a car, motorbike, quad or bicycle
	drunk = 0.0, -- 0..1 how much of the drunk sway is applied (fades in and out)
	drunk_t = 0.0,
	roll = 0.0, -- degrees
	lean_roll = 0.0, -- degrees of horizon lean that trails a motorcycle or scooter
	drone_cover = 0.0, -- 0..1 how far a drone is into its bridge or tunnel hold
	drone_rest = 2.5, -- metres: the drone preset's own height over the car
	preset_veh = nil :: string?, -- the vehicle whose class default the presets last loaded
	far_draw = false, -- SET_FAR_DRAW_VEHICLES is on for the chopper
	lod_mul_veh = nil :: string?, -- vehicle given the chopper LOD multiplier
	coll_at = -math.huge, -- clock of the last collision streaming hint
	focus_x = nil :: number?, -- chopper streaming focus, eased after the lens
	focus_y = nil :: number?,
	focus_z = nil :: number?,
	focus_wx = nil :: number?, -- last SET_FOCUS_POS_AND_VEL write
	focus_wy = nil :: number?,
	focus_wz = nil :: number?,
	dist = 7.5, -- distance, height, pitch and FOV as currently shown (gliding to the settings)
	height = 1.9,
	pitch_now = -6.0,
	fov_now = 50.0,
	frame_key = nil :: string?, -- preset key, or "unsaved", that owns the framing seed
	movie = false,
	frame_distance = nil :: number?, -- saved pose used to frame pitch and pull-back
	frame_height = nil :: number?,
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
	chopper_z = nil :: number?,
	chopper_ease = false,
	chopper_home_at = -math.huge, -- when the default right side last looked clear
	chopper_cut_hold = -math.huge,
	canopy_x = nil :: number?,
	canopy_y = nil :: number?,
	canopy_ease = false,
	canopy_ax = nil :: number?,
	canopy_ay = nil :: number?,
	pitch = 0.0,
	view_yaw = 0.0,
	fov = 60.0,
	blur_cleared = false, -- a camera from an older build may still carry motion blur
	needs_detach = false, -- a hot-reloaded camera may still be attached to the car
	settled_at = 0.0, -- when the last render ease ends
	-- Leaving a vanilla camera, or handing the screen back: glide from the shot on screen.
	-- Both ends stay in the car's frame so a moving car does not leave the blend behind.
	blend_t = 0.0,
	blend_dur = 0.0,
	blend_out = false, -- true while gliding from CineCam to the game camera
	preset_glide = false,
	blend_arc = nil :: number?,
	blend_turn = nil :: number?,
	from_lx = 0.0,
	from_ly = 0.0,
	from_lz = 0.0,
	from_yaw = 0.0, -- degrees relative to the car
	from_pitch = 0.0,
	from_roll = 0.0,
	from_fov = 50.0,
	to_lx = 0.0,
	to_ly = 0.0,
	to_lz = 0.0,
	to_yaw = 0.0,
	to_pitch = 0.0,
	to_roll = 0.0,
	to_fov = 50.0,
	to_ok = false,
	stream_handed_back = false, -- leftover holds from an earlier CineCam build, given back once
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

-- Keep the same side of the vehicle when a moving destination crosses ±180°.
local function blend_yaw(a: number, b: number, k: number): number
	local previous = s.blend_turn or math.deg(s.blend_arc or 0)
	s.blend_turn = previous + ((b - a - previous + 180) % 360 - 180)
	return a + s.blend_turn * k
end

local function cam_exists(): boolean
	if s.cam == nil then
		return false
	end
	local ok, exists = call("CAMERA::DOES_CAM_EXIST", "i32->b", s.cam)
	return ok and exists == true
end

-- True only when CineCam's own camera is still alive and on screen. A destroyed
-- handle, or a camera the game has already replaced, is not ours to switch.
local function own_cam_rendering(): boolean
	if not cam_exists() then
		return false
	end
	local ok, on = call("CAMERA::IS_CAM_RENDERING", "i32->b", s.cam)
	if ok and type(on) == "boolean" then
		return on
	end
	return s.rendering
end

local clock = 0.0

local function input_mode(cfg): string
	local mode = if cfg.cam_input == "mkb" then "mkb" else "controller"
	s.input_mode = mode
	return mode
end

local function autocenter_mode(cfg): string
	-- MKB never invents a return. Game auto-center Off keeps the look. A game return waits for 1.5 s of still mouse.
	local mode = if input_mode(cfg) == "mkb" then "off" else cfg.cam_autocenter
	if mode ~= "off" and mode ~= "1.5" then
		mode = "console"
	end
	s.ac_mode = mode
	if s.ac_logged ~= mode then
		s.ac_logged = mode
		vise.log("cinecam: auto-center " .. mode)
	end
	return mode
end

local function render(on: boolean, ease_ms: number)
	local ms = math.max(0, math.floor(ease_ms + 0.5))
	-- SET_CAM on a destroyed handle can fault the game. Skip the switch too
	-- if our camera is already gone; the flag is cleared below either way.
	if cam_exists() then
		if not s.framing then
			-- The minimap turns with this camera while it renders, not with the hidden gameplay
			-- camera ("i32,b->", verified at 0x03CD64F0).
			call("CAMERA::SET_CAM_CONTROLS_MINI_MAP_HEADING", "i32,b->", s.cam, on)
		end
		call("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", on, ms > 0, ms, true, false, 0)
	end
	s.rendering = on
	s.settled_at = clock + ms / 1000 + 0.1
end


local function aerial_shot(key: string?): boolean
	return key == Flight.DRONE_KEY or key == Flight.DYN_KEY or key == Flight.CHOPPER_KEY
end

local function high_shot(key: string?): boolean
	return aerial_shot(key) or s.height > 6.0
end

-- Earlier CineCam builds held streaming focus, the HD area and the car LOD. Give those
-- holds back once, then leave the world streamer to the game.
local function hand_stream_back()
	if s.stream_handed_back then
		return
	end
	s.stream_handed_back = true
	call("STREAMING::CLEAR_FOCUS", "->")
	call("STREAMING::CLEAR_HD_AREA", "->")
	call("STREAMING::_CLEAR_FAR_DRAW_VEHICLES", "->")
	call("STREAMING::_UPDATE_SCRIPTED_STREAMING_FRUSTUM", "b,b,v3,v3,v3,f32->", false, false, s.x, s.y, s.cz, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, -1.0)
	vise.log("cinecam: world streaming stays with the game")
end

local function hold_detail(_veh, _on: boolean, _ctx, _no_stream: boolean?)
	hand_stream_back()
end

local function destroy_now()
	if s.cam ~= nil then
		if s.rendering then
			-- Only touch the global render switch if our camera is still
			-- positively on screen. The exit shot, a shop, or a cutscene
			-- may already own it, and RENDER_SCRIPT_CAMS false would cut
			-- that camera off too.
			if own_cam_rendering() then
				render(false, 0)
			end
			s.rendering = false
		end
		if cam_exists() then
			-- A shop can already own the screen. Release our minimap binding
			-- without switching off the game's entire script camera stack.
			if not s.framing then
				call("CAMERA::SET_CAM_CONTROLS_MINI_MAP_HEADING", "i32,b->", s.cam, false)
			end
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
	s.blend_out = false
	s.to_ok = false
end

-- Keep the vehicle sample paired with the last lens write, including glides.
-- This is live state only. Never restore a vehicle handle across reloads.
local written = {}
local framing_sample = {}

local function reset_motion(keep_write: boolean?)
	if not keep_write then table.clear(written) end
	s.preset_glide = false
	table.clear(framing_sample)
	s.yaw = nil
	s.gp_world = nil
	s.rel_yaw, s.rel_pitch = nil, nil
	s.echo_at, s.echo_live = -math.huge, false
	s.framing_adjusted = false
	s.z = nil
	s.flip = 0.0
	s.behind = false
	s.rear_hold = false
	s.keep_look, s.keep_pitch = 0.0, 0.0
	s.look_hold_release = false
	s.swing_t, s.swing_from, s.swing_still = nil, nil, 0.0
	s.look_pitch = 0.0
	s.orbit = 0.0
	s.look = 0.0
	s.look_src = "idle"
	s.look_logged = false
	s.look_probe = false
	s.reverse_view = false
	s.car_pitch = 0.0
	s.pitch_prev = 0.0
	s.attitude = 0.0
	s.wheelie_z = 0.0
	s.dip = 0.0
	s.rise_lift = 0.0
	s.climb_lift = 0.0
	s.climb_hold = 0.0
	s.burn_t = 0.0
	s.burnout = 0.0
	s.burn_spin = 0.0
	s.burn_sign = 1.0
	s.burn_ang = 0.8
	s.spin_k = 0.0
	s.spin_sign = 1.0
	s.roof_k = 0.0
	s.roof_hold = false
	s.roof_lost = false
	s.roof_ax, s.roof_ay = 0.0, 0.0
	s.roof_sx, s.roof_sy, s.roof_sz = 0.0, 0.0, 0.0
	s.roof_radius = 4.5
	s.gp_prev = nil
	s.gp_prev_pitch = nil
	s.gp_pitch0 = nil
	s.car_prev = nil
	s.gp_still = 0.0
	s.look_at = -math.huge
	s.gp_follow = 0.0
	s.home_yaw, s.home_pitch, s.home_out = 0.0, 0.0, 0.0
	s.homing, s.homing_pitch = false, false
	Collision.reset()
	Collision.clear_chopper_views()
	Flight.reset()
	Flight.reset_wander()
	s.chopper_home_at = -math.huge
	s.chopper_cut_hold = -math.huge
	Crash.reset()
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
	s.turn_rate = 0.0
	s.blend_t = 0.0
	s.blend_dur = 0.0
	s.blend_out = false
	s.to_ok = false
	s.frame_key = nil
	s.frame_distance = nil
	s.frame_height = nil
	Dynamics.reset()
	Cinema.reset()
	Director.reset()
	s.movie = false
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

local function rendered_yaw(): number?
	local ok, pitch, _, yaw = call("CAMERA::GET_FINAL_RENDERED_CAM_ROT", "i32->v3", ROT_ORDER)
	if not ok or type(yaw) ~= "number" or yaw - yaw ~= 0 then
		return nil
	end
	if type(pitch) ~= "number" or pitch - pitch ~= 0 then
		pitch = nil
	end
	local degrees = (pitch ~= nil and math.abs(pitch) > math.pi / 2 + 0.2)
		or (math.abs(yaw) > 2 * math.pi + 0.1 and (pitch == nil or math.abs(pitch) > math.pi / 2 + 0.2))
	if degrees then
		return math.rad(yaw)
	end
	return yaw
end

-- True when GET_GAMEPLAY_CAM_* is reporting the script camera on screen.
-- Copying that pose as look would feed CineCam its own steps.
local function gameplay_echo(): boolean
	if not s.rendering then
		return false
	end
	local ok_gc, gx, gy, gz = call("CAMERA::GET_GAMEPLAY_CAM_COORD", "->v3")
	local ok_rc, rx, ry, rz = call("CAMERA::GET_FINAL_RENDERED_CAM_COORD", "->v3")
	if not (ok_gc and ok_rc) or type(gx) ~= "number" or type(rx) ~= "number" then
		return false
	end
	if type(gy) ~= "number" or type(gz) ~= "number" or type(ry) ~= "number" or type(rz) ~= "number" then
		return false
	end
	local dx, dy, dz = gx - rx, gy - ry, gz - rz
	if dx * dx + dy * dy + dz * dz > 0.09 then
		return false
	end
	local gp_yaw, gp_pitch = gameplay_angles()
	local ok_r, pitch, _, yaw = call("CAMERA::GET_FINAL_RENDERED_CAM_ROT", "i32->v3", ROT_ORDER)
	if gp_yaw == nil or not ok_r or type(yaw) ~= "number" then
		return false
	end
	local yaw_r = yaw
	local pitch_r = if type(pitch) == "number" then pitch else nil
	if math.abs(yaw) > 2 * math.pi + 0.1 or (pitch_r ~= nil and math.abs(pitch_r) > math.pi / 2 + 0.2) then
		yaw_r = math.rad(yaw)
		if pitch_r ~= nil then
			pitch_r = math.rad(pitch_r)
		end
	end
	if math.abs(wrap_pi(gp_yaw - yaw_r)) > math.rad(2) then
		return false
	end
	if gp_pitch ~= nil and pitch_r ~= nil and math.abs(gp_pitch - pitch_r) > math.rad(2) then
		return false
	end
	return true
end

-- Enabled gameplay actions signal intent. Cinematic chase also needs the
-- physical stick when a scripted camera masks those actions.
local function look_action(hash: number): number
	local ok, value = call("PAD::GET_CONTROL_NORMAL", "i32,u32->f32", 0, hash)
	return if ok and type(value) == "number" then value else 0
end

local function pad_axis(name: string): number
	local input = vise.input
	if not input or not input.pad_axis then return 0 end
	local ok, v = pcall(input.pad_axis, name)
	return if ok and type(v) == "number" and v == v then math.clamp(v, -1, 1) else 0
end

local function look_input(): boolean
	return s.looking_lr or s.looking_ud
end

local function mouse_player(cfg): boolean
	return s.mouse or input_mode(cfg) == "mkb"
end

local function forget_home()
	s.home_yaw, s.home_pitch, s.home_out = 0, 0, 0
	s.homing, s.homing_pitch = false, false
end

local function clear_look()
	s.look, s.orbit, s.look_pitch = 0, 0, 0
	s.gp_world = nil
	s.rel_yaw, s.rel_pitch = nil, nil
	s.gp_still = 0
	s.look_hold_release = false
	forget_home()
end

-- Ease toward a smaller look, never past it and never faster than the cap.
local function ease_home(from: number, goal: number, cap: number, dt: number): number
	local step = (goal - from) * (1 - math.exp(-HOME_RATE * dt))
	return from + math.clamp(step, -cap * dt, cap * dt)
end

-- These are game camera angles, independent of the scripted lens on builds
-- that expose them. Missing or frozen samples contribute no motion.
local function relative_angle(name: string): number?
	local ok, degrees = call(name, "->f32")
	if ok and type(degrees) == "number" and math.abs(degrees) <= 360 then
		return math.rad(degrees)
	end
	return nil
end

local function pitch_change(pitch: number?, previous: number?): number
	if not s.looking_ud or pitch == nil or previous == nil then
		return 0
	end
	local change = math.deg(pitch - previous)
	return if math.abs(change) <= 15 then change else 0
end

local function relative_look(car_yaw: number, prev_yaw: number?, prev_pitch: number?, stick_dt: number?)
	local dyaw = if s.looking_lr and s.rel_yaw and prev_yaw then wrap_pi(s.rel_yaw - prev_yaw) else 0
	local dpitch = pitch_change(s.rel_pitch, prev_pitch)
	if math.abs(dyaw) > LOOK_CUT then
		dyaw = 0
	end
	-- Use one source per axis.
	if stick_dt and not s.mouse then
		if dyaw == 0 then dyaw = -s.rx * 2.4 * stick_dt end
		if dpitch == 0 then dpitch = math.deg(s.ry * 1.4 * stick_dt) end
	end
	if s.behind or s.rear_hold then
		s.gp_world = nil
		s.look = wrap_pi(s.look + dyaw)
	elseif dyaw ~= 0 and Flight.active(s.render_key) then
		s.gp_world = nil
		s.look = wrap_pi(s.look + dyaw)
	elseif dyaw ~= 0 then
		s.gp_world = wrap_pi((s.gp_world or ((s.yaw or car_yaw) + s.look)) + dyaw)
		s.look = wrap_pi(s.gp_world - car_yaw)
	end
	s.look_pitch = math.clamp(s.look_pitch + dpitch, -LOOK_PITCH_MAX, LOOK_PITCH_MAX)
	if dyaw ~= 0 or dpitch ~= 0 then
		s.gp_still, s.look_src = 0, "game"
	end
	s.orbit = s.look
end

-- Follows the game's own turn back after look-behind. True while it is still going.
local function swing_running(dt: number, gp_yaw: number?, prev_yaw: number?, car_yaw: number): boolean
	if s.swing_t == nil then
		return false
	end
	s.swing_t = (s.swing_t :: number) + dt
	local t = s.swing_t :: number
	if t >= SWING_OUT_MAX then
		s.swing_t = nil
		return true
	end
	if gp_yaw == nil then
		return true
	end
	local rel = wrap_pi(gp_yaw - car_yaw)
	if s.swing_from == nil then
		s.swing_from = if prev_yaw ~= nil then wrap_pi(prev_yaw - car_yaw) else rel
	end
	local moved = prev_yaw ~= nil and math.abs(wrap_pi(gp_yaw - prev_yaw)) > LOOK_EPSILON
	s.swing_still = if moved then 0 else s.swing_still + dt
	local around = math.abs(wrap_pi(rel - (s.swing_from :: number))) > SWING_TURN
	local parked = s.swing_still >= SWING_STILL and math.abs(rel) < SWING_REAR
	if around or parked then
		s.swing_t = nil
	end
	return true
end

local ECHO_HOME_SPEED = 3.0 -- m/s

local function boat_rider_view(): boolean
	return s.rider_boat and Vehicles.rider_preset(s.render_key)
end

-- Gameplay supplies a world heading during a horizontal look. Elevation
-- is relative to the fitted boom. At rest only a return may shrink the look.
local function update_look(dt: number, cfg, car_yaw: number, ctx_menu: boolean)
	local car_delta = if s.car_prev ~= nil then wrap_pi(car_yaw - (s.car_prev :: number)) else 0
	s.car_prev = car_yaw
	local mkb = input_mode(cfg) == "mkb"
	local mouse = mouse_player(cfg)
	if not s.rendering then
		clear_look()
		s.gp_prev, s.gp_prev_pitch, s.gp_pitch0 = nil, nil, nil
		return
	end

	-- A glide to or from the game camera passes right over it, and that is no echo.
	-- The getters can trail a fast lens by a frame. One miss must not feed CineCam its own steps.
	local echo = false
	if s.blend_dur <= 0 and not s.blend_out and clock >= s.settled_at then
		if gameplay_echo() then
			s.echo_at = clock
		end
		echo = clock - s.echo_at < 0.5
	end
	if echo and not s.echo_logged then
		s.echo_logged = true
		vise.log("cinecam: gameplay getters follow CineCam, checking relative game camera angles")
	end
	local gp_yaw, gp_pitch = gameplay_angles()
	local prev_yaw, prev_pitch = s.gp_prev, s.gp_prev_pitch
	s.echo_live = echo
	s.gp_prev = if echo then nil else gp_yaw
	s.gp_prev_pitch = if echo then nil else gp_pitch

	if not cfg.cam_look then
		clear_look()
		return
	end
	local prev_rel_yaw, prev_rel_pitch = s.rel_yaw, s.rel_pitch
	s.rel_yaw = relative_angle("CAMERA::GET_GAMEPLAY_CAM_RELATIVE_HEADING")
	s.rel_pitch = relative_angle("CAMERA::GET_GAMEPLAY_CAM_RELATIVE_PITCH")
	-- The menu owns the sticks while it is open. Blends keep sampling so look stays live.
	if ctx_menu then
		s.orbit = s.look
		return
	end
	local held = look_input()
	local recent = clock - s.look_at <= LOOK_GRACE
	if held then
		forget_home()
		s.look_at = clock
	end
	-- The rear swing and echoed world poses do not describe
	-- player movement. Only follow independent game camera changes.
	if s.behind or s.rear_hold or swing_running(dt, gp_yaw, prev_yaw, car_yaw) then
		relative_look(car_yaw, prev_rel_yaw, prev_rel_pitch)
		return
	end
	-- The first independent world sample after an echo is a new baseline.
	if echo or gp_yaw == nil or prev_yaw == nil then
		local stick = Cinema.active(s.render_key) and not mouse
		relative_look(car_yaw, prev_rel_yaw, prev_rel_pitch, if stick then dt else nil)
		-- Echoed cameras cannot report their own return to center. Release
		-- the world heading in the delayed boom's frame, without a cut.
		if stick and not held and not recent and not s.reverse_view
			and s.ac_mode ~= "off" and s.speed > ECHO_HOME_SPEED
			and (s.ac_mode ~= "1.5" or clock - s.look_at > MKB_CENTER_IDLE) then
			if s.gp_world ~= nil then
				s.look = wrap_pi(s.gp_world - (s.yaw or car_yaw))
				s.gp_world = nil
			end
			s.look = ease_home(s.look, 0, HOME_SPEED, dt)
			s.look_pitch = ease_home(s.look_pitch, 0, math.deg(HOME_SPEED), dt)
			s.orbit = s.look
		end
		return
	end
	-- Backing up swings the hidden gameplay camera. That swing is not player look. A mouse shot
	-- never swings in reverse, so it keeps following a return the game makes.
	if s.reverse_view and not mouse and not look_input() then
		s.orbit = s.look
		return
	end
	if not s.look_probe then
		s.look_probe = true
		vise.log(string.format("cinecam: look probe hidden=%.3f,%.3f", gp_yaw or 0, gp_pitch or 0))
	end
	-- The hidden camera's rest pitch is only a return signal. It is never
	-- the origin of a custom shot, even if the two pitches differ by 30°.
	if gp_pitch ~= nil and not held and not recent and math.abs(s.look_pitch) < 0.05 then
		s.gp_pitch0 = gp_pitch
	end
	local still = clock - s.look_at
	local moved = false
	-- After look-behind, the hidden camera can stay on the rear heading. Keep the look
	-- from before the press until that camera faces the car again.
	if s.look_hold_release then
		local rear_left = math.abs(wrap_pi(gp_yaw - car_yaw)) > math.rad(120)
		if not rear_left then
			s.look_hold_release = false
		elseif held then
			relative_look(car_yaw, prev_rel_yaw, prev_rel_pitch)
			return
		else
			s.orbit = s.look
			return
		end
	end
	if held then
		-- A reset, echo or vertical adjustment can leave the hidden view
		-- pointed elsewhere. Preserve the visible angle across that gap.
		if s.looking_lr then
			local dyaw = wrap_pi(gp_yaw - prev_yaw)
			local reset = recent and (math.abs(dyaw) > LOOK_CUT or
				(math.abs(dyaw) > math.rad(math.max(5, 300 * dt)) and math.abs(wrap_pi(gp_yaw - car_yaw)) < HOME_NEAR))
			if not reset and dyaw ~= 0 and Flight.active(s.render_key) then
				-- A flight shot trails the car on its own heading. The look turns from there.
				s.gp_world = nil
				s.look = wrap_pi(s.look + dyaw)
				moved = true
			elseif not reset and dyaw ~= 0 then
				-- The hidden camera can sit off the shot already on screen.
				-- Apply only the game's actual turn, from the visible boom.
				local from = (s.yaw or car_yaw) + s.look
				s.gp_world = wrap_pi((s.gp_world or from) + dyaw)
				s.look = wrap_pi(s.gp_world - car_yaw)
				moved = true
			end
		end
		local dpitch = pitch_change(gp_pitch, prev_pitch)
		if dpitch ~= 0 then
			s.look_pitch = math.clamp(s.look_pitch + dpitch, -LOOK_PITCH_MAX, LOOK_PITCH_MAX)
			moved = true
		end
	else
		local dyaw = wrap_pi(gp_yaw - prev_yaw)
		if s.ac_mode ~= "off" or mkb then
			local turning = math.abs(car_delta)
			if turning > 0.002 then
				if math.abs(dyaw - car_delta) < 0.3 * turning then
					s.gp_follow = approach(s.gp_follow, 1, 6.0, dt)
				elseif math.abs(dyaw) < 0.3 * turning then
					s.gp_follow = approach(s.gp_follow, 0, 6.0, dt)
				end
			end
			-- How far the hidden camera itself moved toward or away from the car this tick.
			local want = wrap_pi(gp_yaw - car_yaw)
			-- The hidden camera can finish its return and then sit still. The shot still comes home.
			-- A mouse look only follows a return the game really made. The car can also line up with
			-- a hidden camera that never moved, and with auto-center Off that is no return.
			if not mouse and math.abs(want) < HOME_NEAR and math.abs(s.look) > LOOK_EPSILON then
				s.homing = true
			end
			local home = math.abs(wrap_pi(prev_yaw + s.gp_follow * car_delta - car_yaw)) - math.abs(want)
			if home > LOOK_EPSILON then
				s.home_yaw += home
				s.home_out = 0
				if s.home_yaw >= HOME_TRAVEL or (math.abs(want) < HOME_NEAR and math.abs(s.look) < 2 * HOME_NEAR) then
					s.homing = true
				end
			elseif home < -LOOK_EPSILON then
				s.home_yaw = math.max(0, s.home_yaw + home)
				s.home_out -= home
				if s.home_out >= HOME_TRAVEL then
					s.homing, s.home_yaw = false, 0
				end
			end
			local want_pitch = 0.0
			if gp_pitch ~= nil and prev_pitch ~= nil and s.gp_pitch0 ~= nil then
				want_pitch = math.deg(gp_pitch - (s.gp_pitch0 :: number))
				if math.abs(want_pitch) < 1.5 and math.abs(s.look_pitch) > 0.2 then
					s.homing_pitch = true
				end
				local home_p = math.abs(math.deg(prev_pitch - (s.gp_pitch0 :: number))) - math.abs(want_pitch)
				if math.abs(home_p) > math.deg(LOOK_EPSILON) then
					s.home_pitch = math.max(0, s.home_pitch + home_p)
					s.homing_pitch = s.home_pitch >= HOME_TRAVEL_PITCH
				end
			end
			-- Keep sensing a return through the dead zone, but don't move
			-- the shot until the player actually finishes the gesture.
			if not recent and (not (mkb or s.ac_mode == "1.5") or still > MKB_CENTER_IDLE) then
				if s.homing and s.look ~= 0 then
					if s.gp_world ~= nil then
						-- Convert world look to the same delayed boom frame used by
						-- solve_pose. Car yaw can be several degrees ahead in a turn.
						s.look = wrap_pi(s.gp_world - (s.yaw or car_yaw))
						s.gp_world = nil
					end
					local goal = math.sign(s.look) * math.min(math.abs(s.look), math.abs(want))
					s.look = ease_home(s.look, goal, HOME_SPEED, dt)
					if math.abs(want) < HOME_NEAR and math.abs(s.look) < math.rad(0.2) then
						s.look = 0
					end
					moved = math.abs(goal - s.look) > LOOK_EPSILON
				end
				if s.homing_pitch and s.look_pitch ~= 0 then
					local goal = math.sign(s.look_pitch) * math.min(math.abs(s.look_pitch), math.abs(want_pitch))
					s.look_pitch = ease_home(s.look_pitch, goal, math.deg(HOME_SPEED), dt)
				end
			end
		end
	end

	if moved then
		s.gp_still = 0
		s.look_src = "game"
		if not s.look_logged then
			s.look_logged = true
			vise.log("cinecam: look game")
		end
	else
		s.gp_still += dt
		if s.gp_still >= 0.40 then
			s.look_src = "held"
		end
	end
	s.orbit = s.look
end

-- Burnout family follows the catalog body. Cars, sports, muscle and supers stay Close.
-- Size only lifts a mid hull that is clearly a bus or truck, so a sports car with a
-- wide or long bounding box cannot jump to the Far shot.
local function classify_family(body: string): string
	local family = Vehicles.family(body)
	if family == "mid" and (s.length >= 8.5 or s.top >= 3.2) then
		return "far"
	end
	return family
end

local function size_body(): string
	if s.big or s.length >= 6.8 or s.top >= 2.6 or s.width >= 2.7 then
		return "large"
	end
	if s.top >= 2.2 then
		return "van"
	end
	if s.length >= 5.5 or s.top >= 2.05 or s.width >= 2.35 or s.extra_back >= 0.7 or s.extra_up >= 0.5 then
		return "suv"
	end
	return "sedan"
end

-- Body order: boat, aircraft, quad, catalog scooter, bicycle, bike, catalog, class, then size.
-- The FAN-E and Boomazoom stay Electric scooter even when the game lists them as bikes.
-- The body never writes the chosen preset or its camera values.
local function classify_body(): string
	if s.boat then
		return "boat"
	end
	if s.heli or s.plane then
		return "aircraft"
	end
	if s.quad then
		return "quad"
	end
	local catalog = Vehicles.lookup(s.model)
	-- The game lists the FAN-E and Boomazoom with the bikes. Keep the scooter body.
	if catalog == "scooter" then
		return "scooter"
	end
	if s.bicycle then
		return "bicycle"
	end
	if s.bike then
		if catalog == "offroad_motorcycle" then
			return "offroad_motorcycle"
		end
		return "motorcycle"
	end
	if catalog ~= nil then
		return catalog
	end
	local from_class = Vehicles.body_from_class(s.vclass)
	if from_class ~= nil then
		if from_class == "sedan" and s.vclass == 18 then
			return size_body()
		end
		return from_class
	end
	return size_body()
end

-- Reads how far the vehicle reaches back and up from its origin (once per vehicle).
-- "h,buf,buf->" for both natives (verified on 1.0.2.1): two vectors, taken as min and max per
-- axis whichever order they come in.
local function measure_vehicle(veh: string?, boat: boolean?)
	local pinned = Scenarios.pinned()
	if veh == s.veh and pinned == s.pin_seen then
		return
	end
	s.veh = veh
	s.pin_seen = pinned
	s.extra_back, s.extra_up, s.back, s.top, s.bottom, s.sized = 0, 0, CAR_BACK, CAR_TOP, -0.5, false
	s.length, s.width, s.vclass, s.big, s.bike, s.family = 0, 0, nil, false, false, "close"
	s.car, s.quad, s.coil = false, false, false
	s.bicycle = false
	s.drunk_ok = false
	s.boat, s.heli, s.plane = boat == true, false, false
	s.rider_boat = false
	s.rider_bike = false
	s.rider_scooter = false
	s.category, s.body, s.model, s.display = "vehicle.sedan", "sedan", nil, nil
	s.measured_category = nil
	s.vanilla_only = false
	if veh == nil then
		return
	end
	-- Drunk cam is for cars and bikes only ("h->u64" model id, "u64->b" checks; verified).
	local ok_m, model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", veh)
	if ok_m and model ~= nil then
		s.model = model
		s.coil = Vehicles.name_for_model(model) == "raiden"
		local ok_car, is_car = call("VEHICLE::IS_THIS_MODEL_A_CAR", "u64->b", model)
		local ok_bike, is_bike = call("VEHICLE::IS_THIS_MODEL_A_BIKE", "u64->b", model)
		local ok_quad, is_quad = call("VEHICLE::IS_THIS_MODEL_A_QUADBIKE", "u64->b", model)
		local ok_bicycle, is_bicycle = call("VEHICLE::IS_THIS_MODEL_A_BICYCLE", "u64->b", model)
		s.bike = ok_bike and is_bike == true
		s.quad = ok_quad and is_quad == true
		s.bicycle = ok_bicycle and is_bicycle == true
		s.car = ok_car and is_car == true
		s.drunk_ok = s.car or s.bike or s.quad or s.bicycle
		local ok_boat, is_boat = call("VEHICLE::IS_THIS_MODEL_A_BOAT", "u64->b", model)
		s.boat = s.boat or (ok_boat and is_boat == true)
		local ok_heli, is_heli = call("VEHICLE::IS_THIS_MODEL_A_HELI", "u64->b", model)
		s.heli = ok_heli and is_heli == true
		local ok_plane, is_plane = call("VEHICLE::IS_THIS_MODEL_A_PLANE", "u64->b", model)
		s.plane = ok_plane and is_plane == true
		-- GTA VI returns the display-name hash, not a string.
		local ok_d, label = call("VEHICLE::GET_DISPLAY_NAME_FROM_VEHICLE_MODEL", "u64->u32", model)
		if ok_d and type(label) == "number" then
			s.display = label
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
			local lo_z = math.min(buffer.readf32(box_min, 8), buffer.readf32(box_max, 8))
			local hi_z = math.max(buffer.readf32(box_min, 8), buffer.readf32(box_max, 8))
			local back, top = -lo_y, hi_z
			local length, width = hi_y - lo_y, hi_x - lo_x
			if back - back == 0 and top - top == 0 and back > 0.2 and top > 0.2 and back < MAX_EXTENT and top < MAX_EXTENT then
				s.extra_back = math.max(0, back - CAR_BACK)
				s.extra_up = math.max(0, top - CAR_TOP)
				s.back = back
				s.top = top
				s.sized = true
				if lo_z - lo_z == 0 and lo_z > -MAX_EXTENT and lo_z < top then
					s.bottom = lo_z
				end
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
	-- Check the real vehicle before scenario pins or the shared aircraft body.
	s.vanilla_only = Vehicles.vanilla_only(s.model, s.vclass, s.plane, s.heli, s.big)
	local measured = classify_body()
	s.measured_category = Vehicles.category_id(measured)
	s.body = Vehicles.body_from_category(pinned) or measured
	s.rider_boat = Vehicles.rider_boat(s.model, s.body, if s.sized then s.length else nil, if s.sized then s.top else nil)
	s.rider_bike = Vehicles.rider_bike(s.body)
	s.rider_scooter = Vehicles.rider_scooter(s.body)
	s.boat = s.boat or s.body == "boat"
	s.heli = s.heli or s.body == "aircraft"
	s.bike = s.bike or s.body == "motorcycle" or s.body == "offroad_motorcycle" or s.body == "scooter"
	s.quad = s.quad or s.body == "quad"
	s.bicycle = s.bicycle or s.body == "bicycle"
	s.drunk_ok = s.drunk_ok or s.bike or s.quad or s.bicycle or (
		s.body ~= "boat" and s.body ~= "aircraft" and s.body ~= "large"
	)
	s.family = classify_family(s.body)
	s.category = Vehicles.category_id(s.body)
	Collision.note_body(s.body)
	vise.log(string.format(
		"cinecam: body %s class %s bike %s family %s big %s size %.2fx%.2fx%.2f",
		s.body,
		tostring(s.vclass),
		tostring(s.bike),
		s.family,
		tostring(s.big),
		s.length,
		s.width,
		s.top
	))
end

local function burn_family(cfg): string
	local family = s.family
	if family ~= "close" and family ~= "mid" and family ~= "far" then
		family = "close"
	end
	local choice = cfg["burnout_zoom_" .. family]
	if choice == "close" or choice == "mid" or choice == "far" then
		return choice
	end
	return family
end

local function vehicle_fit(seed_distance, seed_height)
	return {
		measured = s.sized,
		back = s.back, top = s.top, bottom = s.bottom,
		length = s.length, width = s.width,
		gap = Collision.gap(),
		extra_back = s.extra_back, extra_up = s.extra_up,
		rider = s.bike or s.quad or s.bicycle or s.boat,
		rider_boat = s.rider_boat == true,
		seed_distance = seed_distance, seed_height = seed_height,
	}
end

-- F2 can browse a different class. Never borrow the current model's box for it.
function Camera.diagram_fit(veh, category)
	if veh and veh == s.veh and category == s.category and s.sized and s.length > 0.4 then
		return vehicle_fit(nil, nil)
	end
	return nil
end

-- Adapted chase targets for the current body. The live preset values stay on Config.
-- Framing uses the saved pose. An unsaved look freezes that pose once, so the Height
-- slider still moves the camera up without rewriting pitch.
local function adapted_look(cfg): (number, number, number, number)
	-- The sample already includes this exact vehicle's dimensions.
	local measured = if s.previewing then Vanilla.pose(s.render_key) and not Presets.builtin_overrides()[s.render_key]
		else Presets.measured_stock()
	if measured then
		return math.max(cfg.cam_distance, s.back + Collision.gap()), cfg.cam_height, cfg.cam_pitch, cfg.cam_fov
	end
	local seed = if s.previewing then nil else Presets.current()
	local seed_distance = cfg.cam_distance
	local seed_height = cfg.cam_height
	if s.previewing then
		-- Frame the copied draft itself. Leave any unsaved live seed alone.
	elseif seed ~= nil and type(seed.values) == "table" then
		if type(seed.values.cam_distance) == "number" then
			seed_distance = seed.values.cam_distance
		end
		if type(seed.values.cam_height) == "number" then
			seed_height = seed.values.cam_height
		end
		s.frame_key = seed.key
		s.frame_distance = seed_distance
		s.frame_height = seed_height
	elseif s.frame_key ~= "unsaved" or type(s.frame_distance) ~= "number" or type(s.frame_height) ~= "number" then
		s.frame_key = "unsaved"
		s.frame_distance = cfg.cam_distance
		s.frame_height = cfg.cam_height
		seed_distance = s.frame_distance
		seed_height = s.frame_height
	else
		seed_distance = s.frame_distance
		seed_height = s.frame_height
	end
	return Vehicles.adapt_look(
		s.body,
		s.render_key,
		cfg.cam_distance,
		cfg.cam_height,
		cfg.cam_pitch,
		cfg.cam_fov,
		vehicle_fit(seed_distance, seed_height)
	)
end

local function chase_rig(cfg)
	local name = burn_family(cfg)
	local rig = BURN_RIG[name]
	local back, side, height = rig.back, rig.side, rig.height
	local aim_back, aim_side, aim_up = rig.aim_back, rig.aim_side, rig.aim_up
	local spin_back, spin_side, spin_height = rig.spin_back, rig.spin_side, rig.spin_height
	local spin_aim, fov, spin_fov = rig.spin_aim, rig.fov, rig.spin_fov
	if name == "close" and SMALL_BURN[s.body] then
		local width = if s.width > 0.3 then s.width else 0.9
		local length = if s.length > 0.4 then s.length else 2.7
		local sw = math.clamp(width / CAR_WIDTH, 0.45, 1.0)
		local sl = math.clamp(length / CAR_LENGTH, 0.50, 1.0)
		back *= sl
		side *= sw
		aim_back *= sl
		aim_side *= sw
		spin_back *= sl
		spin_side *= sw
	end
	-- Keep the tire shot beside this hull. A longer car, SUV or truck pushes the
	-- same family rig out instead of leaving the camera inside the body.
	local extra_back = math.clamp(s.extra_back, 0, 8)
	local extra_up = math.clamp(s.extra_up, 0, 4)
	local extra_side = 0.0
	if s.width > 2.0 then
		extra_side = math.clamp(s.width * 0.5 - 1.0, 0, 2.5)
	end
	return {
		back = back + extra_back,
		side = side + extra_side,
		height = height + extra_up * 0.4,
		aim_back = aim_back + extra_back * 0.35,
		aim_side = aim_side + extra_side * 0.25,
		aim_up = aim_up + extra_up * 0.2,
		fov = fov,
		spin_back = spin_back + extra_back,
		spin_side = spin_side + extra_side,
		spin_height = spin_height + extra_up * 0.4,
		spin_aim = spin_aim + extra_up * 0.2,
		spin_fov = spin_fov,
	}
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

-- Side, radius and lift for the roof 360. Bigger bodies stand the camera farther out.
local function roof_rig(cfg): (number, number, number)
	local name = burn_family(cfg)
	local side = if name == "far" then 12.4 elseif name == "mid" then 10.6 else 9.0
	local radius = if name == "far" then 6.4 elseif name == "mid" then 5.4 else 4.5
	local lift = if name == "far" then 2.15 elseif name == "mid" then 1.90 else 1.70
	local extra = math.clamp(s.extra_back, 0, 8)
	return side + extra, radius + extra * 0.35, lift + math.clamp(s.extra_up, 0, 4) * 0.25
end

-- Blend the chase pose onto a held world station, looking at the roof.
local function blend_hold(k: number, sx: number, sy: number, sz: number, tx: number, ty: number, tz: number, fov: number, want_x: number, want_y: number, want_z: number): (number, number, number)
	local dx, dy, dz = tx - sx, ty - sy, tz - sz
	local horiz = math.sqrt(dx * dx + dy * dy)
	local rig_yaw = math.deg(math.atan2(-dx, dy))
	local rig_pitch = math.deg(math.atan2(dz, math.max(horiz, 1e-3)))
	want_x += (sx - want_x) * k
	want_y += (sy - want_y) * k
	want_z += (sz - want_z) * k
	s.pitch += (rig_pitch - s.pitch) * k
	s.view_yaw += wrap_pi(math.rad(rig_yaw - s.view_yaw)) * k * (180 / math.pi)
	s.fov += (fov - s.fov) * k
	s.roll *= 1 - k
	return want_x, want_y, want_z
end

-- Keep collision adjustments out of the player's orbit. Reapplying the corrected
-- lens angle as input would move the camera again every time it touched a wall.
-- Road pitch along the boom. Behind the car the lens sees the car's own slope. The reverse
-- flip and RS put the lens in front, where the same hill runs the other way, and side-on it
-- is flat. Reading the car's pitch there lifted the lens and tipped it off the rider.
local function view_slope(): number
	local facing = if s.behind then 1.0 else s.flip
	return s.car_pitch * math.cos(facing * math.pi + s.orbit)
end

local function descent_clearance(ctx, yaw: number, dist: number, z: number): number
	local car_yaw = math.atan2(-ctx.fx, ctx.fy)
	local forward = math.cos(yaw - car_yaw)
	local rise = -math.tan(s.car_pitch) * forward * dist
	if rise <= 0 then
		return 0
	end
	local clear = math.clamp(s.height, HILL_CLEAR_MIN, HILL_CLEAR)
	local floor = math.max(0, ctx.pz + rise + clear - z)
	if forward <= 0 or s.boat or s.bike or s.bicycle then
		return floor
	end
	-- The road behind the car rises into a low chase shot before it reaches
	-- the near plane. Restore part of that lost sightline over the roof.
	-- Use the filtered grade, never feed the lift back into the height spring.
	local above_roof = s.height - s.top
	local low_shot = 1 - smoothstep((above_roof - 0.4) / 1.2)
	local sightline = math.min(DESCENT_LIFT_MAX, rise * 0.78) * low_shot
	return math.max(floor, sightline)
end

local function orbit_angles(): (number, number)
	return (s.yaw or 0) + s.orbit + s.flip * math.pi, s.pitch_now + s.look_pitch
end

-- Road pitch under the vehicle, from the ground normal. A motorcycle wheelie pitches
-- the bike without pitching the road, so the hill follow has to read the ground.
local function ground_road_pitch(px: number, py: number, pz: number, fx: number, fy: number): number?
	buffer.fill(ground_z_buf, 0, 0)
	buffer.fill(ground_n_buf, 0, 0)
	local ok, found = call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD", "v3,buf,buf->b", px, py, pz + 0.8, ground_z_buf, ground_n_buf)
	if not ok or found ~= true then
		return nil
	end
	local nx = buffer.readf32(ground_n_buf, 0)
	local ny = buffer.readf32(ground_n_buf, 4)
	local nz = buffer.readf32(ground_n_buf, 8)
	if nx ~= nx or ny ~= ny or nz ~= nz or math.abs(nz) < 0.25 then
		return nil
	end
	local hlen = math.sqrt(fx * fx + fy * fy)
	if hlen < 1e-4 then
		return 0
	end
	local slope = -(nx * fx + ny * fy) / (nz * hlen)
	return math.clamp(math.atan(slope), -SLOPE_MAX, SLOPE_MAX)
end

-- Road height at a point. Nil when the ground query misses.
local function road_height(x: number, y: number, z: number): number?
	buffer.fill(ground_z_buf, 0, 0)
	buffer.fill(ground_n_buf, 0, 0)
	-- Stay under a high overpass. A query from too high lands on that deck and looks like a climb.
	local ok, found = call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD", "v3,buf,buf->b", x, y, z + 3.6, ground_z_buf, ground_n_buf)
	if not ok or found ~= true then
		return nil
	end
	local g = buffer.readf32(ground_z_buf, 0)
	if g - g ~= 0 or g == 0 then
		return nil
	end
	return g
end

-- Pose from the vehicle position and forward vector, smoothed over time.
-- Flying drone keeps its own shot. Reverse, a 360, and burnout stay on the chase cameras.
local function drone_shot(key: string?): boolean
	return key == Flight.DRONE_KEY or key == Flight.DYN_KEY
end

-- Free look on a flight shot turns the lens around the car. A drone also swings up and down.
-- Chopper chase keeps its height and only tilts.
local CHOPPER_TILT = 12.0 -- degrees
local function flight_orbit(x: number, y: number, z: number): (number, number, number)
	local dx, dy = x - s.ax, y - s.ay
	if s.render_key == Flight.CHOPPER_KEY then
		s.look_pitch = math.clamp(s.look_pitch, -CHOPPER_TILT, CHOPPER_TILT)
	else
		local pivot = s.az + Collision.focus_height(s.top)
		local dz, flat = z - pivot, math.sqrt(dx * dx + dy * dy)
		local radius = math.sqrt(flat * flat + dz * dz)
		local base = math.atan2(dz, flat)
		local goal = math.clamp(base - math.rad(s.look_pitch), math.min(base, math.rad(6)), math.max(base, math.rad(75)))
		-- Stop the look where the lens stops, so the way back has no dead stretch.
		s.look_pitch = math.deg(base - goal)
		local scale = if flat > 0.01 then radius * math.cos(goal) / flat else 1
		dx, dy, z = dx * scale, dy * scale, pivot + radius * math.sin(goal)
	end
	local c, sn = math.cos(s.look), math.sin(s.look)
	return s.ax + dx * c - dy * sn, s.ay + dx * sn + dy * c, z
end

-- The same lens with the look taken out again.
local function flight_rest(x: number, y: number, z: number): (number, number, number)
	if math.abs(s.look) <= 0.0001 and math.abs(s.look_pitch) <= 0.01 then
		return x, y, z
	end
	local c, sn = math.cos(-s.look), math.sin(-s.look)
	local dx, dy = x - s.ax, y - s.ay
	dx, dy = dx * c - dy * sn, dx * sn + dy * c
	if s.render_key ~= Flight.CHOPPER_KEY then
		local pivot = s.az + Collision.focus_height(s.top)
		local dz, flat = z - pivot, math.sqrt(dx * dx + dy * dy)
		local radius = math.sqrt(flat * flat + dz * dz)
		local angle = math.clamp(math.atan2(dz, flat) + math.rad(s.look_pitch), -math.pi / 2, math.pi / 2)
		local scale = if flat > 0.01 then radius * math.cos(angle) / flat else 1
		dx, dy, z = dx * scale, dy * scale, pivot + radius * math.sin(angle)
	end
	return s.ax + dx, s.ay + dy, z
end

-- Chopper chase crash shot. The frame is this many car lengths tall, whatever the distance.
local CRASH_FRAME, CRASH_FRAME_MIN = 3.6, 11.0
local CRASH_FOV_MIN = 15.0
local CRASH_AIM_UP = 0.5

-- Sample impacts once per settled shot. Only the lens response depends on the preset.
local function crash_effects(dt, ctx, cfg, snapped, grounded)
	if snapped or not s.rendering or not s.cam or s.blend_out or s.blend_dur > 0 or clock < s.settled_at then
		return 0, 0, 0
	end
	local chopper = s.render_key == Flight.CHOPPER_KEY
	if not chopper and (not ctx.crash_safe or not (cfg.crash_slowmo or (grounded and cfg.fx_strength > 0.001))) then
		return 0, 0, 0
	end
	return Crash.tick(dt, ctx, cfg, s.render_key, s.cam)
end

local function solve_pose(dt: number, ctx, cfg, switching: boolean)
	measure_vehicle(ctx.veh, ctx.boat == true)
	Scenarios.sync(if Scenarios.pinned() ~= nil then Scenarios.pinned() :: string else s.category)
	local fx, fy, fz = ctx.fx, ctx.fy, ctx.fz or 0
	local flen = math.sqrt(fx * fx + fy * fy + fz * fz)
	if flen < 1e-4 then
		fx, fy, fz = 0.0, 1.0, 0.0
	else
		fx, fy, fz = fx / flen, fy / flen, fz / flen
	end
	local bike_pitch = math.clamp(math.asin(math.clamp(fz, -1, 1)), -SLOPE_MAX, SLOPE_MAX)
	local road_pitch = bike_pitch
	-- Boats pitch on every wave. That is not a hill, and the slope lift would hitch the shot.
	if ctx.boat or s.boat then
		road_pitch = 0
		s.attitude = 0
	elseif s.bike then
		-- A wheelie or a stoppie is the bike leaving the road. Hills still follow the ground.
		local ground = ground_road_pitch(ctx.px, ctx.py, ctx.pz, fx, fy)
		if ground ~= nil then
			road_pitch = ground
			s.attitude = approach(s.attitude, bike_pitch - ground, ATTITUDE_RATE, dt)
		else
			s.attitude = approach(s.attitude, 0, ATTITUDE_RATE, dt)
		end
	else
		s.attitude = 0
	end
	-- RAGE yaw: 0 faces +Y, pi/2 faces -X, so forward = (-sin yaw, cos yaw).
	local snapped = false
	local road_delta = 0.0
	if s.last_x == nil then
		s.ax, s.ay, s.az = ctx.px, ctx.py, ctx.pz
		s.hx, s.hy = fx, fy
		s.car_pitch = road_pitch
		s.pitch_prev = road_pitch
		s.attitude = if s.bike then bike_pitch - road_pitch else 0
		s.wheelie_z = 0.0
		s.dip = 0.0
		s.rise_lift = 0.0
		s.climb_lift = 0.0
		s.climb_hold = 0.0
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
			s.attitude = if s.bike then bike_pitch - road_pitch else 0
			s.wheelie_z = 0.0
			s.dip = 0.0
			s.rise_lift = 0.0
			s.climb_lift = 0.0
			s.climb_hold = 0.0
			s.since_move = 0
		elseif moved > 1e-8 then
			local span = math.max(s.since_move, dt)
			s.vel_x, s.vel_y, s.vel_z = dx / span, dy / span, dz / span
			s.speed = approach(s.speed, (dx * fx + dy * fy) / span, 8.0, span)
			s.ax, s.ay = ctx.px, ctx.py
			-- Carry a plausible road climb or descent through both filters. An
			-- abrupt vertical step off a bridge still needs suspension damping.
			-- Filtering a high-speed climb lets the follow lag, then the climb
			-- lead slams on and the car jumps in the shot.
			if math.abs(dz) <= math.sqrt(dx * dx + dy * dy) * math.tan(SLOPE_MAX)
				and not s.boat and not Flight.active(s.render_key) then
				road_delta = dz
			end
			local anchor = s.az + road_delta
			local height_rate = if ctx.pz > anchor then HEIGHT_RISE else HEIGHT_RATE
			s.az = approach(anchor, ctx.pz, height_rate, span)
			s.since_move = 0
		else
			-- Follow this frame's vehicle sample. Predicting ahead and then snapping
			-- back is the 0.9.2 jitter.
			s.ax, s.ay = ctx.px, ctx.py
			-- A car that stops right after a drop still has height to give back. Without this
			-- the lens hung above the preset until the car moved again.
			if s.since_move > STILL_TIME then
				s.az = approach(s.az, ctx.pz, HEIGHT_RATE, dt)
			end
			if s.since_move > STILL_TIME then
				s.speed = approach(s.speed, 0, 8.0, dt)
				s.vel_x, s.vel_y, s.vel_z = 0, 0, 0
			end
		end
		local heading_rate = HEADING_RATE
		-- Two-wheelers lean and wag the bars. Hold a slower heading so those
		-- corrections stay on the vehicle instead of yawing the whole shot.
		if s.bike or s.bicycle then
			heading_rate = TWO_WHEEL_HEADING
		end
		s.hx = approach(s.hx, fx, heading_rate, dt)
		s.hy = approach(s.hy, fy, heading_rate, dt)
		s.car_pitch = approach(s.car_pitch, road_pitch, SLOPE_RATE, dt)
		local hlen = math.sqrt(s.hx * s.hx + s.hy * s.hy)
		if hlen > 1e-4 then
			s.hx, s.hy = s.hx / hlen, s.hy / hlen
		end
	end
	s.last_x, s.last_y, s.last_z = ctx.px, ctx.py, ctx.pz
	local two_wheel = s.bike or s.bicycle
	local target_yaw = math.atan2(-s.hx, s.hy)
	-- Ride the path the bike, scooter or bicycle is actually travelling. Left-right
	-- steering changes that path, so the lens follows the ride. A bar twitch that does
	-- not change the path stays on the vehicle. Only forward travel counts, so backing
	-- up never swings the lens around.
	if two_wheel then
		local planar = math.sqrt(s.vel_x * s.vel_x + s.vel_y * s.vel_y)
		if planar > 0.4 then
			local ahead = (s.vel_x * fx + s.vel_y * fy) / planar
			local path_k = smoothstep((planar - 0.6) / (TWO_WHEEL_TRAVEL - 0.6)) * smoothstep(ahead / 0.35)
			if path_k > 0 then
				local path_yaw = math.atan2(-s.vel_x, s.vel_y)
				target_yaw = wrap_pi(target_yaw + wrap_pi(path_yaw - target_yaw) * path_k)
			end
		end
	end

	-- Only the player starts the reverse shot. A crash that bounces the car back, a spin or a
	-- roll down a hill also moves it backward, and none of those hold reverse.
	if s.speed >= -REVERSE_SPEED or ctx.gas == true then
		s.rev_t = 0
	elseif ctx.brake == true and math.abs(Dynamics.state().yaw_rate) < REVERSE_SPIN then
		s.rev_t += dt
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

	-- Look-behind works like the game's: there while held, gone on release, and the look the
	-- player had before the press comes back with the chase shot. CineCam only frames it.
	-- The automatic reverse flip waits until it is released.
	local was_behind = s.behind
	s.behind = ctx.rear_button == true and ctx.menu ~= true
	s.rear_hold = (ctx.rear_hold == true or s.behind) and ctx.menu ~= true
	-- An idle controller can still return tiny look values. Don't adopt the
	-- hidden gameplay camera's steering corrections as a manual orbit.
	local key = s.render_key
	local threshold = if key == Flight.DRONE_KEY and not mouse_player(cfg) then 0.025 else 0
	local lr, ud = look_action(INPUT_LOOK_LR), look_action(INPUT_LOOK_UD)
	s.looking_lr, s.looking_ud = math.abs(lr) > threshold, math.abs(ud) > threshold
	local chase_pad = Cinema.active(key) and input_mode(cfg) == "controller"
	local independent_mouse = false
	s.rx, s.ry = 0, 0
	if chase_pad then
		local dead = if s.rear_hold or ctx.rs_down then 0.30 else 0.12
		local rx, ry = pad_axis("RX"), pad_axis("RY")
		if math.abs(rx) > dead then s.rx = rx end
		if math.abs(ry) > dead then s.ry = ry end
		-- A resting stick can keep the device flag on controller even
		-- while a mouse supplies the enabled look action.
		independent_mouse = not s.rear_hold and s.rx == 0 and s.ry == 0
			and (math.abs(lr) > math.abs(rx) + 0.02 or math.abs(ud) > math.abs(ry) + 0.02)
	end
	if look_input() or s.rx ~= 0 or s.ry ~= 0 then
		local ok, using_mouse = call("PAD::IS_USING_KEYBOARD_AND_MOUSE", "i32->b", 0)
		s.mouse = independent_mouse or (ok and using_mouse == true)
		if chase_pad and not s.mouse and vise.input and vise.input.pad_axis then
			s.looking_lr, s.looking_ud = s.rx ~= 0, s.ry ~= 0
		end
	end
	local mouse = mouse_player(cfg)
	if was_behind ~= s.behind then
		-- The canopy dodge eases from the last lens. After the cut that lens is across the car.
		s.canopy_x, s.canopy_y, s.canopy_ease = nil, nil, false
		if s.behind then
			s.keep_look, s.keep_pitch = s.look, s.look_pitch
			-- A return already under way counts as done, as far as the game has taken it.
			if s.homing and s.gp_prev ~= nil and s.car_prev ~= nil then
				local out = math.abs(wrap_pi((s.gp_prev :: number) - (s.car_prev :: number)))
				s.keep_look = math.sign(s.look) * math.min(math.abs(s.look), out)
			end
			if s.homing_pitch then
				s.keep_pitch = 0
			end
			s.look, s.look_pitch = 0, 0
		else
			s.look, s.look_pitch = s.keep_look, s.keep_pitch
			s.keep_look, s.keep_pitch = 0, 0
			s.look_hold_release = true
		end
		s.orbit = s.look
		-- Restore the side view in world space. Otherwise the next steering
		-- correction rotates it even if the gameplay camera never moved.
		s.gp_world = if not s.behind and math.abs(s.look) > LOOK_EPSILON
			then wrap_pi((s.yaw or target_yaw) + s.look) else nil
		forget_home()
		s.swing_t, s.swing_from, s.swing_still = 0, nil, 0
		if s.behind_logs < 12 then
			s.behind_logs += 1
			local ok_flag, flag = call("CAMERA::IS_GAMEPLAY_CAM_LOOKING_BEHIND", "->b")
			vise.log(string.format("cinecam: look-behind %s from %s, look by %s, game flag %s",
				if s.behind then "on" else "off", tostring(ctx.rear_source), if mouse then "mouse" else "stick", if ok_flag then tostring(flag) else "unread"))
		end
	end
	if s.behind then
		-- A previous automatic flip can still be latched when parked.
		s.reversing = false
		s.rev_t = 0
		s.fwd_t = 0
		s.flip = 0
	end

	-- Distance, height, pitch and FOV glide to the body-framed look (preset switches,
	-- slider changes, and a new vehicle). Height moves the camera up. Pitch stays the
	-- slider angle. Config still holds the named preset values.
	local want_dist, want_height, want_pitch, want_fov = adapted_look(cfg)
	-- On a switch the final lens glides, not the input to the new rig.
	-- A drone must never inherit the chopper's 30 m starting height.
	if s.yaw == nil or snapped or switching then
		s.dist, s.height, s.pitch_now, s.fov_now = want_dist, want_height, want_pitch, want_fov
	else
		s.dist = approach(s.dist, want_dist, LOOK_RATE, dt)
		s.height = approach(s.height, want_height, LOOK_RATE, dt)
		s.pitch_now = approach(s.pitch_now, want_pitch, LOOK_RATE, dt)
		s.fov_now = approach(s.fov_now, want_fov, LOOK_RATE, dt)
	end

	s.zoom_now = burn_family(cfg)
	local cinematic = Cinema.active(key) and not (s.boat or ctx.boat)
	local flying_now = Flight.active(key)
	local road = not (s.boat or ctx.boat or s.heli or s.plane)
	local interrupted = snapped or s.behind or s.rear_hold or s.reversing or s.reverse_view
		or s.flip > 0.02 or s.burnout > 0.02 or s.spin_k > 0.02 or ctx.menu or ctx.focus
		or s.blend_out or s.blend_dur > 0 or not s.rendering or clock < s.settled_at
		or look_input() or math.abs(s.look) > math.rad(1) or math.abs(s.look_pitch) > 1
	ctx.brake_fov_allowed = road and not (cinematic or flying_now or interrupted)
	ctx.two_wheel = two_wheel
	-- Speed, nitro and drift. A drift moves the follow target toward the travel direction and
	-- loosens the follow, so the car turns inside the frame.
	ctx.camera_key = key
	local catch_blocked = snapped or s.behind or s.rear_hold or s.reversing or s.reverse_view
		or s.flip > 0.02 or not road
		or look_input() or math.abs(s.look) > math.rad(1) or math.abs(s.look_pitch) > 1
	local dyn = Dynamics.update(dt, ctx, cfg, s.drunk_ok, s.reversing or (s.behind and s.speed < -1.0), s.speed, catch_blocked)
	local anticipation = if road and not interrupted and s.speed > 0 and cfg.fx_strength > 0
		then dyn.anticipation * (1 - Dynamics.state().drift_k) * (1 - dyn.spin) else 0
	-- Held look-behind is bolted to the car. Shake, sway, drift and steering lag all wait.
	if s.behind then
		dyn.yaw, dyn.pitch, dyn.roll, dyn.side, dyn.lift, dyn.dist = 0, 0, 0, 0, 0, 0
	end
	-- Drift lean and the 360 flank belong on a traditional chase shot behind the car.
	-- High, steep, and flight views keep following the car. Mixing those shots with the
	-- drift cam swings the lens against the preset and jitters.
	local drone_now = drone_shot(key)
	local aerial_now = aerial_shot(key)
	local grounded = cinematic and s.car and not (two_wheel or s.quad)
	if snapped or s.cinema_vehicle ~= ctx.veh or s.cinema_ground ~= grounded or s.cinema_on ~= cinematic then
		Cinema.reset()
		s.cinema_vehicle, s.cinema_ground, s.cinema_on = ctx.veh, grounded, cinematic
	end
	local chase_drift = not flying_now and not drone_now and not two_wheel and s.height < 7.0 and s.pitch_now > -24
	-- The nose changes direction before the car changes lanes. Follow the path
	-- through small corrections, and give the drift solver back the shot on a slide.
	local flying_drone = key == Flight.DRONE_KEY
	local follow_yaw = if grounded then math.atan2(-fx, fy) else target_yaw
	local road_share = 0
	if (grounded or flying_drone) and not s.behind then
		local nose = math.atan2(-fx, fy)
		local forward = s.vel_x * fx + s.vel_y * fy
		local slip = wrap_pi(math.atan2(-s.vel_x, s.vel_y) - nose)
		road_share = smoothstep((forward - 1) / 5) * (1 - smoothstep((math.abs(slip) - math.rad(8)) / math.rad(14)))
		follow_yaw = wrap_pi(nose + slip * road_share)
	end
	if chase_drift then
		follow_yaw += dyn.drift_yaw * (1 - road_share)
		-- A 360 turns the nose faster than a chase cam can follow. Stay with the path so the car
		-- spins in the shot instead of the whole picture hitching after it.
		if dyn.spin > 0.001 then
			follow_yaw = wrap_pi(follow_yaw + wrap_pi(dyn.travel_yaw - follow_yaw) * dyn.spin)
		end
	end
	if s.yaw == nil or s.z == nil or snapped then
		s.yaw = target_yaw
		s.z = s.az + s.height
		s.flip = if cfg.cam_reverse_flip and not mouse and s.reversing and not ctx.boat and not s.boat and not drone_now then 1.0 else 0.0
		s.reverse_view = not s.behind and (s.vel_x * fx + s.vel_y * fy < -0.8 or s.speed < -0.8 or s.reversing or s.flip > 0.04)
		s.heading_prev = target_yaw
	else
		local rate = cfg.cam_smoothing * (if chase_drift then dyn.smoothing else 1)
		local want = wrap_pi(follow_yaw - (s.yaw :: number))
		local car_turn = if s.heading_prev ~= nil then math.abs(wrap_pi(target_yaw - (s.heading_prev :: number))) else 0
		s.turn_rate = approach(s.turn_rate or 0.0, car_turn / dt, YAW_TURN_RATE, dt)
		local step
		if grounded and not s.behind then
			step = Cinema.steer(dt, s.yaw, follow_yaw, rate, dyn.corner_rate, s.since_move == 0 or s.since_move > STILL_TIME, anticipation) - s.yaw
		elseif two_wheel and not s.behind and not s.reversing then
			-- One continuous follow. The lens trails the path, so a left-right steer or a
			-- turn swings the shot instead of locking it behind the bars. A large lag
			-- tightens smoothly, so a hard turn never loses the rider.
			local loose = TWO_WHEEL_FOLLOW * math.clamp(cfg.cam_smoothing / 8.0, 0.75, 1.2)
			local catch = smoothstep((math.abs(want) - TWO_WHEEL_LAG_LOOSE) / (TWO_WHEEL_LAG_TIGHT - TWO_WHEEL_LAG_LOOSE))
			local tw_rate = loose + (TWO_WHEEL_CATCH - loose) * catch
			step = want * (1 - math.exp(-tw_rate * dt))
		else
			-- As the turn ends, the leftover lag eases back behind the car. The two follow
			-- speeds blend, or a low Smoothing would kick each time the road straightens.
			local over = 1 - smoothstep((s.turn_rate - YAW_STRAIGHT) / (YAW_TURNING - YAW_STRAIGHT))
			local ease = rate + (math.max(rate, YAW_SETTLE) - rate) * over
			local limit = (s.turn_rate + YAW_CATCHUP) * dt + math.abs(want) * over
			step = math.clamp(want * (1 - math.exp(-ease * dt)), -limit, limit)
		end
		s.yaw = wrap_pi((s.yaw :: number) + step)
		s.heading_prev = target_yaw
		-- Carry the descending anchor delta through intact. Only the preset
		-- offset needs easing, otherwise a steady descent stacks two delays.
		s.z += road_delta
		-- The filtered anchor follows waves. Road climb lead would lift
		-- the camera a second time on every upward stroke.
		-- Lead only covers height the anchor has not caught yet. A carried
		-- climb leaves no lag, so the lead stays off and cannot overshoot.
		local lag = math.max(0, ctx.pz - (s.az :: number))
		local climb_lead = if boat_rider_view() then 0 else math.min(lag, math.max(0, s.vel_z) * CLIMB_LEAD)
		local base = s.az + s.height + climb_lead
		local height_rate = if base > (s.z :: number) then HEIGHT_RISE else HEIGHT_RATE
		s.z = approach(s.z :: number, base, height_rate, dt)
		-- The mouse keeps its own angle in reverse, so the swing is for the stick only.
		-- Look stays in charge. Reverse waits until the player lets go and the shot is centred.
		local looking_now = look_input()
		local look_busy = looking_now or math.abs(s.look) > math.rad(10) or math.abs(s.look_pitch) > 5
		local flip_goal = if cfg.cam_reverse_flip and not mouse and s.reversing and not ctx.boat and not s.boat and not look_busy then 1.0 else 0.0
		-- Flight views keep looking at the car. The chase boom does not swing to the front.
		if flying_now or drone_now then
			flip_goal = 0.0
		end
		s.flip = approach(s.flip, flip_goal, if flip_goal > s.flip then FLIP_RATE else FLIP_BACK, dt)
	end
	if s.behind then
		s.yaw = math.atan2(-fx, fy)
	end
	-- Backing up starts before the reverse shot. Mark it before look, so the hidden
	-- camera's reverse swing is not copied as a player look-back.
	local along = s.vel_x * fx + s.vel_y * fy
	s.reverse_view = not s.behind and (along < -0.8 or s.speed < -0.8 or s.reversing or s.flip > 0.04)
	update_look(dt, cfg, target_yaw, ctx.menu == true)
	if s.reverse_view or math.abs(s.look) > LOOK_EPSILON or math.abs(s.look_pitch) > 0.05 then
		interrupted, anticipation = true, 0
	end

	-- Drunk cam sway (cars and bikes only), fading in and out.
	local want_drunk = cfg.drunk_enabled and s.drunk_ok
	s.drunk = approach(s.drunk, if want_drunk then 1 else 0, DRUNK_BLEND_RATE, dt)
	s.drunk_t += dt * cfg.drunk_speed
	local k = if s.behind then 0 else s.drunk * cfg.drunk_intensity
	if cinematic or flying_drone then
		-- Keep the factory sway subtle. A deliberate increase to 1x still
		-- gives the full effect without rewriting the player's setting.
		k *= 0.14 + 0.86 * smoothstep((cfg.drunk_intensity - 0.5) * 2)
		-- Keep cruise vibration subtle without muting the NOS rumble.
		local shake = if cfg.nos_rumble then Dynamics.state().boost else 0
		dyn.side *= 0.2 + 0.8 * shake
		dyn.yaw *= 0.25 + 0.75 * shake
		dyn.roll *= 0.45 + 0.55 * shake
		if cinematic then dyn.lift *= 0.2 end
	end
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
		if grounded then
			-- Factory sway can tilt the rig, but it shouldn't reframe a
			-- straight drive. Stronger custom sway still moves sideways.
			local lateral = smoothstep((cfg.drunk_intensity - 0.5) * 2)
			side, yaw_off, fov_off = side * lateral, yaw_off * lateral, 0
		end
	end

	local flying = Flight.active(key)
	Collision.note_furniture(true)
	Collision.note_length(s.length)
	local want_x, want_y, want_z
	local drone_dx, drone_dy = 0, 0
	if flying then
		s.flip = 0.0
		s.reverse_view = false
		local planar = math.sqrt(s.vel_x * s.vel_x + s.vel_y * s.vel_y)
		local catch_hx = if flying_drone then fx else s.hx
		local catch_hy = if flying_drone then fy else s.hy
		local heli_lag = if key == Flight.CHOPPER_KEY then Catch.lag() else 0
		local pose = Flight.solve(dt, {
			key = key,
			ax = s.ax - catch_hx * heli_lag,
			ay = s.ay - catch_hy * heli_lag,
			az = s.az,
			hx = catch_hx,
			hy = catch_hy,
			path_yaw = if flying_drone then follow_yaw else nil,
			anticipation = anticipation,
			vx = s.vel_x,
			vy = s.vel_y,
			drift_k = Dynamics.state().drift_k,
			speed = planar,
			yaw_rate = dyn.yaw_rate,
			dist = s.dist,
			catching = Catch.active(),
			-- Chopper chase reads the Height slider itself. The eased chase height
			-- still sits near the last shot and would miss the 100 ft rest.
			height = if key == Flight.CHOPPER_KEY then cfg.cam_height else s.height,
			pitch = cfg.cam_pitch,
			side = cfg.cam_side,
			fov = s.fov_now,
			autozoom = cfg.drone_autozoom,
			fov_min = cfg.drone_fov_min,
			fov_max = cfg.drone_fov_max,
			smoothing = cfg.cam_smoothing,
			behind = s.behind,
			focus_z = s.az + Collision.focus_height(s.top),
			snapped = snapped,
			body = s.body,
			fit = {
				back = s.back,
				top = s.top,
				length = s.length,
				width = s.width,
			},
		})
		if pose == nil then
			flying = false
			Flight.reset()
		else
			s.drone_rest = if type(pose.rest) == "number" then pose.rest else s.drone_rest
			-- Chopper chase holds height and pitch. Drunk lift and speed bob stay off that shot.
			if key == Flight.CHOPPER_KEY then
				want_z = pose.z
			else
				want_z = pose.z + lift + dyn.lift
			end
			if key ~= Flight.CHOPPER_KEY then
				want_z = Collision.guide_drone(dt, ctx, cfg, s.ax, s.ay, s.az, s.top, want_z, true)
			else
				Collision.clear_drone()
			end
			-- Drunk sway uses a world-right nudge from the flight heading.
			local fyaw = math.rad(pose.yaw)
			if drone_now then
				-- Apply after the flight spring to preserve the NOS return timing.
				drone_dx, drone_dy = catch_hx * dyn.dist, catch_hy * dyn.dist
				if cfg.nos_rumble then side += dyn.side * Dynamics.state().boost end
			end
			want_x = pose.x + math.cos(fyaw) * side - drone_dx
			want_y = pose.y + math.sin(fyaw) * side - drone_dy
			want_x, want_y = Collision.hold_bridge(want_x, want_y, s.ax, s.ay, s.hx, s.hy, s.length, DRONE_BRIDGE_HOLD)
			if key == Flight.CHOPPER_KEY then
				s.pitch = pose.pitch
			else
				s.pitch = pose.pitch + pitch_off + dyn.pitch
			end
			s.view_yaw = pose.yaw + yaw_off + dyn.yaw
			s.fov = math.min(MAX_FOV, pose.fov + fov_off + dyn.fov)
			if key == Flight.CHOPPER_KEY then
				-- Default sits on the right. A building on that line cuts to the mirrored left
				-- side when that side is clear, the way a news desk cuts cameras.
				-- A bridge or tunnel under the car does not move the heli.
				-- A player who is looking around picks the side, so no cut happens then.
				if Collision.canopy() < 0.2 and math.abs(s.look) < math.rad(2) then
					local mx, my = Flight.chopper_mirror(want_x, want_y, s.ax, s.ay, s.hx, s.hy)
					local live_blocked, other_clear = Collision.chopper_views(ctx, cfg, s.ax, s.ay, s.az, s.top, want_x, want_y, want_z, mx, my, want_z)
					local cut = false
					if ctx.clock >= (s.chopper_cut_hold or -math.huge) then
						if live_blocked and other_clear then
							cut = true
							s.chopper_home_at = -math.huge
						elseif Flight.chopper_flipped() and other_clear then
							if s.chopper_home_at < 0 then
								s.chopper_home_at = ctx.clock
							elseif ctx.clock - s.chopper_home_at >= 0.7 then
								cut = true
							end
						else
							s.chopper_home_at = -math.huge
						end
					end
					if cut then
						Flight.cut_chopper_side()
						Flight.snap_chopper_aim()
						want_x, want_y = mx, my
						Collision.clear_chopper_views()
						s.chopper_cut_hold = ctx.clock + 0.45
					end
				end
			end
			if drone_shot(key) then
				local lo = math.min(cfg.drone_fov_min, cfg.drone_fov_max)
				local hi = math.max(cfg.drone_fov_min, cfg.drone_fov_max)
				s.fov = math.clamp(s.fov, lo, hi)
				-- Under a bridge or in a tunnel the drone keeps its own distance, lens and
				-- motion. guide_drone only lowers it as far as the deck forces.
				s.drone_cover = smoothstep(Collision.drone_cover())
			else
				s.drone_cover = 0.0
			end
			s.roll = pose.roll + roll + dyn.roll
			-- Free look carries the whole shot around the car, so the car keeps its place in frame.
			if s.behind then
				s.look_pitch = 0
			elseif math.abs(s.look) > 0.0001 or math.abs(s.look_pitch) > 0.01 then
				want_x, want_y, want_z = flight_orbit(want_x, want_y, want_z)
				s.view_yaw += math.deg(s.look)
			end
		end
	else
		Flight.reset()
		s.drone_cover = 0.0
	end

	-- Backing up eases the camera around the car. RS does not: the rear view is fully there,
	-- or fully gone, on the frame the button changes.
	-- The camera sits behind the car along the road's slope, so a hill lifts or drops it
	-- instead of leaving it at a fixed world height.
	local lens = if cinematic then math.min(3, dyn.nos_fov) else dyn.fov
	if not flying then
	local film = Cinema.out
	if cinematic and s.behind then
		Cinema.hush()
	elseif cinematic then
		film = Cinema.update(dt, {
			distance = s.dist,
			room = if grounded then s.height - s.top - 0.1 else 0,
			roadView = if grounded and not interrupted then ctx.roadView else nil,
			preview = if grounded and not interrupted then ctx.preview else nil,
			cornerStrength = cfg.corner_strength,
			held = s.reversing or s.flip > 0.02 or s.burnout > 0.02 or s.spin_k > 0.02,
			speed = s.speed,
			yaw_rate = if grounded then dyn.yaw_rate else 0,
			vz = s.vel_z,
			look = s.look,
			look_pitch = s.look_pitch,
			looking = look_input(),
			drift = Dynamics.state().drift_k,
			strength = cfg.fx_strength,
		})
	end
	local facing = if s.behind then 1.0 else s.flip
	local view_yaw = (s.yaw :: number) + facing * math.pi + s.orbit
	-- Free-look shots sit on the gameplay camera's world heading. Delayed car yaw stays off that shot.
	if s.gp_world ~= nil and not s.behind and cfg.cam_look then
		local target = (s.gp_world :: number) + facing * math.pi
		local prev = view_yaw
		view_yaw = prev + wrap_pi(target - prev)
	end
	view_yaw += math.rad(film.pan)
	local look_x, look_y = -math.sin(view_yaw), math.cos(view_yaw)
	local right_x, right_y = math.cos(view_yaw), math.sin(view_yaw)
	local dist = s.dist + dyn.dist
	side += dyn.side + (cfg.cam_side or 0.0)
	-- The finished boom determines how much of the slope lies under the shot.
	local boom_pitch = view_slope()
	local pitch_step = s.car_pitch - s.pitch_prev
	s.pitch_prev = s.car_pitch
	-- A climb used to compress the lens toward the road. The shot rises before the
	-- crest instead, so the road ahead stays in view.
	s.dip = approach(s.dip, 0, SUSP_RECOVER, dt)
	local ahead_rise = 0.0
	if key == RISE_KEY and not s.behind and s.flip < 0.04 then
		local near_z = road_height(s.ax + s.hx * RISE_LOOK * 0.55, s.ay + s.hy * RISE_LOOK * 0.55, s.az)
		local far_z = road_height(s.ax + s.hx * RISE_LOOK, s.ay + s.hy * RISE_LOOK, s.az)
		local road_z = s.az
		-- Only road steeper than the slope the car is already on counts. A steady hill is not a bridge.
		local grade = math.max(0, math.tan(s.car_pitch))
		if near_z ~= nil then
			ahead_rise = math.max(ahead_rise, near_z - road_z - grade * RISE_LOOK * 0.55)
		end
		if far_z ~= nil then
			ahead_rise = math.max(ahead_rise, far_z - road_z - grade * RISE_LOOK)
		end
	end
	local rise_goal = math.clamp(ahead_rise * 0.72, 0.0, RISE_LIFT_MAX)
	s.rise_lift = approach(s.rise_lift, rise_goal, if rise_goal > s.rise_lift then RISE_IN else RISE_OUT, dt)
	if s.behind then
		s.rise_lift = 0
	end
	local rough = s.category == "vehicle.offroad_motorcycle" or s.category == "vehicle.quad" or s.category == "vehicle.buggy" or s.category == "vehicle.offroad"
	local slope = math.max(0, math.sin(boom_pitch))
	-- A continuous climb keeps close to the usual height. Extra lift waits for the crest,
	-- when the remembered slope is still high and the road is starting to ease.
	-- While the boom swings around the car the slope it sees changes with the swing, not
	-- the road, so that change is no crest.
	local boom_swinging = math.abs(boom_pitch - s.car_pitch) > 0.02 and math.abs(boom_pitch) < math.abs(s.car_pitch) * 0.95
	if slope > s.climb_hold or boom_swinging then
		s.climb_hold = slope
	else
		s.climb_hold = approach(s.climb_hold, slope, CLIMB_HOLD_RATE, dt)
	end
	local crest = math.max(0, s.climb_hold - slope)
	local climb = if rough then CLIMB_LIFT_OFFROAD else CLIMB_LIFT
	local climb_goal = slope * dist * climb + crest * dist * CLIMB_CREST
	-- Hold the extra height back until the suspension dip has mostly recovered.
	if s.dip > 0.04 then
		climb_goal = 0
	end
	-- The crest lift looks over the road ahead. A lens in front is looking back up at the
	-- car, and lifting it there only pushes the rider toward the bottom of the frame.
	climb_goal *= 1 - (if s.behind then 1.0 else s.flip)
	s.climb_lift = if s.behind then 0 else approach(s.climb_lift, climb_goal, CLIMB_LIFT_RATE, dt)
	local wheelie_goal = 0.0
	if s.bike then
		if s.attitude > WHEELIE_IN then
			wheelie_goal = -WHEELIE_DROP * smoothstep((s.attitude - WHEELIE_IN) / (WHEELIE_FULL - WHEELIE_IN))
		elseif s.attitude < -WHEELIE_IN then
			wheelie_goal = STOPPIE_LIFT * smoothstep((-s.attitude - WHEELIE_IN) / (WHEELIE_FULL - WHEELIE_IN))
		end
	end
	-- A rider look that asked for the bars keeps that low height. A wheelie does not
	-- drop it further or throw it over the helmet.
	local low_rider = (s.bike or s.bicycle) and s.height < s.top - 0.02
	if low_rider then
		wheelie_goal = math.max(wheelie_goal, 0.0)
	end
	s.wheelie_z = approach(s.wheelie_z, wheelie_goal, ATTITUDE_RATE, dt)
	-- Descent clearance keeps the lens off the road behind the car. Climb, crest and ramp lifts stay off.
	want_z = (s.z :: number) + lift + dyn.lift + film.lift + s.wheelie_z
	if s.bike and s.wheelie_z < 0 and not low_rider then
		want_z = math.max(want_z, s.az + s.top + 0.10)
	end
	-- A chase shot that asked to sit over the roof still clears it on a climb.
	if s.burnout < 0.05 and s.spin_k < 0.05 and not low_rider then
		want_z = math.max(want_z, s.az + s.top + 0.10)
	end
	want_z = math.max(want_z, s.az + 0.32)
	local gap = Collision.gap()
	local boat_rider = boat_rider_view()
	local tail_floor = s.back + gap + (if s.rider_boat then Vehicles.BOAT_CLEAR elseif s.bike then Vehicles.BIKE_CLEAR else 0)
	if boat_rider and s.sized then
		-- A straight stern offset grazes the padded corners during a pan.
		-- Reserve the wave allowance beyond both ends of the hull instead.
		local reach = math.max(s.back, s.length - s.back) + gap
		local beam = s.width * 0.5 + gap
		tail_floor = math.sqrt(reach * reach + beam * beam) + Vehicles.BOAT_CLEAR
		dist = math.max(dist, tail_floor)
	end
	local roof_floor = s.az + s.top + gap
	if not s.behind and math.abs(s.look_pitch) > 0.001 then
		-- Tilt the boom around this vehicle's focus. Preserve the fitted radius,
		-- and keep the lens behind the tail or above the roof.
		local pivot = s.az + Collision.focus_height(s.top)
		local dz = want_z - pivot
		local radius = math.sqrt(dist * dist + dz * dz)
		local base = math.atan2(dz, dist)
		local floor
		if boat_rider then
			-- The horizontal stand-off below already protects the stern.
			-- Keep the orbit continuous even when its radius equals that floor.
			floor = -math.pi / 2
		elseif radius > tail_floor + 0.05 then
			floor = -math.acos(math.clamp(tail_floor / radius, -1, 1))
		else
			floor = math.asin(math.clamp((roof_floor - pivot) / math.max(radius, 0.2), -1, 1))
		end
		local ground = math.asin(math.clamp((s.az + 0.3 - pivot) / math.max(radius, 0.2), -1, 1))
		if ground > floor then
			floor = ground
		end
		local elevation = math.clamp(base - math.rad(s.look_pitch), math.min(base, floor), math.max(base, math.rad(80)))
		-- Stop the lens with the boom. Otherwise looking up at ground level
		-- loses the car and builds a dead stretch when the stick reverses.
		s.look_pitch = math.deg(base - elevation)
		dist = radius * math.cos(elevation)
		want_z = pivot + radius * math.sin(elevation)
		-- Looking up can leave the belly under the frame even when the focus stays put.
		-- Find the lowest boom that still frames the body. Fixed steps stopped the look in
		-- visible jumps, and the jump size showed most on close, narrow-lens presets.
		local function framed(e: number): boolean
			local d = radius * math.cos(e)
			local cam_h = pivot + radius * math.sin(e) - s.az
			local pitch = s.pitch_now + math.deg(base - e)
			local belly = Vehicles.screen_y(d, cam_h, s.bottom, pitch, s.fov_now)
			local roof = Vehicles.screen_y(d, cam_h, s.top, pitch, s.fov_now)
			return belly ~= nil and roof ~= nil and belly <= 1 - Vehicles.FRAME_MARGIN and roof >= Vehicles.FRAME_MARGIN
		end
		-- A close rider shot already crops the submerged hull at rest.
		-- Requiring the keel in frame would cancel every upward look.
		if not boat_rider and elevation < base - 0.001 and not framed(elevation) then
			local lo, hi = elevation, base
			for _ = 1, 10 do
				local mid = (lo + hi) * 0.5
				if framed(mid) then
					hi = mid
				else
					lo = mid
				end
			end
			elevation = hi
			s.look_pitch = math.deg(base - elevation)
			dist = radius * math.cos(elevation)
			want_z = pivot + radius * math.sin(elevation)
		end
	end
	if dist < tail_floor then
		dist = tail_floor
		if not boat_rider and want_z < roof_floor and want_z > s.az + s.bottom - gap then
			want_z = roof_floor
		end
	end
	want_x = s.ax - look_x * dist + right_x * side
	want_y = s.ay - look_y * dist + right_y * side
	-- A climb keeps the preset pitch. A descent lifts the lens off the road behind the car,
	-- and the shot tips down with that clearance so the rider stays in frame.
	s.pitch = s.pitch_now + s.look_pitch + pitch_off + dyn.pitch + film.pitch
	-- Hill clearance belongs to the chase shot. Looking around swings the
	-- boom, and reading that new heading would drop or raise the live height.
	local clear_yaw = view_yaw
	if math.abs(s.look) > 0.001 or math.abs(s.look_pitch) > 0.05 then
		clear_yaw = (s.yaw :: number) + facing * math.pi
	end
	local correction = descent_clearance(ctx, clear_yaw, dist, want_z)
	want_z += correction
	s.pitch -= math.deg(math.atan2(correction, math.max(dist, 0.5)))
	s.view_yaw = math.deg(wrap_pi(view_yaw)) + yaw_off + dyn.yaw
	if not cinematic and anticipation ~= 0 then
		-- Leave the boom exactly where the preset put it. A close, offset
		-- shot may have no horizontal room to look past the vehicle.
		local halfBody = math.deg(math.atan2(s.width * 0.5 + math.abs(side), math.max(0.1, dist - s.back)))
		local room = math.max(0, s.fov_now * 0.42 - halfBody)
		s.view_yaw += anticipation * math.min(room, if two_wheel then 1.1 else 2.2)
	end
	s.fov = math.min(MAX_FOV, s.fov_now + fov_off + lens)
	-- The horizon leans a little after the bike, so a corner feels ridden, not locked.
	local lean_goal = 0.0
	if two_wheel and not cinematic and not s.behind and s.flip < 0.04 and ctx.veh ~= nil then
		local ok_r, _, _, rz = call("ENTITY::_GET_ENTITY_RIGHT_VECTOR", "h->v3", ctx.veh)
		if ok_r and type(rz) == "number" and rz == rz then
			local lean = math.deg(math.asin(math.clamp(-rz, -1, 1)))
			lean_goal = math.clamp(lean * TWO_WHEEL_ROLL_SHARE, -TWO_WHEEL_ROLL_MAX, TWO_WHEEL_ROLL_MAX)
		end
	end
	s.lean_roll = if s.behind then 0 else approach(s.lean_roll, lean_goal, TWO_WHEEL_ROLL_RATE, dt)
	s.roll = roll + dyn.roll + film.roll + s.lean_roll
	end

	-- Ease the 360 shot in and out at the same rate as the burnout, so a drift, a spin and the
	-- chase cam hand off without a pop. The side is chosen as the shot comes in and then held,
	-- so a full rotation does not throw the camera to the other flank halfway round.
	local want_spin = if chase_drift and not drone_now and dyn.spin > 0.45 then 1 else 0
	if s.spin_k < 0.3 and s.roof_k < 0.3 and math.abs(dyn.yaw_rate) > math.rad(40) then
		-- Positive yaw rate is a left turn. A right drift (negative rate) keeps the camera on the right.
		s.spin_sign = if dyn.yaw_rate < 0 then 1 else -1
	end
	-- Roof 360 is a separate shot. Off, the original flank 360 stays. On, the camera locks
	-- to a high side station and looks down at the roof while the car stays inside the radius.
	local roof_on = cfg.spin_roof == true and chase_drift and not drone_now and not s.behind and s.burnout < 0.05
	if roof_on or s.roof_k > 0.001 then
		if want_spin < 0.5 then
			s.roof_lost = false
			s.roof_hold = false
		elseif roof_on and not s.roof_lost and not s.roof_hold and s.roof_k < 0.08 then
			local side, radius, lift = roof_rig(cfg)
			local nlen = math.sqrt(ctx.fx * ctx.fx + ctx.fy * ctx.fy)
			local nfx, nfy = if nlen > 1e-4 then ctx.fx / nlen else 0, if nlen > 1e-4 then ctx.fy / nlen else 1
			local nrx, nry = nfy, -nfx
			s.roof_ax, s.roof_ay = s.ax, s.ay
			s.roof_radius = radius
			s.roof_sx = s.ax - nfx * ROOF_BACK + nrx * s.spin_sign * side
			s.roof_sy = s.ay - nfy * ROOF_BACK + nry * s.spin_sign * side
			s.roof_sz = s.az + math.max(s.top, 1.2) + lift
			s.roof_hold = true
		end
		if s.roof_hold then
			local dx, dy = s.ax - s.roof_ax, s.ay - s.roof_ay
			if not roof_on or dx * dx + dy * dy > s.roof_radius * s.roof_radius then
				s.roof_hold = false
				if dx * dx + dy * dy > s.roof_radius * s.roof_radius then
					s.roof_lost = true
				end
			end
		end
		local roof_want = if s.roof_hold then 1 else 0
		s.roof_k = approach(s.roof_k, roof_want, if roof_want > s.roof_k then ROOF_IN else ROOF_OUT, dt)
		s.spin_k = s.roof_k
		if s.roof_k > 0.001 then
			local k = s.roof_k * s.roof_k * (3 - 2 * s.roof_k)
			local roof_z = s.az + math.max(s.top, 1.2) - 0.05
			want_x, want_y, want_z = blend_hold(k, s.roof_sx, s.roof_sy, s.roof_sz, s.ax, s.ay, roof_z, ROOF_FOV, want_x, want_y, want_z)
		end
	else
		s.roof_hold = false
		s.roof_lost = false
		s.roof_k = 0.0
		s.spin_k = if s.behind then 0 else approach(s.spin_k, want_spin, if want_spin > s.spin_k then SPIN_CAM_IN else SPIN_CAM_OUT, dt)
		if s.spin_k > 0.001 then
			local nlen = math.sqrt(ctx.fx * ctx.fx + ctx.fy * ctx.fy)
			local nfx, nfy = if nlen > 1e-4 then ctx.fx / nlen else 0, if nlen > 1e-4 then ctx.fy / nlen else 1
			local nrx, nry = nfy, -nfx
			local k = s.spin_k * s.spin_k * (3 - 2 * s.spin_k)
			local rig = chase_rig(cfg)
			want_x, want_y, want_z = blend_rig(k, nfx, nfy, nrx, nry, rig.spin_back, s.spin_sign * rig.spin_side, rig.spin_height, 0, 0, rig.spin_aim, rig.spin_fov, want_x, want_y, want_z)
		end
	end

	local both = not s.behind and not aerial_now and ctx.gas == true and ctx.brake == true and not ctx.boat and not s.boat and math.abs(s.speed) < BURNOUT_SPEED
	if both then
		s.burn_t += dt
	else
		s.burn_t = 0
	end
	local want_burn = both and s.burn_t >= BURNOUT_HOLD
	s.burnout = if s.behind then 0 else approach(s.burnout, if want_burn then 1 else 0, if want_burn then BURNOUT_IN else BURNOUT_OUT, dt)
	if s.burnout > 0.001 and s.yaw ~= nil then
		local yaw = s.yaw :: number
		local fx, fy = -math.sin(yaw), math.cos(yaw)
		local rx, ry = math.cos(yaw), math.sin(yaw)
		-- A burnout with the stick held left or right is the 360. Right (positive) keeps the
		-- camera on the car's right. Left mirrors it. No stick stays on the low tire shot.
		local lx, rx_axis = pad_axis("LX"), pad_axis("RX")
		local stick = if math.abs(lx) >= math.abs(rx_axis) then lx else rx_axis
		local held = math.abs(stick) > 0.4
		if held then
			s.burn_sign = if stick > 0 then 1 else -1
		end
		s.burn_spin = approach(s.burn_spin, if held then 1 else 0, if held then SPIN_CAM_IN else SPIN_CAM_OUT, dt)
		local u = smoothstep(s.burn_spin)
		local rig = chase_rig(cfg)
		local back = rig.back + (rig.spin_back - rig.back) * u
		local flank = rig.side + (rig.spin_side - rig.side) * u
		-- Left and right stay on an arc around the tail. Lerping the side through zero
		-- cut across the car when the stick flipped.
		local tire_ang = math.atan2(rig.side, math.max(rig.back, 0.2))
		local goal_ang = if held then s.burn_sign * math.atan2(flank, math.max(back, 0.2)) else tire_ang
		if s.burnout < 0.05 and not held then
			s.burn_ang = tire_ang
		else
			s.burn_ang += wrap_pi(goal_ang - s.burn_ang) * (1 - math.exp(-BURNOUT_IN * dt))
		end
		local reach = math.sqrt(back * back + flank * flank)
		local back_now = reach * math.cos(s.burn_ang)
		local side_now = reach * math.sin(s.burn_ang)
		local height = rig.height + (rig.spin_height - rig.height) * u
		local aim_back = rig.aim_back * (1 - u)
		local aim_side = rig.aim_side * (1 - u) * (if flank > 0.1 then side_now / flank else 0)
		local aim_up = rig.aim_up + (rig.spin_aim - rig.aim_up) * u
		local fov = rig.fov + (rig.spin_fov - rig.fov) * u
		local k = s.burnout * s.burnout * (3 - 2 * s.burnout)
		want_x, want_y, want_z = blend_rig(k, fx, fy, rx, ry, back_now, side_now, height, aim_back, aim_side, aim_up, fov, want_x, want_y, want_z)
	end
	if Cinema.active(key) and road then
		if snapped then Director.reset() end
		want_x, want_y, want_z = Director.recover(dt, ctx, s, Dynamics.state(), interrupted, want_x, want_y, want_z)
	end
	if ctx.trace then
		local p, d = ctx.trace.want, ctx.trace.data
		p.x, p.y, p.z = want_x, want_y, want_z
		p.pitch, p.roll, p.yaw, p.fov = s.pitch, s.roll, s.view_yaw, s.fov
		d.anchor, d.vzFollow = s.az - ctx.pz, s.vel_z
		d.kick, d.zoom = dyn.dist, lens
	end
	-- A high camera buried in trees slides to the clearer side of the road, then comes back.
	if high_shot(key) and (flying or not s.behind) and want_x ~= nil and want_y ~= nil and want_z ~= nil then
		local dx, dy, canopy_k = Collision.canopy_dodge(dt, ctx, cfg, s.ax, s.ay, s.az, want_x, want_y, want_z, s.hx, s.hy)
		want_x += dx
		want_y += dy
		if canopy_k > 0.02 then
			local look_yaw = math.deg(math.atan2(-(s.ax - want_x), s.ay - want_y))
			s.view_yaw += (((look_yaw - s.view_yaw + 180) % 360) - 180) * canopy_k * 0.72
			-- A lens buried in leaves drops toward helmet height as well as sliding aside.
			-- Chopper chase keeps the held elevation.
			if key ~= Flight.CHOPPER_KEY then
				local clear_z = s.az + math.max(s.top, 1.70) + 0.28
				if want_z > clear_z then
					want_z += (clear_z - want_z) * canopy_k
				end
			end
		end
	end
	local zoom, tilt, compression = crash_effects(dt, ctx, cfg, snapped, grounded)
	-- Collision runs on the finished pose, so the low burnout shot still stays out of walls.
	if flying and (drone_now or s.burnout < 0.05) then
		local chopper = key == Flight.CHOPPER_KEY
		local sight_k, sight_reach = 0.0, math.huge
		local duck = Flight.kind(key) == "drone"
		-- A building between the heli and the car brings the lens in along that same line,
		-- height included, until the building has passed. With a clear view the heli keeps
		-- its held elevation. A bridge under the car does not pull it down.
		if chopper then
			want_x, want_y, want_z, sight_k, sight_reach = Collision.sight_pull(dt, ctx, cfg, s.ax, s.ay, s.az, s.top, want_x, want_y, want_z, s.vel_x, s.vel_y)
		end
		s.x, s.y, s.cz = Collision.solve_flight(dt, ctx, cfg, s.ax, s.ay, s.az, s.top, want_x, want_y, want_z, duck, chopper)
		if key == Flight.DRONE_KEY or key == Flight.DYN_KEY then
			-- Keep the flying drone off the road. A bridge, a tunnel, or a wall
			-- pull-in may sit lower, but the lens still clears the asphalt.
			local dx, dy = s.x - s.ax, s.y - s.ay
			local horiz = math.sqrt(dx * dx + dy * dy)
			local floor_h = if s.rider_bike then DRONE_BIKE_FLOOR else DRONE_OPEN_FLOOR
			if Collision.drone_ducking() or horiz < 8.0 then
				floor_h = if horiz < 4.0 then DRONE_HELMET_FLOOR else DRONE_DUCK_FLOOR
			end
			local clear_top = if s.bike or s.bicycle then math.max(s.top, RIDER_HELMET) else s.top
			if Flight.dynamic(key) and not Collision.drone_ducking() then
				floor_h = math.min(floor_h, math.max(clear_top + 0.1, s.top + 0.28, 1.55))
			end
			if not Collision.drone_ducking() then
				floor_h = math.max(floor_h, math.min(DRONE_OPEN_FLOOR, s.top + 0.55))
			end
			-- The preset's own Height wins. The floor only stops a drop well under it.
			floor_h = math.min(floor_h, math.max(s.drone_rest - 0.35, clear_top + 0.3))
			-- A confirmed deck already lowered the lens. Do not lift it back through that deck.
			if not Collision.drone_ducking() and s.cz < s.az + floor_h then
				s.cz = s.az + floor_h
			end
			-- A wall can leave the lens beside the body, just over the roof edge.
			-- Lift clear of that edge so the near plane does not clip the mesh.
			local near_body = math.sqrt((s.x - s.ax) ^ 2 + (s.y - s.ay) ^ 2) < (s.length or 4.6) * 0.5 + 0.45
			if not Collision.drone_ducking() and near_body and s.cz < s.az + s.top + 0.34 then
				s.cz = s.az + s.top + 0.34
			end
		end
		-- Collision may move the lens. Rebuild the aim from the settled pose.
		if Collision.canopy() < 0.35 then
			-- The aim belongs to the shot before the look. Turn it with the lens afterwards.
			-- Keep the original drone aim so the vehicle can outrun the focus.
			-- If a wall shortened the shot, aim from the actual lens instead.
			if drone_now and dyn.dist > 0 then
				local pull = math.sqrt((s.x - want_x)^2 + (s.y - want_y)^2)
				local share = math.max(0, 1 - pull / dyn.dist)
				drone_dx, drone_dy = drone_dx * share, drone_dy * share
			end
			s.view_yaw, s.pitch = Flight.aim_lens(flight_rest(s.x + drone_dx, s.y + drone_dy, s.cz))
			s.view_yaw += math.deg(s.look)
			-- The rebuilt aim keeps the drunk sway and speed shake. Chopper chase holds its pitch.
			s.view_yaw += yaw_off + dyn.yaw
			if key ~= Flight.CHOPPER_KEY then
				s.pitch += pitch_off + dyn.pitch
			end
			-- Zoomed in past a building, the heli looks straight at the car.
			if sight_k > 0.001 then
				local fx, fy, fz = Collision.focus()
				local horiz = math.sqrt((fx - s.x) * (fx - s.x) + (fy - s.y) * (fy - s.y))
				local look_p = math.deg(math.atan2(fz - s.cz, math.max(horiz, 0.2)))
				local look_yaw = math.deg(math.atan2(-(fx - s.x), fy - s.y))
				s.pitch += (math.clamp(look_p, -80.0, 0.0) - s.pitch) * sight_k
				s.view_yaw += (((look_yaw - s.view_yaw + 180) % 360) - 180) * sight_k
				s.fov += (math.max(s.fov, 64.0) - s.fov) * smoothstep((16.0 - sight_reach) / 9.0) * sight_k
			end
		elseif Collision.canopy() >= 0.35 then
			local look_yaw = math.deg(math.atan2(-(s.ax - s.x), s.ay - s.y))
			s.view_yaw += (((look_yaw - s.view_yaw + 180) % 360) - 180) * Collision.canopy() * 0.55
			-- The dodge slides the lens but leaves the held pitch. Tilt only as far as it
			-- takes to keep the car inside the frame.
			local fx, fy, fz = Collision.focus()
			local horiz = math.sqrt((fx - s.x) * (fx - s.x) + (fy - s.y) * (fy - s.y))
			local look_p = math.deg(math.atan2(fz - s.cz, math.max(horiz, 0.2)))
			local half = math.deg(math.atan(math.tan(math.rad(s.fov) / 2) / Vehicles.FRAME_ASPECT)) * 0.7
			s.pitch = math.clamp(s.pitch, look_p - half, look_p + half)
		end
		if math.abs(s.look_pitch) > 0.01 then
			s.pitch += s.look_pitch
		end
		if key == Flight.CHOPPER_KEY then
			s.chopper_z = s.cz
			s.chopper_ease = false
			-- A crash keeps the heli where it is. Only the lens zooms in on the car, and tilts.
			if zoom > 0 then
				local dx, dy, dz = ctx.px - s.x, ctx.py - s.y, ctx.pz + CRASH_AIM_UP - s.cz
				local horiz = math.max(math.sqrt(dx * dx + dy * dy), 0.2)
				local look_yaw = math.deg(math.atan2(-dx, dy))
				local look_p = math.clamp(math.deg(math.atan2(dz, horiz)), -88.0, 20.0)
				local dist = math.sqrt(horiz * horiz + dz * dz)
				local tight = math.deg(2 * math.atan(math.max(s.length * CRASH_FRAME, CRASH_FRAME_MIN) / (2 * dist)))
				s.view_yaw += (((look_yaw - s.view_yaw + 180) % 360) - 180) * zoom
				s.pitch += (look_p - s.pitch) * zoom
				s.fov += (math.min(s.fov, math.max(tight, CRASH_FOV_MIN)) - s.fov) * zoom
				s.roll += tilt
			end
		else
			s.chopper_z = nil
			s.chopper_ease = false
		end
	else
		local framed_x, framed_y, framed_z = want_x, want_y, want_z
		want_z = Collision.guide_drone(dt, ctx, cfg, s.ax, s.ay, s.az, s.top, want_z)
		-- A clear span needs at most a height correction. The actual boom
		-- probes below still shorten Cinematic chase for solid obstructions.
		if not grounded then
			want_x, want_y = Collision.hold_bridge(want_x, want_y, s.ax, s.ay, s.hx, s.hy, s.length)
		end
		-- Only a moving chase needs to recheck traffic that left the probe.
		-- A rear-view cut or a parked shot needs an immediate wall answer.
		local pursuit = grounded and not s.behind and not s.reverse_view and s.speed > 1
		s.x, s.y, s.cz = Collision.solve(dt, ctx, cfg, s.ax, s.ay, s.az, s.top, want_x, want_y, want_z, pursuit)
		-- The player's pitch was framed before the ceiling lowered the boom.
		reaim(framed_x, framed_y, framed_z)
		if grounded and cfg.fx_strength > 0.001 and not s.behind and not s.reversing
			and s.flip < 0.02 and s.burnout < 0.02 and s.spin_k < 0.02
			and not look_input() and math.abs(s.look) < math.rad(2) and math.abs(s.look_pitch) < 2 then
			if zoom > 0 then
				interrupted = true
				-- Measure the solved boom, not its target. A wall has already
				-- tightened the shot, and the chase lens must still see the road.
				local reach = math.sqrt((s.x - s.ax)^2 + (s.y - s.ay)^2)
				local room = smoothstep((reach - math.max(s.back + 1.5, s.dist * 0.7)) / 2)
				local weight = room * math.min(1, cfg.fx_strength / 1.5) * (1 - Dynamics.state().boost)
				-- Leave the corner exit in frame. A landing that already
				-- compressed the lens counts toward the same downward stroke.
				weight *= 1 - smoothstep(math.abs(Cinema.out.pan) / 3.4)
				s.fov -= math.min(2.5, math.max(0, (s.fov - 40) * 0.25)) * zoom * weight
				s.pitch -= math.max(0, 0.8 * compression * weight + math.min(0, Cinema.out.pitch))
			end
		end
	end
	if high_shot(key) then
		if Collision.canopy_busy() then
			s.canopy_ease = true
		end
		if s.canopy_ease then
			if s.canopy_x == nil or s.canopy_y == nil then
				s.canopy_x, s.canopy_y = s.x, s.y
			end
			-- Follow the car, and only ease the dodge itself.
			local follow_x = (s.canopy_x :: number) + (s.ax - (s.canopy_ax or s.ax))
			local follow_y = (s.canopy_y :: number) + (s.ay - (s.canopy_ay or s.ay))
			local max_step = 18.0 * dt
			local dx, dy = s.x - follow_x, s.y - follow_y
			local dist = math.sqrt(dx * dx + dy * dy)
			if dist > max_step and dist > 1e-4 then
				s.x = follow_x + dx / dist * max_step
				s.y = follow_y + dy / dist * max_step
			end
			s.canopy_x, s.canopy_y = s.x, s.y
			if not Collision.canopy_busy() and dist < 0.2 then
				s.canopy_ease = false
			end
		else
			s.canopy_x, s.canopy_y = s.x, s.y
		end
		s.canopy_ax, s.canopy_ay = s.ax, s.ay
	else
		s.canopy_x, s.canopy_y = nil, nil
		s.canopy_ease = false
	end
	-- Solve the entire chase first, even during a cut. The director may
	-- replace the final pose but never the follow spring or its anchor.
	if Cinema.active(key) and road then
		s.movie = true
		Director.update(dt, ctx, s, Dynamics.state(), interrupted or both)
	end
end

local function stop_return_blend()
	s.blend_t = 0.0
	s.blend_dur = 0.0
	s.blend_out = false
	s.preset_glide = false
	s.to_ok = false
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

-- The gameplay camera that will take the screen. While CineCam is still rendering this is
-- the handoff target. A drive-by uses that same camera.
local function gameplay_pose(strict: boolean?): (boolean, number, number, number, number, number, number, number)
	local ok_c, x, y, z = call("CAMERA::GET_GAMEPLAY_CAM_COORD", "->v3")
	local ok_r, pitch, roll, yaw = call("CAMERA::GET_GAMEPLAY_CAM_ROT", "i32->v3", ROT_ORDER)
	local ok_f, fov = call("CAMERA::GET_GAMEPLAY_CAM_FOV", "->f32")
	if not (ok_c and ok_r and ok_f) then
		return false, 0, 0, 0, 0, 0, 0, 50
	end
	if type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" then
		return false, 0, 0, 0, 0, 0, 0, 50
	end
	if type(pitch) ~= "number" or type(yaw) ~= "number" or type(fov) ~= "number" then
		return false, 0, 0, 0, 0, 0, 0, 50
	end
	if x-x ~= 0 or y-y ~= 0 or z-z ~= 0 or pitch-pitch ~= 0 or yaw-yaw ~= 0 or fov-fov ~= 0 then
		return false, 0, 0, 0, 0, 0, 0, 50
	end
	if type(roll) ~= "number" or roll-roll ~= 0 then
		if strict then return false, 0, 0, 0, 0, 0, 0, 50 end
		roll = 0
	end
	local pitch_d, roll_d, yaw_d = angles_to_deg(pitch, roll, yaw)
	return true, x, y, z, pitch_d, roll_d, yaw_d, fov_to_deg(fov)
end

local function own_cam_on_screen(): boolean
	return own_cam_rendering()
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
local function store_car_pose(ctx, x: number, y: number, z: number, pitch: number, roll: number, yaw: number, fov: number, dest: boolean)
	local fx, fy, rx, ry, car_yaw = car_axes(ctx)
	local dx, dy = x - ctx.px, y - ctx.py
	local lx = dx * rx + dy * ry
	local ly = dx * fx + dy * fy
	local lz = z - ctx.pz
	local rel_yaw = (yaw - car_yaw + 180) % 360 - 180
	if dest then
		s.to_lx, s.to_ly, s.to_lz = lx, ly, lz
		s.to_yaw, s.to_pitch, s.to_roll, s.to_fov = rel_yaw, pitch, roll, fov
		s.to_ok = true
	else
		s.blend_arc, s.blend_turn = nil, nil
		s.preset_glide = false
		s.from_lx, s.from_ly, s.from_lz = lx, ly, lz
		s.from_yaw, s.from_pitch, s.from_roll, s.from_fov = rel_yaw, pitch, roll, fov
	end
end

local function previous_vehicle(ctx)
	if written.veh ~= ctx.veh or not s.rendering or not written.x then return false end
	local dx, dy, dz = ctx.px - written.px, ctx.py - written.py, ctx.pz - written.pz
	return dx * dx + dy * dy + dz * dz < SNAP_DISTANCE * SNAP_DISTANCE
end

-- The game can return the last write before this tick's lens has been drawn.
-- Subtracting today's car position from that shot adds a frame of travel to
-- the start of a phone glide. Only rebase a confirmed CineCam write.
local function store_visible_pose(ctx, x, y, z, pitch, roll, yaw, fov)
	local matched = previous_vehicle(ctx) and math.abs(x - written.x) < 0.01
		and math.abs(y - written.y) < 0.01 and math.abs(z - written.z) < 0.01
	store_car_pose(if matched then written else ctx, x, y, z, pitch, roll, yaw, fov, false)
end

local function begin_return_blend(ctx, ease_ms: number): boolean
	local ok, x, y, z, pitch, roll, yaw, fov = rendered_pose()
	if not ok then
		stop_return_blend()
		return false
	end
	store_visible_pose(ctx, x, y, z, pitch, roll, yaw, fov)
	s.blend_out = false
	s.blend_t = 0.0
	s.blend_dur = math.max(ease_ms, 1) / 1000
	return true
end

-- Vanilla pose for the exit glide. If the game camera already has the screen, that shot
-- is the one on screen. Otherwise the gameplay camera is the target.
local function handoff_pose(): (boolean, number, number, number, number, number, number, number)
	if not own_cam_on_screen() then
		return rendered_pose()
	end
	local ok, x, y, z, pitch, roll, yaw, fov = gameplay_pose()
	if ok then
		return true, x, y, z, pitch, roll, yaw, fov
	end
	return rendered_pose()
end

local function begin_exit_blend(ctx, ease_ms: number): boolean
	local ok, x, y, z, pitch, roll, yaw, fov = rendered_pose()
	if not ok then
		stop_return_blend()
		return false
	end
	store_visible_pose(ctx, x, y, z, pitch, roll, yaw, fov)
	local tok, tx, ty, tz, tp, tr, tyaw, tfov = handoff_pose()
	if not tok then
		stop_return_blend()
		return false
	end
	-- A failed gameplay read that falls back to the CineCam shot would glide nowhere.
	if own_cam_on_screen() then
		local same = math.abs(tx - x) < 0.02 and math.abs(ty - y) < 0.02 and math.abs(tz - z) < 0.02
		if same and math.abs(tyaw - yaw) < 0.5 then
			stop_return_blend()
			return false
		end
	end
	store_car_pose(ctx, tx, ty, tz, tp, tr, tyaw, tfov, true)
	s.blend_out = true
	s.blend_t = 0.0
	s.blend_dur = math.max(ease_ms, 1) / 1000
	return true
end

-- For opposite views a straight chord cuts through the cabin. Curve the
-- glide around the vehicle, retaining the exact endpoints and short glides.
local function blend_xy(ctx, x: number, y: number, tx: number, ty: number, k: number): (number, number)
	local ax, ay, bx, by = x - ctx.px, y - ctx.py, tx - ctx.px, ty - ctx.py
	local from, to = math.sqrt(ax * ax + ay * ay), math.sqrt(bx * bx + by * by)
	local lx, ly = x + (tx - x) * k, y + (ty - y) * k
	if from < 0.1 or to < 0.1 then
		return lx, ly
	end
	local angle = math.atan2(ay, ax)
	local previous = s.blend_arc or 0
	local turn = previous + wrap_pi(math.atan2(by, bx) - angle - previous)
	s.blend_arc = turn
	local curve = smoothstep((math.abs(turn) - math.rad(45)) / math.rad(45))
	local radius = from + (to - from) * k
	angle += turn * k
	return lx + (ctx.px + radius * math.cos(angle) - lx) * curve,
		ly + (ctx.py + radius * math.sin(angle) - ly) * curve
end

-- Give large changes of height, reach or angle more time than a nearby
-- preset. Measure the solved endpoint, including flight and body fit.
local function preset_duration(ctx, base)
	local fx, fy, rx, ry, heading = car_axes(ctx)
	local dx = s.x - ctx.px - rx*s.from_lx - fx*s.from_ly
	local dy = s.y - ctx.py - ry*s.from_lx - fy*s.from_ly
	local dz = s.cz - ctx.pz - s.from_lz
	local travel = math.sqrt(dx*dx + dy*dy + dz*dz)
	local turn = math.abs((s.view_yaw - heading - s.from_yaw + 180) % 360 - 180)
	local swing = math.max(turn, math.abs(s.pitch-s.from_pitch), math.abs(s.fov-s.from_fov))
	local extra = math.max(smoothstep((travel-2)/20), smoothstep((swing-20)/65))
	return math.min(1.5, base + .7*extra)
end

-- Interpolate the boom around the car's focus, not along a chord between
-- lenses. Elevation and pitch then move together even on a 100 ft climb.
local function preset_position(ctx, x, y, z, k)
	local focus = ctx.pz + Collision.focus_height(s.top)
	local ax, ay, az = x-ctx.px, y-ctx.py, z-focus
	local bx, by, bz = s.x-ctx.px, s.y-ctx.py, s.cz-focus
	local a, b = math.sqrt(ax*ax + ay*ay), math.sqrt(bx*bx + by*by)
	local start = math.atan2(ay, ax)
	local prev = s.blend_arc or 0
	s.blend_arc = prev + wrap_pi(math.atan2(by,bx) - start - prev)
	local angle = start + s.blend_arc*k
	local tilt = math.atan2(az,a)*(1-k) + math.atan2(bz,b)*k
	local radius = math.sqrt(a*a+az*az)*(1-k) + math.sqrt(b*b+bz*bz)*k
	local flat = radius*math.cos(tilt)
	return ctx.px + flat*math.cos(angle), ctx.py + flat*math.sin(angle), focus + radius*math.sin(tilt)
end

local function return_blend_pose(ctx): (number, number, number, number, number, number, number)
	local fx, fy, rx, ry, car_yaw = car_axes(ctx)
	local from_x = ctx.px + rx * s.from_lx + fx * s.from_ly
	local from_y = ctx.py + ry * s.from_lx + fy * s.from_ly
	local from_z = ctx.pz + s.from_lz
	local from_yaw = car_yaw + s.from_yaw
	local k = if s.blend_dur > 0 then smoothstep(s.blend_t / s.blend_dur) else 1
	local x, y, z
	if s.preset_glide then
		x, y, z = preset_position(ctx, from_x, from_y, from_z, k)
	else
		x, y = blend_xy(ctx, from_x, from_y, s.x, s.y, k)
		z = from_z + (s.cz - from_z) * k
	end
	return x, y, z,
		s.from_pitch + (s.pitch - s.from_pitch) * k,
		s.from_roll + (s.roll - s.from_roll) * k,
		blend_yaw(from_yaw, s.view_yaw, k),
		s.from_fov + (s.fov - s.from_fov) * k
end

local function exit_blend_pose(ctx): (number, number, number, number, number, number, number)
	local tok, tx, ty, tz, tp, tr, tyaw, tfov = handoff_pose()
	if tok then
		store_car_pose(ctx, tx, ty, tz, tp, tr, tyaw, tfov, true)
	end
	local fx, fy, rx, ry, car_yaw = car_axes(ctx)
	local from_x = ctx.px + rx * s.from_lx + fx * s.from_ly
	local from_y = ctx.py + ry * s.from_lx + fy * s.from_ly
	local from_z = ctx.pz + s.from_lz
	local from_yaw = car_yaw + s.from_yaw
	local to_x = ctx.px + rx * s.to_lx + fx * s.to_ly
	local to_y = ctx.py + ry * s.to_lx + fy * s.to_ly
	local to_z = ctx.pz + s.to_lz
	local to_yaw = car_yaw + s.to_yaw
	local k = if s.blend_dur > 0 then smoothstep(s.blend_t / s.blend_dur) else 1
	local x, y = blend_xy(ctx, from_x, from_y, to_x, to_y, k)
	return x, y,
		from_z + (to_z - from_z) * k,
		s.from_pitch + (s.to_pitch - s.from_pitch) * k,
		s.from_roll + (s.to_roll - s.from_roll) * k,
		blend_yaw(from_yaw, to_yaw, k),
		s.from_fov + (s.to_fov - s.from_fov) * k
end

-- Place the camera in the world every tick. Attaching it to the vehicle made the whole
-- driving picture smear, so the camera stays free and DETACH_CAM clears any leftover attach
-- from a hot reload. ("i32->" and "i32,v3,b->", verified.)
local function write_pose(ctx, x: number, y: number, z: number, pitch: number, roll: number, yaw: number, fov: number)
	local cam = s.cam :: number
	if s.needs_detach then
		call("CAMERA::DETACH_CAM", "i32->", cam)
		s.needs_detach = false
	end
	-- A fat near plane slices the car on every view except the long cinematic lens.
	-- A high flight camera can take a thicker near plane, which keeps depth and fog stable.
	local near = NEAR_CLIP
	if aerial_shot(s.render_key) then
		local dx, dy, dz = x - ctx.px, y - ctx.py, z - ctx.pz
		local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
		if dist > 8.0 then
			near = math.clamp(dist * 0.012, NEAR_CLIP, FLIGHT_NEAR_CLIP)
		end
	end
	local before_x, before_y, before_z = x, y, z
	x, y, z = Collision.clear_lens(ctx, x, y, z, near)
	if ctx.trace then
		local p, w, d = ctx.trace.solved, ctx.trace.write, ctx.trace.data
		p.x, p.y, p.z = s.x, s.y, s.cz
		p.pitch, p.roll, p.yaw, p.fov = s.pitch, s.roll, s.view_yaw, s.fov
		w.x, w.y, w.z = x, y, z
		w.pitch, w.roll, w.yaw, w.fov = pitch, roll, yaw, fov
		d.preset, d.rear = s.render_key, s.behind
		d.own, d.glide = own_cam_on_screen(), s.blend_dur > 0
		d.final = math.sqrt((x-before_x)^2 + (y-before_y)^2 + (z-before_z)^2)
	end
	if s.blend_dur <= 0 then
		s.x, s.y, s.cz = x, y, z
	end
	call("CAMERA::SET_CAM_COORD", "i32,v3,b->", cam, x, y, z, false)
	written.veh, written.preset = ctx.veh, s.render_key
	written.px, written.py, written.pz = ctx.px, ctx.py, ctx.pz
	written.fx, written.fy = ctx.fx, ctx.fy
	written.x, written.y, written.z = x, y, z
	written.pitch, written.roll, written.yaw, written.fov = pitch, roll, yaw, fov
	call("CAMERA::SET_CAM_ROT", "i32,v3,i32,b->", cam, math.rad(pitch), math.rad(roll), math.rad(yaw), ROT_ORDER, false)
	call("CAMERA::SET_CAM_FOV", "i32,f32->", cam, fov)
	call("CAMERA::SET_CAM_NEAR_CLIP", "i32,f32->", cam, near)
	if not s.blur_cleared then
		call("CAMERA::SET_CAM_MOTION_BLUR_STRENGTH", "i32,f32->", cam, 0.0)
		s.blur_cleared = true
	end
end

local function apply_pose(ctx)
	write_pose(ctx, s.x, s.y, s.cz, s.pitch, s.roll, s.view_yaw, s.fov)
end

local function apply_return_blend(ctx, dt: number, first: boolean)
	if not first then
		s.blend_t += dt
	end
	write_pose(ctx, return_blend_pose(ctx))
	if s.blend_t >= s.blend_dur then
		stop_return_blend()
		apply_pose(ctx)
	end
end

local function apply_exit_blend(ctx, dt: number, first: boolean)
	if not first then
		s.blend_t += dt
	end
	write_pose(ctx, exit_blend_pose(ctx))
	if s.blend_t >= s.blend_dur then
		stop_return_blend()
		render(false, 0)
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
		vise.log("cinecam: CREATE_CAMERA_WITH_PARAMS failed (" .. tostring(cam) .. ")")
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
		framing = s.framing,
	}
end

function Camera.adopt(state)
	if type(state) ~= "table" then
		return
	end
	if type(state.cam) == "number" then
		s.cam = state.cam
		s.rendering = state.rendering == true
		s.framing = state.framing == true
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
	if on ~= s.desired then
		s.framing_why, s.framing_echo_time = "", 0
	end
	s.desired = on
end

function Camera.toggle(): boolean
	Camera.set_desired(not s.desired)
	return s.desired
end

function Camera.rendering(): boolean
	return s.rendering
end

-- The pose written this tick, when the CineCam view is fully on screen (no ease running).
function Camera.settled_pose(): (boolean, number, number, number, number, number, number, number)
	local settled = s.cam ~= nil and s.rendering and s.blend_dur <= 0 and clock >= s.settled_at
	return settled, s.x, s.y, s.cz, s.pitch, s.view_yaw, s.fov, s.roll
end

function Camera.handle(): number?
	return s.cam
end

-- CineCam leaves world streaming to the game on every shot.
function Camera.streaming(): boolean
	return false
end

-- Releases the camera right away (restore_all, script removal).
function Camera.shutdown()
	Vanilla.release()
	destroy_now()
	reset_motion()
	s.desired = false
end

-- A cutscene or scripted scene has the screen. Drops the camera at once and keeps `desired`,
-- so the view comes back after the scene. foreign: another script's camera is on screen.
-- RENDER_SCRIPT_CAMS false would cut that camera off too, so it is left alone.
function Camera.yield_to_scene(foreign: boolean)
	Vanilla.release()
	-- On a reload during customization, any streaming focus belongs to
	-- the game. Never clear it as part of the legacy one-time cleanup.
	s.stream_handed_back = true
	if s.rendering and not foreign then
		render(false, 0)
	end
	s.rendering = false
	destroy_now()
	reset_motion()
end

-- The native lens position can trail the car, the look angle, or both.
-- Measure its lateral offset in the frame it came from, then use the
-- current native rotation to place the lens. Never steer it with the car.
local function framing_offset(dx, dy, a)
	local c, s = math.cos(a), math.sin(a)
	return dx*c + dy*s, dx*s - dy*c
end

-- Camera position, rotation and the car can be sampled at different
-- fractions of a frame. Project the discrepancy onto each possible
-- motion, then check the actual offset at that time (including yaw wrap).
-- This changes the reference for measuring the offset, never the live look.
local function framing_match(f, ctx, dx, dy, up, a, side, depth)
	local ds, dd = side-f.side, depth-f.depth
	local error2 = ds*ds + dd*dd
	local mx, my, mz = ctx.px-f.px, ctx.py-f.py, ctx.pz-f.pz
	if error2 < .001^2 or (math.abs(ds) < .001 and math.abs(mz) < .001) then return side, depth, up end
	local turn = wrap_pi(f.angle-a)
	if math.abs(turn) > math.rad(20) then return side, depth, up end
	local best = math.min(.05^2, error2*.16)
	local corrected, back, height = side, depth, up
	local function match(tx,ty,tz,angle)
		local lastSide,lastDepth = framing_offset(dx+tx,dy+ty,a+angle)
		local sx,sy = lastSide-side,lastDepth-depth
		local span = sx*sx+sy*sy
		if span < 1e-8 then return end
		local age = math.clamp(-(ds*sx+dd*sy)/span,0,1)
		local lateral,distance = framing_offset(dx+tx*age,dy+ty*age,a+angle*age)
		local residual = (lateral-f.side)^2+(distance-f.depth)^2
		if residual < best and math.abs(lateral-f.side) <= math.max(.001,math.abs(ds)) then
			best = residual
			-- The native boom can also stretch slightly as the car speeds
			-- up. Don't accumulate its projection as a sideways drift.
			corrected = if residual < .02^2 then f.side else lateral
			back = distance
			local adjusted = up+tz*age
			height = if math.abs(adjusted-f.up) < math.abs(up-f.up) then adjusted else up
		end
	end
	match(mx,my,mz,0)
	if turn ~= 0 then
		match(0,0,0,turn)
		match(mx,my,mz,turn)
	end
	return corrected,back,height
end

local function framing_axes(ctx, x, y, z, pitch, yaw)
	local f = framing_sample
	local a = math.rad(yaw)
	local dx, dy = x - ctx.px, y - ctx.py
	local side, depth = framing_offset(dx, dy, a)
	local same = f.veh == ctx.veh
	local repeated = same and x == f.x and y == f.y and z == f.z
	if repeated and ctx.game_frame ~= nil and ctx.game_frame == f.frame and yaw == f.raw then
		return f.side, f.up + ctx.pz, math.deg(f.angle)
	end
	local consecutive = same and (ctx.game_frame == nil or f.frame == nil or ctx.game_frame == f.frame + 1)
		and (ctx.px-f.px)^2 + (ctx.py-f.py)^2 + (ctx.pz-f.pz)^2 < SNAP_DISTANCE^2
	local up = z - ctx.pz
	if consecutive then
		-- Only repair a missing rotation after two consistent native steps.
		-- A live stick, mouse, or rear look always owns the angle.
		if yaw == f.raw and pitch == f.pitch and f.steady and not ctx.rear_hold
			and math.abs(look_action(INPUT_LOOK_LR)) < .001 and math.abs(look_action(INPUT_LOOK_UD)) < .001
			and math.abs(pad_axis("RX")) < .12 and math.abs(pad_axis("RY")) < .12 then
			local nextAngle = wrap_pi(f.angle + f.step)
			local lateral, back = framing_offset(dx, dy, nextAngle)
			local agrees = math.abs(lateral-f.side) < .01 and math.abs(back-f.depth) < .01
				and math.abs(side-f.side) > .035
			local heading = math.atan2(-ctx.fx,ctx.fy)
			local turning = math.abs(wrap_pi(heading-f.heading)-f.step) < math.abs(f.step)*.2
			if agrees or (repeated and turning and (ctx.px-f.px)^2 + (ctx.py-f.py)^2 > .001) then
				a, side, depth = nextAngle, lateral, back
			end
		end

		side, depth, up = framing_match(f, ctx, dx, dy, up, a, side, depth)
	end
	local step = if consecutive then wrap_pi(a - f.angle) else 0
	f.steady = consecutive and yaw ~= f.raw and math.abs(step) > .0005
		and math.abs(step) < math.rad(4) and math.abs(step - f.step) < math.rad(.1)
	f.veh, f.frame, f.step = ctx.veh, ctx.game_frame, step
	f.heading = math.atan2(-ctx.fx,ctx.fy)
	f.px, f.py, f.pz = ctx.px, ctx.py, ctx.pz
	f.x, f.y, f.z, f.pitch, f.raw = x, y, z, pitch, yaw
	f.side, f.depth, f.up, f.angle = side, depth, up, a
	return side, ctx.pz + up, math.deg(a)
end

-- VISE exposes no follow-camera distance/FOV setters. Mirror the live game
-- shot on a fresh handle, outside the chase solver, blends and lens filters.
local function framing_tick(dt, ctx, cfg, suspended)
	local _, first = call("CAMERA::IS_FIRST_PERSON_CAMERA_ACTIVE", "->b")
	if not s.desired or suspended or first == true or ctx.focus or ctx.aim_cam or ctx.free_aim then
		s.framing_echo_time = 0
		if s.cam then Camera.yield_to_scene(ctx.focus_taken == true or not own_cam_on_screen()) end
		return
	end
	-- Once yielded, getters necessarily look independent. Only retry after
	-- a vehicle change, an explicit toggle or leaving this mode.
	if s.framing_why ~= "" then return end
	local ok, x, y, z, pitch, roll, yaw, fov = gameplay_pose(true)
	local side
	if not ok or fov <= 0 or fov >= 180 then
		s.framing_why = "gameplay camera samples unavailable"
	elseif s.rendering and s.framing_adjusted and math.abs(fov - s.fov) < .001
		and math.abs(x - s.x) < .001 and math.abs(y - s.y) < .001 and math.abs(z - s.cz) < .001
		and math.abs(pitch - s.pitch) < .001 and math.abs((yaw - s.view_yaw + 180) % 360 - 180) < .001 then
		-- An exact copy of an adjusted shot may be feedback. Matching
		-- unmodified gameplay is normal when the sliders already agree.
		s.framing_echo_time += dt
		if s.framing_echo_time >= .1 or framing_sample.veh ~= ctx.veh then
			s.framing_why = "gameplay camera samples follow CineCam"
		else
			-- Keep the last genuine offset with the moving car during a brief
			-- echo. Leaving the camera at its last world position freezes it.
			side, z, roll = framing_sample.side, ctx.pz + framing_sample.up, s.roll
		end
	end
	if s.framing_why ~= "" then
		if s.cam then Camera.yield_to_scene(not own_cam_on_screen()) end
		return
	end
	-- Replace only the horizontal depth. Keep the native lateral offset,
	-- world height and all three angles, even during look-around and roll.
	if side == nil then
		s.framing_echo_time = 0
		side, z, yaw = framing_axes(ctx, x, y, z, pitch, yaw)
	end
	local backX, backY = math.sin(math.rad(yaw)), -math.cos(math.rad(yaw))
	local wx = ctx.px + backX * cfg.cam_distance - backY * side
	local wy = ctx.py + backY * cfg.cam_distance + backX * side
	s.x, s.y, s.cz = Collision.framing_lens(ctx, wx, wy, z, NEAR_CLIP, backX, backY)
	s.framing_adjusted = s.framing_echo_time > 0 or (s.x - x)^2 + (s.y - y)^2 > 1e-6 or math.abs(cfg.cam_fov - fov) > .001
	s.pitch, s.roll, s.view_yaw, s.fov = pitch, roll, yaw, cfg.cam_fov
	s.dist = (s.x - ctx.px) * backX + (s.y - ctx.py) * backY
	s.height, s.look_src = z - ctx.pz, "game"
	if not s.cam and not create(cfg) then s.desired = false return end
	call("CAMERA::SET_CAM_COORD", "i32,v3,b->", s.cam, s.x, s.y, z, false)
	call("CAMERA::SET_CAM_ROT", "i32,v3,i32,b->", s.cam, math.rad(pitch), math.rad(roll), math.rad(yaw), ROT_ORDER, false)
	call("CAMERA::SET_CAM_FOV", "i32,f32->", s.cam, s.fov)
	call("CAMERA::SET_CAM_NEAR_CLIP", "i32,f32->", s.cam, NEAR_CLIP)
	if not s.rendering then render(true, 0) end
end

-- ctx: in_vehicle, px, py, pz, fx, fy, clock. cfg: Config.values.
-- suspended: combat has the view. ease_ms: ease for a suspend change made this tick, or nil.
local function stock_pose(ctx)
	if not ctx.crash_safe or not Camera.road_car(ctx) or ctx.autodrive or ctx.aim_cam or ctx.free_aim
		or ctx.rear_hold or math.abs(ctx.fz or 0) > 0.04 or not ctx.motion or ctx.motion.speed > 0.15
		or s.rendering or clock < s.settled_at then return nil end
	local ok, game = call("CAMERA::IS_GAMEPLAY_CAM_RENDERING", "->b")
	if not ok or not game then return nil end
	local valid, x, y, z, pitch, roll, yaw, fov = rendered_pose()
	if not valid then return nil end
	local fx, fy, rx, ry, heading = car_axes(ctx)
	local dx, dy = x - ctx.px, y - ctx.py
	local distance = -(dx * fx + dy * fy)
	if distance < s.back + Collision.gap() or math.abs(dx * rx + dy * ry) > 0.35
		or math.abs(roll) > 2 or math.abs((yaw - heading + 180) % 360 - 180) > 3 then return nil end
	return { cam_distance = distance, cam_height = z - ctx.pz, cam_pitch = pitch, cam_fov = fov }
end

local function stock_view(dt, ctx, cfg, suspended)
	local key = Presets.active_key()
	if not Vanilla.active(key) or suspended or not ctx.in_vehicle or not cfg.cam_enabled then
		Vanilla.release()
	elseif not s.desired then
		if Vanilla.native(key) then Vanilla.release() end
		if Vanilla.sample(dt, ctx, stock_pose(ctx)) then Presets.refresh_stock() end
	elseif Vanilla.native(key) then
		if Presets.modified() then Vanilla.release() end
		-- The matching stock camera cannot fall behind the car. Boost takes the script shot.
		local boost_speed = if ctx.motion then ctx.motion.vx * ctx.fx + ctx.motion.vy * ctx.fy else 0
		if cfg.nos_enabled and Catch.wants(key, ctx.nitro == true, boost_speed) then
			Vanilla.release()
			-- Native mode skips the pose solver. Seed its forward speed so
			-- boost doesn't wait for the follow filter to warm up again.
			s.speed = boost_speed
			return false, true
		end
	elseif s.stockOff and Presets.measured_stock() and not Presets.modified() then
		Vanilla.resume(key, stock_pose(ctx))
	else
		Vanilla.release()
	end
	s.stockOff = not s.desired and Vanilla.active(key)
	return Vanilla.native(key)
end

-- Resolve the committed source before checking for stale previews. Neither
-- class borrowing nor the live height limits ever see the candidate.
function Camera.sync_source(ctx, cfg)
	if ctx.in_vehicle then
		measure_vehicle(ctx.veh, ctx.boat == true)
		Scenarios.sync(if Scenarios.pinned() ~= nil then Scenarios.pinned() :: string else s.category)
		-- Each new vehicle comes up on its class default.
		if ctx.veh ~= s.preset_veh then
			s.preset_veh = ctx.veh
			Vanilla.vehicle(s.model)
			Presets.refresh_stock()
			s.framing_why, s.framing_echo_time = "", 0
			Presets.new_vehicle()
		end
		local fallback = nil
		if s.rider_boat then
			fallback = "b:rider_close"
		elseif s.rider_bike then
			fallback = "b:rider_far"
		elseif s.rider_scooter then
			fallback = "b:scooter"
		end
		Presets.sync_class(Camera.category(), fallback)
	end
	Presets.sync_height_mode()
end

-- A return from vanilla, and a handoff back to it, use that ease as the glide.
-- clean: the game needs exclusive control. Streaming is left to it at once, and once the screen
-- is handed back the script camera is destroyed instead of kept active and posed every tick.
function Camera.tick(dt: number, ctx, cfg, suspended: boolean, ease_ms: number?, clean: boolean?, previewKey: string?)
	clock = ctx.clock
	local framing = cfg.cam_framing_only == true and cfg.cam_enabled and ctx.in_vehicle
	if s.framing ~= framing then
		-- An old handle retains its near clip and blur even after the solver
		-- stops. Release it and all motion state, including crash slow time.
		Vanilla.release()
		if s.cam and (ctx.focus_taken or not own_cam_on_screen()) then s.rendering = false end
		destroy_now()
		reset_motion()
		Collision.note_body(s.body)
		s.framing, s.previewing, s.stockOff = framing, false, false
		s.drunk, s.drunk_t = 0, 0
		s.framing_why, s.framing_echo_time = "", 0
	end
	if framing then
		if s.cam and not cam_exists() then
			s.cam, s.rendering = nil, false
		end
		framing_tick(dt, ctx, cfg, suspended)
		return
	end
	input_mode(cfg)
	autocenter_mode(cfg)
	if s.destroy_at ~= nil and ctx.clock >= s.destroy_at then
		destroy_now()
	end
	local nextKey = previewKey or Presets.active_key()
	if s.previewing and nextKey ~= s.render_key then
		-- Do not carry a drone position, lens interpolation or collision
		-- history from the preview into a different vehicle or live shot.
		local frame, distance, height = s.frame_key, s.frame_distance, s.frame_height
		reset_motion(true) -- preserve the visible preview as the glide origin
		s.frame_key, s.frame_distance, s.frame_height = frame, distance, height
		Collision.note_body(s.body)
	end
	s.previewing = previewKey ~= nil
	s.render_key = nextKey
	if s.movie and (not Cinema.active(s.render_key) or suspended or not s.desired
		or not cfg.cam_enabled or not ctx.in_vehicle or s.boat or s.heli or s.plane) then
		Director.reset()
		s.movie = false
	end
	if not s.previewing then
		local native, boosting = stock_view(dt, ctx, cfg, suspended)
		if native then
			if cfg.crash_slowmo and ctx.crash_safe and s.desired and clock >= s.settled_at then
				Crash.tick(dt, ctx, cfg, nextKey, nil)
			end
			return
		end
		-- Finish taking the stock shot before the NOS gap starts closing. Both shots match, so
		-- the move is short.
		if boosting then ease_ms = math.min(ease_ms or cfg.blend_seconds * 1000, 100) end
	end

	-- Hand input and rendering to the game now. Its native ease needs the
	-- outgoing handle until it finishes, but no more CineCam pose writes.
	if ctx.focus then
		if s.cam == nil or s.destroy_at ~= nil then return end
		if ctx.focus_taken then
			local ok, game = call("CAMERA::IS_GAMEPLAY_CAM_RENDERING", "->b")
			Camera.yield_to_scene(not ok or not game)
		elseif s.rendering and (ease_ms or 0) > 0 and own_cam_on_screen() then
			render(false, ease_ms)
			s.destroy_at = clock + ease_ms / 1000 + 1 / 30
			reset_motion()
		else
			Camera.yield_to_scene(false)
		end
		return
	end

	if not ctx.in_vehicle or not cfg.cam_enabled then
		if not ctx.in_vehicle then
			s.preset_veh = nil
			Presets.sync_ride_borrow(nil)
			Presets.sync_height_mode()
			Scenarios.leave()
			measure_vehicle(nil)
		end
		if s.cam ~= nil then
			if s.destroy_at == nil then
				if s.rendering and own_cam_on_screen() then
					-- Our shot is still up. Ease it off so the game's
					-- 3rd-person view can take over.
					render(false, LEAVE_VEHICLE_MS)
					s.destroy_at = ctx.clock + LEAVE_VEHICLE_MS / 1000 + 0.1
				else
					-- The exit animation, a shop, or a cutscene already
					-- owns the screen. Do not switch that camera off.
					Camera.yield_to_scene(true)
				end
			elseif not cam_exists() then
				destroy_now()
			elseif s.rendering and not own_cam_on_screen() then
				s.rendering = false
			end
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

	-- The exit glide uses the last rendered pose. Neither solver should read
	-- phone/aim input or pose a hidden camera while vanilla has the screen.
	local should = s.desired and not suspended
	local ms = ease_ms or cfg.blend_seconds * 1000
	if not should and not s.rendering then
		if clean and s.cam ~= nil then
			destroy_now()
		end
		if s.last_x ~= nil then
			reset_motion()
			Collision.note_body(s.body)
		end
		hold_detail(nil, false)
		return
	end
	if should then
		-- The destination solver may be metres away from the visible shot
		-- when a second pick or an override reversal interrupts a glide.
		local switching = written.preset ~= s.render_key and previous_vehicle(ctx)
			and not s.blend_out and not s.behind and not ctx.rear_button and cfg.blend_seconds > 0
		if switching then
			store_car_pose(written, written.x, written.y, written.z,
				written.pitch, written.roll, written.yaw, written.fov, false)
			s.blend_t, s.blend_dur = 0, cfg.blend_seconds
			s.preset_glide = true
		elseif s.preset_glide and (ctx.rear_button or not previous_vehicle(ctx)) then
			stop_return_blend()
		end
		solve_pose(dt, ctx, cfg, switching)
		if switching then s.blend_dur = preset_duration(ctx, cfg.blend_seconds) end
	end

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

	if should and s.blend_out and s.rendering then
		-- Aim ended mid-handoff. Glide back to CineCam from the shot on screen.
		stop_return_blend()
		if ms > 0 and begin_return_blend(ctx, ms) then
			apply_return_blend(ctx, dt, true)
			s.settled_at = clock + ms / 1000 + 0.1
		else
			apply_pose(ctx)
		end
	elseif should and not s.rendering then
		-- Leaving vanilla: match the shot on screen, then glide to CineCam.
		if ms > 0 and begin_return_blend(ctx, ms) then
			apply_return_blend(ctx, dt, true)
			render(true, 0)
			s.settled_at = clock + s.blend_dur + 0.1
		else
			stop_return_blend()
			apply_pose(ctx)
			render(true, ms)
		end
	elseif not should and s.rendering and (ms <= 0 or not own_cam_on_screen()) then
		-- The game has already taken the shot, possibly halfway through a glide.
		stop_return_blend()
		render(false, 0)
	elseif not should and s.rendering and not s.blend_out then
		-- Handing the screen back: glide from the shot on screen to the game camera.
		if begin_exit_blend(ctx, ms) then
			apply_exit_blend(ctx, dt, true)
			s.settled_at = clock + ms / 1000 + 0.1
		else
			-- Echoed gameplay getters: let the engine ease from the visible
			-- frame. Applying the solver target here would finish a return early.
			stop_return_blend()
			render(false, ms)
		end
	elseif not should and s.blend_out and s.rendering then
		apply_exit_blend(ctx, dt, false)
	elseif should and s.blend_dur > 0 then
		apply_return_blend(ctx, dt, false)
	else
		stop_return_blend()
		apply_pose(ctx)
	end
	hold_detail(ctx.veh, s.rendering, ctx, clean)
end

function Camera.vanilla_only(ctx): boolean
	measure_vehicle(ctx.veh, ctx.boat == true)
	return s.vanilla_only
end

-- Use the measured model and seat context, never a preset or a pinned class.
function Camera.road_car(ctx): boolean
	return ctx.in_vehicle and s.veh == ctx.veh and s.car and not s.vanilla_only
		and not (ctx.boat or s.boat or s.heli or s.plane or s.bike or s.quad or s.bicycle)
end

-- Estimate the contact patches from the measured box, not the selected camera class.
local axles = {}
function Camera.axles(ctx)
	if not Camera.road_car(ctx) or not s.sized or s.width <= 0 or s.length <= 0 then return nil end
	axles.back, axles.nose = s.back, s.length - s.back
	axles.rear, axles.front = s.back - s.length * 0.19, axles.nose - s.length * 0.19
	axles.half, axles.track = s.width * 0.5, s.width * 0.42
	axles.top, axles.bottom = s.top, s.bottom + 0.07
	axles.burnout = s.burn_t >= BURNOUT_HOLD
	axles.model, axles.body = s.model, s.body
	return axles
end

function Camera.is_coil(ctx): boolean
	return s.coil and Camera.road_car(ctx)
end

-- Anything with turn signals: cars, trucks CineCam supports, motorcycles and quads.
function Camera.road_vehicle(ctx): boolean
	return ctx.in_vehicle and s.veh == ctx.veh and (s.car or s.bike or s.quad) and not s.vanilla_only
		and not (ctx.boat or s.boat or s.heli or s.plane or s.bicycle)
end

-- Instruments follow the vehicle even when a different camera class is pinned.
function Camera.measured_category(): string?
	return s.measured_category
end

function Camera.category(): string
	return if Scenarios.pinned() ~= nil then Scenarios.pinned() :: string else s.category
end

-- A preset pick can land before the next camera tick. Read the vehicle now so the
-- choice is remembered for the class actually on screen.
local function live_handle(h: any): boolean
	if type(h) == "string" then
		for i = 1, #h do
			if string.byte(h, i) ~= 0 then
				return true
			end
		end
		return false
	end
	return h ~= nil and h ~= 0 and h ~= false
end

function Camera.refresh_class(): string?
	local ok_ped, ped = call("PLAYER::PLAYER_PED_ID", "->h")
	if not ok_ped or not live_handle(ped) then
		return Camera.category()
	end
	local ok_veh, veh = call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
	if not ok_veh or not live_handle(veh) then
		return Camera.category()
	end
	local boat = false
	local ok_m, model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", veh)
	if ok_m and model ~= nil then
		local ok_boat, is_boat = call("VEHICLE::IS_THIS_MODEL_A_BOAT", "u64->b", model)
		boat = ok_boat and is_boat == true
	end
	measure_vehicle(veh, boat)
	if s.vanilla_only then
		Presets.note_class(nil)
		return nil
	end
	return Camera.category()
end

-- Read the actual lens, including mid-glide. The caller uses the vehicle-relative
-- vector for successive-frame distances only. Never put world coordinates in a report.
function Camera.report_frame(ctx, row)
	row.body, row.class = s.body, s.vclass
	local heading = math.atan2(-ctx.fx, ctx.fy)
	row.view = if not s.rendering then "game" elseif s.blend_out then "exit"
		elseif s.blend_dur > 0 then "return" elseif s.behind then "rear"
		elseif s.reverse_view then "reverse" else "cinecam"
	if s.cam ~= nil then
		local ok, on = call("CAMERA::IS_CAM_RENDERING", "i32->b", s.cam)
		if ok and type(on) == "boolean" then
			row.own_screen = on
		end
	end
	if s.rendering then
		row.look = s.look_src
		row.echo = s.echo_live or s.framing_echo_time > 0
		if s.gp_prev and not row.echo then
			row.game_yaw_deg = math.round(math.deg(wrap_pi(s.gp_prev - heading)) * 10) / 10
		end
		if s.gp_prev_pitch and not row.echo then
			row.game_pitch_deg = math.round(math.deg(s.gp_prev_pitch) * 10) / 10
		end
		row.grade_deg = math.round(math.deg(s.car_pitch) * 10) / 10
		Collision.report_frame(row)
	end
	local ok, x, y, z, pitch, _, yaw, fov = rendered_pose()
	if not ok then
		return nil
	end
	local dx, dy, dz = x - ctx.px, y - ctx.py, z - ctx.pz
	row.range_cm = math.round(math.sqrt(dx * dx + dy * dy + dz * dz) * 100)
	row.height_cm = math.round(dz * 100)
	row.pitch_deg = math.round(pitch * 10) / 10
	row.fov_deg = math.round(fov * 10) / 10
	row.yaw_deg = math.round(math.deg(wrap_pi(math.rad(yaw) - heading)) * 10) / 10
	return dx, dy, dz
end

function Camera.sway_reading()
	if not s.rendering or s.framing then return "blocked", "no_solver" end
	if not s.drunk_ok then return "unsupported", "vehicle" end
	if s.behind then return "blocked", "look_behind" end
	return if s.drunk > 0.01 then "active" else "idle", "sway"
end

function Camera.status(): string
	if s.framing_why ~= "" then return "framing yielded: " .. s.framing_why end
	if s.framing and s.rendering then
		return string.format("Framing only, %s back, %.1f deg FOV", Config.format_distance(s.dist,nil,true),s.fov)
	end
	if s.cam == nil then
		return if s.desired then "wanted (no camera)" else "off"
	end
	if s.rendering then
		local drunk = if s.drunk > 0.01 then string.format(", drunk %.0f%%", s.drunk * 100) else ""
		local burn = if s.burnout > 0.2 then ", burnout " .. s.zoom_now else ""
		local label = if s.behind then "CineCam view (behind)" elseif s.reversing then "CineCam view (reverse)" else "CineCam view"
		local center = if s.ac_mode == "off" then ", center off" elseif s.ac_mode == "1.5" then ", center 1.5 s" else ", center console"
		local input = if s.input_mode == "mkb" then ", input mkb" else ", input controller"
		local pad = ""
		local host = vise.input
		if host ~= nil and host.pad_backend ~= nil then
			local ok, backend = pcall(host.pad_backend)
			if ok and backend ~= nil and tostring(backend) ~= "" then
				pad = ", pad " .. tostring(backend)
			end
		end
		local cat = Scenarios.label(Camera.category())
		local framed = string.format(", %s back, %s up", Config.format_distance(s.dist,nil,true), Config.format_distance(s.height,nil,true))
		local stream = ", stream game"
		local movie = if s.movie then ", movie " .. Director.status() else ""
		return label .. movie .. drunk .. burn .. center .. input .. pad .. ", look " .. s.look_src .. ", " .. cat .. framed .. stream
	end
	return if s.desired then "suspended" else "idle"
end

return Camera
