--!nonstrict
-- CineCam driving camera (Cinematic chase look by default): a scripted camera that floats behind and above the
-- vehicle like a drone and follows a smoothed heading. Backing up keeps that preset shot.
--
-- Rendering is owned here. Callers say whether the player wants the view (`desired`) and
-- whether combat has suspended it. Leaving a vanilla camera starts on the shot already on
-- screen and glides to CineCam. Handing the screen back uses the same glide toward the
-- game camera, so a drive-by leaves as smoothly as it returns. Focus keeps this shot.

local Dynamics = require("cinecam_dynamics")
local Collision = require("cinecam_collision")
local Scenarios = require("cinecam_scenarios")
local Vehicles = require("cinecam_vehicles")
local Presets = require("cinecam_presets")
local Flight = require("cinecam_flight")
local Cinema = require("cinecam_cinema")
local Crash = require("cinecam_crash")

local Camera = {}

local CAM_HASH = vise.joaat("DEFAULT_SCRIPTED_CAMERA")
local ROT_ORDER = 2 -- ZYX, angles in radians on 1.0.2.1
local USER_BLEND_MS = 250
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
local YAW_CATCHUP = math.rad(1.2) -- extra camera turn allowed past the car's own turn, per frame
local YAW_SETTLE = 3.4 -- after a turn, leftover lag eases home instead of stepping at a fixed rate
local YAW_TURNING = math.rad(0.10) -- heading change this frame that still counts as a turn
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
local SLOPE_LOOK = 0.9 -- share of the road pitch added to the camera's own pitch
local ATTITUDE_RATE = 6.0 -- motorcycle wheelie and stoppie follow
local WHEELIE_IN = math.rad(12)
local WHEELIE_FULL = math.rad(28)
local WHEELIE_DROP = 0.48 -- metres the camera lowers on a full wheelie
local STOPPIE_LIFT = 0.62 -- metres the camera rises on a full front-wheel stop
local LOOK_RATE = 5.0 -- how fast distance, height, pitch and FOV glide to new values
local LOOK_EPSILON = 0.0006 -- radians a tick of hidden-camera movement must exceed to count as a move
local MKB_CENTER_IDLE = 1.5 -- MKB may follow a game return only after the mouse has been still this long
local RS_LOOK_DEADZONE = 0.3 -- RS click nudges the stick, so rear-view look waits past that
-- The hidden camera only counts as look while the player moves the stick or the mouse. Crashes,
-- gas, brake, reverse and the game's own directors move it too, and none of that is a look.
local LOOK_STICK = 0.12 -- a stick resting off centre stays under this
local LOOK_MOUSE = 0.002 -- the look controls read a slow mouse this low, and exactly 0 at rest
local LOOK_GRACE = 0.15 -- seconds the hidden camera may keep gliding after the input stops
local LOOK_GLIDE = math.rad(6) -- a bigger step after the input stops is the game, not the tail of the look
local LOOK_GLIDE_PITCH = math.rad(4)
local HOME_TRAVEL = math.rad(2) -- the hidden camera must head home this far before the shot follows
local HOME_TRAVEL_PITCH = 1.0 -- degrees
local HOME_NEAR = math.rad(1.5)
local HOME_RATE = 8.0
local HOME_SPEED = math.rad(240) -- fastest the shot may come home, per second
-- The game turns its hidden camera around for look-behind, and back on release. None of that
-- turn is the player's look, so the stick and mouse are read directly until it is over.
local SWING_TURN = math.rad(150) -- the hidden camera has gone around by here
local SWING_REAR = math.rad(120) -- further out than this it is still on the rear heading
local SWING_STILL = 0.3 -- seconds without movement that end the turn
local SWING_OUT_MAX = 1.5
local LOOK_CUT = math.rad(60) -- a step this large in one tick is a game cut, even mid-look
local MOUSE_TICK = 1 / 60 -- mouse travel is already per frame, so frame time never scales it
local REVERSE_SPIN = math.rad(60) -- a car turning faster than this is spinning, not backing up
-- Chase presets: gas and brake together for half a second
-- drops the camera to a low rear three-quarter shot of the tires and smoke.
-- Flying drone keeps its own shot.
local BURNOUT_HOLD = 0.5
local BURNOUT_IN = 2.0
local BURNOUT_OUT = 2.2
local SPIN_CAM_IN = 1.25 -- the 360 flank shot eases in slower than the burnout drop
local SPIN_CAM_OUT = 1.6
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
	keep_look = 0.0, -- the look to give back when look-behind is released
	keep_pitch = 0.0,
	swing_t = nil :: number?, -- seconds into the game's own look-behind turn, or nil
	swing_from = nil :: number?, -- hidden camera heading against the car when it started
	swing_still = 0.0,
	mouse = false, -- the last look came from the mouse
	behind_logs = 0,
	behind_pad = false, -- look-behind came from the stick click
	echo_at = -math.huge, -- clock of the last echoed gameplay getter
	look_pitch = 0.0, -- degrees of vertical look relative to the preset
	orbit = 0.0, -- look angle around the car, copied from the gameplay camera
	look = 0.0, -- look angle copied from the gameplay camera around the car
	look_src = "idle", -- game, held, or idle: last look while the menu was closed
	echo_logged = false, -- gameplay getters followed the script camera
	echo_yaw_rate = 2.4, -- rad/s at full stick when the hidden camera is the script camera
	echo_pitch_rate = 1.4,
	look_logged = false,
	look_probe = false, -- one driving tick of the hidden camera
	gp_still = 0.0, -- seconds the hidden camera has stayed put
	gp_pitch0 = nil :: number?, -- gameplay pitch when look tracking starts
	look_at = -math.huge, -- clock of the last stick or mouse input
	gp_follow = 0.0, -- 0..1 how much the hidden camera turns with the car on its own
	home_yaw = 0.0, -- radians the hidden camera has travelled back toward the car
	home_pitch = 0.0, -- degrees
	home_out = 0.0, -- radians it has travelled away again
	homing = false, -- the game is bringing its camera home, and the shot follows
	homing_pitch = false,
	focus_look = false, -- Focus centred the hidden camera, which is no return for this look
	focus_at = -math.huge, -- last tick of Focus
	flip_goal = 0.0, -- where the reverse swing was heading when Focus started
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
	spin_k = 0.0, -- 0..1 blend into the 360 shot, eased like the burnout
	spin_sign = 1.0, -- +1 camera on the car's right (a right drift), -1 on the left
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
	body = "sedan", -- catalog / native / class body
	model = nil :: any, -- GET_ENTITY_MODEL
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
	focus_at = nil :: number?,
	focus_wx = nil :: number?, -- last SET_FOCUS_POS_AND_VEL write
	focus_wy = nil :: number?,
	focus_wz = nil :: number?,
	dist = 7.5, -- distance, height, pitch and FOV as currently shown (gliding to the settings)
	height = 1.9,
	pitch_now = -6.0,
	fov_now = 50.0,
	frame_key = nil :: string?, -- preset key, or "unsaved", that owns the framing seed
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
	stepping_aside = false, -- the game has the view, or is getting it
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
	if s.cam ~= nil then
		-- The minimap turns with this camera while it renders, not with the hidden gameplay
		-- camera ("i32,b->", verified at 0x03CD64F0).
		call("CAMERA::SET_CAM_CONTROLS_MINI_MAP_HEADING", "i32,b->", s.cam, on)
	end
	call("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", on, ms > 0, ms, true, false, 0)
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
	hand_stream_back()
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
	s.blend_out = false
	s.to_ok = false
end

local function reset_motion()
	s.yaw = nil
	s.z = nil
	s.flip = 0.0
	s.behind = false
	s.keep_look, s.keep_pitch = 0.0, 0.0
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
	s.spin_k = 0.0
	s.spin_sign = 1.0
	s.gp_prev = nil
	s.gp_prev_pitch = nil
	s.gp_pitch0 = nil
	s.car_prev = nil
	s.gp_still = 0.0
	s.look_at = -math.huge
	s.gp_follow = 0.0
	s.home_yaw, s.home_pitch, s.home_out = 0.0, 0.0, 0.0
	s.homing, s.homing_pitch = false, false
	s.focus_look = false
	s.flip_goal = 0.0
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
	s.blend_t = 0.0
	s.blend_dur = 0.0
	s.blend_out = false
	s.to_ok = false
	s.frame_key = nil
	s.frame_distance = nil
	s.frame_height = nil
	Dynamics.reset()
	Cinema.reset()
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

-- The game keeps 1:1 mouse only while look stays enabled. A script camera must not
-- leave INPUT_LOOK_LR / INPUT_LOOK_UD disabled, or the mouse drops onto the right stick.
local function keep_look_alive()
	for _, pad in { 0, 1, 2 } do
		call("PAD::ENABLE_CONTROL_ACTION", "i32,u32->", pad, INPUT_LOOK_LR)
		call("PAD::ENABLE_CONTROL_ACTION", "i32,u32->", pad, INPUT_LOOK_UD)
	end
end

-- Look itself stays the gameplay camera. These axes only say whether the player is looking.
local function look_control(hash: number): number
	local best = 0.0
	for _, name in { "PAD::GET_CONTROL_UNBOUND_NORMAL", "PAD::GET_CONTROL_NORMAL" } do
		local ok, v = call(name, "i32,u32->f32", 0, hash)
		if ok and type(v) == "number" and v == v and math.abs(v) > math.abs(best) then
			best = math.clamp(v, -1, 1)
		end
	end
	return best
end

local function pad_look(name: string): number
	local input = vise.input
	if input == nil or input.pad_axis == nil then
		return 0
	end
	local v = input.pad_axis(name)
	if type(v) ~= "number" or v ~= v then
		return 0
	end
	return math.clamp(v, -1, 1)
end

local function stick_dead(): number
	return if s.behind then RS_LOOK_DEADZONE else LOOK_STICK
end

-- The look controls carry the mouse and the stick together. Whatever they read past the stick
-- is the mouse, so a pad resting off centre never swallows a slow mouse.
local function mouse_axis(hash: number, stick: number): number
	-- Clicking the stick in also leans it. While it is held, that lean is never a mouse.
	if s.behind_pad and math.max(math.abs(pad_look("RX")), math.abs(pad_look("RY"))) > 0.02 then
		return 0
	end
	local v = look_control(hash)
	return if math.abs(v) > math.abs(stick) * 1.25 + LOOK_MOUSE then v else 0
end

-- True while the player is moving the stick or the mouse.
local function look_input(): boolean
	local rx, ry = pad_look("RX"), pad_look("RY")
	if math.max(math.abs(rx), math.abs(ry)) > stick_dead() then
		return true
	end
	return mouse_axis(INPUT_LOOK_LR, rx) ~= 0 or mouse_axis(INPUT_LOOK_UD, ry) ~= 0
end

-- Which device looked last. Input mode can still say Controller while the mouse is in use.
local function note_device()
	local rx, ry = pad_look("RX"), pad_look("RY")
	if math.max(math.abs(rx), math.abs(ry)) > LOOK_STICK then
		s.mouse = false
	elseif mouse_axis(INPUT_LOOK_LR, rx) ~= 0 or mouse_axis(INPUT_LOOK_UD, ry) ~= 0 then
		s.mouse = true
	end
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
	s.gp_still = 0
	forget_home()
end

-- Ease toward a smaller look, never past it and never faster than the cap.
local function ease_home(from: number, goal: number, cap: number, dt: number): number
	local step = (goal - from) * (1 - math.exp(-HOME_RATE * dt))
	return from + math.clamp(step, -cap * dt, cap * dt)
end

-- Look straight from the stick and the mouse, for when the hidden camera cannot say. Right
-- turns the view right, and up looks up. RAGE yaw grows to the left.
local function axis_look(dt: number): boolean
	local rx, ry = pad_look("RX"), pad_look("RY")
	local dead = stick_dead()
	local yaw_in = if math.abs(rx) > dead then rx * dt else mouse_axis(INPUT_LOOK_LR, rx) * MOUSE_TICK
	local pitch_in = if math.abs(ry) > dead then ry * dt else -mouse_axis(INPUT_LOOK_UD, ry) * MOUSE_TICK
	if yaw_in == 0 and pitch_in == 0 then
		return false
	end
	forget_home()
	s.look = wrap_pi(s.look - yaw_in * s.echo_yaw_rate)
	s.look_pitch = math.clamp(s.look_pitch + math.deg(pitch_in * s.echo_pitch_rate), -LOOK_PITCH_MAX, LOOK_PITCH_MAX)
	return true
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

local FOCUS_HOME_SPEED = 3.0 -- m/s
local FOCUS_HOME_DELAY = 1.0 -- seconds after Focus

-- Look is the hidden gameplay camera's own movement, so its speed stays vanilla. It only
-- counts while the player moves the stick or the mouse. With nobody looking, the shot may
-- follow the game's return toward the car, and that can only make the look smaller. So a
-- crash, gas, brake or the game's reverse swing can never throw the shot off the car.
local function update_look(dt: number, cfg, car_yaw: number, ctx_menu: boolean, focusing: boolean)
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
		vise.log("cinecam: look uses stick and mouse because gameplay getters follow the script camera")
	end
	local gp_yaw, gp_pitch = gameplay_angles()
	local prev_yaw, prev_pitch = s.gp_prev, s.gp_prev_pitch
	s.gp_prev, s.gp_prev_pitch = gp_yaw, gp_pitch

	-- Flying drone, Dynamic drone and Chopper chase keep CineCam's own shot.
	if Flight.active(Presets.active_key()) then
		clear_look()
		s.look_src = "locked"
		return
	end
	if not cfg.cam_look then
		clear_look()
		return
	end
	-- The hidden camera jumps as directors change, and the menu owns the sticks while it is open.
	if s.blend_dur > 0 or ctx_menu then
		s.orbit = s.look
		return
	end
	-- Look-behind takes the stick and the mouse, and nothing else. The game turns its hidden
	-- camera around under this shot, so that camera is never read here.
	if s.behind then
		if axis_look(dt) then
			s.look_at = clock
			s.gp_still = 0
			s.look_src = "game"
		end
		s.orbit = s.look
		return
	end
	if swing_running(dt, gp_yaw, prev_yaw, car_yaw) then
		if axis_look(dt) then
			s.look_at = clock
			s.gp_still = 0
		end
		s.orbit = s.look
		return
	end
	-- Focus and a highlight turn the hidden camera on their own. The shot stays where the
	-- player left it, and only the stick or the mouse moves it.
	if focusing then
		forget_home()
		s.focus_look = true
		s.focus_at = clock
		if axis_look(dt) then
			s.look_at = clock
			s.gp_still = 0
			s.look_src = "game"
		end
		s.orbit = s.look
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
	if s.gp_pitch0 == nil and gp_pitch ~= nil then
		-- Rest pitch is the driving gameplay pitch. A handoff that comes back while the hidden
		-- camera still points at the sky or the road must not make that the new rest.
		local rest = math.rad(cfg.cam_pitch)
		s.gp_pitch0 = if math.abs(gp_pitch - rest) <= math.rad(25) then gp_pitch else rest
	end

	local held = look_input()
	if held then
		s.look_at = clock
		s.focus_look = false
	elseif s.focus_look and s.ac_mode ~= "off" and s.speed > FOCUS_HOME_SPEED and clock - s.focus_at > FOCUS_HOME_DELAY then
		-- Driving on with auto-center: the look eases home as it does after any other look.
		s.focus_look = false
	end
	local still = clock - s.look_at
	local looking = held or still <= LOOK_GRACE
	local moved = false
	-- Echoed gameplay getters are this script camera. Stick and mouse drive look instead.
	if echo then
		if looking then
			moved = axis_look(dt)
		end
	elseif held and gp_yaw ~= nil and prev_yaw ~= nil and math.abs(wrap_pi(gp_yaw - prev_yaw)) > LOOK_CUT then
		-- The game cut its camera while the player was looking. The look stays where it was.
		moved = false
	elseif gp_yaw ~= nil and prev_yaw ~= nil then
		local dyaw = wrap_pi(gp_yaw - prev_yaw)
		local dpitch = if gp_pitch ~= nil and prev_pitch ~= nil then gp_pitch - prev_pitch else 0
		-- After the stick or mouse stops, only the leftover glide counts. A reset or a crash shake is larger.
		local glide = held or (math.abs(dyaw) <= LOOK_GLIDE and math.abs(dpitch) <= LOOK_GLIDE_PITCH)
		local gp_moved = math.abs(dyaw) > LOOK_EPSILON or math.abs(dpitch) > LOOK_EPSILON
		-- A still hidden camera is not a look, even in the grace after the stick stops.
		-- Otherwise that grace cancels a return that already happened.
		if looking and glide and gp_moved then
			forget_home()
			-- A hidden camera that already turns with the car would add that turn as look.
			local yaw_in = dyaw - s.gp_follow * car_delta
			if math.abs(yaw_in) > LOOK_EPSILON then
				s.look = wrap_pi(s.look + yaw_in)
				moved = true
			end
			if math.abs(dpitch) > LOOK_EPSILON then
				s.look_pitch = math.clamp(s.look_pitch + math.deg(dpitch), -LOOK_PITCH_MAX, LOOK_PITCH_MAX)
				moved = true
			end
		elseif not s.behind then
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
			-- Focus can leave the hidden camera centred, and that is no return either.
			if not mouse and not s.focus_look and math.abs(want) < HOME_NEAR and math.abs(s.look) > LOOK_EPSILON then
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
				if not s.focus_look and math.abs(want_pitch) < 1.5 and math.abs(s.look_pitch) > 0.2 then
					s.homing_pitch = true
				end
				local home_p = math.abs(math.deg(prev_pitch - (s.gp_pitch0 :: number))) - math.abs(want_pitch)
				if math.abs(home_p) > math.deg(LOOK_EPSILON) then
					s.home_pitch = math.max(0, s.home_pitch + home_p)
					s.homing_pitch = s.home_pitch >= HOME_TRAVEL_PITCH
				end
			end
			-- On MKB a return waits until the mouse has been still for more than 1.5 s.
			if not mkb or still > MKB_CENTER_IDLE then
				if s.homing and s.look ~= 0 then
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

-- Body order: pin, boat, aircraft, quad, catalog scooter, bicycle, bike, catalog, class, then size.
-- The FAN-E and Boomazoom stay Electric scooter even when the game lists them as bikes.
-- The body never writes the chosen preset or its camera values.
local function classify_body(): string
	local pinned = Vehicles.body_from_category(Scenarios.pinned())
	if pinned ~= nil then
		return pinned
	end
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
	s.quad = false
	s.bicycle = false
	s.drunk_ok = false
	s.boat, s.heli, s.plane = boat == true, false, false
	s.rider_boat = false
	s.rider_bike = false
	s.rider_scooter = false
	s.category, s.body, s.model, s.display = "vehicle.sedan", "sedan", nil, nil
	if veh == nil then
		return
	end
	-- Drunk cam is for cars and bikes only ("h->u64" model id, "u64->b" checks; verified).
	local ok_m, model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", veh)
	if ok_m and model ~= nil then
		s.model = model
		local ok_car, is_car = call("VEHICLE::IS_THIS_MODEL_A_CAR", "u64->b", model)
		local ok_bike, is_bike = call("VEHICLE::IS_THIS_MODEL_A_BIKE", "u64->b", model)
		local ok_quad, is_quad = call("VEHICLE::IS_THIS_MODEL_A_QUADBIKE", "u64->b", model)
		local ok_bicycle, is_bicycle = call("VEHICLE::IS_THIS_MODEL_A_BICYCLE", "u64->b", model)
		s.bike = ok_bike and is_bike == true
		s.quad = ok_quad and is_quad == true
		s.bicycle = ok_bicycle and is_bicycle == true
		s.drunk_ok = (ok_car and is_car == true) or s.bike or s.quad or s.bicycle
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
	s.body = classify_body()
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

-- Adapted chase targets for the current body. The live preset values stay on Config.
-- Framing uses the saved pose. An unsaved look freezes that pose once, so the Height
-- slider still moves the camera up without rewriting pitch.
local function adapted_look(cfg): (number, number, number, number)
	local seed = Presets.current()
	local seed_distance = cfg.cam_distance
	local seed_height = cfg.cam_height
	if seed ~= nil and type(seed.values) == "table" then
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
		Presets.active_key(),
		cfg.cam_distance,
		cfg.cam_height,
		cfg.cam_pitch,
		cfg.cam_fov,
		{
			measured = s.sized,
			back = s.back,
			top = s.top,
			bottom = s.bottom,
			length = s.length,
			width = s.width,
			gap = Collision.gap(),
			extra_back = s.extra_back,
			extra_up = s.extra_up,
			rider = s.bike or s.quad or s.bicycle or s.boat,
			rider_boat = s.rider_boat == true,
			seed_distance = seed_distance,
			seed_height = seed_height,
		}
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

-- Keep collision adjustments out of the player's orbit. Reapplying the corrected
-- lens angle as input would move the camera again every time it touched a wall.
-- Road pitch along the boom. Behind the car the lens sees the car's own slope. The reverse
-- flip and RS put the lens in front, where the same hill runs the other way, and side-on it
-- is flat. Reading the car's pitch there lifted the lens and tipped it off the rider.
local function view_slope(): number
	local facing = if s.behind then 1.0 else s.flip
	return s.car_pitch * math.cos(facing * math.pi + s.orbit)
end

local function orbit_angles(): (number, number)
	return (s.yaw or 0) + s.orbit + s.flip * math.pi, s.pitch_now + math.deg(view_slope()) * SLOPE_LOOK + s.look_pitch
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

-- Chopper chase crash shot. The frame is this many car lengths tall, whatever the distance.
local CRASH_FRAME, CRASH_FRAME_MIN = 3.6, 11.0
local CRASH_FOV_MIN = 15.0
local CRASH_AIM_UP = 0.5

local function solve_pose(dt: number, ctx, cfg)
	measure_vehicle(ctx.veh, ctx.boat == true)
	Scenarios.sync(if Scenarios.pinned() ~= nil then Scenarios.pinned() :: string else s.category)
	local focusing = ctx.focus == true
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
			-- Fall with the road at the usual rate. A rise is followed faster, so a bump does
			-- not leave the camera inside the car for a frame.
			local height_rate = if ctx.pz > s.az then HEIGHT_RISE else HEIGHT_RATE
			s.az = approach(s.az, ctx.pz, height_rate, span)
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
	s.behind = ctx.rear_button == true and ctx.menu ~= true and ctx.focus ~= true
	s.behind_pad = s.behind and ctx.rear_source ~= "game control"
	note_device()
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
		end
		s.orbit = s.look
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
	if s.yaw == nil or snapped then
		s.dist, s.height, s.pitch_now, s.fov_now = want_dist, want_height, want_pitch, want_fov
	else
		s.dist = approach(s.dist, want_dist, LOOK_RATE, dt)
		s.height = approach(s.height, want_height, LOOK_RATE, dt)
		s.pitch_now = approach(s.pitch_now, want_pitch, LOOK_RATE, dt)
		s.fov_now = approach(s.fov_now, want_fov, LOOK_RATE, dt)
	end

	s.zoom_now = burn_family(cfg)
	-- Speed, nitro and drift. A drift moves the follow target toward the travel direction and
	-- loosens the follow, so the car turns inside the frame.
	-- Focus keeps the shot. No look-behind, reverse swing or burnout shot starts during it,
	-- and one that is already on screen carries on.
	if focusing then
		s.behind = false
	end
	local dyn = Dynamics.update(dt, ctx, cfg, s.drunk_ok, s.reversing or (s.behind and s.speed < -1.0))
	-- Held look-behind is bolted to the car. Shake, sway, drift and steering lag all wait.
	if s.behind then
		dyn.yaw, dyn.pitch, dyn.roll, dyn.side, dyn.lift, dyn.dist = 0, 0, 0, 0, 0, 0
	end
	-- Drift lean and the 360 flank belong on a traditional chase shot behind the car.
	-- High, steep, and flight views keep following the car. Mixing those shots with the
	-- drift cam swings the lens against the preset and jitters.
	local flying_now = Flight.active(Presets.active_key())
	local drone_now = drone_shot(Presets.active_key())
	local aerial_now = aerial_shot(Presets.active_key())
	local chase_drift = not flying_now and not drone_now and not two_wheel and s.height < 7.0 and s.pitch_now > -24
	local follow_yaw = target_yaw
	if chase_drift then
		follow_yaw = target_yaw + dyn.drift_yaw
		-- A 360 turns the nose faster than a chase cam can follow. Stay with the path so the car
		-- spins in the shot instead of the whole picture hitching after it.
		if dyn.spin > 0.001 then
			follow_yaw = wrap_pi(follow_yaw + wrap_pi(dyn.travel_yaw - follow_yaw) * dyn.spin)
		end
	end
	if s.yaw == nil or snapped then
		s.yaw = target_yaw
		s.z = s.az + s.height
		s.flip = if cfg.cam_reverse_flip and not mouse and s.reversing and not ctx.boat and not s.boat and not drone_now then 1.0 else 0.0
		s.reverse_view = not s.behind and (s.vel_x * fx + s.vel_y * fy < -0.8 or s.speed < -0.8 or s.reversing or s.flip > 0.04)
		s.heading_prev = target_yaw
	else
		local rate = cfg.cam_smoothing * (if chase_drift then dyn.smoothing else 1) * Cinema.out.follow
		local catchup = YAW_CATCHUP
		local want = wrap_pi(follow_yaw - (s.yaw :: number))
		local car_turn = if s.heading_prev ~= nil then math.abs(wrap_pi(target_yaw - (s.heading_prev :: number))) else 0
		local step
		if two_wheel and not s.behind and not s.reversing then
			-- One continuous follow. The lens trails the path, so a left-right steer or a
			-- turn swings the shot instead of locking it behind the bars. A large lag
			-- tightens smoothly, so a hard turn never loses the rider.
			local loose = TWO_WHEEL_FOLLOW * math.clamp(cfg.cam_smoothing / 8.0, 0.75, 1.2)
			local catch = smoothstep((math.abs(want) - TWO_WHEEL_LAG_LOOSE) / (TWO_WHEEL_LAG_TIGHT - TWO_WHEEL_LAG_LOOSE))
			local tw_rate = loose + (TWO_WHEEL_CATCH - loose) * catch
			step = want * (1 - math.exp(-tw_rate * dt))
		elseif car_turn < YAW_TURNING then
			-- The turn is over. Ease the leftover lag back behind the car.
			step = want * (1 - math.exp(-math.max(rate, YAW_SETTLE) * dt))
		else
			step = want * (1 - math.exp(-rate * dt))
			local limit = car_turn + catchup
			if step > limit then
				step = limit
			elseif step < -limit then
				step = -limit
			end
		end
		s.yaw = wrap_pi((s.yaw :: number) + step)
		s.heading_prev = target_yaw
		-- Height eases with the car. A climb also feeds the vertical speed forward, so the
		-- camera does not sink under the car while the follow catches up.
		local base = s.az + s.height + math.max(0, s.vel_z) * CLIMB_LEAD
		local height_rate = if base > (s.z :: number) then HEIGHT_RISE else HEIGHT_RATE
		s.z = approach(s.z :: number, base, height_rate, dt)
		-- The mouse keeps its own angle in reverse, so the swing is for the stick only.
		-- Look stays in charge. Reverse waits until the player lets go and the shot is centred.
		local looking_now = look_input()
		local look_busy = looking_now or math.abs(s.look) > math.rad(10) or math.abs(s.look_pitch) > 5
		local flip_goal = if focusing then s.flip_goal elseif cfg.cam_reverse_flip and not mouse and s.reversing and not ctx.boat and not s.boat and not look_busy then 1.0 else 0.0
		-- Flight views keep looking at the car. The chase boom does not swing to the front.
		if flying_now or drone_now then
			flip_goal = 0.0
		end
		s.flip_goal = flip_goal
		s.flip = approach(s.flip, flip_goal, if flip_goal > s.flip then FLIP_RATE else FLIP_BACK, dt)
	end
	if s.behind then
		s.yaw = math.atan2(-fx, fy)
	end
	local was_reverse_view = s.reverse_view
	-- Backing up starts before the reverse shot. Mark it before look, so the hidden
	-- camera's reverse swing is not copied as a player look-back.
	local along = s.vel_x * fx + s.vel_y * fy
	s.reverse_view = not s.behind and (along < -0.8 or s.speed < -0.8 or s.reversing or s.flip > 0.04)
	update_look(dt, cfg, target_yaw, ctx.menu == true, focusing)
	-- Gas brings the chase shot home, including any look left over from reverse.
	-- A look the player chose stays until they move the camera again.
	-- MKB keeps that look. Gas is how you drive, not a request to center.
	if not mouse and not focusing and ctx.gas == true and not s.behind and (was_reverse_view or s.flip > 0.02) and math.abs(s.look) < math.rad(8) then
		if not look_input() then
			s.look = approach(s.look, 0, FLIP_BACK, dt)
			s.look_pitch = approach(s.look_pitch, 0, FLIP_BACK, dt)
			if math.abs(s.look) < 0.002 then
				s.look = 0
			end
			if math.abs(s.look_pitch) < 0.05 then
				s.look_pitch = 0
			end
			s.orbit = s.look
		end
	end

	-- Drunk cam sway (cars and bikes only), fading in and out.
	local want_drunk = cfg.drunk_enabled and s.drunk_ok
	s.drunk = approach(s.drunk, if want_drunk then 1 else 0, DRUNK_BLEND_RATE, dt)
	s.drunk_t += dt * cfg.drunk_speed
	local k = if s.behind then 0 else s.drunk * cfg.drunk_intensity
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

	local flying = Flight.active(Presets.active_key())
	Collision.note_furniture(true)
	Collision.note_length(s.length)
	local want_x, want_y, want_z
	if flying then
		s.flip = 0.0
		s.reverse_view = false
		local planar = math.sqrt(s.vel_x * s.vel_x + s.vel_y * s.vel_y)
		local pose = Flight.solve(dt, {
			key = Presets.active_key(),
			ax = s.ax,
			ay = s.ay,
			az = s.az,
			hx = s.hx,
			hy = s.hy,
			speed = planar,
			vx = s.vel_x,
			vy = s.vel_y,
			vz = s.vel_z,
			road_pitch = s.car_pitch,
			yaw_rate = dyn.yaw_rate,
			drift_k = Dynamics.state().drift_k,
			slip = dyn.slip,
			dist = s.dist,
			-- Chopper chase reads the Height slider itself. The eased chase height
			-- still sits near the last shot and would miss the 100 ft rest.
			height = if Presets.active_key() == "b:chopper_chase" then cfg.cam_height else s.height,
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
			if Presets.active_key() == "b:chopper_chase" then
				want_z = pose.z
			else
				want_z = pose.z + lift + dyn.lift
			end
			if Presets.active_key() ~= "b:chopper_chase" then
				want_z = Collision.guide_drone(dt, ctx, cfg, s.ax, s.ay, s.az, s.top, want_z, true)
			else
				Collision.clear_drone()
			end
			-- Drunk sway uses a world-right nudge from the flight heading.
			local fyaw = math.rad(pose.yaw)
			want_x = pose.x + math.cos(fyaw) * side
			want_y = pose.y + math.sin(fyaw) * side
			want_x, want_y = Collision.hold_bridge(want_x, want_y, s.ax, s.ay, s.hx, s.hy, s.length, DRONE_BRIDGE_HOLD)
			if Presets.active_key() == "b:chopper_chase" then
				s.pitch = pose.pitch
			else
				s.pitch = pose.pitch + pitch_off + dyn.pitch
			end
			s.view_yaw = pose.yaw + yaw_off + dyn.yaw
			s.fov = math.min(MAX_FOV, pose.fov + fov_off + dyn.fov)
			if Presets.active_key() == "b:chopper_chase" then
				-- Default sits on the right. A building on that line cuts to the mirrored left
				-- side when that side is clear, the way a news desk cuts cameras.
				-- A bridge or tunnel under the car does not move the heli.
				if Collision.canopy() < 0.2 then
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
			if drone_shot(Presets.active_key()) then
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
			-- These three views stay on CineCam's shot. Look stays at rest.
			if math.abs(s.look) > 0.0001 or math.abs(s.look_pitch) > 0.01 then
				local dx, dy = want_x - s.ax, want_y - s.ay
				local c, sn = math.cos(s.look), math.sin(s.look)
				want_x = s.ax + dx * c - dy * sn
				want_y = s.ay + dx * sn + dy * c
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
	if not flying then
	local film = Cinema.out
	if s.behind then
		Cinema.hush()
	else
		if snapped then
			Cinema.reset()
		end
		film = Cinema.update(dt, {
			on = Presets.active_key() == Cinema.KEY and not ctx.boat and not s.boat,
			held = s.reversing or s.flip > 0.02 or s.burnout > 0.02 or s.spin_k > 0.02,
			speed = s.speed,
			planar = Dynamics.state().speed,
			vz = s.vel_z,
			yaw_rate = dyn.yaw_rate,
			look = s.look,
			look_pitch = s.look_pitch,
			looking = look_input(),
			drift = Dynamics.state().drift_k,
			strength = cfg.fx_strength,
		})
	end
	local facing = if s.behind then 1.0 else s.flip
	local view_yaw = (s.yaw :: number) + facing * math.pi + s.orbit
	local look_x, look_y = -math.sin(view_yaw), math.cos(view_yaw)
	local right_x, right_y = math.cos(view_yaw), math.sin(view_yaw)
	local dist = s.dist + dyn.dist + film.dist
	side += dyn.side + film.side + (cfg.cam_side or 0.0)
	-- Nose-down on a descent means the road behind the car is higher. Lift the camera so it
	-- stays above that road. A climb first compresses like suspension, then rises so the
	-- view can see over the crest.
	local boom_pitch = view_slope()
	local hill_lift = math.max(0, -math.sin(boom_pitch)) * dist * 0.45
	-- A low shot on a steep descent still keeps the lens off the road behind the car.
	-- The clearance follows the preset's own Height, so a shot set low stays low.
	local behind_rise = math.max(0, -math.sin(boom_pitch)) * dist
	local hill_extra = 0.0
	if behind_rise > 0.01 then
		local clear = math.clamp(s.height, HILL_CLEAR_MIN, HILL_CLEAR)
		local need = behind_rise + clear - s.height
		if need > hill_lift then
			hill_extra = need - hill_lift
			hill_lift = need
		end
	end
	local pitch_step = s.car_pitch - s.pitch_prev
	s.pitch_prev = s.car_pitch
	-- A climb used to compress the lens toward the road. The shot rises before the
	-- crest instead, so the road ahead stays in view.
	s.dip = approach(s.dip, 0, SUSP_RECOVER, dt)
	local ahead_rise = 0.0
	if Presets.active_key() == RISE_KEY and not s.behind and s.flip < 0.04 then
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
	want_z = (s.z :: number) + hill_lift + s.climb_lift + s.rise_lift - s.dip + lift + dyn.lift + film.lift + s.wheelie_z
	if s.bike and s.wheelie_z < 0 and not low_rider then
		want_z = math.max(want_z, s.az + s.top + 0.10)
	end
	-- A chase shot that asked to sit over the roof still clears it on a climb.
	if s.burnout < 0.05 and s.spin_k < 0.05 and not low_rider then
		want_z = math.max(want_z, s.az + s.top + 0.10)
	end
	want_z = math.max(want_z, s.az + 0.32)
	local gap = Collision.gap()
	local tail_floor = s.back + gap + (if s.rider_boat then Vehicles.BOAT_CLEAR elseif s.bike then Vehicles.BIKE_CLEAR else 0)
	local roof_floor = s.az + s.top + gap
	if not s.behind and math.abs(s.look_pitch) > 0.001 then
		-- Tilt the boom around this vehicle's focus. Preserve the fitted radius,
		-- and keep the lens behind the tail or above the roof.
		local pivot = s.az + Collision.focus_height(s.top)
		local dz = want_z - pivot
		local radius = math.sqrt(dist * dist + dz * dz)
		local base = math.atan2(dz, dist)
		local floor
		if radius > tail_floor + 0.05 then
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
		if elevation < base - 0.001 and not framed(elevation) then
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
		if want_z < roof_floor and want_z > s.az + s.bottom - gap then
			want_z = roof_floor
		end
	end
	want_x = s.ax - look_x * dist + right_x * side
	want_y = s.ay - look_y * dist + right_y * side
	s.pitch = s.pitch_now + math.deg(boom_pitch) * SLOPE_LOOK + s.look_pitch + pitch_off + dyn.pitch + film.pitch
	-- The extra descent clearance tilts the lens down by the same angle, so the rider stays framed.
	s.pitch -= math.deg(math.atan2(hill_extra, math.max(dist, 0.5)))
	s.view_yaw = math.deg(wrap_pi(view_yaw)) + yaw_off + dyn.yaw + film.yaw
	s.fov = math.min(MAX_FOV, s.fov_now + fov_off + dyn.fov)
	-- The horizon leans a little after the bike, so a corner feels ridden, not locked.
	local lean_goal = 0.0
	if two_wheel and not s.behind and s.flip < 0.04 and ctx.veh ~= nil then
		local ok_r, _, _, rz = call("ENTITY::_GET_ENTITY_RIGHT_VECTOR", "h->v3", ctx.veh)
		if ok_r and type(rz) == "number" and rz == rz then
			local lean = math.deg(math.asin(math.clamp(-rz, -1, 1)))
			lean_goal = math.clamp(lean * TWO_WHEEL_ROLL_SHARE, -TWO_WHEEL_ROLL_MAX, TWO_WHEEL_ROLL_MAX)
		end
	end
	s.lean_roll = if s.behind then 0 else approach(s.lean_roll, lean_goal, TWO_WHEEL_ROLL_RATE, dt)
	s.roll = roll + dyn.roll + s.lean_roll + film.roll
	else
		Cinema.reset()
	end

	-- Ease the 360 shot in and out at the same rate as the burnout, so a drift, a spin and the
	-- chase cam hand off without a pop. The side is chosen as the shot comes in and then held,
	-- so a full rotation does not throw the camera to the other flank halfway round.
	local want_spin = if chase_drift and not drone_now and dyn.spin > 0.45 then 1 else 0
	s.spin_k = if s.behind then 0 else approach(s.spin_k, want_spin, if want_spin > s.spin_k then SPIN_CAM_IN else SPIN_CAM_OUT, dt)
	if s.spin_k < 0.3 and math.abs(dyn.yaw_rate) > math.rad(40) then
		-- Positive yaw rate is a left turn. A right drift (negative rate) keeps the camera on the right.
		s.spin_sign = if dyn.yaw_rate < 0 then 1 else -1
	end
	if s.spin_k > 0.001 then
		local nlen = math.sqrt(ctx.fx * ctx.fx + ctx.fy * ctx.fy)
		local nfx, nfy = if nlen > 1e-4 then ctx.fx / nlen else 0, if nlen > 1e-4 then ctx.fy / nlen else 1
		local nrx, nry = nfy, -nfx
		local k = s.spin_k * s.spin_k * (3 - 2 * s.spin_k)
		local rig = chase_rig(cfg)
		want_x, want_y, want_z = blend_rig(k, nfx, nfy, nrx, nry, rig.spin_back, s.spin_sign * rig.spin_side, rig.spin_height, 0, 0, rig.spin_aim, rig.spin_fov, want_x, want_y, want_z)
	end

	local both = (not focusing or s.burnout > 0.02) and not s.behind and not aerial_now and ctx.gas == true and ctx.brake == true and not ctx.boat and not s.boat and math.abs(s.speed) < BURNOUT_SPEED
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
		local u = smoothstep(s.burn_spin)
		local rig = chase_rig(cfg)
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
	-- A high camera buried in trees slides to the clearer side of the road, then comes back.
	if high_shot(Presets.active_key()) and (flying or not s.behind) and want_x ~= nil and want_y ~= nil and want_z ~= nil then
		local dx, dy, canopy_k = Collision.canopy_dodge(dt, ctx, cfg, s.ax, s.ay, s.az, want_x, want_y, want_z, s.hx, s.hy)
		want_x += dx
		want_y += dy
		if canopy_k > 0.02 then
			local look_yaw = math.deg(math.atan2(-(s.ax - want_x), s.ay - want_y))
			s.view_yaw += (((look_yaw - s.view_yaw + 180) % 360) - 180) * canopy_k * 0.72
			-- A lens buried in leaves drops toward helmet height as well as sliding aside.
			-- Chopper chase keeps the held elevation.
			if Presets.active_key() ~= "b:chopper_chase" then
				local clear_z = s.az + math.max(s.top, 1.70) + 0.28
				if want_z > clear_z then
					want_z += (clear_z - want_z) * canopy_k
				end
			end
		end
	end
	-- Collision runs on the finished pose, so the low burnout shot still stays out of walls.
	if flying and (drone_now or s.burnout < 0.05) then
		local chopper = Presets.active_key() == Flight.CHOPPER_KEY
		local sight_k, sight_reach = 0.0, math.huge
		local duck = Flight.kind(Presets.active_key()) == "drone"
		-- A building between the heli and the car brings the lens in along that same line,
		-- height included, until the building has passed. With a clear view the heli keeps
		-- its held elevation. A bridge under the car does not pull it down.
		if chopper then
			want_x, want_y, want_z, sight_k, sight_reach = Collision.sight_pull(dt, ctx, cfg, s.ax, s.ay, s.az, s.top, want_x, want_y, want_z, s.vel_x, s.vel_y)
		end
		s.x, s.y, s.cz = Collision.solve_flight(dt, ctx, cfg, s.ax, s.ay, s.az, s.top, want_x, want_y, want_z, duck, chopper)
		if Presets.active_key() == Flight.DRONE_KEY or Presets.active_key() == Flight.DYN_KEY then
			-- Keep the flying drone off the road. A bridge, a tunnel, or a wall
			-- pull-in may sit lower, but the lens still clears the asphalt.
			local dx, dy = s.x - s.ax, s.y - s.ay
			local horiz = math.sqrt(dx * dx + dy * dy)
			local floor_h = if s.rider_bike then DRONE_BIKE_FLOOR else DRONE_OPEN_FLOOR
			if Collision.drone_ducking() or horiz < 8.0 then
				floor_h = if horiz < 4.0 then DRONE_HELMET_FLOOR else DRONE_DUCK_FLOOR
			end
			local clear_top = if s.bike or s.bicycle then math.max(s.top, RIDER_HELMET) else s.top
			if Flight.dynamic(Presets.active_key()) and not Collision.drone_ducking() then
				floor_h = math.min(floor_h, math.max(clear_top + 0.1, s.top + 0.28, 1.55))
			end
			if not Collision.drone_ducking() then
				floor_h = math.max(floor_h, math.min(DRONE_OPEN_FLOOR, s.top + 0.55))
			end
			-- The preset's own Height wins. The floor only stops a drop well under it.
			floor_h = math.min(floor_h, math.max(s.drone_rest - 0.35, clear_top + 0.3))
			if s.cz < s.az + floor_h then
				s.cz = s.az + floor_h
			end
			-- A wall can leave the lens beside the body, just over the roof edge.
			-- Lift clear of that edge so the near plane does not clip the mesh.
			local near_body = math.sqrt((s.x - s.ax) ^ 2 + (s.y - s.ay) ^ 2) < (s.length or 4.6) * 0.5 + 0.45
			if near_body and s.cz < s.az + s.top + 0.34 then
				s.cz = s.az + s.top + 0.34
			end
		end
		-- Collision may move the lens. Rebuild the aim from the settled pose.
		if Collision.canopy() < 0.35 then
			s.view_yaw, s.pitch = Flight.aim_lens(s.x, s.y, s.cz)
			-- The rebuilt aim keeps the drunk sway and speed shake. Chopper chase holds its pitch.
			s.view_yaw += yaw_off + dyn.yaw
			if Presets.active_key() ~= "b:chopper_chase" then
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
		-- Aim rebuild looks at the road. Flight views keep that CineCam aim.
		if math.abs(s.look) > 0.0001 then
			s.view_yaw += math.deg(s.look)
		end
		if math.abs(s.look_pitch) > 0.01 then
			s.pitch += s.look_pitch
		end
		if Presets.active_key() == "b:chopper_chase" then
			s.chopper_z = s.cz
			s.chopper_ease = false
			-- A crash keeps the heli where it is. Only the lens zooms in on the car, and tilts.
			local zoom, tilt = Crash.tick(dt, ctx, s.rendering and not s.stepping_aside, cfg.fx_strength)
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
		want_z = Collision.guide_drone(dt, ctx, cfg, s.ax, s.ay, s.az, s.top, want_z)
		want_x, want_y = Collision.hold_bridge(want_x, want_y, s.ax, s.ay, s.hx, s.hy, s.length)
		s.x, s.y, s.cz = Collision.solve(dt, ctx, cfg, s.ax, s.ay, s.az, s.top, want_x, want_y, want_z)
		-- RS too: a wall in front of the car moves the rear-view lens, and the car keeps its place.
		reaim(want_x, want_y, want_z)
	end
	if high_shot(Presets.active_key()) then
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
end

local function stop_return_blend()
	s.blend_t = 0.0
	s.blend_dur = 0.0
	s.blend_out = false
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
local function gameplay_pose(): (boolean, number, number, number, number, number, number, number)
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
	if x ~= x or y ~= y or z ~= z or pitch ~= pitch or yaw ~= yaw or fov ~= fov then
		return false, 0, 0, 0, 0, 0, 0, 50
	end
	if type(roll) ~= "number" or roll ~= roll then
		roll = 0
	end
	local pitch_d, roll_d, yaw_d = angles_to_deg(pitch, roll, yaw)
	return true, x, y, z, pitch_d, roll_d, yaw_d, fov_to_deg(fov)
end

local function own_cam_on_screen(): boolean
	if s.cam == nil then
		return false
	end
	local ok, on = call("CAMERA::IS_CAM_RENDERING", "i32->b", s.cam)
	if ok and type(on) == "boolean" then
		return on
	end
	return s.rendering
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
		s.from_lx, s.from_ly, s.from_lz = lx, ly, lz
		s.from_yaw, s.from_pitch, s.from_roll, s.from_fov = rel_yaw, pitch, roll, fov
	end
end

local function begin_return_blend(ctx, ease_ms: number): boolean
	local ok, x, y, z, pitch, roll, yaw, fov = rendered_pose()
	if not ok then
		stop_return_blend()
		return false
	end
	store_car_pose(ctx, x, y, z, pitch, roll, yaw, fov, false)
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
	store_car_pose(ctx, x, y, z, pitch, roll, yaw, fov, false)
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
	return from_x + (to_x - from_x) * k,
		from_y + (to_y - from_y) * k,
		from_z + (to_z - from_z) * k,
		s.from_pitch + (s.to_pitch - s.from_pitch) * k,
		s.from_roll + (s.to_roll - s.from_roll) * k,
		lerp_deg(from_yaw, to_yaw, k),
		s.from_fov + (s.to_fov - s.from_fov) * k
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
	-- A high flight camera can take a thicker near plane, which keeps depth and fog stable.
	local near = NEAR_CLIP
	if aerial_shot(Presets.active_key()) then
		local dx, dy, dz = x - s.ax, y - s.ay, z - s.az
		local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
		if dist > 8.0 then
			near = math.clamp(dist * 0.012, NEAR_CLIP, FLIGHT_NEAR_CLIP)
		end
	end
	call("CAMERA::SET_CAM_NEAR_CLIP", "i32,f32->", cam, near)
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
		apply_pose()
	end
end

local function apply_exit_blend(ctx, dt: number, first: boolean)
	if not first then
		s.blend_t += dt
	end
	write_pose(exit_blend_pose(ctx))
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

-- The pose written this tick, when the CineCam view is fully on screen (no ease running).
function Camera.settled_pose(): (boolean, number, number, number, number, number, number, number)
	local settled = s.cam ~= nil and s.rendering and clock >= s.settled_at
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
-- A return from vanilla, and a handoff back to it, use that ease as the glide.
-- clean: the phone has the view. Streaming is left to the game at once, and once the screen
-- is handed back the script camera is destroyed instead of kept active and posed every tick.
function Camera.tick(dt: number, ctx, cfg, suspended: boolean, ease_ms: number?, clean: boolean?)
	clock = ctx.clock
	input_mode(cfg)
	autocenter_mode(cfg)
	if s.destroy_at ~= nil and ctx.clock >= s.destroy_at then
		destroy_now()
	end
	if ctx.in_vehicle then
		measure_vehicle(ctx.veh, ctx.boat == true)
		Scenarios.sync(if Scenarios.pinned() ~= nil then Scenarios.pinned() :: string else s.category)
		-- Each new vehicle comes up on its class default.
		if ctx.veh ~= s.preset_veh then
			s.preset_veh = ctx.veh
			Presets.new_vehicle()
		end
		-- The override preset wins on every vehicle class while it is on.
		local borrow = Presets.override_key()
		if borrow == nil then
			if s.rider_boat then
				borrow = "b:rider_close"
			elseif s.rider_bike then
				borrow = "b:rider_far"
			elseif s.rider_scooter then
				borrow = "b:scooter"
			end
		end
		Presets.sync_ride_borrow(borrow)
	end
	Presets.sync_height_mode()

	if not ctx.in_vehicle or not cfg.cam_enabled then
		if not ctx.in_vehicle then
			s.preset_veh = nil
			Presets.sync_ride_borrow(nil)
			Presets.sync_height_mode()
			Scenarios.leave()
			measure_vehicle(nil)
		end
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

	if not s.desired and not s.rendering and s.cam == nil then
		hold_detail(nil, false)
		return
	end

	s.stepping_aside = suspended
	solve_pose(dt, ctx, cfg)

	if clean and suspended and not s.rendering then
		if s.cam ~= nil then
			destroy_now()
		end
		hold_detail(nil, false)
		return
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

	local should = s.desired and not suspended
	if should and s.blend_out and s.rendering then
		-- Aim ended mid-handoff. Glide back to CineCam from the shot on screen.
		local ms = ease_ms or USER_BLEND_MS
		stop_return_blend()
		if ms > 0 and begin_return_blend(ctx, ms) then
			apply_return_blend(ctx, dt, true)
			s.settled_at = clock + ms / 1000 + 0.1
		else
			apply_pose()
		end
	elseif should and not s.rendering then
		-- Leaving vanilla: match the shot on screen, then glide to CineCam.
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
	elseif not should and s.rendering and not s.blend_out then
		-- Handing the screen back: glide from the shot on screen to the game camera.
		local ms = ease_ms or USER_BLEND_MS
		local cut = ms <= 0 or not own_cam_on_screen()
		if cut then
			stop_return_blend()
			apply_pose()
			render(false, 0)
		elseif begin_exit_blend(ctx, ms) then
			apply_exit_blend(ctx, dt, true)
			s.settled_at = clock + ms / 1000 + 0.1
		else
			stop_return_blend()
			apply_pose()
			render(false, ms)
		end
	elseif not should and s.blend_out and s.rendering then
		apply_exit_blend(ctx, dt, false)
	elseif should and s.blend_dur > 0 then
		apply_return_blend(ctx, dt, false)
	else
		stop_return_blend()
		apply_pose()
	end
	if s.rendering and ctx.menu ~= true then
		keep_look_alive()
	end
	hold_detail(ctx.veh, s.rendering, ctx, clean)
end

function Camera.category(): string
	return if Scenarios.pinned() ~= nil then Scenarios.pinned() :: string else s.category
end

function Camera.status(): string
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
		local framed = string.format(", %.1f m back, %.1f m up", s.dist, s.height)
		local stream = ", stream game"
		return label .. drunk .. burn .. center .. input .. pad .. ", look " .. s.look_src .. ", " .. cat .. framed .. stream
	end
	return if s.desired then "suspended" else "idle"
end

return Camera
