-- Offline harness: a mock `vise` plus a small simulated world, used to drive the real mod files.
-- Run with tests/run.py (bundles the scripts with this file and executes them with luau.exe).
--
-- The mock "game" deliberately reports camera rotation in DEGREES and a HORIZONTAL field of
-- view, so the projection lock has to find a non-default convention.

local passed, failed = 0, 0
local function check(cond: any, what: string)
	if cond then
		passed += 1
		print("PASS  " .. what)
	else
		failed += 1
		print("FAIL  " .. what)
	end
end

local PED = "PED_HANDLE_00001"
local VEH = "VEH_HANDLE_00001"
local ASPECT = 16 / 9
local VW, VH = 1920, 1080

local world = {
	in_vehicle = false,
	car = { x = 0.0, y = 0.0, z = 30.0 },
	fwd = { x = 0.0, y = 1.0, z = 0.0 },
	routes = {} :: { [number]: { { number } } },
	driveby = false,
	keys = {} :: { [number]: boolean },
	prev = {} :: { [number]: boolean },
	cam = { exists = false, rendering = false, x = 0.0, y = 0.0, z = 0.0, pitch = 0.0, yaw = 0.0, fov = 60.0 },
	render_log = {} :: { any },
	slot_violations = 0,
	probes = 0,
	boxes = {} :: { { number } },
	look = 0.0, -- radians of look offset while the gameplay camera follows the car
	gp_yaw = 0.0, -- the gameplay camera's absolute yaw (degrees)
	gp_pitch = -5.0,
	gp_follow = false,
	gp_resets = 0,
	gp_aligns = 0,
	veh_handle = "VEH_HANDLE_00001",
	vtype = "car", -- what IS_THIS_MODEL_A_* reports for the current vehicle
	vclass = 1, -- VEHICLE::GET_VEHICLE_CLASS (1 = sedan)
	big = false, -- VEHICLE::IS_BIG_VEHICLE
	rider = false, -- add a collision box for the player's own body (skipped when the probe ignores the player)
	boat = false, -- PED::IS_PED_IN_ANY_BOAT
	bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }, -- local min xyz, max xyz (a car)
	phone = false, -- MOBILE::_IS_PED_MOBILE_PHONE_ACTIVE
	phone_ui = false, -- vise.gameui.phone.is_open()
	focus = false, -- PLAYER::IS_SPECIAL_ABILITY_ACTIVE
	interactive_focus = false,
	focus_takes_view = false, -- the game's Focus camera takes the screen before ViceCam yields
	ability_button = false,
	ability_meter = 100,
	time_scale = 1,
	aimcam = false, -- CAMERA::IS_AIM_CAM_ACTIVE
	nitro = false, -- VEHICLE::IS_NITROUS_ACTIVE
	cinematic = false, -- CAMERA::IS_CINEMATIC_CAM_RENDERING
	quick_nav = false, -- INPUT_QUICK_NAVIGATION
	loadout = false, -- INPUT_OPEN_WHEEL_MENU
	cutscene = false, -- ANIMSCENE::_IS_CUTSCENE_PLAYING
	fade = nil :: string?, -- "out", "fading_out" or "fading_in" (CAMERA::IS_SCREEN_FADED_OUT and friends)
	scene_cam = nil :: number?, -- a mission's own script camera on screen, over ViceCam's
	scene_calls = 0, -- calls to the scene-only natives
	gas = false, -- PAD vehicle accelerate
	brake = false, -- PAD vehicle brake
	frozen = false, -- ENTITY::_IS_ENTITY_FROZEN
	engine = true, -- VEHICLE::GET_IS_VEHICLE_ENGINE_RUNNING
	speed = 0.0, -- ENTITY::GET_ENTITY_SPEED
	interior = 0, -- INTERIOR::GET_INTERIOR_FROM_ENTITY
	door_lock = 1, -- VEHICLE::GET_VEHICLE_DOOR_LOCK_STATUS (1 = unlocked)
	disabled = {} :: { [number]: boolean }, -- PAD::DISABLE_CONTROL_ACTION this tick
	pads = {} :: { [string]: boolean },
	blur = 0.0, -- last CAMERA::SET_CAM_MOTION_BLUR_STRENGTH
	blur_calls = 0,
	cams_made = 0, -- CAMERA::CREATE_CAMERA_WITH_PARAMS
	logs = {} :: { string },
	warp_plays = 0,
	warp_stops = 0,
	warp_preloads = 0,
	warp_finishes = 0,
	warp_strength = 0.0,
	warp_playing = false,
	warp_hash = 0,
	warp_deny = false, -- play does not make the stack report itself
	warp_cling = false, -- stop leaves the stack on screen, so it has to be forced off
	near_clip = nil :: number?,
	lod = {} :: { [string]: number },
	lod_default = 120,
	lod_sets = 0,
	stream_focus = nil :: string?, -- STREAMING::SET_FOCUS_ENTITY
	hd = nil :: { number }?, -- STREAMING::SET_HD_AREA
	attach_calls = 0,
	coord_calls = 0,
	bad_attach = false,
	entity_types = {} :: { [string]: number },
	ent_bbox = {} :: { [string]: { number } }, -- local bounds of other entities (poles, traffic)
	probe_flags = nil :: number?, -- the flags on the last probe
	axes = {} :: { [string]: number }, -- vise.input.pad_axis (LX, LY, RX, RY; up and right positive)
	look_lr = 0.0, -- the game's mouse look controls
	look_ud = 0.0,
	storage = {} :: { [string]: any },
	menu_json = nil :: string?,
	menu_cmd = nil :: string?,
}

local function car_yaw_deg(): number
	return math.deg(math.atan2(-world.fwd.x, world.fwd.y))
end

-- The game's own gameplay camera. Like the real one, it follows the car only while no script
-- camera renders (or always, with gp_follow). Otherwise it just sits where it is and moves
-- with look input (tests add degrees to gp_yaw), and its pitch can drift.
local function update_gameplay_cam()
	local scripted = world.cam.exists and world.cam.rendering
	if not scripted or world.gp_follow then
		world.gp_yaw = car_yaw_deg() + math.deg(world.look)
	end
end

local function gameplay_cam()
	local yaw = math.rad(world.gp_yaw)
	return {
		x = world.car.x + math.sin(yaw) * 6,
		y = world.car.y - math.cos(yaw) * 6,
		z = world.car.z + 2,
		pitch = world.gp_pitch,
		yaw = world.gp_yaw,
		fov = 50.0,
	}
end

local function final_cam()
	if world.cam.exists and world.cam.rendering then
		local c = world.cam
		if c.attached and c.off ~= nil then
			if world.bad_attach then
				c.x, c.y, c.z = world.car.x, world.car.y, world.car.z
			else
				c.x, c.y, c.z = world.car.x + c.off[1], world.car.y + c.off[2], world.car.z + c.off[3]
			end
		end
		return c
	end
	return gameplay_cam()
end

local function truth_project(px: number, py: number, pz: number): (boolean, number, number)
	local c = final_cam()
	local p, y = math.rad(c.pitch), math.rad(c.yaw)
	local cp, sp, cy, sy = math.cos(p), math.sin(p), math.cos(y), math.sin(y)
	local fx, fy, fz = -sy * cp, cy * cp, sp
	local rx0, ry0, rz0 = cy, sy, 0
	local ux0, uy0, uz0 = sy * sp, -cy * sp, cp
	-- This mock rolls the opposite way to ViceCam's default guess, so the roll check must flip it.
	local r = -math.rad(c.roll or 0)
	local cr, sr = math.cos(r), math.sin(r)
	local rx, ry, rz = rx0 * cr + ux0 * sr, ry0 * cr + uy0 * sr, rz0 * cr + uz0 * sr
	local ux, uy, uz = ux0 * cr - rx0 * sr, uy0 * cr - ry0 * sr, uz0 * cr - rz0 * sr
	local dx, dy, dz = px - c.x, py - c.y, pz - c.z
	local d = dx * fx + dy * fy + dz * fz
	if d < 0.1 then
		return false, 0, 0
	end
	local tx = math.tan(math.rad(c.fov) / 2) -- horizontal FOV
	local ty = tx / ASPECT
	local sx = 0.5 + 0.5 * (dx * rx + dy * ry + dz * rz) / (d * tx)
	local sy_ = 0.5 - 0.5 * (dx * ux + dy * uy + dz * uz) / (d * ty)
	return sx >= 0 and sx <= 1 and sy_ >= 0 and sy_ <= 1, sx, sy_
end

local function route_of(slot: number)
	if slot < 0 or slot > 3 then
		world.slot_violations += 1
		return nil
	end
	return world.routes[slot]
end

local natives = {}
natives["PLAYER::PLAYER_PED_ID"] = function()
	return PED
end
natives["PLAYER::PLAYER_ID"] = function()
	return 0
end
natives["ENTITY::IS_ENTITY_DEAD"] = function()
	return false
end
natives["PED::GET_VEHICLE_PED_IS_USING"] = function()
	return if world.in_vehicle then world.veh_handle else string.rep("\0", 16)
end
natives["PED::IS_PED_IN_ANY_VEHICLE"] = function()
	return world.in_vehicle
end
natives["ENTITY::GET_ENTITY_COORDS"] = function(h)
	local o = world.objects and world.objects[h]
	if o ~= nil then
		return o.x, o.y, o.z
	end
	return world.car.x, world.car.y, world.car.z
end
natives["ENTITY::GET_ENTITY_FORWARD_VECTOR"] = function()
	return world.fwd.x, world.fwd.y, world.fwd.z or 0
end
natives["CAMERA::CREATE_CAMERA_WITH_PARAMS"] = function()
	world.cam.exists = true
	world.cams_made += 1
	return 77
end
natives["CAMERA::DOES_CAM_EXIST"] = function(cam)
	return cam == 77 and world.cam.exists
end
-- What the screen shows: a cutscene, a mission's camera, ViceCam's camera, or the game's own.
local function on_screen(): string
	if world.cutscene then
		return "cutscene"
	elseif world.scene_cam ~= nil then
		return "mission"
	elseif world.focus_takes_view and (world.focus or world.interactive_focus) then
		return "gameplay"
	elseif world.cam.exists and world.cam.rendering then
		return "vicecam"
	elseif world.cinematic then
		return "cinematic"
	end
	return "gameplay"
end
natives["CAMERA::IS_CAM_RENDERING"] = function(cam)
	world.scene_calls += 1
	return cam == 77 and on_screen() == "vicecam"
end
natives["CAMERA::IS_GAMEPLAY_CAM_RENDERING"] = function()
	world.scene_calls += 1
	return on_screen() == "gameplay"
end
natives["CAMERA::_IS_VEHICLE_CAM_RENDERING"] = function()
	world.scene_calls += 1
	return false
end
natives["ANIMSCENE::_IS_CUTSCENE_PLAYING"] = function()
	world.scene_calls += 1
	return world.cutscene
end
natives["CAMERA::IS_SCREEN_FADED_OUT"] = function()
	world.scene_calls += 1
	return world.fade == "out"
end
natives["CAMERA::IS_SCREEN_FADING_OUT"] = function()
	world.scene_calls += 1
	return world.fade == "fading_out"
end
natives["CAMERA::IS_SCREEN_FADING_IN"] = function()
	world.scene_calls += 1
	return world.fade == "fading_in"
end
natives["CAMERA::SET_CAM_ACTIVE"] = function() end
natives["CAMERA::SET_CAM_CONTROLS_MINI_MAP_HEADING"] = function(cam, on)
	world.minimap_cam = if on then cam else nil
end
natives["CAMERA::DESTROY_CAM"] = function()
	world.cam.exists = false
	world.cam.rendering = false
end
natives["CAMERA::RENDER_SCRIPT_CAMS"] = function(on, ease, ms)
	world.cam.rendering = on
	table.insert(world.render_log, { on = on, ease = ease, ms = ms })
end
natives["CAMERA::SET_CAM_COORD"] = function(_, x, y, z)
	world.cam.x, world.cam.y, world.cam.z = x, y, z
	world.cam.attached = false
	world.coord_calls += 1
end
-- An attached camera follows the car: its position is worked out from the car whenever the
-- game reads it. world.bad_attach makes the mock ignore the offset (to test the fallback).
natives["CAMERA::ATTACH_CAM_TO_ENTITY"] = function(cam, ent, ox, oy, oz, relative)
	assert(cam == 77 and ent == world.veh_handle and relative == false, "attached to the player's vehicle at a world-space offset")
	world.cam.attached = true
	world.cam.off = { ox, oy, oz }
	world.cam.x, world.cam.y, world.cam.z = world.car.x + ox, world.car.y + oy, world.car.z + oz
	world.attach_calls += 1
end
natives["CAMERA::DETACH_CAM"] = function()
	world.cam.attached = false
end
natives["ENTITY::GET_ENTITY_TYPE"] = function(h)
	if world.entity_types[h] ~= nil then
		return world.entity_types[h]
	end
	if h == world.veh_handle then
		return 2
	end
	return if h == PED then 1 else 0
end
natives["CAMERA::SET_CAM_ROT"] = function(_, rx, ry, rz)
	world.cam.pitch, world.cam.roll, world.cam.yaw = math.deg(rx), math.deg(ry), math.deg(rz)
end
natives["CAMERA::SET_CAM_NEAR_CLIP"] = function(cam, dist)
	assert(cam == 77, "near clip goes to the ViceCam camera")
	world.near_clip = dist
end
natives["ENTITY::GET_ENTITY_LOD_DIST"] = function(ent)
	return world.lod[ent] or world.lod_default
end
natives["ENTITY::SET_ENTITY_LOD_DIST"] = function(ent, dist)
	world.lod[ent] = dist
	world.lod_sets += 1
end
natives["STREAMING::SET_FOCUS_ENTITY"] = function(ent)
	world.stream_focus = ent
end
natives["STREAMING::CLEAR_FOCUS"] = function()
	world.stream_focus = nil
end
natives["STREAMING::SET_HD_AREA"] = function(x, y, z, radius)
	world.hd = { x, y, z, radius }
end
natives["STREAMING::CLEAR_HD_AREA"] = function()
	world.hd = nil
end
natives["CAMERA::SET_CAM_FOV"] = function(_, fov)
	world.cam.fov = fov
end
natives["CAMERA::GET_FINAL_RENDERED_CAM_COORD"] = function()
	local c = final_cam()
	return c.x, c.y, c.z
end
natives["CAMERA::GET_FINAL_RENDERED_CAM_ROT"] = function()
	local c = final_cam()
	return c.pitch, c.roll or 0, c.yaw -- degrees in this mock
end
natives["CAMERA::GET_FINAL_RENDERED_CAM_FOV"] = function()
	return final_cam().fov
end
natives["CAMERA::GET_GAMEPLAY_CAM_ROT"] = function()
	local c = gameplay_cam()
	return math.rad(c.pitch), 0, math.rad(c.yaw) -- radians, as VISE documents for 1.0.2.1
end
natives["CAMERA::_RESET_GAMEPLAY_CAM_HEADING_AND_PITCH"] = function()
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = -5.0
	world.look = 0
	world.gp_resets += 1
end
natives["CAMERA::_CAM_SET_GAMEPLAY_HEADING_AND_PITCH"] = function(heading, pitch)
	world.gp_yaw = math.deg(heading)
	world.gp_pitch = math.deg(pitch)
	world.gp_aligns += 1
end
natives["CAMERA::IS_AIM_CAM_ACTIVE"] = function()
	return world.aimcam
end
natives["CAMERA::IS_CINEMATIC_CAM_RENDERING"] = function()
	return world.cinematic
end
natives["PAD::GET_CONTROL_NORMAL"] = function(_, control)
	if control == 0x5B9FD4E2 then
		return if world.gas then 1 else 0
	end
	if control == 0xA987235F then
		return world.look_lr -- INPUT_LOOK_LR, the mouse: right positive
	end
	if control == 0xD2047988 then
		return world.look_ud -- INPUT_LOOK_UD: down positive
	end
	if control == 0x6E1F639B then
		return if world.brake then 1 else 0
	end
	if control == 0xDE471B4D then
		return if world.quick_nav then 1 else 0
	end
	if control == 0xAC4BD4F1 then
		return if world.loadout then 1 else 0
	end
	return 0
end
natives["PAD::IS_CONTROL_PRESSED"] = function(_, control)
	if control == 0xCEE12B50 then
		return world.ability_button
	end
	if control == 0xDE471B4D then
		return world.quick_nav
	end
	if control == 0xAC4BD4F1 then
		return world.loadout
	end
	if control == 0x5B9FD4E2 then
		return world.gas
	end
	if control == 0x6E1F639B then
		return world.brake
	end
	return false
end
natives["PAD::DISABLE_CONTROL_ACTION"] = function(_, control)
	world.disabled[control] = true
end
natives["PAD::_DEBOUNCE_CONTROL_ACTION"] = function() end
natives["ENTITY::_IS_ENTITY_FROZEN"] = function()
	return world.frozen
end
natives["VEHICLE::GET_IS_VEHICLE_ENGINE_RUNNING"] = function()
	return world.engine
end
natives["ENTITY::GET_ENTITY_SPEED"] = function()
	return world.speed
end
natives["VEHICLE::IS_VEHICLE_STOPPED"] = function()
	return world.speed <= 0.6
end
natives["VEHICLE::GET_VEHICLE_DOOR_LOCK_STATUS"] = function()
	return world.door_lock
end
natives["INTERIOR::GET_INTERIOR_FROM_ENTITY"] = function()
	return world.interior
end
natives["INTERIOR::IS_VALID_INTERIOR"] = function(interior)
	return interior ~= 0
end
natives["VEHICLE::IS_NITROUS_ACTIVE"] = function(veh)
	assert(veh == world.veh_handle, "nitro is read from the player's vehicle")
	return world.nitro
end
natives["CAMERA::SET_CAM_MOTION_BLUR_STRENGTH"] = function(cam, strength)
	assert(cam == 77, "blur goes to the ViceCam camera")
	world.blur = strength
	world.blur_calls += 1
end
natives["GRAPHICS::_PLAY_ANIMPOSTFX_STACKHASH"] = function(hash)
	world.warp_plays += 1
	world.warp_hash = hash
	if not world.warp_deny then
		world.warp_playing = true
	end
end
natives["GRAPHICS::_SET_ANIMPOSTFX_STRENGTH"] = function(hash, strength)
	world.warp_hash = hash
	world.warp_strength = strength
end
natives["GRAPHICS::_IS_ANIMPOSTFX_STACKHASH_PLAYING"] = function(hash)
	world.warp_hash = hash
	return world.warp_playing
end
natives["GRAPHICS::_STOP_ANIMPOSTFX_STACKHASH"] = function(hash)
	world.warp_stops += 1
	world.warp_hash = hash
	if not world.warp_cling then
		world.warp_playing = false
	end
end
natives["GRAPHICS::_PRELOAD_POSTFX"] = function(hash)
	world.warp_preloads += 1
	world.warp_hash = hash
end
natives["GRAPHICS::ANIMPOSTFX_IS_PRELOADING_BY_STACKHASH"] = function()
	return false
end
natives["GRAPHICS::_FORCE_FINISH_ANIMPOSTFX_STACKHASH"] = function(hash)
	world.warp_finishes += 1
	world.warp_hash = hash
	world.warp_playing = false
end
natives["ENTITY::GET_ENTITY_MODEL"] = function(h)
	local o = world.objects and world.objects[h]
	if o ~= nil then
		return o.model
	end
	return "0x00000000C0FFEE01"
end
for kind, name in { car = "CAR", bike = "BIKE", quad = "QUADBIKE", bicycle = "BICYCLE" } do
	natives["VEHICLE::IS_THIS_MODEL_A_" .. name] = function(model)
		assert(model == "0x00000000C0FFEE01", "model id passed through as u64")
		return world.vtype == kind
	end
end
natives["VEHICLE::GET_VEHICLE_CLASS"] = function(veh)
	assert(veh == world.veh_handle, "vehicle class is read from the player's vehicle")
	return world.vclass
end
natives["VEHICLE::IS_BIG_VEHICLE"] = function(veh)
	assert(veh == world.veh_handle, "big-vehicle check is read from the player's vehicle")
	return world.big
end
natives["PED::IS_PED_IN_ANY_BOAT"] = function()
	return world.boat
end
natives["ENTITY::_GET_ENTITY_LOCAL_BOUNDING_BOX"] = function(h, lo, hi)
	local box = world.ent_bbox[h] or world.bbox
	for i = 1, 3 do
		buffer.writef32(lo, (i - 1) * 4, box[i])
		buffer.writef32(hi, (i - 1) * 4, box[i + 3])
	end
end
natives["MOBILE::_IS_PED_MOBILE_PHONE_ACTIVE"] = function()
	return world.phone
end
natives["PED::IS_PED_RUNNING_MOBILE_PHONE_TASK"] = function()
	return false
end
natives["PLAYER::IS_SPECIAL_ABILITY_ACTIVE"] = function(_, slot)
	assert(slot == 0, "special ability slot")
	return world.focus
end
natives["PLAYER::_IS_PLAYER_INTERACTIVE_FOCUSING"] = function()
	return world.interactive_focus
end
natives["PLAYER::_GET_PLAYER_SPECIAL_ABILITY_METER"] = function(_, slot)
	assert(slot == 0, "special ability meter slot")
	return world.ability_meter
end
natives["MISC::GET_FRAME_TIME"] = function()
	return world.time_scale / 60
end
natives["MISC::_GET_SCRIPT_TIME_SCALE"] = function()
	return world.time_scale
end
natives["MISC::GET_SYSTEM_TIME_STEP"] = function()
	return 1 / 60
end
natives["PED::IS_PED_DOING_DRIVEBY"] = function()
	return world.driveby
end
natives["PLAYER::IS_PLAYER_FREE_AIMING"] = function()
	return false
end
natives["PED::IS_PED_SHOOTING"] = function()
	return false
end
natives["GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD"] = function(x, y, z, bx, by)
	local on, sx, sy = truth_project(x, y, z)
	buffer.writef32(bx, 0, sx)
	buffer.writef32(by, 0, sy)
	return on
end
natives["MAP::IS_WAYPOINT_ACTIVE"] = function()
	return world.routes[0] ~= nil
end
natives["PATH::_HAS_ROUTE_IN_GPS_SLOT"] = function(slot)
	return route_of(slot) ~= nil
end
natives["PATH::_GET_RENDER_ROUTE_IN_GPS_SLOT"] = function(slot)
	return route_of(slot) ~= nil
end
natives["PATH::_GET_POINTS_COUNT_OF_ROUTE_IN_GPS_SLOT"] = function(slot)
	local r = route_of(slot)
	return if r then #r else 0
end
natives["PATH::_GET_POINT_OF_ROUTE_IN_GPS_SLOT"] = function(slot, idx, out)
	local r = route_of(slot)
	assert(type(idx) == "buffer" and type(out) == "buffer", "point read must pass (slot, int*, Vector3*)")
	local i = buffer.readi32(idx, 0)
	if r == nil or i < 0 or i >= #r then
		return false
	end
	local p = r[i + 1]
	buffer.writef32(out, 0, p[1])
	buffer.writef32(out, 4, p[2])
	buffer.writef32(out, 8, p[3])
	return true
end
-- Line-of-sight probes against axis-aligned boxes in `world.boxes` (slab test).
local probe_list = {}
local function segment_box(ax, ay, az, bx, by, bz, box)
	local t0, t1 = 0, 1
	local a, d = { ax, ay, az }, { bx - ax, by - ay, bz - az }
	for i = 1, 3 do
		local lo, hi = box[i], box[i + 3]
		if math.abs(d[i]) < 1e-9 then
			if a[i] < lo or a[i] > hi then
				return nil
			end
		else
			local u, v = (lo - a[i]) / d[i], (hi - a[i]) / d[i]
			if u > v then
				u, v = v, u
			end
			t0, t1 = math.max(t0, u), math.min(t1, v)
			if t0 > t1 then
				return nil
			end
		end
	end
	return t0
end
natives["SHAPETEST::START_SHAPE_TEST_LOS_PROBE"] = function(ax, ay, az, bx, by, bz, flags, ignore)
	world.probes += 1
	assert(type(ignore) == "string" and #ignore == 16, "ignore entity must be a 16-byte handle")
	world.probe_flags = flags
	table.insert(probe_list, { ax, ay, az, bx, by, bz, ignore })
	return #probe_list
end
-- The player's own vehicle as a world box (its local bounds turned to the heading), so probes
-- that cross the car hit it like they do in game.
local function own_box()
	local b, c = world.bbox, world.car
	local fx, fy = world.fwd.x, world.fwd.y
	local len = math.sqrt(fx * fx + fy * fy)
	fx, fy = if len > 1e-6 then fx / len else 0, if len > 1e-6 then fy / len else 1
	local rx, ry = fy, -fx
	local lox, loy, hix, hiy = math.huge, math.huge, -math.huge, -math.huge
	for _, lx in { b[1], b[4] } do
		for _, ly in { b[2], b[5] } do
			local wx, wy = c.x + rx * lx + fx * ly, c.y + ry * lx + fy * ly
			lox, loy, hix, hiy = math.min(lox, wx), math.min(loy, wy), math.max(hix, wx), math.max(hiy, wy)
		end
	end
	return { lox, loy, c.z + b[3], hix, hiy, c.z + b[6], world.veh_handle }
end
-- Everything a probe can hit: world.boxes, the player's vehicle while driving, and the rider.
-- A box's optional 7th field is the entity it belongs to; plain boxes are map geometry.
local function probe_boxes(ignore: string?)
	local boxes = {}
	for _, box in world.boxes do
		if box[7] == nil or box[7] ~= ignore then
			table.insert(boxes, box)
		end
	end
	if world.in_vehicle and ignore ~= world.veh_handle then
		table.insert(boxes, own_box())
	end
	if world.rider and ignore ~= PED then
		local c = world.car
		table.insert(boxes, { c.x - 0.4, c.y - 0.4, c.z + 0.3, c.x + 0.4, c.y + 0.4, c.z + 1.9, PED })
	end
	return boxes
end
natives["SHAPETEST::GET_SHAPE_TEST_RESULT"] = function(handle, hit, out_end, _normal, out_ent)
	local p = probe_list[handle]
	if p == nil then
		return 0
	end
	local best, best_ent = nil, nil
	for _, box in probe_boxes(p[7]) do
		local t = segment_box(p[1], p[2], p[3], p[4], p[5], p[6], box)
		if t ~= nil and (best == nil or t < best) then
			best, best_ent = t, box[7]
		end
	end
	if out_ent ~= nil then
		buffer.writestring(out_ent, 0, best_ent or string.rep("\0", 16))
	end
	buffer.writei32(hit, 0, if best then 1 else 0)
	if best then
		buffer.writef32(out_end, 0, p[1] + (p[4] - p[1]) * best)
		buffer.writef32(out_end, 4, p[2] + (p[5] - p[2]) * best)
		buffer.writef32(out_end, 8, p[3] + (p[6] - p[3]) * best)
	end
	return 2
end

-- Game objects (the arrows and the road band). VISE::_CREATE_OBJECT gives no handle and the
-- object turns up a few ticks later, found by GET_CLOSEST_OBJECT_OF_TYPE. Rotations are
-- radians, R = Rz * Rx * Ry, as on 1.0.2.1.
local OBJ_MODEL = "0x4C45445F43484556"
local OBJ_MIN, OBJ_MAX = { -0.5, -0.55, -0.06 }, { 0.5, 0.55, 0.06 }
world.objects = {} :: { [string]: any }
world.object_count = 0
world.ticks = 0
world.ground_z = 30.0
world.decks = {} :: { { number } } -- { x0, y0, x1, y1, top }: a bridge deck over the road
world.node_shift = { 0.0, 0.0 } -- where the nearest road node sits from the asked point
world.lights = {} :: { { number } }
world.highlight = nil :: { number }?
world.spawn_refuse = false
world.creates = 0
local ZERO_HANDLE = string.rep("\0", 16)

local function obj_matrix(o)
	local cx, sx = math.cos(o.rx), math.sin(o.rx)
	local cy, sy = math.cos(o.ry), math.sin(o.ry)
	local cz, sz = math.cos(o.rz), math.sin(o.rz)
	-- Rz * Rx * Ry
	return {
		{ cz * cy - sz * sx * sy, -sz * cx, cz * sy + sz * sx * cy },
		{ sz * cy + cz * sx * sy, cz * cx, sz * sy - cz * sx * cy },
		{ -cx * sy, sx, cx * cy },
	}
end
local function obj_apply(o, v)
	local m = obj_matrix(o)
	return m[1][1] * v[1] + m[1][2] * v[2] + m[1][3] * v[3],
		m[2][1] * v[1] + m[2][2] * v[2] + m[2][3] * v[3],
		m[3][1] * v[1] + m[3][2] * v[2] + m[3][3] * v[3]
end
-- World centre of an object's box, its face (+Z) and tip (+Y) directions, and its box's
-- lowest and highest world z.
local function obj_frame(o)
	local mx, my, mz = obj_apply(o, { (OBJ_MIN[1] + OBJ_MAX[1]) / 2, (OBJ_MIN[2] + OBJ_MAX[2]) / 2, (OBJ_MIN[3] + OBJ_MAX[3]) / 2 })
	local fx, fy, fz = obj_apply(o, { 0, 0, 1 })
	local tx, ty, tz = obj_apply(o, { 0, 1, 0 })
	local lo, hi = math.huge, -math.huge
	for i = 0, 7 do
		local c = {
			if i % 2 == 1 then OBJ_MAX[1] else OBJ_MIN[1],
			if (i // 2) % 2 == 1 then OBJ_MAX[2] else OBJ_MIN[2],
			if (i // 4) % 2 == 1 then OBJ_MAX[3] else OBJ_MIN[3],
		}
		local _, _, z = obj_apply(o, c)
		lo, hi = math.min(lo, z), math.max(hi, z)
	end
	return { x = o.x + mx, y = o.y + my, z = o.z + mz, fx = fx, fy = fy, fz = fz, tx = tx, ty = ty, tz = tz, bottom = o.z + lo, top = o.z + hi }
end
-- Visible objects: "arrow" stands upright (face level), "road" lies flat (face up).
local function shown(kind: string?)
	local out = {}
	for h, o in world.objects do
		if o.visible and o.alpha > 0 then
			local f = obj_frame(o)
			f.h, f.o = h, o
			if kind == nil or (kind == "arrow" and math.abs(f.fz) < 0.3) or (kind == "road" and f.fz > 0.9) then
				table.insert(out, f)
			end
		end
	end
	return out
end
local function obj(h)
	return world.objects[h]
end

natives["VISE::_CREATE_OBJECT"] = function(model, x, y, z, dynamic)
	assert(type(model) == "string" and string.sub(model, 1, 2) == "0x", "model passed as a u64 hex string")
	assert(dynamic == false, "objects are static")
	assert(math.abs(x) < 32768 and math.abs(y) < 32768 and math.abs(z) < 2700, "spawn inside the allowed range")
	if world.spawn_refuse then
		return 0
	end
	world.creates += 1
	world.object_count += 1
	local h = string.format("OBJ_HANDLE_%05d", world.object_count)
	world.objects[h] = {
		model = model, x = x, y = y, z = z, rx = 0, ry = 0, rz = 0,
		visible = true, alpha = 255, arrive = world.ticks + 3, moves = 0, highlight = false, frozen = false, collision = true,
	}
	return 1
end
natives["OBJECT::GET_CLOSEST_OBJECT_OF_TYPE"] = function(x, y, z, radius, model)
	local best, best_d = ZERO_HANDLE, radius
	for h, o in world.objects do
		local d = math.sqrt((o.x - x) ^ 2 + (o.y - y) ^ 2 + (o.z - z) ^ 2)
		if o.model == model and world.ticks >= o.arrive and d <= best_d then
			best, best_d = h, d
		end
	end
	return best
end
natives["ENTITY::DOES_ENTITY_EXIST"] = function(h)
	return world.objects[h] ~= nil
end
natives["OBJECT::DELETE_OBJECT"] = function(buf)
	assert(type(buf) == "buffer", "DELETE_OBJECT takes the handle by pointer")
	world.objects[buffer.readstring(buf, 0, 16)] = nil
end
natives["ENTITY::FREEZE_ENTITY_POSITION"] = function(h, on)
	obj(h).frozen = on
end
natives["ENTITY::SET_ENTITY_COLLISION"] = function(h, on)
	obj(h).collision = on
end
natives["ENTITY::SET_ENTITY_VISIBLE"] = function(h, on)
	obj(h).visible = on
end
natives["ENTITY::SET_ENTITY_ALPHA"] = function(h, a)
	assert(a >= 0 and a <= 255 and a == math.floor(a), "alpha is an int 0..255")
	obj(h).alpha = a
end
natives["ENTITY::RESET_ENTITY_ALPHA"] = function(h)
	obj(h).alpha = 255
end
natives["ENTITY::SET_ENTITY_COORDS_NO_OFFSET"] = function(h, x, y, z)
	local o = obj(h)
	o.x, o.y, o.z = x, y, z
	o.moves += 1
end
natives["ENTITY::SET_ENTITY_ROTATION"] = function(h, rx, ry, rz, order)
	assert(order == 2, "rotation order 2")
	local o = obj(h)
	o.rx, o.ry, o.rz = rx, ry, rz
end
natives["ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS"] = function(h, ox, oy, oz)
	local o = obj(h)
	local x, y, z = obj_apply(o, { ox, oy, oz })
	return o.x + x, o.y + y, o.z + z
end
natives["GRAPHICS::_SET_HIGHLIGHT_FOR_ENTITY"] = function(h, on, r, g, b)
	assert(world.objects[h] ~= nil, "highlight goes to one of the objects")
	obj(h).highlight = on
	world.highlight = { r, g, b }
	obj(h).emission = world.highlight
	obj(h).highlight_tick = world.ticks
end
natives["GRAPHICS::DRAW_LIGHT_WITH_RANGE"] = function(x, y, z, r, g, b, range, intensity)
	assert(r == math.floor(r) and r >= 0 and r <= 255, "light colour is an int 0..255")
	table.insert(world.lights, { x, y, z, r, g, b, range, intensity })
end
natives["MISC::GET_MODEL_DIMENSIONS"] = function(model, lo, hi)
	if model ~= OBJ_MODEL or next(world.objects) == nil then
		return -- not loaded yet: the outputs stay zero
	end
	for i = 1, 3 do
		buffer.writef32(lo, (i - 1) * 4, OBJ_MIN[i])
		buffer.writef32(hi, (i - 1) * 4, OBJ_MAX[i])
	end
end
-- The ground is a plane at world.ground_z; a deck in world.decks is another surface above it.
natives["MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD"] = function(x, y, z, out_z, out_n)
	local best = nil
	if z >= world.ground_z then
		best = world.ground_z
	end
	for _, d in world.decks do
		if x >= d[1] and x <= d[3] and y >= d[2] and y <= d[4] and z >= d[5] and (best == nil or d[5] > best) then
			best = d[5]
		end
	end
	if best == nil then
		return false
	end
	buffer.writef32(out_z, 0, best)
	buffer.writef32(out_n, 0, 0)
	buffer.writef32(out_n, 4, 0)
	buffer.writef32(out_n, 8, 1)
	return true
end
natives["PATH::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING"] = function(x, y, z, out_pos, out_heading, flags)
	assert(type(out_pos) == "buffer" and type(out_heading) == "buffer" and flags == 1, "(pos, Vector3*, float*, flags)")
	buffer.writef32(out_pos, 0, x + world.node_shift[1])
	buffer.writef32(out_pos, 4, y + world.node_shift[2])
	buffer.writef32(out_pos, 8, world.ground_z)
	buffer.writef32(out_heading, 0, 0)
	return true
end

local tick_fn, hud_fn, unload_fn = nil, nil, nil
local draws = { rects = 0, lines = 0, texts = 0, nan = 0, minx = math.huge, maxx = -math.huge, miny = math.huge, maxy = -math.huge, colors = {} :: { [string]: boolean }, glow_min_r = math.huge, glow_lines = 0, glow_rects = 0, white_lines = 0, red_lines = 0, warm_lines = 0, white_max_y = 0 }

vise = {
	log = function(s)
		local line = tostring(s)
		table.insert(world.logs, line)
		print("  [vise.log] " .. line)
	end,
	joaat = function()
		return 12345
	end,
	mm3_64 = function(name)
		assert(name == "le_led_chevron", "the chevron model")
		return OBJ_MODEL
	end,
	on_tick = function(fn)
		tick_fn = fn
	end,
	on_unload = function(fn)
		unload_fn = fn
	end,
	hot = {
		take = function()
			return nil
		end,
		keep = function() end,
	},
	events = { on = function() end },
	gameui = {
		phone = {
			is_open = function()
				return world.phone_ui
			end,
		},
	},
	menu = {
		sync = function(json)
			world.menu_json = json
			return true
		end,
		poll_cmd = function()
			return world.menu_cmd
		end,
	},
	storage = {
		get = function(k)
			return world.storage[k]
		end,
		set = function(k, v)
			world.storage[k] = v
			return true
		end,
	},
	native = {
		available = function()
			return true
		end,
		handle_valid = function(h)
			return type(h) == "string" and #h == 16 and h ~= string.rep("\0", 16)
		end,
		call = function(name, sig, ...)
			local fn = natives[name]
			if fn == nil then
				error("mock: unknown native " .. name)
			end
			return fn(...)
		end,
	},
	input = {
		is_key_down = function(vk)
			return world.keys[vk] == true
		end,
		just_pressed = function(vk)
			return world.keys[vk] == true and not world.prev[vk]
		end,
		pad_is_down = function(name)
			return world.pads[name] == true
		end,
		pad_just_pressed = function()
			return false
		end,
		pad_axis = function(name)
			return world.axes[name] or 0
		end,
	},
	ui = {
		on_hud = function(fn)
			hud_fn = fn
		end,
		viewport_size = function()
			return VW, VH
		end,
		measure_text = function(s)
			return #s * 7, 14
		end,
		load_font = function()
			return nil -- no font files offline: the menu falls back to the default font
		end,
		draw_rect_outline = function() end,
		draw_rect = function(x, y, w, h, r, g, b, a)
			if x ~= x or y ~= y or w ~= w or h ~= h then
				draws.nan += 1
			end
			draws.rects += 1
			draws.minx = math.min(draws.minx, x)
			draws.maxx = math.max(draws.maxx, x + w)
			draws.miny = math.min(draws.miny, y)
			draws.maxy = math.max(draws.maxy, y + h)
			if type(a) == "number" and a > 0.01 and type(w) == "number" and w >= 8 and type(h) == "number" and h >= 4 and h <= 24 then
				draws.glow_rects += 1
				local nearest_x = math.clamp(VW / 2, x, x + w)
				local nearest_y = math.clamp(VH / 2, y, y + h)
				draws.glow_min_r = math.min(draws.glow_min_r, math.sqrt((nearest_x - VW / 2) ^ 2 + (nearest_y - VH / 2) ^ 2))
				if type(r) == "number" then
					draws.colors[string.format("%.1f,%.1f,%.1f", r, g, b)] = true
				end
			end
		end,
		draw_line = function(x1, y1, x2, y2, r, g, b, a, t)
			for _, v in { x1, y1, x2, y2, a, t } do
				if v ~= v then
					draws.nan += 1
				end
			end
			draws.lines += 1
			if type(t) == "number" and t >= 8 then
				-- Thick lines are the nitro glow: note how close any of it comes to the screen centre.
				for _, p in { { x1, y1 }, { x2, y2 }, { (x1 + x2) / 2, (y1 + y2) / 2 } } do
					draws.glow_min_r = math.min(draws.glow_min_r, math.sqrt((p[1] - VW / 2) ^ 2 + (p[2] - VH / 2) ^ 2))
				end
				draws.glow_lines += 1
			end
			if type(r) == "number" then
				draws.colors[string.format("%.1f,%.1f,%.1f", r, g, b)] = true
				if r >= 0.99 and g >= 0.99 and b >= 0.99 then
					draws.white_lines += 1
					draws.white_max_y = math.max(draws.white_max_y, y1, y2)
				elseif r > 0.8 and g < 0.25 and b < 0.2 then
					draws.red_lines += 1
				elseif r > 0.9 and g > 0.15 and g < 0.95 and b < 0.4 then
					draws.warm_lines += 1
				end
			end
		end,
		draw_text = function()
			draws.texts += 1
		end,
	},
}

local function reset_draws()
	draws.rects, draws.lines, draws.texts = 0, 0, 0
	table.clear(draws.colors)
	draws.glow_min_r, draws.glow_lines, draws.glow_rects = math.huge, 0, 0
	draws.white_lines, draws.red_lines, draws.warm_lines, draws.white_max_y = 0, 0, 0, 0
	draws.minx, draws.maxx, draws.miny, draws.maxy = math.huge, -math.huge, math.huge, -math.huge
end

local DT = 1 / 60
local function tick(n: number?)
	for _ = 1, n or 1 do
		update_gameplay_cam()
		table.clear(world.disabled)
		table.clear(world.lights)
		world.ticks += 1
		tick_fn(DT)
		reset_draws()
		hud_fn()
		table.clear(world.prev)
		for k, v in world.keys do
			world.prev[k] = v
		end
	end
end

local function press(vk: number)
	world.keys[vk] = true
	tick()
	world.keys[vk] = nil
	tick()
end

local function last_render()
	return world.render_log[#world.render_log]
end

-- Route helpers: an L-shaped route north 120 m, then left (west) 120 m, a point every 8 m.
local function l_route(z: number, turn_left: boolean)
	local pts = {}
	for i = 0, 15 do
		table.insert(pts, { 0, i * 8, z })
	end
	for i = 1, 15 do
		table.insert(pts, { (if turn_left then -1 else 1) * i * 8, 120, z })
	end
	return pts
end

-- Collision scenes ----------------------------------------------------------------------------

-- The middle of the car's body: what a shot is framed around.
local function car_focus(): (number, number, number)
	return world.car.x, world.car.y, world.car.z + world.bbox[6] * 0.6
end

-- The car's middle on screen, inside the frame with a margin. Also the screen spot.
local function car_in_frame(margin: number?): (boolean, number, number)
	local fx, fy, fz = car_focus()
	local _, sx, sy = truth_project(fx, fy, fz)
	local m = margin or 0.06
	local c = final_cam()
	local ahead = (fx - c.x) * -math.sin(math.rad(c.yaw)) * math.cos(math.rad(c.pitch))
		+ (fy - c.y) * math.cos(math.rad(c.yaw)) * math.cos(math.rad(c.pitch))
		+ (fz - c.z) * math.sin(math.rad(c.pitch))
	return ahead > 0.1 and sx >= m and sx <= 1 - m and sy >= m and sy <= 1 - m, sx, sy
end

-- Nothing solid (map boxes, not traffic or props) between the camera and the car's middle.
local function car_visible(): boolean
	local fx, fy, fz = car_focus()
	local c = world.cam
	for _, box in world.boxes do
		if box[7] == nil and segment_box(c.x, c.y, c.z, fx, fy, fz, box) ~= nil then
			return false
		end
	end
	return true
end

-- The camera is not inside any box, the player's car included.
local function cam_clear(): boolean
	local c = world.cam
	local boxes = table.clone(world.boxes)
	table.insert(boxes, own_box())
	for _, b in boxes do
		if c.x > b[1] + 0.01 and c.x < b[4] - 0.01 and c.y > b[2] + 0.01 and c.y < b[5] - 0.01 and c.z > b[3] + 0.01 and c.z < b[6] - 0.01 then
			return false
		end
	end
	return true
end

local function cam_report(): string
	local _, sx, sy = car_in_frame()
	return string.format("cam %.1f back, %.1f up, car on screen %.2f, %.2f", world.car.y - world.cam.y, world.cam.z - world.car.z, sx, sy)
end

return function(require)
	local Config = require("vicecam_config")
	local Route = require("vicecam_route")
	local Arrows = require("vicecam_arrows")
	local Raster = require("vicecam_raster")
	local Combat = require("vicecam_combat")
	local Scene = require("vicecam_scene")
	require("vicecam_main")

	print("-- load")
	check(tick_fn ~= nil and hud_fn ~= nil, "entry registered on_tick and on_hud")
	check(Config.get("mission_color") == "#FF69B4" and Config.get("waypoint_color") == "#5AC8FA", "default colors")
	check(Config.get("menu_key").code == 0x21 and Config.get("cam_key").code == 0x22, "Page Up / Page Down defaults")
	check(Config.get("cam_mode") == "auto" and Config.get("arrows_enabled") == false and Config.get("drunk_enabled") == true,
		"saved defaults: Auto mode, arrows off, drunk cam on")
	check(Config.get("cam_distance") == 7.5 and Config.get("cam_fov") == 50 and Config.get("fx_strength") == 1.5,
		"camera defaults match Cinematic chase")
	Config.set("cam_mode", "hotkey")
	Config.set("drunk_enabled", false)

	print("-- on foot")
	world.cutscene = true -- a save opens on a cutscene while the world loads
	world.fade = "fading_in"
	tick(30)
	check(not world.cam.exists, "no camera on foot")
	check(world.scene_calls == 0, string.format("no scene check runs on foot, even in a cutscene (%d calls)", world.scene_calls))
	world.cutscene = false
	world.fade = nil

	print("-- enter vehicle, hotkey mode")
	world.in_vehicle = true
	tick(10)
	check(not world.cam.exists, "hotkey mode does not start the camera by itself")
	press(0x22)
	check(world.cam.exists and world.cam.rendering, "Page Down starts the ViceCam view")
	local r = last_render()
	check(r ~= nil and r.on == true, "user toggle brings the ViceCam view back")
	tick(60)
	local behind = world.cam.y < world.car.y and world.cam.z > world.car.z + 1
	check(behind, string.format("camera sits behind and above the car (cam y %.1f, z %.1f)", world.cam.y, world.cam.z))
	check(math.abs(world.cam.pitch - Config.get("cam_pitch")) < 0.01, "camera pitch follows the setting")
	check(next(world.disabled) == nil, "driving with the menu closed never disables a game control")
	check(world.minimap_cam == 77, "minimap follows the ViceCam camera while it renders")
	check(not world.cam.attached and world.coord_calls > 0, "the camera is placed in the world every tick")
	check(world.attach_calls == 0, "and it is not attached to the car")
	check(world.near_clip ~= nil and world.near_clip <= 0.1, string.format("the near plane stays off the car (%.2f m)", world.near_clip or -1))
	check((world.lod[world.veh_handle] or 0) >= 400, string.format("the car keeps its detailed model on a wide view (%d)", world.lod[world.veh_handle] or 0))
	local lod_sets = world.lod_sets
	tick(60)
	check(world.lod_sets == lod_sets, string.format("the detail distance is not rewritten every tick (%d sets)", world.lod_sets - lod_sets))
	world.lod[world.veh_handle] = world.lod_default
	tick(2)
	check((world.lod[world.veh_handle] or 0) >= 400, string.format("a streaming LOD reset is put back (%d)", world.lod[world.veh_handle] or 0))
	check(world.lod_sets == lod_sets + 1, string.format("and that restore is a single write (%d)", world.lod_sets - lod_sets))
	check(world.stream_focus == world.veh_handle, "streaming stays focused on the car while ViceCam renders")
	check(world.hd ~= nil and world.hd[4] >= 40, "and the HD area stays around the car")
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
		tick(12)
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

	print("-- projection lock")
	tick(240)
	local status = Raster.status()
	check(string.find(status, "locked: rot deg, fov deg horiz", 1, true) ~= nil, "projection locks the mock's convention: " .. status)

	print("-- waypoint route, left turn")
	Config.set("arrows_enabled", true)
	world.routes[0] = l_route(30, true)
	tick(30)
	local state = Route.current()
	check(state.source == "waypoint" and state.slot == 0, "waypoint route read from slot 0: " .. Route.status())
	check(state.turn ~= nil and state.turn.side == "left", "left turn detected")
	if state.turn then
		check(math.abs(state.turn.y - 120) < 6, string.format("turn located at the corner (y %.1f)", state.turn.y))
		check(math.abs(state.turn.angle - 90) < 15, string.format("turn angle about 90 deg (%.1f)", state.turn.angle))
	end
	if state.turn then
		check(math.abs(state.turn.cx) < 1.5 and math.abs(state.turn.cy - 120) < 1.5,
			string.format("the corner is where the approach meets the exit (%.1f, %.1f)", state.turn.cx, state.turn.cy))
	end
	tick(120)
	local arrows_now = shown("arrow")
	check(#arrows_now == Config.get("arrow_count") * 2, string.format("each arrow is two chevrons, standing in the world as objects (%d shown)", #arrows_now))
	check(world.object_count <= 32, string.format("the object pool stays capped (%d made)", world.object_count))
	local all_frozen = true
	for _, o in world.objects do
		all_frozen = all_frozen and o.frozen and not o.collision
	end
	check(all_frozen, "objects are frozen and have no collision")
	local function glowing(kind: string, primary: number, secondary: number, weak: number): boolean
		local visible = shown(kind)
		for _, f in visible do
			local rgb = f.o.emission
			if not f.o.highlight or f.o.highlight_tick ~= world.ticks or not rgb
				or rgb[primary] < 12 or rgb[secondary] < 2 or rgb[secondary] > rgb[primary] * 0.6
				or rgb[weak] >= 1 then
				return false
			end
		end
		return #visible > 0
	end
	local function check_turn_lights(label: string, r: number, g: number, b: number)
		-- Follow two complete sweeps. Each light must be in front of a shown
		-- chevron, outside its neighbours' centres, and move in tip order.
		local tint_ok, local_only, steady, ordered = true, true, true, true
		local last, visited = nil, 0
		local dimmest, brightest = math.huge, 0
		local initial = world.highlight or {}
		for _ = 1, 144 do
			tick()
			local row = Arrows.state().row
			local base = world.highlight
			for i = 1, 3 do
				steady = steady and base ~= nil and initial[i] ~= nil and math.abs(base[i] - initial[i]) < 0.01
			end
			ordered = ordered and #world.lights <= 1
			for _, lamp in world.lights do
				tint_ok = tint_ok and lamp[4] == r and lamp[5] == g and lamp[6] == b
				local_only = local_only and lamp[3] - lamp[7] > world.ground_z + 0.2
				local active = nil
				for i, slot in row.slots do
					local dx, dy, dz = lamp[1] - slot.x, lamp[2] - slot.y, lamp[3] - slot.z
					if dx * dx + dy * dy + dz * dz < lamp[7] ^ 2 then
						local_only = local_only and active == nil and slot.h ~= nil and obj(slot.h).visible
							and math.abs(dx * row.fy - dy * row.fx) < 0.001 and math.abs(dz) < 0.001
							and dx * row.fx + dy * row.fy > 0
						active = i
					end
				end
				local_only = local_only and active ~= nil
				if active and active ~= last then
					ordered = ordered and (not last or active == last % #row.slots + 1)
					last, visited = active, visited + 1
				end
				dimmest = math.min(dimmest, lamp[8])
				brightest = math.max(brightest, lamp[8])
			end
		end
		check(ordered and visited >= Config.get("arrow_count") * 4, label .. ": one pulse visits each chevron in order")
		check(tint_ok and dimmest < brightest * 0.25 and brightest <= 10,
			string.format("%s: a soft coloured pulse fades between chevrons (%.2f to %.2f)", label, dimmest, brightest))
		check(steady and local_only, label .. ": the pulse lands on one visible face and leaves the road highlight steady")
		local rgb = world.highlight or { 0, 0, 0 }
		for _, kind in { "arrow", "road" } do
			local lit = if b > r then glowing(kind, 3, 2, 1) else glowing(kind, 1, 3, 2)
			check(lit, string.format("%s: every %s chevron has a saturated HDR highlight (%.2f, %.2f, %.2f)",
				label, kind, rgb[1], rgb[2], rgb[3]))
		end
	end
	check_turn_lights("waypoint blue", 90, 200, 250)
	Config.set("glow", 0)
	local dark = true
	for _ = 1, 72 do
		tick()
		dark = dark and #world.lights == 0
	end
	check(dark and glowing("arrow", 3, 2, 1), "Glow off removes every face light but keeps the coloured chevrons")
	Config.reset("glow")
	local rows, work = Raster.fill_stats()
	check(rows == 0 and work == 0 and draws.rects == 0, "the arrows draw nothing on the overlay")
	check(world.slot_violations == 0, "no GPS slot outside 0..3 was touched")

	print("-- your waypoint wins over a mission route")
	world.routes[2] = l_route(30, false)
	tick(30)
	state = Route.current()
	check(state.source == "waypoint" and state.slot == 0, "a mission route in slot 2 does not take over your waypoint: " .. Route.status())
	check(state.turn ~= nil and state.turn.side == "left", "the arrows stay on your waypoint's left turn")
	local waypoint = world.routes[0]
	world.routes[0] = nil -- no waypoint set
	tick(30)
	state = Route.current()
	check(state.source == "mission" and state.slot == 2, "without a waypoint the mission route is used: " .. Route.status())
	check(state.turn ~= nil and state.turn.side == "right", "right turn on the mission route")
	tick(150) -- let the replacement row finish its startup flicker
	check_turn_lights("mission pink", 255, 105, 180)

	print("-- a mission slot the car is nowhere near is left over, not a route")
	local stale = l_route(30, true)
	for _, p in stale do
		p[1] += 600
	end
	world.routes[1] = stale
	tick(30)
	state = Route.current()
	check(state.source == "mission" and state.slot == 2, "a left-over route in slot 1 does not hide the live one in slot 2: " .. Route.status())
	world.routes[2] = nil
	tick(180)
	state = Route.current()
	check(state.source == nil, "with only a left-over mission route there is no route: " .. Route.status())
	check(string.find(Route.status(), "slot 1", 1, true) ~= nil, "the status says which slot was ignored: " .. Route.status())
	check(#shown("arrow") == 0 and not Arrows.state().active, "and no arrows: " .. Arrows.status())
	world.routes[1] = nil

	print("-- final GPS approach")
	do
		local straight = { { 0, 0, 30 }, { 0, 100, 30 }, { 0, 100, 30 } }
		world.routes[0] = straight
		tick(60)
		local blue = Config.color("waypoint_color")
		check(glowing("road", 3, 2, 1),
			"the end of the visible band is not a destination")
		world.car.y = 52
		tick(60)
		local mid = Route.current().color
		check(mid[1] > blue[1] + 0.2 and mid[1] < 0.8 and mid[3] > 0.3 and mid[3] < 0.7,
			"waypoint blue blends gradually towards red")
		-- A previous turn can still be fading out when the GPS changes slots.
		-- Its pulse is separate from the retired lamp at the endpoint (0, 100).
		local function no_sign()
			for _, lamp in world.lights do
				if math.abs(lamp[1]) < 1 and math.abs(lamp[2] - 100) < 1 then
					return false
				end
			end
			return draws.lines == 0 and draws.rects == 0 and draws.texts == 0
		end
		check(no_sign() and #shown("road") > 0, "waypoint approach keeps chevrons without a STOP overlay or endpoint light")
		world.car.y = 20
		tick(45)
		local smooth_red, prev_red = true, Route.current().color[1]
		local prev_emission = world.highlight[1]
		for _ = 1, 54 do
			world.car.y += 1.2 -- 72 m/s, from 80 m to 15.2 m remaining
			tick()
			local red = Route.current().color[1]
			smooth_red = smooth_red and red >= prev_red - 0.001 and red - prev_red < 0.04
			local emission = world.highlight[1]
			smooth_red = smooth_red and emission >= prev_emission - 0.001 and emission - prev_emission < 4
			prev_emission = emission
			prev_red = red
		end
		check(smooth_red, "at speed the red fade advances between GPS refreshes without jumps")
		check(no_sign() and #shown("road") > 0 and world.highlight[1] > 12 and world.highlight[3] < 0.1,
			"the final road pieces are red before the car runs out of band")
		for _ = 1, 7 do
			world.car.y += 1.2
			tick()
		end
		check(#shown("road") > 0, "the final pieces keep fading when no more can be laid")
		for _ = 1, 10 do
			world.car.y += 1.2
			tick()
		end
		check(no_sign() and #shown() == 0 and Route.current().source == nil,
			"a GPS slot left active after arrival leaves no chevrons behind")
		world.car.y = 93
		tick(60)
		check(#shown() == 0 and Route.current().source == nil, "backing up does not resurrect a completed waypoint")
		world.routes[0] = nil
		tick(20)
		world.routes[0] = straight
		world.fwd.x, world.fwd.y = 0.6, 0.8
		tick(45)
		check(#shown("road") > 0, "a short diagonal approach still has a final road chevron")
		world.fwd.x, world.fwd.y = 0, 1
		world.car.y = 52
		world.routes[0] = { { 0, 0, 30 }, { 0, 100, 30 }, { 0, 0, 0 } }
		tick(75)
		check(glowing("road", 3, 2, 1), "invalid GPS tail cannot trigger arrival")
		local capped = table.create(401, { 0, 100, 30 })
		capped[1], capped[401] = { 0, 0, 30 }, { 0, 500, 30 }
		world.routes[0] = capped
		tick(20)
		check(Route.current().remaining == math.huge, "the 400-point read cap is not a destination")
		world.routes[0] = { { 0, 0, 30 }, { 0, 200, 30 }, { 8, 200, 30 }, { 8, 80, 30 } }
		tick(20)
		check(Route.current().remaining > 200 and glowing("road", 3, 2, 1), "passing near the destination on a loop stays blue")
		world.routes[0], world.routes[2] = nil, straight
		world.car.y = 85
		tick(90)
		check(no_sign() and #shown("road") > 0 and Arrows.color()[3] < 0.1, "mission approach keeps red chevrons without an overlay or endpoint light")
		Config.set("road_enabled", false)
		tick(2)
		check(no_sign() and #shown("road") == 0, "turn arrows alone add no endpoint sign")
		Config.set("arrows_enabled", false)
		tick()
		check(Route.current().source == nil, "both GPS switches off clear guidance immediately")
		Config.set("road_enabled", true)
		tick(20)
		check(no_sign() and #shown("road") > 0, "road band alone keeps the final chevrons")
		Config.set("arrows_enabled", true)
		world.cutscene = true
		tick()
		check(#shown() == 0 and no_sign(), "the final chevrons disappear on the first cutscene frame")
		world.cutscene = false
		tick(150)
		check(#shown("road") > 0 and no_sign(), "only the road chevrons return with gameplay")
		-- The mission disappears a few metres early. Another GPS slot passes right
		-- through the car, but was never the destination on the minimap.
		world.routes[3] = { { 0, 85, 30 }, { 0, 200, 30 }, { 100, 200, 30 } }
		world.routes[2] = nil
		tick(120)
		check(#shown() == 0 and Route.current().source == nil,
			"mission completion clears the road instead of switching to another nearby slot")
		world.routes[3][1] = { 0, 90, 30 }
		world.routes[3][3] = { 101, 201, 30 }
		tick(60)
		check(#shown() == 0, "a refreshed start and slight endpoint jitter do not revive stale arrows")
		world.routes[3] = { { 0, 85, 30 }, { 0, 200, 30 }, { -100, 200, 30 } }
		tick(120)
		check(Route.current().slot == 3 and #shown("road") > 0 and #shown("arrow") > 0,
			"a new mission destination in the same slot restores guidance")
		world.routes[3] = nil
		tick(20)
		check(#shown() == 0, "clearing a route removes standing arrows without the missed-turn delay")
		world.routes[0] = straight
		world.routes[1] = { { 0, 85, 30 }, { 0, 210, 30 } }
		tick(40)
		check(Route.current().slot == 0 and #shown("road") > 0, "the waypoint owns the approach before arrival")
		world.routes[0] = nil
		tick(45)
		check(Route.current().source == nil and #shown() == 0, "early waypoint auto-clear never falls through to a stale mission")
		world.routes[0] = straight
		tick(40)
		check(Route.current().slot == 0 and #shown("road") > 0, "setting the same waypoint again starts a new trip")
		world.car.y = 100
		world.routes[0] = nil
		tick()
		check(#shown() == 0 and Route.current().source == nil,
			"the exact waypoint arrival frame clears all GPS visuals")
		tick(120)
		check(#shown() == 0 and Route.current().source == nil, "a nearby mission slot cannot take over after waypoint arrival")
		world.routes[1] = nil
		tick(20)
		world.car.y = 85
		world.routes[1] = straight
		tick(50)
		world.car.y = 100
		tick(45)
		check(#shown() == 0 and Route.current().source == nil,
			"a mission left active at its endpoint stays finished")
		world.routes[1] = nil
		world.car.y = 0
		Arrows.reset()
	end

	world.routes[0] = waypoint
	tick(30)
	check(Route.current().source == "waypoint", "back to the waypoint")

	print("-- combat handoff")
	local renders = #world.render_log
	world.driveby = true
	tick(2)
	r = last_render()
	check(#world.render_log > renders and r.on == false and math.abs(r.ms - 600) < 1, "drive-by eases out to the game view over 600 ms")
	tick(45)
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
	local gp = gameplay_cam()
	local from_gp = math.sqrt((world.cam.x - gp.x) ^ 2 + (world.cam.y - gp.y) ^ 2 + (world.cam.z - gp.z) ^ 2)
	check(from_gp < 1.2, string.format("leaving vanilla starts on the game camera (%.2f m off)", from_gp))
	local start_y = world.cam.y
	tick(12)
	check(world.cam.y < start_y - 0.05 and world.cam.y > world.car.y - 7.2,
		string.format("the return glides toward the chase shot (cam y %.2f, started %.2f)", world.cam.y, start_y))
	tick(50)
	check(world.cam.rendering and world.cam.y < world.car.y - 5, string.format("and lands behind the car (cam y %.1f)", world.cam.y))
	check(#shown("arrow") == Config.get("arrow_count") * 2, "arrows back after combat")

	print("-- cutscenes and scripted scenes: ViceCam stands down completely")
	local function scene_gone(label: string)
		check(not world.cam.rendering and not world.cam.exists, label .. ": the ViceCam camera is gone")
		check(#shown("arrow") == 0 and #shown("road") == 0, label .. ": arrows and the road band vanish at once")
		check(draws.lines == 0 and draws.rects == 0, label .. ": nothing is drawn on the overlay")
	end
	local function arrows_back(): boolean
		return #shown("arrow") == Config.get("arrow_count") * 2
	end
	check(world.cam.rendering and arrows_back(), "ViceCam and the arrows are showing before the cutscene")
	renders = #world.render_log
	world.cutscene = true
	tick(1)
	r = last_render()
	check(#world.render_log == renders + 1 and r.on == false and r.ms == 0, "a cutscene cuts straight to the game's view")
	scene_gone("cutscene")
	check(string.find(Scene.status(), "cutscene", 1, true) ~= nil, "the Debug page names the cutscene: " .. Scene.status())
	tick(120)
	check(#world.render_log == renders + 1 and not world.cam.exists, "the camera is not made again while the cutscene plays")
	scene_gone("still in the cutscene")
	world.cutscene = false
	tick(30)
	check(not world.cam.rendering, "ViceCam waits a moment after the cutscene in case another shot follows")
	tick(60)
	r = last_render()
	check(world.cam.rendering and r.on == true, "then the driving camera eases back")
	tick(90)
	check(arrows_back(), "and the arrows return")

	renders = #world.render_log
	world.scene_cam = 91
	tick(1)
	scene_gone("mission camera")
	tick(120)
	check(#world.render_log == renders, "ViceCam never switches script cameras off under a mission's own camera")
	world.scene_cam = nil
	tick(90)
	check(world.cam.rendering and last_render().on == true, "ViceCam comes back once the mission camera lets go")
	tick(90)

	-- ViceCam switched off: a mission camera still hides the arrows and the road band.
	press(0x22)
	tick(240) -- past the handoff grace, and the toast is gone
	check(not world.cam.rendering and arrows_back(), string.format("ViceCam off by its key, the arrows still show (%d arrows, %s)", #shown("arrow"), Scene.status()))
	world.scene_cam = 91
	tick(2)
	scene_gone("mission camera with ViceCam off")
	world.scene_cam = nil
	tick(90)
	check(arrows_back() and not world.cam.rendering, "the arrows return and ViceCam stays off as it was")
	press(0x22)
	tick(240)
	check(world.cam.rendering, "ViceCam turns back on by its key")

	world.fade = "fading_out"
	tick(2)
	scene_gone("fade to black")
	world.fade = "out"
	tick(60)
	world.fade = "fading_in"
	tick(90)
	check(not world.cam.rendering, "ViceCam stays off while the screen fades back in")
	world.fade = nil
	tick(90)
	check(world.cam.rendering and string.find(Scene.status(), "clear", 1, true) ~= nil, "and comes back after the fade: " .. Scene.status())
	tick(90)
	check(arrows_back(), "arrows back after the scenes")

	print("-- reversal mid-blend")
	world.driveby = true
	tick(60) -- fully in the game view
	world.driveby = false
	tick(49) -- the 0.8 s return delay ends and the blend back in starts (one tick of slack for clock rounding)
	r = last_render()
	check(r.on == true, "blend back in started")
	tick(18) -- 0.3 s into the 0.6 s blend in
	world.driveby = true
	tick(1)
	r = last_render()
	check(r.on == false and r.ms < 450 and r.ms > 150, string.format("aiming mid-blend reverses from where it is (%d ms ease)", r.ms))
	world.driveby = false
	tick(120)
	check(world.cam.rendering, "ViceCam view restored after the reversal")

	print("-- reverse flip")
	local yaw_forward = world.cam.yaw
	for _ = 1, 36 do
		world.car.y -= 4 / 60
		tick()
	end
	local early = math.abs(((world.cam.yaw - yaw_forward + 180) % 360) - 180)
	check(early < 25, string.format("a short reverse does not whip the camera around (%.0f deg)", early))
	for _ = 1, 240 do
		world.car.y -= 4 / 60
		tick()
	end
	local turned = math.abs(((world.cam.yaw - yaw_forward + 180) % 360) - 180)
	check(turned > 150, string.format("camera swings to the front while reversing (%.0f deg)", turned))
	world.gas = true
	for _ = 1, 90 do
		world.car.y += 6 / 60
		tick()
	end
	turned = math.abs(((world.cam.yaw - yaw_forward + 180) % 360) - 180)
	check(turned < 40, string.format("gas eases the camera back behind the car (%.0f deg)", turned))
	world.gas = false
	for _ = 1, 120 do
		world.car.y += 6 / 60
		tick()
	end
	turned = math.abs(((world.cam.yaw - yaw_forward + 180) % 360) - 180)
	check(turned < 20, string.format("camera returns behind when driving forward (%.0f deg)", turned))

	print("-- reverse yields to look, and gas restores chase")
	local function yaw_off_car(): number
		return ((world.cam.yaw - car_yaw_deg() + 180) % 360) - 180
	end
	local function settle_chase()
		world.fwd.x, world.fwd.y = 0, 1
		world.gp_yaw = car_yaw_deg()
		world.gp_pitch = -5
		world.gas, world.brake = false, false
		world.look_lr, world.look_ud = 0, 0
		world.axes.RX, world.axes.RY = 0, 0
		for _ = 1, 90 do
			world.car.y += 8 / 60
			tick()
		end
	end
	settle_chase()
	-- Hold a look, then reverse. The reverse shot must not steal that view.
	for _ = 1, 20 do
		world.gp_yaw += 4.5
		world.look_lr = 1
		world.axes.RX = 1
		tick()
	end
	tick(8)
	local held_look = yaw_off_car()
	check(math.abs(held_look) > 70, string.format("look is held before reverse (%.0f deg)", held_look))
	world.look_lr, world.axes.RX = 0, 0
	-- Two seconds of reverse, while that look is still coming home. The reverse shot must wait.
	for _ = 1, 120 do
		world.car.y -= 4 / 60
		tick()
	end
	check(math.abs(yaw_off_car()) < 50, string.format("reverse does not steal a held look (%.0f deg, was %.0f)", yaw_off_car(), held_look))
	settle_chase()
	for i = 1, 150 do
		world.car.y -= 4 / 60
		world.axes.RX = 1
		world.look_lr = 1
		world.gp_yaw += 3
		tick()
	end
	world.axes.RX, world.look_lr = 0, 0
	check(math.abs(yaw_off_car()) < 150, string.format("holding look keeps reverse from taking the shot (%.0f deg)", yaw_off_car()))
	-- Hidden camera swings 180 while reversing, with no look input. That is the game, not the player.
	settle_chase()
	for i = 1, 240 do
		world.car.y -= 4 / 60
		world.gp_yaw = car_yaw_deg() + math.min(180, i * 3)
		tick()
	end
	local reverse_off = math.abs(yaw_off_car())
	check(reverse_off > 150, string.format("a game reverse swing still leaves the reverse shot (%.0f deg)", reverse_off))
	world.gas = true
	local worst_gas, prev_yaw = 0.0, world.cam.yaw
	for i = 1, 90 do
		world.car.y += 6 / 60
		world.gp_yaw = car_yaw_deg() + math.max(0, 180 - i * 4)
		tick()
		worst_gas = math.max(worst_gas, math.abs(((world.cam.yaw - prev_yaw + 180) % 360) - 180))
		prev_yaw = world.cam.yaw
	end
	check(math.abs(yaw_off_car()) < 20, string.format("gas restores chase after a game reverse swing (%.0f deg)", yaw_off_car()))
	check(worst_gas < 12, string.format("gas does not whip the camera after reverse (%.1f deg step)", worst_gas))
	world.gas = false
	-- Look while reversing, then gas. The shot comes home without wrapping around.
	settle_chase()
	for _ = 1, 180 do
		world.car.y -= 4 / 60
		tick()
	end
	world.axes.RX = 1
	for _ = 1, 24 do
		world.car.y -= 4 / 60
		world.gp_yaw += 3
		tick()
	end
	world.axes.RX = 0
	local looked_rev = yaw_off_car()
	check(math.abs(looked_rev) < 160, string.format("look still moves the reverse shot (%.0f deg)", looked_rev))
	world.gas = true
	worst_gas, prev_yaw = 0.0, world.cam.yaw
	for _ = 1, 20 do
		world.car.y += 6 / 60
		tick()
		worst_gas = math.max(worst_gas, math.abs(((world.cam.yaw - prev_yaw + 180) % 360) - 180))
		prev_yaw = world.cam.yaw
	end
	check(math.abs(yaw_off_car()) > 80, string.format("gas after looking in reverse does not snap to center (%.0f deg, was %.0f)", yaw_off_car(), looked_rev))
	check(worst_gas < 12, string.format("gas after a reverse look does not whip the view (%.1f deg step)", worst_gas))
	for _ = 1, 70 do
		world.car.y += 6 / 60
		tick()
	end
	world.gas = false
	-- Gas while the car is still rolling backward starts the return.
	settle_chase()
	for _ = 1, 180 do
		world.car.y -= 4 / 60
		tick()
	end
	local before_gas = math.abs(yaw_off_car())
	world.gas = true
	for _ = 1, 40 do
		world.car.y -= 2 / 60
		tick()
	end
	check(math.abs(yaw_off_car()) < before_gas - 15, string.format("gas starts the chase return even while still rolling back (%.0f -> %.0f deg)", before_gas, math.abs(yaw_off_car())))
	for _ = 1, 90 do
		world.car.y += 6 / 60
		tick()
	end
	check(math.abs(yaw_off_car()) < 20, string.format("then chase is restored (%.0f deg)", yaw_off_car()))
	world.gas = false
	-- Stick look during reverse still works when the hidden camera is frozen.
	settle_chase()
	for _ = 1, 180 do
		world.car.y -= 4 / 60
		tick()
	end
	local before_stick = yaw_off_car()
	world.axes.RX = 1
	world.look_lr = 1
	for _ = 1, 24 do
		world.car.y -= 4 / 60
		tick()
	end
	world.axes.RX, world.look_lr = 0, 0
	check(math.abs(yaw_off_car() - before_stick) > 20, string.format("stick look still works in reverse (%.0f deg)", yaw_off_car() - before_stick))
	settle_chase()

	print("-- menu")
	press(0x21)
	check(draws.texts > 5, "Page Up opens the menu")
	tick()
	check(world.disabled[0x4CF871D0] == true, "the open menu keeps the phone button from the game")
	check(world.disabled[0x580C4473] == true, "the open menu keeps D-pad Down from the game")
	check(world.disabled[0xF1301666] == true, "the open menu keeps D-pad Right from the headlights")
	check(world.disabled[0xF1E2852C] == true, "the open menu keeps the left stick from steering")
	check(world.disabled[0xD9D0E1C0] == true, "the open menu keeps A from jumping")
	check(world.disabled[0x5B9FD4E2] ~= true, "throttle still reaches the game while the menu is open")
	press(0x0D) -- Camera page
	press(0x28) -- Mode
	press(0x27) -- Right: the mode steps to the other choice
	check(Config.get("cam_mode") == "auto", "menu changes the camera mode")
	press(0x08) -- back to root
	press(0x28) -- Effects
	press(0x28)
	press(0x28) -- Colors
	press(0x0D)
	press(0x27) -- mission color: next preset after Barbie Pink
	check(Config.get("mission_color") == "#5AC8FA", "color preset cycles: " .. tostring(Config.get("mission_color")))
	press(0x28) -- Red channel
	press(0x25) -- Left: red - 5
	check(Config.get("mission_color") == "#55C8FA", "RGB channel edits the hex: " .. tostring(Config.get("mission_color")))
	press(0x08)
	press(0x28)
	press(0x28) -- Hotkeys
	press(0x0D)
	press(0x0D) -- Rebind "Open menu"
	tick(3) -- release stage
	press(0x78) -- F9
	check(Config.get("menu_key").code == 0x78, "menu key rebound to F9")
	tick(40)
	check(world.storage["menu_key"] ~= nil and world.storage["menu_key"].code == 0x78, "rebind saved to storage")
	check(world.storage["mission_color"] == "#55C8FA", "custom color saved to storage")
	press(0x78)
	check(draws.texts <= 2, "F9 now closes the menu")
	tick()
	check(world.disabled[0x4CF871D0] ~= true, "closing the menu gives the phone button back")

	print("-- controller sticks in the menu")
	local function stick_tap(name: string, v: number)
		world.axes[name] = v
		tick()
		world.axes[name] = 0
		tick()
	end
	press(0x78) -- open
	stick_tap("LY", -1) -- left stick down: Effects
	stick_tap("RY", -1) -- right stick down: Arrows
	press(0x0D)
	local arrows_before = Config.get("arrows_enabled")
	stick_tap("LX", 1)
	check(Config.get("arrows_enabled") ~= arrows_before, "pushing a stick right changes the setting (Arrows > Turn arrows)")
	stick_tap("RX", -1)
	check(Config.get("arrows_enabled") == arrows_before, "and the right stick works the same way")
	stick_tap("LY", -0.5) -- inside the dead zone of the menu: nothing happens
	for _ = 1, 8 do
		stick_tap("LY", -1) -- down to Appear within
	end
	local function hold_steps(v: number): number
		local start = Config.get("show_distance")
		world.axes.LX = v
		tick(60)
		world.axes.LX = 0
		tick()
		local d = Config.get("show_distance") - start
		Config.set("show_distance", start)
		return math.floor(d * 3.28084 / 10 + 0.5) -- 10 ft per step
	end
	local half_steps, full_steps = hold_steps(0.7), hold_steps(1.0)
	check(half_steps >= 8 and half_steps <= 14, string.format("holding the stick repeats like holding the D-pad (%d steps in 1 s)", half_steps))
	check(full_steps > half_steps * 1.5, string.format("a full push repeats faster (%d vs %d steps)", full_steps, half_steps))
	world.axes.LX, world.axes.LY = 0.8, -0.6 -- a diagonal counts as its stronger axis only
	tick()
	world.axes.LX, world.axes.LY = 0, 0
	tick()
	local diag_steps = math.floor((Config.get("show_distance") - 180) * 3.28084 / 10 + 0.5)
	check(diag_steps == 1, string.format("a diagonal moves one way only (%d step on Appear within)", diag_steps))
	Config.reset("show_distance")
	local yaw_menu = world.cam.yaw
	for _ = 1, 30 do
		world.axes.RY = 0.2 -- resting on the right stick while the menu is open
		world.gp_yaw += 3 -- the game turns its hidden camera with that stick
		tick()
	end
	world.axes.RY = 0
	check(math.abs(world.cam.yaw - yaw_menu) < 0.5, string.format("the right stick does not swing the camera while the menu is open (%.2f deg)", world.cam.yaw - yaw_menu))
	press(0x78) -- close
	tick(60)

	local track = Arrows.state()
	-- Lays the L route again and lets a fresh row be picked, placed and faded in.
	local function fresh_row(right: boolean?)
		Arrows.reset()
		world.car.x, world.car.y = 0, 40
		world.fwd.x, world.fwd.y = 0, 1
		world.routes[0] = l_route(30, not right)
		tick(120)
		local row = shown("arrow")
		table.sort(row, function(a, b)
			-- off a northbound approach the row runs east to west into a left turn, west to east into a right one
			return if right then a.x < b.x else a.x > b.x
		end)
		return row
	end
	local function row_mean(row): (number, number)
		local sx, sy = 0, 0
		for _, f in row do
			sx += f.x
			sy += f.y
		end
		return sx / math.max(1, #row), sy / math.max(1, #row)
	end

	print("-- arrows: a row across the far side of the turn, above the cars")
	local row = fresh_row()
	local mx, my = row_mean(row)
	check(#row == 4 and math.abs(my - 124) < 0.1, string.format("the row stands across the far side of the corner (y %.1f, corner at 120), %d chevrons", my, #row))
	check(math.abs(mx - 1.0) < 0.1, string.format("its middle sits on the approach line, a little to the outside of the turn (x %.2f)", mx))
	-- The model's tip is 1.1 m long: an arrow's two chevrons sit 0.6 m apart, arrows 2.1 m apart.
	local function gap_ok(row_list, i: number, sign: number): boolean
		if i == 1 then
			return true
		end
		local want = if i % 2 == 0 then 1.1 * 0.55 else 1.1 * (1.9 - 0.55)
		return math.abs((row_list[i].x - row_list[i - 1].x) * sign - want) < 0.02
	end
	local side_by_side, pointing, facing, above = true, true, true, true
	for i, f in row do
		side_by_side = side_by_side and math.abs(f.y - 124) < 0.05 and gap_ok(row, i, -1)
		pointing = pointing and f.tx < -0.99 -- a left turn: the tips point west
		facing = facing and f.fy < -0.99 -- the faces look back down the approach, at the car
		above = above and math.abs(f.bottom - world.ground_z - 2.6) < 0.05 and math.abs(f.bottom - row[1].bottom) < 1e-3
	end
	check(side_by_side, "two arrows of two nested chevrons each, side by side, right to left into a left turn")
	check(pointing and facing, "tips point into the turn, faces look at the arriving car")
	check(above, string.format("the row is level, above car roofs (bottom %.2f m over the road)", (row[1] and row[1].bottom or 0) - world.ground_z))

	local right_row = fresh_row(true)
	local rmx, rmy = row_mean(right_row)
	local mirrored = #right_row == 4 and math.abs(rmy - 124) < 0.1 and math.abs(rmx + 1.0) < 0.1
	for i, f in right_row do
		mirrored = mirrored and f.tx > 0.99 and f.fy < -0.99 and gap_ok(right_row, i, 1)
	end
	check(mirrored, string.format("a right turn mirrors it: left to right, tips east, middle to the outside (x %.2f)", rmx))

	for _, n in { 1, 3, 4 } do
		Config.set("arrow_count", n)
		local r = fresh_row()
		local rx = row_mean(r)
		local ok = #r == n * 2 and math.abs(rx - 1.0) < 0.05
		for i = 1, #r do
			ok = ok and gap_ok(r, i, -1)
		end
		check(ok, string.format("Arrows %d: %d chevrons in %d pairs, centred the same way (x %.2f)", n, #r, n, rx))
	end
	Config.reset("arrow_count")
	row = fresh_row()

	print("-- arrows: the camera does not move them")
	local before = {}
	for _, f in row do
		before[f.h] = { x = f.o.x, y = f.o.y, z = f.o.z, moves = f.o.moves }
	end
	for i = 1, 120 do
		world.axes.RX = if i < 60 then 1 else -1 -- swing the camera around the car and back
		tick()
	end
	world.axes.RX = 0
	world.cam.fov = 90
	tick(60)
	local still = true
	for h, b in before do
		local o = obj(h)
		still = still and o ~= nil and o.moves == b.moves and o.x == b.x and o.y == b.y and o.z == b.z
	end
	check(still, "looking around never moves or re-places a chevron")

	print("-- arrows: snapped to the road node")
	local mx_plain = mx
	world.node_shift = { 1.2, 0 }
	row = fresh_row()
	mx = row_mean(row)
	check(math.abs(mx - mx_plain - 1.2) < 0.1, string.format("a node 1.2 m off the corner moves the row onto the road (x %.2f -> %.2f)", mx_plain, mx))
	world.node_shift = { 30, 0 }
	row = fresh_row()
	mx = row_mean(row)
	check(math.abs(mx - mx_plain) < 0.1, string.format("a node 30 m away is not trusted (x %.2f)", mx))
	world.node_shift = { 0, 0 }

	print("-- arrows: under a bridge")
	world.decks = { { -8, 100, 8, 140, world.ground_z + 4.5 } } -- underside about 3.5 m up
	row = fresh_row()
	local tops_ok, lowered = #row == 4, false
	for _, f in row do
		tops_ok = tops_ok and f.top <= world.ground_z + 3.5 - 0.4 + 0.01
		lowered = lowered or f.bottom < world.ground_z + 2.55
	end
	check(tops_ok and lowered, string.format("the row drops to stay under the deck (top %.2f m)", (row[1] and row[1].top or 0) - world.ground_z))
	world.decks = { { -8, 100, 8, 140, world.ground_z + 3.4 } } -- underside 2.4 m up: no room
	row = fresh_row()
	check(#row == 0 and string.find(Arrows.status(), "no room under the bridge", 1, true) ~= nil,
		"a deck too low to clear the cars hides the row: " .. Arrows.status())
	world.decks = {}
	fresh_row()

	print("-- stability: route jitter does not reset the arrows")
	local base_route = l_route(30, true)
	local min_alpha, resets = math.huge, 0
	local last_vis = track.vis
	local placed = {}
	for _, f in shown("arrow") do
		placed[f.h] = f.o.moves
	end
	for frame = 1, 240 do
		if frame % 15 == 0 then
			local jittered = {}
			for _, p in base_route do
				table.insert(jittered, { p[1] + (math.random() - 0.5) * 2, p[2] + (math.random() - 0.5) * 2, p[3] })
			end
			world.routes[0] = jittered
		end
		tick()
		min_alpha = math.min(min_alpha, track.alpha)
		if track.vis < last_vis - 0.2 then
			resets += 1
		end
		last_vis = track.vis
	end
	check(resets == 0 and min_alpha > 0.6 * Config.get("arrow_opacity"),
		string.format("arrows hold steady under 1 m route jitter (min alpha %.2f, resets %d)", min_alpha, resets))
	local unmoved, n_placed = true, 0
	for h, moves in placed do
		n_placed += 1
		unmoved = unmoved and obj(h) ~= nil and obj(h).moves == moves
	end
	check(n_placed == 4 and unmoved, string.format("the jitter never moves a placed chevron (%d checked)", n_placed))
	world.routes[0] = base_route

	print("-- stability: a one-refresh glitch does not switch turns")
	local glitch = {}
	for i = 0, 8 do
		table.insert(glitch, { 0, i * 8, 30 })
	end
	for i = 1, 10 do
		table.insert(glitch, { i * 8, 64, 30 }) -- a right turn at y = 64 that is not real
	end
	world.routes[0] = glitch
	tick(15)
	world.routes[0] = base_route
	tick(45)
	check(track.side == "left" and not track.switching and math.abs(track.y - 120) < 4, "glitch ignored, the real left turn stays")

	print("-- distance window")
	Config.set("show_distance", 60)
	Config.set("fade_distance", 10)
	world.car.y = -30 -- 150 m before the turn
	tick(60)
	check(track.alpha < 0.01, string.format("hidden outside the window (alpha %.2f)", track.alpha))
	world.car.y = 75 -- 45 m before the turn
	tick(60)
	check(track.alpha > 0.6, string.format("visible inside the window (alpha %.2f)", track.alpha))
	local appear = shown("arrow")
	check(#appear == Config.get("arrow_count") * 2, string.format("the row appears complete (%d chevrons)", #appear))
	local full = true
	for _, f in appear do
		full = full and f.o.alpha >= 250
	end
	check(full, "arrows render in full as they appear")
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
	check(track.alpha < 0.05, string.format("eased out inside the hide distance (alpha %.2f)", track.alpha))
	for _, key in { "show_distance", "fade_distance", "hide_distance" } do
		Config.reset(key)
	end
	world.car.y = 40
	tick(60)

	print("-- once per turn: pinned in place, gone before the turn")
	local function corner_route(jitter: number)
		local pts = {}
		for i = 0, 25 do
			table.insert(pts, { (math.random() - 0.5) * jitter, i * 8 + (math.random() - 0.5) * jitter, 30 })
		end
		for i = 1, 15 do
			table.insert(pts, { i * 8 + (math.random() - 0.5) * jitter, 200 + (math.random() - 0.5) * jitter, 30 })
		end
		return pts
	end
	world.routes[0] = corner_route(0)
	world.car.x, world.car.y = 0, 100
	world.fwd.x, world.fwd.y = 0, 1
	tick(60)
	local pin_x, pin_y = track.x, track.y
	local max_shift, alpha_far, alpha_near = 0, 0, 0
	local frame = 0
	while world.car.y < 199 do
		frame += 1
		if frame % 15 == 0 then
			world.routes[0] = corner_route(2) -- the route wobbles by up to 1 m every refresh
		end
		world.car.y += 12 / 60
		tick()
		if track.active then
			max_shift = math.max(max_shift, math.sqrt((track.x - pin_x) ^ 2 + (track.y - pin_y) ^ 2))
		end
		local d = 200 - world.car.y
		if d > 40 and d < 60 then
			alpha_far = math.max(alpha_far, track.alpha)
		elseif d <= 15 then
			alpha_near = math.max(alpha_near, track.alpha)
		end
	end
	check(max_shift < 0.001, string.format("arrows stay pinned while the route wobbles (moved %.3f m)", max_shift))
	check(alpha_far > 0.6, string.format("shown on the approach (alpha %.2f)", alpha_far))
	check(alpha_near < 0.02, string.format("gone before the turn: nothing within 15 m of it (max alpha %.3f)", alpha_near))
	local alpha_after = 0
	world.fwd.x, world.fwd.y = 1, 0
	for _ = 1, 120 do
		world.car.x += 12 / 60
		tick()
		alpha_after = math.max(alpha_after, track.alpha)
	end
	world.fwd.x, world.fwd.y = 0, 1
	world.car.x, world.car.y = 0, 150 -- back on the approach, 50 m out
	tick(90)
	alpha_after = math.max(alpha_after, track.alpha)
	check(alpha_after < 0.02, string.format("never shown again during, after, or on a second approach (max alpha %.3f)", alpha_after))
	world.routes[0] = l_route(30, true)
	world.car.x, world.car.y = 0, 40
	Arrows.reset()
	tick(60)

	print("-- road band: the route on the road, the whole way")
	world.fwd.x, world.fwd.y = 0, 1
	require("vicecam_road").reset() -- pieces laid during the jitter tests stay where they were put
	tick(150)
	local function on_l_route(f): boolean
		return (math.abs(f.x) < 0.3 and f.y <= 120.3) or (math.abs(f.y - 120) < 0.3 and f.x <= 0.3)
	end
	local band = shown("road")
	check(#band >= 18 and #band <= 24, string.format("the band lies along the route ahead (%d pieces)", #band))
	local nearest, see_through = math.huge, 0
	for _, f in band do
		nearest = math.min(nearest, f.y - world.car.y)
		if f.o.alpha < 255 then
			see_through += 1
		end
	end
	check(nearest >= 8, string.format("the band starts a few car lengths ahead (%.1f m)", nearest))
	check(Config.get("road_opacity") == 1 and see_through == 0,
		string.format("every settled piece is solid, never dithered (%d see-through)", see_through))
	local flat, along_route, ahead, tips = true, true, true, true
	for _, f in band do
		flat = flat and f.fz > 0.99 and f.bottom >= world.ground_z and f.bottom <= world.ground_z + 0.06
		along_route = along_route and on_l_route(f)
		ahead = ahead and (f.y > world.car.y or f.x < -1.0)
		local north = math.abs(f.x) < 0.3 and f.y < 117
		local west = f.x < -3
		tips = tips and ((north and f.ty > 0.99) or (west and f.tx < -0.99) or not (north or west))
	end
	check(flat, "every piece lies flat on the asphalt, just above it")
	check(along_route and tips, "the pieces follow the route, tips along it")
	check(ahead, "the band starts just ahead of the car")
	check(#world.lights <= Config.get("arrow_count"), "the band adds no lights")

	local laid = {}
	for _, f in band do
		laid[f.h] = { moves = f.o.moves, x = f.o.x, y = f.o.y }
	end
	tick(60) -- four route refreshes of the same route
	local kept = true
	for h, l in laid do
		kept = kept and obj(h) ~= nil and obj(h).moves == l.moves
	end
	check(kept, "route refreshes leave the band where it is")
	for _ = 1, 50 do
		world.car.y += 0.2 -- 10 m forward
		tick()
	end
	local stayed, gone_behind = 0, true
	for _, f in shown("road") do
		local l = laid[f.h]
		if l ~= nil and f.o.moves == l.moves then
			stayed += 1
		end
		gone_behind = gone_behind and (f.y > world.car.y or f.x < -1.0)
	end
	check(stayed >= 15, string.format("driving on keeps the pieces still ahead in place (%d stayed)", stayed))
	check(gone_behind, "pieces the car has passed are picked up")
	-- High speed used to delete the near piece at full brightness, because the band is laid out
	-- every frame and the piece was dropped the moment the car reached it.
	local near_y, near_h = math.huge, nil
	for _, f in shown("road") do
		if f.o.alpha >= 250 and f.y < near_y then
			near_y, near_h = f.y, f.h
		end
	end
	local saved_y = world.car.y
	world.car.y = near_y - 9
	tick()
	local fade_from = if near_h ~= nil and obj(near_h) ~= nil then obj(near_h).alpha else 0
	for _ = 1, 10 do
		world.car.y += 1.2
		tick()
	end
	local still = near_h ~= nil and obj(near_h) ~= nil and obj(near_h).visible
	local fade_mid = if still then obj(near_h).alpha else 0
	check(fade_from >= 200 and still and fade_mid < fade_from - 40,
		string.format("the piece in front fades out instead of popping (alpha %d -> %d, still there %s)", fade_from, fade_mid, tostring(still)))
	world.car.y = saved_y
	tick(5)
	check(#shown("road") >= 18, string.format("and new ones are laid at the far end (%d)", #shown("road")))

	print("-- arrows and road band are separate switches")
	Config.set("arrows_enabled", false)
	tick(60)
	check(#shown("arrow") == 0 and #shown("road") >= 18, "arrows off: the road band stays")
	Config.set("arrows_enabled", true)
	Config.set("road_enabled", false)
	tick(120)
	check(#shown("road") == 0 and #shown("arrow") == 4, string.format("road band off: the arrows stay (%d shown)", #shown("arrow")))
	Config.set("road_enabled", true)
	tick(120)
	check(#shown("road") >= 18 and #shown("arrow") == 4, "both on together")
	for _, f in shown() do
		f.o.highlight = false
	end
	tick()
	check(glowing("road", 3, 2, 1) and glowing("arrow", 3, 2, 1), "a lost highlight returns on the next tick without an alpha change")
	Config.set("arrows_enabled", false)
	Config.set("road_enabled", false)
	tick(30)
	check(#shown() == 0 and Route.current().source == nil, "both off: nothing shown and the route is not read")
	Config.set("arrows_enabled", true)
	Config.set("road_enabled", true)
	world.car.x, world.car.y = 0, 40
	Arrows.reset()
	tick(60)

	print("-- VISE Menu pages")
	check(world.menu_json ~= nil and string.find(world.menu_json, "ViceCam: Camera", 1, true) ~= nil
		and string.find(world.menu_json, "vicecam.arrows", 1, true) ~= nil, "pages published to VISE Menu")
	world.menu_cmd = '{"session":"s1","seq":1,"menu_id":"vicecam.arrows","item_id":"arrows_enabled","type":"toggle","value":false}'
	tick(2)
	check(Config.get("arrows_enabled") == false, "VISE Menu toggle turns the arrows off")
	world.menu_cmd = '{"session":"s1","seq":2,"menu_id":"vicecam.arrows","item_id":"arrows_enabled","type":"toggle","value":true}'
	tick(2)
	local before = Config.get("show_distance")
	world.menu_cmd = '{"session":"s1","seq":3,"menu_id":"vicecam.arrows","item_id":"show_distance.up","type":"action"}'
	tick(30)
	local expected = Config.format("show_distance")
	check(Config.get("show_distance") > before and string.find(world.menu_json, "Appear within: " .. expected, 1, true) ~= nil,
		"VISE Menu '+' steps the value and the label shows " .. expected)
	Config.set("units", "metric")
	tick(30)
	check(string.find(world.menu_json, "Appear within: " .. Config.format("show_distance"), 1, true) ~= nil
		and string.find(Config.format("show_distance"), " m", 1, true) ~= nil, "labels follow the units setting")
	Config.set("units", "imperial")
	Config.reset("show_distance")
	tick(2)

	print("-- look around, recentring and the hidden gameplay camera")
	local function yaw_offset(): number
		return ((world.cam.yaw - car_yaw_deg() + 180) % 360) - 180
	end
	local function drive(ticks: number, turn_deg: number?)
		for _ = 1, ticks do
			if turn_deg then
				local a = math.atan2(-world.fwd.x, world.fwd.y) + math.rad(turn_deg)
				world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
			end
			world.car.x += world.fwd.x * 10 / 60
			world.car.y += world.fwd.y * 10 / 60
			tick()
		end
	end
	drive(30)
	-- Bug 1: the hidden camera stays put while the car turns; ViceCam must stay centred anyway.
	drive(120, 0.75) -- a 90 degree turn over 2 s, no look input
	drive(45) -- the drone's own follow lag settles once the turn ends
	check(math.abs(yaw_offset()) < 4, string.format("stays centred through a turn with no look input (%.1f deg off)", yaw_offset()))
	-- Mouse input orbits the camera.
	for _ = 1, 20 do
		world.gp_yaw += 4.5
		tick()
	end
	tick(10)
	check(math.abs(yaw_offset() - 90) < 8, string.format("mouse movement swings the camera 90 deg (%.0f deg)", yaw_offset()))
	local pitch_before_look = world.cam.pitch
	for _ = 1, 12 do
		world.gp_pitch += 1.0
		tick()
	end
	check(world.cam.pitch > pitch_before_look + 6, string.format("mouse up and down follow the game look (%.1f -> %.1f deg)", pitch_before_look, world.cam.pitch))
	check(next(world.disabled) == nil, "looking around never disables a game control")
	-- When the game camera swings back, ViceCam follows that auto-center.
	for _ = 1, 40 do
		world.gp_yaw += (((car_yaw_deg() - world.gp_yaw + 180) % 360) - 180) * 0.2
		world.gp_pitch += (-5 - world.gp_pitch) * 0.2
		world.car.x += world.fwd.x * 10 / 60
		world.car.y += world.fwd.y * 10 / 60
		tick()
	end
	check(math.abs(yaw_offset()) < 12, string.format("ViceCam follows the game camera auto-center (%.1f deg off)", yaw_offset()))
	-- Let go while driving. The hidden camera is frozen under the script cam, so ViceCam
	-- returns the chase shot itself, the way vanilla does mid-drive.
	for _ = 1, 20 do
		world.gp_yaw += 4.5
		world.gp_pitch += 0.6
		tick()
	end
	tick(10)
	local held_look = yaw_offset()
	drive(40) -- still inside the delay: the look holds
	check(math.abs(yaw_offset() - held_look) < 8, string.format("look holds through the follow delay (%.1f deg, was %.1f)", yaw_offset(), held_look))
	drive(200)
	check(math.abs(yaw_offset()) < 6, string.format("mid-drive the camera centers again (%.1f deg off)", yaw_offset()))
	check(math.abs(world.cam.pitch - Config.get("cam_pitch")) < 4, string.format("and pitch returns to the preset (%.1f deg)", world.cam.pitch))
	-- Gas and reverse must not freeze look. After a glance, the shot still comes home.
	world.fwd.x, world.fwd.y = 0, 1
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = Config.get("cam_pitch")
	drive(30)
	for _ = 1, 20 do
		world.gp_yaw += 4.5
		tick()
	end
	tick(10)
	world.gas = true
	drive(200)
	check(math.abs(yaw_offset()) < 6, string.format("holding gas still lets the camera center (%.1f deg off)", yaw_offset()))
	world.gas = false
	world.gp_yaw = car_yaw_deg()
	for _ = 1, 20 do
		world.gp_yaw += 4.5
		tick()
	end
	tick(10)
	world.brake = true
	for _ = 1, 200 do
		world.car.x -= world.fwd.x * 4 / 60
		world.car.y -= world.fwd.y * 4 / 60
		tick()
	end
	check(math.abs(math.abs(yaw_offset()) - 90) > 40,
		string.format("holding reverse still lets look settle (%.1f deg off)", yaw_offset()))
	world.brake = false
	world.gas = true
	drive(200)
	check(math.abs(yaw_offset()) < 6, string.format("gas after reverse still lets the camera center (%.1f deg off)", yaw_offset()))
	world.gas = false
	-- Hidden camera can twitch while throttle or reverse is held. That is not look input.
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = Config.get("cam_pitch")
	drive(20)
	for _ = 1, 20 do
		world.gp_yaw += 4.5
		world.gp_pitch += 0.4
		tick()
	end
	tick(10)
	local twitched_from = yaw_offset()
	check(math.abs(twitched_from) > 70, string.format("look is held before throttle twitch (%.0f deg)", twitched_from))
	world.gas = true
	for i = 1, 200 do
		world.car.x += world.fwd.x * 10 / 60
		world.car.y += world.fwd.y * 10 / 60
		world.gp_yaw += if i % 2 == 0 then 0.15 else -0.15
		world.gp_pitch += if i % 2 == 0 then 0.08 else -0.08
		tick()
	end
	check(math.abs(yaw_offset()) < 8, string.format("throttle camera twitch does not block centering (%.1f deg off)", yaw_offset()))
	world.gas = false
	world.gp_yaw = car_yaw_deg()
	for _ = 1, 20 do
		world.gp_yaw += 4.5
		tick()
	end
	tick(10)
	world.brake = true
	for i = 1, 200 do
		world.car.x -= world.fwd.x * 4 / 60
		world.car.y -= world.fwd.y * 4 / 60
		world.gp_yaw += if i % 2 == 0 then 0.15 else -0.15
		tick()
	end
	check(math.abs(math.abs(yaw_offset()) - 90) > 40,
		string.format("reverse camera twitch does not block centering (%.1f deg off)", yaw_offset()))
	world.brake = false
	-- After reverse the hidden camera can sit off the car. Look must still come home.
	world.gas = true
	world.gp_yaw = car_yaw_deg()
	drive(40)
	for _ = 1, 20 do
		world.gp_yaw += 4.5
		tick()
	end
	tick(10)
	world.gp_yaw = car_yaw_deg() + 80
	drive(200)
	check(math.abs(yaw_offset()) < 8, string.format("look still centers if the hidden camera stays swung out (%.1f deg off)", yaw_offset()))
	world.gas = false
	world.brake = false
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = -5
	world.fwd.x, world.fwd.y = 0, 1
	world.car.x, world.car.y = 0, 0
	drive(40)
	-- The hidden camera is still swung out. Its late return must not pull the shot off center.
	for _ = 1, 40 do
		world.gp_yaw += (((car_yaw_deg() - world.gp_yaw + 180) % 360) - 180) * 0.2
		world.car.x += world.fwd.x * 10 / 60
		world.car.y += world.fwd.y * 10 / 60
		tick()
	end
	check(math.abs(yaw_offset()) < 6, string.format("a late hidden-camera return leaves the centered shot alone (%.1f deg off)", yaw_offset()))
	-- The hidden camera is left alone while nobody looks around.
	world.gp_pitch = -85
	local resets_idle = world.gp_resets
	drive(60)
	check(world.gp_resets == resets_idle and math.abs(world.gp_pitch + 85) < 0.01,
		"ViceCam never resets the hidden camera while driving")
	-- Drive-by keeps the game camera as the player left it. ViceCam does not reset look.
	world.gp_pitch = -85
	world.gp_yaw = car_yaw_deg() + 140
	world.driveby = true
	tick(1)
	check(math.abs(world.gp_pitch + 85) < 0.01 and math.abs(((world.gp_yaw - car_yaw_deg() - 140 + 180) % 360) - 180) < 1,
		"drive-by keeps the game camera where the player left it")
	local resets = world.gp_resets
	drive(60)
	check(world.gp_resets == resets, "the game camera is left alone while the game has the screen")
	world.driveby = false
	drive(120)
	check(world.cam.rendering, "ViceCam comes back after combat")
	-- A build where the hidden camera does follow the car.
	world.gp_follow = true
	drive(120, -0.75)
	drive(45)
	check(math.abs(yaw_offset()) < 4, string.format("stays centred when the hidden camera follows the car (%.1f deg off)", yaw_offset()))
	world.gp_follow = false
	-- Left and right turns must stay locked behind the car, even if the hidden camera jumps
	-- back toward the car in the middle of the turn.
	local function turn_step_max(turn_deg: number, yank: boolean): (number, number)
		world.fwd.x, world.fwd.y = 0, 1
		world.car.x, world.car.y = 0, 0
		world.gp_yaw = 0
		tick(80)
		drive(40)
		local prev = world.cam.yaw
		local step_max, off_max = 0.0, 0.0
		for i = 1, 120 do
			local a = math.atan2(-world.fwd.x, world.fwd.y) + math.rad(turn_deg)
			world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
			world.car.x += world.fwd.x * 16 / 60
			world.car.y += world.fwd.y * 16 / 60
			if yank and i == 50 then
				world.gp_yaw = car_yaw_deg()
			end
			tick()
			if i > 12 then
				step_max = math.max(step_max, math.abs(((world.cam.yaw - prev + 180) % 360) - 180))
				off_max = math.max(off_max, math.abs(yaw_offset()))
			end
			prev = world.cam.yaw
		end
		return step_max, off_max
	end
	local left_step, left_off = turn_step_max(0.75, false)
	check(left_step < 1.3 and left_off < 26, string.format("a left turn stays smooth behind the car (step %.2f deg, %.1f deg off)", left_step, left_off))
	local right_step, right_off = turn_step_max(-0.75, false)
	check(right_step < 1.3 and right_off < 26, string.format("a right turn stays smooth behind the car (step %.2f deg, %.1f deg off)", right_step, right_off))
	local yank_step, yank_off = turn_step_max(0.75, true)
	check(yank_step < 1.6 and yank_off < left_off + 2, string.format("a hidden-camera snap during a left turn does not swing the shot (step %.2f deg, %.1f deg off)", yank_step, yank_off))
	yank_step, yank_off = turn_step_max(-0.75, true)
	check(yank_step < 1.6 and yank_off < right_off + 2, string.format("a hidden-camera snap during a right turn does not swing the shot (step %.2f deg, %.1f deg off)", yank_step, yank_off))
	-- Keyboard vehicle controls: Off keeps the look, 1.5 s waits longer than Console.
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = Config.get("cam_pitch")
	drive(30)
	for _ = 1, 20 do
		world.gp_yaw += 4.5
		tick()
	end
	tick(10)
	Config.set("cam_autocenter", "off")
	local held_off = yaw_offset()
	drive(200)
	check(math.abs(yaw_offset() - held_off) < 8, string.format("Off keeps the look after you let go (%.1f deg, was %.1f)", yaw_offset(), held_off))
	Config.set("cam_autocenter", "1.5")
	world.gp_yaw = car_yaw_deg()
	drive(40)
	for _ = 1, 20 do
		world.gp_yaw += 4.5
		tick()
	end
	tick(10)
	local held_hold = yaw_offset()
	drive(70) -- 1.17 s, past Console and still inside the 1.5 s hold
	check(math.abs(yaw_offset() - held_hold) < 8, string.format("1.5 s holds the look past the Console delay (%.1f deg, was %.1f)", yaw_offset(), held_hold))
	drive(200)
	check(math.abs(yaw_offset()) < 6, string.format("1.5 s still centers once the hold ends (%.1f deg off)", yaw_offset()))
	Config.set("cam_autocenter", "console")
	world.gp_yaw = car_yaw_deg()
	drive(40)
	for _ = 1, 20 do
		world.gp_yaw += 4.5
		tick()
	end
	tick(10)
	drive(200)
	check(math.abs(yaw_offset()) < 6, string.format("Console still centers after the vanilla delay (%.1f deg off)", yaw_offset()))
	Config.reset("cam_autocenter")
	Config.set("cam_look", false)
	for _ = 1, 20 do
		world.gp_yaw += 4.5
		tick()
	end
	tick(90)
	check(math.abs(yaw_offset()) < 6, "Look around off keeps the camera behind the car")
	Config.reset("cam_look")
	world.fwd.x, world.fwd.y = 0, 1
	world.car.x, world.car.y = 0, 40
	tick(60)

	print("-- loop ramp: arrows fade once the turn starts and do not repeat")
	-- North 60 m, a 270 deg left loop of radius 20 m climbing 6 m, then east over the approach.
	local loop = {}
	for i = 0, 12 do
		table.insert(loop, { 0, i * 5, 30 })
	end
	for i = 1, 54 do
		local a = math.rad(i * 5)
		table.insert(loop, { -20 + 20 * math.cos(a), 60 + 20 * math.sin(a), 30 + 6 * i / 54 })
	end
	for i = 1, 16 do
		table.insert(loop, { -20 + i * 5, 40, 36 })
	end
	world.routes[0] = loop
	world.car.x, world.car.y, world.car.z = 0, -60, 30
	world.fwd.x, world.fwd.y = 0, 1
	tick(30)
	local shown_before = 0
	for _ = 1, 150 do -- drive up to the loop at 12 m/s
		world.car.y += 12 / 60
		tick()
		shown_before = math.max(shown_before, track.alpha)
	end
	check(shown_before > 0.5, string.format("arrows shown before the loop (peak alpha %.2f)", shown_before))
	-- Drive the loop itself.
	local s_into, max_inside, inside_frames = 0, 0, 0
	local done_at: number? = nil
	local path = {}
	for i = 13, 13 + 54 do
		table.insert(path, loop[i])
	end
	for k = 1, #path - 1 do
		local a, b = path[k], path[k + 1]
		local seg = math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
		local steps = math.max(1, math.floor(seg / (12 / 60)))
		for step = 1, steps do
			local t = step / steps
			world.car.x, world.car.y, world.car.z = a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t
			world.fwd.x, world.fwd.y = (b[1] - a[1]) / seg, (b[2] - a[2]) / seg
			s_into += seg / steps
			tick()
			if track.done and done_at == nil then
				done_at = s_into
			end
			if s_into > 15 then
				inside_frames += 1
				max_inside = math.max(max_inside, track.alpha)
			end
		end
	end
	check(done_at ~= nil and (done_at :: number) < 12, string.format("turn marked as begun %.1f m into the loop", done_at or -1))
	check(inside_frames > 100 and max_inside < 0.02,
		string.format("no arrows anywhere inside the loop after the first 15 m (max alpha %.3f over %d frames)", max_inside, inside_frames))
	-- Exit over the approach (the overpass crosses it 6 m higher).
	local max_exit = 0
	for _ = 1, 300 do
		world.car.x += 12 / 60
		world.fwd.x, world.fwd.y = 1, 0
		tick()
		max_exit = math.max(max_exit, track.alpha)
	end
	check(max_exit < 0.05, string.format("no repeat on the exit or over the overpass (max alpha %.2f)", max_exit))
	world.fwd.x, world.fwd.y = 0, 1
	world.car.x, world.car.y, world.car.z = 0, 40, 30
	world.routes[0] = l_route(30, true)
	tick(60)

	print("-- close approach (near-plane clipping)")
	for _ = 1, 140 do
		world.car.y += 0.6
		tick()
		if draws.nan > 0 or draws.minx < 0 or draws.maxy > VH then
			break
		end
	end
	check(draws.nan == 0 and (draws.rects == 0 or (draws.minx >= 0 and draws.maxx <= VW)), "driving through the turn stays clean")

	print("-- raster budget on a close turn")
	local row_cap, work_cap = Raster.budget()
	Arrows.reset()
	Config.set("cam_distance", 4)
	Config.set("cam_height", 1.83)
	Config.set("cam_fov", 80)
	Config.set("arrow_count", 4)
	Config.set("chevron_size", 2)
	Config.set("glow", 2)
	Config.set("hide_distance", 0)
	Config.set("fade_distance", 8)
	world.car.x, world.car.y, world.car.z = 0, 70, 30
	world.fwd.x, world.fwd.y = 0, 1
	world.boxes = { { -1.2, 100, 0, 1.2, 104, 80 } }
	world.routes[0] = l_route(30, true)
	tick(90)
	local peak_rows, peak_work, peak_shown, peak_lights = 0, 0, 0, 0
	for _ = 1, 120 do
		world.car.y += 0.3
		tick()
		local rows, work = Raster.fill_stats()
		peak_rows = math.max(peak_rows, rows)
		peak_work = math.max(peak_work, work)
		peak_shown = math.max(peak_shown, #shown("arrow"))
		peak_lights = math.max(peak_lights, #world.lights)
	end
	check(peak_shown == 8, string.format("close max arrows still show (%d chevrons)", peak_shown))
	check(peak_rows == 0 and peak_work == 0,
		string.format("close max arrows never fill overlay spans (%d/%d rows, %d/%d edge tests)", peak_rows, row_cap, peak_work, work_cap))
	check(peak_lights == 1, string.format("even four pairs share one moving light (%d)", peak_lights))
	check(world.object_count <= 32, string.format("the pool stays capped with the road band on too (%d objects made)", world.object_count))
	check(draws.nan == 0, "close arrows draw no NaN")
	world.boxes = {}
	Config.set("cam_distance", 7.5)
	Config.set("cam_height", 1.9)
	Config.set("cam_pitch", -6)
	Config.set("cam_fov", 50)
	Config.set("cam_smoothing", 2.5)
	Config.set("fx_strength", 1.5)
	Config.set("drift_freedom", 0.85)
	Config.set("arrow_count", 2)
	Config.set("chevron_size", 1)
	Config.set("glow", 1)
	Config.set("hide_distance", 15)
	Config.set("fade_distance", 30)
	Arrows.reset()
	world.car.x, world.car.y, world.car.z = 0, 40, 30
	world.fwd.x, world.fwd.y = 0, 1
	world.routes[0] = l_route(30, true)
	tick(30)

	print("-- gentle curve is not a turn")
	world.car.x, world.car.y = 0, 0
	local curve = {}
	for i = 0, 40 do
		local a = math.rad(30) * i / 40 -- 30 degrees over 200 m
		table.insert(curve, { -math.sin(a) * 380 + 0, math.sin(a) * 0 + i * 5, 30 })
	end
	world.routes[0] = curve
	tick(30)
	check(Route.current().turn == nil, "a 30 degree sweep over 200 m shows no arrows")

	print("-- U-turn")
	local u = {}
	for i = 0, 12 do
		table.insert(u, { 0, i * 8, 30 })
	end
	table.insert(u, { -5, 100, 30 })
	for i = 12, 0, -1 do
		table.insert(u, { -10, i * 8, 30 })
	end
	world.routes[0] = u
	tick(30)
	local ut = Route.current().turn
	check(ut ~= nil and ut.uturn == true and ut.side == "left", "U-turn detected to the left: " .. Arrows.status())
	Arrows.reset()
	tick(120)
	local sign = shown("arrow")
	table.sort(sign, function(a, b)
		return a.x > b.x
	end)
	local n_sign = #sign
	local u_shape = n_sign == 4
	if u_shape then
		local first, last = sign[1], sign[n_sign]
		u_shape = first.tz > 0.3 and last.tz < -0.3 -- rising on the right, falling on the left
			and math.abs(first.bottom - last.bottom) < 0.01
			and math.abs(first.bottom - world.ground_z - 2.6) < 0.05
		for i, f in sign do
			u_shape = u_shape and f.tx < -0.3 and (i == 1 or f.tz < sign[i - 1].tz) -- over to the west, turning down
		end
		u_shape = u_shape and sign[2].bottom > first.bottom + 0.2 and sign[3].bottom > last.bottom + 0.2
		-- every face looks back down the approach, and the sign stands in one upright plane
		local plane = first.x * first.fx + first.y * first.fy
		for _, f in sign do
			u_shape = u_shape and f.fy < -0.9 and math.abs(f.fx - first.fx) < 1e-3 and math.abs(f.fz) < 1e-3
				and math.abs(f.x * first.fx + f.y * first.fy - plane) < 0.01
		end
	end
	check(u_shape, string.format("a U-turn arcs its two arrows over the top, rising then falling to the left (%d chevrons): %s", n_sign, Arrows.status()))
	Config.set("arrow_count", 1)
	tick(5)
	local one = shown("arrow")
	table.sort(one, function(a, b)
		return a.x > b.x
	end)
	check(#one == 2 and one[1].tx < -0.9 and one[2].tx < -0.9 and one[1].tz > 0 and one[2].tz < 0,
		string.format("one arrow on a U-turn sits at the top of the arc, pointing over (%d chevrons)", #one))
	Config.reset("arrow_count")

	print("-- debug page")
	press(0x78) -- F9 opens the menu now
	for _ = 1, 6 do
		press(0x28)
	end
	press(0x0D)
	tick(2)
	check(draws.texts >= 18, string.format("debug page draws its live rows (%d texts)", draws.texts))
	press(0x78)

	print("-- camera presets")
	local Presets = require("vicecam_presets")
	local function cam_distance(): number
		return math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
	end
	Presets.reset_to_default()
	check(Presets.label() == "Cinematic chase", "the defaults are the Cinematic chase preset: " .. Presets.label())
	Presets.cycle(1)
	check(Presets.label() == "High drone" and Config.get("cam_fov") == 70 and Config.format("cam_height") == "30 ft" and Config.get("cam_pitch") == -32, "cycling loads the next built-in: " .. Presets.label())
	Presets.apply("b:street_chase")
	tick(90)
	local d_before = cam_distance()
	Presets.apply("b:high_drone")
	tick(1)
	local d_one = cam_distance()
	tick(120)
	local d_after = cam_distance()
	check(d_one > d_before and d_one < d_before + (d_after - d_before) * 0.3 and math.abs(d_after - 12) < 0.3,
		string.format("switching presets glides (%.1f m -> %.1f m after one frame -> %.1f m)", d_before, d_one, d_after))
	Config.step("cam_distance", 1)
	check(string.find(Presets.label(), "(modified)", 1, true) ~= nil, "a tweak marks the preset modified: " .. Presets.label())
	local ok_ro = Presets.save_active()
	check(not ok_ro, "built-in presets are read-only")
	local ok_new, msg_new = Presets.save_new()
	check(ok_new and Presets.label() == "Custom 1", "save as new: " .. msg_new)
	check(world.storage["camera_preset"] == "u:1" and #world.storage["camera_presets"] == 1, "preset and active choice saved to storage")
	local saved_distance = Config.get("cam_distance")
	Config.set("cam_distance", 5)
	Presets.startup()
	check(Config.get("cam_distance") == saved_distance, "on start the last saved preset is applied over unsaved changes")
	Config.set("cam_fov", 80)
	local ok_ow = Presets.save_active()
	check(ok_ow and world.storage["camera_presets"][1].values.cam_fov == 80 and Presets.label() == "Custom 1", "save overwrites the custom preset")
	Presets.save_new()
	check(Presets.label() == "Custom 2" and #Presets.list() == 10, "a second custom preset joins the list")
	Presets.cycle(1)
	check(Presets.label() == "Coil V15", "cycling wraps from the last custom preset to Coil V15")
	Presets.apply("u:2")
	local ok_del = Presets.delete_active()
	check(ok_del and #Presets.list() == 9 and #world.storage["camera_presets"] == 1, "delete removes the custom preset")
	world.menu_cmd = '{"session":"s1","seq":4,"menu_id":"vicecam.camera","item_id":"preset.next","type":"action"}'
	tick(30)
	check(string.find(world.menu_json, "Preset: " .. Presets.label(), 1, true) ~= nil, "VISE Menu preset row cycles and shows " .. Presets.label())
	world.storage["camera_presets"] = { { id = 1, name = "Mine", values = { cam_distance = 999 } }, { id = "x" }, "junk" }
	Presets.load()
	local mine = Presets.list()[9]
	check(#Presets.list() == 9 and mine.name == "Mine" and mine.values.cam_distance == 20, "bad saved presets are cleaned or dropped")
	Presets.apply("b:rider_close")
	check(Presets.label() == "Rider close" and Config.format("cam_distance") == "10 ft" and Config.format("cam_height") == "5 ft" and Config.get("cam_fov") == 60,
		string.format("Rider close loads right behind the bike (%s, %s)", Config.format("cam_distance"), Config.format("cam_height")))
	Presets.apply("b:rider_far")
	check(Presets.label() == "Rider far" and Config.format("cam_distance") == "18 ft" and Config.format("cam_height") == "7 ft" and Config.get("cam_fov") == 60,
		string.format("Rider far loads further back (%s, %s)", Config.format("cam_distance"), Config.format("cam_height")))
	Presets.reset_to_default()
	check(Presets.label() == "Cinematic chase" and world.storage["camera_preset"] == "b:cinematic", "reset loads Cinematic chase")
	Config.set("cam_height", 40)
	check(Config.format("cam_height") == "30 ft", "height is capped at 30 ft: " .. Config.format("cam_height"))
	for _, p in Presets.list() do
		check(p.values.cam_height <= 30 / 3.28084 + 1e-6, "built-in " .. p.name .. " stays under 30 ft")
	end
	Presets.reset_to_default()
	tick(60)

	print("-- saved settings")
	local Profile = require("vicecam_profile")
	check(Profile.status() == "Nothing saved yet", "nothing saved to begin with")
	Presets.apply("b:street_chase")
	Config.set("cam_fov", 72) -- a tweak on top of the preset
	Config.set("nos_palette", "ice")
	local ok_save = Profile.save()
	check(ok_save and type(world.storage["saved_profile"]) == "table", "Save settings stores a snapshot")
	local held_os = os
	os = nil
	local ok_no_clock = Profile.save()
	os = held_os
	check(ok_no_clock and type(world.storage["saved_profile"]) == "table", "Save settings still works when the clock library is missing")
	-- Then the player keeps playing with things (autosaved as always).
	Presets.apply("b:high_drone")
	Config.set("nos_palette", "street")
	Config.flush(0, true)
	-- A fresh start.
	Config.load()
	check(Profile.startup() == true, "a fresh start loads the saved settings")
	check(Presets.active_key() == "b:street_chase" and Config.get("cam_fov") == 72 and Config.get("nos_palette") == "ice",
		string.format("and comes up exactly as saved, tweaks included (%s, FOV %d, %s)", tostring(Presets.active_key()), Config.get("cam_fov"), Config.get("nos_palette")))
	Config.set("profile_autoload", false)
	Presets.apply("b:high_drone")
	Config.flush(0, true)
	Config.load()
	check(Profile.startup() == false and Presets.active_key() == "b:high_drone", "with Load on start off, ViceCam starts where it left off")
	check(Profile.load() and Config.get("cam_fov") == 72, "Load saved settings now brings them back")
	world.storage["saved_profile"] = { values = { cam_fov = "wide", cam_distance = 999, nonsense = 1 } }
	Profile.load()
	check(Config.get("cam_distance") == 20 and Config.get("cam_fov") == 72, "a damaged save loads what it can and skips the rest")
	check(Profile.clear() and not Profile.exists() and Profile.status() == "Nothing saved yet", "Delete saved settings forgets them")
	-- Saves from before this update hold the old defaults: those move to the new ones.
	Config.flush(0, true)
	world.storage["nos_fov"], world.storage["drunk_intensity"], world.storage["drunk_speed"] = 14, 1.0, 1.3
	Config.load()
	check(Config.get("nos_fov") == 3 and Config.get("drunk_intensity") == 0.5,
		string.format("an old default in the settings file moves to the new one (FOV punch %d, drunk %.1fx)", Config.get("nos_fov"), Config.get("drunk_intensity")))
	check(Config.get("drunk_speed") == 1.3, "a value the player chose is kept")
	Config.set("nos_fov", 8)
	Config.apply_snapshot({ nos_fov = 14, drunk_speed = 1.0 })
	check(Config.get("nos_fov") == 3 and Config.get("drunk_speed") == 0.5, "old defaults in saved settings move to the new ones too")
	Config.reset("nos_fov")
	Config.reset("drunk_intensity")
	Config.reset("drunk_speed")
	Config.flush(0, true)
	Config.reset("profile_autoload")
	Config.reset("nos_palette")
	Presets.reset_to_default()
	tick(120)

	print("-- look behind")
	local function yaw_off(base: number): number
		return math.abs(((world.cam.yaw - base + 180) % 360) - 180)
	end
	for _, key in { "b:coil_v15", "b:high_drone", "b:cinematic", "b:street_chase", "b:low_tight" } do
		Presets.apply(key)
		tick(80)
		local base = world.cam.yaw
		world.pads.RS = true
		tick(1)
		check(yaw_off(base) > 160, string.format("%s cuts to the rear view on RS (%.0f deg)", Presets.label(), yaw_off(base)))
		world.pads.RS = nil
		tick(1)
		check(yaw_off(base) < 15, string.format("%s is back behind the car the moment RS is released (%.0f deg)", Presets.label(), yaw_off(base)))
	end
	Presets.apply("b:cinematic")
	for _ = 1, 40 do
		world.car.y += 14 / 60
		tick()
	end
	local drive_yaw = world.cam.yaw
	world.pads.RS = true
	tick(36)
	check(yaw_off(drive_yaw) > 140, string.format("RS looks behind while driving forward (%.0f deg)", yaw_off(drive_yaw)))
	-- The game rotates its hidden camera BOTH ways. The return can start well
	-- after the release, and every step is small enough to look like mouse input.
	for _, moving in { true, false } do
		local label = if moving then "driving forward" else "parked"
		if not moving then
			tick(90)
		end
		local function rear_tick(yaw: number)
			world.gp_yaw = car_yaw_deg() + yaw
			if moving then
				world.car.y += 12 / 60
			end
			tick()
		end
		world.pads.RS = true
		for i = 1, 36 do
			rear_tick(i * 5)
		end
		check(yaw_off(drive_yaw) > 160, label .. ": the game's own 180 degree swing cannot cancel the RS shot")
		world.pads.RS = nil
		rear_tick(180)
		check(yaw_off(drive_yaw) < 10 and world.cam.y < world.car.y, label .. ": RS release restores chase on the first frame")
		local worst = 0
		for i = 1, 120 do
			rear_tick(math.clamp(180 - (i - 12) * 5, 0, 180))
			worst = math.max(worst, yaw_off(drive_yaw))
		end
		check(worst < 10, string.format("%s: no rear-view rebound after release (worst %.1f deg)", label, worst))
	end
	world.pads.RS = true
	tick(2)
	local front = world.cam.yaw
	world.axes.RX = -1
	for _ = 1, 18 do
		world.gp_yaw += 3
		tick()
	end
	world.axes.RX = 0
	check(yaw_off(front) > 25, string.format("the stick still looks left and right (%.0f deg)", yaw_off(front)))
	local pitched = world.cam.pitch
	world.axes.RY = 0.2 -- the press of RS nudges the stick
	for _ = 1, 30 do
		world.gp_pitch = if world.gp_pitch > -10 then -25 else -5 -- the hidden camera's pitch keeps being reset
		tick()
	end
	check(math.abs(world.cam.pitch - pitched) < 0.3, string.format("the rear view holds steady while RS is held (%.1f -> %.1f deg)", pitched, world.cam.pitch))
	world.axes.RY = 1
	for _ = 1, 16 do
		world.gp_pitch += 1.0
		tick()
	end
	world.axes.RY = 0
	check(world.cam.pitch > pitched + 8, string.format("and the right stick still aims it up and down (%.1f -> %.1f deg)", pitched, world.cam.pitch))
	world.pads.RS = nil
	tick()
	check(yaw_off(drive_yaw) < 10 and math.abs(world.cam.pitch - pitched) < 1, "release clears both rear-view stick offsets")
	world.look_lr = 1
	for _ = 1, 18 do
		world.gp_yaw = car_yaw_deg() + 160
		tick()
	end
	world.look_lr = 0
	check(yaw_off(drive_yaw) > 25, "mouse look works while the hidden camera is still returning")
	world.pads.RS = true
	tick()
	check(yaw_off(drive_yaw) > 160, "a new RS press starts centred even during the last return")
	world.pads.RS = nil
	tick()
	check(yaw_off(drive_yaw) < 10, "a second tap releases immediately")
	for _ = 1, 90 do
		world.car.y += 10 / 60
		tick()
	end
	for _ = 1, 12 do
		world.car.y -= 4 / 60
		tick()
	end
	local back_yaw = world.cam.yaw
	world.pads.RS = true
	for _ = 1, 15 do
		world.car.y -= 4 / 60
		tick()
	end
	check(yaw_off(back_yaw) < 35, string.format("RS does nothing while backing up (%.0f deg)", yaw_off(back_yaw)))
	world.pads.RS = nil
	for _ = 1, 240 do
		world.car.y -= 4 / 60
		tick()
	end
	check(yaw_off(drive_yaw) > 150, "sustained backing still engages automatic reverse after RS")
	tick(90)
	world.pads.RS = true
	tick(3)
	world.pads.RS = nil
	tick()
	check(yaw_off(drive_yaw) < 10, "a parked RS release clears a previous automatic reverse shot")
	world.gas = true
	for _ = 1, 70 do
		world.car.y += 8 / 60
		tick()
	end
	world.gas = false
	world.gp_pitch = -5
	world.gp_yaw = car_yaw_deg()
	Presets.reset_to_default()
	for _ = 1, 40 do
		world.car.y += 0.002
		tick()
	end

	print("-- boats and big vehicles")
	local function behind(): number
		return math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
	end
	world.fwd.x, world.fwd.y = 0, 1
	Presets.apply("b:street_chase")
	tick(120)
	local car_d, car_h = behind(), world.cam.z - world.car.z
	check(math.abs(car_d - 4) < 0.3, string.format("a car keeps the preset framing (%.1f m back, %.1f m up)", car_d, car_h))
	world.bbox = { -4, -20, -2, 4, 20, 8 } -- a 40 m yacht
	world.veh_handle = "BOAT_HANDLE_0001"
	tick(120)
	local boat_d, boat_h = behind(), world.cam.z - world.car.z
	check(boat_d > 20.5 and boat_h > 8, string.format("a yacht is framed from outside its hull (%.1f m back, %.1f m up)", boat_d, boat_h))
	-- A wall between the boat and the camera pulls the camera in front of it.
	world.boxes = { { -30, world.car.y - 13, 0, 30, world.car.y - 12, 120 } }
	tick(30)
	check(behind() < 12.5, string.format("collision pulls the camera in front of a wall (%.1f m back)", behind()))
	world.boxes = {}
	tick(200)
	check(math.abs(behind() - boat_d) < 0.5, string.format("and it eases back out once the way is clear (%.1f m back)", behind()))
	Config.set("cam_collision", false)
	world.boxes = { { -30, world.car.y - 13, 0, 30, world.car.y - 12, 120 } }
	tick(30)
	check(behind() > 20, "Camera collision off leaves the camera where it is")
	world.boxes = {}
	Config.reset("cam_collision")
	tick(200)
	-- A car being overtaken sits between the vehicle and the camera: not a wall.
	world.entity_types["TRAFFIC_CAR_0001"] = 2
	world.boxes = { { -30, world.car.y - 13, 0, 30, world.car.y - 12, 120, "TRAFFIC_CAR_0001" } }
	tick(30)
	check(behind() > 20, string.format("passing traffic does not pull the camera in (%.1f m back)", behind()))
	world.boxes = {}
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "VEH_HANDLE_00001"
	Presets.reset_to_default()
	tick(120)

	print("-- jet ski: the rider sits above the vehicle")
	world.bbox = { -0.6, -1.5, -0.3, 0.6, 1.5, 0.8 }
	world.veh_handle = "JETSKI_HANDLE_01"
	world.boat = true
	world.rider = true
	Presets.apply("b:street_chase")
	tick(150)
	check(math.abs(behind() - 4) < 0.3 and world.cam.z - world.car.z > 1.5,
		string.format("the camera is not pulled into the rider (%.1f m back, %.1f m up)", behind(), world.cam.z - world.car.z))
	local ski_yaw = world.cam.yaw
	for _ = 1, 90 do
		world.car.y -= 2 / 60 -- drifting backwards on the water
		tick()
	end
	check(math.abs(((world.cam.yaw - ski_yaw + 180) % 360) - 180) < 5, "no reverse flip on a jet ski drifting backwards")
	world.rider = false
	world.boat = false
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "VEH_HANDLE_00001"
	Presets.reset_to_default()
	tick(120)

	print("-- collision: every view keeps the car in the shot")
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	local POLE, BUS = "POLE_HANDLE_0001", "BUS_HANDLE_00001"
	world.entity_types[POLE], world.entity_types[BUS] = 3, 2
	world.ent_bbox[POLE] = { -0.15, -0.15, 0, 0.15, 0.15, 6 }
	world.ent_bbox[BUS] = { -1.3, -6, -0.5, 1.3, 6, 3.5 }
	local function wall_at(y0: number, y1: number)
		local c = world.car
		return { c.x - 30, y0, c.z - 5, c.x + 30, y1, c.z + 120 }
	end
	-- Runs one scene: the boxes go up, the camera settles, and `extra` adds checks of its own.
	local function scene(label: string, boxes, extra: ((string) -> ())?)
		world.boxes = boxes
		tick(60)
		local tag = Presets.label() .. ", " .. label
		check(car_in_frame(), string.format("%s: the car stays in the shot (%s)", tag, cam_report()))
		check(cam_clear(), string.format("%s: the camera stays out of everything (%s)", tag, cam_report()))
		if extra ~= nil then
			extra(tag)
		end
		world.boxes = {}
		table.clear(world.decks)
		tick(60)
	end
	for _, p in Presets.list() do
		if p.builtin then
			Presets.apply(p.key)
			tick(120)
			local c = world.car
			local d, h = Config.get("cam_distance"), Config.get("cam_height")
			local top = world.bbox[6]
			local settled_back = c.y - world.cam.y
			scene("wall 6 m behind", { wall_at(c.y - 6.2, c.y - 6.0) }, function(tag)
				check(world.cam.y > c.y - 6.0, string.format("%s: the camera is in front of the wall (%s)", tag, cam_report()))
			end)
			scene("wall at the bumper", { wall_at(c.y - 2.8, c.y - 2.6) }, function(tag)
				check(world.cam.y > c.y - 2.6 and world.cam.z > c.z + top + 0.3, string.format("%s: the camera rises over the car, in front of the wall (%s)", tag, cam_report()))
			end)
			scene("garage ceiling at 2.3 m", { { c.x - 30, c.y - 30, c.z + 2.3, c.x + 30, c.y + 30, c.z + 2.6 } }, function(tag)
				check(world.cam.z < c.z + 2.3 and c.y - world.cam.y > 2.3, string.format("%s: the camera stays under the ceiling, behind the car (%s)", tag, cam_report()))
			end)
			-- A barrier just over the line from the camera to the car: the pivot clears it, the body does not.
			local _, _, fz = car_focus()
			local yb = c.y - (2.6 + math.max(0, d - 2.6) * 0.45)
			local zb = fz + (c.z + h - fz) * ((c.y - yb) / d) + 0.35
			scene("low barrier", { { c.x - 30, yb - 0.3, c.z - 5, c.x + 30, yb, zb } }, function(tag)
				check(car_visible(), string.format("%s: the camera finds a spot where the barrier does not hide the car (%s)", tag, cam_report()))
			end)
			scene("thin pole", { { c.x - 0.15, c.y - d * 0.5 - 0.15, c.z - 5, c.x + 0.15, c.y - d * 0.5 + 0.15, c.z + 15, POLE } }, function(tag)
				check(math.abs(c.y - world.cam.y - settled_back) < 0.3, string.format("%s: a pole does not pull the camera in (%s, %.1f m before)", tag, cam_report(), settled_back))
			end)
			if d >= 7 then
				scene("bus in front of a wall", { { c.x - 1.3, c.y - 5.0, c.z - 0.5, c.x + 1.3, c.y - 3.6, c.z + 4.0, BUS }, wall_at(c.y - 6.2, c.y - 6.0) }, function(tag)
					check(world.cam.y > c.y - 6.0, string.format("%s: the wall behind the bus still counts (%s)", tag, cam_report()))
				end)
			end
			if h < 2.5 then
				table.insert(world.decks, { c.x - 30, c.y - 14, c.x + 30, c.y - 2.5, c.z + h - 0.1 })
				scene("raised ground behind the car", {}, function(tag)
					check(world.cam.z >= c.z + h - 0.1 + 0.25, string.format("%s: the camera stays above the ground (%s)", tag, cam_report()))
				end)
			end
		end
	end
	Presets.apply("b:cinematic")
	tick(120)
	local cine_h = world.cam.z - world.car.z
	do
		local c = world.car
		local _, _, fz = car_focus()
		local yb = c.y - (2.6 + (7.5 - 2.6) * 0.45)
		world.boxes = { { c.x - 30, yb - 0.3, c.z - 5, c.x + 30, yb, fz + (c.z + 1.9 - fz) * ((c.y - yb) / 7.5) + 0.35 } }
		tick(90)
		check(world.cam.z - c.z > cine_h + 0.2, string.format("a low barrier lifts the camera to see the car (%.2f -> %.2f m up)", cine_h, world.cam.z - c.z))
		world.boxes = {}
		tick(300)
		check(math.abs(world.cam.z - c.z - cine_h) < 0.15, string.format("and it settles back down once the barrier is gone (%.2f m up)", world.cam.z - c.z))
	end
	-- A wall close behind can pull the camera into the car. The lens stays outside the body
	-- on every preset, not only the default chase.
	for _, p in Presets.list() do
		if p.builtin then
			Presets.apply(p.key)
			tick(120)
			local c = world.car
			world.boxes = { wall_at(c.y - 3.2, c.y - 3.0) }
			tick(70)
			check(cam_clear(), string.format("%s: a close wall does not push the camera into the car (%s)", p.name, cam_report()))
			check(car_in_frame(), string.format("%s: and the car stays in the shot (%s)", p.name, cam_report()))
			world.boxes = {}
			tick(60)
		end
	end
	-- The burnout shot sits low beside the car: a wall on that side still keeps it out.
	Presets.reset_to_default()
	tick(120)
	world.gas, world.brake = true, true
	tick(130)
	do
		local c = world.car
		world.boxes = { { c.x + 2.0, c.y - 30, c.z - 5, c.x + 2.2, c.y + 30, c.z + 120 } }
		tick(40)
		check(world.cam.x < c.x + 2.0 and cam_clear(), string.format("the burnout shot stays out of a wall beside the car (cam x %.2f, wall at %.2f)", world.cam.x, c.x + 2.0))
		check(car_in_frame(), string.format("and the car stays in the burnout shot (%s)", cam_report()))
	end
	world.boxes = {}
	world.gas, world.brake = false, false
	tick(120)
	-- Backing up toward a wall: the reverse view in front of the car stays out of it.
	for _ = 1, 240 do
		world.car.y -= 4 / 60
		world.boxes = { wall_at(world.car.y + 6.0, world.car.y + 6.2) }
		tick()
	end
	check(world.cam.y < world.car.y + 6.0 and cam_clear(), string.format("the reverse view stays out of a wall in front of the car (%.1f m ahead)", world.cam.y - world.car.y))
	check(car_in_frame(), string.format("and the car stays in the reverse view (%s)", cam_report()))
	world.boxes = {}
	world.gas = true
	for _ = 1, 70 do
		world.car.y += 8 / 60
		tick()
	end
	world.gas = false
	tick(90)
	-- Look behind with a wall in front of the car.
	world.boxes = { wall_at(world.car.y + 5.0, world.car.y + 5.2) }
	world.pads.RS = true
	tick(40)
	check(world.cam.y < world.car.y + 5.0 and cam_clear(), string.format("the look-behind view stays out of a wall in front (%.1f m ahead)", world.cam.y - world.car.y))
	check(car_in_frame(), string.format("and the car stays in the look-behind view (%s)", cam_report()))
	world.pads.RS = nil
	world.boxes = {}
	tick(120)
	-- Debug: the Collision row, and the foliage switch changes what the probes look for.
	local col_status = require("vicecam_collision").status()
	local boom_pct = tonumber(string.match(col_status, "^boom (%d+)%%"))
	check(boom_pct ~= nil and boom_pct >= 95 and string.find(col_status, "car visible", 1, true) ~= nil, "the Debug page shows the collision state: " .. col_status)
	Config.set("cam_probe_foliage", false)
	tick(3)
	check(world.probe_flags == 255, string.format("with foliage off the probes skip bushes and leaves (flags %s)", tostring(world.probe_flags)))
	Config.reset("cam_probe_foliage")
	tick(3)
	check(world.probe_flags == -1, string.format("and by default they see everything (flags %s)", tostring(world.probe_flags)))
	world.gp_pitch = -5
	world.gp_yaw = car_yaw_deg()
	Presets.reset_to_default()
	tick(120)

	print("-- drunk cam")
	local function roll_range(ticks: number): (number, number)
		local lo, hi = math.huge, -math.huge
		for _ = 1, ticks do
			world.car.y += 10 / 60
			tick()
			lo, hi = math.min(lo, world.cam.roll or 0), math.max(hi, world.cam.roll or 0)
		end
		return lo, hi
	end
	check(Config.get("drunk_intensity") == 0.5 and Config.get("drunk_speed") == 0.5, "the drunk cam defaults to 0.5x intensity and 0.5x speed")
	check(Config.get("drunk_enabled") == true, "the drunk cam defaults to on")
	Config.set("drunk_enabled", false)
	Config.set("drunk_intensity", 1.0)
	Config.set("drunk_speed", 1.0)
	tick(480)
	local lo, hi = roll_range(120)
	check(hi - lo < 0.01, "steady with the drunk cam off")
	Config.set("drunk_enabled", true)
	tick(120)
	-- The sway is a blend of slow waves: both spans are measured over 12 s, so where in its
	-- cycle a window starts barely matters.
	lo, hi = roll_range(720)
	check(hi - lo > 4 and hi < 10 and lo > -10, string.format("a car sways with the drunk cam on (roll %.1f to %.1f deg)", lo, hi))
	-- The roll check samples every few seconds and needs a clearly tilted moment: give it time.
	for _ = 1, 600 do
		if string.find(Raster.status(), "roll -", 1, true) ~= nil then
			break
		end
		world.car.y += 10 / 60
		tick()
	end
	check(string.find(Raster.status(), "roll -", 1, true) ~= nil, "the arrows follow the roll: the roll direction was checked and flipped (" .. Raster.status() .. ")")
	local span1 = hi - lo
	Config.set("drunk_intensity", 2.0)
	tick(60)
	lo, hi = roll_range(720)
	check(hi - lo > span1 * 1.6, string.format("intensity 2.0 sways about twice as far (%.1f vs %.1f deg)", hi - lo, span1))
	Config.set("drunk_intensity", 1.0)
	world.vtype = "bike"
	world.veh_handle = "BIKE_HANDLE_0001"
	tick(60)
	lo, hi = roll_range(240)
	check(hi - lo > 3, "bikes get it too")
	world.vtype = "boat"
	world.veh_handle = "BOAT_HANDLE_0002"
	tick(300)
	lo, hi = roll_range(120)
	check(hi - lo < 0.05, string.format("boats stay steady (roll range %.2f deg)", hi - lo))
	world.vtype = "car"
	world.veh_handle = "VEH_HANDLE_00001"
	Config.set("drunk_enabled", false)
	tick(240)
	lo, hi = roll_range(60)
	check(math.abs(lo) < 0.05 and math.abs(hi) < 0.05, "turning it off fades back to steady")
	Config.set("drunk_enabled", false)
	Config.reset("drunk_intensity")
	Config.reset("drunk_speed")

	print("-- elevation: hills, with height left to the road")
	tick(40)
	local flat_z, flat_pitch = world.cam.z, world.cam.pitch
	local slope = math.rad(16)
	world.fwd.x, world.fwd.y, world.fwd.z = 0, math.cos(slope), math.sin(slope)
	local prev_z, max_step = world.cam.z, 0
	for _ = 1, 100 do
		world.car.y += math.cos(slope) * 12 / 60
		world.car.z += math.sin(slope) * 12 / 60
		tick()
		max_step = math.max(max_step, math.abs(world.cam.z - prev_z))
		prev_z = world.cam.z
	end
	check(world.cam.z > flat_z + 3.5, string.format("a climb lifts the camera with the car (%.1f -> %.1f)", flat_z, world.cam.z))
	check(max_step < 0.35, string.format("the climb moves the camera smoothly (largest step %.2f m)", max_step))
	check(world.cam.pitch > flat_pitch + 6, string.format("the camera looks up with the hill (%.1f -> %.1f deg)", flat_pitch, world.cam.pitch))
	check(world.cam.z > world.car.z + Config.get("cam_height") + 0.4, string.format("the climb raises the view above the usual height (%.2f m over the car)", world.cam.z - world.car.z))
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	for _ = 1, 90 do
		world.car.y += 12 / 60
		tick()
	end
	check(math.abs(world.cam.pitch - Config.get("cam_pitch")) < 2.5, string.format("the camera settles back to its pitch on the flat (%.1f deg)", world.cam.pitch))
	local look_z, look_pitch = world.cam.z, world.cam.pitch
	for _ = 1, 18 do
		world.gp_pitch += 1.0
		world.car.y += 12 / 60
		tick()
	end
	check(world.cam.pitch > look_pitch + 8, string.format("mouse up and down move the camera pitch with the game look (%.1f -> %.1f deg)", look_pitch, world.cam.pitch))
	check(math.abs(world.cam.z - look_z) > 0.15, string.format("and the boom follows that look (%.1f -> %.1f)", look_z, world.cam.z))
	for _ = 1, 180 do
		world.car.y += 12 / 60
		tick()
	end
	-- Low and tight sits close to the car. A bridge climb used to sink the camera onto the
	-- roof. It should dip for a moment, then rise so the crest stays in view.
	Presets.apply("b:low_tight")
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	tick(80)
	local tight_flat = world.cam.z - world.car.z
	local slope2 = math.rad(16)
	local dip_rel = tight_flat
	for i = 1, 18 do
		local a = slope2 * (i / 18)
		world.fwd.x, world.fwd.y, world.fwd.z = 0, math.cos(a), math.sin(a)
		world.car.y += math.cos(a) * 14 / 60
		world.car.z += math.sin(a) * 14 / 60
		tick()
		dip_rel = math.min(dip_rel, world.cam.z - world.car.z)
	end
	check(dip_rel > world.bbox[6] + 0.05, string.format("the first moment of a climb stays above the roof (%.2f m over the car)", dip_rel))
	for _ = 1, 120 do
		world.car.y += math.cos(slope2) * 14 / 60
		world.car.z += math.sin(slope2) * 14 / 60
		tick()
	end
	local tight_climb = world.cam.z - world.car.z
	check(tight_climb > tight_flat + 0.35, string.format("then the camera rises to see over the climb (%.2f -> %.2f)", tight_flat, tight_climb))
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	Presets.reset_to_default()
	tick(120)
	-- A short bump lifts the roof into a lagging camera. The body has to stay clear.
	local bump_z = world.car.z
	world.fwd.z = 0.18
	for _ = 1, 8 do
		world.car.y += 16 / 60
		world.car.z += 0.06
		tick()
		check(world.cam.z > world.car.z + world.bbox[6] + 0.05, string.format("a bump keeps the camera above the roof (%.2f m over the car)", world.cam.z - world.car.z))
	end
	world.fwd.z = 0
	world.car.z = bump_z
	tick(40)

	print("-- quick navigation: markers need the game camera")
	check(world.cam.rendering, "ViceCam is showing before Quick Navigation")
	world.pads.DPAD_DOWN = true
	tick(6)
	check(world.cam.rendering, "a tap of D-pad Down does not steal the camera")
	tick(20)
	check(not world.cam.rendering, "holding D-pad Down hands the view back for markers")
	world.pads.DPAD_DOWN = nil
	tick(120)
	check(world.cam.rendering, "ViceCam comes back after Quick Navigation closes")
	world.cinematic = true
	tick(3)
	check(not world.cam.rendering, "the cinematic camera keeps the game view")
	world.cinematic = false
	tick(120)
	check(world.cam.rendering, "ViceCam comes back after cinematic")
	Config.set("combat_handoff", false)
	world.pads.DPAD_DOWN = true
	tick(24)
	check(not world.cam.rendering, "markers still take the view when combat handoff is off")
	world.pads.DPAD_DOWN = nil
	Config.reset("combat_handoff")
	tick(120)
	check(world.cam.rendering, "and the driving camera returns")
	world.quick_nav = true
	tick(24)
	check(not world.cam.rendering, "the Quick Navigation control yields even without D-pad Down")
	world.pads.RS = true
	tick(2)
	check(not world.cam.rendering, "R3 during Quick Navigation does not take the rear view")
	world.pads.RS = nil
	world.quick_nav = false
	tick(120)
	check(world.cam.rendering, "ViceCam comes back after the Quick Navigation control lets go")
	world.pads.DPAD_DOWN = true
	tick(24)
	check(not world.cam.rendering, "markers are up before the rear-view check")
	world.pads.RS = true
	tick(2)
	world.pads.RS, world.pads.DPAD_DOWN = nil, nil
	tick(120)
	check(world.cam.rendering and math.abs(((world.cam.yaw - car_yaw_deg() + 180) % 360) - 180) < 20,
		"R3 on the marker overlay does not leave the camera looking behind")

	print("-- loadout: hold LB needs the game camera")
	check(world.cam.rendering, "ViceCam is showing before the loadout")
	world.pads.LB = true
	tick(4)
	check(world.cam.rendering, "a tap of LB does not steal the camera")
	world.pads.LB = nil
	tick(4)
	world.pads.LB = true
	tick(16)
	check(not world.cam.rendering, "holding LB hands the view back for the loadout")
	world.pads.LB = nil
	tick(120)
	check(world.cam.rendering, "ViceCam comes back after the loadout closes")
	Config.set("combat_handoff", false)
	world.loadout = true
	tick(16)
	check(not world.cam.rendering, "the loadout control yields even with combat handoff off")
	world.loadout = false
	Config.reset("combat_handoff")
	tick(120)
	check(world.cam.rendering, "and the driving camera returns after the loadout")
	check(next(world.disabled) == nil, "opening the loadout never disables a game control")

	print("-- burnout cam")
	local Presets_ = require("vicecam_presets")
	tick(40) -- stand still so the burnout speed gate can open
	local function burnout_on(key: string, label: string)
		Presets_.apply(key)
		tick(120)
		local chase_z, chase_yaw = world.cam.z, world.cam.yaw
		world.gas, world.brake = true, true
		tick(20)
		check(world.cam.z > world.car.z + 1.0, string.format("%s: a short gas-and-brake tap does not drop the camera (cam z %.1f)", label, world.cam.z))
		tick(100)
		check(world.cam.z < world.car.z + 0.7, string.format("%s: holding gas and brake drops the camera to the tires (cam z %.1f, car z %.1f)", label, world.cam.z, world.car.z))
		check(math.abs(((world.cam.yaw - chase_yaw + 180) % 360) - 180) > 25, string.format("%s: the burnout shot swings to the rear quarter (%.0f deg off the chase)", label, math.abs(((world.cam.yaw - chase_yaw + 180) % 360) - 180)))
		world.gas, world.brake = false, false
		tick(90)
		check(world.cam.z > chase_z - 0.6, string.format("%s: letting go eases the camera back up (%.1f)", label, world.cam.z))
	end
	burnout_on("b:coil_v15", "Coil V15")
	burnout_on("b:high_drone", "High drone")
	burnout_on("b:cinematic", "Cinematic chase")
	burnout_on("b:street_chase", "Street chase")
	burnout_on("b:low_tight", "Low and tight")
	-- Burnout plus a held stick is the 360. Positive stick is the right flank. Negative mirrors it.
	world.fwd.x, world.fwd.y = 0, 1
	world.gas, world.brake = true, true
	local function flank(): (number, number)
		local ox, oy = world.cam.x - world.car.x, world.cam.y - world.car.y
		return ox, world.cam.z - world.car.z
	end
	world.axes.LX = -1
	world.axes.RX = 0
	tick(100)
	local left_side, left_lift = flank()
	check(left_side < -2.5, string.format("burnout with the left stick puts the camera on the left (%.1f m)", left_side))
	check(left_lift > 1.3, string.format("and rises to the 360 diagonal (%.1f m up)", left_lift))
	world.axes.LX = 0
	world.axes.RX = 1
	tick(100)
	local right_side, right_lift = flank()
	check(right_side > 2.5, string.format("burnout with the right stick puts the camera on the right (%.1f m)", right_side))
	check(right_lift > 1.3, string.format("the right stick 360 stays up on the diagonal (%.1f m up)", right_lift))
	world.axes.LX, world.axes.RX = nil, nil
	world.gas, world.brake = false, false
	tick(90)
	Presets_.apply("b:street_chase")
	tick(90)

	print("-- burnout zoom: three families")
	local function burnout_reach(): (number, string)
		world.gas, world.brake = true, true
		tick(130)
		local d = math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
		local status = require("vicecam_camera").status()
		world.gas, world.brake = false, false
		tick(90)
		return d, status
	end
	world.vclass, world.big, world.vtype = 1, false, "car"
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "VEH_HANDLE_00001"
	tick(40)
	local close_d, close_status = burnout_reach()
	check(close_d > 2.4 and close_d < 3.6 and string.find(close_status, "burnout close", 1, true) ~= nil,
		string.format("a sedan keeps the close burnout shot (%.2f m, %s)", close_d, close_status))
	world.bbox = { -1.12, -2.7, -0.55, 1.12, 2.65, 1.92 }
	world.veh_handle = "SEDAN_HANDLE_001"
	tick(40)
	local tall_d, tall_status = burnout_reach()
	check(math.abs(tall_d - close_d) < 0.2 and string.find(tall_status, "burnout close", 1, true) ~= nil,
		string.format("a longer sedan stays on the original close shot (%.2f m, %s)", tall_d, tall_status))
	world.vclass = 2
	world.bbox = { -1.15, -2.7, -0.55, 1.15, 2.6, 1.95 }
	world.veh_handle = "SUV_HANDLE_00001"
	tick(40)
	local suv_d, suv_status = burnout_reach()
	check(suv_d > close_d + 0.6 and string.find(suv_status, "burnout mid", 1, true) ~= nil,
		string.format("an SUV pulls the burnout camera further out (%.2f m, sedan %.2f m, %s)", suv_d, close_d, suv_status))
	world.vclass, world.big = 20, true
	world.bbox = { -1.3, -4.2, -0.6, 1.3, 3.8, 3.2 }
	world.veh_handle = "TRUCK_HANDLE_001"
	tick(40)
	local truck_d, truck_status = burnout_reach()
	check(truck_d > suv_d + 0.6 and string.find(truck_status, "burnout far", 1, true) ~= nil,
		string.format("a truck pulls further still (%.2f m, SUV %.2f m, %s)", truck_d, suv_d, truck_status))
	Config.set("burnout_zoom", "close")
	tick(20)
	local forced_close, forced_close_status = burnout_reach()
	check(math.abs(forced_close - close_d) < 0.35 and string.find(forced_close_status, "burnout close", 1, true) ~= nil,
		string.format("Close forces the car shot even on a truck (%.2f m, %s)", forced_close, forced_close_status))
	Config.set("burnout_zoom", "far")
	world.vclass, world.big, world.vtype = 1, false, "car"
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "VEH_HANDLE_00001"
	tick(40)
	local forced_far, forced_far_status = burnout_reach()
	check(forced_far > close_d + 1.0 and string.find(forced_far_status, "burnout far", 1, true) ~= nil,
		string.format("Far forces the truck shot even on a sedan (%.2f m, %s)", forced_far, forced_far_status))
	Config.reset("burnout_zoom")
	world.vclass, world.vtype = 8, "bike"
	world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
	world.veh_handle = "BIKE_HANDLE_0001"
	tick(40)
	local bike_d, bike_status = burnout_reach()
	check(math.abs(bike_d - close_d) < 0.25 and string.find(bike_status, "burnout close", 1, true) ~= nil,
		string.format("a motorcycle keeps the original close burnout shot (%.2f m, %s)", bike_d, bike_status))
	world.vclass, world.big, world.vtype = 1, false, "car"
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "VEH_HANDLE_00001"
	tick(60)

	print("-- phone: the game's first-person phone view takes over")
	local Combat_ = Combat
	check(world.cam.rendering, "ViceCam is showing before the phone comes out")
	world.phone_ui = true
	tick(2)
	check(not world.cam.rendering and last_render().on == false, "taking out the phone hands the screen back to the game")
	tick(30)
	check(string.find(Combat_.status(), "phone", 1, true) ~= nil, "the handoff is for the phone: " .. Combat_.status())
	world.phone_ui = false
	tick(120)
	check(world.cam.rendering, "ViceCam glides back after the phone is put away")
	Config.set("combat_handoff", false)
	Config.set("combat_hide_arrows", false)
	world.phone = true
	tick(2)
	check(not world.cam.rendering, "the phone hands off even with the combat handoff turned off")
	world.phone = false
	tick(120)
	check(world.cam.rendering, "and comes back after")
	Config.reset("combat_handoff")
	Config.reset("combat_hide_arrows")

	print("-- mod shop: the game camera takes over, preview looks around")
	local function shop_on()
		world.frozen, world.engine, world.speed = true, false, 0
		world.interior, world.door_lock = 12, 2
	end
	local function shop_off()
		world.frozen, world.engine, world.speed = false, true, 0
		world.interior, world.door_lock = 0, 1
	end
	check(Config.get("shop_vicecam") == false, "ViceCam stays out of mod shops unless the menu turns it on")
	check(world.cam.rendering, "ViceCam is showing before the shop")
	world.engine = false
	tick(20)
	check(world.cam.rendering, "engine off alone does not count as a mod shop")
	world.engine = true
	shop_off()
	world.interior, world.engine, world.door_lock, world.speed = 12, false, 2, 0
	tick(20)
	check(not world.cam.rendering, "a stopped car in a shop interior hands the camera back even if it is not frozen")
	shop_off()
	tick(120)
	check(world.cam.rendering, "ViceCam returns after that shop visit")
	shop_on()
	tick(20)
	check(not world.cam.rendering and last_render().on == false, "a mod shop hands the screen back to the game")
	tick(10)
	check(string.find(Combat_.status(), "mod shop", 1, true) ~= nil, "the handoff is for the mod shop: " .. Combat_.status())
	press(0x24)
	tick(50)
	check(world.cam.rendering, "Home brings ViceCam back as a shop preview")
	press(0x24)
	tick(10)
	check(not world.cam.rendering, "Home again gives the shop camera back")
	shop_off()
	tick(120)
	check(world.cam.rendering, "ViceCam returns after the shop lets the car go")
	Config.set("shop_vicecam", true)
	shop_on()
	tick(20)
	check(world.cam.rendering, "the menu toggle keeps ViceCam in the shop")
	shop_off()
	tick(40)
	Config.reset("shop_vicecam")
	Config.set("combat_handoff", false)
	shop_on()
	tick(20)
	check(not world.cam.rendering, "the shop hands off even with the combat handoff turned off")
	world.scene_cam = 91
	press(0x24)
	tick(50)
	check(world.cam.rendering, "preview still works when the shop camera looks like a script camera")
	world.scene_cam = nil
	shop_off()
	tick(120)
	check(world.cam.rendering, "leaving the shop clears the preview and brings chase back")
	Config.reset("combat_handoff")

	print("-- focus mode: vanilla Focus needs the game camera")
	local function focus_turn(base: number): number
		return math.abs(((world.cam.yaw - base + 180) % 360) - 180)
	end
	Presets_.apply("b:cinematic")
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = -5
	tick(100)
	check(world.cam.rendering, "ViceCam is showing before Focus")
	world.pads.LS, world.pads.RS = true, true
	world.time_scale = 0.35
	tick(2)
	check(not world.cam.rendering, "LS + RS hands the view back for Focus")
	world.pads.LS, world.pads.RS = nil, nil
	tick(20)
	check(not world.cam.rendering, "Focus stays with the game after the sticks come up")
	for _ = 1, 16 do
		world.gp_yaw += 4.5
		world.look_lr = 1
		world.axes.RX = 1
		tick()
	end
	world.look_lr, world.axes.RX = 0, 0
	world.brake = true
	tick(30)
	check(not world.cam.rendering, "ViceCam stays off while Focus look and reverse run")
	world.brake = false
	world.gas = true
	tick(30)
	check(not world.cam.rendering, "gas during Focus does not bring ViceCam back")
	world.gas = false
	world.time_scale = 1
	tick(150)
	check(world.cam.rendering, "ViceCam comes back after Focus ends")
	world.time_scale = 0.35
	tick(20)
	check(world.cam.rendering, "a slowed clock alone does not invent Focus")
	world.time_scale = 1
	tick(10)
	world.ability_meter = 100
	world.pads.LS, world.pads.RS = true, true
	tick(2)
	world.pads.LS, world.pads.RS = nil, nil
	for _ = 1, 40 do
		world.ability_meter -= 0.4
		tick()
	end
	check(not world.cam.rendering, "a draining Focus meter keeps the game camera after the sticks come up")
	tick(150)
	check(world.cam.rendering, "ViceCam comes back after the Focus meter stops draining")
	world.ability_button = true
	tick(6)
	world.ability_button = false
	tick(10)
	check(world.cam.rendering, "the mapped ability button alone does not invent Focus")
	settle_chase()
	for _ = 1, 90 do
		world.car.y += 8 / 60
		tick()
	end
	local start = world.cam.yaw
	world.pads.RS = true
	tick(1)
	check(focus_turn(start) > 160, "a separate R3 still looks behind after the Focus chord")
	world.pads.RS = nil
	tick(4)

	Presets_.apply("b:high_drone")
	tick(120)
	world.focus = true
	world.time_scale = 0.35
	tick(8)
	check(not world.cam.rendering, "High drone also hands Focus back to the game camera")
	world.focus = false
	world.time_scale = 1
	tick(150)
	check(world.cam.rendering, "ViceCam comes back after High drone Focus")
	Presets_.apply("b:cinematic")
	settle_chase()

	Config.set("combat_handoff", false)
	Config.set("combat_hide_arrows", false)
	local resets_before = world.gp_resets
	world.focus = true
	world.aimcam = true
	tick(8)
	check(not world.cam.rendering, "a Focus flag hands the view back even with combat handoff off")
	check(world.gp_resets == resets_before, "Focus does not reset the game camera")
	world.focus = false
	world.aimcam = false
	tick(120)
	check(world.cam.rendering, "ViceCam comes back after that Focus flag")
	Config.reset("combat_handoff")
	Config.reset("combat_hide_arrows")

	world.interactive_focus = true
	tick(8)
	check(not world.cam.rendering, "interactive Focus hands the view back to the game")
	world.interactive_focus = false
	tick(120)
	check(world.cam.rendering, "ViceCam comes back after interactive Focus")
	check(next(world.disabled) == nil, "Focus never disables a game control")
	-- Live Focus can take the game camera on the same frame. ViceCam must not fight it.
	world.focus_takes_view = true
	world.focus = true
	world.aimcam = false
	world.gas = true
	tick(8)
	check(not world.cam.rendering, "Focus keeps the game camera when that camera takes the screen")
	world.focus = false
	world.aimcam = false
	world.gas = false
	world.focus_takes_view = false
	tick(120)
	check(world.cam.rendering, "ViceCam comes back after Focus")

	print("-- focus mode during a drive-by")
	world.driveby = true
	tick(60)
	check(not world.cam.rendering, "drive-by has the screen")
	world.focus = true
	world.aimcam = true
	world.driveby = false -- the game may stop reporting the drive-by while focus aims
	local resets_focus = world.gp_resets
	tick(180)
	check(not world.cam.rendering, "focus mode keeps the drive-by view instead of bringing ViceCam back")
	check(world.gp_resets == resets_focus, "and the game's aim is left alone")
	world.focus = false
	world.aimcam = false
	tick(150)
	check(world.cam.rendering, "ViceCam comes back once focus and the drive-by end")
	world.focus = true
	world.aimcam = false
	tick(30)
	check(not world.cam.rendering, "unarmed Focus keeps the game camera")
	resets_focus = world.gp_resets
	world.driveby = true
	tick(60)
	check(not world.cam.rendering and world.gp_resets == resets_focus, "a drive-by started during focus hands over without resetting the aim")
	world.driveby = false
	world.focus = false
	world.aimcam = false
	tick(150)

	print("-- speed, nitro and drift")
	local Fx = require("vicecam_fx")
	Presets.reset_to_default()
	world.fwd.x, world.fwd.y = 0, 1
	local function drive(speed: number, ticks: number)
		for _ = 1, ticks do
			world.car.y += speed / 60
			tick()
		end
	end
	drive(5, 120)
	check(world.cam.rendering, "ViceCam is showing for the speed tests")
	local base_fov = world.cam.fov
	check(math.abs(base_fov - 50) < 1.5, string.format("no extra lens at city speed (%.1f deg)", base_fov))
	drive(55, 150)
	local fast_fov, fast_d = world.cam.fov, behind()
	check(fast_fov > base_fov + 3 and fast_fov < base_fov + 10, string.format("the lens widens at high speed (%.1f -> %.1f deg)", base_fov, fast_fov))
	local rlo, rhi = math.huge, -math.huge
	for _ = 1, 60 do
		world.car.y += 55 / 60
		tick()
		rlo, rhi = math.min(rlo, world.cam.roll or 0), math.max(rhi, world.cam.roll or 0)
	end
	check(rhi - rlo > 0.05 and rhi - rlo < 1, string.format("a light rumble at top speed (roll range %.2f deg)", rhi - rlo))

	-- The game renders slower than scripts tick, so the car often sits still for a tick or two.
	local flo, fhi, step_max, prev_roll = math.huge, -math.huge, 0, world.cam.roll or 0
	for i = 1, 240 do
		if i % 2 == 0 then
			world.car.y += 2 * 55 / 60
		elseif i % 7 == 0 then
			world.car.y += 55 / 60
		end
		tick()
		if i > 60 then
			flo, fhi = math.min(flo, world.cam.fov), math.max(fhi, world.cam.fov)
			step_max = math.max(step_max, math.abs((world.cam.roll or 0) - prev_roll))
		end
		prev_roll = world.cam.roll or 0
	end
	check(fhi - flo < 0.3, string.format("the lens holds steady when the game skips frames (%.2f deg of FOV wobble)", fhi - flo))
	check(step_max < 0.15, string.format("the speed rumble moves smoothly from tick to tick (largest roll step %.3f deg)", step_max))
	check(world.blur == 0 and world.blur_calls == world.cams_made, string.format("the camera's motion blur is cleared once per camera (%d writes, %d cameras)", world.blur_calls, world.cams_made))

	world.nitro = true
	local peak_fov, peak_d = 0, 0
	for _ = 1, 40 do
		world.car.y += 55 / 60
		tick()
		peak_fov, peak_d = math.max(peak_fov, world.cam.fov), math.max(peak_d, behind())
	end
	local wind_n, streak_n = Fx.counts()
	check(wind_n >= 20 and streak_n >= 5, string.format("nitro draws wind and white speed lines (%d wind, %d streaks)", wind_n, streak_n))
	check(world.warp_plays == 0 and world.blur == 0, "nitro plays no screen effect and adds no blur")
	check(draws.glow_rects == 0, string.format("nitro draws no color grade (%d strips)", draws.glow_rects))
	check(draws.glow_lines == 0, string.format("nitro speed lines have no colored glow (%d)", draws.glow_lines))
	check(draws.white_lines == streak_n and draws.warm_lines == 0, "each edge streak is one straight white line")
	check(draws.white_max_y > VH * 0.5, "edge streaks also reach the lower half of the screen")
	check(draws.red_lines == 0, "nitro adds no red taillight trails")
	Config.set("nos_streaks", false)
	drive(55, 2)
	wind_n, streak_n = Fx.counts()
	check(wind_n > 0 and streak_n == 0 and draws.white_lines == 0, "turning off edge streaks leaves the 3D wind alone")
	Config.set("nos_streaks", true)
	local nan_before = draws.nan
	drive(55, 2)
	check(draws.nan == nan_before, "the speed lines draw no broken coordinates")
	drive(55, 120)
	local held_fov, held_d = world.cam.fov, behind()
	check(held_fov > fast_fov + 1, string.format("the lens stays a little wider while nitro fires (%.2f -> %.2f deg)", fast_fov, held_fov))
	check(peak_fov > held_fov + 0.2, string.format("the FOV punch overshoots, then settles (%.2f peak, %.2f held)", peak_fov, held_fov))
	check(peak_fov - fast_fov <= 4.2, string.format("nitro adds no more than 3 deg of FOV plus the punch (+%.2f)", peak_fov - fast_fov))
	check(peak_d > fast_d + 0.8 and held_d > fast_d + 0.2 and held_d < peak_d, string.format("the camera kicks back, then holds a little back (%.1f -> %.1f -> %.1f m)", fast_d, peak_d, held_d))
	world.nitro = false
	drive(55, 240)
	wind_n, streak_n = Fx.counts()
	check(math.abs(world.cam.fov - fast_fov) < 0.5 and wind_n == 0 and streak_n == 0, string.format("it all fades once nitro ends (%.1f deg, %d wind)", world.cam.fov, wind_n))

	world.nitro = true
	drive(55, 30)
	world.driveby = true
	drive(55, 60)
	wind_n, streak_n = Fx.counts()
	check(not world.cam.rendering and wind_n == 0 and streak_n == 0, "the drawn effects vanish while the game has the screen")
	world.driveby = false
	world.nitro = false
	drive(55, 240)

	world.vtype = "boat"
	world.boat = true
	world.veh_handle = "BOAT_HANDLE_0003"
	world.nitro = true
	drive(55, 120)
	wind_n, streak_n = Fx.counts()
	check(math.abs(world.cam.fov - base_fov) < 0.5 and streak_n == 0 and wind_n == 0, string.format("boats get no speed effects (%.1f deg)", world.cam.fov))
	world.nitro = false
	world.vtype = "car"
	world.boat = false
	world.veh_handle = "VEH_HANDLE_00001"
	drive(5, 120)

	drive(15, 60)

	-- Ordinary cornering at speed: the car goes where it points, so it is not a drift.
	local Dynamics = require("vicecam_dynamics")
	local heading, worst = 0, 0
	for _ = 1, 150 do
		heading += math.rad(45) / 60
		world.fwd.x, world.fwd.y = -math.sin(heading), math.cos(heading)
		world.car.x += world.fwd.x * 25 / 60
		world.car.y += world.fwd.y * 25 / 60
		tick()
		worst = math.max(worst, Dynamics.state().drift_k)
	end
	check(worst < 0.1, string.format("a fast corner is not taken for a drift (drift %.0f%%)", worst * 100))
	world.fwd.x, world.fwd.y = 0, 1
	drive(5, 180)

	-- Drifting: the car points 30 degrees left of where it travels (straight north).
	local a = math.rad(30)
	world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
	drive(25, 240)
	local drift_yaw = world.cam.yaw
	check(drift_yaw > 4 and drift_yaw < 16, string.format("the drift cam leans toward the travel direction (camera %.1f deg, car 30, travel 0)", drift_yaw))
	Config.set("drift_enabled", false)
	drive(25, 360)
	check(math.abs(world.cam.yaw - 30) < 4, string.format("with the drift cam off it follows the nose (%.1f deg)", world.cam.yaw))
	Config.reset("drift_enabled")
	world.fwd.x, world.fwd.y = 0, 1
	drive(5, 180)

	-- A continuous 360. Heading increasing is a left spin, so the camera belongs on the car's left.
	-- A right spin mirrors it. The shot eases in, the way the burnout does, instead of cutting.
	Presets.apply("b:low_tight")
	tick(90)
	local function car_offset()
		local fx, fy = world.fwd.x, world.fwd.y
		local rx, ry = fy, -fx
		local ox, oy = world.cam.x - world.car.x, world.cam.y - world.car.y
		return ox * fx + oy * fy, ox * rx + oy * ry, world.cam.z - world.car.z
	end
	local heading = 0.0
	local early_lift = 0.0
	local along_jerk, side_jerk = 0.0, 0.0
	local prev_along, prev_side = nil, nil
	local spin_along, spin_side, spin_lift = 0.0, 0.0, 0.0
	for i = 1, 120 do
		heading += 360 / 60
		world.fwd.x, world.fwd.y = -math.sin(math.rad(heading)), math.cos(math.rad(heading))
		world.car.y += 20 / 60
		tick()
		local along, side, lift = car_offset()
		if i == 8 then
			early_lift = lift
		end
		if i > 50 then
			if prev_along ~= nil then
				along_jerk = math.max(along_jerk, math.abs(along - prev_along))
				side_jerk = math.max(side_jerk, math.abs(side - prev_side))
			end
			prev_along, prev_side = along, side
			spin_along, spin_side, spin_lift = along, side, lift
		end
	end
	check(early_lift < spin_lift - 0.2, string.format("the 360 eases up into place (%.1f m, then %.1f m)", early_lift, spin_lift))
	check(spin_along < -2.4 and spin_along > -4.2, string.format("the 360 sits back on the diagonal (%.1f m)", spin_along))
	check(spin_side < -2.4 and spin_side > -4.4, string.format("a left spin puts the camera on the car's left (%.1f m)", spin_side))
	check(spin_lift > 1.3 and spin_lift < 2.6, string.format("and looks down from above the roof (%.1f m up)", spin_lift))
	check(along_jerk < 0.45 and side_jerk < 0.45, string.format("the rig stays glued to the car through the spin (%.2f m, %.2f m)", along_jerk, side_jerk))
	world.fwd.x, world.fwd.y = 0, 1
	drive(8, 200)
	check(math.abs(((world.cam.yaw - 0 + 180) % 360) - 180) < 8, string.format("after the 360 the camera comes back behind the car (%.1f deg)", world.cam.yaw))
	heading = 0.0
	local right_side = 0.0
	for i = 1, 120 do
		heading -= 360 / 60
		world.fwd.x, world.fwd.y = -math.sin(math.rad(heading)), math.cos(math.rad(heading))
		world.car.y += 20 / 60
		tick()
		if i > 50 then
			local _, side = car_offset()
			right_side = side
		end
	end
	check(right_side > 2.4 and right_side < 4.4, string.format("a right spin puts the camera on the car's right (%.1f m)", right_side))
	world.fwd.x, world.fwd.y = 0, 1
	drive(8, 200)

	Presets.apply("b:cinematic")
	check(Config.get("fx_strength") == 1.5 and Config.get("drift_freedom") == 0.85, "Cinematic chase carries the strongest effects")
	drive(55, 200)
	local cine_fast = world.cam.fov
	world.nitro = true
	local cine_peak = 0
	for _ = 1, 60 do
		world.car.y += 55 / 60
		tick()
		cine_peak = math.max(cine_peak, world.cam.fov)
	end
	local cine_wind, cine_streaks = Fx.counts()
	check(cine_wind >= 20 and cine_streaks >= 5, string.format("so nitro still hits there (%d wind, %d streaks)", cine_wind, cine_streaks))
	check(cine_peak - cine_fast <= 3.01, string.format("even the strongest preset adds no more than 3 deg of nitro FOV (+%.2f)", cine_peak - cine_fast))
	world.nitro = false
	drive(5, 240)
	world.storage["camera_presets"] = { { id = 1, name = "Old", values = { cam_distance = 6 } } }
	Presets.load()
	local old = Presets.list()[9]
	check(old.name == "Old" and old.values.fx_strength == 1.5 and old.values.drift_freedom == 0.85, "custom presets from 1.0 load with the default effect levels")
	world.storage["camera_presets"] = {}
	Presets.load()
	Presets.reset_to_default()
	tick(120)

	print("-- camera stays free")
	check(not world.cam.attached and world.attach_calls == 0, "the driving camera stays detached from the car")
	check(behind() > 7, string.format("and it stays behind the car (%.1f m)", behind()))

	print("-- leave vehicle")
	world.in_vehicle = false
	tick(40)
	check(not world.cam.exists, "camera released after leaving the vehicle")
	check(world.lod[world.veh_handle] == world.lod_default, "the car's detail distance is put back when the view closes")
	check(world.stream_focus == nil and world.hd == nil, "streaming focus and the HD area are released with the view")
	r = last_render()
	check(r.on == false, "render handed back to the game")
	check(#shown() == 0 and next(world.objects) ~= nil, "every arrow and road piece is hidden, and the objects wait for the next drive")
	local made = world.object_count

	print("-- auto mode")
	world.in_vehicle = true
	tick(10)
	check(world.cam.exists and world.cam.rendering, "auto mode starts the ViceCam view on entry")
	Config.set("arrows_enabled", true)
	world.routes[0] = l_route(30, true)
	world.car.x, world.car.y, world.car.z = 0, 40, 30
	world.fwd.x, world.fwd.y = 0, 1
	tick(150)
	check(#shown("arrow") == 4 and #shown("road") >= 18 and world.object_count == made,
		string.format("the next drive reuses the same objects (%d made, %d before)", world.object_count, made))

	for _, f in shown() do
		f.o.visible, f.o.highlight = false, false
	end
	tick(100)
	check(#shown("arrow") == 4 and #shown("road") >= 18 and world.object_count == made,
		"game-side visibility resets recover without spawning extra props")

	-- Simulate the engine streaming the entire pool out with a route still active.
	table.clear(world.objects)
	tick(230)
	check(#shown("arrow") == 4 and #shown("road") >= 18 and require("vicecam_props").count() <= 32,
		"both the standing arrows and road band reacquire missing objects without a route change")

	print("-- script removed")
	unload_fn("removed")
	check(next(world.objects) == nil, "removing the script deletes every object it made")

	print("-- config validation")
	check(not Config.set("arrow_count", "lots"), "rejects a non-number")
	Config.set("arrow_count", 99)
	check(Config.get("arrow_count") == 4, "clamps to the maximum")
	Config.set("arrow_count", 0)
	check(Config.get("arrow_count") == 1, "clamps to the minimum")
	Config.apply_snapshot({ chevron_count = 6 })
	check(Config.get("arrow_count") == 3, "a save from before arrows came in pairs carries over (6 chevrons -> 3 arrows)")
	Config.apply_snapshot({ chevron_count = 6, arrow_count = 1 })
	check(Config.get("arrow_count") == 1, "and the arrow count wins when a save has both")
	check(not Config.set("waypoint_color", "#12345"), "rejects a bad hex")
	check(Config.set("waypoint_color", "a0b1c2") and Config.get("waypoint_color") == "#A0B1C2", "normalizes hex without #")

	print(string.format("\n%d passed, %d failed", passed, failed))
	if failed > 0 then
		error("tests failed")
	end
end
