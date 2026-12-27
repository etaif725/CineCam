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
local made = world.object_count
