-- Per-frame cost: native calls and probes per preset
start_driving()

do
	world.vmodel, world.vtype, world.boat = "stanier", "car", false
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "COSTSEDAN_000001"
	world.boxes = {}
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	world.car.x, world.car.y, world.car.z = 0, 0, 30
	world.speed = 18
	local per_tick = {}
	local counts_hd = 0
	for _, key in { "home", "b:cinematic", "b:street_chase", "b:fly_drone", "b:fly_drone_dyn", "b:chopper_chase" } do
		world.hold_chase = key == "home"
		Presets.apply(if key == "home" then "b:cinematic" else key)
		for _ = 1, 120 do
			world.car.y += 18 / 60
			tick()
		end
		world.native_counts = {}
		local N = 300
		for _ = 1, N do
			world.car.y += 18 / 60
			tick()
		end
		local counts = world.native_counts
		world.native_counts = nil
		if key == "b:chopper_chase" then
			counts_hd = counts["STREAMING::SET_HD_AREA"] or 0
		end
		local total, rows = 0, {}
		for name, n in counts do
			total += n
			table.insert(rows, { name = name, n = n })
		end
		table.sort(rows, function(a, b)
			return a.n > b.n
		end)
		local top = {}
		for i = 1, math.min(10, #rows) do
			table.insert(top, string.format("%s %.1f", rows[i].name, rows[i].n / N))
		end
		per_tick[key] = { total = total / N, probes = (counts["SHAPETEST::START_SHAPE_TEST_LOS_PROBE"] or 0) / N, streaming = 0 }
		for name, n in counts do
			if string.find(name, "STREAMING::", 1, true) then
				per_tick[key].streaming += n / N
			end
		end
		print(string.format("COST %s: %.1f natives/tick, %.1f probes/tick, %.1f streaming/LOD/tick | %s", Presets.label(), total / N, per_tick[key].probes, per_tick[key].streaming, table.concat(top, ", ")))
	end
	local chase = per_tick.home
	local chopper = per_tick["b:chopper_chase"]
	local movie = per_tick["b:cinematic"]
	check(movie.probes <= chase.probes + 3.1 and movie.total <= chase.total + 15 and movie.streaming == 0,
		"Cinematic chase cutaways add at most three sightlines to the shared chase sensor")
	check(chase.streaming == 0 and per_tick["b:street_chase"].streaming == 0,
		string.format("close shots leave streaming to the game (%.1f and %.1f streaming/LOD calls per frame)", chase.streaming, per_tick["b:street_chase"].streaming))
	for _, key in { "b:fly_drone", "b:fly_drone_dyn", "b:chopper_chase" } do
		local d = per_tick[key]
		check(d.total < chase.total * 1.6 and d.probes < chase.probes * 1.6 and d.streaming == 0,
			string.format("%s costs about what a chase shot costs per frame (%.1f vs %.1f natives, %.1f vs %.1f probes, %.1f streaming)",
				key, d.total, chase.total, d.probes, chase.probes, d.streaming))
	end
	check((counts_hd or 0) == 0, string.format("Chopper chase leaves the HD area to the game (%.2f per tick)", (counts_hd or 0) / 300))
	check(chopper.streaming == 0, string.format("Chopper chase leaves streaming to the game (%.1f streaming/LOD calls per frame)", chopper.streaming))
	world.speed = 0
	Presets.reset_to_default()
	tick(40)
end
