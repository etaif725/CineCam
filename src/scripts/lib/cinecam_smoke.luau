--!nonstrict
-- Tire smoke: a small pool of world-space puffs. Each one is thrown off a slipping wheel,
-- slows down, spreads, rises and thins out. The overlay has no depth buffer, so the car's
-- own box hides puffs behind the body, and the tint follows the time of day.
local Raster = require("cinecam_raster")
local Smoke = {}

local YOUNG = { "cinecam_ui/cinecam_smoke_1a.png", "cinecam_ui/cinecam_smoke_2a.png",
	"cinecam_ui/cinecam_smoke_3a.png", "cinecam_ui/cinecam_smoke_4a.png" }
local OLD = { "cinecam_ui/cinecam_smoke_1b.png", "cinecam_ui/cinecam_smoke_2b.png",
	"cinecam_ui/cinecam_smoke_3b.png", "cinecam_ui/cinecam_smoke_4b.png" }
local CAP = 72
local STYLE = {
	mist = { life = .72, rate = 22, alpha = .2, spread = .9, cover = .36 },
	dense = { life = 1.5, rate = 36, alpha = .34, spread = 1.35, cover = .62 },
}
-- The game's own white smoke stays underneath. White puffs only add to it. A color has to
-- cover it, so colored puffs are bigger, last longer and hold their opacity.
local BIG, LONG, LIFT = 1.9, 1.3, .35
local NIGHT, DAY = { .38, .39, .43 }, { .88, .89, .91 }
local MAX_SIZE, MAX_COLOR = .42, .62 -- of the screen height
local FAST = 20 -- m/s: by here puffs live shorter, so more of them can cover the longer path
local STRIDE = 8

local pool = {}
for i = 1, CAP do pool[i] = { live = false } end
local wheels = {}
for i = 1, 4 do wheels[i] = { debt = 0 } end
local order = {}
local next_slot, live = 0, 0
local back, front = {}, {}
local front_n = 0
local tint = { .6, .61, .64 }
local paint = { { 1, 1, 1 }, { 1, 1, 1 } } -- left and right, already mixed with white
local vivid = { 0, 0 } -- how far each side is from white, 0..1
local light_age = math.huge

-- Its own sequence, so smoke never disturbs the random stream nitro uses.
local seed = 725
local function rand(a, b)
	seed = (seed * 16807) % 2147483647
	return a + (b - a) * seed / 2147483647
end

function Smoke.reset()
	for _, p in pool do p.live = false end
	for _, w in wheels do w.debt, w.x = 0, nil end
	live, front_n = 0, 0
end

-- mix: 0 is plain white smoke, 1 is the player's color alone.
function Smoke.paint(left, right, mix)
	for i = 1, 3 do
		paint[1][i] = 1 + (left[i] - 1) * mix
		paint[2][i] = 1 + (right[i] - 1) * mix
	end
	for side = 1, 2 do
		local c = paint[side]
		vivid[side] = math.clamp((1 - math.min(c[1], c[2], c[3])) * 1.6, 0, 1)
	end
end

local function update_light(dt)
	light_age += dt
	if light_age < 2 then return end
	light_age = 0
	local ok, hour = pcall(vise.native.call, "CLOCK::GET_CLOCK_HOURS", "->i32")
	local got, minute = pcall(vise.native.call, "CLOCK::GET_CLOCK_MINUTES", "->i32")
	if not ok or type(hour) ~= "number" then return end
	local t = hour + (if got and type(minute) == "number" then minute / 60 else 0)
	local day = math.clamp(math.min((t - 5) / 2.5, (21 - t) / 2.5), 0, 1)
	for i = 1, 3 do tint[i] = NIGHT[i] + (DAY[i] - NIGHT[i]) * day end
end

local function spawn(x, y, z, side, slip, car, style, pace, life)
	next_slot = next_slot % CAP + 1
	local p = pool[next_slot]
	p.paint = if side < 0 then 1 else 2
	local v = vivid[p.paint]
	local out, throw = side * rand(.5 - 1.1 * v, 1.5 + 4 * v), rand(1.2, 3) * slip
	p.live, p.age, p.life = true, 0, life * rand(.75, 1.1)
	p.x, p.y, p.z, p.ground = x, y, z, z
	-- Keep part of the car's motion. The tread throws the rest backward and out.
	p.vx = car.vx * .3 + car.rx * out - car.fx * throw
	p.vy = car.vy * .3 + car.ry * out - car.fy * throw
	p.vz = rand(.3, .9)
	p.grow = style.spread * (1.35 - .5 * pace) * rand(.8, 1.25) * (1 + (BIG - 1) * v)
	p.start = (.2 + .22 * pace) * (1 + .5 * v)
	p.wide = rand(.88, 1.14)
	p.alpha = (.35 + .65 * slip) * rand(.75, 1)
	p.alpha += (1 - p.alpha) * .6 * v
	p.shape = math.min(4, math.floor(rand(1, 5)))
end

local function emit(dt, car, axles, slips, style)
	local total = 0
	for i = 1, 4 do total += slips[i] end
	local pace = math.min(1, math.sqrt(car.vx * car.vx + car.vy * car.vy) / FAST)
	local life = style.life * (1 - .5 * pace) * (1 + (LONG - 1) * math.max(vivid[1], vivid[2]))
	-- Share the pool, so four smoking wheels never cut each other's puffs short.
	local rate = math.min(style.rate, CAP * .9 / (life * math.max(total, 1)))
	for i = 1, 4 do
		local w, slip = wheels[i], slips[i]
		local side = if i % 2 == 1 then -1 else 1
		local along = if i <= 2 then axles.front else -axles.rear
		local across, up = side * axles.track, axles.bottom
		local x = car.x + car.fx * along + car.rx * across + car.ux * up
		local y = car.y + car.fy * along + car.ry * across + car.uy * up
		local z = car.z + car.fz * along + car.uz * up
		if slip > .03 then
			local px, py, pz = w.x or x, w.y or y, w.z or z
			local due = w.debt + rate * slip * dt
			local n = math.min(4, math.floor(due))
			w.debt = due - math.floor(due)
			-- Spread this frame's puffs along the path the wheel just covered.
			for k = 1, n do
				local t = (k - rand(0, 1)) / n
				spawn(px + (x - px) * t, py + (y - py) * t, pz + (z - pz) * t, side, slip, car, style, pace, life)
			end
			w.x, w.y, w.z = x, y, z
		else
			w.debt, w.x = .99, nil -- the first puff of the next slide appears at once
		end
	end
end

-- Metres of car body between the camera and a point, from a ray against the measured box.
local function covered(car, axles, cx, cy, cz, p)
	local dx, dy, dz = p.x - car.x, p.y - car.y, p.z - car.z
	local a = dx * car.fx + dy * car.fy + dz * car.fz - cx
	local b = dx * car.rx + dy * car.ry - cy
	local c = dx * car.ux + dy * car.uy + dz * car.uz - cz
	local t0, t1 = 0, 1
	local function slab(from, delta, lo, hi)
		if math.abs(delta) < 1e-6 then
			if from < lo or from > hi then t1 = -1 end
			return
		end
		local u, v = (lo - from) / delta, (hi - from) / delta
		t0, t1 = math.max(t0, math.min(u, v)), math.min(t1, math.max(u, v))
	end
	slab(cx, a, -axles.back * .94, axles.nose * .94)
	slab(cy, b, -axles.half * .9, axles.half * .9)
	slab(cz, c, axles.bottom + .22, axles.top * .82)
	return math.max(0, t1 - t0) * math.sqrt(a * a + b * b + c * c)
end

local function nearer_last(a, b)
	return a.depth > b.depth
end

-- slips: front left, front right, rear left, rear right.
-- view: how much of the CineCam shot is showing. Effect strength softens white smoke only.
function Smoke.build(dt, car, axles, slips, mode, strength, view)
	view = view or strength
	local style = STYLE[mode]
	update_light(dt)
	if slips then emit(dt, car, axles, slips, style) end

	local cam = Raster.camera()
	local dx, dy, dz = cam.x - car.x, cam.y - car.y, cam.z - car.z
	local cx = dx * car.fx + dy * car.fy + dz * car.fz
	local cy = dx * car.rx + dy * car.ry
	local cz = dx * car.ux + dy * car.uy + dz * car.uz
	local drag = math.exp(-2.4 * dt)
	table.clear(order)
	live = 0
	for _, p in pool do
		if p.live then
			p.age += dt
			if p.age >= p.life then
				p.live = false
			else
				live += 1
				p.vx, p.vy = p.vx * drag, p.vy * drag
				p.vz += (.75 - .4 * vivid[p.paint] - p.vz) * (1 - drag)
				p.x, p.y, p.z = p.x + p.vx * dt, p.y + p.vy * dt, p.z + p.vz * dt
				p.depth = Raster.depth(p.x, p.y, p.z)
				if p.depth > 1.2 and p.depth < 60 then order[#order + 1] = p end
			end
		end
	end
	table.sort(order, nearer_last)

	local n = 0
	for _, p in order do
		local t = p.age / p.life
		local radius = p.start + p.grow * math.sqrt(t)
		-- Rest the puff on the road instead of sinking half of it into the asphalt.
		local sx, sy = Raster.project(p.x, p.y, math.max(p.z, p.ground + radius * .55))
		if sx and sx > -.4 and sx < 1.4 and sy > -.4 and sy < 1.4 then
			local tall = radius / (p.depth * cam.ty)
			local v = vivid[p.paint]
			local alpha = p.alpha * (style.alpha + (style.cover - style.alpha) * v) * (strength + (view - strength) * v)
			alpha *= math.min(1, p.age / .07) * (1 - t) ^ (1.4 - .4 * v)
			alpha *= math.min(1, (p.depth - 1.2) / 2.6) * math.min(1, (60 - p.depth) / 20)
			-- A puff too close to draw at full size thins out instead of popping.
			local limit = MAX_SIZE + (MAX_COLOR - MAX_SIZE) * v
			if tall > limit then alpha *= limit / tall end
			if alpha > .006 then
				alpha *= 1 - .94 * math.min(1, covered(car, axles, cx, cy, cz, p) / .9)
			end
			if alpha > .006 then
				tall = math.min(limit, tall)
				back[n+1], back[n+2], back[n+3], back[n+4] = sx, sy, tall * p.wide, tall
				back[n+5], back[n+6], back[n+7] = alpha, math.clamp((t - .15) / .5, 0, 1), p.shape
				back[n+8] = p.paint
				n += STRIDE
			end
		end
	end
	back, front = front, back
	front_n = n
end

function Smoke.draw(w, h)
	local image = vise.ui.draw_image
	if not image or w <= 0 or h <= 0 then return end
	local list = front
	for i = 1, front_n, STRIDE do
		local wide, tall, alpha, aged, shape = list[i+2] * h, list[i+3] * h, list[i+4], list[i+5], list[i+6]
		local x, y = list[i] * w - wide * .5, list[i+1] * h - tall * .5
		local young, old = alpha * (1 - aged), alpha * aged
		local color = paint[list[i+7]]
		-- Thick color reads as unlit gray at night without a little lift.
		local up = LIFT * vivid[list[i+7]]
		local r = (tint[1] + (1 - tint[1]) * up) * color[1]
		local g = (tint[2] + (1 - tint[2]) * up) * color[2]
		local b = (tint[3] + (1 - tint[3]) * up) * color[3]
		if young > .004 then image(YOUNG[shape], x, y, wide, tall, r, g, b, young) end
		if old > .004 then image(OLD[shape], x, y, wide, tall, r, g, b, old) end
	end
end

function Smoke.live()
	return live
end

return Smoke
