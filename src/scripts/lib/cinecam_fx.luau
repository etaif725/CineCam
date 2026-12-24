--!nonstrict
-- Drawn nitro effects: 3D wind streaks in the world, and white speed lines racing outward
-- from the car's spot on screen.
--
-- The wind streaks are world-space lines queued through cinecam_raster, so they keep real
-- parallax and draw under the arrows. The speed lines are screen-space: the tick prepares them
-- here (normalized to the screen) and the HUD callback only draws them.

local Raster = require("cinecam_raster")
local Dynamics = require("cinecam_dynamics")

local Fx = {}

local VIS_RATE = 6.0

-- Wind streaks: a pool of world-space lines spawned ahead of the car and left behind it.
local WIND_COUNT = 40
local WIND_MIN_SPEED = 10.0 -- m/s
local WIND_AHEAD_MIN, WIND_AHEAD_MAX = 8.0, 45.0 -- metres ahead along the travel direction
local WIND_SIDE_MIN, WIND_SIDE_MAX = 2.5, 7.0 -- metres out from the car's path
local WIND_LOW, WIND_HIGH = 0.3, 3.5 -- metres above the car's origin
local WIND_LEN = 0.06 -- seconds of travel each streak shows
local WIND_LIFE = 2.0
local WIND_FADE_IN = 0.15
local WIND_BEHIND = 8.0 -- metres behind the car before a streak is recycled
local WIND_RGB = { 0.85, 0.95, 1.0 }
local WIND_ALPHA = 0.55

-- Edge streaks: white radial lines in the outer ring of the screen (fractions of the half-diagonal).
local EDGE_COUNT = 28
local EDGE_START_MIN, EDGE_START_MAX = 0.55, 0.8
local EDGE_TRAVEL = 0.5
local EDGE_LEN_MIN, EDGE_LEN_MAX = 0.08, 0.18
local EDGE_LIFE_MIN, EDGE_LIFE_MAX = 0.18, 0.32
local EDGE_ALPHA = 0.55

-- Speed lines radiate from the car's spot on screen. R is the distance from there to the
-- farthest screen corner, and radii below are fractions of it.
local CENTER_RATE = 6.0
local CENTER_X_MIN, CENTER_X_MAX = 0.3, 0.7
local CENTER_Y_MIN, CENTER_Y_MAX = 0.35, 0.75
local CENTER_DEFAULT_X, CENTER_DEFAULT_Y = 0.5, 0.55
local CAR_LIFT = 0.8 -- metres above the vehicle origin the lines are centred on

local vis = 0.0

local wind = {}
for i = 1, WIND_COUNT do
	wind[i] = { live = false, x = 0.0, y = 0.0, z = 0.0, age = 0.0, len_k = 1.0 }
end

local edges = {}
for i = 1, EDGE_COUNT do
	edges[i] = { angle = 0.0, start = 0.0, len = 0.0, life = 0.0, age = 1.0 }
end

-- Published screen effects (double buffered like the raster commands).
-- Edge lines: angle, r_from, r_to, alpha (radii as fractions of the half-diagonal).
local EDGE_STRIDE = 4
local back_edges: { number } = {}
local front_edges: { number } = {}
local back_n, front_n = 0, 0
local center_x, center_y = CENTER_DEFAULT_X, CENTER_DEFAULT_Y
local front_cx, front_cy = CENTER_DEFAULT_X, CENTER_DEFAULT_Y
local wind_live = 0

local function approach(current: number, target: number, rate: number, dt: number): number
	return current + (target - current) * (1 - math.exp(-rate * dt))
end

local function rand(a: number, b: number): number
	return a + (b - a) * math.random()
end

function Fx.reset()
	vis = 0
	for _, p in wind do
		p.live = false
	end
	for _, e in edges do
		e.age = 1
		e.life = 0
	end
	back_n, front_n = 0, 0
	center_x, center_y = CENTER_DEFAULT_X, CENTER_DEFAULT_Y
	front_cx, front_cy = center_x, center_y
	wind_live = 0
end

local function spawn_wind(p, ctx, dx: number, dy: number, near: boolean)
	local ahead = rand(if near then 2.0 else WIND_AHEAD_MIN, WIND_AHEAD_MAX)
	local rx, ry = dy, -dx -- right of the travel direction
	local lateral, height
	if math.random() < 0.2 then
		lateral = rand(-3.0, 3.0)
		height = rand(WIND_HIGH, WIND_HIGH + 1.5)
	else
		lateral = rand(WIND_SIDE_MIN, WIND_SIDE_MAX) * (if math.random() < 0.5 then -1 else 1)
		height = rand(WIND_LOW, WIND_HIGH)
	end
	p.live = true
	p.x = ctx.px + dx * ahead + rx * lateral
	p.y = ctx.py + dy * ahead + ry * lateral
	p.z = ctx.pz + height
	p.age = 0
	p.len_k = rand(0.6, 1.4)
end

local function build_wind(dt: number, ctx, strength: number, show: boolean)
	local st = Dynamics.state()
	wind_live = 0
	if not show or st.speed < WIND_MIN_SPEED then
		for _, p in wind do
			p.live = false
		end
		return
	end
	local dx, dy = st.vx / st.speed, st.vy / st.speed
	local want = math.floor(WIND_COUNT * st.boost + 0.5)
	local cam = Raster.camera()
	local len = st.speed * WIND_LEN
	for i, p in wind do
		if p.live then
			p.age += dt
			local along = (p.x - ctx.px) * dx + (p.y - ctx.py) * dy
			local off = math.abs((p.x - ctx.px) * dy - (p.y - ctx.py) * dx)
			if p.age > WIND_LIFE or along < -WIND_BEHIND or off > 12 or Raster.depth(p.x, p.y, p.z) < 0.5 then
				p.live = false
			end
		end
		if i <= want and not p.live then
			-- Early in a burst the pool fills all at once, so some start close to the car.
			spawn_wind(p, ctx, dx, dy, st.boost < 0.7)
		elseif i > want then
			p.live = false
		end
		if p.live and cam.ok then
			local depth = Raster.depth(p.x, p.y, p.z)
			local near_fade = math.clamp((depth - 1) / 3, 0, 1)
			local far_fade = math.clamp(1 - (depth - 30) / 20, 0, 1)
			local a = WIND_ALPHA * strength * math.min(1, p.age / WIND_FADE_IN) * near_fade * far_fade
			if a > 0.003 then
				local l = len * p.len_k
				local thick = 1.2 + 1.6 * math.clamp(1 - depth / 30, 0, 1)
				Raster.segment(p.x, p.y, p.z, p.x - dx * l, p.y - dy * l, p.z, WIND_RGB, math.min(1, a), thick)
				wind_live += 1
			end
		end
	end
end

local function build_edges(dt: number, boost: number, strength: number, show: boolean)
	back_n = 0
	for _, e in edges do
		e.age += dt
		if e.age >= e.life then
			if show then
				e.angle = rand(0, 2 * math.pi)
				e.start = rand(EDGE_START_MIN, EDGE_START_MAX)
				e.len = rand(EDGE_LEN_MIN, EDGE_LEN_MAX)
				e.life = rand(EDGE_LIFE_MIN, EDGE_LIFE_MAX)
				e.age = rand(0, e.life * 0.3)
			else
				e.life = 0
			end
		end
		if show and e.life > 0 then
			local t = e.age / e.life
			local a = EDGE_ALPHA * strength * boost * math.sin(math.pi * t)
			if a > 0.003 then
				local r0 = e.start + EDGE_TRAVEL * t
				local i = back_n
				back_edges[i + 1], back_edges[i + 2], back_edges[i + 3], back_edges[i + 4] = e.angle, r0, r0 + e.len * boost, math.min(1, a)
				back_n = i + EDGE_STRIDE
			end
		end
	end
end

-- Once per tick, between Raster.begin_frame and Arrows.build (so arrows draw on top).
-- view: 0..1 how much of the CineCam view is on screen.
function Fx.build(dt: number, ctx, cfg, view: number)
	vis = approach(vis, if ctx.in_vehicle and not ctx.boat then view else 0, VIS_RATE, dt)
	local st = Dynamics.state()
	local strength = math.min(1.5, cfg.fx_strength) * vis
	local boost = st.boost
	local active = cfg.nos_enabled and boost > 0.01 and strength > 0.01

	build_wind(dt, ctx, strength, active and cfg.nos_wind)
	build_edges(dt, boost, strength, active and cfg.nos_streaks)

	-- The lines radiate from the car's spot on screen (held inside the middle of the screen).
	local tx, ty = CENTER_DEFAULT_X, CENTER_DEFAULT_Y
	if ctx.in_vehicle then
		local sx, sy = Raster.project(ctx.px, ctx.py, ctx.pz + CAR_LIFT)
		if sx ~= nil and sy ~= nil and sx - sx == 0 and sy - sy == 0 then
			tx = math.clamp(sx, CENTER_X_MIN, CENTER_X_MAX)
			ty = math.clamp(sy, CENTER_Y_MIN, CENTER_Y_MAX)
		end
	end
	center_x = approach(center_x, tx, CENTER_RATE, dt)
	center_y = approach(center_y, ty, CENTER_RATE, dt)

	back_edges, front_edges = front_edges, back_edges
	back_n, front_n = 0, back_n
	front_cx, front_cy = center_x, center_y
end

-- Centre of the tunnel in pixels, and the distance from it to the farthest screen corner.
local function tunnel(w: number, h: number): (number, number, number)
	local cx, cy = front_cx * w, front_cy * h
	local dx, dy = math.max(cx, w - cx), math.max(cy, h - cy)
	return cx, cy, math.sqrt(dx * dx + dy * dy)
end

-- HUD: the color grade is gone. Kept so an older HUD path still has a draw call to make.
function Fx.draw_under(_w: number, _h: number) end

-- HUD: white speed lines, drawn over the arrows.
function Fx.draw_over(w: number, h: number)
	local list, count = front_edges, front_n
	if count == 0 or w <= 0 or h <= 0 then
		return
	end
	local cx, cy, radius = tunnel(w, h)
	local thick = math.max(1, 2 * h / 1080)
	local i = 1
	while i <= count do
		local c, s = math.cos(list[i]), math.sin(list[i])
		local r0, r1 = list[i + 1] * radius, list[i + 2] * radius
		local x0, y0, x1, y1 = cx + c * r0, cy + s * r0, cx + c * r1, cy + s * r1
		vise.ui.draw_line(x0, y0, x1, y1, 1, 1, 1, list[i + 3], thick)
		i += EDGE_STRIDE
	end
end

function Fx.status(): string
	return string.format("wind %d, streaks %d", wind_live, front_n // EDGE_STRIDE)
end

-- For the offline tests.
function Fx.counts(): (number, number)
	return wind_live, front_n // EDGE_STRIDE
end

return Fx
