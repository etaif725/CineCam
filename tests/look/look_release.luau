-- Hotfix: downhill follow, look release, ownership and final lens
start_driving()
world.hold_chase = true -- measures the steady shot between cutaways

local camera = require("cinecam_camera")
world.vmodel, world.vtype, world.vclass = "stanier", "car", 1
world.veh_handle = "DESCENT_TEST_001"
world.bbox = { -1, -2.3, -0.5, 1, 2.3, 1.4 }
world.boxes, world.skip_hud = {}, true
world.gp_pitch, world.gp_yaw, world.look = -5, 0, 0
world.gp_hold, world.gp_echo = false, false
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
camera.set_desired(true)
tick(80)
Presets.apply("b:cinematic")
Config.set("cam_distance", 1.2)
Config.set("cam_height", 0.4)
check(Presets.save_new("Tight stability test"), "custom test shot saved")
local custom = Presets.active_key()
world.pop_oracle = true
for _, fps in { 30, 60, 120 } do
	DT = 1 / fps
	for _, framing in { false, true } do
		Config.set("cam_framing_only", framing)
		local label = string.format("%d FPS framing=%s", fps, tostring(framing))
		reset_pop()
		for _, key in { "b:cinematic", "b:street_chase", "b:coil_v15", custom } do
			Presets.apply(key)
			world.speed = 22
			local function descend(angle: number, heading: number)
				world.fwd.x = -math.sin(heading) * math.cos(angle)
				world.fwd.y = math.cos(heading) * math.cos(angle)
				world.fwd.z = -math.sin(angle)
				world.car.x += world.fwd.x * world.speed * DT
				world.car.y += world.fwd.y * world.speed * DT
				world.car.z += world.fwd.z * world.speed * DT
				world.ground_z = world.car.z
				tick()
			end
			for _ = 1, fps * 2 do descend(0, 0) end
			local flat = world.cam.z - world.car.z
			local flat_pitch = world.cam.pitch
			local high, step, last = flat, 0, flat
			for i = 1, fps * 5 do
				local angle = if i <= fps * 4 then math.rad(8) else 0
				descend(angle, math.max(0, i * DT - 2) * 0.23)
				local z = world.cam.z - world.car.z
				if i == fps * 2 then
					local rise = z - flat
					if framing then
						check(math.abs(rise) < .001 and math.abs(world.cam.pitch-world.gp_pitch) < .001,
							label.." "..key.." follows native height and pitch with no downhill lift")
					elseif key == "b:street_chase" then
						check(rise > 0.25 and rise < 0.8 and world.cam.pitch < flat_pitch - 2,
							string.format("%s %s exit ramp gains %.2f m of sightline with %.1f deg tilt", label, key, rise, flat_pitch - world.cam.pitch))
					elseif key == "b:coil_v15" then
						check(math.abs(rise) < 0.15, string.format("%s high shot keeps its height on an exit ramp (%.2f m)", label, rise))
					end
				end
				high, step, last = math.max(high, z), math.max(step, math.abs(z - last)), z
			end
			check(world.cam.rendering and high < flat + 0.85 and step < 0.3 and math.abs(last - flat) < 0.25,
				string.format("%s %s downhill and level: flat %.2f, high %.2f, step %.2f, end %.2f", label, key, flat, high, step, last))
			if key == "b:street_chase" then
				local c = world.car
				world.boxes = { { c.x - 20, c.y - 20, c.z + 4, c.x + 20, c.y + 70, c.z + 5 } }
				for _ = 1, fps * 2 do descend(0, 0) end
				local held = require("cinecam_collision").bridge_lag()
				world.boxes = {}
				local peak = 0
				for _ = 1, fps * 5 do
					descend(math.rad(10), 0)
					peak = math.max(peak, world.cam.z - c.z)
				end
				check((if framing then held == 0 else held > 0.1) and peak < flat + 0.9 and require("cinecam_collision").bridge_lag() < 0.02,
					string.format("%s bridge exit follows the descent (hold %.2f, peak %.2f, flat %.2f)", label, held, peak, flat))
			end
		end
		-- Keep the native 2 m height even on the bus. The short 1.2 m
		-- framing distance must clear the body without raising the lens.
		for _, collision in { true, false } do
			Config.set("cam_collision", collision)
			world.vmodel = "bus2"
			world.veh_handle = if collision then "BRIDGE_TEST_0001" else "BRIDGE_TEST_0002"
			world.bbox = { -1.3, -4.2, -0.6, 1.3, 4, 3.2 }
			tick(fps)
			Presets.apply(custom)
			local c = world.car
			world.boxes = { { c.x - 20, c.y - 20, c.z + 4, c.x + 20, c.y + 20, c.z + 5 } }
			tick(fps)
			local switches = #world.render_log
			world.phone_task, world.phone = true, true
			tick(fps)
			world.phone_task, world.phone = false, false
			check(world.cam.rendering and #world.render_log == switches, label .. " passive phone stays in chase")
			world.phone_ui, world.cell_camera = true, true
			tick(fps * 2)
			check(not world.cam.exists and #world.render_log == switches + 1, label .. " phone releases exactly once")
			world.phone_ui, world.cell_camera = false, false
			tick(fps * 3)
			check(world.cam.rendering and #world.render_log == switches + 2, label .. " phone returns exactly once")
			world.boxes = {}
		end
		check(world.pop_count == 0, label .. " final lens through custom shots, bridge and blends: " .. pop_report())
		Config.reset("cam_collision")
		world.vmodel, world.veh_handle = "stanier", "DESCENT_TEST_001"
		world.bbox = { -1, -2.3, -0.5, 1, 2.3, 1.4 }
		tick(fps)
		if framing then
			local switches = #world.render_log
			world.gp_echo = true
			tick(fps * 10)
			check(not world.cam.exists and #world.render_log == switches + 1, label .. " persistent echo never retries")
			world.gp_echo = false
		end
	end
	Config.set("cam_framing_only", false)
	Presets.apply("b:cinematic")
	for _, input in { "controller", "mkb" } do
		Config.set("cam_input", input)
		for _, sign in { -1, 1 } do
			world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
			world.gp_yaw, world.look, world.gp_hold = 0, 0, false
			tick(fps * 2)
			for i = 1, fps do
				local yaw = sign * math.rad(50) * i / fps
				world.fwd.x, world.fwd.y = -math.sin(yaw), math.cos(yaw)
				world.car.x += world.fwd.x * 15 * DT
				world.car.y += world.fwd.y * 15 * DT
				world.axes.RX = if input == "controller" then 0.65 else 0
				world.mouse_pulse = input == "mkb"
				world.gp_yaw = car_yaw_deg() + sign * 42
				tick()
			end
			world.axes.RX, world.gp_yaw = 0, car_yaw_deg()
			local prev, step = world.cam.yaw, 0
			local start = math.abs(((prev - car_yaw_deg() + 180) % 360) - 180)
			for _ = 1, fps * 3 do
				tick()
				step = math.max(step, math.abs(((world.cam.yaw - prev + 180) % 360) - 180))
				prev = world.cam.yaw
			end
			local off = math.abs(((prev - car_yaw_deg() + 180) % 360) - 180)
			check(start > 30 and step < 260 / fps and off < 3,
				string.format("%s %d FPS turn %d release: start %.1f step %.2f end %.1f", input, fps, sign, start, step, off))
		end
	end
end
DT = dt_was
world.pop_oracle, world.skip_hud = false, false
