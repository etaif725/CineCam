-- Phone camera apps keep the screen
start_driving()

world.phone_ui, world.cell_camera = true, true
tick(45)
world.scene_cam = 93 -- the phone camera app's own camera
world.phone_ui, world.cell_camera = false, false -- checks drop out while the app is open
tick(180)
check(not world.cam.rendering and not world.cam.exists, "CineCam stays off while a phone app's camera has the screen")
check(world.hd == nil and world.stream_focus == nil, "a phone app's camera keeps streaming to itself")
world.scene_cam = nil
tick(180)
check(world.cam.rendering, "CineCam comes back once the phone app lets go")
Config.set("combat_handoff", false)
Config.set("combat_hide_arrows", false)
world.phone_ui, world.cell_camera = true, true
tick(45)
check(not world.cam.rendering, "the camera app hands off even with the combat handoff turned off")
world.phone_ui, world.cell_camera = false, false
tick(120)
check(world.cam.rendering, "and comes back after")
Config.reset("combat_handoff")
Config.reset("combat_hide_arrows")
