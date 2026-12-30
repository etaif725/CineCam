--!nonstrict
-- Travel for route matching and camera intent. Never move the pose or ask the game
-- for another transform. The result is shared and valid until the next update.
local Motion = {}

local WINDOW = 1 / 30 -- seconds per displacement, even at high script tick rates
local STILL_TIME = 0.25
local SNAP_DISTANCE = 30
local SPEED_RATE = 6 -- same response as the original single-displacement estimate

local out = {
	speed = 0, vx = 0, vy = 0, -- planar m/s
	confident = false,
	fresh = false, -- one new displacement, not a repeated tick
	span = 0, -- seconds in that displacement
	accel = 0, -- m/s² along the road, including grade
	turn_rate = 0, -- travel direction, radians/s positive left
}

local vehicle, clock
local x, y, z -- last position for jump and duplicate detection
local ax, ay, az -- start of the open window
local elapsed, still = 0, 0
local prev_span, prev_dist, prev_road = 0, 0, 0

function Motion.reset()
	vehicle, clock, x = nil, nil, nil
	elapsed, still, prev_span = 0, 0, 0
	out.speed, out.vx, out.vy = 0, 0, 0
	out.accel, out.turn_rate, out.span = 0, 0, 0
	out.confident, out.fresh = false, false
end

local function anchor(ctx)
	Motion.reset()
	vehicle, clock = ctx.veh, ctx.clock
	x, y, z = ctx.px, ctx.py, ctx.pz
	ax, ay, az = x, y, z
	return out
end

function Motion.update(dt: number, ctx)
	if not ctx.in_vehicle or not ctx.veh then
		Motion.reset()
		return out
	end
	local step = ctx.game_step or dt
	local gap = if ctx.clock and clock then ctx.clock - clock else dt
	if not x or vehicle ~= ctx.veh or gap < 0 or gap > STILL_TIME
		or not (dt > 0 and dt <= STILL_TIME and step > 0 and step <= STILL_TIME) then
		return anchor(ctx)
	end
	clock = ctx.clock
	out.fresh = false
	local dx, dy, dz = ctx.px - x, ctx.py - y, ctx.pz - z
	if dx * dx + dy * dy + dz * dz > SNAP_DISTANCE * SNAP_DISTANCE then
		return anchor(ctx)
	end

	elapsed += step
	if dx * dx + dy * dy <= 1e-8 then
		still += step
		if still >= STILL_TIME then
			-- Standstill cannot provide a direction. Keep rolling the anchor
			-- forward so the next launch doesn't include time spent parked.
			anchor(ctx)
			still = STILL_TIME
		end
		return out
	end
	if still < STILL_TIME and still + step > STILL_TIME then return anchor(ctx) end
	x, y, z = ctx.px, ctx.py, ctx.pz
	still = 0
	if elapsed + 1e-6 < WINDOW then return out end

	dx, dy, dz = x - ax, y - ay, z - az
	ax, ay, az = x, y, z
	local span = elapsed
	elapsed = 0
	local dist = math.sqrt(dx * dx + dy * dy)
	local road = math.sqrt(dist * dist + dz * dz) / span
	if dist < 1e-4 then return anchor(ctx) end

	if prev_span > 0 then
		-- A late read borrows distance from its neighbor. Pair their lengths
		-- for speed, but use the newest direction so a real bend starts now.
		local total = span + prev_span
		local speed = (prev_dist + dist) / total
		out.speed += (speed - out.speed) * (1 - math.exp(-SPEED_RATE * span))
		-- Chord velocities are centered at the midpoint of each interval.
		out.accel = (road - prev_road) * 2 / total
		local angle = math.atan2(out.vx * dy - out.vy * dx, out.vx * dx + out.vy * dy)
		local rate = math.clamp(angle * 2 / total, -math.pi, math.pi)
		out.turn_rate += (rate - out.turn_rate) * (1 - math.exp(-10 * span))
		out.confident = true
	else
		out.speed = dist / span
	end
	out.vx, out.vy = dx * out.speed / dist, dy * out.speed / dist
	out.span, out.fresh = span, true
	prev_span, prev_dist, prev_road = span, dist, road
	return out
end

return Motion
