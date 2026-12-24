--!nonstrict
-- The road band: the GPS route laid on the asphalt in the route colour, the whole time a route
-- is set, from a few car lengths ahead out to the show distance.
--
-- It is a chain of glowing chevron objects lying flat on the road, tips along the route
-- (cinecam_props). Each piece keeps its place in the world once it is laid: a route refresh
-- only drops the pieces the route no longer passes and adds new ones at the far end, so the
-- band never slides with the GPS and never moves with the camera. Cars drive over it and
-- cover it, since the game draws it. On water the pieces sit just above the surface.

local Props = require("cinecam_props")
local Route = require("cinecam_route")
local Config = require("cinecam_config")

local Road = {}

local OWNER = "road"
local STEP = 4.0 -- metres between pieces
local MAX_PIECES = 24
local START = 8.0 -- metres ahead of the car where the band starts, clear of the bonnet
local KEEP_OFF = 2.0 -- a piece further than this off the refreshed route goes
local SEARCH_BACK, SEARCH_AHEAD = 10.0, 20.0 -- route stretch searched around the band
local LIFT = 0.03 -- metres between the road and a piece's underside
local WATER_LIFT = 0.08 -- metres between calm water and a piece's underside
local RELAYOUT_MOVE = 1.0 -- metres the car moves before the band is laid out again
local FADE_RATE = 6.0
local FADE_GONE = 0.04 -- still easing out: keep the piece, the last few percent are invisible

local pieces: { any } = {}
local last_version = -1
local last_gen = -1
local last_x, last_y = math.huge, math.huge
local reach = 0.0

local function release(p)
	if p.h ~= nil then
		Props.release(p.h)
		p.h = nil
	end
end

local function clear()
	for _, p in pieces do
		release(p)
	end
	table.clear(pieces)
	reach = 0
end

-- A piece lying on the road at distance s along the route, or nil where the route has no
-- direction.
local function new_piece(s: number)
	local x, y, z = Route.point_at(s)
	local hx, hy = Route.heading_at(s)
	if hx == 0 and hy == 0 then
		return nil
	end
	local gz, nx, ny, nz, _, on_water = Props.road_surface(x, y, z)
	-- The tip runs along the route, in the road's slope.
	local d = hx * nx + hy * ny
	local tx, ty, tz = hx - nx * d, hy - ny * d, -nz * d
	local len = math.sqrt(tx * tx + ty * ty + tz * tz)
	if len < 1e-4 then
		return nil
	end
	tx, ty, tz = tx / len, ty / len, tz / len
	local lo, hi = Props.extent(tx, ty, tz, nx, ny, nz, nx, ny, nz)
	local up = (hi - lo) * 0.5 + (if on_water then WATER_LIFT else LIFT)
	return {
		x = x + nx * up,
		y = y + ny * up,
		z = gz + nz * up,
		ground = gz,
		tx = tx, ty = ty, tz = tz,
		nx = nx, ny = ny, nz = nz,
		s = s,
		fade = 0.0,
		h = nil :: string?,
		posed = nil :: string?,
	}
end

-- Keeps every piece the route still passes ahead of the car and fills the gaps at STEP.
local function layout(s0: number, cfg, lead: number)
	local total = Route.length()
	local range = math.min(cfg.show_distance, STEP * MAX_PIECES)
	local last = math.min(s0 + range, total - 1)
	local first = s0 + lead

	local kept = {}
	for _, p in pieces do
		local s, off = Route.project(p.x, p.y, p.ground, s0 - SEARCH_BACK, last + SEARCH_AHEAD)
		-- A piece the car has reached stays until it fades out. Dropping it here is what made
		-- the near end vanish in one frame, and at speed the band is laid out every frame.
		local easing_out = p.fade > FADE_GONE and s < first and s >= s0 - 40
		if off <= KEEP_OFF and s <= last + STEP * 0.5 and (s >= first - 0.05 or easing_out) then
			p.s = s
			table.insert(kept, p)
		else
			release(p)
		end
	end
	table.sort(kept, function(a, b)
		return a.s < b.s
	end)

	local out = {}
	-- Anchor the last chevron one metre before the GPS endpoint. A fading piece behind
	-- the lead must not consume the only remaining slot.
	local final = first <= last and last - first < STEP
	local cursor = if final then last else first
	local i = 1
	-- Even with no space for a new piece, keep the last ones until their fade finishes.
	while (cursor <= last or (kept[i] and kept[i].s < first)) and #out < MAX_PIECES do
		local k = kept[i]
		if k ~= nil and k.s < cursor + STEP * 0.5 then
			i += 1
			if k.s >= cursor - STEP * 0.5 and (not final or k.s >= first - 0.05) then
				table.insert(out, k)
				cursor = k.s + STEP
			elseif k.fade > FADE_GONE and k.s < first then
				table.insert(out, k) -- fading out in front of the car
			else
				release(k) -- too close behind the piece before it
			end
		else
			local p = new_piece(cursor)
			if p ~= nil then
				table.insert(out, p)
			end
			cursor += STEP
		end
	end
	for j = i, #kept do
		release(kept[j])
	end
	pieces = out
	reach = math.max(0, cursor - s0)
end

function Road.reset()
	clear()
	Props.release_owner(OWNER)
	last_version = -1
	last_x, last_y = math.huge, math.huge
end

-- ctx: in_vehicle, px, py, pz, clock. route: Route.current(). combat_factor: 0..1.
function Road.build(dt: number, ctx, cfg, route, combat_factor: number)
	if not ctx.in_vehicle or not cfg.road_enabled or route.source == nil or Route.length() < STEP then
		if #pieces > 0 then
			Road.reset()
		end
		Props.demand(OWNER, 0)
		return
	end

	local moved = (ctx.px - last_x) ^ 2 + (ctx.py - last_y) ^ 2 > RELAYOUT_MOVE * RELAYOUT_MOVE
	if Props.generation() ~= last_gen then
		last_gen = Props.generation()
		clear() -- the model's real size is known: lay the band again at the right height
		moved = true
	end
	-- Leave room for a final chevron on a short approach even when the normal
	-- eight-metre lead would consume the entire remaining route.
	local lead = math.clamp((Route.length() - route.s) * 0.5, 4, START)
	if route.version ~= last_version or moved then
		last_version = route.version
		last_x, last_y = ctx.px, ctx.py
		layout(route.s, cfg, lead)
	end

	local alpha = combat_factor * cfg.road_opacity
	Props.demand(OWNER, if alpha > 0.003 then #pieces else 0)
	if alpha > 0.003 and #pieces > 0 then
		local color = route.color
		Props.set_highlight(color[1], color[2], color[3])
	end
	local kf = 1 - math.exp(-FADE_RATE * dt)
	local flen = math.max(1e-3, math.sqrt(ctx.fx * ctx.fx + ctx.fy * ctx.fy))
	local hx, hy = ctx.fx / flen, ctx.fy / flen
	for _, p in pieces do
		-- Solid or gone: the game dithers a see-through object, so partial alpha is only
		-- passed through while a piece fades in or out.
		local ahead = (p.x - ctx.px) * hx + (p.y - ctx.py) * hy
		-- Measure the lead along the route. A diagonal GPS segment can put the
		-- first piece just below eight metres on the vehicle's forward axis.
		local target = if ahead > 0 and p.s - route.s >= lead - 0.05 then alpha else 0
		p.fade += (target - p.fade) * kf
		if p.fade > FADE_GONE then
			local h = Props.acquire(OWNER, p.h)
			if h ~= p.h then
				p.h = h
				p.posed = nil
			end
			if h ~= nil then
				if p.posed ~= h then
					Props.pose(h, p.x, p.y, p.z, p.tx, p.ty, p.tz, p.nx, p.ny, p.nz)
					p.posed = h
				end
				Props.show(h, p.fade)
			end
		elseif p.h ~= nil then
			release(p)
		end
	end
end

-- Read-only view of the laid pieces (debugging and tests).
function Road.pieces(): { any }
	return pieces
end

function Road.status(): string
	if #pieces == 0 then
		return "off" .. (if Config.values.road_enabled then ", no route" else " (menu)")
	end
	local shown = 0
	for _, p in pieces do
		if p.h ~= nil then
			shown += 1
		end
	end
	return string.format("%d pieces over %s, %d placed", #pieces, Config.format_distance(reach), shown)
end

return Road
