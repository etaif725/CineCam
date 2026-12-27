-- Combat handoff
start_on_route()
local r

world.gp_yaw = car_yaw_deg()
world.gp_pitch = -5
local chase_x, chase_y, chase_z = world.cam.x, world.cam.y, world.cam.z
local renders = #world.render_log
world.driveby = true
tick(2)
check(world.cam.rendering, "drive-by keeps CineCam on screen while the handoff glides")
local gp = live_gameplay_cam()
local from_chase = math.sqrt((world.cam.x - chase_x) ^ 2 + (world.cam.y - chase_y) ^ 2 + (world.cam.z - chase_z) ^ 2)
check(from_chase < 0.8, string.format("the drive-by handoff starts on the CineCam shot (%.2f m off)", from_chase))
tick(12)
local mid_chase = math.sqrt((world.cam.x - chase_x) ^ 2 + (world.cam.y - chase_y) ^ 2 + (world.cam.z - chase_z) ^ 2)
local mid_gp = math.sqrt((world.cam.x - gp.x) ^ 2 + (world.cam.y - gp.y) ^ 2 + (world.cam.z - gp.z) ^ 2)
check(mid_chase > 0.15 and mid_gp > 0.15, string.format("the drive-by handoff glides toward the game camera (%.2f m from chase, %.2f m from game)", mid_chase, mid_gp))
tick(30)
check(not world.cam.rendering, "drive-by lands on the game view after the blend")
check(string.find(Combat.status(), "game", 1, true) ~= nil, "game view after the blend: " .. Combat.status())
check(world.minimap_cam == nil, "minimap hands back to the game camera in the drive-by view")
tick(30)
check(#shown("arrow") == 0 and #shown("road") == 0, "arrows and the road band hidden in combat")
world.driveby = false
tick(30)
check(not world.cam.rendering, "still in game view during the return delay")
local started = false
for _ = 1, 40 do
	tick()
	if world.cam.rendering then
		started = true
		break
	end
end
r = last_render()
check(started and r.on == true, "blend back in started after the return delay")
gp = gameplay_cam()
local from_gp = math.sqrt((world.cam.x - gp.x) ^ 2 + (world.cam.y - gp.y) ^ 2 + (world.cam.z - gp.z) ^ 2)
check(from_gp < 1.2, string.format("leaving vanilla starts on the game camera (%.2f m off)", from_gp))
local start_y = world.cam.y
tick(12)
check(world.cam.y < start_y - 0.05 and world.cam.y > world.car.y - 7.2,
	string.format("the return glides toward the chase shot (cam y %.2f, started %.2f)", world.cam.y, start_y))
tick(50)
check(world.cam.rendering and world.cam.y < world.car.y - 5, string.format("and lands behind the car (cam y %.1f)", world.cam.y))
check(#shown("arrow") == Config.get("arrow_count") * 2, "arrows back after combat")
