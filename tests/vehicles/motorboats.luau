-- Motorboats and speedboats default to Rider close
start_driving()

Presets.clear_classes()
Presets.apply("b:cinematic")
tick(20)
world.vmodel, world.vtype, world.boat = "dinghy", "boat", true
world.bbox = { -1.2, -3.4, -0.4, 1.2, 3.2, 1.6 }
world.veh_handle = "DINGHY_HANDLE_01"
tick(40)
check(Presets.active_key() == "b:rider_close" and Config.format("cam_distance") == "9 ft" and Config.get("cam_fov") == 45,
	string.format("a motorboat comes up on Rider close (%s, %s)", Presets.label(), Config.format("cam_distance")))
tick(40)
local dinghy_close = behind()
check(dinghy_close > 3.4 and dinghy_close < 6.2, string.format("Rider close sits behind the dinghy stern without scaling the hull (%.2f m)", dinghy_close))
local wave_jump, prev_rx, prev_ry, prev_rz = 0, world.cam.x - world.car.x, world.cam.y - world.car.y, world.cam.z - world.car.z
for i = 1, 120 do
	local wave = math.sin(i * 0.35)
	world.car.y += 12 / 60
	world.car.z = 30 + 0.28 * wave
	world.fwd.z = 0.20 * wave
	tick()
	local rx, ry, rz = world.cam.x - world.car.x, world.cam.y - world.car.y, world.cam.z - world.car.z
	if i > 20 then
		local step = math.sqrt((rx - prev_rx) ^ 2 + (ry - prev_ry) ^ 2 + (rz - prev_rz) ^ 2)
		wave_jump = math.max(wave_jump, step)
	end
	prev_rx, prev_ry, prev_rz = rx, ry, rz
end
world.car.z = 30
world.fwd.z = 0
tick(20)
check(wave_jump < 0.12, string.format("Rider close stays smooth on a dinghy in waves (largest step %.3f m)", wave_jump))
check(world.storage["camera_preset"] == "b:cinematic", "the saved global preset stays Cinematic chase")
world.vmodel, world.vtype, world.boat = "speeder700gt", "boat", true
world.bbox = { -1.3, -4.0, -0.4, 1.3, 3.8, 1.7 }
world.veh_handle = "SPEEDER_HANDLE_1"
tick(50)
check(Presets.active_key() == "b:rider_close", "a speedboat comes up on Rider close")
local speeder_close = behind()
check(speeder_close > 4.0 and speeder_close < 5.5, string.format("Rider close sits just behind the speedboat stern (%.2f m)", speeder_close))
Presets.apply("b:rider_far")
tick(50)
local speeder_far = behind()
check(speeder_far > 3.0 and speeder_far < 6.2, string.format("Rider far stays near the speedboat stern without scaling the hull (%.2f m)", speeder_far))
Presets.apply("b:rider_close")
tick(40)
Presets.apply("b:street_chase")
tick(20)
check(Presets.active_key() == "b:street_chase" and world.storage["camera_preset"] == "b:cinematic",
	"a preset picked on the boat is remembered for boats and leaves the global look alone")
world.vmodel, world.vtype, world.boat = "dinghy", "boat", true
world.bbox = { -1.2, -3.4, -0.4, 1.2, 3.2, 1.6 }
world.veh_handle = "DINGHY_HANDLE_02"
tick(40)
check(Presets.active_key() == "b:street_chase", "another motorboat comes up on the remembered boat preset")
Presets.clear_class("vehicle.boat")
world.vmodel, world.vtype, world.boat = "yakuruna", "boat", true
world.bbox = { -4, -20, -2, 4, 20, 8 }
world.veh_handle = "YACHT_HANDLE_001"
tick(40)
check(Presets.active_key() == "b:cinematic", string.format("a yacht loads its class default, the global look (%s)", tostring(Presets.active_key())))
world.vmodel, world.vtype, world.boat = "stanier", "car", false
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "VEH_HANDLE_00001"
tick(40)
check(Presets.active_key() == "b:cinematic", string.format("a car after the boats loads the global preset (%s)", tostring(Presets.active_key())))
Presets.apply("b:cinematic")
world.vmodel, world.vtype, world.boat = "tao", "boat", true
world.bbox = { -1.2, -3.2, -0.4, 1.2, 3.0, 1.5 }
world.veh_handle = "TAO_HANDLE_00001"
tick(40)
check(Presets.active_key() == "b:rider_close", "another motorboat comes up on Rider close again")
world.in_vehicle = false
tick(10)
world.in_vehicle = true
world.vmodel, world.vtype, world.boat = "stanier", "car", false
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "VEH_HANDLE_00002"
tick(40)
check(Presets.active_key() == "b:cinematic" and math.abs(Config.get("cam_distance") - 7.5) < 0.01,
	string.format("leaving the motorboat restores Cinematic chase (%s, %.1f m)", Presets.label(), Config.get("cam_distance")))
Presets.reset_to_default()
tick(40)
