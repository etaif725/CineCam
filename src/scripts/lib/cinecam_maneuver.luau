--!nonstrict
-- GTA owns steering, including during GPS reversals. No task restarts,
-- global signal overrides, added nitrous or direct velocity changes.
local Maneuver = {}
local Surface = require("cinecam_surface")
local SCAN = 0.10

local function log(text)
	vise.log("cinecam: Auto Drive test: " .. text)
end

-- Vehicle inputs and PAD actions use different names. Only write a
-- channel the current vehicle actually exposes as a normalized float.
-- Never synthesize INPUT_VEH_ACCELERATE: it is also the takeover action.
local function readDemand(t,call,key)
	buffer.writef32(t.pedalBuffer,0,-1)
	local ok,found = pcall(call,"VEHICLE::_TRY_GET_VEHICLE_CONTROL_INPUT_VALUE",
		"h,u64,buf->b",t.veh,key,t.pedalBuffer)
	if ok and found==true then
		local value = buffer.readf32(t.pedalBuffer,0)
		if value>=0 and value<=1 then return value end
	end
	return nil
end

local function resolveDemand(t,call)
	t.pedalBuffer = buffer.create(16)
	for _,name in {"throttle","accelerator","accelerate","gas"} do
		local key = string.format("0x00000000%08X",vise.joaat(name))
		if readDemand(t,call,key)~=nil then
			t.pedalKey = key
			log("Mad Max vehicle accelerator channel: "..name)
			return
		end
	end
	t.pedalUnavailable = true
	log("Mad Max accelerator unavailable: no readable vehicle channel, GPS cruise only")
end

local function releaseDemand(t,call)
	if not t.pedalHeld then return true end
	local ok = pcall(call,"VEHICLE::_SET_VEHICLE_CONTROL_INPUT_FLOAT","h,u64,f32,i32->",t.veh,t.pedalKey,0,0)
	if ok then
		t.pedalHeld,t.pedalTime,t.pedalCheck = nil,nil,nil
	else
		t.pedalUnavailable = true
		log("Mad Max accelerator release failed")
	end
	return ok
end

-- Renew every frame, independent of the NOS burst timer. The route's
-- braking envelope and real contacts still take priority over the pedal.
function Maneuver.accelerate(t,call,ctx,preview,dt,cap)
	local m = ctx.motion
	local open = t.profile.unrestricted and not t.pedalUnavailable and dt>0 and dt<=0.1
		and not ctx.menu and not ctx.gas and not ctx.brake and preview.confident and m.confident
		and not t.corner and not t.approach and not t.slowZone and t.remaining>120
		and (not preview.turn or t.exiting or preview.turn.ahead>math.max(12,m.speed))
		and not t.offroad and t.surface and t.surface.under and t.surface.ahead
		and t.clearPath and not t.blind and not t.probeUnsafe and not t.noProbe and t.sampleAge<=0.24
		and not t.obstacle and not t.observed and not t.hazardHold and not t.close and not t.pass
		and not t.handbrake and not t.footBrake and not t.tapReady and not t.blocked
		and cap and m.speed<cap-(if t.pedalHeld then 0.75 else 2)
		and math.abs(m.turn_rate or 0)<0.25 and (m.speed<1 or ctx.fx*m.vx+ctx.fy*m.vy>0.97*m.speed)
		and (not t.plan or (ctx.fx*t.plan.fx+ctx.fy*t.plan.fy>0.97 and t.plan.straight>math.max(10,m.speed*0.6)))
	if not open then return releaseDemand(t,call) end
	if not t.pedalKey then resolveDemand(t,call) end
	if not t.pedalKey then return true end
	local ok,grounded = pcall(call,"VEHICLE::IS_VEHICLE_ON_ALL_WHEELS","h->b",t.veh)
	if not ok or grounded~=true then return releaseDemand(t,call) end
	if not t.pedalHeld then
		t.pedalTime,t.pedalCheck = 0,0.25
	elseif t.pedalTime>=t.pedalCheck then
		-- Read before this frame's write. This is channel feedback, not
		-- measured engine torque or a guarantee of vehicle acceleration.
		local value = readDemand(t,call,t.pedalKey)
		log(string.format("Mad Max throttle: request=100%% readback=%s elapsed=%.2fs speed=%.1f m/s",
			if value then string.format("%.0f%%",100*value) else "unavailable",t.pedalTime,m.speed))
		t.pedalCheck = if t.pedalCheck<1 then 5 else t.pedalCheck+5
		if value==nil then
			t.pedalUnavailable = true
			return releaseDemand(t,call)
		end
	end
	local sent = pcall(call,"VEHICLE::_SET_VEHICLE_CONTROL_INPUT_FLOAT","h,u64,f32,i32->",t.veh,t.pedalKey,1,0)
	if not sent then
		t.pedalUnavailable = true
		log("Mad Max vehicle accelerator write failed, GPS cruise only")
		return releaseDemand(t,call)
	end
	if not t.pedalLogged then
		log("Mad Max throttle: 100% request started")
		t.pedalLogged = true
	end
	t.pedalHeld,t.pedalTime = true,t.pedalTime+dt
	return true
end

local function empty(call, x, y, z, radius)
	-- Both types must explicitly report clear. An unavailable read is not
	-- evidence that the intersection is empty.
	for kind = 1, 2 do
		if call("ENTITY::_IS_ANY_ENTITY_NEAR_POINT", "i32,v3,f32->b", kind, x, y, z, radius) ~= false then
			return false
		end
	end
	return true
end

local function crossing(call, ctx, front)
	local fx, fy, fz = ctx.fx, ctx.fy, ctx.fz or 0
	local x, y, z = ctx.px, ctx.py, ctx.pz
	if not (fx*fx + fy*fy > 0.85) then return false end
	local d = front + 5
	-- Begin just past our own bumper. Check both approaches, including
	-- actors behind the kerb that a single forward collision ray misses.
	if call("PATH::IS_POINT_ON_ROAD", "v3,h->b", x+fx*d, y+fy*d, z+fz*d, ctx.veh) ~= true
		or not empty(call, x+fx*d, y+fy*d, z+fz*d, 4.9) then return false end
	d = front + 12
	x, y, z = x+fx*d, y+fy*d, z+fz*d
	return empty(call, x, y, z, 11.8)
		and empty(call, x-fy*13, y+fx*13, z, 12)
		and empty(call, x+fy*13, y-fx*13, z, 12)
		and empty(call, x+fx*17, y+fy*17, z+fz*17, 11)
end

local function wideCorner(call, ctx, turn)
	if not (turn.ax and turn.ay and turn.ex and turn.ey and turn.cx and turn.cy and turn.z) then return false end
	if ctx.fx*turn.ax + ctx.fy*turn.ay < 0.55 then return false end
	local function wide(x, y, fx, fy)
		for side = -1, 1 do
			if call("PATH::IS_POINT_ON_ROAD", "v3,h->b", x - fy*side*2.6, y + fx*side*2.6, turn.z, ctx.veh) ~= true then
				return false
			end
		end
		return true
	end
	if not wide(turn.cx-turn.ax*7,turn.cy-turn.ay*7,turn.ax,turn.ay)
		or not wide(turn.cx+turn.ex*10,turn.cy+turn.ey*10,turn.ex,turn.ey) then return false end
	-- Follow the bend rather than projecting a runway through the far kerb.
	for i=1,7 do
		local u = i/7
		local x = turn.cx-turn.ax*8*(1-u)^2+turn.ex*13*u^2
		local y = turn.cy-turn.ay*8*(1-u)^2+turn.ey*13*u^2
		if (x-ctx.px)^2+(y-ctx.py)^2>25 and (not empty(call,x,y,turn.z,2.6)
			or call("PATH::IS_POINT_ON_ROAD","v3,h->b",x,y,turn.z,ctx.veh)~=true) then return false end
	end
	return true
end

-- The signal scan includes the sidewalks and both cross streets. Test
-- the actual driving corridor separately for acceleration and turn-in.
local function runwayClear(call, ctx, reach)
	for d = 6, reach, 4 do
		if not empty(call,ctx.px+ctx.fx*d,ctx.py+ctx.fy*d,ctx.pz+(ctx.fz or 0)*d,2.4) then
			return false
		end
	end
	return true
end

-- A centre-line miss does not prove a junction is open. At a stationary
-- approach, check the car's footprint ahead and both cross-street mouths.
-- Ignore actors on the pavement outside the path.
local function openJunction(t, call, ctx, turn)
	if t.blind then
		-- The normal runway starts 6 m ahead. Check the gap immediately
		-- beyond the bumper as well when no reliable ray is available.
		local near = t.sensor.front+1.6
		local x,y,z = ctx.px+near*ctx.fx,ctx.py+near*ctx.fy,ctx.pz+near*(ctx.fz or 0)
		if not empty(call,x,y,z,1.5)
			or call("ENTITY::_IS_ANY_ENTITY_NEAR_POINT","i32,v3,f32->b",3,x,y,z,1.5)~=false then return false end
	end
	if not runwayClear(call,ctx,18) then return false end
	local d = if turn then math.clamp(turn.ahead,6,13) else t.sensor.front+7
	local x,y,z = ctx.px+ctx.fx*d,ctx.py+ctx.fy*d,ctx.pz+(ctx.fz or 0)*d
	if call("PATH::IS_POINT_ON_ROAD","v3,h->b",x,y,z,t.veh) ~= true then return false end
	for side = -1,1,2 do
		for across = 4,16,4 do
			local px,py = x-side*across*ctx.fy,y+side*across*ctx.fx
			local road = call("PATH::IS_POINT_ON_ROAD","v3,h->b",px,py,z,t.veh)
			if road == nil then return false end
			if road and not empty(call,px,py,z,2.1) then return false end
		end
	end
	return true
end

-- Check a left semicircle between the approach and the GPS return lane.
-- A straight line from the nose cannot establish clearance across a median.
local function leftArc(t,call,ctx,turn)
	local ax,ay = -turn.ex,-turn.ey
	local dx,dy = turn.cx-ctx.px,turn.cy-ctx.py
	local forward = dx*ax+dy*ay
	local width = (turn.exitY-ctx.py)*ax-(turn.exitX-ctx.px)*ay
	if width < -1 or width>14 or forward<2 or math.abs(ctx.pz-turn.z)>4 then return false end
	local radius = math.clamp(width*0.5,3.6,7)
	for i=0,10 do
		local angle = i*math.pi/10
		local along = forward-radius+radius*math.sin(angle)
		local left = radius*(1-math.cos(angle))
		local x,y = ctx.px+along*ax-left*ay,ctx.py+along*ay+left*ax
		if call("PATH::IS_POINT_ON_ROAD","v3,h->b",x,y,turn.z,t.veh)~=true then return false end
		if along^2+left^2>20 and (not empty(call,x,y,turn.z,2.2)
			or call("ENTITY::_IS_ANY_ENTITY_NEAR_POINT","i32,v3,f32->b",3,x,y,turn.z,1.65)~=false) then
			return false
		end
	end
	return true
end

function Maneuver.prepareU(t,call,ctx,preview,dt)
	local turn,m = preview.turn,ctx.motion
	local last = t.lastDrift
	if not t.profile.unrestricted or not preview.confident or not turn or not turn.uturn
		or math.abs(turn.angle)<165 or turn.ahead>32 or not turn.exitX or not turn.exitY
		or not turn.ex or not turn.ey or not turn.z or not Surface.exit(t,turn)
		or not t.clearPath or t.probeUnsafe or t.noProbe or t.obstacle or t.pass or t.hazardHold
		or not m.confident or ctx.menu or ctx.nitro or t.tapFailed or dt>0.1
		or t.remaining<turn.ahead+18 then
		t.uArc = nil
		return
	end
	if last and (last.x-turn.cx)^2+(last.y-turn.cy)^2<100 then
		if not t.handbrake then t.uArc = nil end
		return
	end
	if (t.driftWait or 0)>0 or ctx.fx*turn.ex+ctx.fy*turn.ey> -0.90 or m.turn_rate< -0.12 then
		t.uArc = nil
		return
	end
	t.arcScan = (t.arcScan or 0)-dt
	if t.arcScan>0 and t.arcX==turn.cx and t.arcY==turn.cy then return end
	t.arcScan,t.arcX,t.arcY = 0.10,turn.cx,turn.cy
	local ok,clear = pcall(leftArc,t,call,ctx,turn)
	t.uArc = ok and clear
end

local function lift(t, call)
	if t.handbrake then
		call("VEHICLE::SET_VEHICLE_HANDBRAKE", "h,b->", t.veh, false)
		t.handbrake = nil
		log(string.format("handbrake off, peak measured slip %.1f deg", t.tapSlip or 0))
	end
end

-- Use the vehicle brake rather than faking pedal input: real pedals
-- must still cancel the task. Only release a brake we requested.
local function foot(t, call, on)
	-- The coordinate task also writes vehicle inputs. Renew pressure
	-- during braking and send zero once when handing control back.
	if not on and not t.footBrake then return true end
	if not pcall(call, "VEHICLE::SET_VEHICLE_BRAKE", "h,f32->", t.veh, if on then 1.0 else 0.0) then
		if on then t.brakeUnavailable = true end
		return false
	end
	if t.footBrake==on then return true end
	t.footBrake = on
	if not on then t.scanIn = 0 end -- recheck the turn-in corridor on release
	log(if on then "service brake on" else "service brake off")
	return true
end

-- GPS sometimes retires the turn before the car finishes rotating.
-- Retain the entry pace briefly, unless the next bend needs a lower one.
function Maneuver.exitLimit(t, ctx)
	local last, m = t.lastDrift, ctx.motion
	if not t.profile.unrestricted then
		t.lastDrift, t.driftWait = nil, 0
		return nil
	end
	if not last or last.aligned or t.driftWait <= 0 then return nil end
	if m.confident and m.speed > 4 and ctx.fx*last.ex+ctx.fy*last.ey > 0.98
		and m.vx*last.ex+m.vy*last.ey > 0.98*m.speed and math.abs(m.turn_rate)<0.23 then
		last.aligned = true
		log(if last.uturn then "left U-turn: exit aligned" else "wide corner: exit aligned")
		return nil
	end
	return last.entrySpeed
end

local function turnIn(t,call,ctx,turn,progress)
	local m,last = ctx.motion,t.lastDrift
	if turn and turn.uturn then
		return t.uArc and not t.handbrake and m.speed>=8 and m.speed<=15
			and turn.ahead>=2 and turn.ahead<=math.clamp(m.speed*0.60,5,8)
			and ctx.fx*m.vx+ctx.fy*m.vy>0.96*m.speed and m.turn_rate>0.08 and m.turn_rate<1.1
			and call("VEHICLE::IS_VEHICLE_ON_ALL_WHEELS","h->b",t.veh)==true
			and call("VEHICLE::_IS_VEHICLE_HANDBRAKE_ON","h->b",t.veh)==false
			and leftArc(t,call,ctx,turn)
	end
	return turn and not turn.uturn and not t.handbrake and not t.pass and not ctx.menu and not ctx.nitro
		and not t.tapFailed and (t.driftWait or 0)<=0 and t.clearPath and not t.probeUnsafe and not t.noProbe
		and m.confident and m.speed>8 and m.speed<=25 and t.remaining>35
		and math.abs(turn.angle)>=45 and math.abs(turn.angle)<=112
		and turn.ahead<=m.speed and turn.entry and progress<=turn.entry+10
		and math.sign(turn.angle)*m.turn_rate>0.025 and math.abs(m.turn_rate)<1.05
		and ctx.fx*m.vx+ctx.fy*m.vy>0.98*m.speed and Surface.exit(t,turn)
		and (not last or (turn.cx-last.x)^2+(turn.cy-last.y)^2>=100)
		and call("VEHICLE::IS_VEHICLE_ON_ALL_WHEELS","h->b",t.veh)==true
		and call("VEHICLE::_IS_VEHICLE_HANDBRAKE_ON","h->b",t.veh)==false
		and wideCorner(call,ctx,turn)
end

function Maneuver.brake(t, call, ctx, cap, turn, progress)
	local m = ctx.motion
	local overspeed = if t.footBrake then -0.25 elseif cap < 2 then 0.12 else 0.65
	local speed = m.speed
	if t.pass and t.pass.moving and t.pass.phase=="out" and not t.pass.abort and cap>=speed then
		overspeed = 0
	end
	if t.handbrake then
		if m.confident and speed > 0 then
			local slip = math.deg(math.atan2(math.abs(ctx.fx*m.vy-ctx.fy*m.vx),ctx.fx*m.vx+ctx.fy*m.vy))
			t.tapSlip = math.max(t.tapSlip,slip)
		end
		-- A new hazard can require the service brake in this very frame.
		local reversing = t.lastDrift.uturn
		if not t.clearPath or t.probeUnsafe or t.noProbe or t.tapSlip >= (if reversing then 28 else 12)
			or not Surface.exit(t,turn) or (reversing and (not t.uArc or not turn.uturn or m.turn_rate< -0.12))
			or (not reversing and turn.uturn) or t.lastDrift.aligned or speed > cap+5 then
			lift(t,call)
		end
	end
	if t.close and t.close.closing and cap > 0 and not t.footBrake then
		-- Allow for motion-filter lag only during a measured crawl. A
		-- stop request always uses the full measured vehicle speed.
		speed = math.clamp(t.close.closing, math.max(0, speed - 0.3), speed)
	end
	-- Hand off the last few m/s to the turn-in tap, never stack brakes.
	t.tapReady = false
	if turn and t.profile.unrestricted and speed<=cap+4 and not t.probeUnsafe and not t.obstacle then
		local ok,ready = pcall(turnIn,t,call,ctx,turn,progress)
		if ok and ready then t.tapReady,overspeed = true,4 end
		-- A slip-triggered release should let the rear settle. Do not jab
		-- the service brake on that same turn unless the road is blocked.
		local last = t.lastDrift
		if last and not last.aligned and t.driftWait>0 and t.clearPath and not t.probeUnsafe
			and not t.noProbe and Surface.exit(t,turn) and not turn.uturn
			and (turn.cx-last.x)^2+(turn.cy-last.y)^2<100 then overspeed = 4 end
	end
	-- Full brake is for a physical constraint, not a cruise governor.
	-- A stale sweep, a heading mismatch or a momentary yaw estimate can
	-- lower the cruise request without repeatedly locking the wheels.
	local physical = t.obstacle or t.observed or t.close or t.hazardHold or t.offroad
		or (t.surface and t.surface.ahead==false) or t.corner or t.slowZone
		or (t.pass and (t.pass.abort or t.pass.pending))
	local bend = (turn and t.turnCap and math.abs(turn.angle)>=30 and t.turnCap<speed)
		or (t.plan and t.plan.cap<speed and t.plan.straight<math.max(12,speed*1.5))
		or (t.clearPath and not t.probeUnsafe and t.rampLimit and t.rampLimit<speed)
	if not physical and bend then
		overspeed = if t.footBrake then 0.5 else 1.5
	end
	local on = (physical or bend) and t.profile.unrestricted and not t.brakeUnavailable and not ctx.menu and not t.handbrake
		and m.confident and speed > 0.15 and speed > cap + overspeed
		and cap < t.profile.max
	if not foot(t, call, on == true) and not on then error("could not release service brake") end
end

-- 1.0.2.1 takes an additive torque delta. Zero restores stock. Do not
-- change the gearbox, force a velocity or install/refill a nitrous kit.
local function turbo(t,call,on)
	if (t.turbo==true)==on then return true end
	local ok = pcall(call,"VEHICLE::SET_VEHICLE_CHEAT_POWER_INCREASE","h,f32->",t.veh,if on then 0.32 else 0)
	if ok then
		t.turbo = on
		log(if on then "turbo torque on" else "turbo torque off")
	else
		log("turbo torque change failed")
	end
	return ok
end

local function stopBurst(t,call)
	t.boost,t.boostCheck,t.firing = nil,nil,nil
	return turbo(t,call,false)
end

-- Resolve a named action on this build. INPUT_VEH_HORN is a different
-- control. Neither a lookup nor an accepted PAD write proves activation.
local function nitrous(t,call)
	local ok,kit = pcall(call,"VEHICLE::_HAS_NITROUS","h->b",t.veh)
	if not ok or kit~=true then
		return nil,if ok and kit==false then "no kit" else "kit check unavailable"
	end
	for _,name in {"input_veh_nitrous","input_veh_nitro"} do
		local hash = vise.joaat(name)
		local found,id = pcall(call,"PAD::_GET_INPUT_ACTION_FOR_SCRIPT","u32->u64",hash)
		local value = found and (type(id)=="string" or type(id)=="number") and tonumber(id)
		if value and value>0 and value~=0xFFFFFFFF and value<2^64 then return hash,name end
	end
	return nil,"kit present, no supported action"
end

-- The vehicle switch is independent of the coordinate mission's style.
-- Reapply it when a mission is issued or a red-light hold is detected.
function Maneuver.rules(t,call,refresh)
	local ignore = t.profile.unrestricted==true or t.clear==true
	if (not refresh and ignore==(t.rulesOff==true)) or t.rulesUnavailable then return end
	local ok = pcall(call, "VEHICLE::_SET_VEHICLE_FOLLOWS_TRAFFIC_RULES", "h,b->", t.veh, not ignore)
	if ok then
		if t.profile.unrestricted and not t.rulesOff then log("Mad Max vehicle traffic rules off") end
		t.rulesOff = ignore
	else
		t.rulesUnavailable = true
		log("vehicle traffic override unavailable, using task style only")
	end
end

function Maneuver.release(t, call)
	-- Never allow a failed optional control to skip the task cancellation.
	local ok = pcall(lift, t, call)
	ok = releaseDemand(t,call) and ok
	ok = foot(t, call, false) and ok
	if t.rulesOff then
		local restored = pcall(call, "VEHICLE::_SET_VEHICLE_FOLLOWS_TRAFFIC_RULES", "h,b->", t.veh, true)
		if restored then t.rulesOff = false end
		ok = ok and restored
	end
	ok = stopBurst(t,call) and ok
	t.clear = false
	if not ok then log("could not confirm temporary controls restored") end
	return ok
end

local function update(t, call, ctx, profile, preview, dt, cap)
	local m, turn = ctx.motion, if t.exiting then nil else preview.turn
	local fast = profile == "mad_max"
	if t.burstProfile and t.burstProfile~=profile then
		stopBurst(t,call)
		t.boostWait,t.burstProfile = 0,nil
	end
	local alongside = fast and t.pass and (t.pass.phase == "alongside" or (t.pass.cut and t.pass.phase == "back")) and not t.pass.abort
		and t.clearPath and t.sampleAge <= 0.2
	t.boostWait = math.max(0, (t.boostWait or 0) - dt)
	t.driftWait = math.max(0, (t.driftWait or 0) - dt)
	t.scanIn = (t.scanIn or 0) - dt
	local scan = t.scanIn <= 0 or (t.exiting and not t.wasExiting)
	t.wasExiting = t.exiting
	local blocked = dt > 0.2 or t.noProbe or not t.sensor or t.observed or (t.lead and not fast)
		or (t.pass and not alongside) or t.remaining < (if t.uArc then 18 else 30)
		or (fast and (t.footBrake or t.obstacle or t.probeUnsafe or not t.clearPath))
	-- The occupancy check is independent of the asynchronous rays. It
	-- can verify a stopped car's path without authorizing a moving pass.
	local stationary = fast and not ctx.menu and m.speed<0.5 and preview.confident and t.sensor
		and not t.obstacle and not t.observed and not t.lead and not t.pass and not t.footBrake
		and not t.handbrake and not t.offroad and t.remaining>30 and dt<=0.1
	if not stationary then
		t.openScans = 0
	elseif (t.junctionIn or 0)<=0 then
		t.junctionIn = SCAN
		t.openScans = if openJunction(t,call,ctx,turn) then (t.openScans or 0)+1 else 0
	else
		t.junctionIn -= dt
	end
	if blocked then
		t.clearSamples = 0
		t.runway = false
	elseif scan then
		t.scanIn = SCAN
		t.clearSamples = if crossing(call, ctx, t.sensor.front) then (t.clearSamples or 0) + 1 else 0
		t.runway = (profile == "mad_max" or profile == "hurry") and m.speed > 8
			and runwayClear(call,ctx,18)
	end
	t.clear = (t.clearSamples or 0) >= 2

	local stable = not blocked and (fast or t.clear) and not t.light and not t.blocked and not ctx.menu
		and (fast or profile == "hurry") and preview.confident and m.confident
		and (not fast or (not t.offroad and t.surface and t.surface.under))
		and dt > 0 and dt <= 0.1 and m.speed > (if t.uArc then 6 else 8)
		and t.remaining > (if t.uArc then 18 else 35)
		and (ctx.fx*m.vx + ctx.fy*m.vy) > (if t.handbrake and t.lastDrift.uturn then 0.87 else 0.96)*m.speed
	if not stable then
		lift(t, call)
		return stopBurst(t,call)
	end
	if t.handbrake then
		t.handbrake -= dt
		local ok,held = pcall(call,"VEHICLE::_IS_VEHICLE_HANDBRAKE_ON","h->b",t.veh)
		if not fast or t.handbrake <= 0 or not turn or math.abs(m.turn_rate) > (if t.lastDrift.uturn then 2.1 else 1.15)
			or not ok or held~=true
			or call("VEHICLE::IS_VEHICLE_ON_ALL_WHEELS", "h->b", t.veh) ~= true then
			lift(t, call)
		elseif t.lastDrift.uturn then
			local last = t.lastDrift
			local yaw = last.fx*ctx.fy-last.fy*ctx.fx
			if yaw< -0.025 or yaw>0.85 or (t.handbrake<0.20 and yaw<0.025) then
				lift(t,call)
			end
		end
		return
	end
	-- A single short tap after turn-in. Stop at slip onset and leave the
	-- steering and recovery to the game's existing driving task.
	local last = t.lastDrift
	if last and (ctx.px-last.x)^2 + (ctx.py-last.y)^2 > 35^2 then t.lastDrift, last = nil, nil end
	if fast and turn and t.tapReady then
		if not stopBurst(t,call) then return end
		if not pcall(call,"VEHICLE::SET_VEHICLE_HANDBRAKE","h,b->",t.veh,true) then
			t.tapFailed = true
			log("handbrake request unavailable")
			return
		end
		t.lastDrift = {x=turn.cx, y=turn.cy, ex=turn.ex, ey=turn.ey, entrySpeed=m.speed,
			uturn=turn.uturn,fx=ctx.fx,fy=ctx.fy}
		t.tapSlip = 0
		if turn.uturn then
			t.handbrake,t.driftWait = 0.44,3.5
			log(string.format("left U-turn: drift request %.1f m before apex at %.1f m/s",turn.ahead,m.speed))
		else
			t.handbrake, t.driftWait = 0.24, 1.7
			log(string.format("wide corner: handbrake tap at %.1f m/s, %.0f degrees",m.speed,turn.angle))
		end
		return
	end

	-- As soon as the wheels and travel agree on the exit, allow a fresh
	-- burst. A new turn ahead still gets its own braking distance.
	local exitLine = fast and last and last.ex and last.ey
		and ctx.fx*last.ex + ctx.fy*last.ey > 0.985
		and m.vx*last.ex + m.vy*last.ey > 0.985*m.speed and math.abs(m.turn_rate) < 0.1
	local launch = exitLine and not last.launched
	local runway = if fast then math.max(50,m.speed + m.speed^2/(2*(t.handling or t.profile).brake)) else math.max(80,m.speed*4)
	if t.corner or not t.runway or (fast and not t.surface.ahead) or (ctx.nitro and not t.firing)
		or m.speed < (if exitLine then 8 elseif fast then 10 else 12)
		or m.speed >= (cap or t.speed) - 0.5 or math.abs(m.turn_rate) > (if fast then 0.1 else 0.06)
		or (t.driftWait > 0.9 and not exitLine) or t.remaining < runway or (turn and turn.ahead < runway)
		or (t.plan and (t.plan.straight < runway or ctx.fx*t.plan.fx + ctx.fy*t.plan.fy < 0.985))
		or (fast and (not t.clearPath or t.sampleAge > 0.2)) then
		return stopBurst(t,call)
	end
	local passLaunch = alongside and not t.pass.boosted
	if not t.boost and (not scan or (t.boostWait > 0 and not launch and not passLaunch)) then return end
	if scan then
		if call("VEHICLE::IS_VEHICLE_ON_ALL_WHEELS", "h->b", t.veh) ~= true
			or not runwayClear(call,ctx,math.clamp(runway,74,110)) then
			return stopBurst(t,call)
		end
	end
	if not t.boost then
		local action,status = nitrous(t,call)
		if status~=t.nosStatus then
			log("NOS: "..status)
			t.nosStatus = status
		end
		t.firing = action
		if not fast and not t.firing then return end
		t.burstProfile = profile
		if launch then last.launched = true end
		if alongside then t.pass.boosted = true end
		t.boostWait, t.boost = if fast then 3.25 else 6, if fast then 1.25 else 0.55
		if t.firing then t.boostCheck = 0.25 end
	end
	if t.firing then
		if ctx.nitro and t.boostCheck then
			log("NOS active confirmed")
			t.boostCheck = nil
		end
		if not ctx.nitro and not t.boostCheck then return stopBurst(t,call) end
		if t.boostCheck then t.boostCheck -= dt end
		local ok,sent
		if not t.boostCheck or t.boostCheck>0 then
			ok,sent = pcall(call,"PAD::SET_CONTROL_VALUE_NEXT_FRAME","i32,u32,f32->b",0,t.firing,1)
		end
		if not ok or sent~=true then
			t.firing,t.boostCheck = nil,nil
			log("NOS request not confirmed by vehicle")
		elseif fast and ctx.nitro then
			t.boost = math.max(t.boost,0.12)
		end
	end
	if not t.firing and (not fast or ctx.nitro or not turbo(t,call,true)) then return stopBurst(t,call) end
	t.boost -= dt
	if t.boost <= 0 then stopBurst(t,call) end
end

function Maneuver.tick(t, call, ctx, profile, preview, dt, cap)
	local wasClear = t.clear == true
	local ok, err = pcall(update, t, call, ctx, profile, preview, dt, cap)
	if not ok then
		t.openScans, t.clear, t.runway = 0,false,false
		stopBurst(t,call)
		pcall(lift,t,call)
		if not t.maneuverError then log("maneuver interrupted: "..tostring(err)) end
	end
	t.maneuverError = not ok
	Maneuver.rules(t,call,false)
	return wasClear ~= (t.clear == true)
end

return Maneuver
