--!nonstrict
-- GPS route reader and turn detector.
--
-- There are 4 GPS slots: 0 is the player waypoint, 1..3 hold mission routes. The game does not
-- range-check the slot, so never pass anything outside 0..3.

local Config = require("cinecam_config")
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
local LEVEL_GAP = 5.0
local MATCH_RANGE = 8.0
local BRANCH_GAP = 12.0 -- adjacent segments of a bend count as the same branch
local PREVIEW_SECONDS = 8.0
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
local destination, snapshot, bend = nil, nil, nil
local last_s, last_vehicle, last_clock = nil, nil, nil
local last_x, last_y, last_z = 0, 0, 0
local still = 0
local launch_time = 0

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
	return type(v) == "number" and v - v == 0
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
	if ok and finite(count) and count >= 2 and count <= 2147483647 and count % 1 == 0 then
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
	destination = nil
	-- A capped prefix can predict bends, but never establishes distance to arrival.
	local intact = true
	local limit = math.min(count, MAX_POINTS)
	for i = 0, limit - 1 do
		local x, y, z, skip = read_point(slot, i)
		if x == nil then
			intact = false
			if skip then
				continue
			end
			break
		end
		if i == count - 1 and intact then
			destination = table.freeze({ x = x, y = y, z = z })
		end
		if n > 0 then
			local dx, dy = x - xs[n], y - ys[n]
			if dx * dx + dy * dy < MIN_POINT_GAP * MIN_POINT_GAP then
				if math.abs(z - zs[n]) >= LEVEL_GAP then
					intact, destination = false, nil
				end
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
	if intact and n >= 2 and count > MAX_POINTS then
		local x, y, z = read_point(slot, count - 1)
		if x ~= nil then
			destination = table.freeze({ x = x, y = y, z = z })
		end
	end
	state.complete = intact and n >= 2 and count <= MAX_POINTS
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
	local uturn = not long_curve and math.abs(swing) >= UTURN_RAD
	-- A reversal's apex lies between the two arms. Projecting the exit
	-- from that midpoint can sample a median instead of the return lane.
	local exitX,exitY
	if uturn then
		exitX,exitY = point_at(s_end + SAMPLE_STEP)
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
		uturn = uturn,
		exitX = exitX,
		exitY = exitY,
		long = long_curve,
		angle = math.deg(swing),
		ahead = s_t - s0,
		entry = s_t,
		start = s_start + ENTRY_MARGIN,
		finish = s_end - WINDOW_SAMPLES * SAMPLE_STEP * 0.75,
		-- The car is already in this curve: no arrows until it has driven out of it.
		in_progress = s0 >= s_start + ENTRY_MARGIN,
	}
end

local function clear()
	destination, snapshot, bend, last_s = nil, nil, nil, nil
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

-- A scene can keep the frame loop out of the route reader for seconds.
-- Don't let the next frame use a cached route or direction from before it.
function Route.reset()
	clear()
	state.timer, still, launch_time = 0, 0, 0
	last_vehicle, last_clock = nil, nil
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
	bend, state.turn = nil, nil

	-- The player's own waypoint wins, as on the minimap. A mission slot can hold a route the
	-- minimap does not draw while a waypoint is set, so it is only used without one.
	local slot, count, source = nil, 0, nil
	local ignored = nil
	local ok, waypoint = pcall(vise.native.call, "MAP::IS_WAYPOINT_ACTIVE", "->b")
	if not ok or type(waypoint) ~= "boolean" then
		clear()
		return
	end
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
				ignored = ignored or string.format("mission slot %d ignored, %s from the car", s, if off == math.huge then "no points" else Config.format_distance(off))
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

-- Rebase progress when the game trims the start of the route. Even with the
-- same destination, a reroute must still pass through the old matched point.
local function reread(ctx)
	local slot, goal, s, complete = state.slot, destination, last_s, state.complete
	last_s = nil
	if s == nil or goal == nil then
		refresh(ctx)
		return
	end
	local x, y, z = point_at(s)
	local back = cum[n] - s
	refresh(ctx)
	if state.slot ~= slot or destination == nil or n < 2
		or (goal.x - destination.x)^2 + (goal.y - destination.y)^2 + (goal.z - destination.z)^2 > END_TOLERANCE^2
	then
		return
	end
	local anchor = if complete and state.complete then cum[n] - back else s
	if anchor >= -END_TOLERANCE and anchor <= cum[n] then
		local ax, ay, az = point_at(anchor)
		if (ax - x)^2 + (ay - y)^2 + (az - z)^2 <= END_TOLERANCE^2 and math.abs(az - z) < LEVEL_GAP then
			last_s = anchor
		end
	end
end

local function segment(i: number, x: number, y: number, z: number)
	local ax, ay = xs[i], ys[i]
	local dx, dy = xs[i + 1] - ax, ys[i + 1] - ay
	local t = math.clamp(((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy), 0, 1)
	local qx, qy = ax + dx * t - x, ay + dy * t - y
	local qz = zs[i] + (zs[i + 1] - zs[i]) * t - z
	local len = cum[i + 1] - cum[i]
	return cum[i] + len * t, qx * qx + qy * qy, qz, dx, dy, len
end

-- Only the player's match has memory. Keep arbitrary band lookups geometric.
-- Direction can offset about one lane of lateral error. A jump to a distant
-- part of the polyline must also beat the current branch by a clear margin.
local function match(ctx)
	local m = ctx.motion
	-- Motion deliberately drops directional confidence in a queue. A sustained
	-- stop still has a position, but no usable travel direction or turn time.
	local launching = launch_time > 0 and last_s ~= nil and m and m.confident == false
	local valid = type(m) == "table" and finite(m.speed) and m.speed >= 0
		and finite(m.vx) and finite(m.vy) and finite(ctx.fx) and finite(ctx.fy)
		and (m.confident == true or launching or (m.confident == false and still >= 0.2 and m.speed == 0 and m.vx == 0 and m.vy == 0))
	local speed = if valid then m.speed else 0
	local vx, vy, weight = 0, 0, 0
	if speed >= 1 then
		local len = math.sqrt(m.vx * m.vx + m.vy * m.vy)
		local f = math.sqrt(ctx.fx * ctx.fx + ctx.fy * ctx.fy)
		if len < 0.5 or f < 0.01 then
			valid = false
		else
			vx, vy = m.vx / len, m.vy / len
			local forward = (vx * ctx.fx + vy * ctx.fy) / f
			valid = forward > 0.65 -- backing up or sliding: use proximity and history only
			if valid then
				weight = 20 * math.clamp((speed - 1) / 4, 0, 1) * math.clamp((forward - 0.65) / 0.25, 0, 1)
			end
		end
	end
	local best, s, off2, level, alignment = math.huge, 0, math.huge, false, 0
	for i = 1, n - 1 do
		local along, d2, dz, dx, dy, len = segment(i, ctx.px, ctx.py, ctx.pz)
		local same_level = math.abs(dz) < LEVEL_GAP
		local cost = d2 + dz * dz + (if same_level then 0 else MATCH_RANGE^2)
		if cost >= best then
			continue
		end
		local dot = (vx * dx + vy * dy) / len
		cost += weight * math.max(0, 0.95 - dot)
		if last_s ~= nil and math.abs(along - last_s) > BRANCH_GAP then
			cost += 25
		end
		if cost < best then
			best, s, off2, level, alignment = cost, along, d2, same_level, dot
		end
	end
	state.s = s
	state.remaining = if level and state.complete and off2 < 12^2 then cum[n] - s else math.huge
	local close = level and off2 < MATCH_RANGE^2 and destination ~= nil
	-- At launch, a confirmed stationary match bridges the two displacement
	-- samples needed to recover heading. Never authorize a new branch here.
	if launching and math.abs(s - last_s) > 4 then valid = false end
	last_s = if close then s else nil
	local aligned = speed < 1 or alignment > 0.5
	if close and aligned and speed >= 1 then
		-- An ignored turn can still project onto the endpoint of the approach.
		local x, y = point_at(s)
		aligned = (ctx.px - x) * vx + (ctx.py - y) * vy < 2
	end
	local mismatch = if not level then "level" elseif not close then "offset"
		elseif not valid then "motion" elseif not aligned then "heading" else nil
	return mismatch == nil, speed, mismatch
end

local function reached_end(ctx): boolean
	-- Keep the last metres available until the trip confirms an actual
	-- stop. Removing the waypoint still invalidates it in refresh().
	if ctx.autodrive then return false end
	if state.remaining <= 0.5 then
		finish(false)
		return true
	end
	return false
end

local function publish(ctx, confident: boolean, speed: number, scan: boolean, mismatch: string?)
	local horizon = math.clamp(speed * PREVIEW_SECONDS, 90, 600)
	if scan or (bend ~= nil and state.s > bend.finish) then
		-- Include the end of a turn near the horizon, independently of arrow range.
		bend = find_turn(state.s, horizon + 40)
	end
	local turn = nil
	if confident and bend ~= nil and bend.entry - state.s <= horizon then
		turn = table.clone(bend)
		turn.ahead = math.max(0, bend.entry - state.s)
		turn.in_progress = state.s >= bend.start
		turn.eta = if speed >= 1 then turn.ahead / speed else math.huge
		table.freeze(turn)
	end
	-- An uncertain branch cannot predict turns. The native can still drive to
	-- the verified waypoint. Keep its estimate separate from camera guidance.
	local fallbackRemaining = nil
	if not confident and state.complete and destination then
		local dx, dy, dz = ctx.px - destination.x, ctx.py - destination.y, ctx.pz - destination.z
		-- A loop can pass the destination early. Conversely, a car well off
		-- the road can project onto the last node while still far from it.
		fallbackRemaining = math.max(cum[n] - state.s, math.sqrt(dx * dx + dy * dy + dz * dz))
	end
	-- A full, intact prefix and a separately read final node are enough
	-- for navigation. Never let the last cached sample stand in for arrival.
	local prefixRemaining, estimate
	if state.count > MAX_POINTS and destination and n >= 2 then
		prefixRemaining = cum[n] - state.s
		local dx,dy = destination.x-xs[n],destination.y-ys[n]
		local direct = math.sqrt((ctx.px-destination.x)^2 + (ctx.py-destination.y)^2)
		estimate = math.max(36, direct, prefixRemaining + math.sqrt(dx*dx+dy*dy))
	end
	snapshot = table.freeze({
		source = state.source, slot = state.slot, destination = destination, complete = state.complete,
		prefixRemaining = prefixRemaining, driveEstimate = estimate,
		age = REFRESH_SECONDS - state.timer, fresh = destination ~= nil and n >= 2,
		confident = confident, progress = state.s, remaining = if confident then state.remaining else math.huge,
		fallbackRemaining = fallbackRemaining, mismatch = mismatch,
		turn = turn,
	})
end

function Route.preview()
	return snapshot
end

-- Start can be pressed between a waypoint change and the next overlay
-- refresh. Refresh on the next shared tick, without a second GPS reader.
function Route.requestRefresh()
	state.timer = 0
end

-- Auto Drive only. Walk the matched branch by road distance, never a
-- straight ray from the nose or a second read of the live GPS slot.
local PLAN_STEP = 7.62 -- 25 ft
function Route.drivePlan(preview, speed, profile)
	if not preview or preview ~= snapshot or not preview.confident or not (preview.complete or preview.prefixRemaining)
		or not preview.fresh or preview.age > 0.5 then return nil end
	local s = preview.progress
	-- Allow for acceleration during the motion filter's response time.
	-- Reserve that extra stopping distance once for the whole approach.
	local brakingSpeed = speed + (profile.pull or 0)*0.2
	local braking = brakingSpeed^2 / (2 * profile.brake)
	local extraRoom = (brakingSpeed^2 - speed^2) / (2 * profile.brake)
	-- Include the whole return-slot search before authorizing a pass.
	local runway = if profile.unrestricted then math.clamp(speed*7,125,240) else math.max(80, speed * 4)
	local horizon = math.min(preview.prefixRemaining or preview.remaining, math.max(runway, braking + speed * 1.5 + PLAN_STEP))
	if horizon <= 0 then return nil end
	local plan = { horizon = horizon, straight = horizon, cap = profile.max }
	local x, y = point_at(s)
	local startX, startY = x, y
	local d, lastX, lastY, lastSpan = 0, nil, nil, 0
	local cap2 = profile.max ^ 2
	while d < horizon do
		-- Split the nearest 25 ft so a turn inside it cannot be reduced
		-- to a diagonal chord. Farther out use the full spacing.
		local nextD = math.min(d + (if d < PLAN_STEP then PLAN_STEP/2 else PLAN_STEP), horizon)
		local nx, ny = point_at(s + nextD)
		local dx, dy = nx - x, ny - y
		local len = math.sqrt(dx*dx + dy*dy)
		if len < 0.01 then
			plan.straight = math.min(plan.straight, d)
			break
		end
		local fx, fy = dx / len, dy / len
		if d == 0 then
			plan.fx, plan.fy = fx, fy
		elseif nextD - d >= 1 then
			-- A long shallow bend can leave the passing lane even when
			-- no single GPS corner meets the arrow detector's threshold.
			local offset = math.abs((nx-startX)*plan.fy - (ny-startY)*plan.fx)
			if offset > 1.5 or fx*plan.fx + fy*plan.fy < 0.97 then
				plan.straight = math.min(plan.straight, d)
			end
			local angle = math.abs(math.atan2(lastX*fy - lastY*fx, lastX*fx + lastY*fy))
			if angle > math.rad(3) then
				-- Propagate each bend's speed back to the current position.
				-- A square GPS corner represents an intersection, not a
				-- zero-radius driving line. Tight turns retain the turn cap.
				local radius = math.max(14, (lastSpan + nextD - d) / (2 * angle))
				local bend2 = 6 * profile.corner^2 * radius
				local room = math.max(0, d - PLAN_STEP * 0.5 - speed * 0.1 - extraRoom)
				cap2 = math.min(cap2, bend2 + 2 * profile.brake * room)
			end
		end
		lastSpan = nextD - d
		d, x, y, lastX, lastY = nextD, nx, ny, fx, fy
	end
	if not plan.fx then return nil end
	plan.cap = math.sqrt(cap2)
	return plan
end

function Route.tick(dt: number, ctx, cfg, needPreview: boolean?)
	local draw = cfg.arrows_enabled or cfg.road_enabled
	if not ctx.in_vehicle or not (finite(ctx.px) and finite(ctx.py) and finite(ctx.pz) and finite(dt)) or dt < 0
	then
		Route.reset()
		return
	end
	local moved = (ctx.px - last_x)^2 + (ctx.py - last_y)^2 + (ctx.pz - last_z)^2
	local reset = ctx.veh ~= last_vehicle or dt > 0.5 or (last_clock and ctx.clock and ctx.clock < last_clock) or moved > 20^2
	if reset or (ctx.motion and ctx.motion.confident) then
		launch_time = 0
	elseif still >= 0.2 and moved > 1e-8 and moved <= 4^2 and snapshot and snapshot.confident then
		launch_time = 0.12
	else
		launch_time = math.max(0, launch_time - dt)
	end
	still = if reset or moved > 1e-8 then 0 else still + dt
	last_x, last_y, last_z = ctx.px, ctx.py, ctx.pz
	last_vehicle, last_clock = ctx.veh, ctx.clock
	if reset or not (draw or needPreview) then
		clear()
		state.timer = 0
		if not (draw or needPreview) then
			return
		end
	end
	-- Check the previous path before a refresh can replace it with a different
	-- slot on the very frame we reach the destination.
	local fresh = state.source == nil
	state.timer -= dt
	local scan = state.timer <= 0
	if scan then
		if state.remaining <= Route.ARRIVAL_RANGE then
			match(ctx)
			if reached_end(ctx) then
				return
			end
		end
		reread(ctx)
	end
	if state.source == nil then
		return
	end
	local prior = last_s
	local confident, speed, mismatch = match(ctx)
	if reached_end(ctx) then
		return
	end
	scan = scan or (prior ~= nil and math.abs(state.s - prior) > BRANCH_GAP)
	if needPreview then
		publish(ctx, confident, speed, scan or snapshot == nil or (confident and not snapshot.confident), mismatch)
	else
		snapshot, bend = nil, nil
	end
	if not draw then
		state.turn = nil
		return
	end
	if scan then
		state.turn = find_turn(state.s, cfg.show_distance)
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
		local s, d2, dz = segment(i, x, y, z)
		local d = d2 + dz * dz
		if d < best_d then
			best_d = d
			best_s = s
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
