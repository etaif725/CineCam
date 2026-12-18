--!nonstrict
-- GPS route reader and turn detector.
--
-- There are 4 GPS slots: 0 is the player waypoint, 1..3 hold mission routes. The game does not
-- range-check the slot, so never pass anything outside 0..3.

local Config = require("vicecam_config")
local Route = {}

local REFRESH_SECONDS = 0.25
local MAX_POINTS = 400
local MISSION_SLOTS = { 1, 2, 3 }
local WAYPOINT_SLOT = 0
local MIN_POINT_GAP = 0.5
local SAMPLE_STEP = 2.0
local WINDOW_SAMPLES = 6 -- half window in samples: 6 x 2 m = 12 m each side, about 20 m of turn
local TURN_RAD = math.rad(35)
local UTURN_RAD = math.rad(150)
local PLATEAU_RAD = math.rad(3)
local LONG_CURVE = 30.0 -- metres of curved route above which a run is a sweeping curve or loop
local ENTRY_MARGIN = 6.0 -- metres into a curve's reported start at which it counts as begun
local KEEP_BEHIND = 8.0 -- metres a passed turn stays reported
local APEX_MIN_SIN = math.sin(math.rad(20)) -- approach and exit closer to parallel than this: no crossing
local APEX_MAX_SHIFT = 25.0 -- metres the crossing may sit from the turn point
-- The game plans a GPS route from the car, so a mission slot whose route passes further from
-- the car than this is left over from an earlier mission or belongs to something else.
local OFF_ROUTE_MAX = 40.0
local GPS_CLEAR_RANGE = 25.0 -- the game can retire the GPS before the last road node
local END_TOLERANCE = 6.0 -- ignore small changes to the same snapped destination
local finished = {} -- GPS slot -> destination that was still in the slot at arrival
Route.ARRIVAL_RANGE = 80.0
local FULL_RED = 16.0
local STOP_COLOR = { 0.95, 0.045, 0.045 }
local base_color = { 1, 1, 1 }

local idx_buf = buffer.create(4)
local out_buf = buffer.create(16)

local xs: { number } = {}
local ys: { number } = {}
local zs: { number } = {}
local cum: { number } = {}
local n = 0

local state = {
	source = nil :: string?, -- "mission" | "waypoint"
	slot = nil :: number?,
	count = 0,
	read = 0,
	complete = false,
	s = 0,
	remaining = math.huge,
	color = { 1, 1, 1 },
	turn = nil :: any,
	ignored = nil :: string?, -- a mission slot skipped as left over, for the status line
	timer = 0.0,
	version = 0, -- counts route reads, so the road band knows when the polyline changed
}

local function call_bool(name: string, sig: string, ...): boolean
	local ok, v = pcall(vise.native.call, name, sig, ...)
	return ok and v == true
end

local function finite(v: number): boolean
	return v - v == 0
end

local function wrap_pi(a: number): number
	return (a + math.pi) % (2 * math.pi) - math.pi
end

-- Number of points in a route the game is drawing in `slot`, or 0.
local function slot_points(slot: number): number
	if not call_bool("PATH::_HAS_ROUTE_IN_GPS_SLOT", "i32->b", slot) then
		return 0
	end
	if not call_bool("PATH::_GET_RENDER_ROUTE_IN_GPS_SLOT", "i32->b", slot) then
		return 0
	end
	local ok, count = pcall(vise.native.call, "PATH::_GET_POINTS_COUNT_OF_ROUTE_IN_GPS_SLOT", "i32->i32", slot)
	if ok and type(count) == "number" and count >= 2 then
		return count
	end
	return 0
end

local function read_point(slot: number, index: number)
	buffer.writei32(idx_buf, 0, index)
	local ok, got = pcall(vise.native.call, "PATH::_GET_POINT_OF_ROUTE_IN_GPS_SLOT", "i32,buf,buf->b", slot, idx_buf, out_buf)
	if not ok or got ~= true then
		return nil
	end
	local x, y, z = buffer.readf32(out_buf, 0), buffer.readf32(out_buf, 4), buffer.readf32(out_buf, 8)
	if not (finite(x) and finite(y) and finite(z)) or (x == 0 and y == 0 and z == 0) then
		return nil, nil, nil, true -- corrupt sample, but the next one may still be readable
	end
	return x, y, z
end

local function read_points(slot: number, count: number)
	n = 0
	-- A duplicate point is fine, but a capped or broken read has no reliable destination.
	state.complete = count <= MAX_POINTS
	local limit = math.min(count, MAX_POINTS)
	for i = 0, limit - 1 do
		local x, y, z, skip = read_point(slot, i)
		if x == nil then
			state.complete = false
			if skip then
				continue
			end
			break
		end
		if n > 0 then
			local dx, dy = x - xs[n], y - ys[n]
			if dx * dx + dy * dy < MIN_POINT_GAP * MIN_POINT_GAP then
				continue
			end
		end
		n += 1
		xs[n], ys[n], zs[n] = x, y, z
	end
	if n > 0 then
		cum[1] = 0
		for i = 2, n do
			local dx, dy = xs[i] - xs[i - 1], ys[i] - ys[i - 1]
			cum[i] = cum[i - 1] + math.sqrt(dx * dx + dy * dy)
		end
	end
	state.read = n
end

-- Point at distance s along the polyline (clamped to its ends).
local function point_at(s: number): (number, number, number)
	if s <= 0 then
		return xs[1], ys[1], zs[1]
	end
	if s >= cum[n] then
		return xs[n], ys[n], zs[n]
	end
	local lo, hi = 1, n
	while hi - lo > 1 do
		local mid = (lo + hi) // 2
		if cum[mid] <= s then
			lo = mid
		else
			hi = mid
		end
	end
	local seg = cum[hi] - cum[lo]
	local t = if seg > 1e-6 then (s - cum[lo]) / seg else 0
	return xs[lo] + (xs[hi] - xs[lo]) * t, ys[lo] + (ys[hi] - ys[lo]) * t, zs[lo] + (zs[hi] - zs[lo]) * t
end

local function direction(s_from: number, s_to: number): (number, number)
	local ax, ay = point_at(s_from)
	local bx, by = point_at(s_to)
	local dx, dy = bx - ax, by - ay
	local len = math.sqrt(dx * dx + dy * dy)
	if len < 1e-4 then
		return 0, 0
	end
	return dx / len, dy / len
end

local function find_turn(s0: number, show_distance: number)
	if n < 2 then
		return nil
	end
	local total = cum[n]
	local s_first = math.max(0, s0 - KEEP_BEHIND - WINDOW_SAMPLES * SAMPLE_STEP)
	local s_last = math.min(total, s0 + show_distance + (WINDOW_SAMPLES + 1) * SAMPLE_STEP)
	local count = math.floor((s_last - s_first) / SAMPLE_STEP) + 1
	if count < 2 * WINDOW_SAMPLES + 2 then
		return nil
	end

	-- Heading of each sample-to-sample piece, and whether it is long enough to trust.
	local heading = table.create(count - 1, 0)
	local valid = table.create(count - 1, false)
	local prev_x, prev_y = point_at(s_first)
	for k = 1, count - 1 do
		local x, y = point_at(s_first + k * SAMPLE_STEP)
		local dx, dy = x - prev_x, y - prev_y
		if dx * dx + dy * dy > 0.01 then
			heading[k] = math.atan2(dy, dx)
			valid[k] = true
		end
		prev_x, prev_y = x, y
	end

	-- Signed heading change between heading pieces k_from..k_to (left turns are positive).
	local function turned(k_from: number, k_to: number): number
		local acc = 0
		local last = nil
		for k = math.max(1, k_from), math.min(count - 1, k_to) do
			if valid[k] then
				if last ~= nil then
					acc += wrap_pi(heading[k] - last)
				end
				last = heading[k]
			end
		end
		return acc
	end

	-- Each sample's window change; a run of samples over the threshold is one curved section
	-- (a corner, or a whole loop ramp). The first run that is not already behind the car is
	-- the next turn.
	local accs = {}
	local run_start, run_end, best_acc = nil, nil, 0
	local function finished(): boolean
		-- The window starts reporting a curve about a window early and stops about a window
		-- late, so a run is behind the car once its end, less most of a window, is behind it.
		local s_end = s_first + ((run_end :: number) - 1) * SAMPLE_STEP
		return s_end - WINDOW_SAMPLES * SAMPLE_STEP * 0.75 < s0
	end
	for c = WINDOW_SAMPLES + 1, count - WINDOW_SAMPLES - 1 do
		local s_c = s_first + (c - 1) * SAMPLE_STEP
		if s_c > s0 + show_distance and run_start == nil then
			break
		end
		if s_c >= s0 - KEEP_BEHIND then
			local acc = turned(c - WINDOW_SAMPLES, c + WINDOW_SAMPLES - 1)
			accs[c] = acc
			if math.abs(acc) >= TURN_RAD then
				run_start = run_start or c
				run_end = c
				if math.abs(acc) > math.abs(best_acc) then
					best_acc = acc
				end
			elseif run_start ~= nil then
				if not finished() then
					break
				end
				run_start, run_end, best_acc = nil, nil, 0 -- a curve already driven: keep looking
			end
		end
	end
	if run_start == nil or finished() then
		return nil
	end

	local s_start = s_first + ((run_start :: number) - 1) * SAMPLE_STEP
	local s_end = s_first + ((run_end :: number) - 1) * SAMPLE_STEP
	local swing = turned((run_start :: number) - WINDOW_SAMPLES, (run_end :: number) + WINDOW_SAMPLES - 1)
	-- The run is about one window longer than the curve itself.
	local long_curve = (s_end - s_start) - WINDOW_SAMPLES * SAMPLE_STEP > LONG_CURVE

	local s_t
	if long_curve then
		-- A sweeping curve or loop: the arrows belong at its entry.
		s_t = s_start + WINDOW_SAMPLES * SAMPLE_STEP
	else
		-- A sharp corner gives a plateau of equal values as the window slides across it: the
		-- corner is the middle of the samples within a few degrees of the peak.
		local near_peak = math.abs(best_acc) - PLATEAU_RAD
		local first, last_c = nil, nil
		for c = run_start :: number, run_end :: number do
			if math.abs(accs[c]) >= near_peak then
				first = first or c
				last_c = c
			end
		end
		s_t = s_first + ((((first :: number) + (last_c :: number)) // 2) - 1) * SAMPLE_STEP
	end

	local tx, ty, tz = point_at(s_t)
	local ax, ay = direction(s_t - WINDOW_SAMPLES * SAMPLE_STEP, s_t - SAMPLE_STEP)
	local ex, ey = direction(s_end + SAMPLE_STEP, s_end + WINDOW_SAMPLES * SAMPLE_STEP)
	if ax == 0 and ay == 0 then
		return nil
	end

	-- The corner itself: where the approach line meets the exit line, the middle of the turn's
	-- angle. A sweeping curve, a U-turn or a far-off crossing keeps the turn point.
	local cx, cy = tx, ty
	if not long_curve then
		local inx, iny = point_at(s_t - WINDOW_SAMPLES * SAMPLE_STEP)
		local outx, outy = point_at(s_end + SAMPLE_STEP)
		local cross = ax * ey - ay * ex
		if math.abs(cross) > APEX_MIN_SIN then
			local dx, dy = outx - inx, outy - iny
			local t = (dx * ey - dy * ex) / cross
			local px, py = inx + ax * t, iny + ay * t
			if (px - tx) ^ 2 + (py - ty) ^ 2 < APEX_MAX_SHIFT * APEX_MAX_SHIFT then
				cx, cy = px, py
			end
		end
	end
	return {
		x = tx,
		y = ty,
		z = tz,
		cx = cx,
		cy = cy,
		ax = ax,
		ay = ay,
		ex = ex,
		ey = ey,
		side = if swing > 0 then "left" else "right",
		uturn = not long_curve and math.abs(swing) >= UTURN_RAD,
		angle = math.deg(swing),
		ahead = s_t - s0,
		-- The car is already in this curve: no arrows until it has driven out of it.
		in_progress = s0 >= s_start + ENTRY_MARGIN,
	}
end

local function clear()
	state.source = nil
	state.slot = nil
	state.count = 0
	state.read = 0
	state.complete = false
	state.s = 0
	state.remaining = math.huge
	state.turn = nil
	state.ignored = nil
	n = 0
end

-- A slot can outlive the route the minimap showed. Remember the destination, not
-- the start or point count: both can change as the car moves along an old route.
local function finish(slot_cleared: boolean)
	if not slot_cleared then
		finished[state.slot] = { xs[n], ys[n], zs[n] }
	end
	for _, slot in MISSION_SLOTS do
		if slot ~= state.slot then
			local count = slot_points(slot)
			if count > 0 then
				local x, y, z = read_point(slot, count - 1)
				finished[slot] = { x, y, z }
			end
		end
	end
	clear()
	state.ignored = "arrived"
	state.timer = 0
end

local function usable_points(slot: number): number
	local count = slot_points(slot)
	local old = finished[slot]
	if count == 0 then
		finished[slot] = nil
	elseif old ~= nil then
		local x, y, z = read_point(slot, count - 1)
		if x == nil then
			return 0
		end
		if old[1] == nil then
			finished[slot] = { x, y, z }
			return 0
		end
		if (x - old[1]) ^ 2 + (y - old[2]) ^ 2 + (z - old[3]) ^ 2 <= END_TOLERANCE ^ 2 then
			return 0
		end
		finished[slot] = nil
	end
	return count
end

local function refresh(ctx)
	state.timer = REFRESH_SECONDS

	-- The player's own waypoint wins, as on the minimap. A mission slot can hold a route the
	-- minimap does not draw while a waypoint is set, so it is only used without one.
	local slot, count, source = nil, 0, nil
	local ignored = nil
	local waypoint = call_bool("MAP::IS_WAYPOINT_ACTIVE", "->b")
	if not waypoint then
		finished[WAYPOINT_SLOT] = nil
	end
	if state.slot ~= nil and state.remaining <= GPS_CLEAR_RANGE then
		local lost_waypoint = state.slot == WAYPOINT_SLOT and not waypoint
		if lost_waypoint or slot_points(state.slot) == 0 then
			finish(true)
			return
		end
	end
	if waypoint then
		local c = usable_points(WAYPOINT_SLOT)
		if c > 0 then
			slot, count, source = WAYPOINT_SLOT, c, "waypoint"
			read_points(WAYPOINT_SLOT, c)
		end
	else
		for _, s in MISSION_SLOTS do
			local c = usable_points(s)
			if c > 0 then
				read_points(s, c)
				local _, off = Route.project(ctx.px, ctx.py, ctx.pz)
				if off <= OFF_ROUTE_MAX then
					slot, count, source = s, c, "mission"
					break
				end
				ignored = ignored or string.format("mission slot %d ignored, %s from the car", s, if off == math.huge then "no points" else string.format("%.0f m", off))
			end
		end
	end
	if slot == nil then
		clear()
		state.ignored = ignored or (if next(finished) then "arrived" else nil)
		return
	end

	state.source, state.slot, state.count, state.ignored = source, slot, count, nil
	state.version += 1
end

local function remaining(ctx, s: number, off: number): number
	if not state.complete or n < 2 or off >= 12 then
		return math.huge
	end
	local _, _, z = point_at(s)
	if math.abs(ctx.pz - z) >= 5 then
		return math.huge -- a different road level
	end
	return cum[n] - s
end

local function reached_end(ctx): boolean
	local s, off = Route.project(ctx.px, ctx.py, ctx.pz)
	state.s = s
	state.remaining = remaining(ctx, s, off)
	if state.remaining <= 0.5 then
		finish(false)
		return true
	end
	return false
end

-- The game shares one highlight across all chevrons. Update it from the car's position
-- every frame, even between GPS reads, so the last turn and the band fade together.
function Route.tick(dt: number, ctx, cfg)
	if not ctx.in_vehicle or not (cfg.arrows_enabled or cfg.road_enabled) then
		clear()
		state.timer = 0
		return
	end
	-- Check the previous path before a refresh can replace it with a different
	-- slot on the very frame we reach the destination.
	local fresh = state.source == nil
	state.timer -= dt
	if state.timer <= 0 then
		if state.remaining <= Route.ARRIVAL_RANGE and reached_end(ctx) then
			return
		end
		refresh(ctx)
		if state.source == nil or reached_end(ctx) then
			return
		end
		state.turn = find_turn(state.s, cfg.show_distance)
	elseif fresh or reached_end(ctx) then
		return
	end
	-- Ease changes to the configured colour over time. The red blend follows distance
	-- directly so even a fast approach reaches full red before the last piece fades.
	local base = Config.color(if state.source == "mission" then "mission_color" else "waypoint_color")
	local t = math.clamp((Route.ARRIVAL_RANGE - state.remaining) / (Route.ARRIVAL_RANGE - FULL_RED), 0, 1)
	local red = t * t * (3 - 2 * t)
	local k = if fresh then 1 else 1 - math.exp(-6 * dt)
	for i = 1, 3 do
		base_color[i] += (base[i] - base_color[i]) * k
		state.color[i] = base_color[i] + (STOP_COLOR[i] - base_color[i]) * red
	end
end

function Route.current()
	return state
end

-- The polyline of the last read (0 when there is none).
function Route.length(): number
	return if n >= 2 then cum[n] else 0
end

-- Index of the last point at or before distance s.
local function index_at(s: number): number
	local lo, hi = 1, n
	while hi - lo > 1 do
		local mid = (lo + hi) // 2
		if cum[mid] <= s then
			lo = mid
		else
			hi = mid
		end
	end
	return lo
end

-- Distance along the route of the point nearest (x, y, z), and how far off the route it is.
-- With s_lo and s_hi only that stretch is searched, which keeps many lookups cheap.
function Route.project(x: number, y: number, z: number, s_lo: number?, s_hi: number?): (number, number)
	if n < 2 then
		return 0, math.huge
	end
	local first, last = 1, n - 1
	if s_lo ~= nil and s_hi ~= nil then
		first = index_at(math.max(0, s_lo))
		last = math.min(n - 1, index_at(math.max(0, s_hi)) + 1)
	end
	local best_d, best_s = math.huge, 0
	for i = first, last do
		local ax, ay = xs[i], ys[i]
		local dx, dy = xs[i + 1] - ax, ys[i + 1] - ay
		local len2 = dx * dx + dy * dy
		local t = 0
		if len2 > 1e-6 then
			t = math.clamp(((x - ax) * dx + (y - ay) * dy) / len2, 0, 1)
		end
		local qx, qy = ax + dx * t - x, ay + dy * t - y
		local qz = zs[i] + (zs[i + 1] - zs[i]) * t - z
		local d = qx * qx + qy * qy + qz * qz
		if d < best_d then
			best_d = d
			best_s = cum[i] + (cum[i + 1] - cum[i]) * t
		end
	end
	local px, py = point_at(best_s)
	return best_s, math.sqrt((px - x) ^ 2 + (py - y) ^ 2)
end

function Route.point_at(s: number): (number, number, number)
	return point_at(s)
end

-- Unit heading of the route around s (0, 0 where it has no length).
function Route.heading_at(s: number): (number, number)
	return direction(s - SAMPLE_STEP * 0.5, s + SAMPLE_STEP * 0.5)
end

function Route.status(): string
	if state.source == nil then
		return if state.ignored ~= nil then "no route (" .. state.ignored .. ")" else "no route"
	end
	local turn = if state.turn ~= nil and state.turn.in_progress then ", in a turn" else ""
	return string.format("%s (slot %d, %d/%d pts)%s", state.source, state.slot, state.read, state.count, turn)
end

return Route
