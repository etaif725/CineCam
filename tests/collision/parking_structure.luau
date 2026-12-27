-- Parking structure: lens under a partial floor and low beams
start_driving()

local old_dt = DT
world.skip_hud, world.pop_oracle = true, true
world.veh_handle = "GARAGE_LENS_0001"
world.car.x, world.car.y, world.car.z = 0, 0, 30
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
world.ground_z, world.speed = 29.5, 0
world.gp_yaw, world.gp_pitch, world.look = 0, -18, 0
world.gp_hold = false
Config.set("cam_collision", true)
tick(120)
for _, framing in { false, true } do
	Config.set("cam_framing_only", framing)
	Presets.apply("b:coil_v15")
	for _, fps in { 30, 60, 120 } do
		DT = 1 / fps
		local tag = string.format("garage %d FPS framing=%s", fps, tostring(framing))
		world.boxes = {}
		world.gp_yaw, world.look, world.gp_hold = 0, 0, false
		tick(fps * 3)
		local open = world.cam.z
		reset_pop()
		-- The car is out in the open, but the lens is under the
		-- next floor. The vertical probe at the car cannot see it.
		world.boxes = { { -12, -14, 32.6, 12, -2, 32.9 } }
		tick(fps)
		check(open > 33 and world.cam.z <= 32.36 and cam_clear() and car_visible() and car_in_frame(),
			tag .. " clears a partial slab above the lens: " .. cam_report())
		-- A low parking bay with a beam below the main warehouse roof.
		world.boxes = {
			{ -30, -30, 33.5, 30, 30, 33.9 },
			{ 2.5, -12, 32.35, 12, 12, 32.7 },
		}
		tick(fps)
		local strikes, reached = 0, false
		for i = 1, fps * 2 do
			world.gp_yaw = 90 * i / fps
			world.axes.RX = -0.65
			tick()
			if world.cam.x > 2.55 then
				reached = true
				if world.cam.z > 32.16 then strikes += 1 end
			end
			if not cam_clear() or not car_visible() or not car_in_frame() then strikes += 1 end
		end
		check(reached and strikes == 0, string.format("%s free-look around the car under a beam (%d bad frames)", tag, strikes))
		world.axes.RX = 0
		world.boxes = {
			{ -30, -30, 32.25, 30, 30, 32.55 },
			{ -15, 2.7, 28, 15, 3, 35 },
		}
		tick(fps * 2)
		check(world.cam.z <= 32.06 and cam_clear() and car_visible() and world.pop_count == 0,
			tag .. " wall pull stays below the ceiling and outside the car: " .. cam_report() .. " " .. pop_report())
		world.boxes = {}
		tick(fps * 5)
		check(world.cam.rendering and math.abs(world.cam.z - open) < 0.25, tag .. " restores preset height in open air")
	end
end
world.skip_hud, world.pop_oracle, DT = false, false, old_dt
