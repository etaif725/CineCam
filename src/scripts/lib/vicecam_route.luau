--!nonstrict
-- GPS route reader and turn detector.
--
-- There are 4 GPS slots: 0 is the player waypoint, 1..3 hold mission routes. The game does not
-- range-check the slot, so never pass anything outside 0..3.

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
	turn = nil :: any,
	timer = 0.0,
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

local function read_points(slot: number, count: number)
	n = 0
	local limit = math.min(count, MAX_POINTS)
	for i = 0, limit - 1 do
		buffer.writei32(idx_buf, 0, i)
		local ok, got = pcall(vise.native.call, "PATH::_GET_POINT_OF_ROUTE_IN_GPS_SLOT", "i32,buf,buf->b", slot, idx_buf, out_buf)
		if not ok or got ~= true then
			break
		end
		local x, y, z = buffer.readf32(out_buf, 0), buffer.readf32(out_buf, 4), buffer.readf32(out_buf, 8)
		if finite(x) and finite(y) and finite(z) and not (x == 0 and y == 0 and z == 0) then
			local keep = true
			if n > 0 then
				local dx, dy = x - xs[n], y - ys[n]
				keep = dx * dx + dy * dy >= MIN_POINT_GAP * MIN_POINT_GAP
			end
			if keep then
				n += 1
				xs[n], ys[n], zs[n] = x, y, z
			end
		end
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

-- Distance along the polyline of the point closest to (x, y, z). Height counts too, so where
-- a ramp passes over its own approach the car is matched to the level it is on.
local function along(x: number, y: number, z: number): number
	local best_d, best_s = math.huge, 0
	for i = 1, n - 1 do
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
	return best_s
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

local function find_turn(car_x: number, car_y: number, car_z: number, show_distance: number)
	if n < 2 then
		return nil
	end
	local total = cum[n]
	local s0 = along(car_x, car_y, car_z)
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
	return {
		x = tx,
		y = ty,
		z = tz,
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
	state.turn = nil
	n = 0
end

-- ctx: in_vehicle, px, py. cfg: Config.values.
function Route.tick(dt: number, ctx, cfg)
	if not ctx.in_vehicle or not cfg.arrows_enabled then
		clear()
		state.timer = 0
		return
	end
	state.timer -= dt
	if state.timer > 0 then
		return
	end
	state.timer = REFRESH_SECONDS

	local slot, count, source = nil, 0, nil
	for _, s in MISSION_SLOTS do
		local c = slot_points(s)
		if c > 0 then
			slot, count, source = s, c, "mission"
			break
		end
	end
	if slot == nil and call_bool("MAP::IS_WAYPOINT_ACTIVE", "->b") then
		local c = slot_points(WAYPOINT_SLOT)
		if c > 0 then
			slot, count, source = WAYPOINT_SLOT, c, "waypoint"
		end
	end
	if slot == nil then
		clear()
		return
	end

	state.source, state.slot, state.count = source, slot, count
	read_points(slot :: number, count)
	state.turn = find_turn(ctx.px, ctx.py, ctx.pz, cfg.show_distance)
end

function Route.current()
	return state
end

function Route.status(): string
	if state.source == nil then
		return "no route"
	end
	local turn = if state.turn ~= nil and state.turn.in_progress then ", in a turn" else ""
	return string.format("%s (slot %d, %d/%d pts)%s", state.source, state.slot, state.read, state.count, turn)
end

return Route
