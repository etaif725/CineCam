-- Temporary local drive probe. No storage, report, UI or camera writes.
-- Keep world coordinates in the ring only. Log deltas in cm, angles in
-- tenths of a degree, screen spans in ten-thousandths of the viewport.
local Trace = {}
Trace.__index = Trace
local CAP = 512
local function norm(x, y, z)
	return math.sqrt(x*x + y*y + z*z)
end
local function angle(x)
	return (x + 180) % 360 - 180
end
local function finite(x)
	return type(x) == "number" and x - x == 0
end
local function read(name, sig, ...)
	local ok, a, b, c = pcall(vise.native.call, name, sig, ...)
	if ok and finite(a) then return a, b, c end
	return nil
end
local function now()
	return vise.perf.now_ms()
end

function Trace.new()
	local self = setmetatable({ ring = {}, seq = 0, time = 0, id = 0, pending = {},
		next_at = {}, count = {}, cost = 0, peak = 0, measured = 0, next_status = 10,
		bx = buffer.create(8), by = buffer.create(8) }, Trace)
	for i = 1, CAP do self.ring[i] = { data = {}, want = {}, solved = {}, write = {} } end
	return self
end

function Trace:get(seq)
	local r = self.ring[seq % CAP + 1]
	if r.seq == seq then return r end
	return nil
end

function Trace:begin(ctx, dt)
	local start = now()
	self.seq += 1
	self.time += math.max(0, dt)
	local r = self.ring[self.seq % CAP + 1]
	table.clear(r.data)
	table.clear(r.want)
	table.clear(r.solved)
	table.clear(r.write)
	r.seq, r.t = self.seq, self.time
	local d = r.data
	d.veh, d.dt, d.rawx, d.rawy, d.rawz = ctx.veh, dt, ctx.px, ctx.py, ctx.pz
	d.frame = read("MISC::GET_FRAME_COUNT", "->i32")
	d.game = read("MISC::GET_FRAME_TIME", "->f32")
	d.vx, d.vy, d.vz = read("ENTITY::GET_ENTITY_VELOCITY", "h,i32->v3", ctx.veh, -1)
	if finite(d.vx) and finite(d.vy) and finite(d.vz) then d.speed = norm(d.vx, d.vy, d.vz) end
	d.phone = ctx.phone or ctx.phone_ui or ctx.phone_task or ctx.phone_active or false
	d.cost = now() - start
	ctx.trace = r
end

local function matched(r, cam, pitch, yaw, roll, fov)
	local w = r.write
	return w.x and norm(w.x-cam.x, w.y-cam.y, w.z-cam.z) < 0.04
		and math.abs(angle(w.yaw-yaw)) < 0.25 and math.abs(w.pitch-pitch) < 0.25
		and math.abs(angle(w.roll-roll)) < 0.25 and math.abs(w.fov-fov) < 0.25
end

local function point(self, raster, x, y, z)
	local u, v = raster.project(x, y, z)
	if not finite(u) or not finite(v) then return nil end
	local ok, visible = pcall(vise.native.call, "GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD",
		"v3,buf,buf->b", x, y, z, self.bx, self.by)
	if not ok or visible ~= true then return nil end
	local a, b = buffer.readf32(self.bx, 0), buffer.readf32(self.by, 0)
	if finite(a) and finite(b) then return a, b, u, v end
	return nil
end

-- Raster still holds the raw getter here, before override_pose. Project points
-- on the car sample that belongs to this write, never today's car by default.
function Trace:readback(r, raster)
	local cam = raster.camera()
	local pitch, yaw, roll, fov = raster.read_angles()
	if not cam.ok or not pitch then return end
	local d, hit = r.data, nil
	for age = 0, 3 do
		local candidate = self:get(r.seq - age)
		if not candidate or candidate.data.veh ~= d.veh or not candidate.data.own then break end
		if matched(candidate, cam, pitch, yaw, roll, fov) then
			if hit then return end -- coincident writes: age is ambiguous
			hit = candidate
		end
	end
	if not hit then d.unmatched = true return end
	d.age = r.seq - hit.seq
	local c = hit.data
	local x, y, z = c.x, c.y, c.z + 0.65
	local a,b,u,v = point(self, raster, x - c.fy, y + c.fx, z)
	local e,f,s,t = point(self, raster, x + c.fy, y - c.fx, z)
	if a and e then
		d.span = norm(e-a, f-b, 0)
		d.expected = norm(s-u, t-v, 0)
		d.error = math.max(norm(a-u,b-v,0), norm(e-s,f-t,0))
	end
end

-- Measure in the car's axes, so a fast corner is not itself a lens jump.
local function relative(p, d)
	if not p.x then return end
	local x, y = p.x-d.x, p.y-d.y
	p.back, p.side, p.up = -x*d.fx-y*d.fy, x*d.fy-y*d.fx, p.z-d.z
	p.heading = angle(p.yaw - d.heading)
end
local function changed(p, q)
	if not p.back or not q.back then return false end
	return norm(p.back-q.back, p.side-q.side, p.up-q.up) > 0.24
		or math.abs(angle(p.heading-q.heading)) > 3 or math.abs(p.pitch-q.pitch) > 2
		or math.abs(angle(p.roll-q.roll)) > 2 or math.abs(p.fov-q.fov) > 1.5
end

function Trace:classify(r, p)
	local d, b = r.data, p.data
	if d.veh ~= b.veh then return "vehicle" end
	if d.preset ~= b.preset then return "preset" end
	if d.rear ~= b.rear then return "rear" end
	if d.phone ~= b.phone then return "phone" end
	if d.glide ~= b.glide or d.glide then return "glide" end
	if d.gap then return "gap" end
	if d.moved and d.moved < 0.0001 then return "repeat" end
	if d.residual and d.residual > math.max(0.22, d.moved * 0.25) then return "sample" end
	if d.anchor and b.anchor and math.abs(d.anchor-b.anchor) > 0.20 then return "anchor" end
	if changed(r.want, p.want) then return "intent" end
	if changed(r.solved, p.solved) then return "collision" end
	if changed(r.write, p.write) then return "write" end
	if d.unmatched and not b.unmatched then return "unmatched" end
	if d.age and b.age and d.age ~= b.age then return "delay" end
	if d.span and b.span and (math.abs(d.span-b.span) > 0.012 or math.abs(d.error-b.error) > 0.006) then return "projection" end
	if d.dt > 0.04 or (d.game or 0) > 0.04 then return "slow" end
	return nil
end

local transitions = { vehicle=true, preset=true, rear=true, phone=true, glide=true }
local function enqueue(self, r, reason)
	local group = if transitions[reason] then "switch" elseif reason == "slow" or reason == "clean" then "control" else reason
	if self.time < (self.next_at[group] or 0) or #self.pending >= 6 then return end
	if (self.count[group] or 0) >= 8 then return end
	self.next_at[group] = self.time + (if group == "control" then 10 else 1.5)
	self.count[group] = (self.count[group] or 0) + 1
	self.id += 1
	table.insert(self.pending, { seq=r.seq, id=self.id, reason=reason, due=self.time+0.5, index=-4 })
end

local function unit(x, scale)
	return if finite(x) then tostring(math.round(x * scale)) else "-"
end
local function pose(p)
	if not p.back then return "-" end
	return string.format("%d/%d/%d:%d/%d/%d/%d", math.round(p.back*100), math.round(p.side*100),
		math.round(p.up*100), math.round(p.heading*10), math.round(p.pitch*10), math.round(p.roll*10), math.round(p.fov*10))
end

-- One short line per tick. Print a two-second baseline and the immediate
-- neighbours, including the next three samples in which the jump may reverse.
function Trace:drain()
	local e = self.pending[1]
	if not e or self.time < e.due then return end
	local root = self:get(e.seq)
	if not root then table.remove(self.pending, 1) return end
	local r = self:get(e.seq + e.index)
	local prefix = "cinejump #" .. e.id .. " "
	if e.index == -4 then
		local base = self:get(e.seq-1)
		local first, back = base, nil
		-- Binary search the ring to avoid a full scan in the camera tick.
		local lo, hi = math.max(1,self.seq-CAP+1), e.seq-1
		while lo <= hi do
			local mid = math.floor((lo+hi)/2)
			local old = self:get(mid)
			if old and root.t-old.t <= 2 then
				first, hi = old, mid-1
			else lo = mid+1 end
		end
		if base and changed(root.write, base.write) then
			for i = 1, 3 do
				local n = self:get(e.seq+i)
				if n and n.data.veh == base.data.veh and n.data.own and not changed(n.write,base.write) then back = i break end
			end
		end
		local d = root.data
		vise.log(prefix .. string.format("%s frame=%s kmh=%s preset=%s return=%s pre=%s post=%s baseline=%s costUs=%s/%s",
			e.reason, tostring(d.frame), unit(d.speed,3.6), tostring(d.preset), tostring(back),
			unit(first and root.t-first.t,1000), unit(self.time-root.t,1000), if first and first.data.veh == d.veh then pose(first.write) else "-",
			unit(self.cost/math.max(self.measured,1),1000), unit(self.peak,1000)))
	elseif r and r.data.own then
		local d = r.data
		if not e.extra then
			vise.log(prefix .. string.format("%+d dt=%s/%s v=%s move/err/anchor=%s/%s/%s gap=%s refresh=%s late=%s want=%s solve=%s write=%s",
				e.index,unit(d.dt,1000),unit(d.game,1000),unit(d.speed,3.6),unit(d.moved,100),unit(d.residual,100),
				unit(d.anchor,100),tostring(d.gap),tostring(d.refreshed),unit(d.late,100),pose(r.want),pose(r.solved),pose(r.write)))
			e.extra = true
			return
		end
		vise.log(prefix .. string.format("%+d age=%s screen=%s/%s err=%s soft/hard/boom=%s/%s/%s rayMs=%s body/final=%s/%s vz/lift=%s/%s kick/fov=%s/%s flags=%s%s%s",
			e.index,if d.unmatched then "?" else unit(d.age,1),unit(d.span,10000),unit(d.expected,10000),unit(d.error,10000),
			unit(d.soft,1000),unit(d.hard,1000),unit(d.boom,1000),unit(d.ray,1000),unit(d.body,100),unit(d.final,100),
			unit(d.vzFollow,100),unit(d.lift,100),unit(d.kick,100),unit(d.zoom,10),
			if d.phone then "P" else "-", if d.rear then "R" else "-", if d.glide then "G" else "-"))
		e.extra = nil
	end
	e.index += 1
	if e.index > 4 then table.remove(self.pending,1) end
end

function Trace:finish(ctx, raster)
	local start = now()
	local r = ctx.trace
	ctx.trace = nil
	local d = r.data
	d.x,d.y,d.z,d.refreshed = ctx.px,ctx.py,ctx.pz,ctx.refreshed
	d.late = ctx.late
	local len = math.max(0.0001,norm(ctx.fx,ctx.fy,0))
	d.fx,d.fy = ctx.fx/len,ctx.fy/len
	d.heading = math.deg(math.atan2(-ctx.fx,ctx.fy))
	local p = self:get(r.seq-1)
	if d.own and r.write.x then
		relative(r.want,d)
		relative(r.solved,d)
		relative(r.write,d)
		self:readback(r,raster)
		if p and p.data.own and (d.speed or 0) >= 15 then
			local b = p.data
			if b.veh == d.veh then
				local dx,dy,dz = d.rawx-b.rawx,d.rawy-b.rawy,d.rawz-b.rawz
				d.moved = norm(dx,dy,dz)
				d.gap = if d.frame and b.frame then d.frame-b.frame ~= 1 else nil
				if d.game and d.game > 0 then
					d.residual = norm(dx-d.vx*d.game,dy-d.vy*d.game,dz-d.vz*d.game)
				end
			end
			local reason = self:classify(r,p)
			if reason then enqueue(self,r,reason)
			elseif self.time >= self.next_status then
				enqueue(self,r,"clean")
				self.next_status = self.time + 20
			end
		end
	end
	self:drain()
	d.cost += now() - start
	self.measured += 1
	self.cost += d.cost
	self.peak = math.max(self.peak,d.cost)
end

return Trace
