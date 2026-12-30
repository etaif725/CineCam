--!nonstrict
-- Cutaways for Cinematic chase. Chase runs underneath every cut, so returning home means
-- leaving this frame's solved lens alone. Never feed a move into its spring.
local Collision = require("cinecam_collision")
local Director = {}

local OPENING, BETWEEN, SETTLE = 2.5, 3.6, 0.8
-- Arc in degrees from the rear, stand-off and rise in metres. Each move
-- keeps one focal length, including when the time to a turn changes.
local moves = {
	{ name = "quarter", duration = 3.2, from = 32, to = 56, radius = 8.5, rise = 1.0, fov = 48 },
	{ name = "side", duration = 2.8, from = 78, to = 102, radius = 7.6, rise = 0.55, fov = 52 },
	{ name = "wide", duration = 4.0, from = 52, to = 23, radius = 13, rise = 4.4, fov = 48 },
	{ name = "front", duration = 2.5, from = 162, to = 176, radius = 7.8, rise = 0.85, fov = 50 },
}
local bend = { name = "bend", duration = 3.6, from = 48, to = 17, radius = 12, rise = 4, fov = 51 }
local pass = { name = "pass", duration = 2.8, from = 61, to = 96, radius = 9, rise = 1.4, fov = 55 }
local s = {}

local function home(reason, hold)
	if s.move then Collision.clear_movie() end
	if s.live then s.side = -s.side end
	s.move, s.live, s.elapsed = nil, false, 0
	s.reason, s.hold = reason, hold
end

function Director.reset()
	home("opening", OPENING)
	s.next, s.side, s.straight = 1, 1, 0
	s.returning = nil
end
Director.reset()

function Director.shot(): string
	return if s.live then s.move.name else "home"
end

function Director.reading()
	if s.returning then return "returning", "turn" end
	if s.live then return "active", s.move.name end
	return "home", s.reason
end

function Director.status(): string
	if s.returning then return "home: recovering from turn" end
	if s.live then
		return string.format("%s %.1f/%.1f s", s.move.name, s.elapsed, s.move.duration)
	end
	return "home: " .. s.reason
end

-- Reserve chase time before braking. A hairpin needs three seconds, so
-- with six seconds left a side move fits but a full quarter move does not.
local function window(preview, speed)
	if not preview or not preview.fresh or not preview.confident or not preview.turn then
		return math.huge
	end
	local turn = preview.turn
	if turn.in_progress then return 0 end
	local eta = turn.eta
	local travel = turn.ahead / speed
	local uncertainty = if eta == math.huge then 0.6 else math.min(0.6, math.abs(eta - travel) * 0.5)
	local margin = 1 + 2 * math.min(1, math.abs(turn.angle) / 150) + uncertainty
	return math.max(0, math.min(eta, travel) - margin)
end

local function roadVeto(ctx)
	if ctx.driveReleased then return "takeover" end
	local view = ctx.roadView
	if not view then return nil end
	if view.arrival then return "arrival" end
	if view.abort then return "pass aborted" end
	if view.signal then return "traffic light" end
	if view.hazard then return view.hazard end
	if view.phase and view.phase ~= "alongside" then return "lane change" end
	if not view.fresh then return "waiting for road" end
	if not view.clear then return "traffic" end
	return nil
end

-- Only a confirmed trip can open a shot through a maneuver. The pass
-- controller uses positive left, while the camera offset is positive right.
local function maneuver(ctx, rig)
	local view, preview = ctx.roadView, ctx.preview
	if not (ctx.autodrive and view and view.clear and preview and preview.fresh and preview.confident) then return end
	local turn = preview.turn
	if view.phase == "alongside" then
		if not turn or window(preview, math.max(1, rig.speed)) >= pass.duration then
			return pass, -view.passSide
		end
	elseif turn and not turn.uturn and math.abs(turn.angle) <= 65
		and turn.start and turn.finish and preview.progress and turn.finish > turn.start
		and (turn.in_progress or turn.eta <= 1.5) then
		local motion = ctx.motion
		if not (motion and motion.fresh and motion.confident) then return end
		local signed = motion.turn_rate * math.sign(turn.angle)
		if signed < math.rad(-2) or (turn.in_progress and signed < math.rad(1)) then return end
		if s.move ~= bend and turn.finish - preview.progress < rig.speed * 1.2 then return end
		return bend, math.sign(turn.angle)
	end
end

local function veto(ctx, rig, dynamics, interrupted, rate)
	if ctx.boat or rig.boat or rig.heli or rig.plane then return "vehicle" end
	local motion = ctx.motion
	if ctx.brake or (ctx.autodrive and motion and motion.confident and motion.fresh and motion.accel < -4.5) then
		return "braking"
	end
	if ctx.rear_hold or rig.behind or rig.looking_lr or rig.looking_ud
		or math.abs(rig.look) > math.rad(2) or math.abs(rig.look_pitch) > 2 then return "look" end
	if interrupted == true or interrupted == 1 or ctx.menu or ctx.driver == false then return "interrupted" end
	if dynamics.catching then return "nitro" end
	local road = roadVeto(ctx)
	if road then return road end
	if rig.reverse_view or rig.reversing or rig.flip > 0.02 then return "reverse" end
	if rig.burnout > 0.02 or rig.spin_k > 0.02 or math.abs(dynamics.slip) > math.rad(10) then return "slide" end
	if rig.speed < 9 then return "slow" end
	if math.abs(ctx.steer or 0) > 0.5 or rate > math.rad(18) then return "steering" end
	return nil
end

-- Try the planned angle first. If it won't fit, take the longest shorter
-- move that will. Don't consume a slot while waiting for the road to open.
local function choose(room, approach)
	if approach and moves[1].duration <= room then return 1 end
	local best = nil
	for offset = 0, #moves - 1 do
		local index = (s.next - 1 + offset) % #moves + 1
		local move = moves[index]
		if move.duration <= room and (move.name ~= "front" or s.straight >= SETTLE) then
			if offset == 0 then return index end
			if not best or move.duration > moves[best].duration then best = index end
		end
	end
	return best
end

local function position(rig, preview)
	local m = s.move
	local k = s.elapsed / m.duration
	if m == bend then
		local turn = preview.turn
		local progress = math.clamp((preview.progress - turn.start) / (turn.finish - turn.start), 0, 1)
		k = 0.5 * (k + progress)
	end
	local angle = math.rad(m.from + (m.to - m.from) * k * k * (3 - 2 * k))
	local top = if rig.bike or rig.bicycle then math.max(1.7, rig.top) else rig.top
	local scale = math.max(0.82, rig.length / 4.8, rig.width / 2.4, (top - rig.bottom) / 2.3)
	local back = m.radius * scale * math.cos(angle)
	local side = m.radius * scale * math.sin(angle) * s.side
	local x = rig.ax - rig.hx * back + rig.hy * side
	local y = rig.ay - rig.hy * back - rig.hx * side
	local aim = rig.az + (top + rig.bottom) * 0.5 + 0.12
	local z = aim + m.rise * scale - back * math.tan(rig.car_pitch)
	return x, y, z, aim
end

local function turn_rate(ctx, dynamics)
	local rate = math.abs(dynamics.yaw_rate)
	if ctx.motion and ctx.motion.confident then rate = math.max(rate, math.abs(ctx.motion.turn_rate)) end
	return rate
end

-- A steering veto ends the edit immediately. Carry its last camera offset
-- around the moving car on the way home, before the normal collision solve.
-- A manual look, brake or gameplay handoff always wins over that return.
function Director.recover(dt, ctx, rig, dynamics, interrupted, x, y, z)
	if not s.live and not s.returning then return x, y, z end
	local rate = turn_rate(ctx, dynamics)
	local reason = veto(ctx, rig, dynamics, interrupted, rate)
	if roadVeto(ctx) or ctx.brake or ctx.menu or rig.behind or rig.looking_lr or rig.looking_ud or rig.reversing
		or rig.flip > 0.02 or ctx.focus or rig.blend_out or reason == "look" or reason == "braking" then
		s.returning = nil
		return x, y, z
	end
	if s.live then
		local front = s.move.name == "front" and (math.abs(ctx.steer or 0) >= 0.12 or rate >= math.rad(3))
		if reason ~= "steering" and reason ~= "slide" and reason ~= "nitro" and not front then return x, y, z end
		s.returning = { angle = s.angle, elapsed = 0 }
		home(reason or "front needs straight travel", BETWEEN)
	end
	local r = s.returning
	r.elapsed += dt
	local dx, dy = x - rig.ax, y - rig.ay
	local goal = math.atan2(dx, -dy)
	local delta = (goal - r.angle + math.pi) % (2 * math.pi) - math.pi
	local limit = math.rad(200) * dt
	r.angle += math.clamp(delta, -limit, limit)
	local k = math.min(1, r.elapsed / 0.48)
	k = k * k * (3 - 2 * k)
	if k == 1 and math.abs(delta) <= limit then
		s.returning = nil
		return x, y, z
	end
	local radius = s.radius + (math.sqrt(dx^2 + dy^2) - s.radius) * k
	rig.view_yaw = math.deg(r.angle) + ((rig.view_yaw - math.deg(goal) + 180) % 360 - 180) * k
	rig.pitch = s.pitch + (rig.pitch - s.pitch) * k
	rig.roll *= k
	rig.fov = s.fov + (rig.fov - s.fov) * k
	return rig.ax + math.sin(r.angle) * radius, rig.ay - math.cos(r.angle) * radius,
		rig.az + s.height + (z - rig.az - s.height) * k
end

function Director.update(dt: number, ctx, rig, dynamics, interrupted: boolean | number)
	s.hold = math.max(0, s.hold - dt)
	if s.returning then
		s.straight, s.hold = 0, BETWEEN
		return
	end
	local rate = turn_rate(ctx, dynamics)
	local reason = veto(ctx, rig, dynamics, interrupted, rate)
	local room = window(ctx.preview, math.max(1, rig.speed))
	local event, side = maneuver(ctx, rig)
	if s.move == bend or s.move == pass then
		if event ~= s.move or side ~= s.side then reason = reason or "maneuver ended" end
	elseif ctx.roadView and ctx.roadView.phase and (s.move or not event) then
		reason = reason or "lane change"
	end
	if event and (not s.move or s.move == event) then room = math.huge end
	if reason or room == 0 then
		s.straight = 0
		home(reason or "turn", if s.live then BETWEEN else math.max(s.hold, SETTLE))
		return
	end
	local straight = math.abs(ctx.steer or 0) < 0.12 and rate < math.rad(3)
		and math.abs(dynamics.slip) < math.rad(4)
	s.straight = if straight then s.straight + dt else 0
	if s.hold > 1e-6 then return end

	if s.live then
		s.elapsed += dt
		local left = s.move.duration - s.elapsed
		if left <= 1e-6 then
			home("between shots", BETWEEN)
			return
		elseif left > room + 1e-6 or (s.move.name == "front" and not straight) then
			home(if left > room + 1e-6 then "turn window" else "front needs straight travel", BETWEEN)
			return
		end
	elseif s.move and (s.move.duration > room or (s.move.name == "front" and not straight)) then
		-- The probe waited while the car moved. Its answer cannot authorize
		-- a different angle, and the shot still needs its entire duration.
		home("turn window", 0)
	end
	if not s.move then
		if event then
			s.index, s.move, s.side = nil, event, side
		else
			local approach = room < 5 and ctx.preview.turn
			local index = choose(room, approach)
			if not index then
				s.reason = if room < 2.5 then "turn window" else "front needs straight travel"
				return
			end
			if approach and index == 1 then s.side = math.sign(approach.angle) end
			s.index, s.move = index, moves[index]
		end
		Collision.clear_movie()
	end

	local x, y, z, aim = position(rig, ctx.preview)
	local fraction = Collision.movie_clearance(ctx, rig, x, y, z)
	if fraction == nil then
		if s.live then home("probe expired", BETWEEN) else s.reason = "waiting for " .. s.move.name .. " probe" end
		return
	elseif fraction < 1 then
		if not s.live and s.index then
			s.next, s.side = s.index % #moves + 1, -s.side
		end
		home("blocked " .. s.move.name, if s.live then BETWEEN else SETTLE)
		return
	end
	if not s.live then
		s.live = true
		if s.index then s.next = s.index % #moves + 1 end
	end
	local dx, dy = rig.ax - x, rig.ay - y
	rig.x, rig.y, rig.cz = x, y, z
	s.angle, s.radius, s.height = math.atan2(-dx, dy), math.sqrt(dx^2 + dy^2), z - rig.az
	rig.view_yaw = math.deg(s.angle)
	rig.pitch = math.deg(math.atan2(aim - z, s.radius))
	rig.roll, rig.fov = 0, s.move.fov
	s.pitch, s.fov = rig.pitch, rig.fov
end

return Director
