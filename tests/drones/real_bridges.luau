-- Drones under real bridges
start_driving()

world.gp_yaw = car_yaw_deg()
world.gp_pitch = Config.get("cam_pitch")
tick(30)
do
	local rides = {
		{ name = "sedan", model = "stanier", vtype = "car", box = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }, rider = false },
		{ name = "motorcycle", model = "carbonrs", vtype = "bike", box = { -0.40, -1.12, -0.30, 0.40, 1.12, 0.65 }, rider = true },
	}
	local function spans(kind: string, c)
		local function deck(y0: number, y1: number, under: number)
			return { c.x - 40, c.y + y0, c.z + under, c.x + 40, c.y + y1, c.z + under + 1.2 }
		end
		if kind == "high overpass" then
			return { deck(40, 58, 6.5) }
		elseif kind == "normal overpass" then
			return { deck(40, 58, 4.8) }
		elseif kind == "low overpass" then
			return { deck(40, 56, 3.6) }
		elseif kind == "two spans with a gap" then
			return { deck(40, 54, 4.8), deck(64, 78, 4.8) }
		end
		-- Deck on pillars beside the lanes.
		return {
			deck(40, 58, 4.8),
			{ c.x - 7.5, c.y + 46, c.z - 1, c.x - 6.5, c.y + 52, c.z + 4.8 },
			{ c.x + 6.5, c.y + 46, c.z - 1, c.x + 7.5, c.y + 52, c.z + 4.8 },
		}
	end
	local function local_cam(): (number, number, number)
		local dx, dy = world.cam.x - world.car.x, world.cam.y - world.car.y
		return dx, dy, world.cam.z - world.car.z
	end
	for ri, ride in rides do
		world.vmodel, world.vtype, world.boat = ride.model, ride.vtype, false
		world.bbox = ride.box
		world.rider = ride.rider
		world.veh_handle = string.format("DRONEBRIDGE%05d", ri)
		for _, key in { "b:fly_drone", "b:fly_drone_dyn" } do
			for _, kind in { "high overpass", "normal overpass", "low overpass", "two spans with a gap", "overpass on pillars" } do
				world.boxes = {}
				table.clear(world.decks)
				world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
				world.car.x, world.car.y, world.car.z = 0, 0, 30
				world.speed = 18
				Presets.apply(key)
				for i = 1, 150 do
					world.car.y += 18 / 60
					tick()
					-- A motorcycle comes up on its own rider look first.
					if i == 20 and Presets.active_key() ~= key then
						Presets.apply(key)
					end
				end
				world.boxes = spans(kind, world.car)
				-- A ground query from above a deck lands on its top, as it does in the game.
				for _, b in world.boxes do
					if b[4] - b[1] > 20 then
						table.insert(world.decks, { b[1], b[2], b[4], b[5], b[6] })
					end
				end
				local px, py, pz = local_cam()
				local pp, pyaw = world.cam.pitch, world.cam.yaw
				local open_back, open_fov = -py, world.cam.fov
				local step, pitch_jump, yaw_jump, out, inside, low = 0, 0, 0, 0, 0, math.huge
				local first = world.boxes[1]
				local under_y0, under_y1 = first[2] + 6, first[5] - 2
				local under_n, drone_n, worst_under = 0, 0, ""
				for _ = 1, 360 do
					world.car.y += 18 / 60
					tick()
					local x, y, z = local_cam()
					if world.car.y > under_y0 and world.car.y < under_y1 then
						under_n += 1
						local back = -y
						local under_deck = world.cam.z < first[3] - 0.25
						local band = if key == "b:fly_drone_dyn" then 1.0 else 0.0
						if math.abs(back - open_back) < 1.6 + band * 1.2 and math.abs(world.cam.fov - open_fov) < 4.0 + band * 2.0 and under_deck then
							drone_n += 1
						elseif worst_under == "" then
							worst_under = string.format("back %.2f (open %.2f), fov %.1f (open %.1f), up %.2f, deck at %.2f",
								back, open_back, world.cam.fov, open_fov, z, first[3] - world.car.z)
						end
					end
					step = math.max(step, math.sqrt((x - px) ^ 2 + (y - py) ^ 2 + (z - pz) ^ 2))
					pitch_jump = math.max(pitch_jump, math.abs(world.cam.pitch - pp))
					yaw_jump = math.max(yaw_jump, math.abs(((world.cam.yaw - pyaw + 180) % 360) - 180))
					if not car_in_frame(0.02) then
						out += 1
					end
					if not cam_clear() then
						inside += 1
					end
					low = math.min(low, z)
					px, py, pz, pp, pyaw = x, y, z, world.cam.pitch, world.cam.yaw
				end
				check(step < 0.35 and pitch_jump < 3.0 and yaw_jump < 3.0 and out == 0 and inside == 0 and low > 0.9,
					string.format("%s on %s, %s: smooth under the bridge (step %.3f m, pitch jump %.2f, yaw jump %.2f deg, out of frame %d, inside %d, lowest %.2f m)",
						Presets.label(), ride.name, kind, step, pitch_jump, yaw_jump, out, inside, low))
				check(under_n > 0 and drone_n >= under_n * 0.9,
					string.format("%s on %s, %s: keeps the drone distance and lens under the deck (%d of %d ticks, first miss: %s)",
						Presets.label(), ride.name, kind, drone_n, under_n, worst_under))
				for _ = 1, 300 do
					world.car.y += 18 / 60
					tick()
				end
				local back_up = if ride.rider then 1.7 else 1.9
				check(world.cam.z - world.car.z > back_up and world.car.y - world.cam.y > 4.5,
					string.format("%s on %s, %s: back to the drone after the span (%.2f m up, %.2f m back)",
						Presets.label(), ride.name, kind, world.cam.z - world.car.z, world.car.y - world.cam.y))
			end
		end
	end
	world.rider = false
	world.boxes = {}
	table.clear(world.decks)
	world.speed = 0
	world.vmodel, world.vtype = "stanier", "car"
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "VEH_HANDLE_00001"
	world.car.x, world.car.y, world.car.z = 0, 0, 30
	Presets.reset_to_default()
	tick(40)
end
