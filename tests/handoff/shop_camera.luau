-- Reload in the booth. No prior gameplay or own-camera reading is available.
Config.set("cam_mode", "auto")
world.in_vehicle, world.interior, world.door_lock, world.scene_cam = true, 402433, 2, 93
local clears = 0
local clear = natives["STREAMING::CLEAR_FOCUS"]
natives["STREAMING::CLEAR_FOCUS"] = function()
	clears += 1
	clear()
end
tick(5)
check(clears == 0 and #world.render_log == 0, "reload in a shop leaves the director and streaming focus untouched")
world.interior, world.door_lock = 0, 1
tick(240)
check(world.cams_made == 0 and #world.render_log == 0, "unseen gameplay cannot end an exit shot after reload")
world.scene_cam = nil
tick(4)
world.scene_cam = 94
tick(90)
check(world.cams_made == 0, "a glimpse of gameplay between shop shots is not an exit")
world.scene_cam, world.fade = nil, "fading_in"
tick(60)
check(world.cams_made == 0, "gameplay under a fade cannot bring the chase camera back")
world.fade = nil
tick(120)
check(world.cams_made == 1 and world.cam.rendering, "one return after uninterrupted gameplay")

-- The door locks before the interior loads. The shop takes the screen
-- on the next frame, just as observed at interior 402433.
world.speed, world.door_lock = 2, 2
tick()
check(not world.cam.exists and on_screen() == "gameplay" and not last_render().on,
	"the native view is already up before the shop director starts")
local switches = #world.render_log
world.scene_cam = 93
tick(60)
world.interior = 402433
tick(5)
check(on_screen() == "mission" and #world.render_log == switches, "no global switch under the shop director")
world.interior, world.door_lock, world.scene_cam = 0, 1, nil
tick(150)

-- At the other entrance the shop already owns the screen. Even when
-- the own-camera probe fails, never turn off the game's script cameras.
local probe = natives["CAMERA::IS_CAM_RENDERING"]
natives["CAMERA::IS_CAM_RENDERING"] = function() error("no read") end
switches = #world.render_log
world.scene_cam, world.interior, world.speed = 95, 293633, 16
tick()
natives["CAMERA::IS_CAM_RENDERING"] = probe
check(not world.cam.exists and world.minimap_cam == nil and #world.render_log == switches,
	"uncertain ownership drops only CineCam's camera and minimap binding")
world.scene_cam, world.interior, world.speed = nil, 0, 20
tick(180)
world.door_lock = 2
tick(15)
world.speed = 0
tick(60)
check(world.cam.rendering, "an already locked car in ordinary traffic keeps its preset")
