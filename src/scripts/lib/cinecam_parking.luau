--!nonstrict
-- No painted-bay list. Look for parked rows and for a continuous curb
-- beside the approach lane. Test the selected footprint again at handoff.
local Parking = {}
local PARK, TEMP, REVERSE = 212, 219, 22
local ARRIVAL_RADIUS = 25
local MANUAL_RADIUS = 12
local WHITE = { 1, 1, 1, 0.62 }
local SELECTED = { 1, 1, 1, 0.85 }

local function distance(p, x, y)
	return math.sqrt((p.x-x)^2 + (p.y-y)^2)
end

-- Keep the last completed sweep visible while the next one is in flight.
function Parking.scanStatus(t)
	if t.scanFailed then return "failed", "scan_failed" end
	if t.spaces and t.spaces[1] then return "active", "space_found" end
	if t.curbFailed then return "active", "row_scan_only" end
	if t.spaces then return "active", "no_space" end
	if not t.sweep then return "blocked", "scan_unavailable" end
	return "active", if t.destination then "arrival_scan" else "scanning"
end

function Parking.draw(t, raster, hud, width, height)
	if not t or not t.spaces then return end
	for i, bay in t.spaces do
		local u, v = raster.project(bay.x, bay.y, bay.z + 1.35)
		if u and v and u > 0.025 and u < 0.975 and v > 0.04 and v < 0.96 then
			local x, y = u*width, v*height
			local size = math.clamp(height * 0.012, 8, 24)
			local color = if i == 1 then SELECTED else WHITE
			local weight = math.max(2, size*0.23)
			hud.line(x-size, y-size*0.64, x, y, color, weight)
			hud.line(x, y, x+size, y-size*0.64, color, weight)
		end
	end
end

function Parking.new(native)
	local api, call = {}, native.call
	local hit, pos, normal, ent = buffer.create(16), buffer.create(16), buffer.create(16), buffer.create(16)
	local function dimensions(veh)
		-- The entity envelope on a live sports car varied from 3.12 to
		-- 3.61 m wide. Prefer the vehicle dimensions for an inflated box.
		local envelope
		for _, name in {"ENTITY::_GET_ENTITY_LOCAL_BOUNDING_BOX", "VEHICLE::_GET_VEHICLE_DIMENSIONS"} do
			buffer.fill(pos, 0, 0)
			buffer.fill(normal, 0, 0)
			if not pcall(call, name, "h,buf,buf->", veh, pos, normal) then continue end
			local width = math.abs(buffer.readf32(normal, 0) - buffer.readf32(pos, 0))
			local a,b = buffer.readf32(pos, 4),buffer.readf32(normal, 4)
			local length, rear = math.abs(b-a), -math.min(a,b)
			if width > 0.8 and width < 4.5 and length > 2 and length < 9 and rear > 0 and rear < length then
				local box = {width=width, length=length, rear=rear}
				if width <= 2.7 then return box end
				envelope = envelope or box
			end
		end
		return envelope
	end

	local function floorAt(x, y, z)
		if call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD", "v3,buf,buf->b", x, y, z+1, pos, normal) ~= true then return nil end
		local ground = buffer.readf32(pos, 0)
		if math.abs(ground-z) < 1.7 and buffer.readf32(normal, 8) > 0.96 then return ground end
		return nil
	end

	local function empty(x, y, z, radius)
		for kind = 1, 3 do
			if call("ENTITY::_IS_ANY_ENTITY_NEAR_POINT", "i32,v3,f32->b", kind, x, y, z, radius) ~= false then
				return false
			end
		end
		return true
	end

	local function fits(t, bay)
		local reach = math.max(0, (t.body.length-t.body.width)/2)
		for i = -1, 1 do
			local x, y = bay.x + i*reach*bay.fx, bay.y + i*reach*bay.fy
			local ground = floorAt(x, y, bay.z)
			if not ground or math.abs(ground-bay.z) > 0.35
				or not empty(x, y, ground+0.65, t.body.width/2+0.2) then return false end
		end
		return true
	end

	local function inside(t, ctx, bay)
		local c = t.destination
		if c then return distance(bay,c.x,c.y) <= ARRIVAL_RADIUS and math.abs(bay.z-c.z) < 1.7 end
		return distance(bay,ctx.px,ctx.py) <= MANUAL_RADIUS and math.abs(bay.z-ctx.pz) < 1.7
	end

	-- Walk outwards from the approach lane, never from the pin (which
	-- may be inside the shop). Allow a flat parking strip beyond the
	-- road mask only if we can locate a raised curb on its far edge.
	local function curb(t, s, side, along)
		local x, y = s.ox+along*s.ax, s.oy+along*s.ay
		local rx, ry = side*s.ay, -side*s.ax
		local function road(d)
			return call("PATH::IS_POINT_ON_ROAD","v3,h->b",x+d*rx,y+d*ry,s.oz,t.veh)
		end
		if road(0) ~= true then return end
		local edge
		for d = 1, 10 do
			local on = road(d)
			if on == nil then return end
			if not on then
				local lo, hi = d-1, d
				for _ = 1, 3 do
					local mid = (lo+hi)/2
					local known = road(mid)
					if known == nil then return end
					if known then lo = mid else hi = mid end
				end
				edge = lo
				break
			end
		end
		if not edge then return end
		local function height(d) return floorAt(x+rx*d,y+ry*d,s.oz) end
		local base = height(edge-0.35)
		if not base then return end
		local outside = height(edge+0.4)
		if not outside or math.abs(outside-base) > 0.32 then return end
		local strip = false
		if math.abs(outside-base) < 0.07 then
			local previous = outside
			for i = 1, 8 do
				local d = edge+0.4+i*0.4
				local z = height(d)
				if not z or math.abs(z-previous) > 0.3 then return end
				if z-previous >= 0.075 then
					edge, strip = d-0.4, true
					break
				end
				previous = z
			end
		end
		local offset = edge-t.body.width/2-0.28
		if offset < t.body.width+0.55 or offset > 9 then return end
		local bay = {x=x+rx*offset, y=y+ry*offset, fx=s.ax, fy=s.ay, parallel=true, curb=true}
		bay.z = height(offset)
		if not bay.z or math.abs(bay.z-base) > 0.12 then return end
		-- Check the boundary at both ends too. A street corner, driveway,
		-- narrow shoulder or drop-off cannot supply a full-length space.
		for sign = -1,1,2 do
			local length = sign*(t.body.length/2+0.55)
			x,y = s.ox+(along+length)*s.ax, s.oy+(along+length)*s.ay
			local inner, outer = height(edge-0.45), height(edge+0.55)
			if not inner or not outer or math.abs(inner-bay.z)>0.35 or math.abs(outer-inner)>0.32
				or road(edge+0.55) ~= false or road(0) ~= true then return end
			if strip then
				if outer-inner < 0.07 then return end
			elseif road(edge-0.45) ~= true then return end
		end
		if fits(t,bay) then return bay end
	end

	-- At most one cross section per tick. Interleave right and left,
	-- starting beside the car, then search ahead and behind it.
	local function sampleCurb(t, s, ctx)
		if not s.curbs then
			local len = math.sqrt(ctx.fx^2+ctx.fy^2)
			if len < 0.9 then return end
			s.ax,s.ay,s.ox,s.oy,s.oz = ctx.fx/len,ctx.fy/len,ctx.px,ctx.py,ctx.pz
			if s.arrival then
				local ahead = (s.x-ctx.px)*s.ax + (s.y-ctx.py)*s.ay
				s.ox,s.oy = ctx.px+ahead*s.ax,ctx.py+ahead*s.ay
			end
			s.curbs,s.cross = {},0
		end
		if s.cross >= (if s.arrival then 26 else 14) then return end
		local side = if s.cross%2 == 0 then 1 else -1
		local n = math.floor(s.cross/2)
		s.cross += 1
		local along = math.ceil(n/2)*3.5*(if n%2 == 1 then 1 else -1)
		local bay = curb(t,s,side,along)
		if bay and inside(t,ctx,bay) then
			for _, other in s.curbs do
				if distance(bay,other.x,other.y) < t.body.length+1 then return end
			end
			table.insert(s.curbs,bay)
		end
	end

	local function gap(t, ctx, a, b)
		local d = distance(a, b.x, b.y)
		if d < 3 or d > 21 or math.abs(a.z-b.z) > 0.6 or math.abs(a.fx*b.fx + a.fy*b.fy) < 0.92 then return end
		local dx, dy = (b.x-a.x)/d, (b.y-a.y)/d
		local alignment = math.abs(a.fx*dx+a.fy*dy)
		local parallel = alignment > 0.96
		if not parallel and alignment > 0.25 then return end
		local span = if parallel then (a.length+b.length)/2 else (a.width+b.width)/2
		local minimum = if parallel then t.body.length+1.4 else t.body.width+0.65
		local room = d-span
		if room < minimum then return end
		local count = math.clamp(math.floor((room+0.25)/minimum), 1, 4)
		local fx, fy = a.fx, a.fy
		if not parallel and fx*(ctx.px-a.x)+fy*(ctx.py-a.y) < 0 then fx, fy = -fx, -fy end
		for i = 1, count do
			local s = d*i/(count+1)
			local x, y = a.x+s*dx, a.y+s*dy
			local z = floorAt(x, y, ctx.pz)
			if not z then continue end
			local bay = { x = x, y = y, z = z, fx = fx, fy = fy, parallel = parallel }
			if inside(t,ctx,bay) and fits(t, bay) then
				table.insert(t.spaces, bay)
			end
		end
	end

	local function neighbour(t, s, h, side)
		if h == t.veh or not native.handle_valid(h) or s.seen[h] then return end
		s.seen[h] = true
		local ok, kind = pcall(call,"ENTITY::GET_ENTITY_TYPE","h->u32",h)
		if not ok or kind ~= 2 then
			if kind == 1 or kind == 3 then return end
			local read, vehicle = pcall(call,"ENTITY::IS_ENTITY_A_VEHICLE","h->b",h)
			if not read or vehicle ~= true then return end
		end
		if call("VEHICLE::_GET_IS_VEHICLE_PARKED", "h->b", h) ~= true then return end
		local p = dimensions(h)
		if not p then return end
		p.x, p.y, p.z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
		p.fx, p.fy = call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", h)
		p.along = (p.x-s.x)*s.fx + (p.y-s.y)*s.fy
		if math.abs(p.z-s.z) < 1.5 then table.insert(s.rows[if s.arrival then 1 else side], p) end
	end

	-- Side streets need not run parallel to the approach. Find neighbours
	-- along each parked car's own heading and across its doors.
	local function arrivalRows(t, ctx, cars)
		for i, a in cars do
			local nearest = {}
			for j, b in cars do
				if i == j or math.abs(a.fx*b.fx+a.fy*b.fy) < 0.92 then continue end
				local d = distance(a,b.x,b.y)
				if d < 1 or d > 21 then continue end
				local along = ((b.x-a.x)*a.fx+(b.y-a.y)*a.fy)/d
				local dir
				if math.abs(along) > 0.96 then
					dir = math.sign(along)
				elseif math.abs(along) < 0.25 then
					dir = 2*math.sign((b.x-a.x)*a.fy-(b.y-a.y)*a.fx)
				else
					continue
				end
				if not nearest[dir] or d < nearest[dir].d then nearest[dir] = { d=d, j=j } end
			end
			for _, pair in nearest do
				if i < pair.j then gap(t,ctx,a,cars[pair.j]) end
			end
		end
	end

	-- Manual sweeps follow the car. Arrival sweeps stay centred on the
	-- waypoint even when the HUD line disappears or the car turns.
	local function scan(t, ctx, dt)
		t.body = t.body or dimensions(t.veh)
		if not t.body then
			vise.log("cinecam: parking scan unavailable: invalid vehicle dimensions")
			t.scanFailed = true
			return
		end
		local s = t.sweep
		if not s and t.destination then
			local c = t.destination
			s = { arrival=true, x=c.x, y=c.y, z=c.z, fx=0, fy=1, rows={{}}, seen={}, rays={}, offset=-27, age=0 }
			t.sweep = s
		elseif not s or (not s.arrival and (distance(s, ctx.px, ctx.py) > 3 or s.fx*ctx.fx+s.fy*ctx.fy < 0.94)) then
			s = { x = ctx.px, y = ctx.py, z = ctx.pz, fx = ctx.fx, fy = ctx.fy,
				rows = { {}, {} }, seen = {}, rays = {}, offset = -12, age = 0 }
			t.sweep = s
		end
		if not t.curbFailed then
			local ok, err = pcall(sampleCurb,t,s,ctx)
			if not ok then
				t.curbFailed = true
				vise.log("cinecam: curb scan unavailable: " .. tostring(err))
			end
		end
		s.age += dt
		for side, ray in s.rays do
			buffer.fill(ent, 0, 0)
			local status = call("SHAPETEST::GET_SHAPE_TEST_RESULT", "i32,buf,buf,buf,buf,b->u32",
				ray, hit, pos, normal, ent, false)
			if status == 1 and s.age < 0.6 then continue end
			s.rays[side] = nil
			if status == 2 and buffer.readi32(hit, 0) ~= 0 then
				neighbour(t, s, buffer.readstring(ent, 0, 16), side)
			end
		end
		if next(s.rays) then
			-- A delayed neighbour ray must not suppress a completed curb
			-- search. Publish a copy while the full row sweep catches up.
			if s.curbs and not s.published and s.cross >= (if s.arrival then 26 else 14)
				and #s.curbs > 0 and not (t.spaces and t.spaces[1]) then
				s.published = true
				t.spaces = table.clone(s.curbs)
				table.sort(t.spaces, function(a,b) return distance(a,s.x,s.y) < distance(b,s.x,s.y) end)
				vise.log("cinecam: parking scan: curb ready, neighbour rays pending")
			end
			return
		end
		s.age = 0
		if s.offset > (if s.arrival then 27 else 12) then
			t.spaces, t.sweep = {}, nil
			if s.arrival then
				arrivalRows(t,ctx,s.rows[1])
			else
				for _, row in s.rows do
					table.sort(row, function(a,b) return a.along < b.along end)
					for i = 2, #row do gap(t, ctx, row[i-1], row[i]) end
				end
			end
			for _, bay in s.curbs or {} do
				local duplicate = false
				for _, other in t.spaces do
					if distance(bay,other.x,other.y) < t.body.width+0.5 then duplicate = true break end
				end
				if not duplicate and inside(t,ctx,bay) then table.insert(t.spaces,bay) end
			end
			local x,y = s.x,s.y
			if not s.arrival then x,y = ctx.px,ctx.py end
			table.sort(t.spaces, function(a,b) return distance(a,x,y) < distance(b,x,y) end)
			if t.lastCount ~= #t.spaces then
				t.lastCount = #t.spaces
				vise.log(string.format("cinecam: parking scan: %d spaces, %d curb candidates, arrival=%s",
					#t.spaces, if s.curbs then #s.curbs else 0, tostring(s.arrival == true)))
			end
			return
		end
		if s.arrival then
			-- Cross the disk on both axes. Allow neighbours beyond the
			-- search radius, but never accept a bay outside it.
			for i = 1, 4 do
				local reach = if i%2 == 1 then -30 else 30
				local x = if i <= 2 then s.x else s.x+s.offset
				local y = if i <= 2 then s.y+s.offset else s.y
				local z = s.z+0.65
				s.rays[i] = call("SHAPETEST::START_SHAPE_TEST_LOS_PROBE", "v3,v3,i32,h,i32->i32",
					x,y,z, if i <= 2 then x+reach else x, if i <= 2 then y else y+reach, z, -1,t.veh,7)
			end
			s.offset += 1.5
			return
		end
		local x, y, z = s.x+s.offset*s.fx, s.y+s.offset*s.fy, s.z+0.3
		for side = 1, 2 do
			local across = if side == 1 then -11 else 11
			s.rays[side] = call("SHAPETEST::START_SHAPE_TEST_LOS_PROBE", "v3,v3,i32,h,i32->i32",
				x,y,z, x+across*s.fy,y-across*s.fx,z, -1,t.veh,7)
		end
		s.offset += 1.5
	end

	function api.scan(t, ctx, dt)
		if t.scanFailed or not ctx.fx or not ctx.px or (not t.destination and ctx.motion.speed > 7) then
			t.spaces, t.sweep = nil, nil
			return
		end
		local ok, err = pcall(scan, t, ctx, dt)
		if not ok then
			t.scanFailed, t.spaces = true, nil
			vise.log("cinecam: parking scan unavailable: " .. tostring(err))
		end
	end

	local function status(t, id)
		return call("TASK::GET_SCRIPT_TASK_STATUS", "h,i32,b->i32", t.ped, id, false)
	end

	function api.cancel(t)
		if not t.script then return true end
		if not native.handle_valid(t.ped) then return false end
		local state = status(t, t.script)
		if state == 0 or state == 1 then
			call("TASK::_CLEAR_SCRIPT_TASK", "h,i32,b->", t.ped, t.script, true)
		end
		t.script = nil
		return true
	end

	local function rearClear(t, ctx)
		local rear = t.body.rear
		for i = 1, 3 do
			local back = rear + i*1.6
			local x, y = ctx.px-ctx.fx*back, ctx.py-ctx.fy*back
			if not floorAt(x,y,ctx.pz) or not empty(x,y,ctx.pz,1.4) then return false end
		end
		return true
	end

	function api.begin(t, ctx, mode)
		if ctx.motion.speed > 0.5 or not ctx.px or not ctx.fx
			or call("TASK::_TASK_VEHICLE_IS_AUTOPILOT_ACTIVE", "h->b", t.veh) ~= false
			or call("VEHICLE::_GET_AUTOPILOT_ACTIVE", "h->b", t.veh) ~= false
			or call("VEHICLE::IS_VEHICLE_BEING_BROUGHT_TO_HALT", "h->b", t.veh) ~= false then
			vise.log("cinecam: parking refused: moving, autopilot or halt active")
			return "drive.unavailable", if ctx.motion.speed > 0.5 then "moving"
				elseif not ctx.px or not ctx.fx then "pose_unavailable" else "vehicle_busy"
		end
		local parkState, tempState = status(t,PARK), status(t,TEMP)
		if parkState ~= 7 or tempState ~= 7 then
			vise.log("cinecam: parking refused: park="..tostring(parkState).." temp="..tostring(tempState))
			return "drive.unavailable", "task_busy"
		end
		t.body = t.body or dimensions(t.veh)
		if not t.body then return "drive.unavailable", "invalid_dimensions" end
		t.parking, t.duration, t.stopped = mode, 0, 0
		if mode == "exit" then
			if not rearClear(t, ctx) then return "park.blocked", "rear_blocked" end
			t.origin = { x = ctx.px, y = ctx.py }
			t.script = TEMP
			call("TASK::TASK_VEHICLE_TEMP_ACTION", "h,h,i32,i32->", t.ped, t.veh, REVERSE, 3000)
		else
			local bay
			for _, candidate in t.spaces or {} do
				if inside(t,ctx,candidate) and fits(t,candidate) then bay = candidate break end
			end
			if not bay then return "park.none", "space_unavailable" end
			local sign = if mode == "forward" and not bay.parallel then -1 else 1
			t.parkFx, t.parkFy = sign*bay.fx, sign*bay.fy
			local heading = math.deg(math.atan2(-t.parkFx, t.parkFy))
			t.origin, t.accepted = {x=ctx.px,y=ctx.py}, false
			t.target, t.spaces, t.script = bay, {bay}, PARK
			vise.log(string.format("cinecam: parking target: %s distance=%.2fm heading=%.1f",
				if bay.curb then "curb" elseif bay.parallel then "parallel" else "row",
				distance(bay,ctx.px,ctx.py),heading%360))
			call("TASK::TASK_VEHICLE_PARK", "h,h,v3,f32,i32,f32,b->", t.ped,t.veh,
				bay.x,bay.y,bay.z, heading%360, if mode == "forward" then 1 else 2, 1.0,true)
		end
		vise.log("cinecam: parking request " .. mode)
		return nil
	end

	function api.step(t, ctx, dt)
		t.duration += dt
		local state = status(t,t.script)
		local active = state == 0 or state == 1
		if t.parking == "exit" then
			local moved = distance(t.origin,ctx.px,ctx.py)
			if moved >= 4 or t.duration >= 3 or (not active and t.duration > 0.3) then
				if moved >= 0.5 then return "drive.stopped", "exit_complete" end
				return "park.blocked", "exit_stalled"
			end
			if not rearClear(t,ctx) then return "park.blocked", "rear_blocked" end
			return nil
		end
		if active or distance(t.origin,ctx.px,ctx.py) > 0.25 then t.accepted = true end
		local near = distance(t.target,ctx.px,ctx.py) < 1.25 and math.abs(ctx.pz-t.target.z) < 1.7
		local aligned = ctx.fx*t.parkFx+ctx.fy*t.parkFy > 0.94
		t.stopped = if near and aligned and ctx.motion.speed < 0.25 then t.stopped + math.min(dt,0.1) else 0
		if t.stopped >= 0.6 then return "park.done" end
		if t.duration >= 25 or (not active and t.duration > 1.25 and not (near and aligned)) then
			vise.log(string.format("cinecam: parking %s stalled: status=%s moved=%.2fm remaining=%.2fm",
				t.parking,tostring(state),distance(t.origin,ctx.px,ctx.py),distance(t.target,ctx.px,ctx.py)))
			-- Only automatic arrival can try the other direction. Never
			-- replace a live task or retry once the car has started moving.
			if t.destination and t.parking == "reverse" and not t.accepted and state == 7
				and ctx.motion.speed < 0.25 then
				t.script = nil
				return api.begin(t,ctx,"forward")
			end
			return "park.blocked", if t.duration >= 25 then "parking_timeout" else "parking_stalled"
		end
		return nil
	end
	return api
end

return Parking
