--!nonstrict
-- Neon turn chevrons (FSD V15 style). A level row of glowing ">" objects stands across the far
-- side of the next turn, like the chevron board on the outside of a bend: side by side, facing
-- the approaching car, every tip pointing into the turn, above the car roofs and under any
-- bridge. A U-turn gets the U-turn sign instead: chevrons up, over and down toward its side.
-- A light runs along them like a neon sign.
--
-- Once per turn: route detections (every 250 ms) feed a tracker. Once a turn is picked, its
-- row is planted on the road at the corner (where the approach meets the exit, snapped to the
-- nearest road node) and every chevron's pose is worked out once. From then on nothing moves
-- them: not the GPS wobbling, not the camera. They ease out before the car reaches the turn
-- (Hide closer than), and that turn is never shown again. A different turn has to be seen on
-- several refreshes in a row before the arrows switch, and a switch cross-fades.
--
-- The chevrons are real objects from vicecam_props, so the game draws them with depth: cars,
-- people and buildings in front cover them. The script spends a handful of native calls a
-- tick on them (the lights and the glow), never a scanline fill.

local Props = require("vicecam_props")
local Config = require("vicecam_config")
local Route = require("vicecam_route")

local Arrows = {}

local OWNER = "arrows"
local PER_ARROW = 2 -- chevrons nested into one arrow, like ">>"
local PAIR = 0.55 -- chevron lengths between the two chevrons of an arrow
local GROUP = 1.9 -- chevron lengths from one arrow to the next
local FAR_SIDE = 4.0 -- metres past the corner, along the approach, where the row stands
local OUTSIDE = 1.0 -- metres the row's middle sits off the approach line, away from the turn
local U_AHEAD = 2.0 -- metres past the far end of a U-turn where its sign stands
local LIFT = 2.6 -- metres from the road to the lowest chevron's bottom, clear of car roofs
local MIN_LIFT = 2.1 -- the lowest a bridge may push a chevron before the row stays hidden
local DECK_GAP = 0.4 -- metres kept between a chevron's top and a deck above it
local DECK_THICK = 1.0 -- a deck's underside, below the surface the ground query finds
local CEILING_REACH = 14.0
local NODE_SNAP = 12.0 -- a road node further than this from the corner is not trusted
local PULSE_PERIOD = 1.2
local PAST_START, PAST_END = -1.0, -5.0

-- Neon look
local LIGHT_INTENSITY = 9.0
local BREATHE = 0.12
local STRIKE_TIME = 0.7 -- a neon sign flickers on: seconds of flicker when the row lights up
local STRIKE = { 0.9, 0.1, 0.7, 0.05, 1.0, 0.25, 0.85, 1.0 }

-- Tracker
local MATCH_DISTANCE = 15.0
local ADOPT_REFRESHES = 2
local SWITCH_REFRESHES = 3
local MISS_GRACE = 1.2
local VIS_RATE = 5.0
local SWAP_RATE = 9.0
local DONE_RATE = 9.0
local TURN_STARTED_COS = math.cos(math.rad(25)) -- the car has swung this far off the approach
local TURN_STARTED_RANGE = 40.0 -- metres before the turn where the swing check applies

local track = {
	active = false,
	x = 0.0, y = 0.0, z = 0.0, ax = 0.0, ay = 1.0, -- the detected turn point and approach
	cx = 0.0, cy = 0.0, -- the corner the row is planted on
	side = "left",
	uturn = false,
	angle = 0.0,
	vis = 0.0,
	switching = false,
	done = false, -- the car has started this turn: fade out and never show it again
	miss_since = nil :: number?,
	ahead = 0.0,
	alpha = 0.0,
	row = nil :: any, -- slots in pulse order, from the outside tip into the turn
	lit_at = nil :: number?,
}
local done_turn: any = nil -- the last turn faded out as started, so it is not picked up again
local pending: any = nil
local pending_count = 0
local last_detection: any = nil

local function approach(current: number, target: number, rate: number, dt: number): number
	return current + (target - current) * (1 - math.exp(-rate * dt))
end

local function smoothstep(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Row -----------------------------------------------------------------------------------------

local function release_row()
	local row = track.row
	if row ~= nil then
		for _, slot in row.slots do
			if slot.h ~= nil then
				Props.release(slot.h)
				slot.h = nil
			end
		end
	end
	track.row = nil
	track.lit_at = nil
end

-- Plants the row on the road at the corner and works out every chevron's pose, once.
local function solve_row(arrows: number)
	release_row()
	local ax, ay = track.ax, track.ay
	local tx, ty
	if track.side == "left" then
		tx, ty = -ay, ax
	else
		tx, ty = ay, -ax
	end
	local fx, fy = -ax, -ay -- the face looks back down the approach, at the car

	local cx, cy, cz = track.cx, track.cy, track.z
	local nx, ny = Props.road_node(cx, cy, cz)
	if nx ~= nil and (nx - cx) ^ 2 + (ny - cy) ^ 2 < NODE_SNAP * NODE_SNAP then
		cx, cy = nx, ny
	end
	track.cx, track.cy = cx, cy

	local llo, lhi = Props.extent(tx, ty, 0, fx, fy, 0, tx, ty, 0)
	local length = math.max(0.1, lhi - llo)
	local pair, group = length * PAIR, length * GROUP

	-- Each slot: where it stands, its height over the row's base and its tip.
	-- Slot 1 comes first, on the side away from the turn, and the light runs from it toward
	-- the turn.
	local slots = {}
	if track.uturn then
		-- Over the top of the U-turn sign: rising on the side away from the turn, falling on
		-- the turn side, one arrow every 180 / arrows degrees.
		local radius = math.max(length * 1.2, group * arrows / math.pi)
		local mx, my = cx + ax * U_AHEAD, cy + ay * U_AHEAD
		for g = 1, arrows do
			local mid = math.pi * (g - 0.5) / arrows
			for j = 1, PER_ARROW do
				local a = mid + (j - (PER_ARROW + 1) * 0.5) * pair / radius
				local c, s = math.cos(a), math.sin(a)
				table.insert(slots, {
					x = mx - tx * radius * c,
					y = my - ty * radius * c,
					rise = radius * s,
					tx = tx * s,
					ty = ty * s,
					tz = c,
				})
			end
		end
	else
		local mx, my = cx + ax * FAR_SIDE - tx * OUTSIDE, cy + ay * FAR_SIDE - ty * OUTSIDE
		for g = 1, arrows do
			for j = 1, PER_ARROW do
				local off = (g - (arrows + 1) * 0.5) * group + (j - (PER_ARROW + 1) * 0.5) * pair
				table.insert(slots, { x = mx + tx * off, y = my + ty * off, rise = 0, tx = tx, ty = ty, tz = 0 })
			end
		end
	end

	-- The row stays in one piece: one base for all of it, high enough over the highest road
	-- under it, then lowered as a whole to fit under a bridge.
	local ground_top = -math.huge
	for _, slot in slots do
		slot.ground = Props.road_surface(slot.x, slot.y, cz)
		slot.lo, slot.hi = Props.extent(slot.tx, slot.ty, slot.tz, fx, fy, 0, 0, 0, 1)
		ground_top = math.max(ground_top, slot.ground - (slot.rise + slot.lo))
	end
	local base = ground_top + LIFT
	local room, clear_at = math.huge, 0
	for _, slot in slots do
		local under = Props.ceiling(slot.x, slot.y, slot.ground, CEILING_REACH, DECK_THICK)
		if under ~= nil then
			local spare = under - DECK_GAP - (base + slot.rise + slot.hi)
			if spare < room then
				room, clear_at = spare, under - slot.ground
			end
		end
	end
	local row = { hidden = false, why = "", fx = fx, fy = fy, uturn = track.uturn, arrows = arrows, slots = {}, gen = Props.generation() }
	-- Limit the pulse to the spacing between neighbouring faces, even on a U-turn.
	row.light_range = math.min(pair, 1.0)
	if room < 0 then
		base += room
		if base < ground_top + MIN_LIFT - 1e-3 then
			row.hidden = true
			row.why = string.format("no room under the bridge (%.1f m clear)", clear_at)
		end
	end
	for _, slot in slots do
		local z = base + slot.rise
		local centre = z + (slot.lo + slot.hi) * 0.5
		table.insert(row.slots, {
			x = slot.x,
			y = slot.y,
			z = centre,
			tx = slot.tx,
			ty = slot.ty,
			tz = slot.tz,
			ground = slot.ground,
			bottom = z + slot.lo,
			top = z + slot.hi,
		})
	end
	track.row = row
end

-- Tracker -----------------------------------------------------------------------------------

local function same_turn(a, x: number, y: number, side: string): boolean
	local dx, dy = a.x - x, a.y - y
	return dx * dx + dy * dy < MATCH_DISTANCE * MATCH_DISTANCE and a.side == side
end

local function adopt(turn)
	track.active = true
	track.x, track.y, track.z = turn.x, turn.y, turn.z
	track.cx, track.cy = turn.cx or turn.x, turn.cy or turn.y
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
	solve_row(Config.values.arrow_count)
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
	release_row()
	track.active = false
	track.vis = 0
	track.alpha = 0
	track.switching = false
	track.miss_since = nil
end

-- Visibility for the distance to the turn. Inside the show distance the row is fully on.
-- Fade-out starts later, over a short stretch before the hide distance, and finishes after
-- the car passes the turn.
local function distance_window(d: number, cfg): number
	if d > cfg.show_distance then
		return 0
	end
	local near = 1
	if cfg.hide_distance > 0 then
		local fade = math.max(1, cfg.fade_distance)
		local out = math.max(4, math.min(fade, cfg.hide_distance) * 0.5)
		near = smoothstep((d - cfg.hide_distance) / out)
	end
	local past = smoothstep((d - PAST_END) / (PAST_START - PAST_END))
	return near * past
end

-- Drawing ------------------------------------------------------------------------------------

local function neon(clock: number, lit: number, cfg): number
	local t = clock - lit
	local flick = if t >= STRIKE_TIME then 1 else STRIKE[math.clamp(math.floor(t / STRIKE_TIME * #STRIKE) + 1, 1, #STRIKE)]
	local breathe = 1 - BREATHE + BREATHE * math.sin(clock * 2 * math.pi / (PULSE_PERIOD * 2))
	return cfg.arrow_opacity * flick * breathe
end

local function draw_light(x: number, y: number, z: number, color, range: number, intensity: number)
	if intensity > 0.05 then
		local r, g, b = math.floor(color[1] * 255 + 0.5), math.floor(color[2] * 255 + 0.5), math.floor(color[3] * 255 + 0.5)
		pcall(vise.native.call, "GRAPHICS::DRAW_LIGHT_WITH_RANGE", "v3,i32,i32,i32,f32,f32->",
			x, y, z, r, g, b, range, intensity)
	end
end

local function show_row(ctx, cfg, fade: number, color)
	local row = track.row
	if row == nil then
		return
	end
	local visible = fade > 0.003 and not row.hidden
	-- Keep the pool filled even before the row is on screen, so it can appear complete.
	Props.demand(OWNER, if row.hidden then 0 else #row.slots)
	if not visible then
		for _, slot in row.slots do
			if slot.h ~= nil then
				Props.release(slot.h)
				slot.h = nil
			end
		end
		track.lit_at = nil
		return
	end
	-- Wait until every chevron has an object. A partial row is not the shot.
	local ready = true
	for _, slot in row.slots do
		slot.h = Props.acquire(OWNER, slot.h)
		if slot.h == nil then
			ready = false
		end
	end
	if not ready then
		track.lit_at = nil
		return
	end
	if track.lit_at == nil then
		track.lit_at = ctx.clock
	end

	-- The highlight is global. Keep the route RGB intact and animate only
	-- the local light intensity, never the channels shared with road pieces.
	Props.set_highlight(color[1], color[2], color[3])

	-- Fade to zero before handing the pulse to the next actual chevron.
	-- The props already glow, so there is no standing light between them.
	local phase = ((ctx.clock - track.lit_at) / PULSE_PERIOD % 1) * #row.slots
	local active = math.floor(phase) + 1
	-- Full opacity while the row is on. Partial alpha is only for the short fade-out,
	-- because the game dithers anything see-through.
	local body = if fade > 0.97 then 1 else fade
	for i, slot in row.slots do
		local h = slot.h
		if h ~= nil then
			Props.pose(h, slot.x, slot.y, slot.z, slot.tx, slot.ty, slot.tz, row.fx, row.fy, 0)
			local shown = Props.show(h, body)
			if shown and i == active and cfg.glow > 0 then
				local brightness = neon(ctx.clock, track.lit_at, cfg)
				local wave = math.sin(math.pi * (phase % 1)) ^ 2
				local range = row.light_range
				local ahead = 0.7 * range
				-- Reduce power with distance squared for small, tightly spaced models.
				local intensity = LIGHT_INTENSITY * range ^ 2 * brightness * cfg.glow * body * wave
				draw_light(slot.x + row.fx * ahead, slot.y + row.fy * ahead, slot.z, color, range, intensity)
			end
		end
	end
end

-- Called when the player leaves the vehicle: a fresh drive starts clean.
function Arrows.reset()
	deactivate()
	Props.release_owner(OWNER)
	done_turn = nil
	pending = nil
	pending_count = 0
	last_detection = nil
end

-- ctx: in_vehicle, px, py, clock. route: Route.current(). combat_factor: 0..1.
function Arrows.build(dt: number, ctx, cfg, route, combat_factor: number)
	-- A missed turn on a live route gets grace. A cleared route has no turn to keep.
	if not ctx.in_vehicle or not cfg.arrows_enabled or route.source == nil then
		if track.active or track.row ~= nil or pending ~= nil or done_turn ~= nil or last_detection ~= nil then
			Arrows.reset()
		end
		Props.demand(OWNER, 0)
		return
	end

	-- Feed the tracker once per route refresh (each refresh is a new table or nil).
	if route.turn ~= last_detection then
		last_detection = route.turn
		on_detection(route.turn, ctx.clock)
	end
	if not track.active then
		track.alpha = 0
		Props.demand(OWNER, 0)
		return
	end
	local row = track.row
	if row == nil or row.arrows ~= cfg.arrow_count or row.gen ~= Props.generation() or row.uturn ~= track.uturn then
		-- The count changed, the model's real size is known now, or the turn proved a U-turn.
		solve_row(cfg.arrow_count)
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
	if by_distance and target >= 0.999 then
		-- Appear in full. The animated glow starts on that same frame.
		track.vis = 1
	else
		track.vis = approach(track.vis, target, rate, dt)
		if by_distance and track.vis > target then
			-- Fading with distance follows the distance curve exactly (it is already smooth), so
			-- the arrows are fully gone at the hide distance and never trail into the turn.
			track.vis = target
		end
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
			Props.demand(OWNER, 0)
			return
		elseif track.miss_since ~= nil then
			deactivate()
			Props.demand(OWNER, 0)
			return
		end
	end

	local fade = track.vis * combat_factor
	track.alpha = fade * cfg.arrow_opacity
	show_row(ctx, cfg, fade, route.color)
end

-- The route colour the arrows use right now (the road band shares it).
function Arrows.color(): { number }
	return Route.current().color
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
	if track.row ~= nil and track.row.hidden then
		extra ..= ", " .. track.row.why
	end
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

-- Read-only view of the tracker and its row (debugging and tests).
function Arrows.state()
	return track
end

return Arrows
