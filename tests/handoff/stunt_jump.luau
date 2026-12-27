-- Stunt jump: vanilla camera, HUD and controls
start_on_route()

local camera = require("cinecam_camera")
local menu = require("cinecam_menu")
menu.open()
tick()
check(menu.is_open() and next(world.disabled) ~= nil, "menu owns inputs before the stunt")
local switches, writes = #world.render_log, world.coord_calls
local time_writes = world.time_writes or 0
world.stunt_jump, world.time_scale = true, 0.25
world.focus, world.driveby, world.mission = true, true, true
world.pads.RS, world.pads.LB = true, true
tick()
scene_gone("first stunt frame")
check(not menu.is_open() and next(world.disabled) == nil and next(world.enabled) == nil, "stunt releases the menu without changing any game controls")
check(#world.render_log == switches + 1 and last_render().ms == 0 and not last_render().on, "stunt immediately releases a visible CineCam shot")
check(Scene.reason() == "stunt jump", "stunt takes priority over Focus and mission combat")
press(0x71)
press(0x72)
world.focus, world.driveby, world.mission = false, false, false
world.pads.RS, world.pads.LB = nil, nil
tick(120)
scene_gone("held stunt")
check(not menu.is_open() and camera.desired() and world.coord_calls == writes and #world.render_log == switches + 1,
	"hotkeys and held inputs cannot reclaim a stunt shot")
check(world.time_scale == 0.25 and (world.time_writes or 0) == time_writes, "game owns stunt slow motion")
world.stunt_jump = false
tick(8)
world.stunt_jump = true
tick(2)
check(not world.cam.exists and #world.render_log == switches + 1, "brief stunt signal dropout cannot cut back to chase")
world.stunt_jump, world.time_scale, world.cinematic = false, 1, true
tick(100)
scene_gone("stunt director still active")
world.cinematic = false
tick(65)
check(world.cam.rendering and not camera.settled_pose(), "stunt exit eases in after the game releases the view")
tick(90)
check(camera.settled_pose() and arrows_back() and #world.render_log == switches + 2, "stunt returns to driving once")

-- The director may already have the screen when the event flag arrives.
switches = #world.render_log
world.scene_cam, world.stunt_jump = 94, true
tick(3)
scene_gone("stunt director took the screen first")
check(#world.render_log == switches, "CineCam never disables the game's stunt camera")
world.stunt_jump = false
tick(90)
check(not world.cam.exists, "a lingering scripted stunt shot keeps the view")
world.scene_cam = nil
tick(150)
camera.set_desired(false)
tick(60)
world.stunt_jump = true
press(0x72)
world.stunt_jump = false
tick(100)
check(not camera.desired() and not world.cam.rendering, "manual camera off survives the entire stunt")
camera.set_desired(true)
tick(150)
