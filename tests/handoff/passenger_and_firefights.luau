-- Passenger seats and mission firefights stay vanilla
start_driving()

check(world.cam.rendering, "CineCam is showing while driving")
check(Config.get("passenger_cam") == false, "passenger seats keep the game camera by default")
world.driver_ped = "NPC_DRIVER_00001"
tick(10)
check(not world.cam.rendering and last_render().on == false, "a passenger seat hands the screen to the game at once")
local passenger_probes = world.probes
tick(40)
check(world.probes == passenger_probes and not world.cam.rendering, "and CineCam stays fully off in the passenger seat")
Config.set("passenger_cam", true)
tick(80)
check(world.cam.rendering, "CineCam as passenger brings the driving camera back in that seat")
Config.reset("passenger_cam")
tick(10)
check(not world.cam.rendering, "turning CineCam as passenger off returns the seat to the game camera")
world.driver_ped = nil
tick(80)
check(world.cam.rendering, "taking the wheel brings CineCam back")
-- Choppers, planes and boats use the same passenger stand-down as cars.
local rides = {
	{ name = "chopper", model = "maverick", vtype = "heli", boat = false, seat = 0 },
	{ name = "plane", model = "shamal", vtype = "plane", boat = false, seat = 1 },
	{ name = "boat", model = "dinghy", vtype = "boat", boat = true, seat = 0 },
}
for _, ride in rides do
	world.vmodel, world.vtype, world.boat = ride.model, ride.vtype, ride.boat
	world.bbox = if ride.vtype == "boat" then { -1.2, -3.4, -0.4, 1.2, 3.2, 1.6 } else { -2.0, -4.0, -0.6, 2.0, 4.0, 2.4 }
	world.veh_handle = if ride.name == "chopper" then "CHOPPERPASS00001" elseif ride.name == "plane" then "PLANEPASSENG0001" else "BOATPASSENGE0001"
	world.driver_ped = "NPC_DRIVER_00001"
	world.player_seat = ride.seat
	tick(40)
	check(not world.cam.rendering, "a " .. ride.name .. " passenger seat keeps the game camera")
	world.driver_ped, world.player_seat = nil, nil
	tick(80)
	check(world.cam.rendering == (ride.name ~= "plane"), "driver camera policy for " .. ride.name)
end
do
	local camera = require("cinecam_camera")
	local held = Presets.active_key()
	Config.set("passenger_cam", true)
	Config.set("override_preset", "b:street_chase")
	Config.set("override_enabled", true)
	world.driver_ped, world.player_seat = "NPC_DRIVER_00001", 0
	world.vtype, world.boat = "car", false
	local switches = #world.render_log
	for i, model in { "bulldozer", "dump", "telehandler", "mule", "biff", "tractor2", "towtruck", "jet", "lazer" } do
		world.veh_handle, world.vmodel = string.format("BLOCKED_%08d", i), model
		tick(6)
		check(not world.cam.exists and camera.desired() and Presets.active_key() == held, model .. " stays vanilla despite passenger and override settings")
	end
	check(#world.render_log == switches + 1, "entering and changing excluded vehicles releases the camera once")
	Config.reset("passenger_cam")
	Config.reset("override_enabled")
	Config.reset("override_preset")
	world.driver_ped, world.player_seat = nil, nil
	world.vmodel, world.veh_handle = "bison", "PICKUP_RETURN_01"
	tick(60)
	check(world.cam.rendering, "a pickup resumes CineCam after heavy equipment")
	camera.set_desired(false)
	world.vmodel, world.veh_handle = nil, "ADDON_PLANE_0001"
	world.vtype = "plane"
	tick(10)
	world.vmodel, world.vtype, world.veh_handle = "bison", "car", "PICKUP_RETURN_02"
	tick(60)
	check(not world.cam.rendering and not camera.desired(), "a disabled camera stays off across excluded vehicles")
	camera.set_desired(true)
end
world.vmodel, world.vtype, world.boat = "maverick", "heli", false
world.bbox = { -2.0, -4.0, -0.6, 2.0, 4.0, 2.4 }
world.veh_handle = "HELIGUNNER000001"
world.driver_ped = "NPC_DRIVER_00001"
world.player_seat, world.turret_seat = 2, 2
tick(40)
check(not world.cam.rendering, "a chopper turret seat keeps the game camera")
world.driver_ped, world.player_seat, world.turret_seat = nil, nil, nil
world.empty_driver = true
world.player_seat, world.turret_seat = 2, 2
tick(40)
check(not world.cam.rendering, "a chopper gunner seat stays vanilla when the pilot seat is empty")
world.empty_driver, world.player_seat, world.turret_seat = nil, nil, nil
tick(80)
check(world.cam.rendering, "taking the chopper stick brings CineCam back")
world.driver_seat, world.player_seat = 0, 0
world.veh_handle = "HELIDRIVERSEAT01"
tick(40)
check(world.cam.rendering, "a chopper whose driver seat is not -1 still keeps CineCam while flying")
world.driver_seat, world.player_seat = nil, nil
world.vmodel, world.vtype, world.boat = "stanier", "car", false
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "VEH_HANDLE_00001"
tick(40)
check(world.cam.rendering, "the car is driving again after the aircraft and boat seats")
world.mission = true
tick(40)
check(world.cam.rendering, "driving in a mission keeps CineCam")
world.shooting = true
tick(5)
check(not world.cam.rendering, "shooting in a mission stands CineCam down at once")
world.shooting = false
tick(120)
check(not world.cam.rendering, "and it stays vanilla while the mission firefight is still recent")
tick(240)
check(world.cam.rendering, "a quiet stretch after the firefight brings CineCam back")
check(Config.apply_snapshot({ mission_off = true }) == 0, "a leftover mission_off snapshot is ignored")
tick(10)
check(world.cam.rendering, "a leftover mission_off save still keeps CineCam while driving a mission")
Config.set("passenger_cam", true)
world.driver_ped = "NPC_DRIVER_00001"
tick(80)
check(world.cam.rendering, "CineCam as passenger also runs in a mission passenger seat")
world.shooting = true
tick(5)
check(not world.cam.rendering, "shooting from that passenger seat still stands the mission fight down")
world.shooting = false
world.driver_ped = nil
Config.reset("passenger_cam")
tick(360)
check(world.cam.rendering, "the mission drive comes back after the passenger fight")
world.mission = false
tick(80)
check(world.cam.rendering, "CineCam is back after the mission")
world.shooting = true
tick(2)
check(world.cam.rendering, "free-roam shooting keeps CineCam on screen while the handoff glides")
tick(40)
check(not world.cam.rendering, "free-roam shooting still hands off to the game view")
world.shooting = false
tick(80)
check(world.cam.rendering, "CineCam is back after the free-roam drive-by")
