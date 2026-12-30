-- Elevation: hills, with height left to the road
start_driving()
world.hold_chase = true -- measures the steady shot between cutaways

world.gp_pitch = Config.get("cam_pitch")
world.gp_yaw = car_yaw_deg()
world.look = 0
world.gp_hold = false
tick(40)
local flat_z, flat_pitch = world.cam.z, world.cam.pitch
local flat_rel = world.cam.z - world.car.z
local slope = math.rad(16)
world.fwd.x, world.fwd.y, world.fwd.z = 0, math.cos(slope), math.sin(slope)
local prev_z, max_step = world.cam.z, 0
for _ = 1, 100 do
	world.car.y += math.cos(slope) * 12 / 60
	world.car.z += math.sin(slope) * 12 / 60
	tick()
	max_step = math.max(max_step, math.abs(world.cam.z - prev_z))
	prev_z = world.cam.z
end
check(world.cam.z > flat_z + 3.5, string.format("a climb lifts the camera with the car (%.1f -> %.1f)", flat_z, world.cam.z))
check(max_step < 0.22, string.format("the climb moves the camera smoothly (largest step %.2f m)", max_step))
check(math.abs(world.cam.pitch - flat_pitch) < 4, string.format("a climb keeps the preset pitch (%.1f -> %.1f deg)", flat_pitch, world.cam.pitch))
local climb_rel = world.cam.z - world.car.z
check(climb_rel < flat_rel + 0.45, string.format("a continuous climb keeps close to the usual height (%.2f m over the car, flat %.2f)", climb_rel, flat_rel))
check(climb_rel > flat_rel - 0.30, string.format("and it does not sink under the usual height (%.2f m over the car)", climb_rel))
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
local crest_step, crest_z = 0.0, world.cam.z
for _ = 1, 90 do
	world.car.y += 12 / 60
	tick()
	crest_step = math.max(crest_step, math.abs(world.cam.z - crest_z))
	crest_z = world.cam.z
end
check(crest_step < 0.18, string.format("coming over the crest eases the camera down (largest step %.2f m)", crest_step))
check(math.abs(world.cam.pitch - Config.get("cam_pitch")) < 2.5, string.format("the camera settles back to its pitch on the flat (%.1f deg)", world.cam.pitch))
local look_z, look_pitch = world.cam.z, world.cam.pitch
for _ = 1, 18 do
	mouse_look(0, 1.0)
	world.car.y += 12 / 60
	tick()
end
check(world.cam.pitch > look_pitch + 8, string.format("mouse up and down move the camera pitch with the game look (%.1f -> %.1f deg)", look_pitch, world.cam.pitch))
check(math.abs(world.cam.z - look_z) > 0.15, string.format("and the boom follows that look (%.1f -> %.1f)", look_z, world.cam.z))
world.gp_pitch = Config.get("cam_pitch")
tick(40)
for _ = 1, 180 do
	world.car.y += 12 / 60
	tick()
end
-- Street chase sits close to the car. A bridge climb used to sink the camera onto the
-- roof. It should dip for a moment, then rise so the crest stays in view.
Presets.apply("b:street_chase")
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
tick(80)
local tight_flat = world.cam.z - world.car.z
local slope2 = math.rad(16)
local dip_rel = tight_flat
for i = 1, 18 do
	local a = slope2 * (i / 18)
	world.fwd.x, world.fwd.y, world.fwd.z = 0, math.cos(a), math.sin(a)
	world.car.y += math.cos(a) * 14 / 60
	world.car.z += math.sin(a) * 14 / 60
	tick()
	dip_rel = math.min(dip_rel, world.cam.z - world.car.z)
end
check(dip_rel > world.bbox[6] + 0.05, string.format("the first moment of a climb stays above the roof (%.2f m over the car)", dip_rel))
for _ = 1, 120 do
	world.car.y += math.cos(slope2) * 14 / 60
	world.car.z += math.sin(slope2) * 14 / 60
	tick()
end
local tight_climb = world.cam.z - world.car.z
check(tight_climb > world.bbox[6] + 0.05, string.format("a continuous climb stays above the roof (%.2f m over the car)", tight_climb))
check(math.abs(tight_climb - tight_flat) < 0.45, string.format("and Street chase keeps close to its usual height (%.2f -> %.2f)", tight_flat, tight_climb))
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
Presets.reset_to_default()
tick(120)
-- A short bump lifts the roof into a lagging camera. The body has to stay clear.
local bump_z = world.car.z
world.fwd.z = 0.18
for _ = 1, 8 do
	world.car.y += 16 / 60
	world.car.z += 0.06
	tick()
	check(world.cam.z > world.car.z + world.bbox[6] + 0.05, string.format("a bump keeps the camera above the roof (%.2f m over the car)", world.cam.z - world.car.z))
end
world.fwd.z = 0
world.car.z = bump_z
tick(40)

-- Street chase over a short city bridge. The look-ahead used to read the raised deck as
-- an underpass, drop the lens to the floor, and take seconds to climb back.
