--!nonstrict
-- The game owns the wheel. We request a pace and a driving style on the
-- existing task. No NPC edits, position corrections or forced velocities.
local Features = require("cinecam_features")
local Traffic = {}

-- Experimental style bits on 1.0.2.1. Only a checked Mad Max pass
-- can request the opposing lane. Keep pedestrian avoidance throughout.
local GPS, CARS, PEDS, LIGHTS = 0x04000000, 1, 2, 128
local PARKED, OBJECTS, LANES = 8, 32, 0x80000
-- The two steer-around flags are pass permissions, never a cruising
-- default. Keep pedestrian and object avoidance on the base task.
local RACE = bit32.bor(GPS, 0x109032)
local RACE_PASS = bit32.bor(RACE, 0x4000C)
local RACE_LEFT = bit32.bor(RACE_PASS, 0x200)
local BASE = bit32.bor(GPS, CARS, PEDS, LIGHTS, OBJECTS)
-- Speeds are m/s. Mad Max uses an open-road target independent of the
-- posted limit. Only route geometry, traffic and arrival can lower it.
local PROFILES = {
	sloth    = { pace = 0.90, min = 9,  max = 23, blind = 9,  brake = 2.1, corner = 0.85, gap = 3.2, wait = 10, flags = 0 },
	chill    = { pace = 1.15, min = 13, max = 29, blind = 12, brake = 2.6, corner = 0.97, gap = 2.8, wait = 8, flags = PARKED },
	standard = { pace = 1.45, min = 17, max = 35, blind = 15, brake = 3.3, corner = 1.08, gap = 2.5, wait = 6, flags = LANES },
	hurry    = { pace = 1.90, min = 23, max = 42, blind = 20, brake = 4.2, corner = 1.20, gap = 2.2, wait = 4, flags = LANES + PARKED },
	mad_max  = { unrestricted = true, max = 60, blind = 26, brake = 7.6, corner = 1.32, gap = 0.46, wait = 1.5, flags = 0 },
}

function Traffic.profile(name)
	return PROFILES[name] or PROFILES.standard
end

function Traffic.profileName(name)
	return if PROFILES[name] then name else "standard"
end

local function finite(v)
	return type(v) == "number" and v - v == 0
end

-- The GPS can still be reporting a bend after the car has straightened.
-- Wait for both the nose and travel to line up with the actual exit.
function Traffic.exiting(ctx, preview)
	local turn, m = preview.turn, ctx.motion
	return preview.confident and turn and turn.in_progress
		and turn.ex and turn.ey and turn.entry and preview.progress >= turn.entry
		and m.confident and m.speed > 4 and math.abs(m.turn_rate) < 0.23
		and ctx.fx * turn.ex + ctx.fy * turn.ey > 0.98
		and m.vx * turn.ex + m.vy * turn.ey > 0.98 * m.speed
end

-- Keep a single vehicle-task target through the braking zone and the
-- corner. The GPS can retire a turn while the nose is still rotating.
-- Do not restart the steering task every time the cruise cap changes.
function Traffic.corner(t,ctx,preview,dt)
	t.turnCap = nil
	if not t.profile.unrestricted then
		t.corner,t.exiting,t.approach = nil,nil,nil
		return
	end
	local p,m = t.handling or t.profile,ctx.motion
	local turn = preview.confident and preview.turn
	t.exiting = Traffic.exiting(ctx,preview)
	local old = t.corner
	if old then
		old.age += dt
		local aligned = preview.confident and m.confident and m.speed>1 and math.abs(m.turn_rate or 0)<0.23
			and ctx.fx*old.ex+ctx.fy*old.ey>0.98 and m.vx*old.ex+m.vy*old.ey>0.98*m.speed
		local rerouted = old.age>1.5 and t.plan and t.plan.straight>=25 and m.confident
			and ctx.fx*t.plan.fx+ctx.fy*t.plan.fy>0.98 and math.abs(m.turn_rate or 0)<0.23
		if aligned or rerouted or old.age>3 then t.corner = nil end
	end
	-- The arrow reader can still show the bend we just left. Use the
	-- forward polyline as well to see a second junction on a short block.
	local near = if t.approach then 75 else 60
	t.approach = (t.plan and t.plan.straight<near and t.plan.cap<30 and not t.blind)
		or (turn and not t.exiting and not turn.long and math.abs(turn.angle)>=45 and turn.ahead<near)
	if not turn or t.exiting or not finite(turn.ahead) or not finite(turn.angle) then return end
	local angle = math.abs(turn.angle)
	if angle<25 then return end
	local grip = math.clamp(math.sqrt(6/10.5)*p.corner,0.72,1.08)
	local exit = math.clamp(28-(angle-15)*0.48,10.5,24)*grip
	local reversal = turn.uturn and angle>=165
	if reversal and t.uArc then exit = 11
	elseif turn.uturn or angle>=145 then exit = 4.5
	elseif angle>112 then exit = 8-(angle-112)*0.1 end
	-- Reserve travel during motion filtering, task response and a slow
	-- frame. Leave some braking authority for avoiding traffic at entry.
	local decel = math.clamp(p.brake*0.8,3,6)
	local margin = 12+m.speed*0.4
	local room = if turn.in_progress and not reversal then 0 else math.max(0,turn.ahead-margin)
	local cap = math.sqrt(exit^2+2*decel*room)
	t.turnCap = if t.offroad then cap*0.75 else cap
	if turn.long or angle<45 or not (turn.ex and turn.ey) then return end
	-- Brake along the approach envelope. Setting the eventual grip
	-- speed at the first braking point made the car crawl for 50+ m.
	if reversal and turn.ahead>24 then return end
	local same = t.corner and t.corner.ex*turn.ex+t.corner.ey*turn.ey>0.96
	if same and turn.ahead<=t.corner.ahead+6 then
		t.corner.age,t.corner.ahead = 0,turn.ahead
		if reversal then t.corner.pace = exit end
	elseif turn.in_progress or turn.ahead<=24 or m.speed+1.5>=cap then
		-- Quantize once, not on every change in GPS angle or surface.
		local pace = if reversal then exit elseif turn.uturn or angle>=145 then 4.5 elseif angle>112 then 7
			elseif angle>=60 then 10.5 else 14
		t.corner = {pace=pace,ex=turn.ex,ey=turn.ey,age=0,ahead=turn.ahead}
	end
end

function Traffic.target(t, preview, remaining, stopRange, current)
	local p = t.handling or t.profile
	current = current or 0
	local speed = if p.unrestricted then p.max else math.clamp(t.limit * p.pace, p.min, p.max)
	if p.unrestricted then
		speed = math.min(speed,t.rampLimit or p.max)
		if t.turnCap then speed = math.min(speed,t.turnCap) end
		if t.approach then speed = math.min(speed,20) end
		if t.corner then speed = math.min(speed,t.corner.pace) end
		if t.offroad then speed = math.min(speed,18)
		elseif t.surface and t.surface.ahead==false then speed = math.min(speed,22) end
		if t.blind or t.probeUnsafe or t.noProbe then speed = math.min(speed,p.blind) end
		-- Race holds its task pace until the final 80 m. A separate
		-- approach ramp begins at 120 m. Use road distance, not the pin.
		if remaining < 80 then t.slowZone = true
		elseif remaining > 100 then t.slowZone = false end
		if t.slowZone then
			speed = math.min(speed,11.1)
		elseif remaining < 120 then
			speed = math.min(speed,12 + 26*math.clamp((remaining-28)/92,0,1))
		end
	else
		t.slowZone = nil
	end
	if t.plan then speed = math.min(speed,t.plan.cap) end
	if not preview.confident then
		local lostLine = p.unrestricted and (preview.mismatch=="heading" or preview.mismatch=="offset")
		speed = math.min(speed,if lostLine then 10.5 else p.blind)
	end
	local style = bit32.bor(BASE, p.flags)
	local turn = preview.confident and preview.turn
	if not p.unrestricted and turn and finite(turn.angle) and finite(turn.ahead) and math.abs(turn.angle)>=40 then
		local angle = math.abs(turn.angle)
		local exit = math.clamp(18 - angle * 0.085, 5, 14) * p.corner
		if turn.uturn or angle >= 145 then
			exit = math.min(exit, 4.5)
		elseif angle > 112 then
			exit = math.min(exit, 8 - (angle - 112) * 0.1)
		end
		local margin = if angle > 112 then 9 else 5
		local distance = if turn.in_progress then 0 else math.max(0, turn.ahead - margin)
		speed = math.min(speed,math.sqrt(exit^2+2*p.brake*distance))
		if distance < 20 then style = BASE end
	end
	if (t.light and not p.unrestricted) or remaining < 25 then
		style = BASE
	elseif t.blocked then
		style = bit32.bor(BASE, LANES, PARKED)
	end
	-- A signal, sidewalk pedestrian or adjacent parked car is not a lead
	-- vehicle. Only the bumper probe may impose a following-distance cap.
	local lead = if p.unrestricted and t.clearPath then nil else t.observed or t.lead
	if t.pass and not lead then lead = t.pass.pending end
	if lead then
		local bufferGap = if p.unrestricted and not lead.queue then 1.7 else p.gap
		local ahead = math.max(0, lead.speed)
		-- Each result is reprojected against the bumper when it completes.
		-- Count only time since that particular ray, plus actuator latency.
		local age = if lead.readAge then math.max(0,(t.sampleAge or 0)-lead.readAge) else 0
		local closing = if lead.crossing then current else math.max(0,current-lead.speed)
		local reaction = if p.unrestricted then closing * (if current>5 then 0.30+age else 0.08+age) else 0
		local gap = math.max(0, lead.gap - bufferGap - reaction)
		local brake = if t.offroad then p.brake*0.65 else p.brake
		local follow = math.sqrt(ahead * ahead + 2 * brake * gap)
		local pass = t.pass
		-- While departing beside a moving car, reserve room to match its
		-- speed if the lane closes. Never accelerate into its rear bumper.
		if pass and pass.phase=="out" and pass.moving and not pass.abort and not pass.permissionExpired
			and pass.vehicle==lead.vehicle and not lead.queue and not lead.crossing and not lead.opposing
			and not t.probeUnsafe and not t.obstacle and (pass.age-pass.readAt)<0.35
			and gap>math.max(1.7*closing,closing^2/(2*brake)+closing*0.4) then
			follow = current
		end
		speed = math.min(speed,follow)
		if lead.crossing then
			speed = math.min(speed, gap*0.45, 5)
		elseif lead.opposing then
			speed = math.min(speed, gap * 0.55, 5)
		elseif t.close and t.close.vehicle == lead.vehicle then
			-- A cruise ceiling by itself cannot restart a car stopped by
			-- the native queue policy. Limit the entire assisted roll.
			speed = if t.close.hold or gap <= 0.08 then 0 else math.min(speed, 1.05, gap * 1.2)
		elseif p.unrestricted and lead.queue and gap < 2 then
			-- The final roll is short enough to finish between two sweeps.
			speed = if gap < 0.08 then 0 else math.min(speed, 1.6 * gap)
		elseif p.unrestricted and closing > 6 and not lead.queue then
			-- At short time-to-contact reduce relative speed even when
			-- the lead is still moving. Leave stationary stops to the gap cap.
			local ttc = lead.gap/closing-age
			if ttc < 1.7 then
				speed = math.min(speed,ahead+closing*math.clamp(ttc-0.7,0,1))
			end
		elseif t.creep and not p.unrestricted and not t.light and not t.blocked and remaining > 25 then
			-- Only close an excessive stopped gap at walking pace. Restore the
			-- normal stop bit before the target buffer, or on any missing hit.
			style = bit32.band(BASE, bit32.bnot(CARS))
			speed = math.min(speed, 1.4, gap * 0.5)
		end
	end
	-- Apply this policy last: turns, queues and final approach all rebuild
	-- the style above. Never put the stop-at-lights bit back in Mad Max.
	if p.unrestricted then
		-- During a sustained sensor outage let GTA handle a car in the
		-- lane. Don't grant evasive steering or stop for signals.
		style = if t.blind or t.noProbe then bit32.bor(RACE,CARS) else RACE
		if not t.blind and not t.noProbe and not t.corner and t.pass and not t.pass.abort and not t.pass.corner and t.pass.phase ~= "back" and t.pass.phase ~= "wait"
			and not t.slowZone and not t.pass.permissionExpired then
			style = if t.pass.side==1 then RACE_LEFT else RACE_PASS
		end
		if t.pass and t.pass.abort then
			if not t.pass.moving or t.pass.abort=="side occupied" or t.pass.abort=="path uncertain"
				or t.pass.abort=="diagonal blocked" or t.pass.abort=="crossing closed" then
				speed = math.min(speed,if t.pass.phase=="wait" then 0 else 4)
			elseif not lead then
				speed = math.min(speed,math.max(current,4))
			end
		end
		if lead and lead.gap <= (if lead.queue then 0.60 else 2.7) then
			style = if t.blind or t.noProbe then bit32.bor(RACE,CARS) else RACE
			if lead.queue then speed = 0 end
		end
		if t.obstacle then
			local age = math.max(0,t.sampleAge-t.obstacle.readAge)
			local room = math.max(0,t.obstacle.gap-3-current*(0.35+age))
			speed = math.min(speed,math.sqrt(2*p.brake*(if t.offroad then 0.65 else 0.85)*room))
		end
	elseif t.clear and not t.lead and not t.blocked and remaining >= 30 then
		style = bit32.band(style, bit32.bnot(LIGHTS))
		if t.light then speed = math.min(speed, 8.5) end
	end
	-- The ordinary 4 m/s² approach would cap Race nearly half a kilometre
	-- from the destination. Retain the close-range halt and parking margin.
	local arrival = if p.unrestricted and remaining > 28 then p.max
		else math.sqrt(2 * math.min(p.brake, 4) * math.max(0, remaining - stopRange))
	return math.min(speed, arrival), string.format("0x%016X", style)
end

-- Reproject each hit from the current bumper. A vehicle cutting across us
-- or heading towards us is a conflict, not a slower car to overtake.
local function readHit(t, native, s, x,y,fx,fy)
	local call = native.call
	local other = buffer.readstring(s.ent, 0, 16)
	if other == t.veh or other == t.ped then return nil end
	local dx, dy = buffer.readf32(s.pos, 0) - x, buffer.readf32(s.pos, 4) - y
	local gap = dx * fx + dy * fy
	local outside = math.abs(dx*fy-dy*fx)>=s.width
	if outside and t.pass and t.pass.moving and other==t.pass.vehicle and gap>0 and gap<=s.reach then
		-- The heading rotated between cast and read. This specific car
		-- is tracked independently in the original lane during departure.
		return nil
	end
	if not (gap > 0 and gap <= s.reach and not outside) then
		s.uncertain = true
		return nil
	end
	local valid = native.handle_valid(other)
	local kind = 0
	if valid then
		local ok, value = pcall(call, "ENTITY::GET_ENTITY_TYPE", "h->u32", other)
		if ok then kind = value end
		-- Some vehicle hits return an unknown type. Never apply the 3 m
		-- object margin to a positively identified car, or trust size alone.
		if kind ~= 1 and kind ~= 2 and kind ~= 3 then
			local read, vehicle = pcall(call, "ENTITY::IS_ENTITY_A_VEHICLE", "h->b", other)
			if read and vehicle == true then kind = 2 end
		end
	end
	if kind ~= 2 then
		-- A ped handle can outlive the contact. A rider or a ped already
		-- behind the car is not a new obstruction ahead of the bumper.
		if kind==1 and gap<3 then
			local ok,px,py = pcall(call,"ENTITY::GET_ENTITY_COORDS","h,b->v3",other,true)
			if ok and px and py and (px-x)*fx+(py-y)*fy < -1.5 then return nil end
		end
		-- A ray tangent to an uphill road often ends on the pavement.
		-- Keep non-vehicle hits separate from the driver's following logic.
		if kind == 1 or math.abs(buffer.readf32(s.normal, 8)) < 0.65 then
			if not s.obstacle or gap < s.obstacle.gap then
				s.obstacle = { gap = gap, readAge = s.age, kind = if kind == 1 then "pedestrian" else "obstacle" }
			end
		end
		return nil
	end
	local vx, vy = call("ENTITY::GET_ENTITY_VELOCITY", "h,i32->v3", other, -1)
	local ox, oy = call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", other)
	local speed, across = vx*fx+vy*fy, vx*fy-vy*fx
	if not (math.abs(speed) < 100 and math.abs(across) < 100) then
		s.uncertain = true
		return nil
	end
	local facing = ox * fx + oy * fy
	return { vehicle=other, gap=gap, readAge=s.age, speed=speed, facing=facing, across=across,
		opposing=facing < -0.5 or speed < -1,
		crossing=math.abs(facing) < 0.65 or math.abs(across) > math.max(2, math.abs(speed)),
		queue=facing > 0.8 and math.abs(speed) < 0.4 }
end

local function sampleLead(t, ctx, native, dt)
	if not ctx.fx or not ctx.fy or not ctx.px or not ctx.py or not ctx.pz then return nil end
	local call = native.call
	local fx, fy, fz = ctx.fx, ctx.fy, ctx.fz or 0
	if not t.sensor then
		local s = { hit = buffer.create(16), pos = buffer.create(16), normal = buffer.create(16), ent = buffer.create(16), age = 0 }
		call("ENTITY::_GET_ENTITY_LOCAL_BOUNDING_BOX", "h,buf,buf->", t.veh, s.normal, s.pos)
		s.front = math.max(buffer.readf32(s.normal, 4), buffer.readf32(s.pos, 4))
		s.width = math.clamp(math.max(math.abs(buffer.readf32(s.normal,0)), math.abs(buffer.readf32(s.pos,0)))+0.15, 1.2, 1.6)
		if not (s.front > 0 and s.front < 12) then t.noProbe = true return nil end
		t.sensor = s
	end
	local s = t.sensor
	local x, y, z = ctx.px + fx * s.front, ctx.py + fy * s.front, ctx.pz + fz * s.front + 0.35
	s.age += dt
	if not s.probe then
		s.probe, s.nearest, s.centre, s.ambiguous = {}, nil, nil, false
		s.obstacle, s.uncertain, s.failed = nil, false, false
		-- Cover the obstacle braking distance, including the reaction margin.
		local speed = ctx.motion.speed
		local race = not t.passive and t.profile.unrestricted
		s.reach = 45
		if race then
			local brake = (t.handling or t.profile).brake*(if t.offroad then 0.65 else 0.85)
			s.reach = math.clamp(math.max(math.min(speed*3.2,150),speed^2/(2*brake)+speed*0.5+6),45,580)
		end
		-- A narrow post can fit between the original three rays. Keep
		-- the centre and edges fixed and stagger the interior rays.
		local edges = if t.passive then 1 elseif race then 4 else 0
		-- If the engine ran out of shape-test handles, split the next
		-- sweeps across frames. Scan the centre first, never the same edge.
		s.edges,s.batch,s.age = edges,0,0
		s.count = if race and s.batchSize==1 then 3 else edges*2+1
		s.pair = (s.pair or 0)%4+1
		if s.batchSize~=1 or s.pair==1 then s.shift = if s.shift==0.25 then -0.25 else 0.25 end
	end
	if not next(s.probe) then
		s.immediate = s.sync and s.edges==4 and s.batchSize==1
		local edges = s.edges
		local count = s.count
		local last = math.min(count,s.batch+(s.batchSize or count))
		for index = s.batch+1,last do
			local i = if index%2==0 then index/2 else -(index-1)/2
			if s.batchSize==1 and edges==4 then i*=s.pair end
			local side = i*0.65
			if edges==4 then
				local shift = if i==0 or math.abs(i)==edges then 0 else s.shift
				side = (i+shift)*(s.width-0.1)/edges
			end
			local bx, by = x+side*fy, y-side*fx
			if s.immediate then
				local ok,ray = pcall(call,"SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE",
					"v3,v3,i32,h,i32->i32",bx,by,z,bx+s.reach*fx,by+s.reach*fy,z+s.reach*fz,-1,t.veh,7)
				if ok and type(ray)=="number" and ray~=0 then
					s.probe[i] = ray
				else
					s.sync,s.immediate,s.syncUnavailable = false,false,true
				end
			end
			if not s.immediate then
				s.probe[i] = call("SHAPETEST::START_SHAPE_TEST_LOS_PROBE", "v3,v3,i32,h,i32->i32",
					bx, by, z, bx+s.reach*fx, by+s.reach*fy, z+s.reach*fz, -1, t.veh, 7)
			end
		end
		s.batch = last
		if not s.immediate then return t.observed end
	end
	for i, ray in s.probe do
		buffer.fill(s.ent, 0, 0)
		local status = call("SHAPETEST::GET_SHAPE_TEST_RESULT", "i32,buf,buf,buf,buf,b->u32",
			ray, s.hit, s.pos, s.normal, s.ent, false)
		if status == 1 and s.age < 0.2 then continue end
		s.probe[i] = nil
		if status ~= 2 then
			s.ambiguous, s.failed = true, true
		elseif s.age <= 0.3 and buffer.readi32(s.hit,0) ~= 0 then
			local hit = readHit(t,native,s,x,y,fx,fy)
			if i == 0 then s.centre = hit end
			if hit and s.nearest and hit.vehicle ~= s.nearest.vehicle then s.ambiguous = true end
			if hit and (not s.nearest or hit.gap < s.nearest.gap) then s.nearest = hit end
		end
	end
	if next(s.probe) then return t.observed end
	if not s.failed and s.batch<s.count and not s.obstacle then
		-- A synchronous handle is consumed in the frame it was issued.
		-- Never block on more than one forward ray per frame.
		if s.immediate then return t.observed end
		return sampleLead(t,ctx,native,0)
	end
	if s.batch<s.count then s.ambiguous = true end
	s.probe = nil
	if not t.passive and t.profile.unrestricted then
		if s.failed then
			s.good = 0
			if s.batchSize~=1 then
				s.batchSize = if s.batchSize then 1 else 3
				vise.log("cinecam: Auto Drive traffic sweep incomplete, batch="..tostring(s.batchSize))
			elseif not s.syncUnavailable and not s.sync then
				s.sync = true
				vise.log("cinecam: Auto Drive traffic: switching to same-frame results")
			end
		elseif s.batchSize and not s.sync then
			s.good+=1
			if s.good>=60 then
				s.batchSize = if s.batchSize==1 then 3 else nil
				s.good = 0
			end
		end
		t.probeUnsafe = s.failed or s.uncertain or s.age > 0.24
		if t.probeUnsafe and not s.nearest and not s.obstacle then
			t.clearPath = false
			t.recovered = 0
			return t.observed
		end
		if t.blind then
			t.recovered = if t.probeUnsafe then 0 else (t.recovered or 0)+1
			if t.recovered>=3 then t.blind = nil else t.probeUnsafe = true end
		end
	else
		t.probeUnsafe = nil
	end
	t.sampleAge, t.obstacle = s.age, s.obstacle
	t.clearPath = not s.ambiguous and not s.uncertain and not s.obstacle and not s.nearest
	-- A side hit still controls braking. Only the centre ray in this same
	-- completed sweep can identify a car to pass, regardless of ray order.
	if s.nearest then
		s.nearest.single = not s.ambiguous and not s.uncertain and s.age<=0.15
		s.nearest.centred = s.nearest.single and s.centre ~= nil and s.centre.vehicle == s.nearest.vehicle
	end
	return s.nearest
end

function Traffic.probe(t, ctx, native, dt)
	if t.sampleAge then t.sampleAge += dt end
	if not t.passive and t.profile.unrestricted and t.sensor then
		t.probeAge = (t.probeAge or 0)+dt
	else
		t.blind,t.probeAge,t.recovered = nil,nil,nil
	end
	if t.probeAge and (t.sampleAge or t.probeAge)>0.24 then
		t.blind,t.recovered = true,0
		t.probeUnsafe, t.clearPath = true, false
		-- Failed or out-of-lane rays are not new observations. Never feed
		-- the last bumper gap back into the brake controller indefinitely.
		t.obstacle,t.observed,t.lead,t.close = nil,nil,nil,nil
		t.blocked,t.wait = false,0
	end
	if t.noProbe then return end
	t.probeIn = (t.probeIn or 0) - dt
	if t.probeIn > 0 and not (t.sensor and t.sensor.probe) then return end
	local ok, lead = pcall(sampleLead, t, ctx, native, dt)
	if not ok then
		vise.log("cinecam: traffic probe unavailable: " .. tostring(lead))
		t.noProbe, t.observed, t.clearPath = true, nil, false
		return
	end
	t.observed = lead
	if not (t.sensor and t.sensor.probe) then
		t.probeIn = 0.1
		if not t.passive and t.profile.unrestricted then
			if t.obstacle or (lead and lead.gap<8) then t.probeIn = 0.025
			elseif t.corner or ctx.motion.speed>20 or (lead and not lead.queue) then t.probeIn = 0.055 end
			if t.sensor and t.sensor.batchSize then t.probeIn = math.min(t.probeIn,0.03) end
		end
	end
end

-- Probe only the short space between bumpers. The queued car itself
-- must not veto the roll, but pedestrians and uncertain reads must.
local function gapClear(call, t, ctx, gap)
	local n = math.ceil(gap)
	for i = 1, n do
		local d = t.sensor.front + gap * (i - 0.5) / n
		local x, y, z = ctx.px + d*ctx.fx, ctx.py + d*ctx.fy, ctx.pz + d*(ctx.fz or 0)
		if call("PATH::IS_POINT_ON_ROAD", "v3,h->b", x,y,z,t.veh) ~= true
			or call("ENTITY::_IS_ANY_ENTITY_NEAR_POINT", "i32,v3,f32->b", 1,x,y,z,t.sensor.width) ~= false then
			return false
		end
	end
	return true
end

-- A stopped car has no reliable heading from motion. Use the bumper
-- sweep instead, and count distinct completed sweeps, not game ticks.
function Traffic.closeQueue(t, ctx, call, preview, dt)
	local lead, speed = t.observed, ctx.motion.speed
	if not t.profile.unrestricted or t.pass or t.remaining <= 30
		or not lead or not lead.queue or lead.crossing or lead.opposing or not lead.centred
		or lead.facing < 0.94 or math.abs(lead.across) > 0.35 or lead.gap >= 5
		or t.noProbe or t.obstacle then
		t.close = nil
		return
	end
	local c = t.close
	if not c or c.vehicle ~= lead.vehicle then
		if speed > 0.25 or lead.gap <= 0.60 then t.close = nil return end
		c = {vehicle=lead.vehicle, samples=0, elapsed=0, since=0, idle=0}
		t.close = c
	end
	c.assist = false
	if ctx.menu or dt > 0.1 or t.handbrake or t.brakeUnavailable or t.probeUnsafe or t.sampleAge > 0.12
		or not preview.confident or (preview.turn and preview.turn.in_progress)
		or (t.plan and ctx.fx*t.plan.fx + ctx.fy*t.plan.fy < 0.94) then
		c.hold, c.samples, c.elapsed, c.last, c.closing = true, 0, 0, nil, nil
		return
	end
	c.since += dt
	if c.last ~= lead then
		-- The smoothed motion estimate lags the final deceleration. Use
		-- successive bumper measurements to distinguish it from overspeed.
		if c.last and c.since > 0 and c.since <= 0.12 then
			c.closing = math.max(0, (c.last.gap - lead.gap) / c.since)
		else
			c.closing = nil
		end
		c.since = 0
		c.last = lead
		c.samples += 1
		local ok, clear = pcall(gapClear, call, t, ctx, lead.gap)
		c.clear = ok and clear
	end
	c.elapsed += dt
	c.hold = not c.clear or lead.gap <= 0.60
	if c.hold or c.samples < 3 or c.elapsed < 0.30 or speed > 1.15 then return end
	if c.assistTime == nil then
		if speed > 0.25 then return end
		c.assistTime, c.origin = 0, lead.gap
	end
	-- Bound the request even if the game refuses it. Only measured gap
	-- closure counts as progress. Do not restart a task or force velocity.
	if c.assistTime >= 4 or c.idle >= 1.25 then return end
	c.assistTime += dt
	if c.origin - lead.gap >= 0.08 then
		c.origin, c.idle = lead.gap, 0
	else
		c.idle += dt
	end
	c.assist = c.idle < 1.25
end

local function stoppedAtLight(call, veh, lead)
	local red = call("VEHICLE::IS_VEHICLE_STOPPED_AT_TRAFFIC_LIGHTS", "h->b", veh)
	if red == false and lead and lead.queue then
		red = call("VEHICLE::IS_VEHICLE_STOPPED_AT_TRAFFIC_LIGHTS", "h->b", lead.vehicle)
	end
	return red
end

-- Only scalar observations leave the sensor. Never expose the trip, a
-- pending pass or a mutable lead to a camera that can outlive this frame.
function Traffic.view(t, speed)
	local fresh = not t.noProbe and t.sampleAge ~= nil and t.sampleAge <= 0.24
	local lead = fresh and t.observed
	local obstacle = fresh and t.obstacle
	local gap = lead and lead.gap
	local closing = if lead then speed - lead.speed else 0
	local hazard
	if obstacle and (not gap or obstacle.gap <= gap) then
		hazard, gap, closing = obstacle.kind, obstacle.gap, speed
	elseif lead then
		if lead.crossing then hazard = "crossing"
		elseif lead.opposing then hazard = "opposing"
		elseif lead.queue then hazard = "queue"
		elseif gap < math.max(5, speed * 0.7, closing * 3) then hazard = "closing" end
	end
	local p = t.pass
	return table.freeze({
		fresh = fresh, clear = fresh and t.clearPath == true, gap = gap, closing = closing,
		asphalt = t.surface and t.surface.under,
		hazard = hazard, signal = t.signal == true, phase = p and p.phase,
		passSide = p and p.side, abort = p and p.abort ~= nil,
		arrival = t.parking ~= nil or t.halting ~= nil or (t.remaining ~= nil and t.remaining <= math.max(25, speed * 3)),
	})
end

-- Publish the settled decision, not individual rays, gaps or speed requests.
-- The camera also uses the bumper sensor without an Auto Drive task.
local manual, driving
local driveSupported = true
local function report(t, configured)
	local lead = t.observed
	local state, reason = "active", if t.passive then "manual_view" else "monitoring"
	if t.noProbe then state, reason = "failed", "probe_unavailable"
	elseif t.blind then state, reason = "blocked", "sensor_timeout"
	elseif t.recovery then state, reason = "blocked", "recovery_available"
	elseif t.light then state, reason = "blocked", "traffic_light"
	elseif t.blocked then state, reason = "blocked", "traffic_jam"
	elseif t.obstacle then reason = if t.obstacle.kind == "pedestrian" then "pedestrian" else "obstacle"
	elseif t.pass then reason = if t.pass.abort then "pass_aborted" else "passing"
	elseif t.creep or (t.close and t.close.assist) then reason = "queue_roll"
	elseif lead and lead.crossing then reason = "crossing"
	elseif lead and lead.opposing then reason = "oncoming"
	elseif lead and lead.queue then reason = "queue"
	elseif lead then reason = "lead_vehicle"
	elseif t.signal then reason = "signal"
	end
	Features.set("traffic", state, reason, configured, true)
end

function Traffic.reportDrive(t, profile, supported)
	driveSupported = supported
	driving = t ~= nil
	if driving then
		report(t, profile)
	elseif not manual then
		Features.set("traffic", if supported then "idle" else "unsupported",
			if supported then "no_trip" else "drive_unavailable", false, supported)
	end
end

Traffic.reportDrive(nil, nil, driveSupported)

function Traffic.resetView()
	local retired = manual and not driving
	manual = nil
	if retired then Traffic.reportDrive(nil, nil, driveSupported) end
end

function Traffic.manualView(ctx, native, dt)
	if not manual or manual.veh ~= ctx.veh then
		manual = { passive = true, veh = ctx.veh, ped = ctx.ped, lightIn = 0 }
	end
	local t = manual
	Traffic.probe(t, ctx, native, dt)
	t.lightIn -= dt
	if t.lightIn <= 0 then
		local ok, red = pcall(stoppedAtLight, native.call, t.veh, if t.sampleAge and t.sampleAge <= 0.24 then t.observed else nil)
		t.signal, t.lightIn = ok and red == true, 0.25
	end
	report(t, true)
	return Traffic.view(t, ctx.motion.speed)
end

-- Driving policy and stuck-timer writes are exclusive to the task owner.
function Traffic.sample(t, ctx, native, dt)
	local call = native.call
	local speed = ctx.motion.speed
	local lead = t.observed
	local same = lead and t.lead and lead.vehicle == t.lead.vehicle
	t.lead = lead
	local red = stoppedAtLight(call, t.veh, lead)
	t.signal = red == true
	t.light = not t.profile.unrestricted and red ~= false
	local waiting = speed < 1 and (t.light or (lead and lead.gap < 20 and (lead.queue or lead.opposing)))
	if waiting then
		-- Only the jam timer. Do not change the car's stuck-check registration.
		call("VEHICLE::RESET_VEHICLE_STUCK_TIMER", "h,i32->", t.veh, 3)
	end
	t.wait = if waiting and not t.light and same then (t.wait or 0) + dt else 0
	local delay = if lead and lead.opposing then 1 else t.profile.wait
	t.blocked = t.wait >= delay
	t.creep = not t.profile.unrestricted and same and lead.queue and not t.light and not t.blocked
		and lead.gap > t.profile.gap + 1 and lead.gap < 10 and speed < (if t.creep then 1.6 else 0.3)
end

return Traffic
