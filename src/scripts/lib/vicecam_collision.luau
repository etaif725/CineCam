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
-- Cars and people going past, the player's own vehicle and thin props (poles, signs, bins) do
-- not stop the camera. A probe that meets one carries on past it, so a wall behind still counts.
-- The camera module turns the lens afterwards, so the car keeps its place in the frame.
--
-- Natives (verified on 1.0.2.1):
--   SHAPETEST::START_SHAPE_TEST_LOS_PROBE  "v3,v3,i32,h,i32->i32"  start, end, flags, ignore entity, options
--   SHAPETEST::GET_SHAPE_TEST_RESULT       "i32,buf,buf,buf,buf,b->u32"
--     int* hit, Vector3* end, Vector3* normal, Entity* hit entity, filter flag. Status 2 is done.
--   ENTITY::GET_ENTITY_TYPE "h->u32" (1 ped, 2 vehicle, 3 object)
--   ENTITY::_GET_ENTITY_LOCAL_BOUNDING_BOX "h,buf,buf->"
--   MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD "v3,buf,buf->b"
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
local KIND_CACHE = 64
local NO_ENTITY = string.rep("\0", 16)

local RIDER_HEAD = 1.7 -- metres above a vehicle's origin a seated rider's head reaches
local PIVOT_UP = 0.65
local FOCUS_UP = 0.6 -- the car's middle, as a share of its height over the origin
local CEILING_GAP = 0.3
local CEILING_REACH = 1.0 -- metres the ceiling probe looks past the highest spot the camera wants
local MARGIN = 0.55 -- metres kept between the camera and a wall
local LOOKAHEAD = 0.9 -- metres past the camera the boom looks, so a wall is caught early
local FAN = 0.25
local FAN_DIRS = { { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
local MIN_BOOM = 2.0 -- metres from the pivot: closer than this, the camera rises over the car
local RISE_RATE = 8.0
local OUT_RATE = 2.5
-- High speed makes a wall arrive sooner, and an instant pull-in feels like a snap.
-- Ease that move, and look farther ahead so the camera still clears the wall.
local FAST_SPEED = 28.0 -- m/s, about 60 mph
local IN_RATE_SLOW = 16.0
local IN_RATE_FAST = 7.0
local WARN_TIME = 0.08 -- seconds of travel the boom looks ahead, so the ease can start
local WARN_LEAD = 2.4 -- metres of early pull, kept short so the boom does not collapse onto the car
local OUT_HOLD = 0.25 -- seconds the way must stay clear before the camera eases back out
local CEILING_RATE = 2.0
local LIFT_MAX = 3.0
local LIFT_RATE = 2.5
local LIFT_DROP = 1.0
local LIFT_STEP = 0.6 -- how far below the camera the "can it come down" probe looks
local LIFT_HOLD = 0.4
local VIS_GAP = 0.3
local GROUND_CLEAR = 0.3
local BODY_GAP = 0.28 -- metres kept between the camera and the car's own body

local hit_buf, end_buf, normal_buf, ent_buf = buffer.create(16), buffer.create(16), buffer.create(16), buffer.create(16)
local box_lo, box_hi = buffer.create(16), buffer.create(16)
local ground_z, ground_n = buffer.create(16), buffer.create(16)

local clock = 0.0
local own: string? = nil
local keep_out_of_body: (any, number, number, number, number, number, number) -> (number, number, number)
-- Local car box, refreshed when the vehicle changes.
local body = { veh = nil :: string?, lo = { -1.0, -2.3, -0.5 }, hi = { 1.0, 2.3, 1.5 } }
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
	}
end

local s = {
	boom = {} :: { any },
	ceil = new_ray(false),
	rise = new_ray(false),
	vis = new_ray(true),
	vis_low = new_ray(true),
	mask = PROBE_ALL,
	frac = 1.0, -- share of the boom the camera uses
	out_at = -math.huge,
	rise_h = 0.0, -- metres the camera rises over the car when there is no room behind it
	rise_frac = 1.0,
	rise_out_at = -math.huge,
	ceil_up = 40.0, -- metres from the origin to the ceiling over the car (or as far as was looked)
	ceil_target = 40.0,
	ceil_out_at = -math.huge,
	lift = 0.0, -- metres added to the wanted spot while the car is hidden
	hidden = false,
	low_clear = false,
	low_since = nil :: number?,
	ground = false, -- the ground under the camera pushed it up this tick
	fx = 0.0, fy = 0.0, fz = 0.0,
	probes = 0,
	hit_kind = "none",
	hit_dist = 0.0,
}
for _ = 1, #FAN_DIRS do
	table.insert(s.boom, new_ray(false))
end

-- What a hit entity is to the camera: "map" and "object" stop it. "own", "ped", "traffic" and
-- "prop" (a thin object) are passed through.
local function classify(ent: string): string
	if not vise.native.handle_valid(ent) then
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
			local across = math.max(w, d)
			if across - across == 0 and across > 0.01 and across < THIN_PROP then
				kind = "prop"
			end
		end
	end
	if kind_count >= KIND_CACHE then
		table.clear(kinds)
		kind_count = 0
	end
	kinds[ent] = kind
	kind_count += 1
	return kind
end

local function launch(ray, sx: number, sy: number, sz: number, ignore: string): boolean
	local ok, handle = call("SHAPETEST::START_SHAPE_TEST_LOS_PROBE", "v3,v3,i32,h,i32->i32", sx, sy, sz, ray.ex, ray.ey, ray.ez, s.mask, ignore, PROBE_OPTIONS)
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
	if ray.handle ~= nil then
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

-- Collects a probe's answer. A hit on something the camera passes through starts the ray again
-- from that spot, ignoring it. True when the ray has a new answer.
local function poll(ray): boolean
	if ray.handle == nil then
		return false
	end
	buffer.fill(ent_buf, 0, 0)
	local ok, status = call("SHAPETEST::GET_SHAPE_TEST_RESULT", "i32,buf,buf,buf,buf,b->u32", ray.handle, hit_buf, end_buf, normal_buf, ent_buf, false)
	if ok and status == 2 then
		ray.handle = nil
		if buffer.readi32(hit_buf, 0) == 0 then
			settle(ray, nil, "clear")
			return true
		end
		local hx, hy, hz = buffer.readf32(end_buf, 0), buffer.readf32(end_buf, 4), buffer.readf32(end_buf, 8)
		if not (hx - hx == 0 and hy - hy == 0 and hz - hz == 0) then
			settle(ray, nil, "clear")
			return true
		end
		local ent = buffer.readstring(ent_buf, 0, 16)
		local kind = classify(ent)
		local passes = kind == "ped" or kind == "traffic" or kind == "prop" or (kind == "own" and not ray.stop_at_own)
		if not passes then
			settle(ray, math.sqrt((hx - ray.ox) ^ 2 + (hy - ray.oy) ^ 2 + (hz - ray.oz) ^ 2), kind)
			return true
		end
		if ray.restarts < MAX_RESTARTS and launch(ray, hx, hy, hz, ent) then
			ray.restarts += 1
			return false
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
	for _, ray in s.boom do
		ray.handle, ray.dist = nil, nil
	end
	for _, ray in { s.ceil, s.rise, s.vis, s.vis_low } do
		ray.handle, ray.dist = nil, nil
	end
end

function Collision.reset()
	drop_rays()
	s.frac, s.out_at = 1, -math.huge
	s.rise_h, s.rise_frac, s.rise_out_at = 0, 1, -math.huge
	s.ceil_up, s.ceil_target, s.ceil_out_at = 40, 40, -math.huge
	s.lift, s.hidden, s.low_clear, s.low_since = 0, false, false, nil
	s.ground = false
	s.hit_kind, s.hit_dist = "none", 0
	own = nil
	body.veh = nil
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

-- Where the camera goes for a shot that wants (wx, wy, wz). ax, ay, az: the car position the
-- camera follows. top: metres from the origin to the roof.
function Collision.solve(dt: number, ctx, cfg, ax: number, ay: number, az: number, top: number, wx: number, wy: number, wz: number): (number, number, number)
	clock = ctx.clock
	s.fx, s.fy, s.fz = ax, ay, az + Collision.focus_height(top)
	if not cfg.cam_collision then
		Collision.reset()
		return wx, wy, wz
	end
	if ctx.veh ~= own then
		own = ctx.veh
		table.clear(kinds)
		kind_count = 0
	end
	s.mask = if cfg.cam_probe_foliage == false then PROBE_NO_FOLIAGE else PROBE_ALL
	local speed = 0.0
	if ctx.veh ~= nil then
		local ok_speed, got = call("ENTITY::GET_ENTITY_SPEED", "h->f32", ctx.veh)
		if ok_speed and type(got) == "number" then
			speed = math.abs(got)
		end
	end
	local fast = math.clamp(speed / FAST_SPEED, 0, 1)
	local in_rate = IN_RATE_SLOW + (IN_RATE_FAST - IN_RATE_SLOW) * fast
	local ignore = ctx.ped or NO_ENTITY
	local fx, fy, fz = s.fx, s.fy, s.fz

	-- Ceiling: straight up from the roof to above the highest spot the camera wants.
	local pivot_top = az + math.max(top, RIDER_HEAD) + PIVOT_UP
	local reach = math.max(pivot_top, wz + s.lift) + CEILING_REACH
	local roof = az + top + 0.05
	if poll(s.ceil) then
		s.ceil_target = if s.ceil.dist ~= nil then s.ceil.oz + s.ceil.dist - az else s.ceil.ez - az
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
	local under = az + s.ceil_up - CEILING_GAP
	local px, py, pz = ax, ay, math.clamp(under, fz, pivot_top)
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
		local lead = math.min(WARN_LEAD, speed * WARN_TIME)
		local look = (LOOKAHEAD + lead) * math.clamp(1 + uz, 0.3, 1)
		local ex, ey, ez = px + ux * (len + look), py + uy * (len + look), pz + uz * (len + look)
		local target = 1
		local soft = 1
		for i, ray in s.boom do
			poll(ray)
			local f = clear_frac(ray)
			if f < target then
				target = f
				s.hit_kind, s.hit_dist = ray.kind, ray.dist or 0
			end
			local warned = warn_frac(ray, lead)
			if warned < soft then
				soft = warned
			end
			local o = FAN_DIRS[i]
			local ox, oy, oz = (rx * o[1] + vx * o[2]) * FAN, (ry * o[1] + vy * o[2]) * FAN, (rz * o[1] + vz * o[2]) * FAN
			aim(ray, px, py, pz, ex + ox, ey + oy, ez + oz, len, ignore)
		end
		if target >= 1 then
			s.hit_kind = "none"
		end
		-- Slow and parked: pull in at once, or the camera sits in the wall for several frames.
		-- At speed, ease toward the earlier warning, then never stay past the wall.
		if fast < 0.08 then
			if target < s.frac then
				s.frac = target
				s.out_at = clock + OUT_HOLD
			elseif target > s.frac and clock >= s.out_at then
				s.frac = approach(s.frac, target, OUT_RATE, dt)
			end
		else
			-- Soft only starts the pull while the wall is still past the camera.
			-- Once the wall is in the boom, ease toward the real limit, not past it.
			local goal = if target < 1 then target else soft
			if goal < s.frac then
				s.frac = approach(s.frac, goal, in_rate, dt)
				s.out_at = clock + OUT_HOLD
			elseif target > s.frac and clock >= s.out_at then
				s.frac = approach(s.frac, target, OUT_RATE * (1 - 0.45 * fast), dt)
			end
			if s.frac > target then
				s.frac = target
			end
		end
		cx, cy, cz = px + dx * s.frac, py + dy * s.frac, pz + dz * s.frac

		-- No room behind the car: rise over it, so the camera keeps its distance from the car.
		local room = math.min(MIN_BOOM, len)
		local l = s.frac * len
		local want_rise = if l < room then math.sqrt(room * room - l * l) else 0
		local rise_rate = RISE_RATE * (1 - 0.5 * fast)
		if want_rise > s.rise_h then
			s.rise_h = approach(s.rise_h, want_rise, rise_rate, dt)
		elseif fast < 0.08 then
			s.rise_h = want_rise
		else
			s.rise_h = approach(s.rise_h, want_rise, rise_rate, dt)
		end
		if s.rise_h > 0.01 then
			local rdx, rdy, rdz = cx - px, cy - py, cz + s.rise_h - pz
			local rlen = math.sqrt(rdx * rdx + rdy * rdy + rdz * rdz)
			if rlen > 0.05 then
				poll(s.rise)
				local f = clear_frac(s.rise)
				if fast < 0.08 then
					if f < s.rise_frac then
						s.rise_frac = f
						s.rise_out_at = clock + OUT_HOLD
					elseif f > s.rise_frac and clock >= s.rise_out_at then
						s.rise_frac = approach(s.rise_frac, f, OUT_RATE, dt)
					end
				else
					local warned = warn_frac(s.rise, lead)
					local goal = if f < 1 then f else warned
					if goal < s.rise_frac then
						s.rise_frac = approach(s.rise_frac, goal, in_rate, dt)
						s.rise_out_at = clock + OUT_HOLD
					elseif f > s.rise_frac and clock >= s.rise_out_at then
						s.rise_frac = approach(s.rise_frac, f, OUT_RATE * (1 - 0.45 * fast), dt)
					end
					if s.rise_frac > f then
						s.rise_frac = f
					end
				end
				local k = (rlen + LOOKAHEAD + lead) / rlen
				aim(s.rise, px, py, pz, px + rdx * k, py + rdy * k, pz + rdz * k, rlen, ignore)
				cx, cy, cz = px + rdx * s.rise_frac, py + rdy * s.rise_frac, pz + rdz * s.rise_frac
			end
		else
			s.rise_frac = 1
		end
	end

	-- Ground: never below the surface under the camera. Looked up from the pivot, which is
	-- already under any ceiling.
	s.ground = false
	buffer.fill(ground_z, 0, 0)
	local ok_g, found = call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD", "v3,buf,buf->b", cx, cy, pz, ground_z, ground_n)
	if ok_g and found == true then
		local g = buffer.readf32(ground_z, 0)
		if g - g == 0 and g ~= 0 and g < pz and cz < g + GROUND_CLEAR then
			cz = g + GROUND_CLEAR
			s.ground = true
		end
	end

	-- Visibility: a probe from the camera to the car. Something solid in between lifts the
	-- wanted spot. A second probe, a little lower, says when it may come back down.
	if poll(s.vis) then
		s.hidden = blocked(s.vis)
	end
	if poll(s.vis_low) then
		s.low_clear = not blocked(s.vis_low)
	end
	if s.hidden then
		s.lift = math.min(LIFT_MAX, s.lift + LIFT_RATE * (1 - 0.4 * fast) * dt)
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
	aim(s.vis, cx, cy, cz, fx, fy, fz, 0, ignore)
	if s.lift > 0 then
		aim(s.vis_low, cx, cy, cz - math.min(s.lift, LIFT_STEP), fx, fy, fz, 0, ignore)
	else
		s.low_clear = false
	end
	-- Vanilla keeps the camera outside the car. Collision used to ignore the body, so a
	-- wall could shove the lens into the mesh and the car would vanish in chunks.
	cx, cy, cz = keep_out_of_body(ctx, ax, ay, az, cx, cy, cz)
	return cx, cy, cz
end

local function read_body(veh: string?)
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
			if wide > 0.3 and wide < 8 and long > 0.4 and long < 30 and tall > 0.3 and tall < 8 then
				body.lo, body.hi = lo, hi
				return
			end
		end
	end
end

keep_out_of_body = function(ctx, ax: number, ay: number, az: number, cx: number, cy: number, cz: number): (number, number, number)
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
	local rx, ry = hy, -hx
	local ux = ry * fz
	local uy = -rx * fz
	local uz = rx * hy - ry * hx
	local ulen = math.sqrt(ux * ux + uy * uy + uz * uz)
	if ulen < 1e-4 then
		ux, uy, uz = 0, 0, 1
	else
		ux, uy, uz = ux / ulen, uy / ulen, uz / ulen
	end
	local dx, dy, dz = cx - px, cy - py, cz - pz
	local lx = dx * rx + dy * ry
	local ly = dx * fx + dy * fy + dz * fz
	local lz = dx * ux + dy * uy + dz * uz
	local lo, hi = body.lo, body.hi
	-- Only the real body counts. The gap is the place the camera is moved to, not a
	-- shell that keeps shoving a camera that is already outside.
	local inside = lx > lo[1] and lx < hi[1] and ly > lo[2] and ly < hi[2] and lz > lo[3] and lz < hi[3]
	if not inside then
		return cx, cy, cz
	end
	-- Leave through the nearest face. A bump that lifts the roof into the lens should
	-- raise the camera, not shove it through the car.
	local to_left = lx - (lo[1] - BODY_GAP)
	local to_right = (hi[1] + BODY_GAP) - lx
	local to_back = ly - (lo[2] - BODY_GAP)
	local to_front = (hi[2] + BODY_GAP) - ly
	local to_top = (hi[3] + BODY_GAP) - lz
	local best = math.min(to_left, to_right, to_back, to_front, to_top)
	if best == to_top then
		lz = hi[3] + BODY_GAP
	elseif best == to_back then
		ly = lo[2] - BODY_GAP
	elseif best == to_front then
		ly = hi[2] + BODY_GAP
	elseif best == to_left then
		lx = lo[1] - BODY_GAP
	else
		lx = hi[1] + BODY_GAP
	end
	local ox = px + rx * lx + fx * ly + ux * lz
	local oy = py + ry * lx + fy * ly + uy * lz
	local oz = pz + fz * ly + uz * lz
	local moved = math.sqrt((ox - cx) ^ 2 + (oy - cy) ^ 2 + (oz - cz) ^ 2)
	if moved > 2.5 then
		return cx, cy, cz
	end
	return ox, oy, oz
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
