--!nonstrict
-- Solid 3D turn chevrons (Coil V15 style). A row of extruded ">" shapes stands upright on the
-- far side of the next turn, facing the approaching car and pointing toward the exit, so they
-- are always seen at a real 3D angle.
--
-- Once per turn: route detections (every 250 ms) feed a tracker. Once a turn is picked its
-- arrows are pinned in place on a fixed axis, they ease out before the car reaches the turn
-- (Hide closer than), and that turn is never shown again. A different turn has to be seen on several refreshes in a
-- row before the arrows switch, and a switch cross-fades instead of snapping.
--
-- Depth: the HUD overlay has no depth buffer, so the row is covered by a grid of
-- line-of-sight probes (columns about 0.3 m wide, a top and a bottom row). Each cell fades on
-- its own, and faces are clipped to the cells, so a pillar or a car in front hides exactly the
-- part of the row it covers.
--
-- SHAPETEST ABI (verified on 1.0.2.1):
--   START_SHAPE_TEST_LOS_PROBE  "v3,v3,i32,h,i32->i32"  (start, end, flags, ignore entity, options)
--   GET_SHAPE_TEST_RESULT       "i32,buf,buf,buf,buf,b->u32"
--     int* hit, Vector3* end, Vector3* normal (aligned vmovaps), Entity* hit entity, filter flag;
--     outputs are written only when the status is 2 (ready).

local Raster = require("vicecam_raster")
local Config = require("vicecam_config")

local Arrows = {}

local ROW_AHEAD = 6.0 -- metres past the turn point, along the approach
local ROW_LIFT = 1.4 -- metres above the route
local DEPTH = 0.3
local SPACING = 0.9 -- times the chevron width
local PULSE_PERIOD = 1.2
local PAST_START, PAST_END = -1.0, -5.0

-- Tracker
local MATCH_DISTANCE = 15.0
local ADOPT_REFRESHES = 2
local SWITCH_REFRESHES = 3
local MISS_GRACE = 1.2
local VIS_RATE = 5.0
local SWAP_RATE = 9.0
local DONE_RATE = 9.0
local COLOR_RATE = 6.0
local TURN_STARTED_COS = math.cos(math.rad(25)) -- the car has swung this far off the approach
local TURN_STARTED_RANGE = 40.0 -- metres before the turn where the swing check applies

-- Occlusion grid
local CELL_SIZE = 0.3
local CELL_ROWS = 2
local MIN_COLS, MAX_COLS = 4, 24
local MAX_INFLIGHT = 16
local MAX_STARTS = 8
local PROBE_STALE = 0.5
local CELL_RATE = 12.0
local CLEAR_MARGIN = 0.4 -- a hit this close to the arrow is the arrow's own spot, not an occluder
local READY_TIMEOUT = 2.0
local PROBE_FLAGS = -1 -- every collision type; the probe ignores nothing, so our own car occludes too
local PROBE_OPTIONS = 7 -- skip glass, see-through and no-collision surfaces
local NO_ENTITY = string.rep("\0", 16)

local LIGHT_X, LIGHT_Y, LIGHT_Z = 0.3, -0.25, 0.92
do
	local len = math.sqrt(LIGHT_X ^ 2 + LIGHT_Y ^ 2 + LIGHT_Z ^ 2)
	LIGHT_X, LIGHT_Y, LIGHT_Z = LIGHT_X / len, LIGHT_Y / len, LIGHT_Z / len
end

-- ">" outline in (u, v) for a unit chevron, clockwise: A, B, C, E, F, D.
local W, H, T = 1.0, 1.5, 0.42
local SHAPE = {
	{ -W / 2, H / 2 }, -- A outer top
	{ -W / 2 + T, H / 2 }, -- B inner top
	{ W / 2, 0 }, -- C tip
	{ -W / 2 + T, -H / 2 }, -- E inner bottom
	{ -W / 2, -H / 2 }, -- F outer bottom
	{ W / 2 - T, 0 }, -- D notch
}
local UPPER_ARM = { 1, 2, 3, 6 } -- A, B, C, D
local LOWER_ARM = { 6, 3, 4, 5 } -- D, C, E, F

-- Outward 2D normals of the outline edges (the outline is clockwise).
local EDGE_NORMALS = {}
for i = 1, #SHAPE do
	local a, b = SHAPE[i], SHAPE[i % #SHAPE + 1]
	local du, dv = b[1] - a[1], b[2] - a[2]
	local len = math.sqrt(du * du + dv * dv)
	EDGE_NORMALS[i] = { -dv / len, du / len }
end

local WHITE = { 1, 1, 1 }

local track = {
	active = false,
	x = 0.0, y = 0.0, z = 0.0, ax = 0.0, ay = 1.0, -- shown (smoothed)
	side = "left",
	uturn = false,
	angle = 0.0,
	vis = 0.0,
	switching = false,
	done = false, -- the car has started this turn: fade out and never show it again
	miss_since = nil :: number?,
	ahead = 0.0,
	alpha = 0.0,
}
local done_turn: any = nil -- the last turn faded out as started, so it is not picked up again
local pending: any = nil
local pending_count = 0
local last_detection: any = nil
local color = { 1.0, 1.0, 1.0 }
local color_ready = false
local color_key = "waypoint_color"

local occ = {
	cols = 0,
	vis = {} :: { number },
	target = {} :: { number },
	busy = {} :: { [number]: boolean },
	inflight = {} :: { any },
	next_cell = 1,
	ready_ever = false,
	first_probe_at = nil :: number?,
	disabled = false,
	started = 0,
	ready = 0,
	hits = 0,
	last_status = -1,
	u0 = 0.0, cw = 1.0, v0 = 0.0, ch = 1.0,
}

local hit_buf, end_buf, normal_buf, ent_buf = buffer.create(16), buffer.create(16), buffer.create(16), buffer.create(16)

-- Scratch for polygon vertices: x, y, z, g per vertex (up to 12 vertices after clipping).
local poly = table.create(4 * 12, 0)

local function approach(current: number, target: number, rate: number, dt: number): number
	return current + (target - current) * (1 - math.exp(-rate * dt))
end

local function smoothstep(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function mix(a: { number }, b: { number }, t: number, scale: number): { number }
	return {
		math.min(1, (a[1] + (b[1] - a[1]) * t) * scale),
		math.min(1, (a[2] + (b[2] - a[2]) * t) * scale),
		math.min(1, (a[3] + (b[3] - a[3]) * t) * scale),
	}
end

local function scaled(c: { number }, k: number): { number }
	return { math.min(1, c[1] * k), math.min(1, c[2] * k), math.min(1, c[3] * k) }
end

-- Tracker -----------------------------------------------------------------------------------

local function same_turn(a, x: number, y: number, side: string): boolean
	local dx, dy = a.x - x, a.y - y
	return dx * dx + dy * dy < MATCH_DISTANCE * MATCH_DISTANCE and a.side == side
end

local function adopt(turn)
	track.active = true
	track.x, track.y, track.z = turn.x, turn.y, turn.z
	track.ax, track.ay = turn.ax, turn.ay
	track.side = turn.side
	track.uturn = turn.uturn
	track.angle = turn.angle
	track.vis = 0
	track.switching = false
	track.done = false
	track.miss_since = nil
	pending = nil
	pending_count = 0
end

local function note_pending(turn): number
	if pending ~= nil and same_turn(pending, turn.x, turn.y, turn.side) then
		pending_count += 1
	else
		pending = turn
		pending_count = 1
	end
	pending = turn
	return pending_count
end

local function on_detection(turn, clock: number)
	if turn == nil then
		if track.active and track.miss_since == nil then
			track.miss_since = clock
		end
		pending = nil
		pending_count = 0
		return
	end
	track.miss_since = nil
	if turn.in_progress then
		-- The car is in a curve (a corner it has started, or a loop ramp): no arrows until
		-- the route shows a curve that starts ahead of it.
		if track.active then
			track.done = true
		end
		pending = nil
		pending_count = 0
		return
	end
	if not track.active then
		if done_turn ~= nil and same_turn(done_turn, turn.x, turn.y, turn.side) then
			return -- the turn the car just started: never repeat it
		end
		if note_pending(turn) >= ADOPT_REFRESHES then
			adopt(turn)
		end
		return
	end
	if same_turn(track, turn.x, turn.y, turn.side) then
		-- The same turn again. Its arrows stay exactly where they were put: they never slide
		-- along with the route's small changes.
		track.uturn = turn.uturn
		track.angle = turn.angle
		track.switching = false -- the shown turn came back: cancel a pending switch
		pending = nil
		pending_count = 0
		return
	end
	-- A different turn: switch once it has held for a few refreshes, or right away when the
	-- shown turn is already behind the car.
	if note_pending(turn) >= SWITCH_REFRESHES or track.ahead < PAST_END then
		track.switching = true
	end
end

local function deactivate()
	track.active = false
	track.vis = 0
	track.alpha = 0
	track.switching = false
	track.miss_since = nil
end

-- Eased visibility for the distance to the turn: fades in over `fade` metres inside the show
-- distance, out again before the hide distance, and out after the car passes the turn.
local function distance_window(d: number, cfg): number
	local fade = math.max(1, cfg.fade_distance)
	local far = smoothstep((cfg.show_distance - d) / fade)
	local near = 1
	if cfg.hide_distance > 0 then
		near = smoothstep((d - cfg.hide_distance) / math.max(1, math.min(fade, cfg.hide_distance)))
	end
	local past = smoothstep((d - PAST_END) / (PAST_START - PAST_END))
	return far * near * past
end

-- Row frame ----------------------------------------------------------------------------------

local function frame()
	local ax, ay = track.ax, track.ay
	local ux, uy
	if track.side == "left" then
		ux, uy = -ay, ax
	else
		ux, uy = ay, -ax
	end
	return {
		ox = track.x + ax * ROW_AHEAD,
		oy = track.y + ay * ROW_AHEAD,
		oz = track.z + ROW_LIFT,
		ux = ux,
		uy = uy,
		nx = -ax,
		ny = -ay,
	}
end

-- World point for row coordinates (u along the row, v up, n toward the car).
local function world(f, u: number, v: number, n: number): (number, number, number)
	return f.ox + f.ux * u + f.nx * n, f.oy + f.uy * u + f.ny * n, f.oz + v
end

local function put(slot: number, x: number, y: number, z: number, g: number)
	local b = (slot - 1) * 4
	poly[b + 1], poly[b + 2], poly[b + 3], poly[b + 4] = x, y, z, g
end

local function visible(px: number, py: number, pz: number, nx: number, ny: number, nz: number): boolean
	local cam = Raster.camera()
	return (cam.x - px) * nx + (cam.y - py) * ny + (cam.z - pz) * nz > 0
end

-- Occlusion grid -----------------------------------------------------------------------------

local function reset_grid(cols: number)
	occ.cols = cols
	table.clear(occ.vis)
	table.clear(occ.target)
	table.clear(occ.busy)
	table.clear(occ.inflight)
	for i = 1, cols * CELL_ROWS do
		occ.vis[i] = 1
		occ.target[i] = 1
	end
	occ.next_cell = 1
end

local function cell_index(u: number, v: number): number
	local c = math.clamp(math.floor((u - occ.u0) / occ.cw) + 1, 1, occ.cols)
	local r = math.clamp(math.floor((v - occ.v0) / occ.ch) + 1, 1, CELL_ROWS)
	return (r - 1) * occ.cols + c
end

local function cell_vis(u: number, v: number): number
	if occ.cols == 0 then
		return 1
	end
	return occ.vis[cell_index(u, v)] or 1
end

local function update_occlusion(dt: number, ctx, cfg, f, half_u: number, half_v: number)
	local cols = math.clamp(math.ceil(2 * half_u / CELL_SIZE), MIN_COLS, MAX_COLS)
	if cols ~= occ.cols then
		reset_grid(cols)
	end
	occ.u0, occ.cw = -half_u, 2 * half_u / cols
	occ.v0, occ.ch = -half_v, 2 * half_v / CELL_ROWS
	local cells = cols * CELL_ROWS
	local cam = Raster.camera()

	if not cfg.occlusion or occ.disabled or not cam.ok then
		for i = 1, cells do
			occ.target[i] = 1
		end
		table.clear(occ.inflight)
		table.clear(occ.busy)
	else
		-- Collect finished probes.
		local i = 1
		while i <= #occ.inflight do
			local p = occ.inflight[i]
			local ok, status = pcall(
				vise.native.call,
				"SHAPETEST::GET_SHAPE_TEST_RESULT",
				"i32,buf,buf,buf,buf,b->u32",
				p.handle,
				hit_buf,
				end_buf,
				normal_buf,
				ent_buf,
				false
			)
			local done = false
			if ok and status == 2 then
				occ.ready_ever = true
				occ.ready += 1
				local blocked = false
				if buffer.readi32(hit_buf, 0) ~= 0 then
					local ex, ey, ez = buffer.readf32(end_buf, 0), buffer.readf32(end_buf, 4), buffer.readf32(end_buf, 8)
					local hit_d = math.sqrt((ex - p.sx) ^ 2 + (ey - p.sy) ^ 2 + (ez - p.sz) ^ 2)
					blocked = hit_d < p.dist - CLEAR_MARGIN
				end
				if blocked then
					occ.hits += 1
				end
				if p.cell <= cells then
					occ.target[p.cell] = if blocked then 0 else 1
				end
				done = true
			elseif not ok or status == 0 or ctx.clock - p.t > PROBE_STALE then
				done = true
			end
			if ok then
				occ.last_status = status
			end
			if done then
				occ.busy[p.cell] = nil
				table.remove(occ.inflight, i)
			else
				i += 1
			end
		end

		if not occ.ready_ever and occ.first_probe_at ~= nil and ctx.clock - occ.first_probe_at > READY_TIMEOUT then
			occ.disabled = true
			vise.log("vicecam: line-of-sight probes never became ready; occlusion off for this drive")
		end

		-- Start new probes, round-robin over the cells.
		local starts = 0
		local tries = 0
		while #occ.inflight < MAX_INFLIGHT and starts < MAX_STARTS and tries < cells do
			local cell = occ.next_cell
			occ.next_cell = cell % cells + 1
			tries += 1
			if not occ.busy[cell] then
				local c = (cell - 1) % cols + 1
				local r = (cell - 1) // cols + 1
				local u = occ.u0 + (c - 0.5) * occ.cw
				local v = occ.v0 + (r - 0.5) * occ.ch
				local px, py, pz = world(f, u, v, DEPTH * cfg.chevron_size * 0.5)
				local ok, handle = pcall(
					vise.native.call,
					"SHAPETEST::START_SHAPE_TEST_LOS_PROBE",
					"v3,v3,i32,h,i32->i32",
					cam.x,
					cam.y,
					cam.z,
					px,
					py,
					pz,
					PROBE_FLAGS,
					NO_ENTITY,
					PROBE_OPTIONS
				)
				if ok and type(handle) == "number" then
					occ.started += 1
					occ.first_probe_at = occ.first_probe_at or ctx.clock
					occ.busy[cell] = true
					table.insert(occ.inflight, {
						handle = handle,
						cell = cell,
						t = ctx.clock,
						sx = cam.x,
						sy = cam.y,
						sz = cam.z,
						dist = math.sqrt((px - cam.x) ^ 2 + (py - cam.y) ^ 2 + (pz - cam.z) ^ 2),
					})
					starts += 1
				end
			end
		end
	end

	for i = 1, cells do
		occ.vis[i] = approach(occ.vis[i], occ.target[i], CELL_RATE, dt)
	end
end

-- True when every cell in [u_lo, u_hi] is fully visible (draw without clipping).
local function range_clear(u_lo: number, u_hi: number): boolean
	if occ.cols == 0 then
		return true
	end
	local c_lo = math.clamp(math.floor((u_lo - occ.u0) / occ.cw) + 1, 1, occ.cols)
	local c_hi = math.clamp(math.floor((u_hi - occ.u0) / occ.cw) + 1, 1, occ.cols)
	for r = 1, CELL_ROWS do
		for c = c_lo, c_hi do
			if occ.vis[(r - 1) * occ.cols + c] < 0.995 then
				return false
			end
		end
	end
	return true
end

local function range_vis(u_lo: number, u_hi: number): number
	if occ.cols == 0 then
		return 1
	end
	local c_lo = math.clamp(math.floor((u_lo - occ.u0) / occ.cw) + 1, 1, occ.cols)
	local c_hi = math.clamp(math.floor((u_hi - occ.u0) / occ.cw) + 1, 1, occ.cols)
	local sum, n = 0, 0
	for r = 1, CELL_ROWS do
		for c = c_lo, c_hi do
			sum += occ.vis[(r - 1) * occ.cols + c]
			n += 1
		end
	end
	return if n > 0 then sum / n else 1
end

-- 2D polygon (array of { u, v, g }) clipped to the half plane where axis value (1 = u, 2 = v)
-- is >= limit (keep_above) or <= limit.
local function clip2d(src, axis: number, limit: number, keep_above: boolean)
	local out = {}
	local n = #src
	for i = 1, n do
		local a, b = src[i], src[i % n + 1]
		local da = if keep_above then a[axis] - limit else limit - a[axis]
		local db = if keep_above then b[axis] - limit else limit - b[axis]
		if da >= 0 then
			table.insert(out, a)
		end
		if (da >= 0) ~= (db >= 0) then
			local t = da / (da - db)
			table.insert(out, {
				a[1] + (b[1] - a[1]) * t,
				a[2] + (b[2] - a[2]) * t,
				a[3] + (b[3] - a[3]) * t,
			})
		end
	end
	return out
end

local function fill_piece(f, piece, n: number, top, bottom, alpha: number)
	local k = #piece
	if k < 3 or k > 12 then
		return
	end
	for i, p in piece do
		local x, y, z = world(f, p[1], p[2], n)
		put(i, x, y, z, p[3])
	end
	Raster.fill(poly, k, top, bottom, alpha)
end

-- Fills a convex polygon given in row coordinates, split along the occlusion cells it covers.
local function fill_cells(f, shape, n: number, top, bottom, alpha: number, use_cells: boolean)
	local u_lo, u_hi = math.huge, -math.huge
	for _, p in shape do
		u_lo = math.min(u_lo, p[1])
		u_hi = math.max(u_hi, p[1])
	end
	if not use_cells or range_clear(u_lo, u_hi) then
		fill_piece(f, shape, n, top, bottom, alpha)
		return
	end
	local c_lo = math.clamp(math.floor((u_lo - occ.u0) / occ.cw) + 1, 1, occ.cols)
	local c_hi = math.clamp(math.floor((u_hi - occ.u0) / occ.cw) + 1, 1, occ.cols)
	for r = 1, CELL_ROWS do
		local v_lo = occ.v0 + (r - 1) * occ.ch
		local band = shape
		if r > 1 then
			band = clip2d(band, 2, v_lo, true)
		end
		if r < CELL_ROWS then
			band = clip2d(band, 2, v_lo + occ.ch, false)
		end
		if #band >= 3 then
			for c = c_lo, c_hi do
				local a = alpha * occ.vis[(r - 1) * occ.cols + c]
				if a > 0.003 then
					local u_cell = occ.u0 + (c - 1) * occ.cw
					local piece = band
					if c > 1 then
						piece = clip2d(piece, 1, u_cell, true)
					end
					if c < occ.cols then
						piece = clip2d(piece, 1, u_cell + occ.cw, false)
					end
					fill_piece(f, piece, n, top, bottom, a)
				end
			end
		end
	end
end

-- Drawing ------------------------------------------------------------------------------------

local function arm_shape(arm, center_u: number, size: number, scale: number)
	local shape = {}
	for _, idx in arm do
		local p = SHAPE[idx]
		table.insert(shape, { center_u + p[1] * size * scale, p[2] * size * scale, (p[2] + H / 2) / H })
	end
	return shape
end

local function draw_chevron(f, center_u: number, size: number, base, pulse: number, alpha: number, glow_strength: number, glow_ok: boolean)
	local bright = 0.78 + 0.32 * pulse
	local half = DEPTH * size * 0.5
	local half_w = W * size * 0.5
	local own_vis = range_vis(center_u - half_w, center_u + half_w)

	-- Glow: the front silhouette, larger and faint, behind the solid.
	if glow_ok and glow_strength > 0 and own_vis > 0.01 then
		local glow_alpha = alpha * glow_strength * (0.7 + 0.3 * pulse) * own_vis
		for _, layer in { { 1.35, 0.15 }, { 1.15, 0.30 } } do
			fill_piece(f, arm_shape(UPPER_ARM, center_u, size, layer[1]), -half - 0.02, base, base, glow_alpha * layer[2])
			fill_piece(f, arm_shape(LOWER_ARM, center_u, size, layer[1]), -half - 0.02, base, base, glow_alpha * layer[2])
		end
	end

	-- Visible faces, painted far to near.
	local cx, cy, cz = world(f, center_u, 0, 0)
	local faces = {}
	local front_visible = visible(cx + f.nx * half, cy + f.ny * half, cz, f.nx, f.ny, 0)
	if front_visible then
		local top, bottom = mix(base, WHITE, 0.8, bright), scaled(base, bright)
		local depth = Raster.depth(cx + f.nx * half, cy + f.ny * half, cz)
		table.insert(faces, { kind = "arm", arm = UPPER_ARM, n = half, top = top, bottom = bottom, depth = depth })
		table.insert(faces, { kind = "arm", arm = LOWER_ARM, n = half, top = top, bottom = bottom, depth = depth })
	else
		local back = scaled(base, 0.35)
		local depth = Raster.depth(cx - f.nx * half, cy - f.ny * half, cz)
		table.insert(faces, { kind = "arm", arm = UPPER_ARM, n = -half, top = back, bottom = back, depth = depth })
		table.insert(faces, { kind = "arm", arm = LOWER_ARM, n = -half, top = back, bottom = back, depth = depth })
	end
	for i = 1, #SHAPE do
		local a, b = SHAPE[i], SHAPE[i % #SHAPE + 1]
		local nu, nv = EDGE_NORMALS[i][1], EDGE_NORMALS[i][2]
		local wnx, wny, wnz = f.ux * nu, f.uy * nu, nv
		local mu, mv = center_u + (a[1] + b[1]) * 0.5 * size, (a[2] + b[2]) * 0.5 * size
		local mx, my, mz = world(f, mu, mv, 0)
		if visible(mx, my, mz, wnx, wny, wnz) then
			local lambert = math.max(0, wnx * LIGHT_X + wny * LIGHT_Y + wnz * LIGHT_Z)
			local c = scaled(base, (0.30 + 0.45 * lambert) * bright)
			table.insert(faces, { kind = "side", edge = i, top = c, bottom = c, depth = Raster.depth(mx, my, mz), vis = cell_vis(mu, mv) })
		end
	end
	table.sort(faces, function(x, y)
		return x.depth > y.depth
	end)

	for _, face in faces do
		if face.kind == "side" then
			local a, b = SHAPE[face.edge], SHAPE[face.edge % #SHAPE + 1]
			local au, av = center_u + a[1] * size, a[2] * size
			local bu, bv = center_u + b[1] * size, b[2] * size
			local x1, y1, z1 = world(f, au, av, half)
			local x2, y2, z2 = world(f, bu, bv, half)
			local x3, y3, z3 = world(f, bu, bv, -half)
			local x4, y4, z4 = world(f, au, av, -half)
			put(1, x1, y1, z1, 0)
			put(2, x2, y2, z2, 0)
			put(3, x3, y3, z3, 0)
			put(4, x4, y4, z4, 0)
			Raster.fill(poly, 4, face.top, face.bottom, alpha * face.vis)
		else
			fill_cells(f, arm_shape(face.arm, center_u, size, 1.0), face.n, face.top, face.bottom, alpha, true)
		end
	end

	-- Anti-aliased outline over the front face hides the stair-steps of the spans; each edge
	-- fades with the cell under its midpoint.
	if front_visible then
		local edge_rgb = mix(base, WHITE, 0.5, bright)
		for i = 1, #SHAPE do
			local a, b = SHAPE[i], SHAPE[i % #SHAPE + 1]
			local au, av = center_u + a[1] * size, a[2] * size
			local bu, bv = center_u + b[1] * size, b[2] * size
			local e_alpha = alpha * 0.9 * cell_vis((au + bu) * 0.5, (av + bv) * 0.5)
			if e_alpha > 0.003 then
				local x1, y1, z1 = world(f, au, av, half)
				local x2, y2, z2 = world(f, bu, bv, half)
				Raster.segment(x1, y1, z1, x2, y2, z2, edge_rgb, e_alpha, 1.25)
			end
		end
	end
end

-- Called when the player leaves the vehicle: a fresh drive starts clean and re-tries occlusion.
function Arrows.reset()
	deactivate()
	done_turn = nil
	pending = nil
	pending_count = 0
	last_detection = nil
	color_ready = false
	reset_grid(0)
	occ.ready_ever = false
	occ.first_probe_at = nil
	occ.disabled = false
end

-- ctx: in_vehicle, px, py, clock. route: Route.current(). combat_factor: 0..1.
function Arrows.build(dt: number, ctx, cfg, route, combat_factor: number)
	if not ctx.in_vehicle or not cfg.arrows_enabled then
		Arrows.reset()
		return
	end

	-- Feed the tracker once per route refresh (each refresh is a new table or nil).
	if route.turn ~= last_detection then
		last_detection = route.turn
		on_detection(route.turn, ctx.clock)
	end
	if route.source ~= nil then
		color_key = if route.source == "mission" then "mission_color" else "waypoint_color"
	end
	if not track.active then
		track.alpha = 0
		return
	end

	local d = (track.x - ctx.px) * track.ax + (track.y - ctx.py) * track.ay
	track.ahead = d

	-- Inside the hide distance the arrows have done their job: they are faded out by now, and
	-- this turn is not shown again even if the distance grows (slowing, reversing, rerouting).
	if not track.done and cfg.hide_distance > 0 and d <= cfg.hide_distance then
		track.done = true
	end

	-- The car itself turning away from the approach near the turn also means it has begun,
	-- even before the next route refresh says so.
	local flen = math.sqrt(ctx.fx * ctx.fx + ctx.fy * ctx.fy)
	if not track.done and flen > 1e-3 and d < TURN_STARTED_RANGE then
		if (ctx.fx * track.ax + ctx.fy * track.ay) / flen < TURN_STARTED_COS then
			track.done = true
		end
	end

	local target = distance_window(d, cfg)
	local rate = VIS_RATE
	local by_distance = true
	if track.switching then
		target, rate, by_distance = 0, SWAP_RATE, false
	elseif track.done then
		target, rate, by_distance = 0, DONE_RATE, false
	elseif track.miss_since ~= nil and ctx.clock - track.miss_since > MISS_GRACE then
		target, by_distance = 0, false
	end
	track.vis = approach(track.vis, target, rate, dt)
	if by_distance and track.vis > target then
		-- Fading with distance follows the distance curve exactly (it is already smooth), so
		-- the arrows are fully gone at the hide distance and never trail into the turn.
		track.vis = target
	end
	if track.vis < 0.01 and target == 0 then
		if track.switching and pending ~= nil then
			if track.done then
				done_turn = { x = track.x, y = track.y, side = track.side }
			end
			adopt(pending)
		elseif track.done then
			done_turn = { x = track.x, y = track.y, side = track.side }
			deactivate()
			return
		elseif not track.switching and track.miss_since ~= nil then
			deactivate()
			return
		end
	end

	local base_target = Config.color(color_key)
	if not color_ready then
		color[1], color[2], color[3] = base_target[1], base_target[2], base_target[3]
		color_ready = true
	else
		local kc = 1 - math.exp(-COLOR_RATE * dt)
		for i = 1, 3 do
			color[i] += (base_target[i] - color[i]) * kc
		end
	end

	local size = cfg.chevron_size
	local count = cfg.chevron_count
	local spacing = W * SPACING * size
	local half_u = (count - 1) / 2 * spacing + W * size / 2
	local half_v = H * size / 2
	local f = frame()
	update_occlusion(dt, ctx, cfg, f, half_u, half_v)

	local alpha = track.vis * combat_factor * cfg.arrow_opacity
	track.alpha = alpha
	if alpha < 0.003 then
		return
	end

	local _, glow_ok = Raster.quality()
	local phase = (ctx.clock / PULSE_PERIOD) % 1

	-- Chevrons far to near, so nearer ones paint over farther ones.
	local order = {}
	for i = 0, count - 1 do
		local u = (i - (count - 1) / 2) * spacing
		local x, y, z = world(f, u, 0, 0)
		table.insert(order, { i = i, u = u, depth = Raster.depth(x, y, z) })
	end
	table.sort(order, function(a, b)
		return a.depth > b.depth
	end)

	for _, c in order do
		-- The brightness wave travels toward the exit side (increasing i).
		local wave = (phase - c.i / count) % 1
		local pulse = math.max(0, math.cos(wave * 2 * math.pi)) ^ 3
		draw_chevron(f, c.u, size, color, pulse, alpha, cfg.glow, glow_ok)
	end
end

function Arrows.status(): string
	if not track.active then
		if pending ~= nil then
			return string.format("confirming turn (%d/%d)", pending_count, ADOPT_REFRESHES)
		end
		return "no turn"
	end
	local kind = if track.uturn then "U-turn" else "turn"
	local extra = if track.done then ", turn begun" elseif track.switching then ", switching" elseif track.miss_since ~= nil then ", route lost" else ""
	return string.format(
		"%s %s in %s (%.0f deg), alpha %.2f%s",
		kind,
		track.side,
		Config.format_distance(math.max(0, track.ahead)),
		track.angle,
		track.alpha,
		extra
	)
end

-- Read-only view of the tracker and the occlusion grid (debugging and tests).
function Arrows.state()
	return track, occ
end

function Arrows.occlusion_status(): string
	if not Config.values.occlusion then
		return "off (menu)"
	end
	if occ.disabled then
		return string.format("off: probes never ready (last status %d)", occ.last_status)
	end
	local blocked = 0
	for i = 1, #occ.target do
		if occ.target[i] < 0.5 then
			blocked += 1
		end
	end
	return string.format(
		"%d/%d cells blocked | probes %d, ready %d, hits %d",
		blocked,
		#occ.target,
		occ.started,
		occ.ready,
		occ.hits
	)
end

return Arrows
