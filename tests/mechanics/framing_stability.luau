-- The game may advance the vehicle, camera rotation and camera position
-- on different ticks. Compare with the car actually on screen.
start_driving("auto")
world.skip_hud, world.pop_oracle = true, true
Config.set("cam_framing_only", true)
Config.set("cam_distance", 4)
Config.set("cam_fov", 64)
local seen, lens = {}, {}
local function coords() return seen.x, seen.y, 30 end
natives["ENTITY::GET_ENTITY_COORDS"] = coords
natives["ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS"] = coords
natives["ENTITY::GET_ENTITY_FORWARD_VECTOR"] = function() return seen.fx, seen.fy, 0 end
natives["CAMERA::GET_GAMEPLAY_CAM_COORD"] = function() return lens.x, lens.y, 32 end
natives["CAMERA::GET_GAMEPLAY_CAM_ROT"] = function() return -.15, .02, lens.yaw end
local function point(yaw, distance)
	return world.car.x + math.sin(yaw)*distance + math.cos(yaw)*.45,
		world.car.y - math.cos(yaw)*distance + math.sin(yaw)*.45
end
world.car.z, world.speed = 30, 36
for _, fps in {30, 60, 120} do
	DT, world.frame_time = 1/fps, 1/fps
	for _, direction in {-1, 1} do
		local position, angle = 0, 0
		for i = 1, 130 do
			local yaw = math.rad((180 + direction*(i-65)*60/fps + 180)%360 - 180)
			world.fwd.x, world.fwd.y = -math.sin(yaw), math.cos(yaw)
			world.car.x += world.fwd.x * world.speed * DT
			world.car.y += world.fwd.y * world.speed * DT
			if i ~= 42 and i ~= 65 then
				seen.x, seen.y = world.car.x, world.car.y
				seen.fx, seen.fy = world.fwd.x, world.fwd.y
			end
			if i ~= 65 and i ~= 83 and i ~= 112 then lens.x, lens.y = point(yaw, 6) end
			if i ~= 65 and i ~= 83 and i ~= 96 then lens.yaw = yaw end
			tick()
			local x, y = point(yaw, 4)
			if i >= 30 then
				position = math.max(position, math.sqrt((world.cam.x-x)^2 + (world.cam.y-y)^2))
				angle = math.max(angle, math.abs((world.cam.yaw-math.deg(yaw)+180)%360-180))
			end
		end
		check(position < .04 and angle < .1, string.format("%d FPS turn %d: worst %.3f m, %.2f deg", fps, direction, position, angle))
	end
end
-- Short framing distances on a tall body must not put the near plane
-- inside the mesh. Only horizontal depth is allowed to change.
world.speed, world.veh_handle = 0, "FRAMETALLCAR0001"
world.fwd.x, world.fwd.y, seen.fx, seen.fy = 0, 1, 0, 1
world.bbox = {-1.3,-3.2,-.6,1.3,3,2.3}
Config.set("cam_distance", 1.2)
world.near_clip = .6
reset_pop()
for i = 0, 180 do
	lens.yaw = math.rad(i * 2)
	lens.x, lens.y = point(lens.yaw, 6)
	tick()
	local c = world.cam
	local side = (c.x-world.car.x)*math.cos(lens.yaw) + (c.y-world.car.y)*math.sin(lens.yaw)
	assert(math.abs(side-.45)<.001 and c.z==32 and math.abs(c.pitch-math.deg(-.15))<.001)
	assert(math.abs((c.yaw-i*2+180)%360-180)<.001, "native orbit must pass through")
end
check(world.pop_count == 0 and world.near_clip == .05, "close orbit avoids body and near-plane clipping: " .. pop_report())
check(Config.get("cam_distance")==1.2 and world.lod_sets==0, "no preset or LOD edits")
