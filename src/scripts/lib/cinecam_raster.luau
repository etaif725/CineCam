--!nonstrict
-- A small 3D rasterizer for the VISE HUD overlay. 1.0.2.1 has no polygon draw native, so solid
-- faces become horizontal spans (draw_rect) and edges become lines (draw_line).
--
-- Each tick (script thread): begin_frame() reads the final rendered camera, fill()/stroke()
-- clip world-space polygons against the near plane, project them and queue draw commands,
-- end_frame() publishes them. The HUD callback only replays the published list with draw().
--
-- Projection conventions (rotation units, FOV units, vertical or horizontal FOV) are locked by
-- comparing the mod's projection of a reference point against
-- GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD, and are re-checked every few seconds.

local Raster = {}

local NEAR = 0.3
local MAX_SPANS = 8000
-- VISE stops a tick at 120000 steps. Scanline fill is the expensive part, so each frame
-- stays under these caps and coarsens the spans before the hard limit.
local MAX_FILL_ROWS = 1500
local MAX_FILL_WORK = 7500
local ROW_SOFT = 1100
local WORK_SOFT = 5000
local MAX_PITCH = 8
local CHECK_UNLOCKED = 0.5
local CHECK_LOCKED = 3.0
local LOCK_ERROR = 0.02 -- in normalized screen units
local RELOCK_ERROR = 0.06
local LOCK_AGREE = 3
local ROT_ORDER = 2

local vw, vh = 0, 0

local cam = {
	ok = false,
	x = 0.0, y = 0.0, z = 0.0,
	fx = 0.0, fy = 1.0, fz = 0.0,
	rx = 1.0, ry = 0.0, rz = 0.0,
	ux = 0.0, uy = 0.0, uz = 1.0,
	tx = 1.0, ty = 1.0,
}
local raw_pitch, raw_yaw, raw_fov, raw_roll = 0.0, 0.0, 60.0, 0.0

-- Which way a positive roll turns the image is checked against the game's own projection
-- whenever the camera is noticeably rolled (the drunk cam), like the other conventions.
local ROLL_EVIDENCE = 0.035 -- radians of roll before the direction can be told apart
local roll = { sign = 1, votes = 0, locked = false }

local COMBOS = {}
for _, rot_rad in { true, false } do
	for _, fov_deg in { true, false } do
		for _, vertical in { true, false } do
			table.insert(COMBOS, { rot_rad = rot_rad, fov_deg = fov_deg, vertical = vertical })
		end
	end
end

local lock = { index = 1, locked = false, err = -1.0, agree = 0, bad = 0, next_check = 0.0 }
local probe_x, probe_y = buffer.create(8), buffer.create(8)

-- Draw commands. op 1 = rect: x, y, w, h, r, g, b, a. op 2 = line: x1, y1, x2, y2, r, g, b, a, thickness.
local back: { number } = {}
local front: { number } = {}
local back_n, front_n = 0, 0
local spans, last_spans = 0, 0
local overflow = false
local pitch = 1
local glow_ok = true
local calm_time = 0.0
local fill_rows, fill_work = 0, 0
local last_fill_rows, last_fill_work = 0, 0

-- Scratch buffers (reused every polygon).
local vx, vy, vz, vg = {}, {}, {}, {}
local ox, oy, oz, og = {}, {}, {}, {}
local sx, sy, sg = {}, {}, {}

local function aspect(): number
	if vw > 0 and vh > 0 then
		return vw / vh
	end
	return 16 / 9
end

local function roll_radians(combo): number
	return if combo.rot_rad then raw_roll else math.rad(raw_roll)
end

local function basis(combo, roll_sign: number?)
	local p = if combo.rot_rad then raw_pitch else math.rad(raw_pitch)
	local yaw = if combo.rot_rad then raw_yaw else math.rad(raw_yaw)
	local cp, sp = math.cos(p), math.sin(p)
	local cy, sy_ = math.cos(yaw), math.sin(yaw)
	local fov = if combo.fov_deg then math.rad(raw_fov) else raw_fov
	local half = fov * 0.5
	if not (half > 0.01 and half < 1.55) then
		return nil
	end
	local t = math.tan(half)
	local tx, ty
	if combo.vertical then
		tx, ty = t * aspect(), t
	else
		tx, ty = t, t / aspect()
	end
	-- Forward (-sin yaw cos p, cos yaw cos p, sin p), right (cos yaw, sin yaw, 0), up = right x forward,
	-- then right and up turned about forward by the roll.
	local rx0, ry0, rz0 = cy, sy_, 0.0
	local ux0, uy0, uz0 = sy_ * sp, -cy * sp, cp
	local r = roll_radians(combo) * (roll_sign or roll.sign)
	local cr, sr = math.cos(r), math.sin(r)
	return -sy_ * cp, cy * cp, sp,
		rx0 * cr + ux0 * sr, ry0 * cr + uy0 * sr, rz0 * cr + uz0 * sr,
		ux0 * cr - rx0 * sr, uy0 * cr - ry0 * sr, uz0 * cr - rz0 * sr,
		tx, ty
end

local function apply_combo(index: number): boolean
	local fx, fy, fz, rx, ry, rz, ux, uy, uz, tx, ty = basis(COMBOS[index])
	if fx == nil then
		return false
	end
	cam.fx, cam.fy, cam.fz = fx, fy, fz
	cam.rx, cam.ry, cam.rz = rx, ry, rz
	cam.ux, cam.uy, cam.uz = ux, uy, uz
	cam.tx, cam.ty = tx, ty
	return true
end

-- Normalized (0..1) projection of a world point for one convention, or nil behind the camera.
local function project_with(index: number, px: number, py: number, pz: number, roll_sign: number?): (number?, number?)
	local fx, fy, fz, rx, ry, rz, ux, uy, uz, tx, ty = basis(COMBOS[index], roll_sign)
	if fx == nil then
		return nil, nil
	end
	local dx, dy, dz = px - cam.x, py - cam.y, pz - cam.z
	local d = dx * fx + dy * fy + dz * fz
	if d < NEAR then
		return nil, nil
	end
	local x = dx * rx + dy * ry + dz * rz
	local y = dx * ux + dy * uy + dz * uz
	return 0.5 + 0.5 * x / (d * tx), 0.5 - 0.5 * y / (d * ty)
end

function Raster.set_viewport(w: number, h: number)
	if w > 0 and h > 0 then
		vw, vh = w, h
	end
end

function Raster.viewport(): (number, number)
	return vw, vh
end

function Raster.begin_frame()
	back_n = 0
	spans = 0
	overflow = false
	fill_rows, fill_work = 0, 0
	cam.ok = false
	local ok_c, x, y, z = pcall(vise.native.call, "CAMERA::GET_FINAL_RENDERED_CAM_COORD", "->v3")
	local ok_r, rx, ry, rz = pcall(vise.native.call, "CAMERA::GET_FINAL_RENDERED_CAM_ROT", "i32->v3", ROT_ORDER)
	local ok_f, fov = pcall(vise.native.call, "CAMERA::GET_FINAL_RENDERED_CAM_FOV", "->f32")
	if not (ok_c and ok_r and ok_f) or type(x) ~= "number" or type(rx) ~= "number" or type(fov) ~= "number" then
		return
	end
	cam.x, cam.y, cam.z = x, y, z
	raw_pitch, raw_yaw, raw_fov = rx, rz, fov
	raw_roll = if type(ry) == "number" and ry - ry == 0 then ry else 0
	cam.ok = apply_combo(lock.index)
end

-- Compares every convention against the game's own projection of (px, py, pz) and locks the
-- one that agrees. Call once per tick with a point that is usually on screen (the car).
function Raster.calibrate(px: number, py: number, pz: number, now: number)
	if not cam.ok or now < lock.next_check then
		return
	end
	local rolled = math.abs(roll_radians(COMBOS[lock.index])) > ROLL_EVIDENCE
	local settled = lock.locked and (roll.locked or not rolled)
	lock.next_check = now + (if settled then CHECK_LOCKED else CHECK_UNLOCKED)
	local ok, on = pcall(vise.native.call, "GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD", "v3,buf,buf->b", px, py, pz, probe_x, probe_y)
	if not ok or on ~= true then
		return
	end
	local gx, gy = buffer.readf32(probe_x, 0), buffer.readf32(probe_y, 0)
	if not (gx - gx == 0 and gy - gy == 0) then
		return
	end

	local best, best_err, current_err = nil, math.huge, math.huge
	for i = 1, #COMBOS do
		local nx, ny = project_with(i, px, py, pz)
		if nx ~= nil then
			local err = math.sqrt((nx - gx) ^ 2 + ((ny :: number) - gy) ^ 2)
			if err < best_err then
				best, best_err = i, err
			end
			if i == lock.index then
				current_err = err
			end
		end
	end

	if lock.locked and rolled then
		-- Roll direction: compare both directions for the locked convention.
		local ax, ay = project_with(lock.index, px, py, pz, roll.sign)
		local bx, by = project_with(lock.index, px, py, pz, -roll.sign)
		if ax ~= nil and bx ~= nil then
			local err_cur = math.sqrt((ax - gx) ^ 2 + ((ay :: number) - gy) ^ 2)
			local err_alt = math.sqrt((bx - gx) ^ 2 + ((by :: number) - gy) ^ 2)
			if err_alt < err_cur * 0.5 then
				roll.votes += 1
				if roll.votes >= 2 then
					roll.sign, roll.votes, roll.locked = -roll.sign, 0, true
					vise.log("cinecam: roll direction checked (flipped)")
				end
			elseif err_cur < err_alt * 0.5 then
				roll.votes = 0
				if not roll.locked then
					roll.locked = true
					vise.log("cinecam: roll direction checked")
				end
			end
			current_err = math.min(err_cur, err_alt)
		end
	end

	if lock.locked then
		lock.err = current_err
		if current_err > RELOCK_ERROR then
			lock.bad += 1
			if lock.bad >= LOCK_AGREE then
				lock.locked, lock.agree, lock.bad = false, 0, 0
				vise.log("cinecam: projection lock lost, re-checking")
			end
		else
			lock.bad = 0
		end
		return
	end

	if best == nil or best_err > LOCK_ERROR then
		lock.agree = 0
		return
	end
	if best == lock.index then
		lock.agree += 1
	else
		lock.index, lock.agree = best, 1
	end
	lock.err = best_err
	if lock.agree >= LOCK_AGREE then
		lock.locked = true
		local c = COMBOS[lock.index]
		vise.log(string.format(
			"cinecam: projection locked (rot %s, fov %s, %s), error %.4f",
			if c.rot_rad then "radians" else "degrees",
			if c.fov_deg then "degrees" else "radians",
			if c.vertical then "vertical" else "horizontal",
			best_err
		))
	end
end

-- Replaces the read-back pose with the pose the mod set on its own camera this tick, which
-- the game renders this frame. Only used once the conventions are locked, since the raw
-- values have to be given in the game's units.
function Raster.override_pose(x: number, y: number, z: number, pitch_deg: number, yaw_deg: number, fov_deg: number, roll_deg: number?)
	if not lock.locked then
		return
	end
	local c = COMBOS[lock.index]
	raw_pitch = if c.rot_rad then math.rad(pitch_deg) else pitch_deg
	raw_yaw = if c.rot_rad then math.rad(yaw_deg) else yaw_deg
	local rd = roll_deg or 0
	raw_roll = if c.rot_rad then math.rad(rd) else rd
	raw_fov = if c.fov_deg then fov_deg else math.rad(fov_deg)
	cam.x, cam.y, cam.z = x, y, z
	cam.ok = apply_combo(lock.index)
end

function Raster.camera()
	return cam
end

-- Read only, before the overlay override. Unknown conventions cannot prove
-- that a rendered camera read belongs to any particular write.
function Raster.read_angles()
	if not cam.ok or not lock.locked then return nil end
	local combo = COMBOS[lock.index]
	local k = if combo.rot_rad then 180 / math.pi else 1
	return raw_pitch * k, raw_yaw * k, raw_roll * k, if combo.fov_deg then raw_fov else math.deg(raw_fov)
end

-- Normalized (0..1) screen position of a world point with the locked convention, or nil when
-- it is behind the camera or the camera is unknown.
function Raster.project(px: number, py: number, pz: number): (number?, number?)
	if not cam.ok then
		return nil, nil
	end
	local dx, dy, dz = px - cam.x, py - cam.y, pz - cam.z
	local d = dx * cam.fx + dy * cam.fy + dz * cam.fz
	if d < NEAR then
		return nil, nil
	end
	local x = dx * cam.rx + dy * cam.ry + dz * cam.rz
	local y = dx * cam.ux + dy * cam.uy + dz * cam.uz
	return 0.5 + 0.5 * x / (d * cam.tx), 0.5 - 0.5 * y / (d * cam.ty)
end

-- View-space depth of a world point (metres in front of the camera).
function Raster.depth(px: number, py: number, pz: number): number
	return (px - cam.x) * cam.fx + (py - cam.y) * cam.fy + (pz - cam.z) * cam.fz
end

function Raster.quality(): (number, boolean)
	return pitch, glow_ok
end

function Raster.overflowed(): boolean
	return overflow
end

function Raster.budget(): (number, number)
	return MAX_FILL_ROWS, MAX_FILL_WORK
end

-- Polygon input: flat array x, y, z, g (g = gradient position 0..1) for k vertices.
local function to_view(poly: { number }, k: number)
	local x0, y0, z0 = cam.x, cam.y, cam.z
	for i = 1, k do
		local b = (i - 1) * 4
		local dx, dy, dz = poly[b + 1] - x0, poly[b + 2] - y0, poly[b + 3] - z0
		vx[i] = dx * cam.rx + dy * cam.ry + dz * cam.rz
		vy[i] = dx * cam.ux + dy * cam.uy + dz * cam.uz
		vz[i] = dx * cam.fx + dy * cam.fy + dz * cam.fz
		vg[i] = poly[b + 4]
	end
end

-- Sutherland-Hodgman clip of the view-space polygon against depth >= NEAR.
local function clip_near(k: number): number
	local m = 0
	for i = 1, k do
		local j = if i == k then 1 else i + 1
		local zi, zj = vz[i], vz[j]
		local in_i, in_j = zi >= NEAR, zj >= NEAR
		if in_i then
			m += 1
			ox[m], oy[m], oz[m], og[m] = vx[i], vy[i], zi, vg[i]
		end
		if in_i ~= in_j then
			local t = (NEAR - zi) / (zj - zi)
			m += 1
			ox[m] = vx[i] + (vx[j] - vx[i]) * t
			oy[m] = vy[i] + (vy[j] - vy[i]) * t
			oz[m] = NEAR
			og[m] = vg[i] + (vg[j] - vg[i]) * t
		end
	end
	return m
end

local function to_screen(m: number)
	local w, h = if vw > 0 then vw else 1920, if vh > 0 then vh else 1080
	local tx, ty = cam.tx, cam.ty
	for i = 1, m do
		local d = oz[i]
		sx[i] = (0.5 + 0.5 * ox[i] / (d * tx)) * w
		sy[i] = (0.5 - 0.5 * oy[i] / (d * ty)) * h
		sg[i] = og[i]
	end
end

local function push_rect(x: number, y: number, w: number, h: number, r: number, g: number, b: number, a: number)
	if spans >= MAX_SPANS then
		overflow = true
		return
	end
	spans += 1
	local i = back_n
	back[i + 1], back[i + 2], back[i + 3], back[i + 4], back[i + 5] = 1, x, y, w, h
	back[i + 6], back[i + 7], back[i + 8], back[i + 9] = r, g, b, a
	back_n = i + 9
end

local function push_line(x1: number, y1: number, x2: number, y2: number, r: number, g: number, b: number, a: number, t: number)
	local i = back_n
	back[i + 1], back[i + 2], back[i + 3], back[i + 4], back[i + 5] = 2, x1, y1, x2, y2
	back[i + 6], back[i + 7], back[i + 8], back[i + 9], back[i + 10] = r, g, b, a, t
	back_n = i + 10
end

-- Fills a convex world-space polygon. Color runs from `bottom` (g = 0) to `top` (g = 1).
function Raster.fill(poly: { number }, k: number, top: { number }, bottom: { number }, alpha: number)
	if overflow or not cam.ok or alpha <= 0.003 or k < 3 then
		return
	end
	if fill_rows >= MAX_FILL_ROWS or fill_work >= MAX_FILL_WORK then
		overflow = true
		return
	end
	to_view(poly, k)
	local m = clip_near(k)
	if m < 3 then
		return
	end
	to_screen(m)

	local w, h = if vw > 0 then vw else 1920, if vh > 0 then vh else 1080
	local miny, maxy = math.huge, -math.huge
	for i = 1, m do
		local y = sy[i]
		if y < miny then
			miny = y
		end
		if y > maxy then
			maxy = y
		end
	end
	if maxy <= 0 or miny >= h or miny ~= miny or maxy ~= maxy then
		return
	end

	if pitch < 1 then
		pitch = 1
	end
	local p = pitch
	local tr, tg, tb = top[1], top[2], top[3]
	local br, bg, bb = bottom[1], bottom[2], bottom[3]
	local y = math.max(0, math.floor(miny / p) * p)
	local y_end = math.min(h, maxy)

	-- Coarsen this frame as soon as the remaining fill would crowd the tick budget.
	-- Waiting until end_frame is too late: one large close polygon can already stop the tick.
	for _ = 1, 4 do
		local est = if y_end > y then math.ceil((y_end - y) / p) else 0
		local heavy = est > 96 or fill_rows + est > ROW_SOFT or fill_work + est * m > WORK_SOFT
		if not heavy or pitch >= MAX_PITCH then
			break
		end
		pitch *= 2
		p = pitch
		y = math.max(0, math.floor(miny / p) * p)
	end

	while y < y_end do
		if fill_rows >= MAX_FILL_ROWS or fill_work + m > MAX_FILL_WORK then
			overflow = true
			return
		end
		fill_rows += 1
		fill_work += m
		local yc = y + p * 0.5
		local xl, xr, gl, gr = math.huge, -math.huge, 0, 0
		for i = 1, m do
			local j = if i == m then 1 else i + 1
			local y1, y2 = sy[i], sy[j]
			if (y1 <= yc and yc < y2) or (y2 <= yc and yc < y1) then
				local t = (yc - y1) / (y2 - y1)
				local x = sx[i] + (sx[j] - sx[i]) * t
				local g = sg[i] + (sg[j] - sg[i]) * t
				if x < xl then
					xl, gl = x, g
				end
				if x > xr then
					xr, gr = x, g
				end
			end
		end
		if xr > xl then
			local x0, x1 = math.max(0, xl), math.min(w, xr)
			if x1 - x0 > 0.25 then
				local g = math.clamp((gl + gr) * 0.5, 0, 1)
				push_rect(x0, y, x1 - x0, p, br + (tr - br) * g, bg + (tg - bg) * g, bb + (tb - bb) * g, alpha)
				if overflow then
					return
				end
			end
		end
		y += p
	end
end

-- Strokes the closed outline of a world-space polygon (near-clipped first).
function Raster.stroke(poly: { number }, k: number, rgb: { number }, alpha: number, thickness: number)
	if not cam.ok or alpha <= 0.003 or k < 2 then
		return
	end
	to_view(poly, k)
	local m = clip_near(k)
	if m < 2 then
		return
	end
	to_screen(m)
	for i = 1, m do
		local j = if i == m then 1 else i + 1
		-- The edge added by the near-plane clip lies on the clip plane: leave it out.
		if not (oz[i] == NEAR and oz[j] == NEAR) then
			push_line(sx[i], sy[i], sx[j], sy[j], rgb[1], rgb[2], rgb[3], alpha, thickness)
		end
	end
end

-- One world-space line segment, clipped to the near plane.
function Raster.segment(x1: number, y1: number, z1: number, x2: number, y2: number, z2: number, rgb: { number }, alpha: number, thickness: number)
	if not cam.ok or alpha <= 0.003 then
		return
	end
	local function view(x: number, y: number, z: number): (number, number, number)
		local dx, dy, dz = x - cam.x, y - cam.y, z - cam.z
		return dx * cam.rx + dy * cam.ry + dz * cam.rz, dx * cam.ux + dy * cam.uy + dz * cam.uz, dx * cam.fx + dy * cam.fy + dz * cam.fz
	end
	local ax, ay, az = view(x1, y1, z1)
	local bx, by, bz = view(x2, y2, z2)
	if az < NEAR and bz < NEAR then
		return
	end
	if az < NEAR then
		local t = (NEAR - az) / (bz - az)
		ax, ay, az = ax + (bx - ax) * t, ay + (by - ay) * t, NEAR
	elseif bz < NEAR then
		local t = (NEAR - bz) / (az - bz)
		bx, by, bz = bx + (ax - bx) * t, by + (ay - by) * t, NEAR
	end
	local w, h = (if vw > 0 then vw else 1920), (if vh > 0 then vh else 1080)
	local sx1 = (0.5 + 0.5 * ax / (az * cam.tx)) * w
	local sy1 = (0.5 - 0.5 * ay / (az * cam.ty)) * h
	local sx2 = (0.5 + 0.5 * bx / (bz * cam.tx)) * w
	local sy2 = (0.5 - 0.5 * by / (bz * cam.ty)) * h
	push_line(sx1, sy1, sx2, sy2, rgb[1], rgb[2], rgb[3], alpha, thickness)
end

-- Publishes this tick's commands and adapts quality to the fill budget.
function Raster.end_frame(dt: number)
	front, back = back, front
	front_n = back_n
	back_n = 0
	last_spans = spans
	last_fill_rows, last_fill_work = fill_rows, fill_work
	if overflow or fill_rows >= MAX_FILL_ROWS or fill_work >= MAX_FILL_WORK or spans >= MAX_SPANS then
		calm_time = 0
		overflow = true
		if pitch < MAX_PITCH then
			pitch = math.min(MAX_PITCH, math.max(2, pitch * 2))
		elseif glow_ok then
			glow_ok = false
		end
	elseif fill_work * (if pitch > 1 then 2 else 1) < WORK_SOFT and fill_rows * (if pitch > 1 then 2 else 1) < ROW_SOFT then
		calm_time += dt
		if calm_time > 2.0 then
			calm_time = 0
			if not glow_ok then
				glow_ok = true
			elseif pitch > 1 then
				pitch = math.max(1, pitch // 2)
			end
		end
	else
		calm_time = 0
	end
end

-- Drops anything published (the HUD draws nothing until the next end_frame with content).
function Raster.clear()
	front_n = 0
	back_n = 0
	last_spans = 0
end

-- HUD thread: replays the published commands.
function Raster.draw()
	local list, count = front, front_n
	local i = 1
	while i <= count do
		if list[i] == 1 then
			vise.ui.draw_rect(list[i + 1], list[i + 2], list[i + 3], list[i + 4], list[i + 5], list[i + 6], list[i + 7], list[i + 8], 0)
			i += 9
		else
			vise.ui.draw_line(list[i + 1], list[i + 2], list[i + 3], list[i + 4], list[i + 5], list[i + 6], list[i + 7], list[i + 8], list[i + 9])
			i += 10
		end
	end
end

function Raster.status(): string
	local c = COMBOS[lock.index]
	local conv = string.format(
		"rot %s, fov %s %s",
		if c.rot_rad then "rad" else "deg",
		if c.fov_deg then "deg" else "rad",
		if c.vertical then "vert" else "horiz"
	)
	if lock.locked then
		local roll_text = if roll.locked then (if roll.sign > 0 then ", roll +" else ", roll -") else ""
		return string.format("locked: %s%s (err %.4f)", conv, roll_text, lock.err)
	end
	return string.format("checking: %s", conv)
end

function Raster.span_status(): string
	return string.format("%d spans, pitch %d px%s", last_spans, pitch, if glow_ok then "" else ", glow off")
end

function Raster.fill_stats(): (number, number)
	return last_fill_rows, last_fill_work
end

return Raster
