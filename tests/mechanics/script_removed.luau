-- Script removed
start_on_route()

unload_fn("removed")
check(next(world.objects) == nil, "removing the script deletes every object it made")
