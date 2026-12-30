--!nonstrict
-- Camera collision for the driving camera. Given the spot a shot wants, it works out where the
-- camera can sit, and keeps the car in view from there.
--
--   pivot   a point just above the car (and the rider's head), lowered under any ceiling.
--   boom    a fan of probes from the pivot to the wanted spot. The camera stops in front of the
--           first wall. When that leaves no room behind the car, it rises over the car.
--   lift    probes from the camera to the car. A low wall or a crest that hides the body
--           raises the camera until the car shows again.
--   ground  the camera never sinks into the road under it.
--
-- Cars and people going past, the player's own vehicle, thin props (poles, signs, bins) and
-- trees do not stop the camera. A probe that meets one carries on past it, so a wall behind
-- still counts. The camera module turns the lens afterwards, so the car keeps its place in the frame.
--
-- Natives (verified on 1.0.2.1):
--   SHAPETEST::START_SHAPE_TEST_LOS_PROBE  "v3,v3,i32,h,i32->i32"  start, end, flags, ignore entity, options
--   SHAPETEST::GET_SHAPE_TEST_RESULT       "i32,buf,buf,buf,buf,b->u32"
--     int* hit, Vector3* end, Vector3* normal, Entity* hit entity, filter flag. Status 2 is done.
--   ENTITY::GET_ENTITY_TYPE "h->u32" (1 ped, 2 vehicle, 3 object)
--   ENTITY::_GET_ENTITY_LOCAL_BOUNDING_BOX "h,buf,buf->"
--   MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD "v3,buf,buf->b"
--   ENTITY::_GET_ENTITY_RIGHT_VECTOR "h->v3"
-- A probe answers a tick or so after it is asked, so every ray keeps its last answer until the
-- next one comes in.

local Collision = {}

local PROBE_ALL = -1
-- Every collision type except foliage (bit 256 on GTA V). Not confirmed on this build yet, so
-- it sits behind a Debug switch.
local PROBE_NO_FOLIAGE = 255
local PROBE_OPTIONS = 7 -- skip glass, see-through and no-collision surfaces
local PROBE_STALE = 0.5
local ANSWER_STALE = 1.0 -- an answer this old no longer counts (probes stopped coming back)
local MAX_RESTARTS = 6 -- a wall behind a bus, a pole and a person still has to count
local THIN_PROP = 1.0 -- metres across: narrower objects do not stop the camera
local TREE_HEIGHT = 2.2 -- metres: a tall object is a tree, and the camera flies through it
local TREE_SIDE = 2.4 -- metres each side of a map hit: a narrow trunk is a tree
local POLE_SIDE = 1.15 -- metres each side: a lamp, sign post or traffic pole
local HANG_DROP = 2.35 -- metres a hanging sign or lamp arm has open air under it
local KIND_CACHE = 64
local NO_ENTITY = string.rep("\0", 16)

local RIDER_HEAD = 1.7 -- metres above a vehicle's origin a seated rider's head reaches
local PIVOT_UP = 0.65
local FOCUS_UP = 0.6 -- the car's middle, as a share of its height over the origin
local CEILING_GAP = 0.3
local CEILING_REACH = 1.0 -- metres the ceiling probe looks past the highest spot the camera wants
local MARGIN = 0.55 -- metres kept between the camera and a wall
local LOOKAHEAD = 0.9 -- metres past the camera the boom looks, so a wall is caught early
local BIKE_LOOKAHEAD = 2.1 -- motorcycles swing onto a wall faster than a car, so the boom looks further
local FAN = 0.25
local BIKE_FAN = 0.45 -- a motorcycle turn swings the boom onto a side wall, so the fan looks wider
local WALL_MEMORY = 0.8 -- seconds a confirmed wall skips the pole and sign checks
local WALL_SAME = 2.5 -- metres: a new hit this close to a confirmed wall is the same wall
local BIKE_SIDE_WARN = 1.6 -- metres beside the lens: a wall this close starts the boom pull
local BIKE_SIDE_RATE = 8.0
local BIKE_SIDE_FLOOR = 0.60 -- shortest boom share a side wall may ask for on its own
local FAN_DIRS = { { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
local MIN_BOOM = 2.0 -- metres from the pivot: closer than this, the camera rises over the car
local RISE_RATE = 8.0
local OUT_RATE = 2.5
-- High speed makes a wall arrive sooner, and an instant pull-in feels like a snap.
-- Ease that move, and look farther ahead so the camera still clears the wall.
local FAST_SPEED = 28.0 -- m/s, about 60 mph
local IN_RATE_SLOW = 16.0
local IN_RATE_FAST = 7.0
local BIKE_IN_RATE = 24.0 -- motorcycle wall pull follows the early warning before the hard limit
local WARN_TIME = 0.08 -- seconds of travel the boom looks ahead, so the ease can start
local WARN_LEAD = 2.4 -- metres of early pull, kept short so the boom does not collapse onto the car
local BIKE_WARN_TIME = 0.16
local BIKE_WARN_LEAD = 3.8
local OUT_HOLD = 0.25 -- seconds the way must stay clear before the camera eases back out
-- A wall that turns up inside the boom draws the lens in over a few frames. One frame reads as a cut.
local PULL_RATE = 15.0
local PULL_SPEED = 32.0 -- m/s: the most a pull may move the lens
local PULL_ACCEL = 240.0 -- m/s each second: how quickly a pull builds up to that speed
local DOUBT_SPEED = 5.0 -- m/s: a hit that may still turn out to be a pole, tree or sign pulls this gently
local BIKE_PULL = 2.1 -- boom share per second a two-wheeler pull may use
local PARKED_DROP = 8.0 -- m/s the rise comes down at when the car is parked
local PULL_SNAP = 0.25 -- seconds after a cut or a new shot that a pull may still be instant
-- Chopper chase looks down a long line between buildings.
local SIGHT_UP = 0.5 -- metres over the roof or the rider's head the line starts
local SIGHT_PAST = 2.5 -- metres past the lens the line looks
local SIGHT_MARGIN = 1.6 -- metres kept in front of a building
local SIGHT_FAN = 1.3 -- metres either side of the lens that must be clear too
local SIGHT_LEAD = 0.6 -- seconds ahead: the zoom starts before the building is in the way
local SIGHT_LEAD_MAX = 24.0 -- metres
local SIGHT_MIN = 5.5 -- metres: the closest the chopper comes
local SIGHT_IN = 8.0 -- how quickly it zooms in
local SIGHT_OUT = 1.7 -- how slowly it eases back out
local SIGHT_SPEED = 48.0 -- m/s: the most the zoom may move the lens
local SIGHT_HOLD = 0.7 -- seconds the view must stay clear before it backs out
local CEILING_RATE = 2.0
local BRIDGE_AHEAD_MIN = 22.0 -- metres ahead at a crawl, far enough to see a deck before the car
local BRIDGE_AHEAD_MAX = 78.0 -- metres ahead at highway speed
local BRIDGE_LOOK_SEC = 1.05 -- seconds of travel the far probe covers
local BRIDGE_LOOK_LEAD = 8.0 -- metres past that travel, so the blend starts before the span
local BRIDGE_NEAR = 10.0 -- metres ahead the near probe holds cover until the car reaches the deck
local BRIDGE_DROP = 2.8 -- how fast a drone drops to the bridge clearance
local BRIDGE_RISE = 0.85 -- how slowly it climbs back after the span
local BRIDGE_UNDER = 0.75 -- metres kept under a deck the drone can fit through
local DRONE_BRIDGE_FLOOR = 1.35 -- metres over the roof while the drone ducks a deck
local BRIDGE_OVER = 2.6 -- metres above the underside when the gap is too low
local BRIDGE_LAG = 9.5 -- metres the drone falls behind while the car runs under
local BRIDGE_LAG_IN = 4.4
local BRIDGE_LAG_OUT = 1.7
local DECK_SIDE = 4.2 -- metres left and right: a real deck fills both sides
local DECK_DEPTH_MIN = 2.4 -- metres ahead and behind at a crawl: a sign or gantry is thin along the road
local DECK_DEPTH_MAX = 4.8 -- metres ahead and behind at speed, so a fast pass still lands on the deck
local DECK_DEPTH_PER = 0.04
local DECK_SLACK = 1.15 -- metres: side hits this close in height still count as the same deck
local BRIDGE_GAP_MIN = 10.0 -- metres of open sky at a crawl before a clustered span is finished
local BRIDGE_GAP_MAX = 34.0 -- metres of open sky at speed, so two close spans stay one cover
local BRIDGE_GAP_BASE = 8.0
local BRIDGE_GAP_PER = 0.45
local HELMET_LIFT = 0.22 -- metres over the helmet while the drone ducks a bridge
local BRIDGE_STAND = 0.35 -- extra metres behind one car length
local OPEN_SKY = 40.0
local TUNNEL_CLEAR = 9.0 -- metres of ceiling that count as a tunnel or a closed deck
local TUNNEL_ROOF = 1.55 -- metres over the roof once the drone is inside
local TUNNEL_HOLD = 0.28 -- seconds of ceiling ahead and overhead before the tunnel shot
local TUNNEL_RATE = 2.2
local LIFT_MAX = 3.0
local LIFT_RATE = 2.5
local LIFT_DROP = 1.0
local LIFT_STEP = 0.6 -- how far below the camera the "can it come down" probe looks
local LIFT_HOLD = 0.4
local VIS_GAP = 0.3
local LOW_TOP = 3.2 -- metres over the car's origin: a flat top under this can be a wall, not a sign
local VIS_UNDER = 0.12 -- metres under the lens the car must still show from
local GROUND_CLEAR = 0.3
-- The road under a low lens comes and goes across dips and slope changes. A hard floor cut
-- the shot up and back down. The lift rises quickly, may give this much of the clearance
-- for a moment, and settles back slowly when the road falls away.
local GROUND_SOFT = 0.15
local GROUND_RISE = 20.0
local GROUND_FALL = 3.0
local FLIGHT_GROUND_CLEAR = 1.85 -- a flight lens this close to the road clips the map
local FLIGHT_GROUND_MIN = 0.6 -- the lowest a drone set by its own Height may sit over the road
local BODY_GAP = 0.48 -- metres kept between the camera and the car's own body
local CUT_DOT = 0.26 -- the boom turned more than about 75 degrees in one tick: a cut, not a swing
local CUT_MEMORY = 6.0 -- seconds the other side's boom share is kept for the cut back
local CUT_STAY = 1.0 -- metres the car may move before that memory no longer matches the walls
local NEAR_BODY = 8.0 -- an unnamed hit this close to the player car gets the roof check
local OWN_PAD = 0.3 -- metres around the measured box that an unnamed hit still counts as the car
local OWN_ROOF_PAD = 0.15
local TRAFFIC_TOP_MIN = 1.05 -- metres over the car's origin: a lower top is a barrier or kerb
local TRAFFIC_TOP_MAX = 2.7 -- a taller top is a wall, a bus or a building, and stays solid
local TOP_FROM = 3.6 -- metres over the car's origin the roof probe starts
local TOP_STEP = 0.35 -- metres into the hit surface the roof probe drops through

local hit_buf, end_buf, normal_buf, ent_buf = buffer.create(16), buffer.create(16), buffer.create(16), buffer.create(16)
local box_lo, box_hi = buffer.create(16), buffer.create(16)
local ground_z, ground_n = buffer.create(16), buffer.create(16)
local water_h = buffer.create(16)

local clock = 0.0
local own: string? = nil
local own_pos = { x = 0.0, y = 0.0, z = 0.0 }
local body_gap = BODY_GAP
local min_boom = MIN_BOOM
local lean_box = false -- motorcycles: keep-out follows lean
local keep_out_of_body: (any, number, number, number, number, number, number, number?, number?, number?) -> (number, number, number)
local read_body: (string?) -> ()
-- Local car box, refreshed when the vehicle changes.
local body = { veh = nil :: string?, lo = { -1.0, -2.3, -0.5 }, hi = { 1.0, 2.3, 1.5 } }
-- The player car's real pose this tick, for hits that come back without a usable handle.
local own_frame = { x = 0.0, y = 0.0, z = 0.0, fx = 0.0, fy = 1.0, fz = 0.0, rx = 1.0, ry = 0.0, ux = 0.0, uy = 0.0, uz = 1.0 }

function Collision.note_body(kind: string?)
	if kind == "large" or kind == "boat" or kind == "aircraft" then
		body_gap = 0.62
	elseif kind == "suv" or kind == "pickup" or kind == "van" or kind == "offroad" then
		body_gap = 0.54
	else
		body_gap = BODY_GAP
	end
	-- Closer bike and cart shots sit inside the car boom floor. A shorter floor keeps
	-- Rider close and other low shots from rising over a small body when a wall pulls in.
	if kind == "motorcycle" or kind == "offroad_motorcycle" or kind == "scooter" or kind == "bicycle" or kind == "quad" or kind == "cart" then
		min_boom = 1.35
	else
		min_boom = MIN_BOOM
	end
	lean_box = kind == "motorcycle" or kind == "offroad_motorcycle" or kind == "scooter" or kind == "bicycle"
end

function Collision.gap(): number
	return body_gap
end
local kinds: { [string]: string } = {}
local kind_count = 0

local function call(name: string, sig: string, ...): (boolean, ...any)
	return pcall(vise.native.call, name, sig, ...)
end

local function approach(current: number, target: number, rate: number, dt: number): number
	return current + (target - current) * (1 - math.exp(-rate * dt))
end

-- One ray: the probe in flight and the last answer (distance from the origin to the first hit
-- that stops it, or nil when the way is clear). `stop_at_own` ends the ray on the player's car.
local function new_ray(stop_at_own: boolean)
	return {
		handle = nil :: number?,
		t = 0.0,
		ox = 0.0, oy = 0.0, oz = 0.0,
		ex = 0.0, ey = 0.0, ez = 0.0,
		len = 0.0, -- origin to end
		span = 0.0, -- origin to the camera spot the ray was asked for
		restarts = 0,
		dist = nil :: number?,
		kind = "clear",
		at = -math.huge,
		stop_at_own = stop_at_own,
		keep_solid = false, -- ceiling rays still count a tree canopy as cover
		count_trees = false, -- canopy rays treat a tree as a blocked view
		lazy = false, -- a clear answer may wait before the next probe
		cover = false, -- ceiling and deck-span rays must still see signs so the deck test can reject them
		thin_handle = nil :: number?,
		thin_t = 0.0,
		thin_stage = 0, -- 1: across X, 2: across Y, 3: pole X, 4: pole Y
		hang_handle = nil :: number?,
		hang_t = 0.0,
		top_handle = nil :: number?, -- roof probe over an unnamed hit beside the car
		top_t = 0.0,
		hit_x = 0.0,
		hit_y = 0.0,
		hit_z = 0.0,
		hit_nx = 0.0,
		hit_ny = 0.0,
		hit_nz = 1.0,
		thin_ox = 0.0,
		thin_oy = 0.0,
		thin_oz = 0.0,
		pending_kind = "map",
		pending_dist = nil :: number?,
		tree_x = 0.0,
		tree_y = 0.0,
		tree_z = 0.0,
		tree_until = -math.huge,
		wall_x = 0.0,
		wall_y = 0.0,
		wall_z = 0.0,
		wall_until = -math.huge,
	}
end

local s = {
	boom = {} :: { any },
	ceil = new_ray(false),
	lens_up = new_ray(false),
	lens_lead = new_ray(false),
	lens_limit = nil :: number?, -- world height for the last solved chase shot
	lens_anchor = 0.0,
	lens_hold = -math.huge,
	rise = new_ray(false),
	vis = new_ray(true),
	vis_low = new_ray(true),
	side_l = new_ray(false),
	side_r = new_ray(false),
	flight = new_ray(false),
	flight_move = new_ray(false),
	sight = {} :: { any }, -- chopper: five rays to the lens, then three from where the car will be
	sight_len = nil :: number?, -- metres of that line in use, or nil with a clear view
	sight_v = 0.0,
	sight_out_at = -math.huge,
	sight_from = -math.huge, -- clock when this side of the car was first looked at
	sight_hx = nil :: number?,
	sight_hy = nil :: number?,
	sight_cut = nil :: any,
	ahead = new_ray(false),
	ahead_n = new_ray(false),
	ceil_l = new_ray(false),
	ceil_r = new_ray(false),
	ceil_f = new_ray(false),
	ceil_b = new_ray(false),
	ahead_l = new_ray(false),
	ahead_r = new_ray(false),
	ahead_f = new_ray(false),
	ahead_b = new_ray(false),
	ahead_nl = new_ray(false),
	ahead_nr = new_ray(false),
	ahead_nf = new_ray(false),
	ahead_nb = new_ray(false),
	canopy = new_ray(true),
	canopy_l = new_ray(true),
	canopy_r = new_ray(true),
	chop_live = new_ray(false), -- chopper: line from the car to the live heli
	chop_other = new_ray(false), -- and the mirrored side
	movie = { new_ray(false), new_ray(false), new_ray(false) },
	flight_frac = 1.0,
	flight_x = nil :: number?,
	flight_y = nil :: number?,
	flight_z = nil :: number?,
	mask = PROBE_ALL,
	chase = false, -- the rays being read belong to a driving shot, not a drone or the chopper
	frac = 1.0, -- share of the boom the camera uses
	pull_v = 0.0, -- m/s the wall pull has built up to
	rise_v = 0.0,
	out_at = -math.huge,
	rise_h = 0.0, -- metres the camera rises over the car when there is no room behind it
	rise_frac = 1.0,
	rise_out_at = -math.huge,
	ceil_up = 40.0, -- metres from the origin to the ceiling over the car (or as far as was looked)
	ceil_target = 40.0,
	ceil_out_at = -math.huge,
	ahead_up = 40.0, -- metres from the origin to a ceiling ahead of the car
	ahead_target = 40.0,
	bridge_height = nil :: number?, -- relative to the vehicle, never held in world space
	drone_over = false,
	bridge_lag = 0.0,
	ceil_hit_at = -math.huge,
	ahead_hit_at = -math.huge,
	ahead_near_up = 40.0,
	ahead_near_hit_at = -math.huge,
	ceil_deck = false,
	ahead_deck = false,
	ahead_near_deck = false,
	drive_speed = 0.0,
	look_ahead = 14.0,
	bridge_gap = 10.0,
	deck_span = 2.4,
	near_on = false,
	bridge_lock = false,
	bridge_clear = 0.0,
	bridge_clear_t = 0.0,
	bridge_under = false,
	bridge_seen = 0.0,
	keep_under_h = nil :: number?, -- drone height under the last deck, held through a gap between spans
	furniture_pass = true,
	body_len = 4.6,
	tunnel_k = 0.0,
	tunnel_since = nil :: number?,
	canopy_k = 0.0, -- 0..1 high-camera dodge out of a tree canopy
	canopy_side = 1.0,
	canopy_since = nil :: number?,
	canopy_clear_since = nil :: number?,
	lift = 0.0, -- metres added to the wanted spot while the car is hidden
	hidden = false,
	low_clear = false,
	low_since = nil :: number?,
	ground = false, -- the ground under the camera pushed it up this tick
	ground_lift = 0.0, -- metres the road under the lens is holding it up, eased
	fx = 0.0, fy = 0.0, fz = 0.0,
	probes = 0,
	hit_kind = "none",
	hit_dist = 0.0,
	-- Boom and flight headings from the car, last tick. A cut to the other side keeps the
	-- side it left, so a release can go straight back to the share that side already had.
	boom_hx = nil :: number?,
	boom_hy = nil :: number?,
	flight_hx = nil :: number?,
	flight_hy = nil :: number?,
	cut = nil :: any,
	flight_cut = nil :: any,
	cut_at = -math.huge, -- clock of the last cut
	boom_from = -math.huge, -- clock when this boom started, after a cut or a reset
	cut_guess = false, -- the boom share came back from memory and waits for fresh answers
	flight_guess = false,
}
-- Tree canopy is not a bridge. Ceiling rays pass through trees so a tree-lined
-- road does not drop the drone onto the asphalt.
s.ceil.keep_solid = false
s.ahead.keep_solid = false
s.ahead_n.keep_solid = false
s.ceil_l.keep_solid = false
s.ceil_r.keep_solid = false
s.ceil_f.keep_solid = false
s.ceil_b.keep_solid = false
s.ahead_l.keep_solid = false
s.ahead_r.keep_solid = false
s.ahead_f.keep_solid = false
s.ahead_b.keep_solid = false
s.ahead_nl.keep_solid = false
s.ahead_nr.keep_solid = false
s.ahead_nf.keep_solid = false
s.ahead_nb.keep_solid = false
s.ceil.cover = true
-- Local clearance is a separate question from whether a span is wide
-- enough to trigger the bridge shot. A narrow concrete beam still counts.
for _, ray in { s.lens_up, s.lens_lead } do
	ray.cover, ray.keep_solid = true, true
end
s.ahead.cover = true
s.ahead_n.cover = true
s.ahead_n.lazy = true
s.ceil_l.cover = true
s.ceil_r.cover = true
s.ceil_f.cover = true
s.ceil_b.cover = true
s.ahead_l.cover = true
s.ahead_r.cover = true
s.ahead_f.cover = true
s.ahead_b.cover = true
s.ahead_nl.cover = true
s.ahead_nr.cover = true
s.ahead_nf.cover = true
s.ahead_nb.cover = true
s.canopy.count_trees = true
s.canopy_l.count_trees = true
s.canopy_r.count_trees = true
for _ = 1, #FAN_DIRS do
	-- Every fan ray stays live. A side ray that waited found the wall late and pulled harder.
	table.insert(s.boom, new_ray(false))
end
for _ = 1, 8 do
	local ray = new_ray(false)
	ray.sure = nil -- distance to a hit the pole, tree and sign checks have confirmed
	table.insert(s.sight, ray)
end

function Collision.note_furniture(pass: boolean)
	s.furniture_pass = pass == true
end

function Collision.note_length(length: number?)
	if type(length) == "number" and length > 0.4 then
		s.body_len = length
	end
end

local function vehicle_sized(ent: string): boolean
	buffer.fill(box_lo, 0, 0)
	buffer.fill(box_hi, 0, 0)
	if not call("ENTITY::_GET_ENTITY_LOCAL_BOUNDING_BOX", "h,buf,buf->", ent, box_lo, box_hi) then
		return false
	end
	local w = math.abs(buffer.readf32(box_hi, 0) - buffer.readf32(box_lo, 0))
	local d = math.abs(buffer.readf32(box_hi, 4) - buffer.readf32(box_lo, 4))
	local h = math.abs(buffer.readf32(box_hi, 8) - buffer.readf32(box_lo, 8))
	return w - w == 0 and d - d == 0 and h - h == 0 and w > 0.6 and w < 6 and d > 1.2 and d < 28 and h > 0.4 and h < 8
end

-- Holds the player car's pose for this tick. Every entry point that probes calls this first.
local function note_own(ctx, ax: number, ay: number, az: number)
	own_pos.x, own_pos.y, own_pos.z = ax, ay, az
	own_frame.x = if type(ctx.px) == "number" then ctx.px else ax
	own_frame.y = if type(ctx.py) == "number" then ctx.py else ay
	own_frame.z = if type(ctx.pz) == "number" then ctx.pz else az
	local fx = if type(ctx.fx) == "number" then ctx.fx else 0.0
	local fy = if type(ctx.fy) == "number" then ctx.fy else 1.0
	local fz = if type(ctx.fz) == "number" then ctx.fz else 0.0
	local flen = math.sqrt(fx * fx + fy * fy + fz * fz)
	if flen < 1e-4 then
		fx, fy, fz = 0.0, 1.0, 0.0
	else
		fx, fy, fz = fx / flen, fy / flen, fz / flen
	end
	local hlen = math.sqrt(fx * fx + fy * fy)
	local hx, hy = if hlen > 1e-4 then fx / hlen else 0.0, if hlen > 1e-4 then fy / hlen else 1.0
	local rx, ry = hy, -hx
	local ux, uy, uz = ry * fz, -rx * fz, rx * fy - ry * fx
	local ulen = math.sqrt(ux * ux + uy * uy + uz * uz)
	if ulen < 1e-4 then
		ux, uy, uz = 0.0, 0.0, 1.0
	else
		ux, uy, uz = ux / ulen, uy / ulen, uz / ulen
	end
	own_frame.fx, own_frame.fy, own_frame.fz = fx, fy, fz
	own_frame.rx, own_frame.ry = rx, ry
	own_frame.ux, own_frame.uy, own_frame.uz = ux, uy, uz
	read_body(ctx.veh)
end

-- Probes skip the player car. Its rider, traffic and anything else still come back, and
-- classify passes them through.
local function own_ignore(ctx): string
	return ctx.veh or ctx.ped or NO_ENTITY
end

local function to_own(x: number, y: number, z: number): (number, number, number)
	local f = own_frame
	local dx, dy, dz = x - f.x, y - f.y, z - f.z
	return dx * f.rx + dy * f.ry, dx * f.fx + dy * f.fy + dz * f.fz, dx * f.ux + dy * f.uy + dz * f.uz
end

local function own_top(): number
	return if lean_box then math.max(body.hi[3], RIDER_HEAD) else body.hi[3]
end

local function near_player_car(hx: number, hy: number, hz: number): boolean
	local dx, dy, dz = hx - own_pos.x, hy - own_pos.y, hz - own_pos.z
	return dx * dx + dy * dy + dz * dz <= NEAR_BODY * NEAR_BODY
end

-- A missing handle on the body itself, from the measured box in the car's own frame. A long
-- hood or a van nose is still the car. A ceiling just above the roof is not.
local function hit_on_own_body(hx: number?, hy: number?, hz: number?): boolean
	if hx == nil or hy == nil or hz == nil then
		return false
	end
	local lx, ly, lz = to_own(hx, hy, hz)
	local lo, hi = body.lo, body.hi
	return lx > lo[1] - OWN_PAD and lx < hi[1] + OWN_PAD and ly > lo[2] - OWN_PAD and ly < hi[2] + OWN_PAD
		and lz > lo[3] - OWN_PAD and lz < own_top() + OWN_ROOF_PAD
end

-- Metres along (ux, uy, uz) from a point on the car until the ray is out of the body box.
local function own_exit(hx: number, hy: number, hz: number, ux: number, uy: number, uz: number): number
	local f = own_frame
	local p = { to_own(hx, hy, hz) }
	local d = { ux * f.rx + uy * f.ry, ux * f.fx + uy * f.fy + uz * f.fz, ux * f.ux + uy * f.uy + uz * f.uz }
	local lo = { body.lo[1] - OWN_PAD, body.lo[2] - OWN_PAD, body.lo[3] - OWN_PAD }
	local hi = { body.hi[1] + OWN_PAD, body.hi[2] + OWN_PAD, own_top() + OWN_ROOF_PAD }
	local t = math.huge
	for i = 1, 3 do
		if d[i] > 1e-6 then
			t = math.min(t, (hi[i] - p[i]) / d[i])
		elseif d[i] < -1e-6 then
			t = math.min(t, (lo[i] - p[i]) / d[i])
		end
	end
	if t == math.huge then
		return 0.05
	end
	return math.clamp(t, 0, 30) + 0.05
end

-- An unnamed hit close to the car at traffic height could be a passing car. Only a roof
-- probe can tell, so the old answer holds until it does.
local function maybe_traffic(ray, hx: number, hy: number, hz: number): boolean
	if ray.cover or ray.count_trees or ray.keep_solid then
		return false
	end
	-- At speed the warning fan reaches past 8 m. A late hit can be even
	-- farther behind us. Check the whole cinematic boom for a vehicle roof.
	if not ray.cinema and not near_player_car(hx, hy, hz) then
		return false
	end
	return hz > own_pos.z - 0.7 and hz < own_pos.z + TRAFFIC_TOP_MAX
end

-- What a hit entity is to the camera: "map" and "object" stop it. "own", "ped", "traffic",
-- "prop" (a thin object) and "tree" are passed through. A failed handle or type read must not
-- turn a car into a wall.
local function classify(ent: string, hx: number?, hy: number?, hz: number?): string
	if not vise.native.handle_valid(ent) then
		-- A missing handle on the player's car is the car, not a wall or a tree.
		if hit_on_own_body(hx, hy, hz) then
			return "own"
		end
		return "map"
	end
	if own ~= nil and ent == own then
		return "own"
	end
	local cached = kinds[ent]
	if cached ~= nil then
		return cached
	end
	local kind = "map"
	local ok, t = call("ENTITY::GET_ENTITY_TYPE", "h->u32", ent)
	if ok and t == 1 then
		kind = "ped"
	elseif ok and t == 2 then
		kind = "traffic"
	elseif ok and t == 3 then
		kind = "object"
		buffer.fill(box_lo, 0, 0)
		buffer.fill(box_hi, 0, 0)
		if call("ENTITY::_GET_ENTITY_LOCAL_BOUNDING_BOX", "h,buf,buf->", ent, box_lo, box_hi) then
			local w = math.abs(buffer.readf32(box_hi, 0) - buffer.readf32(box_lo, 0))
			local d = math.abs(buffer.readf32(box_hi, 4) - buffer.readf32(box_lo, 4))
			local h = math.abs(buffer.readf32(box_hi, 8) - buffer.readf32(box_lo, 8))
			local across = math.max(w, d)
			if across - across == 0 and across > 0.01 and across < THIN_PROP then
				kind = "prop"
			elseif h - h == 0 and h >= TREE_HEIGHT then
				kind = "tree"
			end
		end
	elseif vehicle_sized(ent) then
		-- GET_ENTITY_TYPE failed or returned nothing useful. A car-sized body still passes through.
		kind = "traffic"
	end
	-- A failed type read can recover on the next probe, so that answer is not cached.
	if ok and (t == 1 or t == 2 or t == 3) then
		if kind_count >= KIND_CACHE then
			table.clear(kinds)
			kind_count = 0
		end
		kinds[ent] = kind
		kind_count += 1
	end
	return kind
end

local function launch(ray, sx: number, sy: number, sz: number, ignore: string): boolean
	local mask = if ray.count_trees then PROBE_ALL else s.mask
	local ok, handle = call("SHAPETEST::START_SHAPE_TEST_LOS_PROBE", "v3,v3,i32,h,i32->i32", sx, sy, sz, ray.ex, ray.ey, ray.ez, mask, ignore, PROBE_OPTIONS)
	if ok and type(handle) == "number" then
		ray.handle = handle
		ray.t = clock
		s.probes += 1
		return true
	end
	ray.handle = nil
	return false
end

-- Asks a fresh probe along the ray once the last one has answered.
local function aim(ray, ox: number, oy: number, oz: number, ex: number, ey: number, ez: number, span: number, ignore: string)
	if ray.handle ~= nil or ray.thin_handle ~= nil or ray.hang_handle ~= nil or ray.top_handle ~= nil then
		return
	end
	-- A clear side ray can wait a few frames while the car is in the open.
	-- A hit, the ceiling and the centre boom still refresh as soon as they answer.
	if ray.lazy and ray.dist == nil and clock - ray.at < 0.12 then
		return
	end
	ray.ox, ray.oy, ray.oz = ox, oy, oz
	ray.ex, ray.ey, ray.ez = ex, ey, ez
	ray.len = math.sqrt((ex - ox) ^ 2 + (ey - oy) ^ 2 + (ez - oz) ^ 2)
	ray.span = span
	ray.restarts = 0
	launch(ray, ox, oy, oz, ignore)
end

local function settle(ray, dist: number?, kind: string)
	ray.dist = dist
	ray.kind = kind
	ray.at = clock
end

-- The cross probes proved this hit is a wall. Later hits on the same surface take effect at
-- once, so a closing wall moves the camera every frame instead of every few frames.
local function settle_wall(ray)
	settle(ray, ray.pending_dist, ray.pending_kind)
	ray.wall_x, ray.wall_y, ray.wall_z = ray.hit_x, ray.hit_y, ray.hit_z
	ray.wall_until = clock + WALL_MEMORY
end

-- Collects a probe's answer. A hit on something the camera passes through starts the ray again
-- from that spot, ignoring it. True when the ray has a new answer.
local function ray_axis(ray): (number, number, number)
	local dx, dy, dz = ray.ex - ray.ox, ray.ey - ray.oy, ray.ez - ray.oz
	local len = math.sqrt(dx * dx + dy * dy + dz * dz)
	if len < 1e-4 then
		return 0.0, 1.0, 0.0
	end
	return dx / len, dy / len, dz / len
end

-- A map hit that is narrow on both horizontal axes is a trunk. A wall stays wide on one axis.
local function launch_thin(ray, hx: number, hy: number, hz: number, stage: number): boolean
	local ux, uy, uz = ray_axis(ray)
	-- Step into the surface so a thin wall still fills the cross probe. A hit on
	-- the face can sit just outside, and a sideways probe there misses the wall.
	local nx, ny, nz = ray.hit_nx, ray.hit_ny, ray.hit_nz
	local nlen = math.sqrt(nx * nx + ny * ny + nz * nz)
	local ix, iy, iz
	if nlen > 0.2 then
		ix, iy, iz = hx - nx / nlen * 0.08, hy - ny / nlen * 0.08, hz - nz / nlen * 0.08
	else
		ix, iy, iz = hx + ux * 0.05, hy + uy * 0.05, hz + uz * 0.05
	end
	local pole = stage >= 3
	local axis_y = stage == 2 or stage == 4
	local span = if pole then POLE_SIDE else TREE_SIDE
	local rx, ry = if axis_y then 0.0 else 1.0, if axis_y then 1.0 else 0.0
	local ok, handle = call(
		"SHAPETEST::START_SHAPE_TEST_LOS_PROBE",
		"v3,v3,i32,h,i32->i32",
		ix + rx * span,
		iy + ry * span,
		iz,
		ix - rx * span,
		iy - ry * span,
		iz,
		s.mask,
		own or NO_ENTITY,
		PROBE_OPTIONS
	)
	if ok and type(handle) == "number" then
		ray.thin_handle = handle
		ray.thin_t = clock
		ray.thin_stage = stage
		ray.thin_ox, ray.thin_oy, ray.thin_oz = ix + rx * span, iy + ry * span, iz
		ray.hit_x, ray.hit_y, ray.hit_z = hx, hy, hz
		s.probes += 1
		return true
	end
	ray.thin_handle = nil
	ray.thin_stage = 0
	return false
end

local function axis_narrow(ray, tx: number, ty: number, tz: number): boolean
	local dist = math.sqrt((tx - ray.thin_ox) ^ 2 + (ty - ray.thin_oy) ^ 2 + (tz - ray.thin_oz) ^ 2)
	-- The cross probe starts TREE_SIDE off the hit. A wall fills that gap at once.
	-- A trunk is met near the middle, with air on both sides.
	local span = if ray.thin_stage >= 3 then POLE_SIDE else TREE_SIDE
	return dist > 0.42 and dist < span + 0.85
end

local function launch_hang(ray, hx: number, hy: number, hz: number): boolean
	-- Step into the surface first. A probe that starts on a wall face and runs
	-- straight down can miss the wall and look like open air under a sign.
	local nx, ny, nz = ray.hit_nx, ray.hit_ny, ray.hit_nz
	local nlen = math.sqrt(nx * nx + ny * ny + nz * nz)
	local ix, iy, iz = hx, hy, hz - 0.10
	if nlen > 0.2 then
		ix, iy, iz = hx - nx / nlen * 0.12, hy - ny / nlen * 0.12, hz - nz / nlen * 0.12 - 0.08
	end
	local ok, handle = call(
		"SHAPETEST::START_SHAPE_TEST_LOS_PROBE",
		"v3,v3,i32,h,i32->i32",
		ix,
		iy,
		iz,
		ix,
		iy,
		iz - HANG_DROP,
		s.mask,
		own or NO_ENTITY,
		PROBE_OPTIONS
	)
	if ok and type(handle) == "number" then
		ray.hang_handle = handle
		ray.hang_t = clock
		ray.hit_x, ray.hit_y, ray.hit_z = hx, hy, hz
		s.probes += 1
		return true
	end
	ray.hang_handle = nil
	return false
end

local function deck_blocked(): boolean
	return s.ceil_deck or s.ahead_deck or s.bridge_lock
end

-- Start the ray again `step` metres past a hit. A start at or past the ray's end would probe
-- backwards, so that ray is simply clear.
local function relaunch(ray, hx: number, hy: number, hz: number, step: number, ignore: string): string
	local ux, uy, uz = ray_axis(ray)
	local sx, sy, sz = hx + ux * step, hy + uy * step, hz + uz * step
	local along = (sx - ray.ox) * ux + (sy - ray.oy) * uy + (sz - ray.oz) * uz
	if along >= ray.len - 0.05 then
		return "past"
	end
	if ray.restarts >= MAX_RESTARTS then
		return "failed"
	end
	if launch(ray, sx, sy, sz, ignore) then
		ray.restarts += 1
		return "launched"
	end
	return "failed"
end

local function pass_hit(ray, hx: number, hy: number, hz: number, ignore: string): boolean
	return relaunch(ray, hx, hy, hz, 1.6, ignore) == "launched"
end

-- Carry on past something the camera passes through. The probe can ignore a named entity
-- from the hit itself. An unnamed hit cannot be ignored, so step past it, and past the whole
-- body when it is the player car or its rider, so restarts do not burn on one face.
local function pass_through(ray, hx: number, hy: number, hz: number, kind: string, ent: string): string
	if kind == "own" or ((kind == "ped" or not vise.native.handle_valid(ent)) and hit_on_own_body(hx, hy, hz)) then
		local ux, uy, uz = ray_axis(ray)
		return relaunch(ray, hx, hy, hz, own_exit(hx, hy, hz, ux, uy, uz), if vise.native.handle_valid(ent) then ent else own or NO_ENTITY)
	end
	if not vise.native.handle_valid(ent) then
		return relaunch(ray, hx, hy, hz, 1.6, own or NO_ENTITY)
	end
	return relaunch(ray, hx, hy, hz, 0.0, ent)
end

-- A probe straight down through an unnamed hit beside the car. A car-height roof over it is
-- a passing car. A tall top, no top, or a low barrier stays solid.
local function launch_top(ray, hx: number, hy: number, hz: number): boolean
	-- A garage slab is often in the traffic-height band. A probe from
	-- above it would hit the next floor and mark every wall as a vehicle.
	local start_z = own_pos.z + TOP_FROM
	if s.ceil.dist ~= nil and clock - s.ceil.at <= ANSWER_STALE then
		start_z = math.min(start_z, s.ceil.hit_z - 0.10)
	end
	if s.lens_limit then
		start_z = math.min(start_z, s.lens_limit + CEILING_GAP - 0.10)
	end
	if start_z <= hz + 0.10 then
		return false
	end
	ray.top_start = start_z
	local nx, ny = ray.hit_nx, ray.hit_ny
	local nlen = math.sqrt(nx * nx + ny * ny)
	local ix, iy = hx, hy
	if nlen > 0.2 then
		ix, iy = hx - nx / nlen * TOP_STEP, hy - ny / nlen * TOP_STEP
	else
		local ux, uy = ray_axis(ray)
		local h = math.sqrt(ux * ux + uy * uy)
		if h > 1e-3 then
			ix, iy = hx + ux / h * TOP_STEP, hy + uy / h * TOP_STEP
		end
	end
	local ok, handle = call(
		"SHAPETEST::START_SHAPE_TEST_LOS_PROBE",
		"v3,v3,i32,h,i32->i32",
		ix,
		iy,
		start_z,
		ix,
		iy,
		hz - 0.1,
		s.mask,
		own or NO_ENTITY,
		PROBE_OPTIONS
	)
	if ok and type(handle) == "number" then
		ray.top_handle = handle
		ray.top_t = clock
		s.probes += 1
		return true
	end
	ray.top_handle = nil
	return false
end

local function poll_thin(ray): boolean?
	if ray.thin_handle == nil then
		return nil
	end
	-- Keep the wall answer alive while the cross probes decide. A stale clear
	-- would ease the camera back out and then snap when the wall returns.
	if ray.pending_dist ~= nil then
		ray.dist = ray.pending_dist
		ray.kind = ray.pending_kind
		ray.at = clock
	end
	buffer.fill(ent_buf, 0, 0)
	local ok, status = call("SHAPETEST::GET_SHAPE_TEST_RESULT", "i32,buf,buf,buf,buf,b->u32", ray.thin_handle, hit_buf, end_buf, normal_buf, ent_buf, false)
	if ok and status == 2 then
		ray.thin_handle = nil
		-- A trunk is met near the middle of the cross probe. Open air means the probe
		-- missed, so that hit stays a wall.
		local narrow = false
		if buffer.readi32(hit_buf, 0) ~= 0 then
			local tx, ty, tz = buffer.readf32(end_buf, 0), buffer.readf32(end_buf, 4), buffer.readf32(end_buf, 8)
			if tx - tx == 0 and ty - ty == 0 and tz - tz == 0 then
				narrow = axis_narrow(ray, tx, ty, tz)
			end
		end
		local stage = ray.thin_stage
		if narrow and (stage == 1 or stage == 3) then
			if launch_thin(ray, ray.hit_x, ray.hit_y, ray.hit_z, stage + 1) then
				return false
			end
			narrow = false
		end
		if narrow and (stage == 2 or stage == 4) then
			ray.thin_stage = 0
			ray.tree_x, ray.tree_y, ray.tree_z = ray.hit_x, ray.hit_y, ray.hit_z
			ray.tree_until = clock + 1.0
			if ray.count_trees then
				settle(ray, ray.pending_dist, "tree")
				return true
			end
			settle(ray, nil, if stage == 4 then "prop" else "tree")
			if pass_hit(ray, ray.hit_x, ray.hit_y, ray.hit_z, NO_ENTITY) then
				return false
			end
			return true
		end
		-- Tree span was wide. A lamp or sign post can still be thin on a shorter probe.
		if stage == 2 and not ray.cover and launch_thin(ray, ray.hit_x, ray.hit_y, ray.hit_z, 3) then
			return false
		end
		ray.thin_stage = 0
		-- Only an underside can be a hanging sign or lamp arm. A wall face stays solid.
		if not ray.cover and not deck_blocked() and ray.hit_z > own_pos.z + 1.85 and math.abs(ray.hit_nz) > 0.40 and launch_hang(ray, ray.hit_x, ray.hit_y, ray.hit_z) then
			return false
		end
		settle_wall(ray)
		return true
	elseif not ok or status == 0 or clock - ray.thin_t > PROBE_STALE then
		ray.thin_handle = nil
		ray.thin_stage = 0
		settle_wall(ray)
		return true
	end
	return false
end

local function poll_hang(ray): boolean?
	if ray.hang_handle == nil then
		return nil
	end
	if ray.pending_dist ~= nil then
		ray.dist = ray.pending_dist
		ray.kind = ray.pending_kind
		ray.at = clock
	end
	buffer.fill(ent_buf, 0, 0)
	local ok, status = call("SHAPETEST::GET_SHAPE_TEST_RESULT", "i32,buf,buf,buf,buf,b->u32", ray.hang_handle, hit_buf, end_buf, normal_buf, ent_buf, false)
	if ok and status == 2 then
		ray.hang_handle = nil
		local hanging = buffer.readi32(hit_buf, 0) == 0
		if hanging and not deck_blocked() then
			settle(ray, nil, "prop")
			if pass_hit(ray, ray.hit_x, ray.hit_y, ray.hit_z, NO_ENTITY) then
				return false
			end
			return true
		end
		settle_wall(ray)
		return true
	elseif not ok or status == 0 or clock - ray.hang_t > PROBE_STALE then
		ray.hang_handle = nil
		settle_wall(ray)
		return true
	end
	return false
end

-- The pending hit is solid unless the pole, tree and sign checks say otherwise. Hold it as a
-- wall while they run, so a closing wall still reaches the camera.
local function hold_solid(ray): boolean
	launch_thin(ray, ray.hit_x, ray.hit_y, ray.hit_z, 1)
	settle(ray, ray.pending_dist, ray.pending_kind)
	return true
end

local function poll_top(ray): boolean?
	if ray.top_handle == nil then
		return nil
	end
	buffer.fill(ent_buf, 0, 0)
	buffer.fill(normal_buf, 0, 0)
	local ok, status = call("SHAPETEST::GET_SHAPE_TEST_RESULT", "i32,buf,buf,buf,buf,b->u32", ray.top_handle, hit_buf, end_buf, normal_buf, ent_buf, false)
	if ok and status == 2 then
		ray.top_handle = nil
		if buffer.readi32(hit_buf, 0) ~= 0 then
			ray.retry_empty = false
			local tz = buffer.readf32(end_buf, 8)
			local nz = buffer.readf32(normal_buf, 8)
			local roof = tz - own_pos.z
			-- A continuation can clip the back edge of the roof it just
			-- identified. At the seam the reported normal is the side panel's.
			local edge = ray.cinema and ray.restarts > 0 and ray.kind == "traffic" and tz > ray.hit_z + 0.1
			if tz < ray.top_start - 0.02 and (nz > 0.6 or edge) and roof >= TRAFFIC_TOP_MIN and roof <= TRAFFIC_TOP_MAX then
				settle(ray, nil, "traffic")
				if pass_hit(ray, ray.hit_x, ray.hit_y, ray.hit_z, own or NO_ENTITY) then
					return false
				end
				return true
			end
		elseif ray.cinema then
			-- A moving car can leave the roof probe before it answers.
			-- Recheck from the live pivot. A thin wall hits the same plane,
			-- even if we travel along it between the two tests.
			local same = ray.retry_empty and math.abs((ray.hit_x - ray.retry_x) * ray.hit_nx
				+ (ray.hit_y - ray.retry_y) * ray.hit_ny) < 0.10
			if not same then
				ray.retry_empty = true
				ray.retry_x, ray.retry_y = ray.hit_x, ray.hit_y
				return false
			end
		end
		ray.retry_empty = false
		return hold_solid(ray)
	elseif not ok or status == 0 or clock - ray.top_t > PROBE_STALE then
		ray.top_handle = nil
		return hold_solid(ray)
	end
	return false
end

local function poll(ray): boolean
	local thin_done = poll_thin(ray)
	if thin_done ~= nil then
		return thin_done
	end
	local hang_done = poll_hang(ray)
	if hang_done ~= nil then
		return hang_done
	end
	local top_done = poll_top(ray)
	if top_done ~= nil then
		return top_done
	end
	if ray.handle == nil then
		return false
	end
	buffer.fill(ent_buf, 0, 0)
	buffer.fill(normal_buf, 0, 0)
	local ok, status = call("SHAPETEST::GET_SHAPE_TEST_RESULT", "i32,buf,buf,buf,buf,b->u32", ray.handle, hit_buf, end_buf, normal_buf, ent_buf, false)
	if ok and status == 2 then
		ray.handle = nil
		if buffer.readi32(hit_buf, 0) == 0 then
			ray.retry_empty = false
			settle(ray, nil, "clear")
			return true
		end
		local hx, hy, hz = buffer.readf32(end_buf, 0), buffer.readf32(end_buf, 4), buffer.readf32(end_buf, 8)
		-- An optional cut needs a clean picture. Traffic and poles that a chase
		-- boom would pass through count here. The driver in view is a success.
		if ray.movie then
			local ent = buffer.readstring(ent_buf, 0, 16)
			if ent == ray.driver or ent == ray.vehicle then
				settle(ray, nil, "clear")
			else
				local dist = math.sqrt((hx - ray.ox)^2 + (hy - ray.oy)^2 + (hz - ray.oz)^2)
				settle(ray, if dist - dist == 0 then dist else 0, "blocked")
			end
			return true
		end
		if not (hx - hx == 0 and hy - hy == 0 and hz - hz == 0) then
			settle(ray, nil, "clear")
			return true
		end
		ray.hit_nx = buffer.readf32(normal_buf, 0)
		ray.hit_ny = buffer.readf32(normal_buf, 4)
		ray.hit_nz = buffer.readf32(normal_buf, 8)
		local ent = buffer.readstring(ent_buf, 0, 16)
		local kind = classify(ent, hx, hy, hz)
		-- A flat top near a driving shot may be a low wall, so it takes the full checks. The
		-- drones and the chopper look down on treetops and decks, and those stay open to them.
		local low_top = s.chase and ray.hit_nz > 0.45 and hz < own_pos.z + LOW_TOP
		-- Boom rays pass through a sign or lamp underside once the deck test has
		-- proved it is not a bridge. Walls stay solid. Ceiling rays still see the hit.
		local furniture = s.furniture_pass and not ray.cover and not ray.count_trees and (kind == "map" or kind == "object") and hz > own_pos.z + 1.85 and not deck_blocked() and math.abs(ray.hit_nz) > 0.45 and not low_top
		local passes = kind == "ped" or kind == "traffic" or kind == "prop" or furniture or (kind == "tree" and not ray.count_trees) or (kind == "own" and not ray.stop_at_own)
		if not passes then
			local dist = math.sqrt((hx - ray.ox) ^ 2 + (hy - ray.oy) ^ 2 + (hz - ray.oz) ^ 2)
			if not ray.keep_solid and (kind == "map" or kind == "object") and not hit_on_own_body(hx, hy, hz) then
				local known_tree = clock < ray.tree_until
					and (hx - ray.tree_x) ^ 2 + (hy - ray.tree_y) ^ 2 + (hz - ray.tree_z) ^ 2 < 2.6 * 2.6
				if known_tree then
					-- Clear the trunk this tick so the boom can ease back out. The continued
					-- ray still looks for a wall behind the tree.
					ray.tree_x, ray.tree_y, ray.tree_z = hx, hy, hz
					ray.tree_until = clock + 1.0
					if ray.count_trees then
						settle(ray, dist, "tree")
						return true
					end
					settle(ray, nil, "tree")
					if pass_hit(ray, hx, hy, hz, NO_ENTITY) then
						return false
					end
					return true
				end
				ray.hit_x, ray.hit_y, ray.hit_z = hx, hy, hz
				ray.pending_kind = kind
				ray.pending_dist = dist
				-- Only an upright face counts. Ceilings and decks keep the sign and bridge checks.
				local known_wall = clock < ray.wall_until
					and not ray.cover
					and math.abs(ray.hit_nz) < 0.45
					and (hx - ray.wall_x) ^ 2 + (hy - ray.wall_y) ^ 2 + (hz - ray.wall_z) ^ 2 < WALL_SAME * WALL_SAME
				if known_wall then
					settle_wall(ray)
					return true
				end
				-- A passing car whose handle did not come back must not pull the camera in
				-- for the frames the roof probe takes. Keep the last answer until it lands.
				if not vise.native.handle_valid(ent) and ray.hit_nz > -0.45 and maybe_traffic(ray, hx, hy, hz) and launch_top(ray, hx, hy, hz) then
					return false
				end
				return hold_solid(ray)
			end
			settle(ray, dist, kind)
			return true
		end
		local carried = pass_through(ray, hx, hy, hz, kind, ent)
		if carried == "launched" then
			return false
		end
		if carried == "past" then
			settle(ray, nil, kind)
			return true
		end
		-- The ray ran out of restarts in traffic or props. Keep the last wall hit so the
		-- camera does not jump through the map and the car does not pop.
		if ray.dist ~= nil and (ray.kind == "map" or ray.kind == "object") then
			ray.at = clock
			return true
		end
		settle(ray, nil, kind)
		return true
	elseif not ok or status == 0 or clock - ray.t > PROBE_STALE then
		ray.handle = nil -- invalid or stale: the next aim asks again
	end
	return false
end

-- The share of the asked-for span that is clear, with the margin kept in front of a hit.
local function clear_frac(ray, margin: number?): number
	if ray.span < 0.01 or ray.dist == nil then
		return 1
	end
	-- A late answer must not snap the camera back out. Keep holding the last wall.
	if clock - ray.at > ANSWER_STALE and ray.kind ~= "map" and ray.kind ~= "object" then
		return 1
	end
	return math.clamp((ray.dist - (margin or MARGIN)) / ray.span, 0, 1)
end

-- A softer boom share that starts the pull before the wall reaches the camera.
-- It never asks for more than `lead` metres past the hard wall limit.
local function warn_frac(ray, lead: number): number
	local hard = clear_frac(ray)
	if lead <= 0.05 or ray.span < 0.01 then
		return hard
	end
	local soft = clear_frac(ray, MARGIN + lead)
	local floor = math.max(0, hard - lead / ray.span)
	return math.min(hard, math.max(soft, floor))
end

-- The car is hidden from the ray's origin by something solid.
local function blocked(ray): boolean
	return ray.dist ~= nil and (ray.kind == "map" or ray.kind == "object") and ray.dist < ray.len - VIS_GAP and clock - ray.at <= ANSWER_STALE
end

local function drop_rays()
	s.lens_limit, s.lens_hold = nil, -math.huge
	for _, ray in { s.lens_up, s.lens_lead } do
		ray.handle, ray.dist, ray.at = nil, nil, -math.huge
	end
	for _, ray in s.boom do
		ray.handle, ray.dist, ray.thin_handle, ray.thin_stage, ray.hang_handle, ray.top_handle = nil, nil, nil, 0, nil, nil
	end
	for _, ray in { s.ceil, s.rise, s.vis, s.vis_low, s.side_l, s.side_r, s.flight, s.flight_move, s.ahead, s.ahead_n, s.ceil_l, s.ceil_r, s.ceil_f, s.ceil_b, s.ahead_l, s.ahead_r, s.ahead_f, s.ahead_b, s.ahead_nl, s.ahead_nr, s.ahead_nf, s.ahead_nb, s.canopy, s.canopy_l, s.canopy_r } do
		ray.handle, ray.dist, ray.thin_handle, ray.thin_stage, ray.hang_handle, ray.top_handle = nil, nil, nil, 0, nil, nil
	end
	for _, ray in s.sight do
		ray.handle, ray.dist, ray.thin_handle, ray.thin_stage, ray.hang_handle, ray.top_handle = nil, nil, nil, 0, nil, nil
		ray.sure = nil
	end
	s.sight_len, s.sight_v, s.sight_out_at, s.sight_from = nil, 0, -math.huge, -math.huge
	s.sight_hx, s.sight_hy, s.sight_cut = nil, nil, nil
	s.boom_from = -math.huge
	s.boom_hx, s.boom_hy, s.cut = nil, nil, nil
	s.flight_hx, s.flight_hy, s.flight_cut = nil, nil, nil
	s.cut_guess, s.flight_guess = false, false
end

-- Forget a ray's answer and anything it was still waiting on. A probe in flight for the
-- old side of the car must not land on the new shot.
local function forget(ray)
	ray.handle, ray.thin_handle, ray.thin_stage, ray.hang_handle, ray.top_handle = nil, nil, 0, nil, nil
	ray.retry_empty = false
	ray.dist, ray.kind, ray.at = nil, "clear", -math.huge
	ray.pending_dist = nil
	ray.wall_until = -math.huge
end

-- A cut swaps the live state with the side it left. Going back to that side while the car
-- has stayed put restores it until its probes answer. A side never seen, or one the car has
-- since driven away from, starts open, and its first answers pull it in.
local function cut_to(memory, bx: number, by: number, from_x: number, from_y: number, live)
	local back = memory ~= nil
		and clock - memory.at <= CUT_MEMORY
		and bx * memory.hx + by * memory.hy > 0.7
		and (own_frame.x - memory.cx) ^ 2 + (own_frame.y - memory.cy) ^ 2 <= CUT_STAY * CUT_STAY
		and own_frame.fx * memory.cfx + own_frame.fy * memory.cfy > 0.97
	local left = table.clone(live)
	left.hx, left.hy, left.at = from_x, from_y, clock
	left.cx, left.cy, left.cfx, left.cfy = own_frame.x, own_frame.y, own_frame.fx, own_frame.fy
	return left, back
end

local function cut_boom(bx: number, by: number)
	forget(s.lens_up)
	forget(s.lens_lead)
	for _, ray in s.boom do
		forget(ray)
	end
	for _, ray in { s.rise, s.vis, s.vis_low, s.side_l, s.side_r } do
		forget(ray)
	end
	local live = { frac = s.frac, rise_h = s.rise_h, rise_frac = s.rise_frac, lift = s.lift }
	local memory = s.cut
	local left, back = cut_to(memory, bx, by, s.boom_hx :: number, s.boom_hy :: number, live)
	if back then
		s.frac, s.rise_h, s.rise_frac, s.lift = memory.frac, memory.rise_h, memory.rise_frac, memory.lift
		s.out_at, s.rise_out_at = clock + OUT_HOLD, clock + OUT_HOLD
	else
		s.frac, s.rise_h, s.rise_frac, s.lift = 1, 0, 1, 0
		s.out_at, s.rise_out_at = -math.huge, -math.huge
	end
	s.cut = left
	s.cut_at = clock
	s.boom_from = clock
	s.pull_v, s.rise_v = 0.0, 0.0
	s.cut_guess = back
	s.hidden, s.low_clear, s.low_since = false, false, nil
	s.hit_kind, s.hit_dist = "none", 0
end

local function cut_flight(bx: number, by: number)
	for _, ray in { s.flight, s.flight_move, s.vis, s.vis_low } do
		forget(ray)
	end
	local live = { frac = s.flight_frac, lift = s.lift }
	local memory = s.flight_cut
	local left, back = cut_to(memory, bx, by, s.flight_hx :: number, s.flight_hy :: number, live)
	if back then
		s.flight_frac, s.lift = memory.frac, memory.lift
	else
		s.flight_frac, s.lift = 1, 0
	end
	s.flight_cut = left
	s.cut_at = clock
	s.flight_guess = back
	-- The move probe traces from the last lens to the new one. Across a cut that line runs
	-- through the car.
	s.flight_x, s.flight_y, s.flight_z = nil, nil, nil
	s.hidden, s.low_clear, s.low_since = false, false, nil
	s.hit_kind, s.hit_dist = "none", 0
end

-- True when the shot jumped to another side of the car since the last tick.
local function heading_cut(last_x: number?, last_y: number?, dx: number, dy: number): (boolean, number?, number?)
	local h = math.sqrt(dx * dx + dy * dy)
	if h < 0.5 then
		return false, last_x, last_y
	end
	local bx, by = dx / h, dy / h
	return last_x ~= nil and bx * (last_x :: number) + by * (last_y :: number) < CUT_DOT, bx, by
end

function Collision.reset(keep_body: boolean?)
	drop_rays()
	s.frac, s.out_at = 1, -math.huge
	s.pull_v, s.rise_v = 0.0, 0.0
	s.rise_h, s.rise_frac, s.rise_out_at = 0, 1, -math.huge
	s.ceil_up, s.ceil_target, s.ceil_out_at = 40, 40, -math.huge
	s.ahead_up, s.ahead_target = 40, 40
	s.ahead_near_up, s.ahead_near_hit_at = 40, -math.huge
	s.bridge_height, s.drone_over = nil, false
	s.bridge_lag = 0.0
	s.ceil_hit_at, s.ahead_hit_at = -math.huge, -math.huge
	s.ceil_deck, s.ahead_deck, s.ahead_near_deck = false, false, false
	s.near_on = false
	s.bridge_lock, s.bridge_clear, s.bridge_clear_t = false, 0.0, 0.0
	s.bridge_under, s.bridge_seen = false, 0.0
	s.keep_under_h = nil
	s.tunnel_k, s.tunnel_since = 0.0, nil
	s.canopy_k = 0.0
	s.canopy_side = 1.0
	s.canopy_since = nil
	s.canopy_clear_since = nil
	s.lift, s.hidden, s.low_clear, s.low_since = 0, false, false, nil
	s.ground = false
	s.ground_lift = 0.0
	s.hit_kind, s.hit_dist = "none", 0
	s.flight_frac = 1.0
	s.flight_x, s.flight_y, s.flight_z = nil, nil, nil
	own = nil
	if not keep_body then
		body_gap = BODY_GAP
		min_boom = MIN_BOOM
		lean_box = false
		body.veh = nil
	end
	table.clear(kinds)
	kind_count = 0
end

-- The point on the car a shot is framed around (the middle of its body).
function Collision.focus_height(top: number): number
	return top * FOCUS_UP
end

function Collision.focus(): (number, number, number)
	return s.fx, s.fy, s.fz
end

local function road_axes(ctx): (number, number, number, number)
	local hx = if type(ctx.fx) == "number" then ctx.fx else 0.0
	local hy = if type(ctx.fy) == "number" then ctx.fy else 1.0
	local hlen = math.sqrt(hx * hx + hy * hy)
	if hlen < 1e-4 then
		hx, hy = 0.0, 1.0
	else
		hx, hy = hx / hlen, hy / hlen
	end
	return hx, hy, hy, -hx
end

local function span_hit(ray, hz: number): boolean
	return ray.dist ~= nil and math.abs((ray.oz + ray.dist) - hz) <= DECK_SLACK and clock - ray.at <= ANSWER_STALE
end

-- A bridge, tunnel or overpass fills both sides of the lane and continues along the road.
-- A sign, lamp arm or traffic light is a local hit and does not count as cover.
local function drive_speed(ctx): number
	if ctx.veh == nil then
		return 0.0
	end
	local ok_speed, got = call("ENTITY::GET_ENTITY_SPEED", "h->f32", ctx.veh)
	if ok_speed and type(got) == "number" then
		return math.abs(got)
	end
	return 0.0
end

local function look_range(speed: number): number
	return math.clamp(speed * BRIDGE_LOOK_SEC + BRIDGE_LOOK_LEAD, BRIDGE_AHEAD_MIN, BRIDGE_AHEAD_MAX)
end

local function gap_range(speed: number): number
	return math.clamp(BRIDGE_GAP_BASE + speed * BRIDGE_GAP_PER, BRIDGE_GAP_MIN, BRIDGE_GAP_MAX)
end

local function deck_depth(speed: number): number
	return math.clamp(DECK_DEPTH_MIN + speed * DECK_DEPTH_PER, DECK_DEPTH_MIN, DECK_DEPTH_MAX)
end

local function refresh_deck(hit_ray, left, right, fwd, back, hx: number, hy: number, rx: number, ry: number, ignore: string): boolean
	if hit_ray.dist == nil then
		return false
	end
	poll(left)
	poll(right)
	poll(fwd)
	poll(back)
	local hz = hit_ray.hit_z
	local hx0, hy0 = hit_ray.hit_x, hit_ray.hit_y
	local probe_z = hz - 0.35
	local depth = s.deck_span or DECK_DEPTH_MIN
	aim(left, hx0 - rx * DECK_SIDE, hy0 - ry * DECK_SIDE, probe_z, hx0 - rx * DECK_SIDE, hy0 - ry * DECK_SIDE, hz + 0.85, 0, ignore)
	aim(right, hx0 + rx * DECK_SIDE, hy0 + ry * DECK_SIDE, probe_z, hx0 + rx * DECK_SIDE, hy0 + ry * DECK_SIDE, hz + 0.85, 0, ignore)
	aim(fwd, hx0 + hx * depth, hy0 + hy * depth, probe_z, hx0 + hx * depth, hy0 + hy * depth, hz + 0.85, 0, ignore)
	aim(back, hx0 - hx * depth, hy0 - hy * depth, probe_z, hx0 - hx * depth, hy0 - hy * depth, hz + 0.85, 0, ignore)
	local wide = span_hit(left, hz) and span_hit(right, hz)
	local deep = span_hit(fwd, hz) or span_hit(back, hz)
	-- Wait for the side probes. A sign must not duck the drone on the first tick.
	if left.at < 0 or right.at < 0 then
		return false
	end
	return wide and deep
end

local function update_decks(ctx, ignore: string)
	local hx, hy, rx, ry = road_axes(ctx)
	s.ceil_deck = refresh_deck(s.ceil, s.ceil_l, s.ceil_r, s.ceil_f, s.ceil_b, hx, hy, rx, ry, ignore)
	local far_deck = refresh_deck(s.ahead, s.ahead_l, s.ahead_r, s.ahead_f, s.ahead_b, hx, hy, rx, ry, ignore)
	local near_deck = false
	if s.near_on then
		near_deck = refresh_deck(s.ahead_n, s.ahead_nl, s.ahead_nr, s.ahead_nf, s.ahead_nb, hx, hy, rx, ry, ignore)
	end
	s.ahead_near_deck = near_deck
	s.ahead_deck = far_deck or near_deck
	-- Duck to the lower of the two look-ahead hits. A far hit alone can be a taller span.
	local clear = OPEN_SKY
	if far_deck then
		clear = math.min(clear, s.ahead_up)
	end
	if near_deck then
		clear = math.min(clear, s.ahead_near_up)
	end
	if far_deck or near_deck then
		s.ahead_up = clear
	end
end

local function deck_pending(): boolean
	local ahead_hit = s.ahead.dist ~= nil or (s.near_on and s.ahead_n.dist ~= nil)
	local sides_out = s.ceil_l.at < 0 or s.ceil_r.at < 0 or s.ahead_l.at < 0 or s.ahead_r.at < 0
	if s.near_on and s.ahead_n.dist ~= nil and (s.ahead_nl.at < 0 or s.ahead_nr.at < 0) then
		sides_out = true
	end
	return (s.ceil.dist ~= nil or ahead_hit) and sides_out
end

-- Far probe looks farther as speed rises. A near probe keeps a short deck in view
-- after the far probe has already passed it, until the car reaches the span.
local function scan_ahead(ctx, ax: number, ay: number, az: number, roof: number, reach: number, hx: number, hy: number, ignore: string)
	local speed = drive_speed(ctx)
	s.drive_speed = speed
	s.look_ahead = look_range(speed)
	s.bridge_gap = gap_range(speed)
	s.deck_span = deck_depth(speed)
	if poll(s.ahead) then
		s.ahead_target = if s.ahead.dist ~= nil then s.ahead.oz + s.ahead.dist - az else s.ahead.ez - az
		s.ahead_up = s.ahead_target
		if s.ahead.dist ~= nil then
			s.ahead_hit_at = clock
		end
	end
	if clock - s.ahead.at > ANSWER_STALE then
		s.ahead_target = OPEN_SKY
		s.ahead_up = OPEN_SKY
	end
	local far = s.look_ahead
	aim(s.ahead, ax + hx * far, ay + hy * far, roof, ax + hx * far, ay + hy * far, math.max(reach, roof + 0.5), 0, ignore)
	s.near_on = far > BRIDGE_NEAR + 2.0
	if s.near_on then
		if poll(s.ahead_n) then
			s.ahead_near_up = if s.ahead_n.dist ~= nil then s.ahead_n.oz + s.ahead_n.dist - az else s.ahead_n.ez - az
			if s.ahead_n.dist ~= nil then
				s.ahead_near_hit_at = clock
			end
		end
		if clock - s.ahead_n.at > ANSWER_STALE then
			s.ahead_near_up = OPEN_SKY
		end
		aim(s.ahead_n, ax + hx * BRIDGE_NEAR, ay + hy * BRIDGE_NEAR, roof, ax + hx * BRIDGE_NEAR, ay + hy * BRIDGE_NEAR, math.max(reach, roof + 0.5), 0, ignore)
	else
		s.ahead_n.dist = nil
		s.ahead_near_deck = false
		s.ahead_near_up = OPEN_SKY
	end
	update_decks(ctx, ignore)
	-- While the side probes are still out, duck to whichever look-ahead hit is lower.
	if not s.ahead_deck then
		local hit_up = OPEN_SKY
		if s.ahead.dist ~= nil then
			hit_up = math.min(hit_up, s.ahead_target)
		end
		if s.near_on and s.ahead_n.dist ~= nil then
			hit_up = math.min(hit_up, s.ahead_near_up)
		end
		if hit_up < OPEN_SKY then
			s.ahead_up = hit_up
		end
	end
end

local function ahead_live(): boolean
	if s.ahead.dist ~= nil or clock - (s.ahead_hit_at or -math.huge) <= 0.45 then
		return true
	end
	return s.near_on and (s.ahead_n.dist ~= nil or clock - (s.ahead_near_hit_at or -math.huge) <= 0.45)
end

local function ground_at(x: number, y: number, z: number): number?
	buffer.fill(ground_z, 0, 0)
	local ok, found = call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD", "v3,buf,buf->b", x, y, z, ground_z, ground_n)
	if ok and found == true then
		local g = buffer.readf32(ground_z, 0)
		if g - g == 0 and g ~= 0 then
			return g
		end
	end
	return nil
end

-- A raised road the car is about to drive onto is a climb, not an underpass.
-- The query stays under a high overpass deck, so a real span still counts as cover.
local function climbing_onto(ax: number, ay: number, az: number, hx: number, hy: number): boolean
	local query = az + 3.6
	local far = math.min(s.look_ahead or 16.0, 18.0)
	for _, dist in { 6.0, 12.0, far } do
		local g = ground_at(ax + hx * dist, ay + hy * dist, query)
		if g ~= nil and g > az + 0.42 then
			return true
		end
	end
	return false
end

local function cover_clear(live_ceil: boolean, live_ahead: boolean, top: number?): number
	local clear = OPEN_SKY
	-- Prefer going under while the span probes are still out. A sign then recovers.
	-- A bridge never gets a free climb over the deck.
	-- A climb can put the road ahead above the roof probe. That is not a deck.
	local floor = (if type(top) == "number" then top else 1.4) + 0.22
	if live_ceil and (s.ceil_deck or deck_pending()) and s.ceil_up > floor then
		clear = math.min(clear, s.ceil_up)
	end
	if live_ahead and (s.ahead_deck or deck_pending()) and s.ahead_up > floor then
		clear = math.min(clear, s.ahead_up)
	end
	return clear
end

-- Stay under the deck, and over the roof when the gap is tall enough for the near plane.
local function under_deck(az: number, top: number, ceil_up: number): number
	local roof = az + top + 0.20
	local under = az + ceil_up - CEILING_GAP
	if under < roof and ceil_up > top + 0.22 then
		under = math.min(az + ceil_up - 0.16, roof)
	end
	return under
end

-- One tick of a pull toward the car: eased, and never more than PULL_SPEED.
local function pull_in(frac: number, target: number, len: number, dt: number): number
	local step = (frac - target) * (1 - math.exp(-PULL_RATE * dt))
	return frac - math.min(step, PULL_SPEED * dt / math.max(len, 0.5))
end

-- Holds a pull to the speed it has had time to build up. Without this, a wall that swings
-- into the boom moves the lens at full speed on its first frame, and that reads as a jump.
-- A pull whose wall turns out to be a pole rolls to a stop the same way.
local function build_pull(was: number, now: number, len: number, speed: number, cap: number, dt: number): (number, number)
	local span = math.max(len, 0.5)
	local v = math.clamp((was - now) * span / dt, -math.huge, math.max(cap, speed - PULL_ACCEL * dt))
	v = math.min(v, speed + PULL_ACCEL * dt)
	local coast = speed - PULL_ACCEL * dt
	if coast > v and coast > 0 and was * span > min_boom + coast * dt then
		v = coast
	end
	if v <= 0 then
		return now, 0
	end
	return was - v * dt / span, v
end

-- The pole, tree and sign checks have finished with this ray's hit, or it is on a known wall.
local function proven(ray): boolean
	return clock < ray.wall_until or (ray.thin_handle == nil and ray.hang_handle == nil and ray.top_handle == nil)
end

local function helmet_height(top: number): number
	return math.max(top, RIDER_HEAD) + HELMET_LIFT
end

-- Probe upward from below the lens, even when the requested camera position
-- is already on the next floor. Only the underside of solid geometry counts.
local function ceiling_at(ray, x: number, y: number, base: number, reach: number, ignore: string): number?
	local limit = nil
	if poll(ray) and ray.dist ~= nil and ray.hit_nz < -0.45 and (ray.kind == "map" or ray.kind == "object") then
		local z = ray.oz + ray.dist
		if z > base + 0.05 then
			limit = z - CEILING_GAP
		end
	end
	aim(ray, x, y, base, x, y, reach, 0, ignore)
	return limit
end

-- A garage can end at the car, or have a lower bay over the orbit. Sample
-- the actual wall-shortened boom and lead its motion by one probe round trip.
local function limit_chase(dt: number, az: number, under: number, x: number, y: number, z: number, ignore: string): number
	local dx, dy = x - s.lens_up.ox, y - s.lens_up.oy
	local base = az + 0.9
	local reach = math.max(z + CEILING_REACH, az + 3.5)
	local limit = ceiling_at(s.lens_up, x, y, base, reach, ignore)
	local travel = dx * dx + dy * dy
	if travel > 0.0025 and travel < 9 then
		local ahead = ceiling_at(s.lens_lead, x + dx, y + dy, base, reach, ignore)
		if ahead then
			limit = math.min(limit or ahead, ahead)
		end
	elseif s.lens_lead.handle ~= nil then
		forget(s.lens_lead)
	end
	-- Rise, visibility and ground corrections must also respect the deck.
	if s.ceil_deck and s.ceil.dist ~= nil and under < az + OPEN_SKY - 1 then
		limit = math.min(limit or under, under)
	end
	-- Carry only the relative clearance out of cover, never the previous
	-- floor's world height when the car drives up or down a parking ramp.
	local last = if s.lens_limit then s.lens_limit + (az - s.lens_anchor) else nil
	s.lens_anchor = az
	s.lens_limit = last
	if limit and (not last or limit <= last) then
		s.lens_limit, s.lens_hold = limit, clock + OUT_HOLD
	elseif last and clock >= s.lens_hold then
		-- Ease back to the requested height, never toward a distant sky probe.
		local goal = limit or z
		if not limit and goal <= last + 0.01 then
			s.lens_limit = nil
		else
			s.lens_limit = approach(last, goal, OUT_RATE, dt)
		end
	end
	return math.min(z, s.lens_limit or z)
end

-- Where the camera goes for a shot that wants (wx, wy, wz). ax, ay, az: the car position the
-- camera follows. top: metres from the origin to the roof.
function Collision.solve(dt: number, ctx, cfg, ax: number, ay: number, az: number, top: number, wx: number, wy: number, wz: number, cinematic: boolean?): (number, number, number)
	clock = ctx.clock
	s.chase = true
	note_own(ctx, ax, ay, az)
	s.fx, s.fy, s.fz = ax, ay, az + Collision.focus_height(top)
	if not cfg.cam_collision then
		Collision.reset(true)
		return keep_out_of_body(ctx, ax, ay, az, wx, wy, wz)
	end
	if ctx.veh ~= own then
		own = ctx.veh
		table.clear(kinds)
		kind_count = 0
	end
	s.mask = if cfg.cam_probe_foliage == true then PROBE_ALL else PROBE_NO_FOLIAGE
	local speed = 0.0
	if ctx.veh ~= nil then
		local ok_speed, got = call("ENTITY::GET_ENTITY_SPEED", "h->f32", ctx.veh)
		if ok_speed and type(got) == "number" then
			speed = math.abs(got)
		end
	end
	local fast = math.clamp(speed / FAST_SPEED, 0, 1)
	local in_rate = IN_RATE_SLOW + (IN_RATE_FAST - IN_RATE_SLOW) * fast
	if lean_box then
		in_rate = math.max(in_rate, BIKE_IN_RATE)
	end
	local ignore = own_ignore(ctx)
	local fx, fy, fz = s.fx, s.fy, s.fz
	-- RS cuts the boom to the other side of the car in one tick. The old side's wall
	-- would pull the new shot onto the body.
	local cut, bx, by = heading_cut(s.boom_hx, s.boom_hy, wx - ax, wy - ay)
	if cut then
		cut_boom(bx :: number, by :: number)
	end
	-- A fresh shot may land in front of its wall at once. Nothing has been on screen from there yet.
	if s.boom_hx == nil and not cut then
		s.boom_from = clock
	end
	local snap_in = clock - s.boom_from <= PULL_SNAP
	s.boom_hx, s.boom_hy = bx, by
	s.flight_hx, s.flight_hy = nil, nil
	s.sight_hx, s.sight_hy = nil, nil

	-- Ceiling: straight up from the roof to above the highest spot the camera wants.
	local pivot_top = az + math.max(top, RIDER_HEAD) + PIVOT_UP
	local reach = math.max(pivot_top, wz + s.lift) + CEILING_REACH
	local roof = az + top + 0.05
	if poll(s.ceil) then
		s.ceil_target = if s.ceil.dist ~= nil then s.ceil.oz + s.ceil.dist - az else s.ceil.ez - az
		if s.ceil.dist ~= nil then
			s.ceil_hit_at = clock
		end
		if s.ceil_target < s.ceil_up then
			s.ceil_up = s.ceil_target
			s.ceil_out_at = clock + OUT_HOLD
		end
	end
	if clock - s.ceil.at > ANSWER_STALE then
		s.ceil_target = reach - az
	end
	if s.ceil_target > s.ceil_up and clock >= s.ceil_out_at then
		s.ceil_up = approach(s.ceil_up, s.ceil_target, CEILING_RATE, dt)
	end
	aim(s.ceil, ax, ay, roof, ax, ay, math.max(reach, roof + 0.5), 0, ignore)
	local hx = if type(ctx.fx) == "number" then ctx.fx else 0.0
	local hy = if type(ctx.fy) == "number" then ctx.fy else 1.0
	local hlen = math.sqrt(hx * hx + hy * hy)
	if hlen < 1e-4 then
		hx, hy = 0.0, 1.0
	else
		hx, hy = hx / hlen, hy / hlen
	end
	scan_ahead(ctx, ax, ay, az, roof, reach, hx, hy, ignore)
	local ceil_up = s.ceil_up
	-- Duck under a live ceiling until the span probes prove it is only a sign or lamp.
	local proven_furniture = s.ceil.dist ~= nil and s.ceil_l.at >= 0 and s.ceil_r.at >= 0 and not s.ceil_deck and not s.ahead_deck and not s.bridge_lock
	if proven_furniture or s.ceil_up < top + 0.22 then
		ceil_up = math.max(reach - az, OPEN_SKY)
	end
	local under = under_deck(az, top, ceil_up)
	local pivot_z = pivot_top
	if lean_box then
		-- A two-wheeler shot below the helmet pulls straight in at its own height. A pivot
		-- over the helmet lifted the lens and tipped it down onto the rider on every pull.
		pivot_z = math.clamp(wz + s.lift, fz, pivot_top)
	end
	local px, py, pz = ax, ay, math.clamp(under, fz, pivot_z)
	local tx, ty, tz = wx, wy, math.min(wz + s.lift, math.max(under, fz))

	-- Boom: the camera stops in front of the nearest wall any of the fan rays finds.
	local dx, dy, dz = tx - px, ty - py, tz - pz
	local len = math.sqrt(dx * dx + dy * dy + dz * dz)
	local cx, cy, cz = tx, ty, tz
	if len > 0.05 then
		local ux, uy, uz = dx / len, dy / len, dz / len
		local hl = math.sqrt(ux * ux + uy * uy)
		local rx, ry, rz = 1.0, 0.0, 0.0
		if hl > 1e-3 then
			rx, ry = uy / hl, -ux / hl
		end
		local vx, vy, vz = ry * uz - rz * uy, rz * ux - rx * uz, rx * uy - ry * ux
		if vz < 0 then
			vx, vy, vz = -vx, -vy, -vz
		end
		-- A boom aimed down toward a low shot looks less far past it, so it does not find the road.
		local warn_lead = if lean_box then BIKE_WARN_LEAD else WARN_LEAD
		local warn_time = if lean_box then BIKE_WARN_TIME else WARN_TIME
		local look_ahead = if lean_box then BIKE_LOOKAHEAD else LOOKAHEAD
		-- Forward motion opens the gap to a wall behind the lens. Only
		-- anticipate an obstacle when driving toward that end of the boom.
		-- The hard clearance margin still applies in every direction.
		local closing = if cinematic then speed * math.max(0, ux * hx + uy * hy) else speed
		local lead = math.min(warn_lead, closing * warn_time)
		local look = (look_ahead + lead) * math.clamp(1 + uz, 0.3, 1)
		local ex, ey, ez = px + ux * (len + look), py + uy * (len + look), pz + uz * (len + look)
		local frac_was = s.frac
		local target = 1
		local soft = 1
		local sure = 1 -- the same share, from proven walls only
		local fresh = true
		for i, ray in s.boom do
			ray.cinema = cinematic
			poll(ray)
			fresh = fresh and ray.at >= s.cut_at
			local f = clear_frac(ray)
			if f < target then
				if ctx.trace then ctx.trace.data.hard_age = clock - ray.at end
				target = f
				s.hit_kind, s.hit_dist = ray.kind, ray.dist or 0
			end
			local warned = warn_frac(ray, lead)
			if warned < soft then
				if ctx.trace then ctx.trace.data.soft_age = clock - ray.at end
				soft = warned
			end
			if warned < sure and proven(ray) then
				sure = warned
			end
			local o = FAN_DIRS[i]
			local fan = if lean_box then BIKE_FAN else FAN
			local ox, oy, oz = (rx * o[1] + vx * o[2]) * fan, (ry * o[1] + vy * o[2]) * fan, (rz * o[1] + vz * o[2]) * fan
			aim(ray, px, py, pz, ex + ox, ey + oy, ez + oz, len, ignore)
		end
		if target >= 1 then
			s.hit_kind = "none"
		end
		-- The remembered share was a guess. The first real answers for this side replace it,
		-- so a wall that has gone since does not leave the shot pulled in and easing out.
		if s.cut_guess and fresh then
			s.cut_guess = false
			if target > s.frac then
				s.frac = target
				s.out_at = -math.huge
			end
		end
		-- Ease every pull. At speed the earlier warning starts it while the wall is still past the
		-- camera, so the lens is usually clear before the wall gets there.
		local goal = if target < 1 or fast < 0.08 then target else soft
		if ctx.trace then
			local d = ctx.trace.data
			d.soft, d.hard = soft, target
			d.ray = if goal == target then d.hard_age else d.soft_age
		end
		if snap_in and target < s.frac then
			s.frac = target
			s.out_at = clock + OUT_HOLD
		elseif goal < s.frac then
			local eased = approach(s.frac, goal, in_rate, dt)
			local pulled = if target < s.frac then pull_in(s.frac, target, len, dt) else s.frac
			s.frac = math.max(math.min(eased, pulled), s.frac - PULL_SPEED * dt / math.max(len, 0.5))
			s.out_at = clock + OUT_HOLD
		elseif target > s.frac and clock >= s.out_at then
			s.frac = approach(s.frac, target, OUT_RATE * (1 - 0.45 * fast), dt)
		end
		-- A long rider boom used to jump the whole pull in one frame beside a wall.
		if lean_box and not snap_in then
			s.frac = math.max(s.frac, frac_was - BIKE_PULL * dt)
		end
		cx, cy, cz = px + dx * s.frac, py + dy * s.frac, pz + dz * s.frac

		-- A motorcycle turn swings the lens onto a wall that sat beside the boom. Side probes
		-- see that wall before the boom does, so the pull can start while the gap is still open.
		if lean_box then
			-- A long rider boom swings farther into a wall beside the bike. Look a bit
			-- farther on that shot so the pull starts before the boom hits. Poles stay
			-- out of this check, so a lamp beside the road does not yank the lens.
			local side_warn = BIKE_SIDE_WARN
			if len > 3.0 then
				side_warn = math.min(2.7, BIKE_SIDE_WARN + (len - 3.0) * 0.40)
			end
			poll(s.side_l)
			poll(s.side_r)
			local side = math.huge
			if s.side_l.dist ~= nil and s.side_l.kind == "map" and clock - s.side_l.at <= ANSWER_STALE then
				side = math.min(side, s.side_l.dist)
			end
			if s.side_r.dist ~= nil and s.side_r.kind == "map" and clock - s.side_r.at <= ANSWER_STALE then
				side = math.min(side, s.side_r.dist)
			end
			if side < side_warn then
				local side_goal = BIKE_SIDE_FLOOR + (1 - BIKE_SIDE_FLOOR) * (side / side_warn)
				if side_goal < s.frac then
					s.frac = approach(s.frac, side_goal, BIKE_SIDE_RATE, dt)
					s.out_at = clock + OUT_HOLD
				end
				if not snap_in then
					s.frac = math.max(s.frac, frac_was - BIKE_PULL * dt)
				end
				sure = math.min(sure, side_goal)
			end
			if not snap_in then
				s.frac, s.pull_v = build_pull(frac_was, s.frac, len, s.pull_v, if sure < frac_was then PULL_SPEED else DOUBT_SPEED, dt)
			end
			cx, cy, cz = px + dx * s.frac, py + dy * s.frac, pz + dz * s.frac
			aim(s.side_l, cx, cy, cz, cx + rx * side_warn, cy + ry * side_warn, cz, side_warn, ignore)
			aim(s.side_r, cx, cy, cz, cx - rx * side_warn, cy - ry * side_warn, cz, side_warn, ignore)
		elseif not snap_in then
			s.frac, s.pull_v = build_pull(frac_was, s.frac, len, s.pull_v, if sure < frac_was then PULL_SPEED else DOUBT_SPEED, dt)
			cx, cy, cz = px + dx * s.frac, py + dy * s.frac, pz + dz * s.frac
		end

		-- No room behind the car: rise over it, so the camera keeps its distance from the car.
		local room = math.min(min_boom, len)
		if lean_box then
			-- A two-wheeler shot stops at the edge of the body gap and never rises over the
			-- rider. Pulling into the gap made keep-out snap the lens back out.
			local shell = -body.lo[2] + body_gap + 0.05
			local min_frac = math.min(1, shell / math.max(len, 0.01))
			if s.frac < min_frac then
				s.frac = min_frac
				cx, cy, cz = px + dx * s.frac, py + dy * s.frac, pz + dz * s.frac
			end
			room = 0
		end
		local l = s.frac * len
		local want_rise = if l < room then math.sqrt(room * room - l * l) else 0
		local rise_rate = RISE_RATE * (1 - 0.5 * fast)
		if want_rise > s.rise_h then
			s.rise_h = approach(s.rise_h, want_rise, rise_rate, dt)
		elseif fast < 0.08 then
			-- Parked, the rise comes down faster than at speed. The step stays short so the lens does not drop in one frame.
			s.rise_h = math.max(want_rise, s.rise_h - PARKED_DROP * dt)
		else
			-- Come down no faster than the boom eases out, or the lens drops and then backs away.
			s.rise_h = approach(s.rise_h, want_rise, rise_rate * 0.5, dt)
		end
		if s.rise_h > 0.01 then
			local rdx, rdy, rdz = cx - px, cy - py, cz + s.rise_h - pz
			local rlen = math.sqrt(rdx * rdx + rdy * rdy + rdz * rdz)
			if rlen > 0.05 then
				poll(s.rise)
				local f = clear_frac(s.rise)
				local warned = if fast < 0.08 then f else warn_frac(s.rise, lead)
				local rise_goal = if f < 1 then f else warned
				if snap_in and f < s.rise_frac then
					s.rise_frac = f
					s.rise_out_at = clock + OUT_HOLD
				elseif rise_goal < s.rise_frac then
					s.rise_frac, s.rise_v = build_pull(s.rise_frac, pull_in(s.rise_frac, rise_goal, rlen, dt), rlen, s.rise_v, if proven(s.rise) then PULL_SPEED else DOUBT_SPEED, dt)
					s.rise_out_at = clock + OUT_HOLD
				elseif f > s.rise_frac and clock >= s.rise_out_at then
					s.rise_frac = approach(s.rise_frac, f, OUT_RATE * (1 - 0.45 * fast), dt)
				end
				local k = (rlen + look_ahead + lead) / rlen
				aim(s.rise, px, py, pz, px + rdx * k, py + rdy * k, pz + rdz * k, rlen, ignore)
				cx, cy, cz = px + rdx * s.rise_frac, py + rdy * s.rise_frac, pz + rdz * s.rise_frac
			end
		else
			s.rise_frac = 1
		end
	end

	-- Ground: never below the surface under the camera. Looked up from the pivot, which is
	-- already under any ceiling.
	buffer.fill(ground_z, 0, 0)
	local ok_g, found = call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD", "v3,buf,buf->b", cx, cy, pz, ground_z, ground_n)
	local need = 0.0
	if ok_g and found == true then
		local g = buffer.readf32(ground_z, 0)
		if g - g == 0 and g ~= 0 and g < pz and cz < g + GROUND_CLEAR then
			need = g + GROUND_CLEAR - cz
		end
	end
	if need > s.ground_lift then
		s.ground_lift = math.max(approach(s.ground_lift, need, GROUND_RISE, dt), need - GROUND_SOFT)
	else
		s.ground_lift = approach(s.ground_lift, need, GROUND_FALL, dt)
	end
	cz += s.ground_lift
	s.ground = s.ground_lift > 0.01
	cz = limit_chase(dt, az, under, cx, cy, cz, ignore)

	-- Visibility: a probe from the camera to the car. Something solid in between lifts the
	-- wanted spot. A second probe, a little lower, says when it may come back down.
	s.vis.cinema, s.vis_low.cinema = cinematic, cinematic
	if poll(s.vis) then
		s.hidden = blocked(s.vis)
	end
	if poll(s.vis_low) then
		s.low_clear = not blocked(s.vis_low)
	end
	if s.hidden then
		-- A pull that is still running may clear the view by itself. Rising at the same time
		-- took the boom over the barrier, and the lens then backed out behind it again.
		if s.pull_v < 1.0 then
			s.lift = math.min(LIFT_MAX, s.lift + LIFT_RATE * (1 - 0.4 * fast) * dt)
		end
		s.low_since = nil
	elseif s.lift > 0 then
		if s.low_clear then
			s.low_since = s.low_since or clock
			if clock - (s.low_since :: number) >= LIFT_HOLD then
				s.lift = math.max(0, s.lift - LIFT_DROP * (1 - 0.35 * fast) * dt)
			end
		else
			s.low_since = nil
		end
	end
	-- Looked at from a little under the lens. A lift that stops right on the edge of a barrier
	-- leaves the car half hidden behind it.
	aim(s.vis, cx, cy, cz - VIS_UNDER, fx, fy, fz, 0, ignore)
	if s.lift > 0 then
		aim(s.vis_low, cx, cy, cz - VIS_UNDER - math.min(s.lift, LIFT_STEP), fx, fy, fz, 0, ignore)
	else
		s.low_clear = false
	end
	-- Vanilla keeps the camera outside the car. Collision used to ignore the body, so a
	-- wall could shove the lens into the mesh and the car would vanish in chunks.
	local bx, by, bz = cx, cy, cz
	cx, cy, cz = keep_out_of_body(ctx, ax, ay, az, cx, cy, cz)
	if ctx.trace then
		local d = ctx.trace.data
		d.boom, d.lift = s.frac, s.lift
		d.body = math.sqrt((cx-bx)^2 + (cy-by)^2 + (cz-bz)^2)
	end
	return cx, cy, cz
end

-- The open part of one sight ray, in metres from the car, or nil when nothing is in the way.
-- A new hit waits for the pole, tree and sign checks, so a tree-lined road never starts a zoom.
-- The underside of a deck stays out of the chopper line. The heli holds its height
-- while the car runs under a bridge or through a tunnel.
local function sight_open(ray, near: number): number?
	poll(ray)
	if ray.thin_handle == nil and ray.hang_handle == nil and ray.top_handle == nil then
		ray.sure = if ray.kind == "map" or ray.kind == "object" then ray.dist else nil
		if ray.sure ~= nil and ray.hit_nz < -0.4 then
			ray.sure = nil
		end
	end
	if ray.sure == nil or ray.sure < near then
		return nil
	end
	return ray.sure - SIGHT_MARGIN
end

-- Chopper chase between buildings. Looks along the real line from the car to the lens, and
-- from where the car is about to be. A building on it brings the lens in along that line until
-- it has passed, then the shot backs out slowly. Returns the spot, 0..1 how far the zoom is in
-- (for the aim), and the metres of line in use.
function Collision.sight_pull(dt: number, ctx, cfg, ax: number, ay: number, az: number, top: number, wx: number, wy: number, wz: number, vx: number, vy: number): (number, number, number, number, number)
	clock = ctx.clock
	s.chase = false
	if not cfg.cam_collision then
		s.sight_len, s.sight_v = nil, 0
		return wx, wy, wz, 0, math.huge
	end
	note_own(ctx, ax, ay, az)
	s.mask = if cfg.cam_probe_foliage == true then PROBE_ALL else PROBE_NO_FOLIAGE
	local ignore = own_ignore(ctx)
	local px, py, pz = ax, ay, az + math.max(top, RIDER_HEAD) + SIGHT_UP
	local dx, dy, dz = wx - px, wy - py, wz - pz
	local len = math.sqrt(dx * dx + dy * dy + dz * dz)
	if len < SIGHT_MIN then
		s.sight_len, s.sight_v = nil, 0
		return wx, wy, wz, 0, len
	end
	-- RS cuts to the other side of the car. That side gets its own zoom, and may land at once.
	local cut, bx, by = heading_cut(s.sight_hx, s.sight_hy, wx - ax, wy - ay)
	if cut then
		for _, ray in s.sight do
			forget(ray)
			ray.sure = nil
		end
		local memory = s.sight_cut
		local left, back = cut_to(memory, bx :: number, by :: number, s.sight_hx :: number, s.sight_hy :: number, { len = s.sight_len })
		s.sight_len = if back then memory.len else nil
		s.sight_v = 0
		s.sight_out_at = clock + SIGHT_HOLD
		s.sight_cut = left
		s.sight_from = clock
	elseif s.sight_hx == nil then
		s.sight_from = clock
	end
	s.sight_hx, s.sight_hy = bx, by

	local ux, uy, uz = dx / len, dy / len, dz / len
	local hl = math.max(math.sqrt(ux * ux + uy * uy), 1e-3)
	local rx, ry = uy / hl, -ux / hl
	local qx, qy, qz = -ux * uz / hl, -uy * uz / hl, hl -- up, seen along the line
	local reach = len + SIGHT_PAST
	local lx, ly = vx * SIGHT_LEAD, vy * SIGHT_LEAD
	local lead = math.sqrt(lx * lx + ly * ly)
	if lead > SIGHT_LEAD_MAX then
		lx, ly = lx / lead * SIGHT_LEAD_MAX, ly / lead * SIGHT_LEAD_MAX
	end
	local open = len
	for i, ray in s.sight do
		local early = i > #FAN_DIRS
		-- The road can bend before the car gets there. A line that starts in a wall says nothing.
		local got = if early and lead < 1.5 then nil else sight_open(ray, if early then 2.5 else 0.0)
		if got ~= nil and got < open then
			open = got
			s.hit_kind, s.hit_dist = ray.kind, got
		end
		local o = FAN_DIRS[if early then i - #FAN_DIRS else i]
		local ox, oy, oz = (rx * o[1] + qx * o[2]) * SIGHT_FAN, (ry * o[1] + qy * o[2]) * SIGHT_FAN, qz * o[2] * SIGHT_FAN
		local sx, sy = if early then px + lx else px, if early then py + ly else py
		if not early or lead >= 1.5 then
			aim(ray, sx, sy, pz, sx + ux * reach + ox, sy + uy * reach + oy, pz + uz * reach + oz, len, ignore)
		end
	end
	-- Stay on the car's side of a hit. A wall closer than the usual stop still wins, or the lens ends up inside it.
	local floor = math.min(SIGHT_MIN, open)
	open = math.clamp(open, floor, len)

	local cur = math.min(s.sight_len or len, len)
	if open < cur + 1.0 and open < len - 0.05 then
		s.sight_out_at = clock + SIGHT_HOLD
	end
	if open < cur and clock - s.sight_from <= PULL_SNAP then
		cur, s.sight_v = open, 0
	else
		local goal, rate = cur, SIGHT_IN
		if open < cur then
			goal = open
		elseif clock >= s.sight_out_at then
			goal, rate = open, SIGHT_OUT
		end
		-- A critically damped glide. It gathers speed and settles, with no kick at either end.
		local x = cur - goal
		local e = math.exp(-rate * dt)
		local n = (s.sight_v + rate * x) * dt
		s.sight_v = (s.sight_v - rate * n) * e
		local nxt = goal + (x + n) * e
		local cap = SIGHT_SPEED * dt
		if math.abs(nxt - cur) > cap then
			nxt = cur + math.sign(nxt - cur) * cap
			s.sight_v = math.sign(nxt - cur) * SIGHT_SPEED
		end
		cur = math.clamp(nxt, floor, len)
	end
	if cur >= len - 0.05 and open >= len - 0.05 then
		s.sight_len, s.sight_v = nil, 0
		return wx, wy, wz, 0, len
	end
	s.sight_len = cur
	local t = math.clamp((1 - cur / len) / 0.3, 0, 1)
	return px + ux * cur, py + uy * cur, pz + uz * cur, t * t * (3 - 2 * t), cur
end

-- Chopper chase picks a side. Probe the live line and the mirrored line. A building on
-- one side and a clear view on the other is a news cut, even with camera collision off.
-- These rays stay live when collision-off resets the rest of the probes.
function Collision.chopper_views(ctx, cfg, ax: number, ay: number, az: number, top: number, wx: number, wy: number, wz: number, mx: number, my: number, mz: number): (boolean, boolean)
	clock = ctx.clock
	s.chase = false
	note_own(ctx, ax, ay, az)
	s.mask = if cfg.cam_probe_foliage == true then PROBE_ALL else PROBE_NO_FOLIAGE
	local ignore = own_ignore(ctx)
	local px, py, pz = ax, ay, az + math.max(top, RIDER_HEAD) + SIGHT_UP
	local function sample(ray, tx: number, ty: number, tz: number): (boolean, boolean)
		poll(ray)
		local busy = ray.handle ~= nil or ray.thin_handle ~= nil or ray.hang_handle ~= nil or ray.top_handle ~= nil
		-- Wait out the tree, pole and sign checks. A trunk must not cut the heli.
		if not busy and clock - ray.at <= ANSWER_STALE then
			local solid = (ray.kind == "map" or ray.kind == "object") and ray.dist ~= nil and ray.dist < ray.len - VIS_GAP
			-- A hit wrapped around the lens is canopy. A building sits between the car and the heli.
			local building = solid and (ray.dist :: number) < ray.len - 4.0
			ray.sure_block = building
			ray.sure_clear = not building and (ray.kind == "clear" or ray.kind == "tree" or ray.kind == "prop" or ray.kind == "traffic" or solid)
			ray.ans_x, ray.ans_y, ray.ans_z = ray.ex, ray.ey, ray.ez
		end
		local matched = ray.ans_x ~= nil
			and (tx - ray.ans_x) ^ 2 + (ty - ray.ans_y) ^ 2 + (tz - ray.ans_z) ^ 2 < 1.0 * 1.0
		local dx, dy, dz = tx - px, ty - py, tz - pz
		local len = math.sqrt(dx * dx + dy * dy + dz * dz)
		aim(ray, px, py, pz, tx, ty, tz, len, ignore)
		-- A clear answer only counts once this side has finished answering for this spot.
		return matched and ray.sure_block == true, matched and not busy and ray.sure_clear == true
	end
	local live_blocked = sample(s.chop_live, wx, wy, wz)
	local _, other_clear = sample(s.chop_other, mx, my, mz)
	return live_blocked, other_clear
end

function Collision.clear_chopper_views()
	for _, ray in { s.chop_live, s.chop_other } do
		forget(ray)
		ray.sure_block, ray.sure_clear = false, false
		ray.ans_x, ray.ans_y, ray.ans_z = nil, nil, nil
	end
end

-- Keep these separate from the continuously solved home boom, even when
-- ordinary collision is off. A new angle always starts without an answer.
function Collision.clear_movie()
	for _, ray in s.movie do
		forget(ray)
		ray.movie, ray.count_trees = true, true
		ray.clearance = nil
	end
end

-- Look from the proposed lens to the body and the driver, then check the
-- line a short way down the road to cover asynchronous probe latency.
-- A pending initial probe has no clear fraction, unlike a confirmed miss.
function Collision.movie_clearance(ctx, rig, x: number, y: number, z: number): number?
	clock = ctx.clock
	if s.lens_limit and z > s.lens_limit then return 0 end
	local pending, fraction = false, 1
	for i, ray in s.movie do
		local lead = if i == 3 then math.min(7, rig.speed * 0.12) else 0
		local dx, dy = lead * rig.hx, lead * rig.hy
		local height = Collision.focus_height(rig.top)
		if i == 2 then
			height = if rig.bike or rig.bicycle then RIDER_HEAD else rig.top * 0.86
		end
		local tx, ty, tz = rig.ax + dx, rig.ay + dy, rig.az + height
		local ox, oy = x + dx, y + dy
		local lx, ly, lz = ox - tx, oy - ty, z - tz
		if poll(ray) then
			ray.clearance, ray.sample = clear_frac(ray), ray.t
			ray.lx, ray.ly, ray.lz = ray.ox - ray.ex, ray.oy - ray.ey, ray.oz - ray.ez
			ray.tx, ray.ty = ray.ex, ray.ey
		end
		-- Keep the last answer while its replacement is pending, but never
		-- let a stalled probe or an old camera angle authorize a cut.
		if ray.clearance == nil or clock - ray.sample > 0.18 or clock < ray.sample
			or (lx - ray.lx)^2 + (ly - ray.ly)^2 + (lz - ray.lz)^2 > 1.5^2
			or (tx - ray.tx)^2 + (ty - ray.ty)^2 > 10^2 then
			pending = true
		else
			fraction = math.min(fraction, ray.clearance)
		end
		ray.driver, ray.vehicle = ctx.ped, ctx.veh
		aim(ray, ox, oy, z, tx, ty, tz, math.sqrt(lx^2 + ly^2 + lz^2), own_ignore(ctx))
	end
	if fraction < 1 then return fraction end
	return if pending then nil else 1
end

-- A pending replacement probe is not a hit. Keep the last completed line
-- separately: aim() overwrites the pending ray's endpoints every launch.
-- Flight cameras do not ride a boom from a pivot above the car. Probe the flight
-- path and the space around the lens. The drone still ducks ceilings.
-- sighted: sight_pull already placed the chopper, so walls are done.
function Collision.solve_flight(dt: number, ctx, cfg, ax: number, ay: number, az: number, top: number, wx: number, wy: number, wz: number, duck_ceiling: boolean, sighted: boolean?): (number, number, number)
	s.vis.cinema, s.vis_low.cinema = nil, nil
	clock = ctx.clock
	s.chase = false
	if s.boom_hx ~= nil then
		forget(s.lens_up)
		forget(s.lens_lead)
		s.lens_limit, s.lens_hold = nil, -math.huge
	end
	note_own(ctx, ax, ay, az)
	s.fx, s.fy, s.fz = ax, ay, az + Collision.focus_height(top)
	if not cfg.cam_collision then
		Collision.reset(true)
		return keep_out_of_body(ctx, ax, ay, az, wx, wy, wz)
	end
	if ctx.veh ~= own then
		own = ctx.veh
		table.clear(kinds)
		kind_count = 0
	end
	s.mask = if cfg.cam_probe_foliage == true then PROBE_ALL else PROBE_NO_FOLIAGE
	local ignore = own_ignore(ctx)
	local cx, cy, cz = wx, wy, wz
	local cut, bx, by = heading_cut(s.flight_hx, s.flight_hy, wx - ax, wy - ay)
	if cut then
		cut_flight(bx :: number, by :: number)
	end
	s.flight_hx, s.flight_hy = bx, by
	s.boom_hx, s.boom_hy = nil, nil

	if duck_ceiling then
		local pivot_top = az + math.max(top, RIDER_HEAD) + PIVOT_UP
		local reach = math.max(pivot_top, wz + s.lift, az + TUNNEL_CLEAR) + CEILING_REACH
		local roof = az + top + 0.05
		if poll(s.ceil) then
			s.ceil_target = if s.ceil.dist ~= nil then s.ceil.oz + s.ceil.dist - az else s.ceil.ez - az
			if s.ceil.dist ~= nil then
				s.ceil_hit_at = clock
			end
			if s.ceil_target < s.ceil_up then
				s.ceil_up = s.ceil_target
				s.ceil_out_at = clock + OUT_HOLD
			end
		end
		if clock - s.ceil.at > ANSWER_STALE then
			s.ceil_target = reach - az
		end
		if s.ceil_target > s.ceil_up and clock >= s.ceil_out_at then
			s.ceil_up = approach(s.ceil_up, s.ceil_target, CEILING_RATE, dt)
		end
		aim(s.ceil, ax, ay, roof, ax, ay, math.max(reach, roof + 0.5), 0, ignore)
		local hx = if type(ctx.fx) == "number" then ctx.fx else 0.0
		local hy = if type(ctx.fy) == "number" then ctx.fy else 1.0
		local hlen = math.sqrt(hx * hx + hy * hy)
		if hlen < 1e-4 then
			hx, hy = 0.0, 1.0
		else
			hx, hy = hx / hlen, hy / hlen
		end
		scan_ahead(ctx, ax, ay, az, roof, reach, hx, hy, ignore)
		local live_ceil = (s.ceil.dist ~= nil or clock - (s.ceil_hit_at or -math.huge) <= 0.45) and (s.ceil_deck or s.bridge_lock or deck_pending()) and s.ceil_up > top + 0.22
		if live_ceil then
			local under = under_deck(az, top, s.ceil_up)
			if cz > under then
				cz = under
			elseif cz < az + top + 0.20 and s.ceil_up > top + 0.22 then
				cz = math.min(under, az + top + 0.20)
			end
		end
	end

	-- Walls: the drone looks from the car, because that shot can sit low.
	local ox, oy, oz = ax, ay, s.fz
	local dx, dy, dz = cx - ox, cy - oy, cz - oz
	local len = math.sqrt(dx * dx + dy * dy + dz * dz)
	if len > 0.05 and not sighted then
		poll(s.flight)
		local target = clear_frac(s.flight)
		if s.flight_guess and s.flight.at >= s.cut_at then
			s.flight_guess = false
			s.flight_frac = math.max(s.flight_frac, target)
		end
		if target < s.flight_frac then
			s.flight_frac = target
			s.hit_kind, s.hit_dist = s.flight.kind, s.flight.dist or 0
		elseif target > s.flight_frac then
			s.flight_frac = approach(s.flight_frac, target, OUT_RATE, dt)
		end
		if s.flight_frac > target then
			s.flight_frac = target
		end
		aim(s.flight, ox, oy, oz, cx, cy, cz, len, ignore)
		cx, cy, cz = ox + dx * s.flight_frac, oy + dy * s.flight_frac, oz + dz * s.flight_frac
	end

	if s.flight_x ~= nil and not sighted then
		local mx, my, mz = cx - (s.flight_x :: number), cy - (s.flight_y :: number), cz - (s.flight_z :: number)
		local mlen = math.sqrt(mx * mx + my * my + mz * mz)
		if mlen > 0.08 then
			poll(s.flight_move)
			local f = clear_frac(s.flight_move)
			if f < 1 then
				cx = (s.flight_x :: number) + mx * f
				cy = (s.flight_y :: number) + my * f
				cz = (s.flight_z :: number) + mz * f
			end
			aim(s.flight_move, s.flight_x :: number, s.flight_y :: number, s.flight_z :: number, cx, cy, cz, mlen, ignore)
		end
	end

	-- A wall that leaves no room behind the car still lifts a low drone over the roof.
	if duck_ceiling then
		local hx, hy = cx - ax, cy - ay
		local horiz = math.sqrt(hx * hx + hy * hy)
		if horiz < MIN_BOOM then
			cz = math.max(cz, az + top + 0.55)
		end
	end

	s.ground = false
	buffer.fill(ground_z, 0, 0)
	-- Look down from just above the lens. A query from high above lands on the top of a
	-- bridge deck, and that threw the drone up through the bridge. A lens already under
	-- the road misses from there, so that case looks again from higher, still under any
	-- deck the ceiling probe knows about.
	local probe_z = math.max(cz, az + 1.0) + 0.6
	local floor = nil :: number?
	local function ground_at(z: number): number?
		buffer.fill(ground_z, 0, 0)
		local ok_g, found = call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD", "v3,buf,buf->b", cx, cy, z, ground_z, ground_n)
		if ok_g and found == true then
			local g = buffer.readf32(ground_z, 0)
			if g - g == 0 and g ~= 0 then
				return g
			end
		end
		return nil
	end
	floor = ground_at(probe_z)
	if floor == nil then
		local high = math.max(cz, az + 2.0) + 12.0
		if s.ceil_up < OPEN_SKY then
			high = math.min(high, az + s.ceil_up - 0.15)
		end
		if high > probe_z then
			floor = ground_at(high)
		end
	end
	buffer.fill(water_h, 0, 0)
	local ok_w, wet = call("WATER::GET_WATER_HEIGHT_NO_WAVES", "v3,buf->b", cx, cy, probe_z, water_h)
	if ok_w and wet == true then
		local w = buffer.readf32(water_h, 0)
		if w - w == 0 and (floor == nil or w > (floor :: number)) then
			floor = w
		end
	end
	local ground_clear = if duck_ceiling and ((s.bridge_lag or 0.0) > 0.04 or (s.tunnel_k or 0.0) > 0.04) then 0.38 else FLIGHT_GROUND_CLEAR
	-- A drone preset set lower than the usual clearance keeps its own height.
	if duck_ceiling then
		ground_clear = math.min(ground_clear, math.max(FLIGHT_GROUND_MIN, wz - az - 0.15))
	end
	if floor ~= nil and cz < (floor :: number) + ground_clear then
		cz = (floor :: number) + ground_clear
		s.ground = true
	end

	if duck_ceiling then
		if poll(s.vis) then
			s.hidden = blocked(s.vis)
		end
		if poll(s.vis_low) then
			s.low_clear = not blocked(s.vis_low)
		end
		if s.hidden then
			s.lift = math.min(LIFT_MAX, s.lift + LIFT_RATE * dt)
			s.low_since = nil
		elseif s.lift > 0 then
			if s.low_clear then
				s.low_since = s.low_since or clock
				if clock - (s.low_since :: number) >= LIFT_HOLD then
					s.lift = math.max(0, s.lift - LIFT_DROP * dt)
				end
			else
				s.low_since = nil
			end
		end
		cz += s.lift
		local live_ceil = (s.ceil.dist ~= nil or clock - (s.ceil_hit_at or -math.huge) <= 0.45) and (s.ceil_deck or s.bridge_lock or deck_pending()) and s.ceil_up > top + 0.22
		if live_ceil then
			local under = under_deck(az, top, s.ceil_up)
			if cz > under then
				cz = under
			elseif cz < az + top + 0.20 and s.ceil_up > top + 0.22 then
				cz = math.min(under, az + top + 0.20)
			end
		end
		aim(s.vis, cx, cy, cz, s.fx, s.fy, s.fz, 0, ignore)
		if s.lift > 0 then
			aim(s.vis_low, cx, cy, cz - math.min(s.lift, LIFT_STEP), s.fx, s.fy, s.fz, 0, ignore)
		else
			s.low_clear = false
		end
	else
		s.lift = 0.0
		s.hidden = false
	end

	cx, cy, cz = keep_out_of_body(ctx, ax, ay, az, cx, cy, cz)
	s.flight_x, s.flight_y, s.flight_z = cx, cy, cz
	return cx, cy, cz
end

read_body = function(veh: string?)
	if veh == nil or veh == body.veh then
		return
	end
	body.veh = veh
	for _, name in { "ENTITY::_GET_ENTITY_LOCAL_BOUNDING_BOX", "VEHICLE::_GET_VEHICLE_DIMENSIONS" } do
		buffer.fill(box_lo, 0, 0)
		buffer.fill(box_hi, 0, 0)
		if call(name, "h,buf,buf->", veh, box_lo, box_hi) then
			local lo = {
				math.min(buffer.readf32(box_lo, 0), buffer.readf32(box_hi, 0)),
				math.min(buffer.readf32(box_lo, 4), buffer.readf32(box_hi, 4)),
				math.min(buffer.readf32(box_lo, 8), buffer.readf32(box_hi, 8)),
			}
			local hi = {
				math.max(buffer.readf32(box_lo, 0), buffer.readf32(box_hi, 0)),
				math.max(buffer.readf32(box_lo, 4), buffer.readf32(box_hi, 4)),
				math.max(buffer.readf32(box_lo, 8), buffer.readf32(box_hi, 8)),
			}
			local wide, long, tall = hi[1] - lo[1], hi[2] - lo[2], hi[3] - lo[3]
			-- A bad read must not treat the chase camera as inside the car.
			-- Large hulls, including yachts and aircraft, still use their own box.
			if wide > 0.3 and wide < 150 and long > 0.4 and long < 150 and tall > 0.3 and tall < 150 then
				body.lo, body.hi = lo, hi
				return
			end
		end
	end
	-- Never use the previous vehicle's dimensions after a failed read.
	body.lo, body.hi = { -1.0, -2.3, -0.5 }, { 1.0, 2.3, 1.5 }
end

keep_out_of_body = function(ctx, ax: number, ay: number, az: number, cx: number, cy: number, cz: number,
	final_gap: number?, backX: number?, backY: number?): (number, number, number)
	read_body(ctx.veh)
	-- Use the car's real pose. The follow anchor lags on a bump, and a flat box misses
	-- a roof that has pitched up into the lens.
	local px = if type(ctx.px) == "number" then ctx.px else ax
	local py = if type(ctx.py) == "number" then ctx.py else ay
	local pz = if type(ctx.pz) == "number" then ctx.pz else az
	local fx, fy, fz = ctx.fx or 0, ctx.fy or 1, ctx.fz or 0
	local flen = math.sqrt(fx * fx + fy * fy + fz * fz)
	if flen < 1e-4 then
		fx, fy, fz = 0, 1, 0
	else
		fx, fy, fz = fx / flen, fy / flen, fz / flen
	end
	local hx, hy = fx, fy
	local hlen = math.sqrt(hx * hx + hy * hy)
	if hlen < 1e-4 then
		hx, hy = 0, 1
	else
		hx, hy = hx / hlen, hy / hlen
	end
	local rx, ry, rz = hy, -hx, 0.0
	-- A leaned motorcycle swings the rider off the upright box. Follow the right vector
	-- so keep-out matches the mesh through a hard turn.
	if lean_box and ctx.veh ~= nil then
		local ok_r, rrx, rry, rrz = call("ENTITY::_GET_ENTITY_RIGHT_VECTOR", "h->v3", ctx.veh)
		if ok_r and type(rrx) == "number" and type(rry) == "number" and type(rrz) == "number" and rrx == rrx and rry == rry and rrz == rrz then
			local dot = rrx * fx + rry * fy + rrz * fz
			rrx, rry, rrz = rrx - fx * dot, rry - fy * dot, rrz - fz * dot
			local rlen = math.sqrt(rrx * rrx + rry * rry + rrz * rrz)
			if rlen > 1e-4 then
				rx, ry, rz = rrx / rlen, rry / rlen, rrz / rlen
			end
		end
	end
	local ux = ry * fz - rz * fy
	local uy = rz * fx - rx * fz
	local uz = rx * fy - ry * fx
	local ulen = math.sqrt(ux * ux + uy * uy + uz * uz)
	if ulen < 1e-4 then
		ux, uy, uz = 0, 0, 1
	else
		ux, uy, uz = ux / ulen, uy / ulen, uz / ulen
	end
	local dx, dy, dz = cx - px, cy - py, cz - pz
	local lx = dx * rx + dy * ry + dz * rz
	local ly = dx * fx + dy * fy + dz * fz
	local lz = dx * ux + dy * uy + dz * uz
	local lo, hi = body.lo, body.hi
	local gap = final_gap or body_gap
	local mx, my, mz = (lo[1] + hi[1]) * 0.5, (lo[2] + hi[2]) * 0.5, (lo[3] + hi[3]) * 0.5
	local wx, wy, wz = (hi[1] - lo[1]) * 0.5, (hi[2] - lo[2]) * 0.5, (hi[3] - lo[3]) * 0.5
	-- Distance from the box, with rounded corners. Negative inside it.
	local function outside(x: number, y: number, z: number): number
		local qx, qy, qz = math.abs(x - mx) - wx, math.abs(y - my) - wy, math.abs(z - mz) - wz
		local ox, oy, oz = math.max(qx, 0), math.max(qy, 0), math.max(qz, 0)
		return math.sqrt(ox * ox + oy * oy + oz * oz) + math.min(math.max(qx, qy, qz), 0)
	end
	-- Farther along a line that starts inside the box, until the gap is reached.
	local function leave(kx: number, ky: number, kz: number, vx: number, vy: number, vz: number, from: number): (number, number, number)
		local near, far = from, from + 2 * (wx + wy + wz + gap)
		for _ = 1, 18 do
			local mid = (near + far) * 0.5
			if outside(kx + vx * mid, ky + vy * mid, kz + vz * mid) < gap then
				near = mid
			else
				far = mid
			end
		end
		return kx + vx * far, ky + vy * far, kz + vz * far
	end
	local clearance = outside(lx, ly, lz)
	if backX and backY then
		-- Framing only: a horizontal ray grazing the roof can go from a
		-- metre of pushback to none in a millimetre. Use the box's farthest
		-- projection along the boom, then taper off only in the clear space.
		local band = .32
		if clearance >= gap + band then return cx, cy, cz end
		local bx, by, bz = backX*rx + backY*ry, backX*fx + backY*fy, backX*ux + backY*uy
		local edge = (mx-lx)*bx + (my-ly)*by + (mz-lz)*bz
			+ wx*math.abs(bx) + wy*math.abs(by) + wz*math.abs(bz)
		local t = math.clamp((clearance-gap)/band, 0, 1)
		local push = math.max(0, edge+gap) * (1-t)^2 * (1+2*t)
		-- An off-centre native lens can approach a corner from the side.
		-- Never move a clear lens into that corner during the taper.
		if t > 0 and outside(lx+bx*push, ly+by*push, lz+bz*push) < gap then
			return cx, cy, cz
		end
		return cx + backX*push, cy + backY*push, cz
	end
	if clearance >= gap then
		return cx, cy, cz
	end
	-- Leave straight away from the car's spine. The nearest face can change from one frame to
	-- the next beside a corner. This direction only turns as far as the lens itself moved, and
	-- nothing is remembered between frames, so the car cannot drive away from the answer.
	local inset = math.min(wx, wy)
	local ky = math.clamp(ly, my - wy + inset, my + wy - inset)
	local vx, vy, vz = lx - mx, ly - ky, lz - mz
	local reach = math.sqrt(vx * vx + vy * vy + vz * vz)
	if reach < 1e-3 then
		vx, vy, vz, reach = 0, -1, 0, 0
	else
		vx, vy, vz = vx / reach, vy / reach, vz / reach
	end
	lx, ly, lz = leave(mx, ky, mz, vx, vy, vz, reach)
	-- Under a low deck the lens cannot climb over the roof. Hold it at the deck and let it
	-- leave through the back or a side instead.
	local ceiling = math.min(az + s.ceil_up - 0.16, s.lens_limit or math.huge)
	local over = pz + rz * lx + fz * ly + uz * lz - ceiling
	if over > 0 and uz > 0.3 then
		lz -= over / uz
		if outside(lx, ly, lz) < gap then
			local flat = math.sqrt((lx - mx) ^ 2 + (ly - ky) ^ 2)
			if flat < 1e-3 then
				vx, vy, flat = 0, -1, 0
			else
				vx, vy = (lx - mx) / flat, (ly - ky) / flat
			end
			lx, ly, lz = leave(mx, ky, lz, vx, vy, 0, flat)
		end
	end
	return px + rx * lx + fx * ly + ux * lz,
		py + ry * lx + fy * ly + uy * lz,
		pz + rz * lx + fz * ly + uz * lz
end

function Collision.framing_lens(ctx, x, y, z, near, backX, backY)
	return keep_out_of_body(ctx, ctx.px, ctx.py, ctx.pz, x, y, z, near + 0.13, backX, backY)
end

-- A blend or a late camera adjustment can cross the mesh even when both
-- endpoints were clear.
function Collision.clear_lens(ctx, x: number, y: number, z: number, near: number): (number, number, number)
	if s.lens_limit then
		z = math.min(z, s.lens_limit)
	end
	return keep_out_of_body(ctx, ctx.px, ctx.py, ctx.pz, x, y, z, near + 0.13)
end

function Collision.clear_drone()
	s.bridge_height = nil
	s.drone_over = false
	s.bridge_lag = 0.0
	s.bridge_lock = false
	s.bridge_clear = 0.0
	s.bridge_clear_t = 0.0
	s.bridge_under = false
	s.bridge_seen = 0.0
	s.keep_under_h = nil
	s.tunnel_k = 0.0
	s.tunnel_since = nil
end

function Collision.tunnel(): number
	return s.tunnel_k or 0.0
end

-- 0..1: how far a drone is into its bridge or tunnel hold. It rises as a deck comes up
-- ahead and eases out after the span.
function Collision.drone_cover(): number
	return math.max(s.bridge_lag or 0.0, s.tunnel_k or 0.0)
end

function Collision.drone_ducking(): boolean
	return (s.tunnel_k or 0.0) > 0.04 or (s.bridge_lag or 0.0) > 0.04
end

function Collision.canopy(): number
	return s.canopy_k or 0.0
end

function Collision.canopy_busy(): boolean
	return (s.canopy_k or 0.0) > 0.02 or s.canopy_since ~= nil
end

local function canopy_hit(ray): boolean
	return ray.dist ~= nil and (ray.kind == "tree" or ray.kind == "map" or ray.kind == "object") and clock - ray.at <= ANSWER_STALE
end

-- A high camera buried in trees slides to the clearer side of the road and looks back
-- at the car. When the canopy opens, the shot eases home.
function Collision.canopy_dodge(dt: number, ctx, cfg, ax: number, ay: number, az: number, wx: number, wy: number, wz: number, hx: number, hy: number): (number, number, number)
	if not cfg.cam_collision then
		s.canopy_k = approach(s.canopy_k or 0.0, 0.0, 1.2, dt)
		return 0.0, 0.0, s.canopy_k
	end
	clock = ctx.clock
	s.chase = false
	note_own(ctx, ax, ay, az)
	local ignore = own_ignore(ctx)
	local hlen = math.sqrt(hx * hx + hy * hy)
	if hlen < 1e-4 then
		hx, hy = 0.0, 1.0
	else
		hx, hy = hx / hlen, hy / hlen
	end
	local rx, ry = hy, -hx
	local fx, fy, fz = ax, ay, az + 0.9
	if poll(s.canopy) then
		-- keep the last canopy answer
	end
	aim(s.canopy, wx, wy, wz, fx, fy, fz, 0, ignore)
	local side = 7.2
	local lx, ly = wx - rx * side, wy - ry * side
	local rxp, ryp = wx + rx * side, wy + ry * side
	aim(s.canopy_l, lx, ly, wz, fx, fy, fz, 0, ignore)
	aim(s.canopy_r, rxp, ryp, wz, fx, fy, fz, 0, ignore)
	poll(s.canopy_l)
	poll(s.canopy_r)
	-- Buried means the first canopy hit is right on the lens, not a trunk far ahead.
	local buried = canopy_hit(s.canopy) and (s.canopy.dist :: number) < 2.8 and s.sight_len == nil
	if buried then
		s.canopy_clear_since = nil
		s.canopy_since = s.canopy_since or clock
		if clock - (s.canopy_since :: number) >= 0.22 then
			local left_clear = not canopy_hit(s.canopy_l)
			local right_clear = not canopy_hit(s.canopy_r)
			if left_clear and not right_clear then
				s.canopy_side = -1.0
			elseif right_clear and not left_clear then
				s.canopy_side = 1.0
			elseif (s.canopy_l.dist or 99) > (s.canopy_r.dist or 99) + 0.4 then
				s.canopy_side = -1.0
			elseif (s.canopy_r.dist or 99) > (s.canopy_l.dist or 99) + 0.4 then
				s.canopy_side = 1.0
			end
		end
	else
		s.canopy_since = nil
		s.canopy_clear_since = s.canopy_clear_since or clock
	end
	local want = 0.0
	if buried and s.canopy_since ~= nil and clock - (s.canopy_since :: number) >= 0.22 then
		want = 1.0
	elseif (s.canopy_k or 0.0) > 0.02 and (s.canopy_clear_since == nil or clock - (s.canopy_clear_since :: number) < 0.45) then
		want = 1.0
	end
	s.canopy_k = approach(s.canopy_k or 0.0, want, if want > (s.canopy_k or 0.0) then 1.35 else 1.05, dt)
	local k = s.canopy_k or 0.0
	return rx * side * (s.canopy_side or 1.0) * k, ry * side * (s.canopy_side or 1.0) * k, k
end

function Collision.bridge_lag(): number
	return s.bridge_lag or 0.0
end

-- Ease every shot under a bridge. Looks ahead so the height change starts before the car reaches the span.
-- keep_shot: a drone keeps its own height and only drops as far as the deck forces.
function Collision.guide_drone(dt: number, ctx, cfg, ax: number, ay: number, az: number, top: number, want_z: number, keep_shot: boolean?): number
	if not cfg.cam_collision then
		Collision.clear_drone()
		return want_z
	end
	clock = ctx.clock
	note_own(ctx, ax, ay, az)
	s.mask = if cfg.cam_probe_foliage == true then PROBE_ALL else PROBE_NO_FOLIAGE
	local ignore = own_ignore(ctx)
	local pivot_top = az + math.max(top, RIDER_HEAD) + PIVOT_UP
	local reach = math.max(pivot_top, want_z, az + TUNNEL_CLEAR) + CEILING_REACH
	local roof = az + top + 0.05
	if poll(s.ceil) then
		s.ceil_target = if s.ceil.dist ~= nil then s.ceil.oz + s.ceil.dist - az else s.ceil.ez - az
		if s.ceil.dist ~= nil then
			s.ceil_hit_at = clock
		end
		if s.ceil_target < s.ceil_up then
			s.ceil_up = s.ceil_target
			s.ceil_out_at = clock + OUT_HOLD
		end
	end
	if clock - s.ceil.at > ANSWER_STALE then
		s.ceil_target = reach - az
	end
	if s.ceil_target > s.ceil_up and clock >= s.ceil_out_at then
		s.ceil_up = approach(s.ceil_up, s.ceil_target, CEILING_RATE, dt)
	end
	aim(s.ceil, ax, ay, roof, ax, ay, math.max(reach, roof + 0.5), 0, ignore)
	local hx = if type(ctx.fx) == "number" then ctx.fx else 0.0
	local hy = if type(ctx.fy) == "number" then ctx.fy else 1.0
	local hlen = math.sqrt(hx * hx + hy * hy)
	if hlen < 1e-4 then
		hx, hy = 0.0, 1.0
	else
		hx, hy = hx / hlen, hy / hlen
	end
	scan_ahead(ctx, ax, ay, az, roof, reach, hx, hy, ignore)

	-- Use a live deck. A sign, lamp or traffic light is not cover. A ceiling reading
	-- that is still easing back to open sky must not keep the drone low after the bridge is gone.
	local live_ceil = s.ceil.dist ~= nil or clock - (s.ceil_hit_at or -math.huge) <= 0.45
	local live_ahead = ahead_live()
	local clear = cover_clear(live_ceil, live_ahead, top)
	local climb = climbing_onto(ax, ay, az, hx, hy)
	if climb then
		-- The look-ahead hit is the road the car is climbing onto. Keep the chase shot up.
		s.bridge_lock = false
		s.bridge_clear = 0.0
		s.bridge_clear_t = 0.0
		s.bridge_under = false
		s.bridge_seen = 0.0
	end
	local deck_now = clear < OPEN_SKY - 0.5 and not climb
	local speed = s.drive_speed or 0.0
	if deck_now then
		s.bridge_lock = true
		s.bridge_clear = 0.0
		s.bridge_clear_t = 0.0
		s.bridge_seen = s.look_ahead or BRIDGE_AHEAD_MIN
		if live_ceil and s.ceil_deck then
			s.bridge_under = true
		end
	elseif s.bridge_lock then
		s.bridge_clear = (s.bridge_clear or 0.0) + speed * dt
		s.bridge_clear_t = (s.bridge_clear_t or 0.0) + dt
		-- The far probe can leave a short deck while the car is still approaching.
		-- Hold through that blind stretch, then through the normal gap. Once the car
		-- has been under the deck, only the gap hold remains. Parked, a clear second
		-- is enough to climb back.
		local gap = s.bridge_gap or BRIDGE_GAP_MIN
		local need = if s.bridge_under then gap else gap + (s.bridge_seen or s.look_ahead or BRIDGE_AHEAD_MIN)
		if (s.bridge_clear or 0.0) >= need or (speed < 1.0 and (s.bridge_clear_t or 0.0) >= 1.0) then
			s.bridge_lock = false
			s.bridge_clear = 0.0
			s.bridge_clear_t = 0.0
			s.bridge_under = false
			s.bridge_seen = 0.0
		end
	end
	local held = deck_now or s.bridge_lock
	local want_h = want_z - az
	local goal = want_z
	s.drone_over = false
	local under = false
	if held then
		-- Every preset passes under a real deck. A tight gap still ducks, as low as the span allows.
		local helmet_h = helmet_height(top)
		local under_h = helmet_h
		if keep_shot then
			-- A drone stays on its own shot. It only drops when the deck is lower than
			-- the lens, and then just far enough to clear the underside.
			under_h = s.keep_under_h or OPEN_SKY
			if deck_now then
				under_h = clear - BRIDGE_UNDER
				if under_h < top + 0.20 then
					under_h = under_deck(0.0, top, clear)
				end
				under_h = math.max(under_h, 0.95)
				s.keep_under_h = under_h
			end
		elseif deck_now then
			-- Stay over the roof when the gap allows. A tighter span still ducks,
			-- and keep-out lifts the lens off the mesh.
			under_h = under_deck(0.0, top, clear)
			under_h = math.min(under_h, helmet_h)
			if under_h < 0.95 then
				under_h = 0.95
			end
		end
		if want_h > under_h then
			under = true
			goal = az + under_h
		elseif not keep_shot and not lean_box and clear > top + 0.22 and want_h < top + 0.20 then
			-- A shot inside the body still clears the roof when the span has room. A rider
			-- shot set down at the bars keeps that height.
			under = true
			goal = az + math.min(under_h, top + 0.20)
		elseif s.bridge_lock and not keep_shot then
			under = true
		end
	else
		s.keep_under_h = nil
	end
	-- A tunnel keeps a ceiling over the car and ahead. Drop just over the roof
	-- so the lens can still see the road through the bore.
	local ceil_hit = live_ceil and s.ceil_deck
	local ahead_hit = live_ahead and s.ahead_deck
	local enclosed = ceil_hit and ahead_hit and clear < TUNNEL_CLEAR
	if enclosed then
		s.tunnel_since = s.tunnel_since or clock
	elseif not s.bridge_lock then
		s.tunnel_since = nil
	end
	local tunnel_goal = 0.0
	if enclosed and clock - (s.tunnel_since or clock) >= TUNNEL_HOLD then
		tunnel_goal = 1.0
	elseif s.bridge_lock and s.tunnel_since ~= nil then
		tunnel_goal = 1.0
	end
	s.tunnel_k = approach(s.tunnel_k or 0.0, tunnel_goal, TUNNEL_RATE, dt)
	-- Chase shots stay on the live pose unless a deck or tunnel is actually lowering them.
	if not deck_now and not s.bridge_lock and (s.tunnel_k or 0.0) < 0.04 then
		-- Past the span, ease the bridge hold out. Dropping it in one frame snapped the
		-- camera back to its stand-off.
		s.bridge_lag = approach(s.bridge_lag or 0.0, 0.0, BRIDGE_LAG_OUT, dt)
		if s.bridge_lag < 0.02 then
			s.bridge_lag = 0.0
		end
		-- Finish easing the vertical offset even if the horizontal hold ended.
		-- Releasing a world-space Z here used to cut back down to the car.
		local h = s.bridge_height
		if h == nil or math.abs(h - want_h) < 0.01 then
			s.bridge_height = nil
			return want_z
		end
		s.bridge_height = approach(h, want_h, if want_h > h then BRIDGE_RISE * 2.0 else BRIDGE_DROP, dt)
		return az + s.bridge_height
	end
	if (s.tunnel_k or 0.0) > 0.04 then
		local roof_h = top + TUNNEL_ROOF
		local under_ceil = math.max(top + 0.55, clear - 0.45)
		local tunnel_h = math.min(roof_h, under_ceil)
		if keep_shot then
			-- A drone in a bore only stays under the ceiling. It keeps its own height otherwise.
			tunnel_h = math.max(top + 0.55, clear - 0.6)
		end
		if goal > az + tunnel_h then
			goal = goal + (az + tunnel_h - goal) * (s.tunnel_k or 0.0)
			under = true
		end
	end
	local lag_goal = if under then 1.0 else 0.0
	s.bridge_lag = approach(s.bridge_lag or 0.0, lag_goal, if lag_goal > (s.bridge_lag or 0.0) then BRIDGE_LAG_IN else BRIDGE_LAG_OUT, dt)
	local h = s.bridge_height or want_h
	local goal_h = goal - az
	local rate = if goal_h < h then BRIDGE_DROP else 1.55
	s.bridge_height = approach(h, goal_h, rate, dt)
	return az + s.bridge_height
end

-- Pull the drone to about one car space behind while the car runs under a bridge.
-- share: how much of that pull a shot takes. Drones take a small share and keep their stand-off.
function Collision.hold_bridge(wx: number, wy: number, ax: number, ay: number, hx: number, hy: number, length: number?, share: number?): (number, number)
	local k = (s.bridge_lag or 0.0) * (if type(share) == "number" then share else 1.0)
	if k < 0.02 then
		return wx, wy
	end
	local hlen = math.sqrt(hx * hx + hy * hy)
	if hlen < 1e-4 then
		return wx, wy
	end
	hx, hy = hx / hlen, hy / hlen
	local back = math.max(if type(length) == "number" then length else s.body_len, 3.2) + BRIDGE_STAND
	-- Only pull a far shot in. A shot already closer than a car space stays where it is.
	local along = (ax - wx) * hx + (ay - wy) * hy
	if along <= back then
		return wx, wy
	end
	-- Shorten the boom along the current look. Pulling toward the car's
	-- centreline here would steer a free-look shot back into a wall.
	local scale = 1 - k * (1 - back / along)
	return ax + (wx - ax) * scale, ay + (wy - ay) * scale
end

-- The sight ray can be blocked even when the engine reports a visible mesh.
function Collision.report_frame(row)
	row.obstruction = if s.hit_kind == "none" then "clear" else s.hit_kind
	row.blocked = s.hidden == true
	row.boom_pct = math.round(s.frac * 100)
	if s.ceil.dist ~= nil then
		row.ceiling_cm = math.round(s.ceil_up * 100)
	end
end

function Collision.status(): string
	local hit = if s.hit_kind == "none" or s.hit_kind == "clear" then "clear" else string.format("%s %.1f m", s.hit_kind, s.hit_dist)
	local ceiling = if s.ceil.dist ~= nil then string.format("%.1f m", s.ceil_up) else "none"
	return string.format(
		"boom %d%%, %s | rise %.1f m, lift %.1f m, ceiling %s | car %s%s | probes %d%s",
		math.floor(s.frac * 100 + 0.5),
		hit,
		s.rise_h,
		s.lift,
		ceiling,
		if s.hidden then "hidden" else "visible",
		if s.ground then ", on ground" else "",
		s.probes,
		if s.mask ~= PROBE_ALL then ", no foliage" else ""
	)
end

return Collision
