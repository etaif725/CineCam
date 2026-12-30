--!nonstrict
-- GTA owns steering at every speed. Measure clearance in the lane frame at entry.
local Surface = require("cinecam_surface")
local Pass = {}
local WIDTH = 3.6
local REAR_CLEARANCE = 9

local function log(text)
	vise.log("cinecam: Auto Drive test: pass " .. text)
end

-- Reserve space beyond the queue before moving out. A gap that lies
-- beyond the next turn is useless, even when the passing lane is empty.
local function returnSlot(t,call,ctx,lead,preview)
	local speed = ctx.motion.speed
	-- Budget acceleration only for a moving lead and only after departure.
	local passSpeed = math.max(speed,12)
	local delay = 0
	if not lead.queue then
		local gain = math.min(6, math.max(0,t.profile.max-speed), math.max(2,(t.handling.pull or 0)*1.5))
		passSpeed = speed+gain
		delay = gain*2
	end
	local closing = passSpeed - math.max(0,lead.speed)
	if closing < 1.5 then return nil end
	-- The probe measured the rear bumper, but completion checks the
	-- other car's origin. Budget another half car before the rear margin.
	local first = (lead.gap+t.sensor.front+2.5+REAR_CLEARANCE+delay)*passSpeed/closing
	local room = math.clamp(speed*0.85,12,23)
	local last = math.min(240,t.remaining-12)
	if t.plan then last = math.min(last,t.plan.straight) end
	if preview.turn then last = math.min(last,preview.turn.ahead-math.max(6,speed*0.5)) end
	local start = first
	for d = first, last, 3 do
		local x,y = ctx.px+d*ctx.fx, ctx.py+d*ctx.fy
		local z = ctx.pz+d*(ctx.fz or 0)
		if call("PATH::IS_POINT_ON_ROAD","v3,h->b",x,y,z,t.veh) ~= true
			or call("ENTITY::_IS_ANY_ENTITY_NEAR_POINT","i32,v3,f32->b",2,x,y,z,1.65) ~= false
			or call("ENTITY::_IS_ANY_ENTITY_NEAR_POINT","i32,v3,f32->b",1,x,y,z,1.65) ~= false then
			start = d+3
		elseif d-start >= room then
			return d, start
		end
	end
	return nil
end

-- Check the actual line between lanes, not just the two lane centres.
-- Leave our own box out of the vehicle occupancy query.
local function free(t, call, ctx, x, y, z, radius)
	if call("PATH::IS_POINT_ON_ROAD", "v3,h->b", x,y,z,t.veh) ~= true then return false end
	local dx, dy = x-ctx.px, y-ctx.py
	local side = math.abs(dx*ctx.fy-dy*ctx.fx) - t.sensor.width
	local endGap = math.abs(dx*ctx.fx+dy*ctx.fy) - t.sensor.front - 0.4
	for kind = 1, 3 do
		local r = if kind == 2 then math.min(radius, math.max(side,endGap)) else radius
		if r > 0 and call("ENTITY::_IS_ANY_ENTITY_NEAR_POINT","i32,v3,f32->b",kind,x,y,z,r) ~= false then
			return false
		end
	end
	return true
end

local function diagonal(t,call,ctx,p,span,home,from)
	local dx,dy = ctx.px-p.x,ctx.py-p.y
	local offset = if from then p.side*WIDTH else dy*p.fx-dx*p.fy
	local ox = if from then p.x+from*p.fx-offset*p.fy else ctx.px
	local oy = if from then p.y+from*p.fy+offset*p.fx else ctx.py
	local oz = ctx.pz + (if from then from-dx*p.fx-dy*p.fy else 0)*(ctx.fz or 0)
	local shift = (if home then 0 else p.side*WIDTH) - offset
	local steps = math.ceil(span/2.5)
	for i = 1,steps do
		local u = i/steps
		local d, lateral = span*u, shift*u*u*(3-2*u)
		local x = ox + d*p.fx - lateral*p.fy
		local y = oy + d*p.fy + lateral*p.fx
		if not free(t,call,ctx,x,y,oz+d*(ctx.fz or 0),1.35) then return false end
	end
	return true
end

-- A through route can outlast the lane beside the queue. Require an
-- actual open cross street and a traversable diagonal to the far side.
local function throughExit(t,call,ctx,p,forward)
	local d = p.cut + 4
	local x,y,z = p.x+d*p.fx, p.y+d*p.fy, ctx.pz+(d-forward)*(ctx.fz or 0)
	for side = -1,1,2 do
		for offset = 7,15,4 do
			local px,py = x-side*offset*p.fy, y+side*offset*p.fx
			if not free(t,call,ctx,px,py,z,2.1) then return false end
		end
	end
	return diagonal(t,call,ctx,p,p.slot-p.cut,true,p.cut)
end

-- A queue can fill the original lane right up to the corner. In that
-- case reserve the turn itself instead of insisting on an early merge.
-- Trace the inside arc from the passing lane onto the GPS exit vector.
local function turnExit(t, call, ctx, p, turn)
	if not turn or turn.uturn or math.abs(turn.angle) < 45 or math.abs(turn.angle) > 112
		or math.sign(turn.angle) ~= p.side or not (turn.cx and turn.cy and turn.z and turn.ax and turn.ay and turn.ex and turn.ey)
		or p.fx*turn.ax+p.fy*turn.ay < 0.94 or math.abs(turn.z-ctx.pz) > 3
		or p.side*(p.fx*turn.ey-p.fy*turn.ex) < 0.6 then return false end
	local dx,dy = turn.cx-p.x,turn.cy-p.y
	local entry = dx*p.fx+dy*p.fy
	if math.abs(dx*p.fy-dy*p.fx) > 2.5 or entry < p.departure+9 or entry > 95
		or t.remaining < turn.ahead+25 or (p.corner and math.abs(entry-p.corner)>3) then return false end
	local x = p.x + entry*p.fx - p.side*WIDTH*p.fy
	local y = p.y + entry*p.fy + p.side*WIDTH*p.fx
	for i = 0, 8 do
		local u = i / 8
		local a, b = (1-u)^2, u^2
		local px = x - a*8*p.fx + b*(turn.cx + turn.ex*13 - x)
		local py = y - a*8*p.fy + b*(turn.cy + turn.ey*13 - y)
		if not free(t,call,ctx,px,py,turn.z,1.65) then return false end
	end
	-- A crossing car may reach the arc from either direction.
	for side = -1,1,2 do
		for d = 5,17,4 do
			local px,py = x+side*d*turn.ex,y+side*d*turn.ey
			for kind = 1,2 do
				if call("ENTITY::_IS_ANY_ENTITY_NEAR_POINT","i32,v3,f32->b",kind,px,py,turn.z,2.1) ~= false then return false end
			end
		end
	end
	p.corner, p.slot = entry, entry-8
	return true
end

local function clear(t, call, ctx, p, forward, home, retreat)
	local shift = if home then 0 else p.side*WIDTH
	local x = p.x + forward*p.fx - shift*p.fy
	local y = p.y + forward*p.fy + shift*p.fx
	local z = ctx.pz
	-- Sample behind the door as well as the length of the proposed pass.
	local reach = if retreat then 4.5 elseif home then math.clamp(ctx.motion.speed*1.5,18,42)
		elseif p.cut then math.max(0,p.cut-forward)
		elseif p.corner then math.max(0,p.slot-forward)
		else math.clamp(math.max(p.slot-forward, ctx.motion.speed*2),18,240)
	-- A closing car can arrive well before we've passed the group. Look
	-- beyond the merge point on the opposing side, without demanding
	-- straight pavement beyond a planned turn.
	local horizon = if not home and p.side == 1 and not p.corner then reach+30 else reach
	-- Before crossing the lane line, look beyond the blind spot for
	-- vehicles closing from the rear. Do not require road behind a junction.
	if not home and p.phase == "out" then
		local rear = math.clamp(18-ctx.motion.speed*0.4,9,18)
		for d = 9,rear,3 do
			if call("ENTITY::_IS_ANY_ENTITY_NEAR_POINT","i32,v3,f32->b",2,
				x-d*p.fx,y-d*p.fy,z-d*(ctx.fz or 0),1.65) ~= false then return false end
		end
	end
	for d = if home then -4.5 else -6, horizon, 3 do
		local px, py = x+d*p.fx, y+d*p.fy
		local height = z+d*(ctx.fz or 0)
		if d > reach then
			if call("ENTITY::_IS_ANY_ENTITY_NEAR_POINT","i32,v3,f32->b",2,px,py,height,1.65) ~= false then return false end
			continue
		end
		if not free(t,call,ctx,px,py,height,1.65) then return false end
	end
	return true
end

local function finish(t, why)
	if not t.pass then return end
	log(why)
	t.lastPass = t.pass.vehicle
	t.passReason = why
	t.retryQueue = t.pass.abort=="no lateral progress" or t.pass.abort=="side occupied"
	t.pass = nil
	t.passDelay, t.passCandidate = 1, nil
end

-- Validate the vehicle's centre independently of where a ray clipped
-- its body. Keep using the original lane frame once we turn away.
local function targetPosition(native,ctx,vehicle,lane)
	if not native.handle_valid(vehicle) then return nil end
	local x,y,z = native.call("ENTITY::GET_ENTITY_COORDS","h,b->v3",vehicle,true)
	if not (math.abs(z-ctx.pz) < 2.5) then return nil end
	local dx,dy = x-lane.x,y-lane.y
	local left = dy*lane.fx-dx*lane.fy
	return (x-ctx.px)*lane.fx+(y-ctx.py)*lane.fy,math.abs(left),left
end

-- A staggered queue can overlap one bumper edge and miss the centre.
-- Require a single handle, repeated sweeps and independent lane overlap.
local function overlaps(lead,queue)
	return lead and (lead.centred or (queue and lead.single and lead.queue))
end

local function wantsPass(t,native,ctx,lead,dt)
	local m = ctx.motion
	local speed = m.speed
	local queued = lead and lead.queue and speed<5
	if not lead or lead.vehicle ~= t.lastPass then
		t.passAbsent = (t.passAbsent or 0)+dt
		if t.passAbsent > 1.5 then t.lastPass,t.retryQueue = nil,nil end
	else
		t.passAbsent = 0
		-- A failed approach can end at a standstill behind the same NPC.
		-- Permit one fresh lane check once stopped, never flicker on the move.
		if queued and t.retryQueue and speed<0.5 and t.passDelay<=0 and t.retried~=lead.vehicle then
			t.retried,t.lastPass,t.retryQueue = lead.vehicle,nil,nil
		end
	end
	if not overlaps(lead,queued) or lead.crossing or lead.opposing or lead.vehicle == t.lastPass
		or lead.facing < 0.94 or math.abs(lead.across) > 0.9 or lead.gap < 5
		or lead.gap >= math.clamp(speed*3.2,40,150)
		or (not queued and (speed-lead.speed < 2.5 or lead.gap < (speed-lead.speed)*0.6 or not m.confident
			or math.abs(m.turn_rate) > 0.1 or ctx.fx*m.vx+ctx.fy*m.vy < 0.985*speed)) then
		t.passCandidate,t.passReason = nil,"no unambiguous slower lead"
		return false
	end
	local c = t.passCandidate
	if not c or c.vehicle ~= lead.vehicle or c.queued ~= queued then
		c = {vehicle=lead.vehicle, queued=queued, first=lead.gap, age=0, samples=0,
			x=ctx.px,y=ctx.py,fx=ctx.fx,fy=ctx.fy}
		t.passCandidate,t.passReason = c,"confirming lead"
	end
	c.age += dt
	if c.last == lead then return false end
	local ahead, offset, left = targetPosition(native,ctx,lead.vehicle,c)
	local maxOffset = if queued then math.min(1.75,t.sensor.width+0.5) else 1.05
	if not ahead or ahead <= 0 or offset > maxOffset or c.fx*ctx.fx+c.fy*ctx.fy < 0.995
		or (c.last and lead.gap > c.last.gap+0.5) then
		t.passCandidate,t.passReason = nil,"lead outside lane or receding"
		return false
	end
	c.maxOffset,c.left = maxOffset,left
	c.samples += 1
	c.last = lead
	if t.passDelay > 0 or c.samples < 3 then return false end
	if queued then return c.age >= 0.4 end
	return c.age >= (if lead.queue then 0.35 else 0.22) and c.first-lead.gap >= 0.75
end

local function update(t, native, ctx, preview, dt)
	local call, p, lead = native.call, t.pass, t.observed
	local speed = ctx.motion.speed
	t.passDelay = math.max(0, (t.passDelay or 0)-dt)
	if not preview.confident or t.remaining < 80 or t.slowZone or not ctx.px or not ctx.fx or ctx.menu
		or dt > 0.1 or t.noProbe or t.handbrake or t.hazardHold or t.offroad or not t.surface or not t.surface.under or not t.surface.ahead
		or (t.rampLimit and t.rampLimit < speed) or (preview.turn and preview.turn.in_progress) then
		t.passCandidate,t.passReason = nil,"route, controls or surface"
		return finish(t,"cancelled: route or controls")
	end
	-- Losing a ray mid-departure must not erase our lane of origin.
	-- Withdraw steering and permission now, then recheck the way back.
	if t.probeUnsafe or t.obstacle then
		t.passCandidate,t.passReason = nil,"uncertain or occupied path"
		if p then
			p.abort, p.phase, p.openings, p.scan = "path uncertain", "wait", 0, 0
			p.age += dt
		end
		return
	end
	local turn = preview.turn
	local nearTurn = turn and turn.ahead < math.max(18,speed*1.6)
	if not p then
		if t.corner or nearTurn or (t.turnCap and speed+2>=t.turnCap)
			or (t.plan and (ctx.fx*t.plan.fx+ctx.fy*t.plan.fy<0.985 or speed+1.5>=t.plan.cap and t.plan.cap<t.profile.max)) then
			t.passCandidate,t.passReason = nil,"turn or route alignment"
			return
		end
		if not wantsPass(t,native,ctx,lead,dt) then return end
		t.passDelay = 0.25
		t.passReason = "no merge slot"
		local slot, opening = returnSlot(t,call,ctx,lead,preview)
		if not slot and not turn then return end
		local prefer = if turn and turn.ahead < 95 and turn.angle < 0 then -1 else 1
		local c = t.passCandidate
		if c.queued and math.abs(c.left)>0.75 then prefer = -math.sign(c.left) end
		local departure = math.clamp(lead.gap*0.72, 5, 60)
		p = { vehicle=lead.vehicle, gap=lead.gap, pending=table.clone(lead), recovery=c.queued, maxOffset=c.maxOffset,
			moving=not lead.queue, seen=lead, readAt=0,
			x=ctx.px, y=ctx.py, fx=ctx.fx, fy=ctx.fy,
			slot=slot, side=prefer, departure=departure, age=0, scan=0.1, phase="out", openings=0 }
		-- This gap is projected each tick, independently of the ray clock.
		p.pending.readAge = nil
		if not slot or (turn and slot + math.max(18,speed*1.6) >= turn.ahead) then
			if not turnExit(t,call,ctx,p,turn) and not slot then return end
		end
		if t.plan and p.slot > t.plan.straight then return end
		t.passReason = "no clear lane or diagonal"
		local function available()
			if c.queued and c.left*p.side>0.75 then return false end
			if not t.surface[p.side] or (p.corner and not Surface.exit(t,turn)) then return false end
			p.cut = nil
			if not p.corner and (not turn or turn.ahead > slot+30) then
				local x,y = p.x+slot*p.fx-p.side*WIDTH*p.fy,p.y+slot*p.fy+p.side*WIDTH*p.fx
				if call("PATH::IS_POINT_ON_ROAD","v3,h->b",x,y,ctx.pz+slot*(ctx.fz or 0),t.veh) == false then
					p.cut = opening+4
					if not throughExit(t,call,ctx,p,0) then return false end
				end
			end
			return clear(t,call,ctx,p,0) and diagonal(t,call,ctx,p,departure,false)
		end
		if not available() then
			if p.corner then return end
			p.side = -prefer
			if not available() then return end
		end
		t.pass, t.passCandidate, t.passAbsent, t.passReason = p, nil, 0,nil
		log(string.format("attempt %s, gap %.1f m, speed %.1f vs %.1f m/s, %s at %.1f m",
			if p.side == 1 then "left" else "right", p.gap,speed,lead.speed,if p.corner then "GPS turn" else "merge",p.slot))
	end
	p.age += dt
	p.scan -= dt
	local dx, dy = ctx.px-p.x, ctx.py-p.y
	local forward = dx*p.fx+dy*p.fy
	local lateral = p.side*(dy*p.fx-dx*p.fy)
	local yaw = p.side*(ctx.fy*p.fx-ctx.fx*p.fy)
	local departing = (p.moving or p.recovery) and lateral>0.01 and yaw>0.005
	if p.phase == "out" and lateral < 0.45 and not departing then
		if not t.surface[p.side] or not overlaps(lead,p.recovery) or lead.vehicle ~= p.vehicle then
			return finish(t,"cancelled: centre or passing surface lost")
		end
		if lead.facing < 0.94 or math.abs(lead.across) > 0.9 or (not lead.queue and lead.speed >= speed) then
			return finish(t,"cancelled: target no longer blocking")
		end
	end
	if not p.recovery and p.phase ~= "back" then
		p.clearTime = if t.clearPath then (p.clearTime or 0)+dt else 0
		if p.clearTime >= 1.5 and (not p.moving or p.cleared) then p.permissionExpired = true end
	end
	-- Turning away can clear the centre ray before either bumper has
	-- cleared. Retain a conservative lead until the lane change is real.
	if lateral > 2.5 then
		p.pending = nil
	elseif p.pending then
		if lead and lead.vehicle == p.vehicle and lead ~= p.seen then
			p.gap, p.readAt, p.seen = lead.gap+forward,p.age,lead
			p.pending.speed,p.pending.queue = lead.speed,lead.queue
		end
		p.pending.gap = math.max(0,p.gap-forward+p.pending.speed*math.min(0.35,p.age-p.readAt))
	end
	if lateral < -0.6 or lateral > 5 or math.abs(yaw) > 0.5 or p.age > 14 then
		return finish(t,string.format("cancelled: offset %.1f m, yaw %.2f, age %.1f",lateral,yaw,p.age))
	end
	local stalled = p.phase=="out" and (p.age > (if p.recovery then 5 else 3)
		or (lateral < 0.45 and p.age > (if p.recovery then 2.5 else 1.25)))
	local conflict = lead and (lead.vehicle ~= p.vehicle or lead.opposing or lead.crossing)
	local bend = t.plan and not p.corner and t.plan.straight + 2 < p.slot - forward
	if p.recovery and p.phase == "out" and lateral < 2.5 and lead and lead.vehicle == p.vehicle and not lead.queue then
		p.abort, p.scan = "queue moving", 0
	elseif p.phase ~= "back" and p.phase ~= "wait" and (stalled or conflict or ((nearTurn or bend) and not p.corner)) then
		p.abort = if stalled then "no lateral progress" elseif conflict then "new obstruction" else "turn ahead"
		p.scan = 0
	end
	if p.phase == "out" and lateral >= 2.95 then
		p.phase = "alongside"
	elseif p.phase == "alongside" and lateral < 2.2 then
		p.abort, p.scan = "left passing lane", 0
	elseif p.phase == "back" then
		if lateral <= 0.45 then
			return finish(t,if p.abort then "aborted: back in lane" else "complete: back in lane")
		end
		if p.age-p.mergeStart > 3 then return finish(t,"return timed out") end
	end
	if p.scan <= 0 then
		p.scan = 0.1
		if not p.cleared and not p.abort then
			local ahead, offset = targetPosition(native,ctx,p.vehicle,p)
			if not ahead or (p.phase == "out" and (ahead <= 0 or offset > p.maxOffset)) or (p.moving and offset>1.5) then
				p.abort = "target left lane"
			elseif p.moving and p.phase=="out" and p.pending then
				-- The nose can point past a distant lead after only a few
				-- centimetres of travel across the lane. Measure the same
				-- handle against the entry axis even after the ray clears.
				local vx,vy = call("ENTITY::GET_ENTITY_VELOCITY","h,i32->v3",p.vehicle,-1)
				local along = vx*p.fx+vy*p.fy
				if along<0.4 or along>=speed or math.abs(vx*p.fy-vy*p.fx)>0.9 then
					p.abort = "target changed speed or lane"
				else
					p.rear = p.rear or math.max(t.sensor.front+1,ahead-p.pending.gap)
					p.pending.gap,p.pending.speed = math.max(0,ahead-p.rear),along
					p.gap,p.readAt = p.pending.gap+forward,p.age
				end
			elseif p.recovery and p.phase == "out" and lateral < 2.5 then
				-- The target can move after our bumper rays turn away.
				local vx,vy = call("ENTITY::GET_ENTITY_VELOCITY","h,i32->v3",p.vehicle,-1)
				if vx*vx+vy*vy >= 1 then p.abort = "queue moving" end
			else
				p.cleared = p.phase == "alongside" and ahead <= -REAR_CLEARANCE and forward > 4
			end
		end
		if p.phase ~= "back" and not p.abort and not clear(t,call,ctx,p,forward,false) then
			p.abort = "side occupied"
		end
		if p.phase == "out" and not p.abort and not diagonal(t,call,ctx,p,math.max(4,p.departure-forward),false) then
			p.abort = "diagonal blocked"
		end
		if p.cut and not p.abort then
			if (p.phase ~= "back" and forward > p.cut+5) or not throughExit(t,call,ctx,p,forward) then
				p.abort = "crossing closed"
				if p.phase == "back" then
					p.phase, p.openings = "wait", 0
				end
			end
		end
		if p.corner and not p.abort then
			if not turnExit(t,call,ctx,p,turn) then
				p.abort = "turn exit closed"
			elseif p.corner-forward <= math.max(10,speed*0.9) then
				if p.phase == "alongside" then
					-- Leave the wheel neutral for the route task and the drift
					-- controller. Never steer back through the waiting queue.
					return finish(t,"turn lane: released to GPS exit")
				end
				p.abort = "late turn entry"
			end
		end
		if p.abort and p.phase ~= "back" then
			if lateral <= 0.45 then
				return finish(t,string.format("cancelled: %s, forward %.1f m, offset %.1f m",p.abort,forward,lateral))
			end
			-- A failed pass is not a new pass. Return behind the queue if
			-- there's space. Otherwise yield until the original lane opens.
			p.openings = if clear(t,call,ctx,p,forward,true,true) then p.openings+1 else 0
			if p.openings >= 2 then
				p.phase, p.mergeStart = "back", p.age
				log("falling back: " .. p.abort)
			else
				if p.phase ~= "wait" then log("yielding: " .. p.abort) end
				p.phase = "wait"
			end
		end
		if p.phase == "alongside" and p.cleared and not p.corner and (not p.cut or forward >= p.cut-3) then
			-- A second car beside us or close ahead keeps this one pass open.
			local span = if p.cut then math.max(6,p.slot-forward) else math.clamp(speed*1.1,8,28)
			p.openings = if clear(t,call,ctx,p,forward,true) and diagonal(t,call,ctx,p,span,true) then p.openings+1 else 0
			if p.openings >= 2 then
				p.phase, p.mergeStart, p.mergeAt, p.mergeSpan = "back", p.age, forward, span
				log("return: original lane clear")
			end
		elseif p.phase == "back" and lateral > 2.8 and (not clear(t,call,ctx,p,forward,true,p.abort)
			or (p.mergeSpan and not diagonal(t,call,ctx,p,math.max(4,p.mergeSpan-forward+p.mergeAt),true))) then
			p.phase, p.abort, p.openings = "wait", "return gap closed", 0
		end
	end
end

function Pass.tick(t, native, ctx, profile, preview, dt)
	local before = t.pass and t.pass.phase
	if profile ~= "mad_max" then
		t.passCandidate, t.lastPass, t.retried = nil, nil, nil
		finish(t,"cancelled: profile changed")
	elseif not t.passFailed then
		local ok, err = pcall(update,t,native,ctx,preview,dt)
		if not ok then
			t.passFailed = true
			t.pass = nil
			log("disabled: " .. tostring(err))
		end
	end
	return before ~= (t.pass and t.pass.phase)
end

return Pass
