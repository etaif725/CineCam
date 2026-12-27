-- Automatic driving incidents
local Presets = require("cinecam_presets")
local Combat_ = require("cinecam_combat")
local Collision = require("cinecam_collision")
world.in_vehicle, world.skip_hud = true, true
Config.set("cam_mode", "auto")
Config.set("drunk_enabled", false)
tick(10)
if not world.cam.rendering then press(0x72) end
tick(80)
;(function()
	print("-- automatic driving incidents")
	local diagnostics = require("cinecam_diagnostics")
	local old_dt, old_perf, old_hud = DT, vise.perf, world.skip_hud
	vise.perf = { now_ms = function() return world.ticks * 16 end }
	local old_log, lines, longest, burst = vise.log, 0, 0, 0
	local last_tick, saw_snap = -1, false
	vise.log = function(text)
		if not string.match(text, "^cinejump #") then old_log(text) return end
		lines += 1
		if last_tick == world.ticks then burst += 1 end
		last_tick, longest = world.ticks, math.max(longest, #text)
		saw_snap = saw_snap or string.find(text, "return=1 ", 1, true) ~= nil
	end
	world.skip_hud, world.gas = true, true
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	local function step(ms)
		DT = ms / 1000
		world.frame_time = DT
		world.car.y += world.speed * DT
		tick()
	end
	local drive
	for _, key in { "b:low_tight", "b:street_chase" } do
		Presets.apply(key)
		Config.set("cam_collision", true)
		Config.set("speed_fov", 6)
		Config.set("speed_rumble", true)
		world.speed = 20
		for _ = 1, 150 do step(16) end
		drive = diagnostics.start_drive()
		for i = 1, 560 do
			world.speed = math.min(49,world.speed + 0.15)
			step(if i % 83 == 0 then 120 elseif i % 51 == 0 then 65 elseif i % 3 == 0 then 22 else 16)
		end
		local r = drive:get(drive.seq)
		check(diagnostics.drive == drive and r and r.data.own and r.want.back and r.solved.back and r.write.back
			and drive.count.control and not drive.count.sample and not drive.count.write and not drive.count.collision,
			key .. ": acceleration with collision and speed effects retains slow controls without false distance jumps")
		check(drive:get(1) == nil and #drive.ring == 512 and #drive.pending <= 6, "drive probe memory is bounded")
	end
	-- Frame 284821: 12/28 ms host ticks, two 20 ms game frames, 0/208 cm
	-- car samples. Change only the sample cadence. The independently
	-- advancing reference car is a model, not a claim about rendered pixels.
	Presets.apply("b:low_tight")
	world.speed = 184 / 3.6
	local function replay(repeat_position)
		for _ = 1, 150 do step(20) end
		local ref, gap = world.car.y, world.car.y - world.cam.y
		local largest, relative, catchup = 0, 0, 0
		local y = world.cam.y
		for index, ms in { 12, 28, 19, 20 } do
			DT, world.frame_time = ms / 1000, 0.020
			ref += 1.04
			if not repeat_position or index ~= 1 then world.car.y = ref end
			tick()
			largest = math.max(largest, math.abs(ref-world.cam.y-gap))
			relative = math.max(relative, math.abs(world.car.y-world.cam.y-gap))
			catchup = math.max(catchup, math.abs(world.cam.y-y))
			y = world.cam.y
		end
		return largest, relative, catchup
	end
	local clean, _, normal_step = replay(false)
	local jump, relative, catchup = replay(true)
	-- The late sample used to leave the lens 1.04 m behind, then throw it 2.08 m forward.
	check(clean < 0.02 and jump < 0.06 and catchup < 1.1 and normal_step < 1.1,
		string.format("184 km/h replay: reference gap %.3f vs %.3f m, sampled gap %.3f m, lens travel %.3f vs %.3f m",
			jump, clean, relative, catchup, normal_step))

	-- A getter consistently one write behind sees the car from that same
	-- tick. Vary frame duration without changing actual framing.
	local mock = { camera = function() return { ok = true, x = 0, y = 0, z = 1 } end,
		read_angles = function() return 0, 0, 0, 70 end, project = function() return nil end }
	local test = require("cinecam_incidents").new()
	local ctx = { veh = world.veh_handle, px = 0, py = 0, pz = 0, fx = 0, fy = 1 }
	local previous_y = 0
	local function inject(stage)
		world.ticks += 1
		DT = if world.ticks % 3 == 0 then 0.065 else 0.016
		world.frame_time = DT
		ctx.py += world.speed * DT
		test:begin(ctx, DT)
		local r = ctx.trace
		r.data.own = true
		local back = 5
		for _, key in { "want", "solved", "write" } do
			if stage == key then back += 1 end
			local p = r[key]
			p.x,p.y,p.z = 0, ctx.py - back, 1
			p.pitch,p.yaw,p.roll,p.fov = 0,0,0,70
		end
		mock.camera = function() return { ok = true, x = 0, y = previous_y, z = 1 } end
		test:finish(ctx,mock)
		previous_y = r.write.y
		return r
	end
	for _ = 1, 140 do inject() end
	check(test:get(test.seq).data.age == 1 and not test.count.delay and not test.count.write
		and not test.count.projection, "consistent previous write on uneven frames is not a jump")
	for key, label in { want = "intent", solved = "collision", write = "write" } do
		inject(key)
		for _ = 1, 100 do inject() end
		check(test.count[label] == 1, "first divergent stage: " .. label)
	end
	local p, r = test:get(test.seq-1), test:get(test.seq)
	r.data.age = 0
	check(test:classify(r,p) == "delay", "a change in readback age is distinct from camera movement")
	r.data.age = 1
	p.data.span, r.data.span, p.data.error, r.data.error = 0.2, 0.24, 0, 0.04
	check(test:classify(r,p) == "projection", "projection-only change is isolated")
	r.data.moved = 0
	check(test:classify(r,p) == "repeat", "repeated moving sample comes before screen changes")
	r.data.gap = true
	check(test:classify(r,p) == "gap", "missed tick comes before motion tests")
	check(lines > 0 and longest <= 256 and burst == 0 and saw_snap, "captures one-frame returns at most one short log line per tick")
	diagnostics.drive = nil
	DT, vise.log, vise.perf, world.skip_hud = old_dt, old_log, old_perf, old_hud
	world.frame_time, world.speed, world.gas = nil, 0, false
end)()
