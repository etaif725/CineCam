-- Collision: every view keeps the car in the shot
start_driving()

world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
local POLE, BUS = "POLE_HANDLE_0001", "BUS_HANDLE_00001"
world.entity_types[POLE], world.entity_types[BUS] = 3, 2
world.ent_bbox[POLE] = { -0.15, -0.15, 0, 0.15, 0.15, 6 }
world.ent_bbox[BUS] = { -1.3, -6, -0.5, 1.3, 6, 3.5 }
local function wall_at(y0: number, y1: number)
	local c = world.car
	return { c.x - 30, y0, c.z - 5, c.x + 30, y1, c.z + 120 }
end
-- Runs one scene: the boxes go up, the camera settles, and `extra` adds checks of its own.
local function scene(label: string, boxes, extra: ((string) -> ())?)
	world.boxes = boxes
	tick(60)
	local tag = Presets.label() .. ", " .. label
	check(car_in_frame(), string.format("%s: the car stays in the shot (%s)", tag, cam_report()))
	check(cam_clear(), string.format("%s: the camera stays out of everything (%s)", tag, cam_report()))
	if extra ~= nil then
		extra(tag)
	end
	world.boxes = {}
	table.clear(world.decks)
	tick(60)
end
for _, p in Presets.list() do
	if p.builtin then
		Presets.apply(p.key)
		tick(120)
		local c = world.car
		local d, h = Config.get("cam_distance"), Config.get("cam_height")
		local top = world.bbox[6]
		local settled_back = c.y - world.cam.y
		local flight = p.key == "b:fly_drone" or p.key == "b:fly_drone_dyn" or p.key == "b:chopper_chase"
		scene("wall 6 m behind", { wall_at(c.y - 6.2, c.y - 6.0) }, function(tag)
			if not flight then
				check(world.cam.y > c.y - 6.0, string.format("%s: the camera is in front of the wall (%s)", tag, cam_report()))
			end
		end)
		scene("wall at the bumper", { wall_at(c.y - 2.8, c.y - 2.6) }, function(tag)
			if not flight then
				check(world.cam.y > c.y - 2.6 and world.cam.z > c.z + top + 0.3, string.format("%s: the camera rises over the car, in front of the wall (%s)", tag, cam_report()))
			end
		end)
		scene("garage ceiling at 2.3 m", { { c.x - 30, c.y - 30, c.z + 2.3, c.x + 30, c.y + 30, c.z + 2.6 } }, function(tag)
			if p.key == "b:chopper_chase" then
				check(world.cam.z > c.z + 20, string.format("%s: the chopper keeps its elevation under the ceiling (%s)", tag, cam_report()))
				check(car_in_frame(0.06), string.format("%s: the chopper still shows the car (%s)", tag, cam_report()))
			elseif p.key == "b:fly_drone" or p.key == "b:fly_drone_dyn" then
				check(world.cam.z < c.z + 2.3, string.format("%s: a low ceiling keeps the drone under the deck (%s)", tag, cam_report()))
			else
				check(world.cam.z < c.z + 2.3 and c.y - world.cam.y > 2.3, string.format("%s: the camera stays under the ceiling, behind the car (%s)", tag, cam_report()))
			end
		end)
		-- A barrier just over the line from the camera to the car: the pivot clears it, the body does not.
		local _, _, fz = car_focus()
		local yb = c.y - (2.6 + math.max(0, d - 2.6) * 0.45)
		local zb = fz + (c.z + h - fz) * ((c.y - yb) / d) + 0.35
		scene("low barrier", { { c.x - 30, yb - 0.3, c.z - 5, c.x + 30, yb, zb } }, function(tag)
			if not flight then
				check(car_visible(), string.format("%s: the camera finds a spot where the barrier does not hide the car (%s)", tag, cam_report()))
			end
		end)
		scene("thin pole", { { c.x - 0.15, c.y - d * 0.5 - 0.15, c.z - 5, c.x + 0.15, c.y - d * 0.5 + 0.15, c.z + 15, POLE } }, function(tag)
			if not flight then
				check(math.abs(c.y - world.cam.y - settled_back) < 0.3, string.format("%s: a pole does not pull the camera in (%s, %.1f m before)", tag, cam_report(), settled_back))
			end
		end)
		if d >= 7 then
			scene("bus in front of a wall", { { c.x - 1.3, c.y - 5.0, c.z - 0.5, c.x + 1.3, c.y - 3.6, c.z + 4.0, BUS }, wall_at(c.y - 6.2, c.y - 6.0) }, function(tag)
				if not flight then
					check(world.cam.y > c.y - 6.0, string.format("%s: the wall behind the bus still counts (%s)", tag, cam_report()))
				end
			end)
		end
		if h < 2.5 then
			table.insert(world.decks, { c.x - 30, c.y - 14, c.x + 30, c.y - 2.5, c.z + h - 0.1 })
			scene("raised ground behind the car", {}, function(tag)
				check(world.cam.z >= c.z + h - 0.1 + 0.25, string.format("%s: the camera stays above the ground (%s)", tag, cam_report()))
			end)
		end
	end
end
Presets.apply("b:cinematic")
tick(120)
local cine_h = world.cam.z - world.car.z
do
	local c = world.car
	local _, _, fz = car_focus()
	local yb = c.y - (2.6 + (7.5 - 2.6) * 0.45)
	world.boxes = { { c.x - 30, yb - 0.3, c.z - 5, c.x + 30, yb, fz + (c.z + 1.9 - fz) * ((c.y - yb) / 7.5) + 0.35 } }
	tick(90)
	check(world.cam.z - c.z > cine_h + 0.2, string.format("a low barrier lifts the camera to see the car (%.2f -> %.2f m up)", cine_h, world.cam.z - c.z))
	world.boxes = {}
	tick(300)
	check(math.abs(world.cam.z - c.z - cine_h) < 0.15, string.format("and it settles back down once the barrier is gone (%.2f m up)", world.cam.z - c.z))
end
-- A wall close behind can pull the camera into the car. The lens stays outside the body
-- on every preset, not only the default chase.
for _, p in Presets.list() do
	if p.builtin then
		Presets.apply(p.key)
		tick(120)
		local c = world.car
		world.boxes = { wall_at(c.y - 3.2, c.y - 3.0) }
		tick(70)
		check(cam_clear(), string.format("%s: a close wall does not push the camera into the car (%s)", p.name, cam_report()))
		check(car_in_frame(), string.format("%s: and the car stays in the shot (%s)", p.name, cam_report()))
		world.boxes = {}
		tick(60)
	end
end
-- The burnout shot sits low beside the car: a wall on that side still keeps it out.
Presets.reset_to_default()
tick(120)
world.gas, world.brake = true, true
tick(130)
do
	local c = world.car
	world.boxes = { { c.x + 2.0, c.y - 30, c.z - 5, c.x + 2.2, c.y + 30, c.z + 120 } }
	tick(40)
	check(world.cam.x < c.x + 2.0 and cam_clear(), string.format("the burnout shot stays out of a wall beside the car (cam x %.2f, wall at %.2f)", world.cam.x, c.x + 2.0))
	check(car_in_frame(), string.format("and the car stays in the burnout shot (%s)", cam_report()))
end
world.boxes = {}
world.gas, world.brake = false, false
tick(120)
-- Backing up toward a wall: reverse stays on the chase camera, and the lens stays out of the wall.
for _ = 1, 240 do
	back_up(4)
	world.boxes = { wall_at(world.car.y + 6.0, world.car.y + 6.2) }
	tick()
end
check(world.cam.rendering and cam_clear(), "reverse toward a wall keeps the chase camera out of the wall")
world.boxes = {}
world.gas = true
for _ = 1, 70 do
	world.car.y += 8 / 60
	tick()
end
world.gas = false
tick(90)
-- Look behind with a wall in front of the car.
world.boxes = { wall_at(world.car.y + 5.0, world.car.y + 5.2) }
world.pads.RS = true
tick(40)
check(world.cam.y < world.car.y + 5.0 and cam_clear(), string.format("the look-behind view stays out of a wall in front (%.1f m ahead)", world.cam.y - world.car.y))
check(car_in_frame(), string.format("and the car stays in the look-behind view (%s)", cam_report()))
world.pads.RS = nil
world.boxes = {}
tick(120)
-- Debug: the Collision row, and the foliage switch changes what the probes look for.
local col_status = require("cinecam_collision").status()
local boom_pct = tonumber(string.match(col_status, "^boom (%d+)%%"))
check(boom_pct ~= nil and boom_pct >= 95 and string.find(col_status, "car visible", 1, true) ~= nil, "the Debug page shows the collision state: " .. col_status)
Config.set("cam_probe_foliage", true)
tick(3)
check(world.probe_flags == -1, string.format("with foliage on the probes see everything (flags %s)", tostring(world.probe_flags)))
Config.reset("cam_probe_foliage")
tick(3)
check(world.probe_flags == 255, string.format("and by default they skip trees, bushes and leaves (flags %s)", tostring(world.probe_flags)))
world.gp_pitch = -5
world.gp_yaw = car_yaw_deg()
Presets.reset_to_default()
tick(120)
