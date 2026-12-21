--!nonstrict
-- ViceCam driving camera (Cinematic chase look by default): a scripted camera that floats behind and above the
-- vehicle like a drone, follows a smoothed heading, and swings to the front while reversing.
--
-- Rendering is owned here. Callers say whether the player wants the view (`desired`) and
-- whether combat has suspended it. Leaving a vanilla camera starts on the shot already on
-- screen and glides to ViceCam. Handing the screen back uses the same glide toward the
-- game camera, so drive-by and Focus leave as smoothly as they return.

local Dynamics = require("vicecam_dynamics")
local Collision = require("vicecam_collision")
local Scenarios = require("vicecam_scenarios")
local Vehicles = require("vicecam_vehicles")
local Presets = require("vicecam_presets")
local Flight = require("vicecam_flight")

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
-- not swing around the car. Backing up keeps the slow reverse flip. Boats have no reverse
-- flip, so RS still looks behind while a hull drifts.
local LOOK_BEHIND_DEADZONE = 0.3
local LOOK_DEADZONE = 0.12
-- Mouse look is a per-frame delta, often well below the stick dead zone.
local MOUSE_LOOK_DEADZONE = 0.002
-- Used only when the hidden camera is frozen or still returning, so a look control still moves the shot.
local LOOK_FALLBACK_YAW = 2.8 -- radians per second at a full stick push
local LOOK_FALLBACK_PITCH = 70 -- degrees per second at a full stick push
-- No native reads Look Sensitivity, Look Acceleration or the stick dead zone, but the hidden
-- gameplay camera already applies them. CineCam copies that camera whenever it moves. These
-- only shape the stick while it is frozen, and the speed is learned from it (look_gain_*).
local STICK_CURVE = 1.5 -- fine aim near center, full rate at the edge
local STICK_RATE = 16.0 -- how fast the stick look rate ramps, like Look Acceleration
local GAIN_MIN, GAIN_MAX = 0.8, 6.0 -- radians per second a learned full push may reach
local GAIN_LEARN = 2.0 -- how fast the learned speed follows the game camera
local GAIN_STICK = 0.3 -- shaped stick needed before a sample counts
-- The hidden camera has its own ramp and can skip a frame. Only fall back to the stick
-- after it has stayed still this long, so two sensitivities never alternate frame to frame.
local GP_STILL_FALLBACK = 0.12
local MOUSE_FALLBACK_YAW = 0.14 -- radians per unit of mouse look
local MOUSE_FALLBACK_PITCH = 8.0 -- degrees per unit of mouse look
local INPUT_LOOK_LR = 0xA987235F
local INPUT_LOOK_UD = 0xD2047988
local VK_RBUTTON = 0x02 -- MKB look around. Left click is the controller right trigger.
local GP_CENTER_TOLERANCE = math.rad(2)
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
local MAX_PREDICTION = 1 / 30 -- bridge a missing position update, not a quarter-second of driving
local MAX_LEAD = 0.65 -- metres, even at highway speeds
local HEIGHT_RATE = 8.0 -- vertical follow, slow enough that a hill does not snap the shot
local HEIGHT_RISE = 16.0 -- a bump lifts the car faster than the follow, and the roof can reach the lens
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
local RECENTER_RATE = 2.2 -- ease home, so the return does not snap onto the car
local RECENTER_SPEED = 1.5 -- m/s
local RECENTER_SYNC = math.rad(12) -- hidden camera and chase look still agree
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
-- Keep the occupied car on its detailed model. A high or wide shot would otherwise drop a LOD
-- and the body flickers. Cinematic chase is close enough that this already happens on its own.
-- GTA VI already keeps many cars at 1000. Holding 800 would either leave that alone or,
-- worse, write a lower value. Hold at least 2000 so a far chase camera cannot drop the HD mesh.
local VEHICLE_LOD = 2000
-- Close shots sit where the game's own camera would, so the game streams for them and
-- ViceCam only holds the car's detailed model. Far shots (the drones, Chopper chase and any
-- look over FAR_STREAM_ON) look at road the game has not prioritised, so ViceCam holds
-- streaming focus, a tight HD area and the lens frustum there. The HD bubble sits on the
-- road ahead of the car. A wide bubble, or one that grows with camera distance, spends the
-- streaming budget and leaves the asphalt beside the car on low textures.
local FAR_STREAM_ON = 6.0 -- metres up: a look this high streams for its own lens
local FAR_STREAM_OFF = 5.0 -- and lets go below this, so a look near the line does not flicker
local HD_RADIUS = 80.0
local HD_RADIUS_MIN = 40.0
local HD_LEAD = 10.0 -- metres ahead of the car, on the road the lens is looking at
local HD_NEAR = 3.05 -- 10 ft: the road beside the car has to stay inside the HD area
local HD_MARGIN = 8.0
local HD_FLIGHT_AHEAD = 48.0 -- metres of road a high lens still needs in HD
local FLIGHT_LODSCALE = 1.35 -- chopper only. Higher costs frames for detail nobody sees at 100 ft
local COLLISION_REQUEST_EVERY = 0.5 -- seconds between collision streaming hints
local FOCUS_FOLLOW = 3.0 -- how fast the chopper's streaming focus glides after the lens
local FLIGHT_NEAR_CLIP = 0.22
local DRONE_BRIDGE_HOLD = 0.0 -- drones keep their stand-off under a deck. Only height changes
local RIDER_HELMET = 1.7 -- metres over a two-wheeler's origin a seated rider's head reaches
local DRONE_OPEN_FLOOR = 2.30 -- metres over the car: under signs, signal arms and most decks
local DRONE_BIKE_FLOOR = 2.00
local DRONE_DUCK_FLOOR = 1.85
local DRONE_HELMET_FLOOR = 1.70
local FLIGHT_LOD_MUL = 2.0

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
	behind = false, -- RS held: the low-camera look-behind shot
	rs_down = false, -- a standalone RS press, never the Focus chord
	gp_center_time = nil :: number?, -- after RS, wait for the hidden camera to settle behind the car
	look_pitch = 0.0, -- degrees of vertical look relative to the preset
	orbit = 0.0, -- shown look angle around the car (radians, smoothed toward `look`)
	look = 0.0, -- look angle built from the player's mouse / stick movement only
	look_src = "idle", -- stick, mouse, or idle: last look input while the menu was closed
	look_logged = false,
	look_probe = false, -- one driving tick of NORMAL / UNBOUND / stick / hidden camera
	input_mode = "controller",
	reverse_view = false, -- reverse flip is on, or still easing home
	car_pitch = 0.0, -- smoothed road pitch, radians, positive when the nose is up
	pitch_prev = 0.0,
	attitude = 0.0, -- motorcycle pitch minus the road, positive on a wheelie
	wheelie_z = 0.0, -- metres added to camera height for a wheelie or a stoppie
	dip = 0.0, -- suspension compression when a climb starts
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
	gp_skip = 0, -- ticks to ignore after resetting the hidden camera
	gp_live = false, -- the hidden camera has moved during this look gesture
	gp_still = 0.0, -- seconds of look input with no hidden-camera yaw
	gp_still_p = 0.0, -- the same for pitch
	stick_x = 0.0, -- eased, curved right-stick look used when the hidden camera is still
	stick_y = 0.0,
	-- Full-push look speed seen on the hidden camera, which carries the game's sensitivity.
	-- Kept across vehicles, since the player's settings do not change with the ride.
	look_gain_yaw = LOOK_FALLBACK_YAW,
	look_gain_pitch = math.rad(LOOK_FALLBACK_PITCH),
	follow = 0.0, -- 0..1: whether the hidden camera follows the car's turning on this build
	last_input = -math.huge,
	ac_mode = "console", -- Console / Off / 1.5 s
	ac_logged = nil :: string?,
	last_gp_reset = -math.huge,
	last_turn = -math.huge, -- last tick the car was turning, so a reset waits until the turn ends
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
	blend_out = false, -- true while gliding from ViceCam to the game camera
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
	lod_veh = nil :: string?,
	lod_prev = nil :: number?,
	lod_held = false, -- GET confirmed the detailed model, so a later drop can be put back
	lod_asked = false, -- SET already issued for this vehicle, even if GET has not confirmed
	lod_seen_hold = false, -- GET once reported the detailed model on this vehicle
	lod_get = 0, -- last GET, so a drop from a confirmed hold is restored at once
	lod_logged = false,
	stream_on = false, -- streaming focus and the HD area are held on the car
	stream_logged = false,
	far_stream = false, -- a far shot that streams for its own lens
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
	-- MKB keeps the look. Console auto-center is the controller chase return.
	local mode = if input_mode(cfg) == "mkb" then "off" else cfg.cam_autocenter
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


local function aerial_shot(key: string?): boolean
	return key == Flight.DRONE_KEY or key == Flight.DYN_KEY or key == Flight.CHOPPER_KEY
end

local function high_shot(key: string?): boolean
	return aerial_shot(key) or s.height > 6.0
end

local function release_stream()
	if not s.stream_on then
		return
	end
	call("STREAMING::CLEAR_FOCUS", "->")
	call("STREAMING::CLEAR_HD_AREA", "->")
	call("STREAMING::_CLEAR_FAR_DRAW_VEHICLES", "->")
	call("STREAMING::_UPDATE_SCRIPTED_STREAMING_FRUSTUM", "b,b,v3,v3,v3,f32->", false, false, s.x, s.y, s.cz, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, -1.0)
	if s.lod_mul_veh ~= nil then
		call("VEHICLE::SET_VEHICLE_LOD_MULTIPLIER", "h,f32->", s.lod_mul_veh, 1.0)
	end
	s.stream_on = false
	s.far_draw = false
	s.lod_mul_veh = nil
	s.coll_at = -math.huge
	s.focus_x, s.focus_y, s.focus_z = nil, nil, nil
end

local function release_detail()
	release_stream()
	if s.lod_veh ~= nil and s.lod_prev ~= nil then
		call("ENTITY::SET_ENTITY_LOD_DIST", "h,i32->", s.lod_veh, s.lod_prev)
	end
	s.lod_veh = nil
	s.lod_prev = nil
	s.lod_held = false
	s.lod_asked = false
	s.lod_seen_hold = false
	s.lod_get = 0
end

local function hd_span(cx: number, cy: number, cz: number, x: number, y: number, z: number, extra: number): number
	local dx, dy, dz = x - cx, y - cy, z - cz
	return math.sqrt(dx * dx + dy * dy + dz * dz) + extra
end

-- Keep the world streaming around the car while the script camera is the one on screen.
-- Focus stays on the car. The HD area sits on the road ahead and only grows far enough
-- to cover the lens, the car, and the asphalt 10 ft out. It never goes past 80 m.
-- High views also feed the script camera frustum so vehicles, lights and fog load for that lens.
local function hold_stream(veh, ctx)
	if not s.stream_logged then
		s.stream_logged = true
		vise.log("vicecam: stream hold uses STREAMING::SET_FOCUS_ENTITY and camera focus on high views")
	end
	-- Only the 100 ft chopper sits far enough away that LOD, lights and fog have to
	-- follow the lens. A drone stays close to the car, and moving the streaming focus
	-- or raising the LOD scale for it costs frames and smears the world as it reloads.
	local aerial = Presets.active_key() == Flight.CHOPPER_KEY
	if aerial and type(s.x) == "number" and type(s.y) == "number" and type(s.cz) == "number" then
		-- RS jumps the lens across the car. Moving the focus that far in one frame drops
		-- the world around the car and reloads it, so the focus rides with the car and
		-- glides after the lens.
		local step = math.clamp(clock - (s.focus_at or clock), 0, 0.25)
		s.focus_at = clock
		if s.focus_x == nil then
			s.focus_x, s.focus_y, s.focus_z = s.x, s.y, s.cz
		else
			local k = 1 - math.exp(-FOCUS_FOLLOW * step)
			local fx = (s.focus_x :: number) + s.vel_x * step
			local fy = (s.focus_y :: number) + s.vel_y * step
			local fz = (s.focus_z :: number) + s.vel_z * step
			s.focus_x, s.focus_y, s.focus_z = fx + (s.x - fx) * k, fy + (s.y - fy) * k, fz + (s.cz - fz) * k
		end
		call("STREAMING::SET_FOCUS_POS_AND_VEL", "v3,v3->", s.focus_x, s.focus_y, s.focus_z, s.vel_x, s.vel_y, s.vel_z)
	else
		s.focus_x, s.focus_y, s.focus_z = nil, nil, nil
		call("STREAMING::SET_FOCUS_ENTITY", "h->", veh)
	end
	if ctx ~= nil then
		local hx = if type(ctx.fx) == "number" then ctx.fx else s.hx
		local hy = if type(ctx.fy) == "number" then ctx.fy else s.hy
		local hlen = math.sqrt(hx * hx + hy * hy)
		if hlen < 1e-4 then
			hx, hy = s.hx, s.hy
			hlen = math.sqrt(hx * hx + hy * hy)
		end
		if hlen < 1e-4 then
			hx, hy = 0.0, 1.0
		else
			hx, hy = hx / hlen, hy / hlen
		end
		-- RS and the reverse shot look down the road behind the car. Lead the HD area
		-- there, and keep the asphalt just ahead of the bumper covered as well.
		local fwd_x, fwd_y = hx, hy
		if s.behind or s.flip > 0.5 then
			hx, hy = -hx, -hy
		end
		local cx = ctx.px + hx * HD_LEAD
		local cy = ctx.py + hy * HD_LEAD
		local cz = ctx.pz
		if aerial and type(s.cz) == "number" then
			-- Lift the HD sphere toward the lens so a high camera still sits inside it,
			-- without leaving the road beside the car.
			cz = ctx.pz + (s.cz - ctx.pz) * 0.40
		end
		local radius = HD_RADIUS_MIN
		radius = math.max(radius, hd_span(cx, cy, cz, ctx.px, ctx.py, ctx.pz, HD_NEAR + HD_MARGIN))
		radius = math.max(radius, hd_span(cx, cy, cz, ctx.px + hx * HD_NEAR, ctx.py + hy * HD_NEAR, ctx.pz, HD_MARGIN))
		radius = math.max(radius, hd_span(cx, cy, cz, ctx.px + fwd_x * HD_NEAR, ctx.py + fwd_y * HD_NEAR, ctx.pz, HD_MARGIN))
		if type(s.x) == "number" and type(s.y) == "number" and type(s.cz) == "number" then
			radius = math.max(radius, hd_span(cx, cy, cz, s.x, s.y, s.cz, HD_MARGIN))
		end
		if aerial then
			radius = math.max(radius, hd_span(cx, cy, cz, ctx.px + hx * HD_FLIGHT_AHEAD, ctx.py + hy * HD_FLIGHT_AHEAD, ctx.pz, HD_MARGIN))
		end
		radius = math.clamp(radius, HD_RADIUS_MIN, HD_RADIUS)
		call("STREAMING::SET_HD_AREA", "v3,f32->", cx, cy, cz, radius)
		if type(s.x) == "number" and type(s.y) == "number" and type(s.cz) == "number" then
			-- Script cameras do not move the gameplay streaming frustum. Feed the
			-- rendered lens so vehicles, lights and fog load for this view.
			local yaw = math.rad(s.view_yaw or 0.0)
			local pitch = math.rad(s.pitch or 0.0)
			local roll = math.rad(s.roll or 0.0)
			local cp, sp = math.cos(pitch), math.sin(pitch)
			local dx = -math.sin(yaw) * cp
			local dy = math.cos(yaw) * cp
			local dz = sp
			local ux = math.sin(roll) * math.cos(yaw)
			local uy = math.sin(roll) * math.sin(yaw)
			local uz = math.cos(roll)
			call("STREAMING::_UPDATE_SCRIPTED_STREAMING_FRUSTUM", "b,b,v3,v3,v3,f32->", true, true, s.x, s.y, s.cz, dx, dy, dz, ux, uy, uz, s.fov or 60.0)
			-- Collision requests are a streaming hint. A few per second is plenty, and a
			-- burst every frame stalls the streamer.
			if clock - s.coll_at >= COLLISION_REQUEST_EVERY or clock < s.coll_at then
				s.coll_at = clock
				call("STREAMING::REQUEST_COLLISION_AT_COORD", "v3->", s.x, s.y, s.cz)
				call("STREAMING::REQUEST_COLLISION_AT_COORD", "v3->", ctx.px, ctx.py, ctx.pz)
				if aerial then
					-- Prefetch the road the lens is looking at, not only the car under it.
					local ahead = HD_FLIGHT_AHEAD
					call("STREAMING::REQUEST_COLLISION_AT_COORD", "v3->", ctx.px + hx * ahead, ctx.py + hy * ahead, ctx.pz)
				end
			end
			if aerial then
				if not s.far_draw then
					s.far_draw = true
					call("STREAMING::SET_FAR_DRAW_VEHICLES", "b->", true)
				end
				call("STREAMING::OVERRIDE_LODSCALE_THIS_FRAME", "f32->", FLIGHT_LODSCALE)
				if s.lod_mul_veh ~= veh then
					s.lod_mul_veh = veh
					call("VEHICLE::SET_VEHICLE_LOD_MULTIPLIER", "h,f32->", veh, FLIGHT_LOD_MUL)
				end
			elseif s.far_draw then
				s.far_draw = false
				call("STREAMING::_CLEAR_FAR_DRAW_VEHICLES", "->")
			end
		end
	end
	s.stream_on = true
end

-- While this view is on screen, hold the car's detailed model out far enough for every preset.
-- The game can put the streaming LOD back every few seconds, especially at speed in a city.
-- SET is issued once, then again only when GET shows a confirmed hold actually dropped.
-- Rewriting the detail distance rebuilds the drawable and pops the body.
local function lod_target(): number
	local prev = s.lod_prev
	if type(prev) == "number" and prev > VEHICLE_LOD then
		return prev
	end
	return VEHICLE_LOD
end

local function request_lod(veh)
	call("ENTITY::SET_ENTITY_LOD_DIST", "h,i32->", veh, lod_target())
	s.lod_asked = true
	s.lod_held = false
end

local function far_stream_now(): boolean
	if aerial_shot(Presets.active_key()) then
		s.far_stream = true
	else
		s.far_stream = s.height > (if s.far_stream then FAR_STREAM_OFF else FAR_STREAM_ON)
	end
	return s.far_stream
end

local function stream_for(veh, ctx, no_stream: boolean?)
	if not no_stream and far_stream_now() then
		hold_stream(veh, ctx)
	else
		release_stream()
	end
end

-- no_stream: keep the car's detail hold but leave streaming focus, HD area and frustum alone.
local function hold_detail(veh, on: boolean, ctx, no_stream: boolean?)
	if not on or veh == nil then
		release_detail()
		return
	end
	stream_for(veh, ctx, no_stream)
	if s.lod_veh == veh then
		local ok, dist = call("ENTITY::GET_ENTITY_LOD_DIST", "h->i32", veh)
		local seen = if ok and type(dist) == "number" then dist else 0
		if not s.lod_logged then
			s.lod_logged = true
			vise.log("vicecam: lod dist " .. tostring(seen) .. (if ok then "" else " (GET failed)"))
		end
		if seen >= lod_target() then
			s.lod_held = true
			s.lod_seen_hold = true
			s.lod_get = seen
			return
		end
		-- Restore once when GET falls off a confirmed hold. A lagging or stuck GET must not
		-- rewrite LOD, because that rebuild pops the mesh.
		if (s.lod_held or s.lod_get >= lod_target()) and s.lod_seen_hold then
			request_lod(veh)
		elseif not s.lod_asked then
			request_lod(veh)
		end
		s.lod_get = seen
		return
	end
	release_detail()
	stream_for(veh, ctx, no_stream)
	local ok, dist = call("ENTITY::GET_ENTITY_LOD_DIST", "h->i32", veh)
	s.lod_veh = veh
	s.lod_prev = if ok and type(dist) == "number" then dist else lod_target()
	s.lod_asked = false
	if ok and type(dist) == "number" and dist >= lod_target() then
		s.lod_held = true
		s.lod_seen_hold = true
		s.lod_get = dist
	else
		s.lod_get = if ok and type(dist) == "number" then dist else 0
		request_lod(veh)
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
	s.blend_out = false
	s.to_ok = false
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
	s.look_src = "idle"
	s.look_logged = false
	s.look_probe = false
	s.reverse_view = false
	s.car_pitch = 0.0
	s.pitch_prev = 0.0
	s.attitude = 0.0
	s.wheelie_z = 0.0
	s.dip = 0.0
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
	s.car_prev = nil
	s.gp_skip = 0
	s.gp_live = false
	s.gp_still = 0.0
	s.gp_still_p = 0.0
	s.stick_x = 0.0
	s.stick_y = 0.0
	s.last_turn = -math.huge
	s.last_input = -math.huge
	Collision.reset()
	Flight.reset()
	Flight.reset_wander()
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
end

local function pad_axis(name: string): number
	local input = vise.input
	if input == nil or input.pad_axis == nil then
		return 0
	end
	local ok, v = pcall(input.pad_axis, name)
	return if ok and type(v) == "number" and v == v then v else 0
end

-- MKB mouse look starts on right click. Left click is the controller right trigger.
local function right_click_down(): boolean
	local input = vise.input
	if input == nil or input.is_key_down == nil then
		return false
	end
	local ok, down = pcall(input.is_key_down, VK_RBUTTON)
	return ok and down == true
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

-- VODKA keeps 1:1 mouse only while look stays enabled. A script camera must not
-- leave INPUT_LOOK_LR / INPUT_LOOK_UD disabled, or the mouse drops onto the right stick.
local function keep_look_alive()
	for _, pad in { 0, 1, 2 } do
		call("PAD::ENABLE_CONTROL_ACTION", "i32,u32->", pad, INPUT_LOOK_LR)
		call("PAD::ENABLE_CONTROL_ACTION", "i32,u32->", pad, INPUT_LOOK_UD)
	end
end

local function control_named(name: string, hash: number): number
	local best = 0.0
	for _, pad in { 0, 1, 2 } do
		local ok, v = call(name, "i32,u32->f32", pad, hash)
		if ok and type(v) == "number" and v == v and math.abs(v) > math.abs(best) then
			best = math.clamp(v, -1, 1)
		end
	end
	return best
end

-- Prefer the pad that actually moved. UNBOUND still reports a control after the game
-- or a script camera has disabled look, which is the usual mouse path on VODKA.
local function control_axis(hash: number): number
	local best = 0.0
	for _, name in { "PAD::GET_CONTROL_UNBOUND_NORMAL", "PAD::GET_CONTROL_NORMAL" } do
		for _, pad in { 0, 1, 2 } do
			local ok, v = call(name, "i32,u32->f32", pad, hash)
			if ok and type(v) == "number" and v == v and math.abs(v) > math.abs(best) then
				best = math.clamp(v, -1, 1)
			end
		end
	end
	return best
end

local function mouse_look(): (number, number)
	local lr = control_axis(INPUT_LOOK_LR)
	-- Stick up is positive. INPUT_LOOK_UD is down-positive, so flip it.
	local ud = -control_axis(INPUT_LOOK_UD)
	if math.abs(lr) <= MOUSE_LOOK_DEADZONE then
		lr = 0
	end
	if math.abs(ud) <= MOUSE_LOOK_DEADZONE then
		ud = 0
	end
	return lr, ud
end

-- Right / up positive. Rear view uses a wider dead zone so the RS click itself does not look.
-- The third value is true when the input is a stick (physical pad or vise-mnk mouse-as-stick).
local function look_axes(): (number, number, boolean)
	local dead = if s.rs_down then LOOK_BEHIND_DEADZONE else LOOK_DEADZONE
	local rx, ry = pad_axis("RX"), pad_axis("RY")
	local stick_x = if math.abs(rx) > dead then rx else 0
	local stick_y = if math.abs(ry) > dead then ry else 0
	if s.input_mode == "mkb" then
		-- Mouse look waits for right click. The right stick still looks without it.
		if right_click_down() then
			local lr, ud = mouse_look()
			if lr ~= 0 or ud ~= 0 then
				if lr == 0 then
					lr = stick_x
				end
				if ud == 0 then
					ud = stick_y
				end
				return lr, ud, false
			end
		end
		if stick_x ~= 0 or stick_y ~= 0 then
			return stick_x, stick_y, true
		end
		return 0, 0, false
	end
	if stick_x ~= 0 or stick_y ~= 0 then
		return stick_x, stick_y, true
	end
	-- Native mouse, and vise-mnk when the virtual stick never reaches pad_axis.
	local lr, ud = mouse_look()
	return lr, ud, false
end

-- Past the dead zone the stick starts from zero, not from the dead-zone edge.
local function stick_curve(v: number): number
	local a = math.abs(v)
	local dead = if s.rs_down then LOOK_BEHIND_DEADZONE else LOOK_DEADZONE
	if a <= dead then
		return 0
	end
	local t = math.min(1, (a - dead) / (1 - dead))
	return math.sign(v) * t ^ STICK_CURVE
end

local function ease_stick(dt: number, look_x: number, look_y: number, stick: boolean)
	local gx = if stick then stick_curve(look_x) else 0
	local gy = if stick then stick_curve(look_y) else 0
	s.stick_x = approach(s.stick_x, gx, STICK_RATE, dt)
	s.stick_y = approach(s.stick_y, gy, STICK_RATE, dt)
end

local function fallback_look(dt: number, look_x: number, look_y: number, stick: boolean): (number, number)
	if stick then
		return -s.stick_x * s.look_gain_yaw * dt, s.stick_y * s.look_gain_pitch * dt
	end
	-- Mouse look is a delta for this frame, not a held stick rate.
	local yaw = math.clamp(-look_x * MOUSE_FALLBACK_YAW, -LOOK_SNAP, LOOK_SNAP)
	local pitch = math.clamp(look_y * math.rad(MOUSE_FALLBACK_PITCH), -LOOK_SNAP, LOOK_SNAP)
	return yaw, pitch
end

-- Copy the hidden camera when it moves. Once it has moved during a gesture, a short
-- still stretch is its own ramp or a skipped frame, so the stick fallback waits.
local function fill_look(dt: number, yaw_in: number, pitch_in: number, look_x: number, look_y: number, stick: boolean): (number, number)
	if stick and dt > 0 then
		if math.abs(s.stick_x) > GAIN_STICK and math.abs(yaw_in) > LOOK_EPSILON and math.sign(yaw_in) == -math.sign(s.stick_x) then
			local seen = math.clamp(math.abs(yaw_in) / dt / math.abs(s.stick_x), GAIN_MIN, GAIN_MAX)
			s.look_gain_yaw = approach(s.look_gain_yaw, seen, GAIN_LEARN, dt)
		end
		if math.abs(s.stick_y) > GAIN_STICK and math.abs(pitch_in) > LOOK_EPSILON and math.sign(pitch_in) == math.sign(s.stick_y) then
			local seen = math.clamp(math.abs(pitch_in) / dt / math.abs(s.stick_y), GAIN_MIN, GAIN_MAX)
			s.look_gain_pitch = approach(s.look_gain_pitch, seen, GAIN_LEARN, dt)
		end
	end
	local fb_yaw, fb_pitch = fallback_look(dt, look_x, look_y, stick)
	if math.abs(yaw_in) > LOOK_EPSILON then
		s.gp_live = true
		s.gp_still = 0
	else
		s.gp_still += dt
		if not s.gp_live or s.gp_still >= GP_STILL_FALLBACK then
			yaw_in = fb_yaw
		end
	end
	if math.abs(pitch_in) > LOOK_EPSILON then
		s.gp_live = true
		s.gp_still_p = 0
	else
		s.gp_still_p += dt
		if not s.gp_live or s.gp_still_p >= GP_STILL_FALLBACK then
			pitch_in = fb_pitch
		end
	end
	return yaw_in, pitch_in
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

	-- Flying drone, Flying drone (dynamic) and Chopper chase keep the road shot. Free look stays off.
	if Flight.active(Presets.active_key()) then
		s.look = 0
		s.orbit = 0
		s.look_pitch = 0
		s.gp_prev, s.gp_prev_pitch = gameplay_angles()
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
	local look_x, look_y, look_stick = look_axes()
	if not s.look_probe and not ctx_menu then
		s.look_probe = true
		vise.log(string.format(
			"vicecam: look probe normal=%.3f,%.3f unbound=%.3f,%.3f stick=%.3f,%.3f hidden=%.2f,%.2f cursor=%.3f,%.3f",
			control_named("PAD::GET_CONTROL_NORMAL", INPUT_LOOK_LR),
			control_named("PAD::GET_CONTROL_NORMAL", INPUT_LOOK_UD),
			control_named("PAD::GET_CONTROL_UNBOUND_NORMAL", INPUT_LOOK_LR),
			control_named("PAD::GET_CONTROL_UNBOUND_NORMAL", INPUT_LOOK_UD),
			pad_axis("RX"),
			pad_axis("RY"),
			gp_yaw or 0,
			gp_pitch or 0,
			control_named("PAD::GET_CONTROL_NORMAL", 0xD6C4ECDC),
			control_named("PAD::GET_CONTROL_NORMAL", 0xE4130778)
		))
	end
	local axes_looking = look_x ~= 0 or look_y ~= 0
	local looking = axes_looking
	local mkb = input_mode(cfg) == "mkb"
	-- Right click is the MKB look button. Hidden-camera mouse motion counts while it is held.
	if mkb and right_click_down() and not ctx_menu then
		looking = true
		if not look_stick then
			s.look_src = "mouse"
		end
	end
	-- The open menu freezes look. Keep the last driving source for Debug.
	if not ctx_menu and looking then
		s.look_src = if look_stick then "stick" else "mouse"
		if not s.look_logged then
			s.look_logged = true
			vise.log("vicecam: look " .. s.look_src)
		end
	end
	local gp_moved = false
	local ac = autocenter_mode(cfg)
	ease_stick(dt, look_x, look_y, look_stick and not ctx_menu)
	if not looking or ctx_menu then
		s.gp_live = false
		s.gp_still = 0
		s.gp_still_p = 0
	end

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
			-- A moving hidden camera already has VODKA's 1:1 mouse, so CineCam copies that.
			if looking then
				yaw_delta, pitch_delta = fill_look(dt, yaw_delta, pitch_delta, look_x, look_y, look_stick)
			end
			apply_look(yaw_delta, pitch_delta)
		else
			s.look = 0
			s.look_pitch = 0
		end
		s.gp_prev, s.gp_prev_pitch = gp_yaw, gp_pitch
	elseif cfg.cam_look then
		-- Chase copies the game's mouse and stick sensitivity from the hidden camera.
		-- MKB mouse look starts on right click, then follows that same path.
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
				-- Right click alone does not count as look input, so a held button cannot
				-- follow that return while the mouse is still.
				if not axes_looking and not ctx_menu then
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
				-- Native mouse and vise-mnk often leave the hidden camera still while ViceCam
				-- is on screen. Follow the look controls themselves in that case.
				-- A glance can freeze one axis while the other still moves, so fill each axis alone.
				-- When the hidden camera did move, that delta is the game mouse. Do not replace it
				-- with a second CineCam sensitivity curve.
				if looking and not ctx_menu then
					input, pitch_input = fill_look(dt, input, pitch_input, look_x, look_y, look_stick)
					gp_moved = math.abs(input) > LOOK_EPSILON or math.abs(pitch_input) > LOOK_EPSILON
				end
				apply_look(input, pitch_input)
			end
			s.gp_prev, s.gp_prev_pitch = gp_yaw, gp_pitch
		elseif looking and not ctx_menu then
			apply_look(fallback_look(dt, look_x, look_y, look_stick))
			gp_moved = true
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
	-- While looking, the shot follows the look directly. The game camera and the eased stick
	-- are already smooth, and a second ease on yaw alone made yaw lag behind pitch.
	if looking and not ctx_menu then
		s.orbit = s.look
	else
		s.orbit = wrap_pi(s.orbit + wrap_pi(s.look - s.orbit) * (1 - math.exp(-ORBIT_RATE * dt)))
	end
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
		"vicecam: body %s class %s bike %s family %s big %s size %.2fx%.2fx%.2f",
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

-- Pose from the vehicle position and forward vector, smoothed over time.
-- Flying drone keeps its own shot. Reverse, a 360, and burnout stay on the chase cameras.
local function drone_shot(key: string?): boolean
	return key == Flight.DRONE_KEY or key == Flight.DYN_KEY
end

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

	-- Hold RS and this is the reverse shot, on every preset and every vehicle.
	-- While a car is actually backing up the slow reverse flip stays in charge.
	-- Boats have no reverse flip, so RS still looks behind while the hull drifts.
	local rs_held = ctx.rear_button == true
	local rs_released = s.rs_down and not rs_held
	s.rs_down = rs_held
	if rs_released then
		s.gp_center_time = 0
	end
	local was_behind = s.behind
	local boat_ride = ctx.boat or s.boat
	s.behind = rs_held and ctx.menu ~= true and ctx.focus ~= true and (boat_ride or s.speed >= -0.4)
	if was_behind ~= s.behind then
		s.look, s.orbit, s.look_pitch = 0, 0, 0
		-- The canopy dodge eases from the last lens. After the cut that lens is across the car.
		s.canopy_x, s.canopy_y, s.canopy_ease = nil, nil, false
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
	-- Focus hands the screen to the game. While that flag is still up, reverse, drift
	-- and the 360 stay off so a leftover shot does not swing as the view comes back.
	if focusing then
		s.behind = false
	end
	local dyn = Dynamics.update(dt, ctx, cfg, s.drunk_ok, s.reversing)
	-- Drift lean and the 360 flank belong on a traditional chase shot behind the car.
	-- High, steep, and flight views keep following the car. Mixing those shots with the
	-- drift cam swings the lens against the preset and jitters.
	local flying_now = Flight.active(Presets.active_key())
	local drone_now = drone_shot(Presets.active_key())
	local aerial_now = aerial_shot(Presets.active_key())
	local chase_drift = not focusing and not flying_now and not drone_now and not two_wheel and s.height < 7.0 and s.pitch_now > -24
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
		s.flip = if cfg.cam_reverse_flip and s.reversing and not ctx.boat and not s.boat and not drone_now then 1.0 else 0.0
		s.reverse_view = not s.behind and (s.vel_x * fx + s.vel_y * fy < -0.8 or s.speed < -0.8 or s.reversing or s.flip > 0.04)
		s.heading_prev = target_yaw
	else
		local rate = cfg.cam_smoothing * (if chase_drift then dyn.smoothing else 1)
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
		local look_x, look_y = look_axes()
		local looking_now = look_x ~= 0 or look_y ~= 0 or (input_mode(cfg) == "mkb" and right_click_down())
		-- Look stays in charge. Reverse waits until the player lets go and the shot is centred.
		local look_busy = looking_now or math.abs(s.look) > math.rad(10) or math.abs(s.look_pitch) > 5
		local flip_goal = if focusing then s.flip elseif cfg.cam_reverse_flip and s.reversing and not ctx.boat and not s.boat and not look_busy then 1.0 else 0.0
		-- Flight views and the drone shots keep looking at the car. The chase boom does not swing to the front.
		if flying_now or drone_now then
			flip_goal = 0.0
		end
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
	-- MKB keeps that look. Gas is how you drive, not a request to center.
	if input_mode(cfg) ~= "mkb" and not focusing and ctx.gas == true and not s.behind and (was_reverse_view or s.flip > 0.02) and math.abs(s.look) < math.rad(8) then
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

	local flying = Flight.active(Presets.active_key())
	Collision.note_furniture(true)
	Collision.note_length(s.length)
	local want_x, want_y, want_z
	if flying then
		s.flip = 0.0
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
				-- Under a bridge or in a tunnel the heli shot cannot see the car.
				-- Ease into a street-chase view, then ease back out after the span.
				local cover = Collision.chopper_cover(dt, ctx, cfg, s.ax, s.ay, s.az, s.top, want_z)
				if cover > 0.001 then
					local back = math.max(5.2, s.back + Collision.gap())
					local chase_x = s.ax - s.hx * back
					local chase_y = s.ay - s.hy * back
					local chase_z = s.az + math.max(s.top + 0.35, 1.85)
					want_x += (chase_x - want_x) * cover
					want_y += (chase_y - want_y) * cover
					want_z += (chase_z - want_z) * cover
					s.pitch += (-13.0 - s.pitch) * cover
					s.fov += (72.0 - s.fov) * cover
					local car_yaw = math.deg(math.atan2(-s.hx, s.hy))
					s.view_yaw += (((car_yaw - s.view_yaw + 180) % 360) - 180) * cover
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
	local facing = if s.behind then 1.0 else s.flip
	local view_yaw = (s.yaw :: number) + facing * math.pi + s.orbit
	local look_x, look_y = -math.sin(view_yaw), math.cos(view_yaw)
	local right_x, right_y = math.cos(view_yaw), math.sin(view_yaw)
	local dist = s.dist + dyn.dist
	side += dyn.side + (cfg.cam_side or 0.0)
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
	if pitch_step > 0 then
		s.dip = math.min(SUSP_DIP, s.dip + pitch_step * SUSP_GAIN)
	end
	s.dip = approach(s.dip, 0, SUSP_RECOVER, dt)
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
	s.climb_lift = approach(s.climb_lift, climb_goal, CLIMB_LIFT_RATE, dt)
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
	want_z = (s.z :: number) + hill_lift + s.climb_lift - s.dip + lift + dyn.lift + s.wheelie_z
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
	s.pitch = s.pitch_now + math.deg(boom_pitch) * SLOPE_LOOK + s.look_pitch + pitch_off + dyn.pitch
	-- The extra descent clearance tilts the lens down by the same angle, so the rider stays framed.
	s.pitch -= math.deg(math.atan2(hill_extra, math.max(dist, 0.5)))
	s.view_yaw = math.deg(wrap_pi(view_yaw)) + yaw_off + dyn.yaw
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
	s.lean_roll = approach(s.lean_roll, lean_goal, TWO_WHEEL_ROLL_RATE, dt)
	s.roll = roll + dyn.roll + s.lean_roll
	end

	-- Ease the 360 shot in and out at the same rate as the burnout, so a drift, a spin and the
	-- chase cam hand off without a pop. The side is chosen as the shot comes in and then held,
	-- so a full rotation does not throw the camera to the other flank halfway round.
	local want_spin = if chase_drift and not drone_now and dyn.spin > 0.45 then 1 else 0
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
		local rig = chase_rig(cfg)
		want_x, want_y, want_z = blend_rig(k, nfx, nfy, nrx, nry, rig.spin_back, s.spin_sign * rig.spin_side, rig.spin_height, 0, 0, rig.spin_aim, rig.spin_fov, want_x, want_y, want_z)
	end

	local both = not focusing and not aerial_now and ctx.gas == true and ctx.brake == true and not ctx.boat and not s.boat and math.abs(s.speed) < BURNOUT_SPEED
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
	if high_shot(Presets.active_key()) and want_x ~= nil and want_y ~= nil and want_z ~= nil then
		local dx, dy, canopy_k = Collision.canopy_dodge(dt, ctx, cfg, s.ax, s.ay, s.az, want_x, want_y, want_z, s.hx, s.hy)
		want_x += dx
		want_y += dy
		if canopy_k > 0.02 then
			local look_yaw = math.deg(math.atan2(-(s.ax - want_x), s.ay - want_y))
			s.view_yaw += (((look_yaw - s.view_yaw + 180) % 360) - 180) * canopy_k * 0.72
			-- A lens buried in leaves drops toward helmet height as well as sliding aside.
			-- Chopper chase keeps the held elevation. Cover under a deck is the drop.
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
		local cover = if Presets.active_key() == "b:chopper_chase" then Collision.cover() else 0.0
		local pose_x, pose_y = want_x, want_y
		local chopper_cover = cover > 0.92
		if chopper_cover then
			-- The covered chopper is a chase shot. Keep it under the deck and behind the car.
			s.x, s.y, s.cz = Collision.solve(dt, ctx, cfg, s.ax, s.ay, s.az, s.top, want_x, want_y, want_z)
		else
			local duck = Flight.kind(Presets.active_key()) == "drone" or cover > 0.02
			s.x, s.y, s.cz = Collision.solve_flight(dt, ctx, cfg, s.ax, s.ay, s.az, s.top, want_x, want_y, want_z, duck)
			-- An uncovered chopper keeps the held elevation. Collision may slide XY,
			-- but height stays inside the 85 to 115 ft band.
			if Presets.active_key() == "b:chopper_chase" and cover < 0.02 then
				local held = Flight.chopper_z()
				if held ~= nil then
					s.cz = held
				end
			end
		end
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
		-- A covered chopper already holds the street-chase yaw and pitch.
		if cover < 0.55 and Collision.canopy() < 0.35 then
			s.view_yaw, s.pitch = Flight.aim_lens(s.x, s.y, s.cz)
			-- The rebuilt aim keeps the drunk sway and speed shake. Chopper chase holds its pitch.
			s.view_yaw += yaw_off + dyn.yaw
			if Presets.active_key() ~= "b:chopper_chase" then
				s.pitch += pitch_off + dyn.pitch
			end
			-- A wall can pull the heli in. Height stays put, and the lens looks down
			-- far enough to keep the car in the shot.
			if Presets.active_key() == "b:chopper_chase" and type(pose_x) == "number" and type(pose_y) == "number" then
				local want_h = math.sqrt((pose_x - s.ax) * (pose_x - s.ax) + (pose_y - s.ay) * (pose_y - s.ay))
				local now_h = math.sqrt((s.x - s.ax) * (s.x - s.ax) + (s.y - s.ay) * (s.y - s.ay))
				if now_h + 3.5 < want_h then
					local fx, fy, fz = Collision.focus()
					local horiz = math.sqrt((fx - s.x) * (fx - s.x) + (fy - s.y) * (fy - s.y))
					local look_p = math.deg(math.atan2(fz - s.cz, math.max(horiz, 0.2)))
					s.pitch = math.clamp(math.min(s.pitch, look_p), -80.0, 0.0)
				end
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
		if Presets.active_key() == "b:chopper_chase" then
			-- Ceiling clamps can yank a 100 ft shot under a deck. Ease that drop and the climb back.
			if cover > 0.02 then
				s.chopper_ease = true
			end
			if s.chopper_ease then
				if s.chopper_z == nil then
					s.chopper_z = s.cz
				end
				local target_z = s.cz
				local max_step = 36.0 * dt
				local dz = target_z - (s.chopper_z :: number)
				if dz > max_step then
					s.cz = (s.chopper_z :: number) + max_step
				elseif dz < -max_step then
					s.cz = (s.chopper_z :: number) - max_step
				end
				s.chopper_z = s.cz
				if cover < 0.02 and math.abs(target_z - s.cz) < 0.15 then
					s.chopper_ease = false
				end
			else
				s.chopper_z = s.cz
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

-- The gameplay camera that will take the screen. While ViceCam is still rendering this is
-- the handoff target. Drive-by and Focus use that same camera.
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
	-- A failed gameplay read that falls back to the ViceCam shot would glide nowhere.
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
		s.gp_skip = GP_RESET_SKIP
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

-- ViceCam holds streaming focus, the HD area and the lens frustum (far shots only).
function Camera.streaming(): boolean
	return s.stream_on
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
	if s.destroy_at ~= nil and ctx.clock >= s.destroy_at then
		destroy_now()
	end
	if s.rendering and ctx.menu ~= true then
		keep_look_alive()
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
		-- Aim ended mid-handoff. Glide back to ViceCam from the shot on screen.
		local ms = ease_ms or USER_BLEND_MS
		stop_return_blend()
		if ms > 0 and begin_return_blend(ctx, ms) then
			apply_return_blend(ctx, dt, true)
			s.settled_at = clock + ms / 1000 + 0.1
		else
			apply_pose()
		end
	elseif should and not s.rendering then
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
		local cat = Scenarios.label(Camera.category())
		local framed = string.format(", %.1f m back, %.1f m up", s.dist, s.height)
		local stream = if s.stream_on then ", stream held" else ", stream game"
		return label .. drunk .. burn .. center .. input .. ", look " .. s.look_src .. ", " .. cat .. framed .. stream
	end
	return if s.desired then "suspended" else "idle"
end

return Camera
