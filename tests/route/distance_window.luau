-- Distance window
start_on_route()

Config.set("show_distance", 60)
Config.set("fade_distance", 10)
world.car.y = -30 -- 150 m before the turn
tick(60)
check(track.alpha < 0.01, string.format("hidden outside the window (alpha %.2f)", track.alpha))
world.car.y = 62 -- 58 m before the turn, near the far edge of a 60 m window
tick(60)
check(track.alpha > 0.6, string.format("visible inside the window (alpha %.2f)", track.alpha))
local appear = shown("arrow")
check(#appear == Config.get("arrow_count") * 2, string.format("the row appears complete (%d chevrons)", #appear))
local full = #appear > 0
for _, f in appear do
	full = full and f.o.alpha >= 250
end
check(full, "arrows render in full as they appear, even near the far edge")
world.car.y = 75 -- 45 m before the turn
tick(30)
local closer = shown("arrow")
full = #closer > 0
for _, f in closer do
	full = full and f.o.alpha >= 250
end
check(full and track.alpha > 0.6, "arrows stay in full as the player closes in")
local glowed = #world.lights > 0
for _ = 1, 24 do
	tick()
	glowed = glowed or #world.lights > 0
end
check(glowed, "the animated glow is already running as they appear")
world.car.y = 95 -- 25 m before the turn, still outside the later fade
tick(30)
check(track.alpha > 0.6, string.format("still full before the late fade (alpha %.2f)", track.alpha))
Config.set("hide_distance", 20)
world.car.y = 107 -- 13 m before the turn
tick(60)
check(track.alpha < 0.05, string.format("gone inside the hide distance (alpha %.2f)", track.alpha))
for _, key in { "show_distance", "fade_distance", "hide_distance" } do
	Config.reset(key)
end
world.car.y = 40
tick(60)
