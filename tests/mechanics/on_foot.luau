-- On foot
Config.set("cam_mode", "hotkey")
Config.set("drunk_enabled", false)

world.cutscene = true -- a save opens on a cutscene while the world loads
world.fade = "fading_in"
tick(30)
check(not world.cam.exists, "no camera on foot")
check(world.scene_calls == 0, string.format("no scene check runs on foot, even in a cutscene (%d calls)", world.scene_calls))
world.cutscene = false
world.fade = nil
