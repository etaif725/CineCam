-- Leave vehicle
start_on_route()
local r

world.in_vehicle = false
tick(40)
check(not world.cam.exists, "camera released after leaving the vehicle")
check(world.lod[world.veh_handle] == nil or world.lod[world.veh_handle] == world.lod_default, "the car's detail distance stays with the game when the view closes")
check(world.stream_focus == nil and world.hd == nil, "streaming focus and the HD area stay with the game when the view closes")
r = last_render()
check(r.on == false, "render handed back to the game")
check(#shown() == 0 and next(world.objects) ~= nil, "every arrow and road piece is hidden, and the objects wait for the next drive")

-- A shop, cutscene, or the game's exit shot can already own the screen.
start_driving()
world.scene_cam = 93
local switches = #world.render_log
world.in_vehicle = false
tick(40)
check(not world.cam.exists, "camera released when another shot already owns the screen")
check(#world.render_log == switches, "leaving does not switch cameras the game already owns")
world.scene_cam = nil

-- The exit animation starts before the ped is fully on foot.
start_driving()
world.leaving = true
world.in_vehicle = false
tick(1)
r = last_render()
check(r ~= nil and r.on == false, "the exit animation already hands the view back")
world.leaving = false
tick(40)
check(not world.cam.exists, "camera released after the exit animation")

local made = world.object_count
