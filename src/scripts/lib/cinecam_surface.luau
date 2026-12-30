--!nonstrict
-- Road nodes include dirt tracks. Read the actual collision surface below
-- the car and along the proposed line instead of treating a node as asphalt.
local Surface = {}
local material = {
	-- Pavement sampled on the live 1.0.2.1 approach and at the stopped queue.
	[0x5801750C]=true, [0x03A8480D]=true,
	[0x10DD5498]=true, [0xB26EEFB0]=true, [0x70726A55]=true, -- tarmac, painted, pothole
	[0x8F9CD58F]=false, [0x38BBD00C]=false, [0x46CA81E8]=false, -- dirt track, gravel, concrete
}
for _,name in {"tarmac","tarmac_painted","tarmac_pothole","asphalt","asphalt_painted","asphalt_pothole"} do
	material[vise.joaat(name)] = true
end
for _,name in {"dirt","dirt_track","gravel","gravel_small","gravel_large","sand","mud","grass",
	"concrete","concrete_pavement","paving_slab","cobblestone","rock","snow","ice"} do
	material[vise.joaat(name)] = false
end

-- Reported on the straight with 2116 m remaining. Only trust it on a
-- matching road segment, never as a universal asphalt classification.
local STRAIGHT_ROAD = 0xA50FE0B2

local function cast(s,call,veh,key,x,y,z)
	if s.serial and next(s.rays) then
		table.insert(s.queue,{key,x,y,z})
		return
	end
	if s.sync then
		local ok,ray = pcall(call,"SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE",
			"v3,v3,i32,h,i32->i32",x,y,z+1.5,x,y,z-5,1,veh,7)
		if ok and type(ray)=="number" and ray~=0 then
			s.rays[key] = ray
			return
		end
		s.sync,s.syncUnavailable = false,true
	end
	s.rays[key] = call("SHAPETEST::START_SHAPE_TEST_LOS_PROBE","v3,v3,i32,h,i32->i32",
		x,y,z+1.5,x,y,z-5,1,veh,7)
end

local function onRoad(call,x,y,z)
	local ok,road = pcall(call,"PATH::IS_POINT_ON_ROAD","v3->b",x,y,z)
	return ok and road==true
end

-- Infer only the current stretch. Unseen materials also need a lane's
-- width of matching road on consecutive scans as the car moves forward.
local function classify(t,s,call)
	local r,ids = s.results,s.ids
	local id = ids.under
	local mapped = id and material[id]==nil and id==ids.ahead and t.plan
		and t.plan.straight>=s.distance and s.fx*t.plan.fx+s.fy*t.plan.fy>0.985
		and onRoad(call,s.x,s.y,s.z) and onRoad(call,s.ax,s.ay,s.az)
	if mapped then
		for side=-1,1,2 do
			if ids[side]==id and not onRoad(call,s.ax-side*s.fy*3.6,s.ay+side*s.fx*3.6,s.az) then
				ids[side] = nil
			end
		end
		mapped = id==STRAIGHT_ROAD or ids[1]==id or ids[-1]==id
	end
	if not mapped or s.previous~=id or s.fresh>0.25 then
		s.matches,s.startX,s.startY = 0,s.x,s.y
	end
	if mapped then s.matches+=1 end
	s.previous = id
	local inferred = mapped and (id==STRAIGHT_ROAD or (s.matches>=3
		and (s.x-s.startX)*s.fx+(s.y-s.startY)*s.fy>=2))
	for key,hash in ids do
		r[key] = material[hash]==true or (inferred==true and hash==id and key~="exit")
	end
	-- On a continuous mapped straight, hold off on braking during the
	-- two confirmation scans. Nil blocks both boosts and new passes.
	if mapped and not inferred and s.matches<3 and not s.recover then
		r.under,r.ahead = nil,nil
	end
	r.inferred = inferred==true
	if id and (id~=s.last or r.under~=s.allowed) then
		s.last,s.allowed = id,r.under
		vise.log(string.format("cinecam: Auto Drive surface 0x%08X ahead=0x%08X asphalt=%s inferred=%s",
			id,ids.ahead or 0,tostring(material[id]),tostring(r.inferred)))
	end
end

local function sample(t,s,ctx,call,turn,dt)
	s.age += dt
	if not s.rays then
		local corner = turn and turn.cx and turn.cy and turn.ex and turn.ey and turn.z and turn.ahead<=95
		if s.age < 0.10 and not (corner and (not t.surface or t.surface.cx~=turn.cx or t.surface.cy~=turn.cy)) then return end
		s.rays, s.results, s.ids, s.age = {}, {}, {}, 0
		if s.serial then s.queue = {} end
		local d = math.clamp(ctx.motion.speed*0.7,7,32)
		local x,y,z = ctx.px+d*ctx.fx,ctx.py+d*ctx.fy,ctx.pz+d*(ctx.fz or 0)
		s.x,s.y,s.z,s.fx,s.fy = ctx.px,ctx.py,ctx.pz,ctx.fx,ctx.fy
		s.ax,s.ay,s.az,s.distance = x,y,z,d
		cast(s,call,t.veh,"under",ctx.px,ctx.py,ctx.pz)
		cast(s,call,t.veh,"ahead",x,y,z)
		if corner then
			s.results.cx,s.results.cy = turn.cx,turn.cy
			cast(s,call,t.veh,"exit",turn.exitX or turn.cx+turn.ex*8,turn.exitY or turn.cy+turn.ey*8,turn.z)
		end
		for side=-1,1,2 do
			cast(s,call,t.veh,side,x-side*ctx.fy*3.6,y+side*ctx.fx*3.6,z)
		end
		if not s.sync then return end
	elseif s.sync and not next(s.rays) and #s.queue>0 then
		cast(s,call,t.veh,table.unpack(table.remove(s.queue,1)))
		if not s.sync then return end
	end
	for key,ray in s.rays do
		buffer.fill(s.material,0,0)
		-- VISE 1.0.2.1: five distinct output pointers. Material and the
		-- 16-byte entity output must never share a by-value handle slot.
		local status = call("SHAPETEST::GET_SHAPE_TEST_RESULT_INCLUDING_MATERIAL",
			"i32,buf,buf,buf,buf,buf->u32",ray,s.hit,s.point,s.normal,s.material,s.entity)
		if status==1 and s.age<0.18 then continue end
		s.rays[key] = nil
		if status==2 and buffer.readi32(s.hit,0)~=0 and buffer.readf32(s.normal,8)>0.65 then
			local id = buffer.readu32(s.material,0)
			if id~=0 then s.ids[key] = id end
		end
	end
	if next(s.rays) then return end
	if s.queue and #s.queue>0 and s.age<0.18 then
		if not s.sync then cast(s,call,t.veh,table.unpack(table.remove(s.queue,1))) end
		return
	end
	-- In a busy scene the engine may return just the first probe in
	-- every batch. Retry one per frame, never substitute the centre ID.
	if not (s.ids.under and s.ids.ahead) then
		s.misses = (s.misses or 0)+1
		if not s.serial and s.misses>=2 then
			s.serial = true
			vise.log("cinecam: Auto Drive surface sweep incomplete, splitting probes")
		elseif s.serial and not s.sync and not s.syncUnavailable and s.misses>=4 then
			s.sync = true
			vise.log("cinecam: Auto Drive surface: switching to same-frame results")
		end
	else
		s.misses = 0
	end
	classify(t,s,call)
	if s.results.under==false then
		s.recover = 2
	elseif s.recover then
		s.recover = if s.results.under then s.recover-1 else 2
		if s.recover==0 then s.recover = nil end
	end
	t.surface, s.rays = s.results,nil
	s.fresh = s.age
end

function Surface.tick(t,ctx,call,preview,dt)
	if not t.profile.unrestricted or not ctx.px or not ctx.fx then
		t.surface,t.ground,t.offroad = nil,nil,nil
		return
	end
	if not t.ground then
		t.ground = {age=1,fresh=1,hit=buffer.create(16),point=buffer.create(16),
			normal=buffer.create(16),material=buffer.create(16),entity=buffer.create(16)}
	end
	local s = t.ground
	s.fresh += dt
	if not s.disabled then
		local ok,err = pcall(sample,t,s,ctx,call,preview.confident and preview.turn,dt)
		if not ok then
			s.disabled = true
			vise.log("cinecam: Auto Drive surface unavailable: "..tostring(err))
		end
	end
	if s.disabled or s.fresh>0.25 then t.surface = nil end
	t.offroad = s.recover~=nil
end

function Surface.exit(t,turn)
	local s = t.surface
	return s and s.under and not s.inferred and not t.offroad and s.exit and turn and turn.cx and turn.cy
		and (s.cx-turn.cx)^2+(s.cy-turn.cy)^2<16
end

return Surface
