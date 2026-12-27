-- Loadout: hold LB needs the game camera
start_driving()

check(world.cam.rendering, "CineCam is showing before the loadout")
world.pads.LB = true
tick(4)
check(world.cam.rendering, "a tap of LB does not steal the camera")
world.pads.LB = nil
tick(4)
world.pads.LB = true
tick(50)
check(not world.cam.rendering, "holding LB hands the view back for the loadout")
world.pads.LB = nil
tick(120)
check(world.cam.rendering, "CineCam comes back after the loadout closes")
Config.set("combat_handoff", false)
world.loadout = true
tick(50)
check(not world.cam.rendering, "the loadout control yields even with combat handoff off")
world.loadout = false
Config.reset("combat_handoff")
tick(120)
check(world.cam.rendering, "and the driving camera returns after the loadout")
check(next(world.disabled) == nil, "opening the loadout never disables a game control")
