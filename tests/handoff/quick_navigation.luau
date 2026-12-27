-- Quick navigation: markers need the game camera
start_driving()

check(world.cam.rendering, "CineCam is showing before Quick Navigation")
world.pads.DPAD_DOWN = true
tick(6)
check(world.cam.rendering, "a tap of D-pad Down does not steal the camera")
tick(60)
check(not world.cam.rendering, "holding D-pad Down hands the view back for markers")
world.pads.DPAD_DOWN = nil
tick(120)
check(world.cam.rendering, "CineCam comes back after Quick Navigation closes")
world.cinematic = true
tick(45)
check(not world.cam.rendering, "the cinematic camera keeps the game view")
world.cinematic = false
tick(120)
check(world.cam.rendering, "CineCam comes back after cinematic")
Config.set("combat_handoff", false)
world.pads.DPAD_DOWN = true
tick(70)
check(not world.cam.rendering, "markers still take the view when combat handoff is off")
world.pads.DPAD_DOWN = nil
Config.reset("combat_handoff")
tick(120)
check(world.cam.rendering, "and the driving camera returns")
world.quick_nav = true
tick(70)
check(not world.cam.rendering, "the Quick Navigation control yields even without D-pad Down")
world.pads.RS = true
tick(2)
check(not world.cam.rendering, "R3 during Quick Navigation does not take the rear view")
world.pads.RS = nil
world.quick_nav = false
tick(120)
check(world.cam.rendering, "CineCam comes back after the Quick Navigation control lets go")
world.pads.DPAD_DOWN = true
tick(70)
check(not world.cam.rendering, "markers are up before the rear-view check")
world.pads.RS = true
tick(2)
world.pads.RS, world.pads.DPAD_DOWN = nil, nil
tick(120)
check(world.cam.rendering and math.abs(((world.cam.yaw - car_yaw_deg() + 180) % 360) - 180) < 20,
	"R3 on the marker overlay does not leave the camera looking behind")
