-- Cutscenes and scripted scenes: CineCam stands down completely
start_on_route()
local r
local renders

check(world.cam.rendering and arrows_back(), "CineCam and the arrows are showing before the cutscene")
renders = #world.render_log
world.cutscene = true
tick(1)
r = last_render()
check(#world.render_log == renders + 1 and r.on == false and r.ms == 0, "a cutscene cuts straight to the game's view")
scene_gone("cutscene")
check(string.find(Scene.status(), "cutscene", 1, true) ~= nil, "the Debug page names the cutscene: " .. Scene.status())
tick(120)
check(#world.render_log == renders + 1 and not world.cam.exists, "the camera is not made again while the cutscene plays")
scene_gone("still in the cutscene")
world.cutscene = false
tick(30)
check(not world.cam.rendering, "CineCam waits a moment after the cutscene in case another shot follows")
tick(60)
r = last_render()
check(world.cam.rendering and r.on == true, "then the driving camera eases back")
tick(90)
check(arrows_back(), "and the arrows return")

renders = #world.render_log
world.scene_cam = 91
tick(1)
scene_gone("mission camera")
tick(120)
check(#world.render_log == renders, "CineCam never switches script cameras off under a mission's own camera")
world.scene_cam = nil
tick(90)
check(world.cam.rendering and last_render().on == true, "CineCam comes back once the mission camera lets go")
tick(90)

-- CineCam switched off: a mission camera still hides the arrows and the road band.
press(0x72)
tick(240) -- past the handoff grace, and the toast is gone
check(not world.cam.rendering and arrows_back(), string.format("CineCam off by its key, the arrows still show (%d arrows, %s)", #shown("arrow"), Scene.status()))
world.scene_cam = 91
tick(2)
scene_gone("mission camera with CineCam off")
world.scene_cam = nil
tick(90)
check(arrows_back() and not world.cam.rendering, "the arrows return and CineCam stays off as it was")
press(0x72)
tick(240)
check(world.cam.rendering, "CineCam turns back on by its key")

world.fade = "fading_out"
tick(2)
scene_gone("fade to black")
world.fade = "out"
tick(60)
world.fade = "fading_in"
tick(90)
check(not world.cam.rendering, "CineCam stays off while the screen fades back in")
world.fade = nil
tick(90)
check(world.cam.rendering and string.find(Scene.status(), "clear", 1, true) ~= nil, "and comes back after the fade: " .. Scene.status())
tick(90)
check(arrows_back(), "arrows back after the scenes")
