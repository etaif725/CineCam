-- Drunk cam
start_driving()

Config.reset("drunk_enabled")
local function roll_range(ticks: number): (number, number)
	local lo, hi = math.huge, -math.huge
	for _ = 1, ticks do
		world.car.y += 10 / 60
		tick()
		lo, hi = math.min(lo, world.cam.roll or 0), math.max(hi, world.cam.roll or 0)
	end
	return lo, hi
end
check(Config.get("drunk_intensity") == 0.5 and Config.get("drunk_speed") == 0.5, "the drunk cam defaults to 0.5x intensity and 0.5x speed")
check(Config.get("drunk_enabled") == true, "the drunk cam defaults to on")
Config.set("drunk_enabled", false)
Config.set("drunk_intensity", 1.0)
Config.set("drunk_speed", 1.0)
tick(480)
local lo, hi = roll_range(120)
check(hi - lo < 0.01, "steady with the drunk cam off")
Config.set("drunk_enabled", true)
tick(120)
-- The sway is a blend of slow waves: both spans are measured over 12 s, so where in its
-- cycle a window starts barely matters.
lo, hi = roll_range(720)
check(hi - lo > 4 and hi < 10 and lo > -10, string.format("a car sways with the drunk cam on (roll %.1f to %.1f deg)", lo, hi))
-- The roll check samples every few seconds and needs a clearly tilted moment: give it time.
for _ = 1, 600 do
	if string.find(Raster.status(), "roll -", 1, true) ~= nil then
		break
	end
	world.car.y += 10 / 60
	tick()
end
check(string.find(Raster.status(), "roll -", 1, true) ~= nil, "the arrows follow the roll: the roll direction was checked and flipped (" .. Raster.status() .. ")")
local span1 = hi - lo
Config.set("drunk_intensity", 2.0)
tick(60)
lo, hi = roll_range(720)
check(hi - lo > span1 * 1.6, string.format("intensity 2.0 sways about twice as far (%.1f vs %.1f deg)", hi - lo, span1))
Config.set("drunk_intensity", 1.0)
world.vtype = "bike"
world.veh_handle = "BIKE_HANDLE_0001"
tick(60)
lo, hi = roll_range(240)
check(hi - lo > 3, "bikes get it too")
world.vtype = "boat"
world.veh_handle = "BOAT_HANDLE_0002"
tick(300)
lo, hi = roll_range(120)
check(hi - lo < 0.05, string.format("boats stay steady (roll range %.2f deg)", hi - lo))
world.vtype = "car"
world.veh_handle = "VEH_HANDLE_00001"
Config.set("drunk_enabled", false)
tick(240)
lo, hi = roll_range(60)
check(math.abs(lo) < 0.05 and math.abs(hi) < 0.05, "turning it off fades back to steady")
-- The shipped defaults (0.5x intensity, 0.5x speed) on every preset, car and motorcycle.
Config.reset("drunk_intensity")
Config.reset("drunk_speed")
Config.set("drunk_enabled", true)
local drunk_rides = {
	{ name = "car", model = "stanier", vtype = "car", handle = "DRUNKCAR_0000001", box = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 } },
	{ name = "motorcycle", model = "carbonrs", vtype = "bike", handle = "DRUNKBIKE_000001", box = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 } },
}
for _, ride in drunk_rides do
	world.vmodel, world.vtype, world.boat = ride.model, ride.vtype, false
	world.bbox = ride.box
	world.veh_handle = ride.handle
	world.boxes = {}
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	for _, p in Presets.list() do
		if p.builtin then
			Presets.apply(p.key)
			tick(150)
			local rlo, rhi, plo, phi, ylo, yhi = math.huge, -math.huge, math.huge, -math.huge, math.huge, -math.huge
			for _ = 1, 900 do
				world.car.y += 10 / 60
				tick()
				local r = world.cam.roll or 0
				rlo, rhi = math.min(rlo, r), math.max(rhi, r)
				plo, phi = math.min(plo, world.cam.pitch), math.max(phi, world.cam.pitch)
				local yaw = ((world.cam.yaw + 180) % 360) - 180
				ylo, yhi = math.min(ylo, yaw), math.max(yhi, yaw)
			end
			local reduced = p.key == "b:cinematic"
				or p.key == "b:fly_drone"
			local pitch_ok = p.key == "b:chopper_chase" or phi - plo > (if reduced then 0.07 else 0.6)
			local roll_ok = if reduced then rhi - rlo > 0.2 and rhi - rlo < 1 else rhi - rlo > 2.0
			check(roll_ok and pitch_ok, string.format("drunk cam sways %s on %s (roll %.2f, pitch %.2f, yaw %.2f deg)", p.name, ride.name, rhi - rlo, phi - plo, yhi - ylo))
		end
	end
end
world.vmodel, world.vtype, world.boat = nil, "car", false
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "VEH_HANDLE_00001"
Presets.reset_to_default()
tick(60)
Config.set("drunk_enabled", false)
Config.reset("drunk_intensity")
Config.reset("drunk_speed")
