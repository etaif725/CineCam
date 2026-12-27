-- Reversal mid-blend
start_driving()
local r

world.driveby = true
tick(60) -- fully in the game view
world.driveby = false
tick(49) -- the 0.8 s return delay ends and the blend back in starts (one tick of slack for clock rounding)
r = last_render()
check(r.on == true, "blend back in started")
tick(18) -- 0.3 s into the 0.6 s blend in
local mid_x, mid_y = world.cam.x, world.cam.y
world.driveby = true
tick(1)
check(world.cam.rendering, "aiming mid-blend keeps the shot on screen and reverses from where it is")
local reverse_jump = math.sqrt((world.cam.x - mid_x) ^ 2 + (world.cam.y - mid_y) ^ 2)
check(reverse_jump < 1.5, string.format("the reverse starts on the shot already showing (%.2f m)", reverse_jump))
world.driveby = false
tick(120)
check(world.cam.rendering, "CineCam view restored after the reversal")
