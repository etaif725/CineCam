--!nonstrict
-- Local VISE 0.9.8 / 1.0.2.1 test build. Never start on load or preset change.
-- Live state is vehicle-scoped. VISE has no script-specific autopilot token.
local LIVE_TEST = true

local Config = require("cinecam_config")
local Features = require("cinecam_features")
local Traffic = require("cinecam_traffic")
local Surface = require("cinecam_surface")
local Handling = require("cinecam_handling")
local Route = require("cinecam_route")
local Pass = require("cinecam_pass")
local Maneuver = require("cinecam_maneuver")
local Parking = require("cinecam_parking")
local SAMPLE = 0.25
local OFFER_SECONDS = 7
local STOP_RANGE = 3.5
local START_TIMEOUT = 1.0
local GPS_START_TIMEOUT = 0.8
local DRIVE_TO_COORD = 1
local HALT_TIMEOUT = 5

local function log(text)
	vise.log("cinecam: Auto Drive test: " .. text)
end

-- Target speed and vehicle-channel feedback are separate measurements.
local function trackPace(t, ctx, preview, dt)
	-- Mission, ped cruise and measured speed can diverge for an entire
	-- straight. Report sustained shortfalls even while braking or following.
	if t.profile.unrestricted and ctx.motion.speed>=1 and ctx.motion.speed<t.profile.max-5 and not ctx.menu then
		t.paceReport = (t.paceReport or 3)-dt
		if t.paceReport<=0 then
			t.paceReport = 10
			local surface = t.surface
			local road = if t.offroad then "offroad" elseif not surface or surface.under==nil then "unknown"
				elseif surface.ahead==false then "transition" elseif surface.inferred then "inferred" else "asphalt"
			local hazard = t.obstacle or t.observed
			log(string.format("Mad Max pace m/s: actual=%.1f mission=%.1f cruise=%.1f road=%s GPS=%s straight=%.0fm clear=%s brake=%s pass=%s hit=%s gap=%.1f age=%.2f unsafe=%s",
				ctx.motion.speed,t.racePace or -1,t.speed,road,preview.mismatch or "matched",
				if t.plan then t.plan.straight else 0,tostring(t.clearPath),tostring(t.footBrake==true),
				if t.pass then t.pass.phase else t.passReason or "none",
				if hazard then hazard.kind or "vehicle" else "none",if hazard then hazard.gap else -1,
				t.sampleAge or -1,tostring(t.probeUnsafe==true or t.noProbe==true)))
		end
	else
		t.paceReport = nil
	end
	if not t.profile.unrestricted or t.speed ~= t.profile.max or ctx.menu or ctx.nitro
		or t.handbrake or t.footBrake or t.noProbe or not t.clearPath
		or not t.sampleAge or t.sampleAge > 0.24 or not preview.confident
		or not ctx.motion.confident or ctx.motion.speed < 1 or dt <= 0 or dt > 0.1 then
		t.fullPace = nil
		return
	end
	local elapsed = t.fullPace or 0
	t.fullPace = elapsed + dt
	if elapsed < 5 and t.fullPace >= 5 then
		log(string.format("5s max pace: request %.1f m/s, actual %.1f m/s, accelerator request=%s",
			t.speed,ctx.motion.speed,if t.pedalHeld then "100%" else "GPS only"))
	end
end

local function finite(v)
	return type(v) == "number" and v - v == 0
end

local function point(p)
	return p and finite(p.x) and finite(p.y) and finite(p.z)
		and (p.x ~= 0 or p.y ~= 0 or p.z ~= 0)
end

local function near(a, b, radius)
	if not point(a) or not point(b) or math.abs(a.z - b.z) > 2.5 then
		return false
	end
	local dx, dy = a.x - b.x, a.y - b.y
	return dx * dx + dy * dy <= radius * radius
end

-- Race uses a full-ability driver. Ease the AI's line through sharp
-- curves and keep it eased across short gaps in the GPS turn data.
local function raceDriver(t, call, ctx, preview, dt)
	local wanted = 0
	if ctx and t.profile.unrestricted then
		if not t.raceDriver then
			pcall(call,"PED::SET_DRIVER_ABILITY","h,f32->",t.ped,1.0)
			t.raceDriver = true
		end
		local m, turn = ctx.motion, preview.confident and preview.turn
		local look = math.clamp(55+2.2*m.speed,65,150)
		local curve = turn and math.abs(turn.angle)>=30 and turn.ahead<=look
		if curve or (m.speed>12 and math.abs(m.turn_rate or 0)>0.42) then
			t.curveHold = 0.5
		else
			t.curveHold = math.max(0,(t.curveHold or 0)-dt)
		end
		wanted = if t.corner then 0.35 elseif t.curveHold>0 or t.offroad or t.blind then 0.6 elseif t.pass then 0.75 else 1.0
	elseif not t.raceDriver then
		return
	else
		t.raceDriver, t.curveHold = nil, nil
	end
	if t.aggression ~= wanted then
		pcall(call,"PED::SET_DRIVER_AGGRESSIVENESS","h,f32->",t.ped,wanted)
		t.aggression = wanted
	end
end

local function vise_adapter(native, task_id)
	local call = native.call
	local index, out = buffer.create(4), buffer.create(16)
	local adapter = { parking = Parking.new(native) }

	function adapter.endpoint(slot)
		-- Recheck map priority and the actual last node before issuing a task.
		if slot ~= 0 and slot ~= 1 and slot ~= 2 and slot ~= 3 then return nil, false, "invalid GPS slot" end
		if call("MAP::IS_WAYPOINT_ACTIVE", "->b") ~= (slot == 0) then return nil, false, "map route changed" end
		if call("PATH::_HAS_ROUTE_IN_GPS_SLOT", "i32->b", slot) ~= true then return nil, false, "GPS slot empty" end
		local rendered = call("PATH::_GET_RENDER_ROUTE_IN_GPS_SLOT", "i32->b", slot) == true
		local count = call("PATH::_GET_POINTS_COUNT_OF_ROUTE_IN_GPS_SLOT", "i32->i32", slot)
		if not finite(count) or count < 2 or count > 0x7fffffff or count % 1 ~= 0 then
			return nil, false, "invalid GPS point count"
		end
		buffer.writei32(index, 0, count - 1)
		if call("PATH::_GET_POINT_OF_ROUTE_IN_GPS_SLOT", "i32,buf,buf->b", slot, index, out) ~= true then
			return nil, false, "endpoint read failed"
		end
		return { x = buffer.readf32(out, 0), y = buffer.readf32(out, 4), z = buffer.readf32(out, 8) }, rendered, nil, count
	end

	function adapter.position(veh)
		local x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", veh, true)
		return { x = x, y = y, z = z }
	end

	function adapter.limit(veh)
		local ok, speed = pcall(call, "VEHICLE::_GET_SEGMENT_SPEED_LIMIT_FOR_VEHICLE", "h,b->f32", veh, false)
		return if ok then speed else nil
	end

	local function state(t, expected)
		t.task = call("TASK::_TASK_VEHICLE_IS_AUTOPILOT_ACTIVE", "h->b", t.veh)
		t.flag = call("VEHICLE::_GET_AUTOPILOT_ACTIVE", "h->b", t.veh)
		-- The 1.0.2.1 coordinate task runs with the separate vehicle switch
		-- reading false. Both must be idle before starting and after release.
		return t.task == expected and (expected or t.flag == false)
	end

	local function issued(t)
		if not t.issued or not native.handle_valid(t.veh) then return false end
		-- The offline fixture also models replacement on the same car.
		-- On VISE only the initial idle state and uninterrupted task are observable.
		return not task_id or (t.id ~= nil and task_id(t.veh, t.ped) == t.id)
	end

	function adapter.active(t)
		return issued(t) and native.handle_valid(t.ped) and state(t, true)
	end

	function adapter.valid(t)
		return native.handle_valid(t.veh) and native.handle_valid(t.ped)
	end

	function adapter.traffic(t, ctx, dt)
		Traffic.sample(t, ctx, native, dt)
		-- Only withdraw a warp check introduced during our own trip.
		if t.hadCheck == false and adapter.active(t)
			and call("VEHICLE::DOES_VEHICLE_HAVE_STUCK_VEHICLE_CHECK", "h->b", t.veh) == true then
			call("VEHICLE::REMOVE_VEHICLE_STUCK_CHECK", "h->", t.veh)
			log("removed automatic stuck recovery")
		end
	end

	-- A successful input write is not proof that the native driver slowed.
	-- If it keeps closing on a physical obstruction despite sustained braking,
	-- lower the vehicle mission once. Keep that reduction through ray flicker.
	local function brakeResponse(t,speed,cap,dt)
		if not t.profile.unrestricted then
			t.brakeTrial,t.hazardHold = nil,nil
			return
		end
		local hazard = t.obstacle or t.observed
		if t.hazardHold then
			if hazard and cap<speed+1 and t.sampleAge and t.sampleAge<=0.24 then
				t.hazardHold = 0.25
			else
				t.hazardHold -= dt
				if t.hazardHold<=0 then t.hazardHold = nil end
			end
		end
		local closing = if hazard and not hazard.crossing then speed-(hazard.speed or 0) else speed
		if not hazard or hazard.gap>closing*2 or t.corner or t.hazardHold or not t.footBrake or speed<15 or speed<cap+4 then
			t.brakeTrial = nil
			return
		end
		local trial = t.brakeTrial
		if not trial then
			t.brakeTrial = {speed=speed,elapsed=0}
			return
		end
		trial.elapsed += dt
		if trial.elapsed>=0.2 then
			if trial.speed-speed<2*trial.elapsed then
				t.hazardHold = 0.25
				log(string.format("brake response low: %.1f -> %.1f m/s, gap %.1f m, reducing mission",trial.speed,speed,hazard.gap))
			end
			t.brakeTrial = nil
		end
	end

	function adapter.probe(t, ctx, cfg, preview, dt)
		t.plan = Route.drivePlan(preview, ctx.motion.speed, (t.profile.unrestricted and t.handling) or t.profile)
		-- The first available shape handle belongs to the bumper. A
		-- serial material scan must not starve every forward sweep.
		Traffic.probe(t, ctx, native, dt)
		Surface.tick(t,ctx,call,preview,dt)
		Handling.update(t, ctx, call, dt)
		Maneuver.prepareU(t,call,ctx,preview,dt)
		Traffic.corner(t,ctx,preview,dt)
		t.rampLimit = if t.handling then Handling.rampLimit(t.handling,ctx.motion) else nil
		local passChanged = Pass.tick(t, native, ctx, cfg.drive_profile, preview, dt)
		raceDriver(t,call,ctx,preview,dt)
		Traffic.closeQueue(t, ctx, call, preview, dt)
		local exitLimit = Maneuver.exitLimit(t,ctx)
		local cap, style
		if t.profile.unrestricted then
			cap, style = Traffic.target(t, preview, t.remaining, STOP_RANGE, ctx.motion.speed)
			if exitLimit then cap = math.min(cap,exitLimit) end
		end
		if not Maneuver.accelerate(t,call,ctx,preview,dt,cap) then error("accelerator release failed") end
		if cap or t.footBrake then
			Maneuver.brake(t,call,ctx,cap or 0,if t.exiting or not preview.confident then nil else preview.turn,preview.progress)
		end
		brakeResponse(t,ctx.motion.speed,cap,dt)
		if t.hazardHold then cap = math.min(cap,7) end
		local rulesChanged = Maneuver.tick(t, call, ctx, cfg.drive_profile, preview, dt, cap)
		return rulesChanged or passChanged, cap, style
	end

	-- The vehicle flag belongs to the coordinate task, not the ped.
	function adapter.assist(t, reason, refresh)
		local on = reason ~= nil
		if (not refresh and (t.assisting == true) == on) or t.assistUnavailable then return end
		if not adapter.active(t) then return end
		local ok = pcall(call,"TASK::_REQUEST_AUTOPILOT_DRIVE_FLAG","h,b->",t.veh,on)
		if not ok then
			t.assistUnavailable = true
			log("vehicle drive flag unavailable")
			return
		end
		t.assisting = on
		if on then log("vehicle drive flag requested: " .. reason) end
	end

	-- A ped cruise write alone cannot change the vehicle mission's original
	-- target. Change it at a corner boundary, never at each braking sample.
	function adapter.missionSpeed(t)
		if not t.profile.unrestricted then return nil end
		local pace = if t.slowZone then 11.1 elseif t.offroad then 18 elseif t.approach then 20 else t.profile.max
		if t.noProbe or t.blind then pace = math.min(pace,t.profile.blind) end
		if t.hazardHold then pace = math.min(pace,7) end
		return if t.corner then math.min(pace,t.corner.pace) else pace
	end

	local function coordinate(t, speed, style)
		local p = t.destination
		t.racePace = adapter.missionSpeed(t)
		if t.corner or t.cornerActive then
			log(string.format("corner %s: mission %.1f m/s, cruise %.1f m/s, ahead %.1f m",
				if t.corner then "entry" else "release",t.racePace or speed,speed,if t.corner then t.corner.ahead else 0))
		end
		t.cornerActive = t.corner~=nil
		t.missionStyle = style
		call("VEHICLE::_ALLOW_AUTOPILOT_FOR_VEHICLE", "h,b->", t.veh, true)
		t.allowed = true
		call("TASK::_TASK_VEHICLE_AUTOPILOT_TO_COORD", "h,i32,v3,f32,u64->",
			t.veh, DRIVE_TO_COORD, p.x, p.y, p.z, t.racePace or speed, style)
		if task_id then
			t.id = task_id(t.veh, t.ped)
			if t.id == nil then return false end
		end
		t.issued = true
		call("VEHICLE::_SET_AUTOPILOT_ACTIVE", "h,b->", t.veh, true)
		return true
	end

	function adapter.start(t, speed, ctx, preview)
		if not state(t, false) or (task_id and task_id(t.veh, t.ped) ~= nil)
			or call("VEHICLE::IS_VEHICLE_BEING_BROUGHT_TO_HALT", "h->b", t.veh) ~= false then
			log("refused: existing or unknown autopilot")
			return false
		end
		local checked, existed = pcall(call, "VEHICLE::DOES_VEHICLE_HAVE_STUCK_VEHICLE_CHECK", "h->b", t.veh)
		if checked then t.hadCheck = existed end
		raceDriver(t,call,ctx,preview,0)
		if not coordinate(t,speed,t.style) then return false end
		log(string.format("requested %.1f m/s, %.0f m remaining, style %s", t.racePace or speed, t.best,t.style))
		return true
	end

	function adapter.pace(t, speed, style, reassert, restart)
		if not adapter.active(t) then
			return false
		end
		local race = adapter.missionSpeed(t)
		if restart or race ~= t.racePace or (race and style ~= t.missionStyle) then
			if not coordinate(t,speed,style) or not adapter.active(t) then return false end
			adapter.assist(t,if t.assisting then "Race refresh" else nil,true)
			if race then Maneuver.rules(t,call,true) end
		elseif race and reassert then
			Maneuver.rules(t,call,true)
		end
		if reassert or style ~= t.style then
			call("TASK::SET_DRIVE_TASK_DRIVING_STYLE", "h,u64->", t.ped, style)
		end
		call("TASK::SET_DRIVE_TASK_MAX_CRUISE_SPEED", "h,f32->", t.ped, speed)
		call("TASK::SET_DRIVE_TASK_CRUISE_SPEED", "h,f32->", t.ped, speed)
		return true
	end

	function adapter.confirm(t)
		if t.racePace then
			Maneuver.rules(t,call,true)
			if t.racePace==t.profile.max and t.matched then adapter.assist(t,"Race") end
			if t.speed ~= t.racePace and not adapter.pace(t,t.speed,t.style,false) then return false end
		end
		return true
	end

	function adapter.endHalt(t)
		if not t.haltRelease then
			call("VEHICLE::STOP_BRINGING_VEHICLE_TO_HALT", "h->", t.veh)
			t.haltRelease = 0
		end
		return call("VEHICLE::IS_VEHICLE_BEING_BROUGHT_TO_HALT", "h->b", t.veh) == false
	end

	function adapter.release(t)
		if t.parking then return adapter.parking.cancel(t) end
		if native.handle_valid(t.ped) then raceDriver(t,call,nil) end
		if not native.handle_valid(t.veh) then return false end
		t.pass = nil
		local restored = Maneuver.release(t, call)
		if t.halting then
			return adapter.endHalt(t)
		end
		if not t.issued then
			call("VEHICLE::_ALLOW_AUTOPILOT_FOR_VEHICLE", "h,b->", t.veh, false)
			return true
		end
		if not issued(t) then return false end
		if t.assisting then adapter.assist(t,nil) end
		-- Switching the vehicle flag off alone leaves the coordinate task running.
		-- Never clear a ped, a pre-existing task, or a vehicle with no live task.
		local off = pcall(call, "VEHICLE::_SET_AUTOPILOT_ACTIVE", "h,b->", t.veh, false)
		local disallowed = pcall(call, "VEHICLE::_ALLOW_AUTOPILOT_FOR_VEHICLE", "h,b->", t.veh, false)
		if issued(t) and state(t, true) then
			pcall(call, "TASK::_CLEAR_VEHICLE_TASKS_IMMEDIATELY", "h->", t.veh)
		end
		local idle = state(t, false)
		t.retry = t.task == true and issued(t)
		local released = off and disallowed and idle and restored and (not task_id or task_id(t.veh, t.ped) == nil)
		log(if released then "vehicle and task inactive" else "release unconfirmed, take control")
		return released
	end

	function adapter.halt(t, distance)
		if not adapter.active(t) or not adapter.release(t) then return false end
		t.issued, t.allowed = false, false
		if call("VEHICLE::IS_VEHICLE_BEING_BROUGHT_TO_HALT", "h->b", t.veh) ~= false then return false end
		t.halting = 0
		call("VEHICLE::BRING_VEHICLE_TO_HALT", "h,f32,i32,b,b->", t.veh,
			math.clamp(distance - 1, 0.5, 24), HALT_TIMEOUT * 1000, false, false)
		log(string.format("task released, braking %.1f m from waypoint", distance))
		return true
	end

	function adapter.endReverse(t)
		if not adapter.parking.cancel(t) then return false end
		t.parking, t.halting, t.backedOut = nil, 0, true
		call("VEHICLE::BRING_VEHICLE_TO_HALT", "h,f32,i32,b,b->", t.veh, 0.75, 1800, false, false)
		return true
	end

	return adapter
end

local function allowed(ctx, accepted)
	local permitted = if accepted then ctx.route_drive_allowed == true and ctx.mission == accepted.mission
		else ctx.drive_allowed == true and ctx.mission == false
	return permitted and ctx.driver_confirmed == true
		and ctx.veh ~= nil and ctx.ped ~= nil and finite(ctx.steer)
		and ctx.motion and finite(ctx.motion.speed) and ctx.motion.speed >= 0
end

local function refusal(ctx, route)
	if not ctx.veh then return "no_vehicle" end
	if not ctx.ped or ctx.driver_confirmed ~= true then return "not_driver" end
	if ctx.mission ~= (if route then route.mission else false) then return "mission_changed" end
	if (if route then ctx.route_drive_allowed else ctx.drive_allowed) ~= true then return "drive_restricted" end
	return "invalid_motion"
end

local function distanceLeft(preview)
	return preview and (preview.driveEstimate or (if preview.confident then preview.remaining else preview.fallbackRemaining))
end

local function usable(preview, remaining, slot)
	return preview and preview.source == (if slot == 0 then "waypoint" else "mission")
		and (preview.slot == slot or (slot == 0 and preview.slot == nil)) and preview.fresh == true
		and (preview.complete == true or (preview == Route.preview() and finite(preview.driveEstimate)
			and finite(preview.prefixRemaining)))
		and type(preview.confident) == "boolean"
		and finite(preview.age) and preview.age >= 0 and preview.age <= 2 * SAMPLE
		and finite(remaining) and remaining >= 0 and finite(preview.progress)
		and point(preview.destination)
end

local function sample_limit(t, adapter)
	local limit = adapter.limit(t.veh)
	-- Require two agreeing readings before accelerating into a faster zone.
	-- Keep a short dropout from changing pace. Don't remember old limits forever.
	if not finite(limit) or limit < 4 or limit > 45 then
		t.candidate = nil
		t.misses += 1
		if t.misses >= 4 then
			t.limit = math.min(t.limit, 13)
		end
	else
		t.misses = 0
		if limit <= t.limit or (t.candidate and math.abs(t.candidate - limit) < 1) then
			t.limit = limit
		end
		t.candidate = limit
	end
end

local function controller(adapter)
	local drive = {}
	local trip = nil
	local waitingGPS = nil
	local pending = false
	local parkRequest = nil
	local offer = nil
	local supported = adapter ~= nil
	local profile, arrival
	local driveState, driveReason = "idle", "ready"
	local parkState, parkReason = "idle", "ready"

	local function set(key, state, reason, configured)
		if supported then
			Features.set(key, state, reason, configured, true)
		else
			Features.set(key, "unsupported", "drive_unavailable", configured, false)
		end
	end

	local function driveStatus(state, reason)
		driveState, driveReason = state, reason
		set("drive", state, reason, profile)
	end

	local function parkStatus(state, reason)
		parkState, parkReason = state, reason
		set("parking", state, reason, arrival)
	end

	local function scan(t, ctx, dt)
		adapter.parking.scan(t, ctx, dt)
		parkStatus(Parking.scanStatus(t))
	end

	-- The offer runs even with no pending trip. Pick up menu edits and
	-- republish after a hot reload without losing the last stop reason.
	local function settings(cfg)
		profile = Traffic.profileName(cfg.drive_profile)
		arrival = cfg.drive_arrival ~= false
		driveStatus(driveState, driveReason)
		parkStatus(parkState, parkReason)
		if not trip then Traffic.reportDrive(nil, nil, supported) end
	end

	settings(Config.values)
	set("offer", "idle", "not_eligible", false)

	function drive.available()
		return adapter ~= nil
	end

	function drive.active()
		-- The menu must offer Stop even during the confirmation window.
		return trip ~= nil or waitingGPS ~= nil
	end

	function drive.engaged()
		return trip ~= nil and trip.parking ~= "scan" and trip.starting == nil and not trip.retry
	end

	function drive.roadView(ctx)
		if not drive.engaged() or trip.veh ~= ctx.veh then return nil end
		return Traffic.view(trip, ctx.motion.speed)
	end

	function drive.needed()
		return pending ~= false or trip ~= nil or waitingGPS ~= nil or parkRequest ~= nil
	end

	function drive.park(action)
		if not pending and (action == "scan" or action == "reverse" or action == "forward" or action == "exit") then
			if waitingGPS then driveStatus("idle", "parking_handoff") end
			waitingGPS = nil
			parkRequest = action
			parkStatus("pending", action)
		end
	end

	function drive.drawParking(raster, hud, w, h)
		Parking.draw(trip, raster, hud, w, h)
	end

	function drive.toggle()
		-- A second click can withdraw a start, never undo a queued stop.
		pending = drive.active() or not pending
		if not pending then driveStatus("idle", "cancelled")
		elseif drive.active() then driveStatus("pending", "stop_requested")
		else driveStatus("pending", "start_requested") end
		if pending and not drive.active() then Route.requestRefresh() end
	end

	-- A menu start is still waypoint-only. A Yes press belongs to the exact
	-- route displayed on Coil, never a subsequently selected destination.
	function drive.offer(dt, ctx, visible, answer)
		settings(Config.values)
		local p = ctx and ctx.preview
		local remaining = distanceLeft(p)
		if not adapter or not p or p ~= Route.preview() or not usable(p, remaining, p.slot)
			or remaining <= STOP_RANGE then
			offer = nil
			set("offer", "idle", if not ctx then "not_eligible" elseif not ctx.veh then "no_vehicle"
				elseif not p then "no_route" elseif finite(remaining) and remaining <= STOP_RANGE then "at_destination"
				else "invalid_route", ctx ~= nil)
			return nil
		end
		local same = offer and offer.veh == ctx.veh and offer.slot == p.slot and offer.mission == ctx.mission
			and near(offer.destination, p.destination, 6)
		if not same then
			offer = {veh=ctx.veh, slot=p.slot, destination=p.destination, mission=ctx.mission, left=OFFER_SECONDS}
		end
		if drive.needed() then
			if pending or (trip and near(trip.destination,p.destination,6)) then offer.left = 0 end
			set("offer", "idle", offer.closed or "drive_busy", true)
			return nil
		end
		if offer.left <= 0 then
			set("offer", "idle", offer.closed or "dismissed", true)
			return nil
		end
		local eligible = allowed(ctx,offer)
		if not visible or not eligible then
			set("offer", "blocked", if not eligible then refusal(ctx,offer) else "hidden", true)
			return nil
		end
		if same and offer.shown then
			offer.left -= dt
			if offer.left <= 1e-6 or answer == false then
				offer.closed = if offer.left <= 1e-6 then "expired" else "declined"
				offer.left = 0
				set("offer", "idle", offer.closed, true)
				return nil
			end
			if answer == true then
				offer.left = 0
				offer.closed = "accepted"
				pending = {slot=p.slot, destination=p.destination, mission=ctx.mission}
				set("offer", "idle", offer.closed, true)
				driveStatus("pending", "offer_accepted")
				return nil
			end
		end
		offer.shown = true
		set("offer", "active", if p.slot == 0 then "waypoint" else "mission", true)
		return offer.left / OFFER_SECONDS
	end

	local function finish(message, reason)
		local t = trip
		local parking = parkRequest or (t and (t.parking or t.backedOut or t.seek)) or parkState == "pending"
		trip, pending, parkRequest, waitingGPS = nil, false, nil, nil
		if t and (t.allowed or t.halting or t.parking) then
			local ok, released = pcall(adapter.release, t)
			if not ok or not released then
				-- Retain Stop for a still-live task. Don't resume cruise or
				-- keep clearing tasks in the background.
				if t.retry then trip = t end
				message, reason = "drive.lost", "release_failed"
			end
		end
		local state = if message == "drive.lost" or reason == "native_error" or reason == "activation_timeout"
			or reason == "confirmation_failed" or reason == "scan_failed" or reason == "parking_timeout"
			or reason == "parking_stalled" or reason == "exit_stalled" then "failed"
			elseif message == "drive.unavailable" or message == "park.none" or message == "park.blocked" then "blocked"
			else "idle"
		reason = reason or (if message == "drive.takeover" then "manual_takeover"
			elseif message == "drive.stopped" then "stopped" elseif message == "drive.arrived" then "arrived"
			elseif message == "drive.approach" then "manual_arrival" elseif message == "park.done" then "parked"
			elseif message == "park.none" then "no_space" else "cancelled")
		driveStatus(state, reason)
		if parking and reason ~= "parking_handoff" then
			parkStatus(state, reason)
		elseif parkState == "active" then
			if message == "drive.arrived" then parkStatus("idle", "no_space")
			else parkStatus("idle", reason) end
		end
		Traffic.reportDrive(nil, nil, supported)
		return message
	end

	function drive.stop()
		if not drive.needed() then return nil end
		return finish(if drive.active() then "drive.stopped" else nil)
	end

	local function braking(t, dt, ctx)
		local speed = ctx.motion.speed
		if not t.backedOut then scan(t, ctx, dt) end
		t.halting += dt
		t.stopped = if speed <= 0.25 then t.stopped + math.min(dt, 0.1) else 0
		if t.stopped >= 0.6 or t.haltRelease then
			if t.backedOut then return finish("drive.stopped", t.exitReason) end
			local position = adapter.position(t.veh)
			local arrived = near(position, t.destination, 5)
			-- GTA sometimes completes the requested halt short of the pin.
			-- Permit a parking handoff there without declaring a false arrival.
			local canPark = near(position, t.destination, 25)
			-- Even a short approach gets a complete destination sweep. Do
			-- not roll away or keep the halt indefinitely if a probe stalls.
			if canPark and not (t.spaces and t.spaces[1]) and t.sweep and not t.scanFailed
				and t.stopped < 2.5 and t.halting < HALT_TIMEOUT then return nil end
			if not adapter.endHalt(t) then
				t.haltRelease += dt
				if t.haltRelease < 0.5 then return nil end
				log("halt release not confirmed")
				return finish("drive.lost", "halt_release_failed")
			end
			t.halting = nil
			if canPark and ctx.motion.speed < 0.5 and t.spaces and t.spaces[1] then
				log(string.format("automatic parking: %d candidates within 25 m",#t.spaces))
				local result, why = adapter.parking.begin(t, ctx, "reverse")
				if not result then return nil end
				if result ~= "park.none" then
					parkStatus("blocked", why)
					return finish(result, why)
				end
				parkStatus("idle", why)
			end
			log(if arrived then "confirmed stop at waypoint" else "stopped outside arrival radius")
			return finish(if arrived then "drive.arrived" else "drive.lost", if arrived then "arrived" else "outside_arrival")
		end
		if t.halting >= HALT_TIMEOUT then
			log(string.format("braking timeout, speed %.1f m/s", speed))
			return finish("drive.lost", "braking_timeout")
		end
		return nil
	end

	local function refusePark(reason)
		parkStatus("blocked", reason)
		return "drive.unavailable"
	end

	local function step(dt, ctx, cfg, preview, accepted)
		local t = trip
		local route = if t then t.route else accepted
		local slot = if route then route.slot else 0
		local request = parkRequest
		parkRequest = nil
		local reject = if t then "drive.lost" else "drive.unavailable"
		if not finite(dt) or dt < 0 or not allowed(ctx,route) then
			log(string.format("refused: free=%s driver=%s mission=%s",
				tostring(ctx.drive_allowed), tostring(ctx.driver_confirmed), tostring(ctx.mission)))
			return finish(reject, if not finite(dt) or dt < 0 then "invalid_frame" else refusal(ctx,route))
		end
		if t and (ctx.veh ~= t.veh or ctx.ped ~= t.ped or not adapter.valid(t)) then
			return finish("drive.lost", if ctx.veh ~= t.veh then "vehicle_changed"
				elseif ctx.ped ~= t.ped then "driver_changed" else "invalid_vehicle")
		end
		if waitingGPS and (waitingGPS.veh ~= ctx.veh or waitingGPS.ped ~= ctx.ped) then
			return finish("drive.stopped", if waitingGPS.veh ~= ctx.veh then "vehicle_changed" else "driver_changed")
		end
		if request == "scan" and not t and ctx.motion.speed <= 7 then
			t = { ped = ctx.ped, veh = ctx.veh, parking = "scan" }
			trip = t
			request = nil
		end
		if t and t.parking == "scan" and not request and not t.seek then
			-- Scanning gives no driving orders. The player can crawl along the row.
			if ctx.motion.speed > 7 then return finish("drive.stopped", "scan_speed") end
			scan(t, ctx, dt)
			return nil
		end
		if ctx.gas or ctx.brake or (not ctx.menu and math.abs(ctx.steer) >= 0.22) then
			log("manual takeover")
			return finish(if t or waitingGPS then "drive.takeover" else reject, "manual_takeover")
		end
		if request == "forward" or request == "reverse" then
			if ctx.motion.speed > 0.5 then return refusePark("moving") end
			if t and t.parking ~= "scan" then
				if t.parking or t.halting or t.starting or t.retry then return refusePark("drive_busy") end
				-- An explicit park command at a standstill can take over
				-- from navigation, but only after confirmed task release.
				if finish("drive.stopped", "parking_handoff") ~= "drive.stopped" then return "drive.lost" end
				t = nil
			end
			if not t then
				t = { ped = ctx.ped, veh = ctx.veh, parking = "scan" }
				trip = t
			end
			t.seek, t.searchAge = request, 0
			if not (t.spaces and t.spaces[1]) then t.spaces = nil end
		end
		if t and t.seek then
			if ctx.motion.speed > 0.5 then return finish("drive.stopped", "moving") end
			t.searchAge += dt
			if not t.spaces then scan(t,ctx,dt) end
			if not t.spaces and t.sweep and not t.scanFailed and t.searchAge < 2.5 then return nil end
			request, t.seek = t.seek, nil
		end
		if request then
			if t and t.parking ~= "scan" then
				-- Recovery is always an explicit command. Never retry, move
				-- the car or reset the camera on a no-progress timer.
				if request ~= "exit" or not t.recovery or t.light or ctx.motion.speed > 0.5 then
					return refusePark(if request ~= "exit" then "drive_busy" elseif t.light then "traffic_light"
						elseif ctx.motion.speed > 0.5 then "moving" else "recovery_unavailable")
				end
				if finish("drive.stopped", "parking_handoff") ~= "drive.stopped" then return "drive.lost" end
				t = nil
			end
			if request == "scan" then return refusePark("scan_speed") end
			if not t and request ~= "exit" then return finish("park.none") end
			if not t then
				t = { ped = ctx.ped, veh = ctx.veh }
				trip = t
			end
			if request ~= "exit" and not (t.spaces and t.spaces[1]) then
				return finish("park.none", if t.scanFailed then "scan_failed" elseif not t.spaces then "scan_unavailable" else "no_space")
			end
			local result, why = adapter.parking.begin(t, ctx, request)
			if result then return finish(result, why) end
			return "drive.started"
		end
		if t and t.parking then
			local result, why = adapter.parking.step(t, ctx, dt)
			if result then
				if t.parking == "exit" and ctx.motion.speed > 0.25 then
					if not adapter.endReverse(t) then return finish("drive.lost", "exit_release_failed") end
					t.exitReason = why
					return nil
				end
				return finish(result, why)
			end
			return nil
		end
		if t and t.retry then
			if not adapter.active(t) then trip = nil end
			return nil
		end
		local speed = ctx.motion.speed
		if t and t.halting then return braking(t, dt, ctx) end
		local remaining = distanceLeft(preview)
		local destination, rendered, reason, count = adapter.endpoint(slot)
		-- The HUD and the route reader can refresh on different ticks. Bridge
		-- only a short display gap with a live, unchanged slot-zero endpoint.
		-- Removing the waypoint or switching destinations always releases now.
		local tolerance = if t then 6 else 2
		local sameGoal = t and near(destination, t.destination, tolerance)
		if slot == 0 and sameGoal and not t.starting and t.remaining > 30 and (not preview or not rendered) then
			t.refreshGap = (t.refreshGap or 0) + dt
			if t.refreshGap <= 0.5 and (not preview or near(preview.destination, destination, tolerance)) then
				preview = { source = "waypoint", confident = false, fresh = true, complete = true,
					destination = destination, age = t.refreshGap, progress = 0, fallbackRemaining = t.remaining }
				remaining, rendered = t.remaining, true
			else
				reason = "GPS refresh timeout or inconsistent endpoint"
			end
		elseif t then
			t.refreshGap = nil
		end
		local validRoute = rendered and usable(preview, remaining, slot) and near(destination, preview.destination, tolerance)
			and (not t or sameGoal)
		if accepted and (not validRoute or not near(destination,accepted.destination,tolerance)) then
			Route.requestRefresh()
			return finish(reject, "offer_route_changed")
		end
		if waitingGPS and not near(destination, waitingGPS.destination, tolerance) then
			log("start cancelled: waypoint changed during GPS refresh")
			return finish("drive.stopped", "waypoint_changed")
		end
		if not t and not validRoute and point(destination) and preview == Route.preview() then
			-- The live endpoint may be ready several frames before the GPS
			-- line. Wait for a matching read without issuing any task.
			if not waitingGPS then
				waitingGPS = {veh=ctx.veh, ped=ctx.ped, destination=destination, age=0}
				log("waiting for GPS preview, points="..tostring(count).." rendered="..tostring(rendered))
				Route.requestRefresh()
			end
			waitingGPS.age += dt
			if waitingGPS.age < GPS_START_TIMEOUT then return nil end
		end
		local timedOut = waitingGPS ~= nil and not validRoute
		waitingGPS = nil
		-- GPS can retire the line well before the last road node. Cancel the
		-- navigation task first. Only a verified final approach may brake.
		local cleared = t and t.remaining <= 30 and (not destination
			or (sameGoal and (not rendered or not preview)))
		-- A trip can reach a standstill before the GPS retires the last
		-- segment. Handoff only with a measured nearby space and no queue.
		local stoppedAtBay = t and validRoute and remaining <= 25 and speed <= 0.25
			and t.spaces and t.spaces[1] and t.clearPath and not t.light and not t.signal
			and not t.pass and not t.noProbe and t.sampleAge <= 0.24
		if t then t.bayStop = if stoppedAtBay then (t.bayStop or 0)+dt else 0 end
		local stopAt = math.min(20, STOP_RANGE + speed * speed / 8)
		if t and not t.starting and cfg.drive_arrival ~= false
			and (cleared or t.bayStop >= 0.6 or (validRoute and remaining <= stopAt)) then
			local pos = adapter.position(t.veh)
			if near(pos, t.destination, if cleared or t.bayStop >= 0.6 then 25 else math.max(5, stopAt + 1.5)) then
				local distance = math.sqrt((pos.x - t.destination.x)^2 + (pos.y - t.destination.y)^2)
				if not adapter.halt(t, distance) then
					if t.retry then
						driveStatus("failed", "release_failed")
						if parkState == "active" then parkStatus("idle", "release_failed") end
						Traffic.reportDrive(nil, nil, supported)
						return "drive.lost"
					end
					return finish("drive.lost", "halt_failed")
				end
				return braking(t, dt, ctx)
			elseif cleared or remaining <= STOP_RANGE then
				return finish("drive.lost", "outside_arrival")
			end
		end
		if not validRoute then
			local p = preview or {}
			log(reason or (if t and not sameGoal then "waypoint changed" else string.format(
				"GPS rejected: points=%s rendered=%s source=%s complete=%s fresh=%s age=%s remaining=%s endpointMatch=%s",
				tostring(count),tostring(rendered),tostring(p.source),tostring(p.complete),tostring(p.fresh),
				tostring(p.age),tostring(remaining),tostring(near(destination,p.destination,tolerance)))))
			return finish(reject, if timedOut then "gps_timeout" elseif not destination then "no_route"
				elseif t and not sameGoal then "waypoint_changed" else "invalid_route")
		end

		if cfg.drive_arrival == false and remaining <= math.max(25, speed * 3) then
			return finish("drive.approach")
		end
		if not t then
			if remaining <= STOP_RANGE then
				log("refused: already within stopping range")
				driveStatus("blocked", "at_destination")
				return reject
			end
			if preview.driveEstimate then log("long waypoint: verified endpoint, points="..tostring(count)) end
			if not preview.confident then
				log("starting on waypoint without turn prediction: " .. tostring(preview.mismatch))
			end
			t = {
				veh = ctx.veh, ped = ctx.ped, destination = destination, route = accepted,
				limit = 13, misses = 0, elapsed = 0,
				profile = Traffic.profile(cfg.drive_profile),
				best = remaining, matched = preview.confident, stalled = 0, stopped = 0,
			}
			if not adapter.valid(t) then
				driveStatus("blocked", "invalid_vehicle")
				return reject
			end
			sample_limit(t, adapter)
			t.plan = Route.drivePlan(preview, speed, t.profile)
			Traffic.corner(t,ctx,preview,0)
			t.speed, t.style = Traffic.target(t, preview, remaining, STOP_RANGE, speed)
			trip = t
			t.starting = 0
			if not adapter.start(t, t.speed,ctx,preview) then
				return finish(reject, if t.allowed then "task_refused" else "autopilot_busy")
			end
		end
		t.remaining = remaining

		-- The native can queue the task until the next game frame. Keep Stop
		-- available and check takeover every tick, but do not issue it again.
		if t.starting ~= nil then
			if not adapter.active(t) then
				t.starting += dt
				if t.starting < START_TIMEOUT then return nil end
				log("activation timed out: task=" .. tostring(t.task) .. " vehicle=" .. tostring(t.flag))
				return finish("drive.unavailable", "activation_timeout")
			end
			t.starting = nil
			if not adapter.confirm(t) then return finish(reject, "confirmation_failed") end
			log("task active, vehicle flag=" .. tostring(t.flag) .. " profile=" .. tostring(cfg.drive_profile))
			return "drive.started"
		end
		if not adapter.active(t) then
			log("autopilot flags lost: task=" .. tostring(t.task) .. " vehicle=" .. tostring(t.flag))
			return finish("drive.lost", "task_lost")
		end
		local profile = Traffic.profile(cfg.drive_profile)
		local changed = profile ~= t.profile
		t.profile = profile
		local crossingChanged, request, style = adapter.probe(t, ctx, cfg, preview, dt)
		if cfg.drive_arrival ~= false and remaining <= 35 then
			scan(t, ctx, dt)
		else
			t.spaces, t.sweep = nil, nil
			if parkState == "active" then parkStatus("idle", "scan_ended") end
		end
		-- Compare the vehicle transform, not the chase camera's orbit. This
		-- distinguishes a native recovery warp from a change in framing.
		if ctx.px and ctx.py and ctx.pz then
			if t.x then
				local jump = math.sqrt((ctx.px - t.x)^2 + (ctx.py - t.y)^2 + (ctx.pz - t.z)^2)
				if jump > math.max(8, speed * dt + 5) then
					log(string.format("vehicle jump %.1f m, red=%s blocked=%s", jump, tostring(t.light), tostring(t.blocked)))
				end
			end
			t.x, t.y, t.z = ctx.px, ctx.py, ctx.pz
		end

		-- GPS can rebuild from the car, resetting progress to zero. Measure
		-- improvement in remaining road distance, not movement of the route origin.
		if t.matched ~= preview.confident then
			-- Switching distance estimates is not progress. Keep the stall timer.
			t.matched, t.best = preview.confident, remaining
		end
		if remaining <= t.best - 2 then
			t.best, t.stalled = remaining, 0
		elseif speed > 1 and not t.light and not t.blocked then
			t.stalled += dt
			if t.stalled >= 10 then
				return finish("drive.lost", "no_progress")
			end
		end

		t.elapsed += dt
		-- Crossing and profile changes can trigger extra pace updates between
		-- traffic samples. Count only time actually spent at an open stop.
		local openStop = profile.unrestricted and not changed and speed < 0.5 and t.speed > 4
			and not t.lead and not t.observed and not t.obstacle and not t.blocked and not t.pass and remaining > 30
		t.idle = if openStop then (t.idle or 0) + dt else 0
		t.openTime = if openStop and (t.openScans or 0) >= 2 then (t.openTime or 0)+dt else 0
		if not openStop then t.reasserted = false end
		if speed>3 or changed then t.restarted = nil end
		local rolling = t.close and t.close.assist and not t.footBrake
		local beginRoll = rolling and not t.assisting and not t.assistUnavailable
		local departing = t.pass and t.pass.phase=="out" and not t.pass.abort and not t.footBrake and request and request>0
		local race = profile.unrestricted and adapter.missionSpeed(t)==profile.max
			and not t.footBrake and not t.obstacle and (speed>=0.5 or departing) and not t.close and preview.confident
			and not t.noProbe and not t.probeUnsafe and not (t.pass and t.pass.abort)
		adapter.assist(t, if rolling then "queue roll"
			elseif race then (if departing then "Race pass" else "Race")
			elseif not t.corner and t.openTime >= 0.6 and t.openTime < 2.1 then "clear crossing" else nil)
		local retry = t.idle >= 2 and not t.reasserted
		-- A ped-only write could not restart the logged stationary GPS
		-- task. Refresh it once after independent road and occupancy checks.
		local restart = t.blind and t.idle>=2 and t.openTime>=0.6 and not t.restarted
			and speed<0.25 and not t.corner and not t.footBrake and request and request>4
		if restart then
			t.restarted = true
			log("stationary: clear path confirmed, refreshing GPS task once")
		end
		local endCreep = t.creep and (speed >= 1.6 or not t.observed or not t.observed.queue
			or t.observed.vehicle ~= t.lead.vehicle or t.observed.gap <= profile.gap + 1)
		local notify = false
		-- Mad Max cannot wait a quarter second to brake, release the
		-- queue cap or accelerate once the nose lines up with the exit.
		if profile.unrestricted or t.elapsed >= SAMPLE or changed or endCreep or crossingChanged or retry then
			if endCreep then t.creep = false end
			if t.elapsed >= SAMPLE then
				local blocked, light = t.blocked, t.light
				adapter.traffic(t, ctx, SAMPLE)
				local jam = t.blocked and not t.light and speed < 0.5 and t.wait >= 20
				notify, t.recovery = jam and not t.recovery, jam
				if t.blocked and not blocked then log("traffic blocked, lead still in path") end
				if light ~= t.light and (light or t.light) then log("traffic light wait=" .. tostring(t.light)) end
				t.elapsed %= SAMPLE
				sample_limit(t, adapter)
			end
			if not request then request, style = Traffic.target(t, preview, remaining, STOP_RANGE, speed) end
			-- A queued red-light hold can outlive a style change. Reassert the
			-- existing task's pace without clearing it or repositioning the car.
			local reassert = retry and request > 4
			local signal = profile.unrestricted and t.signal and not t.signalApplied
			t.signalApplied = profile.unrestricted and t.signal
			if reassert then
				t.reasserted = true
				log(string.format("Mad Max stationary, crossing clear=%s, single retry %.1f m/s",
					tostring((t.openScans or 0) >= 2), request))
			end
			-- Keep crawl quantization below the service-brake deadband
			-- even after a full sweep of travel at 30 fps.
			local step = if t.close then 0.02 elseif profile.unrestricted and request < 3 then 0.1 else 0.5
			if changed or reassert or restart or signal or beginRoll or style ~= t.style or math.abs(request - t.speed) >= step
				or adapter.missionSpeed(t)~=t.racePace
				or (profile.unrestricted and (request == profile.max) ~= (t.speed == profile.max))
				or (request == 0) ~= (t.speed == 0) then
				if not adapter.pace(t, request, style, reassert or signal or beginRoll, restart) then
					return finish("drive.lost", "pace_failed")
				end
				t.speed, t.style = request, style
				if changed then log(string.format("profile %s, requested %.1f m/s", cfg.drive_profile, request)) end
			end
		end
		trackPace(t, ctx, preview, dt)
		-- One line per stationary episode, including stops where a bumper
		-- was reported as scenery or the native ignored a positive pace.
		if profile.unrestricted and speed < 0.25 and not t.pass then
			t.stopAge = (t.stopAge or 0) + dt
			if t.stopAge >= 1.75 and not t.stopLogged then
				local view = Traffic.view(t, speed)
				log(string.format("Mad Max stop: hit=%s gap=%.2fm centred=%s obstacle=%s pace=%.2f speed=%.2f brake=%s roll=%s plan=%.1fm",
					tostring(view.hazard), view.gap or -1, tostring(t.observed and t.observed.centred),
					tostring(t.obstacle and t.obstacle.kind), t.speed, speed, tostring(t.footBrake == true),
					if t.assistUnavailable then "unavailable" elseif t.assisting then "active"
					elseif t.close and t.close.assistTime then "ended" else "off", if t.plan then t.plan.straight else 0))
				local s = t.surface or {}
				log(string.format("stop policy: style=%s rulesOff=%s asphalt=%s ahead=%s left=%s right=%s pass=%s",
					t.style,tostring(t.rulesOff),tostring(s.under),tostring(s.ahead),tostring(s[1]),tostring(s[-1]),
					t.passReason or "no candidate"))
				t.stopLogged = true
			end
		else
			t.stopAge, t.stopLogged = 0, nil
		end
		if notify then return "park.wait" end
		return nil
	end

	local function reportTrip(t)
		if t.parking == "scan" then
			driveStatus("idle", "parking_scan")
		elseif t.parking or t.backedOut then
			driveStatus("active", "parking")
			parkStatus("active", if t.backedOut then "exit_braking" else t.parking)
		elseif t.starting then
			driveStatus("pending", "activation")
		else
			driveStatus("active", if t.halting then "arrival_braking" elseif not t.matched then "gps_fallback" else "navigating")
		end
		Traffic.reportDrive(if not (t.parking or t.halting or t.starting) then t else nil, profile, supported)
	end

	function drive.tick(dt, ctx, cfg, preview)
		if cfg then settings(cfg) end
		if not drive.needed() then
			return nil
		end
		if pending and drive.active() then
			return drive.stop()
		end
		local accepted = if type(pending) == "table" then pending else nil
		pending = false
		if not adapter then
			return "drive.unavailable"
		end
		local ok, message = pcall(step, dt, ctx, cfg, preview, accepted)
		if not ok then
			log("native error: " .. tostring(message))
			return finish(if trip and not trip.starting then "drive.lost" else "drive.unavailable", "native_error")
		end
		if waitingGPS then
			driveStatus("pending", "waiting_gps")
		elseif trip and not trip.retry and message ~= "drive.unavailable" then
			reportTrip(trip)
		end
		if message then log(message) end
		return message
	end

	return drive
end

local function supported()
	if not LIVE_TEST or not vise.native.available() then return false end
	for _, name in {
		"TASK::_TASK_VEHICLE_AUTOPILOT_TO_COORD", "TASK::_TASK_VEHICLE_IS_AUTOPILOT_ACTIVE",
		"VEHICLE::_ALLOW_AUTOPILOT_FOR_VEHICLE", "VEHICLE::_SET_AUTOPILOT_ACTIVE",
		"VEHICLE::_GET_AUTOPILOT_ACTIVE", "TASK::SET_DRIVE_TASK_CRUISE_SPEED",
		"TASK::_CLEAR_VEHICLE_TASKS_IMMEDIATELY", "TASK::SET_DRIVE_TASK_MAX_CRUISE_SPEED",
		"TASK::SET_DRIVE_TASK_DRIVING_STYLE", "VEHICLE::BRING_VEHICLE_TO_HALT",
		"VEHICLE::STOP_BRINGING_VEHICLE_TO_HALT", "VEHICLE::IS_VEHICLE_BEING_BROUGHT_TO_HALT",
		"VEHICLE::IS_VEHICLE_STOPPED_AT_TRAFFIC_LIGHTS", "VEHICLE::RESET_VEHICLE_STUCK_TIMER",
	} do
		if not vise.native.resolve(name) then
			log("missing " .. name)
			return false
		end
	end
	return true
end

local ok, available = pcall(supported)
local Drive = controller(if ok and available then vise_adapter(vise.native) else nil)
log(if Drive.available() then "enabled, GPS refresh and long routes ready" else "unavailable on this host")

function Drive._test(mock)
	assert(mock ~= vise.native and mock.call ~= vise.native.call and type(mock.task_id) == "function")
	return controller(vise_adapter(mock, mock.task_id))
end

return Drive
