--!nonstrict
-- One estimate per active car. Never write learned values into a shared profile.
local Handling = {}

local function grounded(call, veh)
	return call("VEHICLE::IS_VEHICLE_ON_ALL_WHEELS", "h->b", veh) == true
		and call("ENTITY::HAS_ENTITY_COLLIDED_WITH_ANYTHING", "h->b", veh) == false
end

local function observe(h, kind, value, span)
	if h.kind ~= kind then
		h.kind, h.time, h.sum = kind, 0, 0
	end
	h.time += span
	h.sum += value * span
	if h.time < 0.4 then return end
	local mean = h.sum / h.time
	h.kind = nil
	if kind == "brake" then
		-- Learn weak brakes faster than strong ones. Leave a margin for grade.
		local target = math.clamp(mean*0.9, 4, 9)
		h.brake += (target-h.brake) * (if target<h.brake then 0.55 else 0.15)
	elseif kind == "pull" then
		h.pull += (math.clamp(mean,0,10)-h.pull)*0.4
	else
		-- A clean turn proves a lower bound, not the maximum grip. Only
		-- sustained lateral slip justifies lowering the current estimate.
		local grip = 6*h.corner^2
		local target = if kind=="slip" then math.min(grip,mean*0.9) else math.max(grip,mean)
		h.corner = math.sqrt((grip+(math.clamp(target,6,12)-grip)*0.25)/6)
	end
end

function Handling.update(t, ctx, call, dt)
	if not t.profile.unrestricted then
		t.handling = nil
		return
	end
	local h, m = t.handling, ctx.motion
	if not h then
		h = table.clone(t.profile)
		h.pull, h.cooldown = 0, 0
		t.handling = h
	end
	local rotating = t.lastDrift and not t.lastDrift.aligned and t.driftWait > 0
	if t.handbrake or rotating or ctx.nitro or t.boost or ctx.menu or dt <= 0 or dt > 0.1 or not m.confident
		or t.offroad then
		h.kind, h.cooldown = nil, 0.5
		return
	end
	if not m.fresh then return end
	local span = m.span
	if not (span > 0 and span <= 0.1 and math.abs(m.accel) < 19 and m.speed > 5) then
		h.kind = nil
		return
	end
	h.cooldown = math.max(0,h.cooldown-span)
	if h.cooldown > 0 or h.unavailable then return end
	local ok, clean = pcall(grounded, call, t.veh)
	if not ok or not clean then
		h.kind, h.cooldown, h.unavailable = nil, 0.5, not ok
		return
	end
	local lateral = math.abs(m.turn_rate)*m.speed
	-- Compare planar headings so a steep grade cannot masquerade as slip.
	local forward = math.sqrt(ctx.fx^2+ctx.fy^2)
	local alignment = (ctx.fx*m.vx + ctx.fy*m.vy)/(m.speed*math.max(forward,0.1))
	if lateral < 2 and alignment > 0.995 then
		if t.footBrake and m.accel < -2 then
			return observe(h,"brake",-m.accel,span)
		elseif not t.footBrake and t.speed == h.max and m.accel > 1 then
			return observe(h,"pull",m.accel,span)
		end
	elseif not t.footBrake and not t.pass and lateral > 6 and alignment > 0.96 then
		return observe(h,if alignment < 0.99 then "slip" else "grip",lateral,span)
	end
	h.kind = nil
end

-- Travel direction can reveal a ramp even when the GPS polyline is straight.
function Handling.rampLimit(h, m)
	if m.confident and m.speed > 18 and math.abs(m.turn_rate or 0) > 0.42 then
		local severity = math.clamp((math.abs(m.turn_rate)-0.42)/0.75,0,1)
		return 29-11*severity
	end
	return h.max
end

return Handling
