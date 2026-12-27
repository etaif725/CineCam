-- Moving cars and custom sliders: the camera never jumps against the car
local Presets = require("cinecam_presets")
local Combat_ = require("cinecam_combat")
local Collision = require("cinecam_collision")
world.in_vehicle, world.skip_hud = true, true
Config.set("cam_mode", "auto")
Config.set("drunk_enabled", false)
tick(10)
if not world.cam.rendering then press(0x72) end
tick(80)
print("-- moving cars and custom sliders: the camera never jumps against the car")
;(function()
-- Random slider mixes on moving cars. A camera that jumps against the car is the pop-in
-- players report, and most of them drive with their own sliders.
local Presets = require("cinecam_presets")
local Collision = require("cinecam_collision")
local cap = {}
local solve, clear = Collision.solve, Collision.clear_lens
Collision.solve = function(dt, ctx, cfg, ax, ay, az, top, wx, wy, wz)
	cap.want = { wx, wy, wz }
	local x, y, z = solve(dt, ctx, cfg, ax, ay, az, top, wx, wy, wz)
	cap.solve = { x, y, z }
	return x, y, z
end
Collision.clear_lens = function(ctx, x, y, z, near)
	local a, b, c = clear(ctx, x, y, z, near)
	cap.write = { a, b, c }
	return a, b, c
end
world.in_vehicle, world.skip_hud = true, true
Config.set("cam_mode", "auto") Config.set("drunk_enabled", false)
tick(10)
if not world.cam.rendering then press(0x72) end
tick(80)
local BODIES = {
	{ name = "open-top", vtype = "car", box = { -1.085, -2.38, 0.0, 1.085, 2.38, 0.80 } },
	{ name = "low mid", vtype = "car", box = { -1.085, -2.38, -0.35, 1.085, 2.38, 0.45 } },
	{ name = "compact", vtype = "car", box = { -0.9, -2.0, -0.45, 0.9, 1.9, 1.35 } },
	{ name = "sedan", vtype = "car", box = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 } },
	{ name = "van", vtype = "car", box = { -1.15, -2.8, -0.55, 1.15, 2.7, 2.25 } },
	{ name = "bus", vtype = "car", box = { -1.3, -4.2, -0.6, 1.3, 3.8, 3.2 } },
	{ name = "bike", vtype = "bike", box = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 } },
	{ name = "quad", vtype = "quad", box = { -0.6, -1.3, -0.35, 0.6, 1.2, 1.15 } },
	{ name = "boat", vtype = "boat", box = { -1.2, -3.4, -0.4, 1.2, 3.2, 1.6 } },
}
local EVEN60, EVEN30, EVEN120, ROUGH = { 1000 / 60 }, { 1000 / 30 }, { 1000 / 120 }, { 12, 28, 19, 20, 24, 17 }
local PACES = { { "60", EVEN60 }, { "30", EVEN30 }, { "120", EVEN120 }, { "uneven", ROUGH } }
local function local_of(p)
	local f = world.fwd
	local h = math.sqrt(f.x * f.x + f.y * f.y)
	local fx, fy = f.x / h, f.y / h
	local dx, dy = p[1] - world.car.x, p[2] - world.car.y
	return { dx * fy - dy * fx, dx * fx + dy * fy, p[3] - world.car.z }
end
local function gap(a, b) return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2) end
local seed = 77123
local function rnd(lo, hi)
	seed = (seed * 1103515245 + 12345) % 2147483648
	return lo + (hi - lo) * seed / 2147483648
end
local function edge(lo, hi)
	local r = rnd(0, 1)
	return if r < 0.12 then lo elseif r > 0.93 then hi else lo + (hi - lo) * rnd(0, 1) ^ 1.7
end
local stats = {}
local serial = 0
local N = 36
for _, scene in { "open", "obstacles" } do
	seed = 77123
	local st = { runs = 0, bad = 0, frames = 0, fast = 0, inside = 0, stage = {}, top = {} }
	for n = 1, N do
		local body = BODIES[(n - 1) % #BODIES + 1]
		local pace = PACES[((n - 1) // #BODIES) % #PACES + 1]
		serial += 1
		world.boxes = {}
		world.vtype, world.boat, world.bbox, world.vclass = body.vtype, body.vtype == "boat", body.box, 6
		world.veh_handle = string.format("SWEEP%011d", serial)
		world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
		world.car.x, world.car.y, world.car.z = 0, 0, 30.55
		world.speed = 0
		DT = 1 / 60 world.frame_time = DT
		tick(3)
		Presets.apply("b:rider_close")
		local set = { cam_distance = edge(1.2, 9), cam_height = edge(0.4, 4), cam_side = rnd(-2, 2), cam_pitch = rnd(-20, 6),
			cam_fov = rnd(35, 95), cam_smoothing = edge(1, 12), fx_strength = rnd(0, 2), speed_fov = rnd(0, 12) }
		for k, v in set do Config.set(k, v) end
		tick(60)
		local steps = pace[2]
		local a1, a2, w1, w2, b1 = rnd(4, 14), rnd(10, 45), rnd(0.8, 2.6), rnd(0.8, 2.6), rnd(0, 0.06)
		local path = {}
		do
			local t, i, yaw, x, y = 0, 0, 0, 0, 0
			while t < 5.5 do
				i += 1
				local d = steps[(i - 1) % #steps + 1] / 1000
				t += d
				local v = math.max(0, 25 + a1 * math.sin(t * w1) / w1 * 1.6)
				yaw += math.rad(a2 * math.sin(t * w2)) * d
				x += -math.sin(yaw) * v * d
				y += math.cos(yaw) * v * d
				path[i] = { t = t, d = d, v = v, yaw = yaw, x = x, y = y }
			end
		end
		world.boxes = {}
		if scene ~= "open" then
			local at, k = 14, 0
			local travelled = 0
			for i = 2, #path do
				local p = path[i]
				travelled += p.v * p.d
				if travelled >= at then
					at += rnd(9, 22)
					k += 1
					local side = if rnd(0, 1) < 0.5 then -1 else 1
					local off = side * rnd(2.2, 4.5)
					local cx, cy = p.x + math.cos(p.yaw) * off, p.y + math.sin(p.yaw) * off
					local box
					if k % 3 == 0 then
						box = { cx - 0.15, cy - 0.15, 25, cx + 0.15, cy + 0.15, 38 }
					else
						local w, l = rnd(1, 6), rnd(1, 9)
						box = { if side > 0 then cx else cx - w, cy, 25, if side > 0 then cx + w else cx, cy + l, if k % 3 == 1 then 38 else rnd(31, 32.5) }
					end
					local free = true
					for _, q in path do
						local ex, ey = math.max(box[1] - q.x, 0, q.x - box[4]), math.max(box[2] - q.y, 0, q.y - box[5])
						if ex * ex + ey * ey < 1.9 * 1.9 then free = false break end
					end
					if free then table.insert(world.boxes, box) end
				end
			end
		end
		local prev, pv, pvel = nil, nil, nil
		local worst, wstage, wat, wjerk = 0, "", 0, 0
		for _, p in path do
			local t, v, yaw = p.t, p.v, p.yaw
			DT = p.d
			world.frame_time = DT
			local nose = 0.02 * math.sin(t * 9) - 0.02 * math.cos(t * w1)
			world.fwd.x, world.fwd.y, world.fwd.z = -math.sin(yaw) * math.cos(nose), math.cos(yaw) * math.cos(nose), math.sin(nose)
			world.car.x, world.car.y = p.x, p.y
			world.car.z = 30.55 + b1 * (0.6 * math.sin(t * 13.1) + 0.4 * math.sin(t * 23.7))
			world.lean = if body.vtype == "bike" then math.rad(a2 * 0.8 * math.sin(t * w2)) else 0
			world.gas = pv == nil or v >= pv
			world.brake = not world.gas
			world.speed, pv = v, v
			tick()
			local cur = { want = local_of(cap.want), solve = local_of(cap.solve), write = local_of(cap.write) }
			if dist_to_body(cap.write[1], cap.write[2], cap.write[3]) < 0.1 then st.inside += 1 end
			if prev and t > 0.7 then
				local s = gap(cur.write, prev.write)
				local rate = s / DT
				local vel = { (cur.write[1] - prev.write[1]) / DT, (cur.write[2] - prev.write[2]) / DT, (cur.write[3] - prev.write[3]) / DT }
				local kick = if pvel then gap(vel, pvel) else 0
				pvel = vel
				st.frames += 1
				-- A pop is a sudden change of speed. A steady fast swing is not one.
				if kick > 7 and kick * DT > 0.09 then
					st.fast += 1
					if kick > worst then
						worst, wat = kick, t
						st.last = s
						wstage = if gap(cur.want, prev.want) > s * 0.5 then "want" elseif gap(cur.solve, prev.solve) > s * 0.5 then "solve" else "write"
					end
				end
			end
			prev = cur
		end
		world.poles = nil
		world.lean = 0
		st.runs += 1
		if worst > 0 then
			st.body = st.body or {}
			st.body[body.name] = (st.body[body.name] or 0) + 1
			st.bad += 1
			st.stage[wstage] = (st.stage[wstage] or 0) + 1
			table.insert(st.top, { worst, string.format("    %.2f m step (%.0f m/s, %s) %s %s fps at %.2f s | d %.1f h %.1f side %.1f pitch %.0f fov %.0f smooth %.1f fx %.1f", st.last, worst, wstage, body.name, pace[1], wat, set.cam_distance, set.cam_height, set.cam_side, set.cam_pitch, set.cam_fov, set.cam_smoothing, set.fx_strength) })
		end
	end
	table.sort(st.top, function(a, b) return a[1] > b[1] end)
	local worst = st.top[1]
	check(st.inside == 0, scene .. " road: the lens never touches the body on any slider mix")
	check(worst == nil or scene == "obstacles" and worst[1] < 12,
		string.format("%s road: %d slider mixes keep the camera steady against the car%s", scene, st.runs, if worst then ", worst" .. worst[2] else ""))
end
world.boxes = {}
-- Rider close on an open-top car: the shot rests at the edge of the body clearance, so a
-- weave or a bump used to throw it from behind the car to over it and back.
for _, base in { 0.0, -0.35 } do
	serial += 1
	world.vtype, world.boat, world.lean = "car", false, 0
	world.bbox, world.veh_handle = { -1.085, -2.38, base, 1.085, 2.38, base + 0.80 }, string.format("SWEEP%011d", serial)
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	world.car.x, world.car.y, world.car.z, world.speed = 0, 0, 30.55, 0
	DT = 1 / 60 world.frame_time = DT
	tick(3)
	Presets.apply("b:rider_close")
	tick(90)
	local steps, t, i, yaw, v, prev, worst = ROUGH, 0, 0, 0, 0, nil, 0
	while t < 9 do
		i += 1
		DT = steps[(i - 1) % #steps + 1] / 1000
		world.frame_time = DT
		t += DT
		local was = v
		v = if t < 3 then math.min(38, v + 13 * DT) elseif t < 7 then math.min(38, v + 5 * DT) else math.max(0, v - 16 * DT)
		yaw += math.rad(26 * math.sin(t * 2.1)) * DT
		local nose = 0.03 * math.sin(t * 8) + (if v < was then -0.03 else 0)
		world.fwd.x, world.fwd.y, world.fwd.z = -math.sin(yaw) * math.cos(nose), math.cos(yaw) * math.cos(nose), math.sin(nose)
		world.car.x += -math.sin(yaw) * v * DT
		world.car.y += math.cos(yaw) * v * DT
		world.car.z = 30.55 + 0.05 * (0.6 * math.sin(t * 13.1) + 0.4 * math.sin(t * 23.7))
		world.gas, world.brake, world.speed = v >= was, v < was, v
		tick()
		local cur = local_of(cap.write)
		if prev then worst = math.max(worst, gap(cur, prev)) end
		prev = cur
	end
	check(worst < 0.09, string.format("Rider close stays put on an open-top car, floor at %.2f (largest step %.3f m)", base, worst))
end
Collision.solve, Collision.clear_lens = solve, clear
DT = 1 / 60
world.frame_time, world.speed, world.gas, world.brake = nil, 0, false, false
end)()
