-- Enter vehicle, hotkey mode
Config.set("cam_mode", "hotkey")
Config.set("drunk_enabled", false)

world.in_vehicle = true
tick(10)
check(not world.cam.exists, "hotkey mode does not start the camera by itself")
press(0x72)
check(world.cam.exists and world.cam.rendering, "F3 starts the CineCam view")
local r = last_render()
check(r ~= nil and r.on == true, "user toggle brings the CineCam view back")
tick(60)
local behind = world.cam.y < world.car.y and world.cam.z > world.car.z + 1
check(behind, string.format("camera sits behind and above the car (cam y %.1f, z %.1f)", world.cam.y, world.cam.z))
check(math.abs(Config.get("cam_pitch") - (-6)) < 0.01, "the preset pitch stays on the slider")
check(world.cam.pitch < 0 and world.cam.pitch > -12, string.format("camera pitch fits the car (%.1f deg)", world.cam.pitch))
check(next(world.disabled) == nil, "driving with the menu closed never disables a game control")
check(not world.enabled[0xA987235F] and not world.enabled[0xD2047988], "driving leaves look control ownership to the game")
check(world.minimap_cam == 77, "minimap follows the CineCam camera while it renders")
check(not world.cam.attached and world.coord_calls > 0, "the camera is placed in the world every tick")
check(world.attach_calls == 0, "and it is not attached to the car")
check(world.near_clip ~= nil and world.near_clip <= 0.1, string.format("the near plane stays off the car (%.2f m)", world.near_clip or -1))
check(world.lod[world.veh_handle] == nil or world.lod[world.veh_handle] == world.lod_default, string.format("a wide view leaves the car LOD to the game (%s)", tostring(world.lod[world.veh_handle])))
local lod_sets = world.lod_sets
tick(60)
check(world.lod_sets == lod_sets, string.format("the detail distance is not rewritten every tick (%d sets)", world.lod_sets - lod_sets))
world.lod[world.veh_handle] = world.lod_default
world.lod_mesh[world.veh_handle] = world.lod_default
local lod_sets_reset = world.lod_sets
tick(20)
check(world.lod_mesh[world.veh_handle] == world.lod_default, string.format("a streaming LOD reset stays with the game (%d)", world.lod_mesh[world.veh_handle] or -1))
check(world.lod_sets == lod_sets_reset, string.format("and CineCam does not write the car LOD back (%d)", world.lod_sets - lod_sets_reset))
check(world.stream_focus == nil and world.hd == nil and world.focus_pos == nil, "a close chase shot leaves streaming focus and the HD area to the game")
check(world.stream_frustum == nil or world.stream_frustum[1] == false, "and it leaves the streaming view to the game")
check(world.lod_scale == nil and world.far_draw == false, "and it leaves the LOD scale and far vehicles alone")
check(require("cinecam_camera").streaming() == false, "Camera.streaming stays off")
check(string.find(require("cinecam_camera").status(), "stream game", 1, true) ~= nil, "Debug reports the game streams this shot: " .. require("cinecam_camera").status())
-- A wall just behind the bumper: the camera comes in front of it and rises over the car,
-- never into the wall and never onto the car itself.
world.boxes = { { -30, -2.8, 0, 30, -2.6, 120 } }
tick(40)
check(world.cam.y > world.car.y - 2.6 and cam_clear(), string.format("a wall right behind the car keeps the camera out of the wall (%s)", cam_report()))
check(world.cam.z > world.car.z + world.bbox[6] + 0.5, string.format("and the camera rises over the car instead of sitting on it (%s)", cam_report()))
check(car_in_frame(), string.format("and the car stays in the shot (%s)", cam_report()))
world.boxes = {}
tick(240)
-- After a wall clears, the camera should come back more slowly at speed than when parked.
local function settle_speed(speed: number)
	world.speed = speed
	world.boxes = {}
	tick(80)
end
local function recover_after_wall(speed: number): (number, boolean)
	settle_speed(speed)
	world.boxes = { { -30, world.car.y - 3.4, 0, 30, world.car.y - 3.2, 120 } }
	tick(50)
	local clear_in = cam_clear()
	local x0, y0, z0 = world.cam.x, world.cam.y, world.cam.z
	world.boxes = {}
	tick(40)
	local dx, dy, dz = world.cam.x - x0, world.cam.y - y0, world.cam.z - z0
	return math.sqrt(dx * dx + dy * dy + dz * dz), clear_in
end
local slow_recover, slow_clear = recover_after_wall(0)
local fast_recover, fast_clear = recover_after_wall(32)
check(slow_clear and fast_clear, "the close wall keeps the camera out before it clears")
check(fast_recover < slow_recover - 0.15, string.format("at speed the collision recovery is slower (%.2f m, parked %.2f m)", fast_recover, slow_recover))
tick(80)
check(cam_clear(), string.format("and the camera is clear after the wall is gone (%s)", cam_report()))
-- Closing in, the speed ease must not yank the camera onto the car while the wall is still behind it.
settle_speed(32)
local y0 = world.car.y - 14.0
world.boxes = { { -30, y0 - 0.2, 0, 30, y0, 120 } }
local close_clip = false
for _ = 1, 28 do
	world.boxes[1][2] += 0.28
	world.boxes[1][5] += 0.28
	tick(1)
	close_clip = close_clip or not cam_clear()
end
check(not close_clip and world.car.y - world.cam.y > 2.4, string.format("a closing wall at speed keeps the camera behind the car (%.2f m back)", world.car.y - world.cam.y))
world.boxes = {}
world.speed = 0
tick(80)
