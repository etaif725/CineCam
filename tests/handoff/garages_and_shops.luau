-- Garages and mod shops: CineCam stands down completely
start_driving()

local function shop_on()
	world.frozen, world.engine, world.speed = true, false, 0
	world.interior, world.door_lock = 12, 2
end
local function shop_off()
	world.frozen, world.engine, world.speed = false, true, 0
	world.interior, world.door_lock = 0, 1
end
check(Config.get("garage_off") == true, "CineCam stands down in garages and shops by default")
check(world.cam.rendering, "CineCam is showing before the shop")
world.engine = false
tick(20)
check(world.cam.rendering, "engine off alone does not count as a mod shop")
world.engine = true
shop_off()
world.interior, world.engine, world.door_lock, world.speed = 12, false, 2, 0
tick(20)
check(not world.cam.rendering, "a stopped car in a shop interior stands CineCam down even if it is not frozen")
shop_off()
tick(120)
check(world.cam.rendering, "CineCam returns after that shop visit")
shop_on()
tick(20)
check(not world.cam.rendering and last_render().on == false, "a mod shop hands the screen back to the game at once")
local probes_before = world.probes
tick(30)
check(world.probes == probes_before, string.format("and nothing probes the world while it stands down (%d probes)", world.probes - probes_before))
shop_off()
tick(120)
check(world.cam.rendering, "CineCam returns after the shop lets the car go")
;(function()
	-- The live booth starts moving before the doors lock. It can temporarily
	-- remove the vehicle while the player is still inside.
	local exposure = vise.joaat("postfx_exposure")
	world.timecycle[exposure] = 0
	Config.set("picture_exposure", .4)
	Config.set("picture_enabled", true)
	Menu.open("home")
	tick(4)
	check(world.timecycle_hold[exposure] ~= nil and next(world.disabled) ~= nil, "Picture and menu input active before entry")
	world.interior, world.speed = 157953, 14
	tick()
	scene_gone("first moving shop frame")
	check(not Menu.is_open() and next(world.disabled) == nil and next(world.enabled) == nil,
		"shop owns controls from the first frame")
	check(world.timecycle_hold[exposure] == nil, "paint preview uses the game's own colors")
	local made, switches = world.cams_made, #world.render_log
	press(0x71)
	press(0x72)
	world.in_vehicle = false
	tick(90)
	check(not Menu.is_open() and world.timecycle_hold[exposure] == nil, "shop stays clear through hotkeys and seat loss")
	world.in_vehicle, world.interior = true, 157954
	tick(60)
	check(world.cams_made == made and #world.render_log == switches, "no new camera during a vehicle swap")
	shop_off()
	tick(120)
	check(world.cam.rendering and world.timecycle_hold[exposure] ~= nil, "original camera and Picture return outside")
	Config.reset("picture_enabled")
	Config.reset("picture_exposure")
end)()
;(function()
	-- A locked, running car settles in the booth, then moves a little
	-- before the garage timer would normally expire.
	world.interior, world.engine, world.door_lock, world.speed = 157953, true, 2, 0
	tick(8)
	local released = not world.cam.exists
	local switches = #world.render_log
	world.speed, world.door_lock = 1.2, 1
	tick(18)
	local midway = not world.cam.exists
	tick(60)
	check(released and midway and not world.cam.exists and #world.render_log == switches,
		"shop preview never reclaims the camera between the shop and garage timers")
	shop_off()
	tick(120)
	check(world.cam.rendering, "one return after leaving the preview interior")
	world.scene_cam = 93
	world.interior, world.door_lock = 157953, 2
	switches = #world.render_log
	tick(15)
	world.door_lock, world.speed = 1, 1.2
	tick(60)
	check(not world.cam.exists and #world.render_log == switches, "a running paint preview keeps its own script camera")
	world.scene_cam = nil
	shop_off()
	tick(180)
end)()
-- Yield at the door, before the car slows to parking speed.
world.interior, world.speed = 21, 9
tick()
scene_gone("first garage frame")
world.speed = 3
for _ = 1, 50 do
	world.car.y += 3 / 60
	tick()
end
check(not world.cam.rendering, "a slow drive into a garage stands CineCam down")
world.speed = 9
tick(40)
check(not world.cam.rendering, "and it stays down while the car is still in the garage")
world.interior, world.speed = 0, 4
tick(90)
check(world.cam.rendering, "driving out of the garage brings CineCam back")
-- A road tunnel can be an interior. Entering it at road speed is not a garage.
world.speed = 20
world.interior = 33
tick(10)
world.speed = 2
tick(90)
check(world.cam.rendering, "a tunnel entered at road speed keeps CineCam in a traffic jam")
world.interior, world.speed, world.door_lock = 72, 14, 2
tick()
scene_gone("moving locked car in a different shop")
shop_off()
tick(120)
world.interior, world.speed = 0, 0
tick(40)
;(function()
	-- Getting into a car that already sits in a shop, with the shop's camera on screen.
	world.in_vehicle = false
	tick(120)
	Config.set("cam_mode", "auto")
	world.interior, world.door_lock, world.speed, world.scene_cam = 157953, 2, 0, 93
	local made, switches = world.cams_made, #world.render_log
	world.in_vehicle = true
	tick(90)
	check(world.cams_made == made and #world.render_log == switches,
		"getting in inside a shop never starts CineCam's camera")
	-- The interior drops out for a moment and comes back as another room.
	world.interior = 0
	tick(20)
	world.interior, world.speed, world.door_lock = 157954, 13, 1
	tick(90)
	check(world.cams_made == made and #world.render_log == switches,
		"a short interior dropout and a new room keep CineCam down")
	-- Leaving: the shop's exit shot is still on screen.
	shop_off()
	tick(1000)
	check(world.cams_made == made and #world.render_log == switches, "the shop's exit shot plays out")
	world.scene_cam = nil
	tick(180)
	check(world.cam.rendering, "CineCam returns once the exit shot ends")
	-- With the camera switched off, a shop visit touches nothing.
	press(0x72)
	tick(180)
	switches = #world.render_log
	world.interior, world.door_lock, world.speed, world.scene_cam = 157953, 2, 0, 93
	tick(90)
	world.scene_cam = nil
	shop_off()
	tick(120)
	check(#world.render_log == switches, "a shop visit with CineCam off leaves the game's cameras alone")
	press(0x72)
	tick(120)
end)()
Config.set("garage_off", false)
shop_on()
tick(30)
check(world.cam.rendering, "the menu switch keeps CineCam on in the shop")
shop_off()
tick(40)
Config.reset("garage_off")
