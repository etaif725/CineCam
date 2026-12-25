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
	lean = 0.0, -- motorcycle roll, radians, positive when the right side drops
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
	gp_echo = false, -- GET_GAMEPLAY_CAM_* report the camera on screen
	gp_resets = 0,
	gp_aligns = 0,
	veh_handle = "VEH_HANDLE_00001",
	vtype = "car", -- what IS_THIS_MODEL_A_* reports for the current vehicle
	vlabel = nil :: string?, -- display name hash source; defaults from vtype
	vmodel = nil :: string?, -- catalog model name; nil keeps the dummy hash and class fallback
	vclass = 1, -- VEHICLE::GET_VEHICLE_CLASS (1 = sedan)
	type_fail = false, -- GET_ENTITY_TYPE fails, so collision must not treat a car as a wall
	invalid_handles = {} :: { [string]: boolean },
	big = false, -- VEHICLE::IS_BIG_VEHICLE
	rider = false, -- add a collision box for the player's own body (skipped when the probe ignores the player)
	own_leak = nil :: string?, -- probes meet the player's car anyway, with this invalid handle
	boat = false, -- PED::IS_PED_IN_ANY_BOAT
	bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }, -- local min xyz, max xyz (a car)
	phone = false, -- MOBILE::_IS_PED_MOBILE_PHONE_ACTIVE
	phone_ui = false, -- vise.gameui.phone.is_open()
	ui_overlay = true, -- vise.ui.available(); false is VISE frame-gen safe mode
	skip_hud = false, -- true: overlay stays claimed, but on_hud never runs
	pic_name = {} :: { [string]: string },
	focus = false, -- PLAYER::IS_SPECIAL_ABILITY_ACTIVE
	interactive_focus = false,
	focus_takes_view = false, -- the game's Focus camera takes the screen before CineCam yields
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
	scene_cam = nil :: number?, -- a mission's own script camera on screen, over CineCam's
	scene_calls = 0, -- calls to the scene-only natives
	gas = false, -- PAD vehicle accelerate
	brake = false, -- PAD vehicle brake
	frozen = false, -- ENTITY::_IS_ENTITY_FROZEN
	engine = true, -- VEHICLE::GET_IS_VEHICLE_ENGINE_RUNNING
	engine_health = 1.0, -- VEHICLE::GET_VEHICLE_ENGINE_HEALTH, 0..1
	speed = 0.0, -- ENTITY::GET_ENTITY_SPEED
	interior = 0, -- INTERIOR::GET_INTERIOR_FROM_ENTITY
	door_lock = 1, -- VEHICLE::GET_VEHICLE_DOOR_LOCK_STATUS (1 = unlocked)
	disabled = {} :: { [number]: boolean }, -- PAD::DISABLE_CONTROL_ACTION this tick
	enabled = {} :: { [number]: boolean }, -- PAD::ENABLE_CONTROL_ACTION this tick
	pads = {} :: { [string]: boolean },
	prev_pads = {} :: { [string]: boolean },
	pad_backend = "sdl3",
	pad_type = "xbox",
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
	lod = {} :: { [string]: number }, -- GET readback, can lag behind the mesh
	lod_mesh = {} :: { [string]: number }, -- the LOD the mesh is actually using
	lod_default = 120,
	lod_sets = 0,
	veh_lod_sets = 0, -- SET_ENTITY_LOD_DIST on the occupied car
	lod_lag = 0, -- ticks GET lags behind SET
	lod_pending = {} :: { { ent: string, dist: number, left: number } },
	lod_reset_every = 0, -- drop LOD on this tick interval while CineCam renders
	lod_get_stuck = false, -- GET keeps reporting the default even after SET
	lod_rewrite = false, -- SET_ENTITY_LOD_DIST while the HD mesh is already held
	stream_focus = nil :: string?, -- STREAMING::SET_FOCUS_ENTITY
	hd = nil :: { number }?, -- STREAMING::SET_HD_AREA
	lod_scale = nil :: number?, -- STREAMING::OVERRIDE_LODSCALE_THIS_FRAME
	veh_lod_mul = nil :: number?, -- VEHICLE::SET_VEHICLE_LOD_MULTIPLIER
	focus_pos = nil :: { number }?, -- STREAMING::SET_FOCUS_POS_AND_VEL
	stream_cam = nil :: { number }?, -- STREAMING::_SETUP_STREAMING_FOCUS
	stream_frustum = nil :: { any }?, -- STREAMING::_UPDATE_SCRIPTED_STREAMING_FRUSTUM
	far_draw = false, -- STREAMING::SET_FAR_DRAW_VEHICLES
	cam_focus = nil :: number?, -- CAMERA::_SET_CAM_FOCUS_DISTANCE
	pop_oracle = false,
	streaming_fn = nil :: (() -> boolean)?, -- Camera.streaming: always false, the game owns streaming
	pop_count = 0,
	pop_log = {} :: { string },
	pop_preset = "",
	pop_body = "",
	mesh_margin = 0.12, -- metres the drawn mesh can reach past the bounding box
	attach_calls = 0,
	coord_calls = 0,
	bad_attach = false,
	entity_types = {} :: { [string]: number },
	npcs = {} :: { { h: string, x: number, y: number, z: number } },
	ghosts = {} :: { [string]: boolean },
	load_collision = {} :: { [string]: boolean },
	coll_car = -1,
	ent_bbox = {} :: { [string]: { number } }, -- local bounds of other entities (poles, traffic)
	probe_flags = nil :: number?, -- the flags on the last probe
	axes = {} :: { [string]: number }, -- vise.input.pad_axis (LX, LY, RX, RY; up and right positive)
	look_lr = 0.0, -- the game's mouse look controls
	look_ud = 0.0,
	look_behind = false, -- INPUT_VEH_LOOK_BEHIND, bound to a key
	mouse_pulse = false, -- mouse_look() moved the mouse this tick
	brake_pulse = false, -- back_up() held reverse this tick
	cursor_x = 0.5, -- INPUT_CURSOR_X / Y, 0-1. 0.5 is the locked centre
	cursor_y = 0.5,
	mkb = true, -- PAD::IS_USING_KEYBOARD_AND_MOUSE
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

-- The chase camera the game shows after a handoff. The hidden look camera can sit still
-- while CineCam renders, but the shot that takes the screen follows the car.
local function live_gameplay_cam()
	local yaw_deg = car_yaw_deg() + math.deg(world.look)
	local yaw = math.rad(yaw_deg)
	return {
		x = world.car.x + math.sin(yaw) * 6,
		y = world.car.y - math.cos(yaw) * 6,
		z = world.car.z + 2,
		pitch = -5.0,
		yaw = yaw_deg,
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
	-- This mock rolls the opposite way to CineCam's default guess, so the roll check must flip it.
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
	for _, npc in world.npcs do
		if npc.h == h then
			return npc.x, npc.y, npc.z
		end
	end
	return world.car.x, world.car.y, world.car.z
end
natives["ENTITY::GET_ENTITY_FORWARD_VECTOR"] = function()
	return world.fwd.x, world.fwd.y, world.fwd.z or 0
end
natives["ENTITY::_GET_ENTITY_RIGHT_VECTOR"] = function()
	local fx, fy, fz = world.fwd.x, world.fwd.y, world.fwd.z or 0
	local flen = math.sqrt(fx * fx + fy * fy + fz * fz)
	if flen < 1e-6 then
		fx, fy, fz = 0, 1, 0
	else
		fx, fy, fz = fx / flen, fy / flen, fz / flen
	end
	local hx, hy = fx, fy
	local hlen = math.sqrt(hx * hx + hy * hy)
	if hlen < 1e-6 then
		hx, hy = 0, 1
	else
		hx, hy = hx / hlen, hy / hlen
	end
	local rx, ry, rz = hy, -hx, 0
	local ux, uy, uz = ry * fz, -rx * fz, rx * hy - ry * hx
	local ulen = math.sqrt(ux * ux + uy * uy + uz * uz)
	if ulen > 1e-6 then
		ux, uy, uz = ux / ulen, uy / ulen, uz / ulen
	else
		ux, uy, uz = 0, 0, 1
	end
	local lean = world.lean or 0
	local c, s = math.cos(lean), math.sin(lean)
	return rx * c - ux * s, ry * c - uy * s, rz * c - uz * s
end
natives["CAMERA::CREATE_CAMERA_WITH_PARAMS"] = function()
	world.cam.exists = true
	world.cams_made += 1
	return 77
end
natives["CAMERA::DOES_CAM_EXIST"] = function(cam)
	return cam == 77 and world.cam.exists
end
-- What the screen shows: a cutscene, a mission's camera, CineCam's camera, or the game's own.
local function on_screen(): string
	if world.cutscene then
		return "cutscene"
	elseif world.scene_cam ~= nil then
		return "mission"
	elseif world.focus_takes_view and (world.focus or world.interactive_focus) then
		return "gameplay"
	elseif world.cam.exists and world.cam.rendering then
		return "cinecam"
	elseif world.cinematic then
		return "cinematic"
	end
	return "gameplay"
end
natives["CAMERA::IS_CAM_RENDERING"] = function(cam)
	world.scene_calls += 1
	return cam == 77 and on_screen() == "cinecam"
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
	if world.type_fail then
		return 0
	end
	if world.entity_types[h] ~= nil then
		return world.entity_types[h]
	end
	if h == world.veh_handle then
		return 2
	end
	for _, npc in world.npcs do
		if npc.h == h then
			return 2
		end
	end
	return if h == PED then 1 else 0
end
natives["CAMERA::SET_CAM_ROT"] = function(_, rx, ry, rz)
	world.cam.pitch, world.cam.roll, world.cam.yaw = math.deg(rx), math.deg(ry), math.deg(rz)
end
natives["CAMERA::SET_CAM_NEAR_CLIP"] = function(cam, dist)
	assert(cam == 77, "near clip goes to the CineCam camera")
	world.near_clip = dist
end
natives["ENTITY::GET_ENTITY_LOD_DIST"] = function(ent)
	if world.lod_get_stuck then
		return world.lod_default
	end
	if world.lod[ent] ~= nil then
		return world.lod[ent]
	end
	return world.lod_default
end
natives["ENTITY::SET_ENTITY_LOD_DIST"] = function(ent, dist)
	world.lod_sets += 1
	if ent == world.veh_handle then
		world.veh_lod_sets += 1
	end
	local held = world.lod_mesh[ent] or world.lod[ent] or world.lod_default
	-- Rewriting the detail distance on a mesh that is already HD rebuilds the drawable and pops.
	if held >= 400 and dist >= 400 then
		world.lod_rewrite = true
	end
	world.lod_mesh[ent] = dist
	if world.lod_lag > 0 then
		table.insert(world.lod_pending, { ent = ent, dist = dist, left = world.lod_lag })
	else
		world.lod[ent] = dist
	end
end
natives["STREAMING::SET_FOCUS_ENTITY"] = function(ent)
	world.stream_focus = ent
end
natives["STREAMING::SET_FOCUS_POS_AND_VEL"] = function(x, y, z, vx, vy, vz)
	world.focus_pos = { x, y, z, vx, vy, vz }
	world.stream_focus = "camera"
end
natives["STREAMING::CLEAR_FOCUS"] = function()
	world.stream_focus = nil
	world.focus_pos = nil
end
natives["STREAMING::SET_HD_AREA"] = function(x, y, z, radius)
	world.hd = { x, y, z, radius }
end
natives["STREAMING::CLEAR_HD_AREA"] = function()
	world.hd = nil
end
natives["STREAMING::OVERRIDE_LODSCALE_THIS_FRAME"] = function(scale)
	world.lod_scale = scale
end
natives["STREAMING::REQUEST_COLLISION_AT_COORD"] = function(x, y, z)
	local dx, dy = x - world.car.x, y - world.car.y
	if dx * dx + dy * dy < 4.0 then
		world.coll_car = world.ticks
	end
end
natives["STREAMING::REQUEST_ADDITIONAL_COLLISION_AT_COORD"] = function(_x, _y, _z) end
natives["STREAMING::_SETUP_STREAMING_FOCUS"] = function(x, y, z, _mode)
	world.stream_cam = { x, y, z }
end
natives["STREAMING::_UPDATE_SCRIPTED_STREAMING_FRUSTUM"] = function(on_a, on_b, x, y, z, dx, dy, dz, _ux, _uy, _uz, fov)
	world.stream_frustum = { on_a, on_b, x, y, z, dx, dy, dz, fov }
end
natives["STREAMING::SET_FAR_DRAW_VEHICLES"] = function(on)
	world.far_draw = on == true
end
natives["STREAMING::_CLEAR_FAR_DRAW_VEHICLES"] = function()
	world.far_draw = false
end
natives["CAMERA::_SET_CAM_FOCUS_DISTANCE"] = function(_cam, dist)
	world.cam_focus = dist
end
natives["VEHICLE::SET_VEHICLE_LOD_MULTIPLIER"] = function(_veh, mul)
	world.veh_lod_mul = mul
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
	local c = if world.gp_echo then final_cam() else gameplay_cam()
	return math.rad(c.pitch), 0, math.rad(c.yaw) -- radians, as VISE documents for 1.0.2.1
end
natives["CAMERA::GET_GAMEPLAY_CAM_COORD"] = function()
	local c = if world.gp_echo then final_cam() else live_gameplay_cam()
	return c.x, c.y, c.z
end
natives["CAMERA::GET_GAMEPLAY_CAM_FOV"] = function()
	return (if world.gp_echo then final_cam() else live_gameplay_cam()).fov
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
natives["CAMERA::IS_GAMEPLAY_CAM_LOOKING_BEHIND"] = function()
	return world.look_behind or world.pads.RS == true
end
natives["CAMERA::IS_AIM_CAM_ACTIVE"] = function()
	return world.aimcam
end
natives["CAMERA::IS_CINEMATIC_CAM_RENDERING"] = function()
	return world.cinematic
end
local function control_value(control)
	if control == 0x5B9FD4E2 then
		return if world.gas then 1 else 0
	end
	if control == 0xA987235F then
		-- INPUT_LOOK_LR, the mouse: right positive
		return if world.look_lr == 0 and world.mouse_pulse then 0.05 else world.look_lr
	end
	if control == 0xD2047988 then
		return world.look_ud -- INPUT_LOOK_UD: down positive
	end
	if control == 0x6E1F639B then
		return if world.brake or (world.brake_pulse and not world.gas) then 1 else 0
	end
	if control == 0xCAE9B017 then
		return if world.look_behind then 1 else 0
	end
	if control == 0xDE471B4D then
		return if world.quick_nav then 1 else 0
	end
	if control == 0xAC4BD4F1 then
		return if world.loadout then 1 else 0
	end
	if control == 0xD6C4ECDC then
		return world.cursor_x -- INPUT_CURSOR_X
	end
	if control == 0xE4130778 then
		return world.cursor_y -- INPUT_CURSOR_Y
	end
	return 0
end
natives["PAD::GET_CONTROL_NORMAL"] = function(_, control)
	-- Disabled controls read 0, same as the game.
	if world.disabled[control] then
		return 0
	end
	return control_value(control)
end
natives["PAD::GET_CONTROL_UNBOUND_NORMAL"] = function(_, control)
	return control_value(control)
end
natives["PAD::GET_CONTROL_VALUE"] = function(_, control)
	local v = control_value(control)
	if control == 0xD6C4ECDC or control == 0xE4130778 then
		if v > 1 then
			return math.floor(v + 0.5)
		end
		return math.floor(math.clamp(v, 0, 1) * 255 + 0.5)
	end
	return math.floor(math.clamp((v + 1) * 0.5, 0, 1) * 255 + 0.5)
end
natives["GRAPHICS::GET_ACTUAL_SCREEN_RESOLUTION"] = function(bw, bh)
	buffer.writei32(bw, 0, VW)
	buffer.writei32(bh, 0, VH)
end
natives["MISC::GET_FRAME_COUNT"] = function()
	return world.ticks
end
natives["GRAPHICS::SET_SCRIPT_GFX_DRAW_ORDER"] = function() end
natives["GRAPHICS::_IS_TEXTURE_IN_DICT"] = function()
	return true
end
natives["PAD::IS_CONTROL_JUST_PRESSED"] = function()
	return false
end
natives["PAD::IS_USING_KEYBOARD_AND_MOUSE"] = function()
	return 0 -- GTA VI stub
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
natives["PAD::ENABLE_CONTROL_ACTION"] = function(_, control)
	world.disabled[control] = nil
	world.enabled[control] = true
end
natives["PAD::_DEBOUNCE_CONTROL_ACTION"] = function() end
natives["ENTITY::_IS_ENTITY_FROZEN"] = function()
	return world.frozen
end
natives["VEHICLE::GET_IS_VEHICLE_ENGINE_RUNNING"] = function()
	return world.engine
end
natives["VEHICLE::GET_VEHICLE_ENGINE_HEALTH"] = function()
	return world.engine_health
end
natives["ENTITY::GET_ENTITY_SPEED"] = function()
	return world.speed
end
natives["ENTITY::GET_ENTITY_VELOCITY"] = function()
	return world.fwd.x * world.speed, world.fwd.y * world.speed, (world.fwd.z or 0) * world.speed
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
	assert(cam == 77, "blur goes to the CineCam camera")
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
	if type(world.vmodel) == "string" then
		local Vehicles = require("cinecam_vehicles")
		local hash = Vehicles.hash_for_name(world.vmodel)
		if hash ~= nil then
			return hash
		end
	end
	return "0x00000000C0FFEE01"
end
for kind, name in { car = "CAR", bike = "BIKE", quad = "QUADBIKE", bicycle = "BICYCLE", boat = "BOAT", heli = "HELI", plane = "PLANE" } do
	natives["VEHICLE::IS_THIS_MODEL_A_" .. name] = function(model)
		assert(type(model) == "string", "model id passed through as u64")
		return world.vtype == kind
	end
end
natives["VEHICLE::GET_DISPLAY_NAME_FROM_VEHICLE_MODEL"] = function(model)
	assert(type(model) == "string", "model id passed through as u64")
	local label = world.vlabel
	if label == nil then
		label = if world.vtype == "bike" then "BATI" elseif world.vtype == "boat" then "DINGHY" else "PREMIER"
	end
	return vise.joaat(label)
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
	local box = world.ent_bbox[h]
	if box == nil and h == world.veh_handle then
		box = world.bbox
	end
	if box == nil then
		return
	end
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
	return world.frame_time or world.time_scale / 60
end
natives["MISC::_GET_SCRIPT_TIME_SCALE"] = function()
	return world.time_scale
end
natives["MISC::SET_TIME_SCALE"] = function(v)
	world.time_scale = v
	world.time_writes = (world.time_writes or 0) + 1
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
	return world.shooting == true
end
natives["VEHICLE::_GET_DRIVER_SEAT_INDEX"] = function(veh)
	assert(veh == world.veh_handle, "driver seat is read from the player's vehicle")
	return if world.driver_seat ~= nil then world.driver_seat else -1
end
natives["PED::GET_SEAT_PED_IS_USING"] = function(ped)
	assert(ped == PED, "seat is read from the player")
	if world.player_seat ~= nil then
		return world.player_seat
	end
	if world.driver_ped ~= nil then
		return 0
	end
	return if world.driver_seat ~= nil then world.driver_seat else -1
end
natives["VEHICLE::IS_TURRET_SEAT"] = function(veh, seat)
	assert(veh == world.veh_handle, "turret seat is read from the player's vehicle")
	return world.turret_seat ~= nil and seat == world.turret_seat
end
natives["VEHICLE::GET_PED_IN_VEHICLE_SEAT"] = function(veh, seat)
	local driver_seat = if world.driver_seat ~= nil then world.driver_seat else -1
	if seat == driver_seat then
		if world.empty_driver then
			return string.rep("\0", 16)
		end
		return world.driver_ped or PED
	end
	if (world.driver_ped ~= nil or world.empty_driver) and seat == (world.player_seat or 0) then
		return PED
	end
	return string.rep("\0", 16)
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
	local fx, fy, fz = world.fwd.x, world.fwd.y, world.fwd.z or 0
	local flen = math.sqrt(fx * fx + fy * fy + fz * fz)
	if flen < 1e-6 then
		fx, fy, fz = 0, 1, 0
	else
		fx, fy, fz = fx / flen, fy / flen, fz / flen
	end
	local hx, hy = fx, fy
	local hlen = math.sqrt(hx * hx + hy * hy)
	if hlen < 1e-6 then
		hx, hy = 0, 1
	else
		hx, hy = hx / hlen, hy / hlen
	end
	local rx, ry, rz = hy, -hx, 0
	local ux, uy, uz = ry * fz, -rx * fz, rx * hy - ry * hx
	local ulen = math.sqrt(ux * ux + uy * uy + uz * uz)
	if ulen > 1e-6 then
		ux, uy, uz = ux / ulen, uy / ulen, uz / ulen
	else
		ux, uy, uz = 0, 0, 1
	end
	local lean = world.lean or 0
	if math.abs(lean) > 1e-4 then
		local lc, ls = math.cos(lean), math.sin(lean)
		local nrx, nry, nrz = rx * lc - ux * ls, ry * lc - uy * ls, rz * lc - uz * ls
		ux, uy, uz = ux * lc + rx * ls, uy * lc + ry * ls, uz * lc + rz * ls
		rx, ry, rz = nrx, nry, nrz
	end
	local lox, loy, loz, hix, hiy, hiz = math.huge, math.huge, math.huge, -math.huge, -math.huge, -math.huge
	for _, lx in { b[1], b[4] } do
		for _, ly in { b[2], b[5] } do
			for _, lz in { b[3], b[6] } do
				local wx = c.x + rx * lx + fx * ly + ux * lz
				local wy = c.y + ry * lx + fy * ly + uy * lz
				local wz = c.z + rz * lx + fz * ly + uz * lz
				lox, loy, loz = math.min(lox, wx), math.min(loy, wy), math.min(loz, wz)
				hix, hiy, hiz = math.max(hix, wx), math.max(hiy, wy), math.max(hiz, wz)
			end
		end
	end
	return { lox, loy, loz, hix, hiy, hiz, world.veh_handle }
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
	if world.in_vehicle and world.own_leak ~= nil then
		local b = own_box()
		b[7] = world.own_leak
		table.insert(boxes, b)
	elseif world.in_vehicle and ignore ~= world.veh_handle then
		table.insert(boxes, own_box())
	end
	if world.rider and ignore ~= PED then
		local c = world.car
		table.insert(boxes, { c.x - 0.4, c.y - 0.4, c.z + 0.3, c.x + 0.4, c.y + 0.4, c.z + 1.9, PED })
	end
	return boxes
end
natives["SHAPETEST::GET_SHAPE_TEST_RESULT"] = function(handle, hit, out_end, normal, out_ent)
	local p = probe_list[handle]
	if p == nil then
		return 0
	end
	local best, best_ent, best_box = nil, nil, nil
	for _, box in probe_boxes(p[7]) do
		local t = segment_box(p[1], p[2], p[3], p[4], p[5], p[6], box)
		if t ~= nil and (best == nil or t < best) then
			best, best_ent, best_box = t, box[7], box
		end
	end
	if out_ent ~= nil then
		buffer.writestring(out_ent, 0, best_ent or string.rep("\0", 16))
	end
	buffer.writei32(hit, 0, if best then 1 else 0)
	if best then
		local hx = p[1] + (p[4] - p[1]) * best
		local hy = p[2] + (p[5] - p[2]) * best
		local hz = p[3] + (p[6] - p[3]) * best
		buffer.writef32(out_end, 0, hx)
		buffer.writef32(out_end, 4, hy)
		buffer.writef32(out_end, 8, hz)
		if normal ~= nil and best_box ~= nil then
			local nx, ny, nz = 0, 0, 1
			local eps = 0.02
			if math.abs(hx - best_box[1]) <= eps then
				nx, ny, nz = -1, 0, 0
			elseif math.abs(hx - best_box[4]) <= eps then
				nx, ny, nz = 1, 0, 0
			elseif math.abs(hy - best_box[2]) <= eps then
				nx, ny, nz = 0, -1, 0
			elseif math.abs(hy - best_box[5]) <= eps then
				nx, ny, nz = 0, 1, 0
			elseif math.abs(hz - best_box[3]) <= eps then
				nx, ny, nz = 0, 0, -1
			end
			buffer.writef32(normal, 0, nx)
			buffer.writef32(normal, 4, ny)
			buffer.writef32(normal, 8, nz)
		end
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
world.water_z = nil :: number? -- calm water height, or nil on dry land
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
natives["ENTITY::SET_ENTITY_LOAD_COLLISION_FLAG"] = function(h, on)
	world.load_collision[h] = on == true
end
natives["ENTITY::SET_ENTITY_NO_COLLISION_ENTITY"] = function(a, b, this_frame)
	assert(this_frame == true, "chopper traffic pass-through is this frame only")
	if a == world.veh_handle then
		world.ghosts[b] = true
	elseif b == world.veh_handle then
		world.ghosts[a] = true
	end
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
world.managed_lights = {}
world.script_lights = false
world.next_light = 1
natives["GRAPHICS::_ACTIVATE_SCRIPT_LIGHTS"] = function()
	world.script_lights = true
end
natives["GRAPHICS::_DEACTIVATE_SCRIPT_LIGHTS"] = function()
	world.script_lights = false
	table.clear(world.managed_lights)
end
natives["GRAPHICS::_GET_MANAGED_LIGHT_COUNT"] = function()
	local n = 0
	for _ in world.managed_lights do
		n += 1
	end
	return n
end
natives["GRAPHICS::_ADD_MANAGED_LIGHT"] = function()
	local id = world.next_light
	world.next_light += 1
	world.managed_lights[id] = { type = 0, visible = false, x = 0, y = 0, z = 0, dx = 0, dy = -1, dz = 0 }
	return id
end
natives["GRAPHICS::_REMOVE_POSITIONED_LIGHT"] = function(id)
	world.managed_lights[id] = nil
	return 0
end
natives["GRAPHICS::_SET_LIGHT_TYPE"] = function(id, kind)
	assert(world.managed_lights[id] ~= nil, "managed light exists")
	world.managed_lights[id].type = kind
end
natives["GRAPHICS::_SET_LIGHT_POSITION"] = function(id, x, y, z)
	assert(world.managed_lights[id] ~= nil, "managed light exists")
	world.managed_lights[id].x, world.managed_lights[id].y, world.managed_lights[id].z = x, y, z
end
natives["GRAPHICS::_SET_LIGHT_DIRECTION"] = function(id, x, y, z)
	assert(world.managed_lights[id] ~= nil, "managed light exists")
	world.managed_lights[id].dx, world.managed_lights[id].dy, world.managed_lights[id].dz = x, y, z
end
natives["GRAPHICS::_SET_LIGHT_COLOUR"] = function(id, r, g, b)
	assert(world.managed_lights[id] ~= nil, "managed light exists")
	world.managed_lights[id].rgb = { r, g, b }
end
natives["GRAPHICS::_SET_LIGHT_INTENSITY"] = function(id, intensity)
	assert(world.managed_lights[id] ~= nil, "managed light exists")
	world.managed_lights[id].intensity = intensity
end
natives["GRAPHICS::_SET_LIGHT_FALLOFF"] = function(id, falloff)
	assert(world.managed_lights[id] ~= nil, "managed light exists")
	world.managed_lights[id].falloff = falloff
end
natives["GRAPHICS::_SET_LIGHT_VISIBLE"] = function(id, on)
	assert(world.managed_lights[id] ~= nil, "managed light exists")
	world.managed_lights[id].visible = on == true
end
natives["GRAPHICS::_SET_LIGHT_SHADOWS_ENABLED"] = function(id, on)
	assert(world.managed_lights[id] ~= nil, "managed light exists")
	world.managed_lights[id].shadows = on == true
end
natives["PLAYER::_SET_SPOT_LIGHT_INNER_ANGLE"] = function(id, angle)
	assert(world.managed_lights[id] ~= nil, "managed light exists")
	world.managed_lights[id].inner = angle
end
natives["PLAYER::_SET_SPOT_LIGHT_OUTER_ANGLE"] = function(id, angle)
	assert(world.managed_lights[id] ~= nil, "managed light exists")
	world.managed_lights[id].outer = angle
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
	local n = world.ground_n or { 0, 0, 1 }
	buffer.writef32(out_n, 0, n[1])
	buffer.writef32(out_n, 4, n[2])
	buffer.writef32(out_n, 8, n[3])
	return true
end
natives["WATER::GET_WATER_HEIGHT_NO_WAVES"] = function(x, y, z, out)
	assert(type(out) == "buffer", "water height is written to a buffer")
	if world.water_z == nil then
		return false
	end
	buffer.writef32(out, 0, world.water_z)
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
local tick_fns = {}
local hud_fns = {}
local draws = { rects = 0, lines = 0, texts = 0, nan = 0, minx = math.huge, maxx = -math.huge, miny = math.huge, maxy = -math.huge, colors = {} :: { [string]: boolean }, glow_min_r = math.huge, glow_lines = 0, glow_rects = 0, white_lines = 0, red_lines = 0, warm_lines = 0, white_max_y = 0, strings = {} :: { [string]: boolean } }

natives["GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV"] = function(key)
	local name = world.pic_name[key]
	if world.ui_overlay == false or world.skip_hud == true then
		-- VISE UI kit draws atlas glyphs and rects as sprites. Count every piece.
		draws.texts += 1
		draws.rects += 1
		return
	end
	if type(name) == "string" and string.sub(name, 1, 9) == "cinecam_t" then
		draws.texts += 1
		local text = string.match(name, "^cinecam_t%d+:(.*)$")
		if text ~= nil then
			draws.strings[text] = true
		end
	else
		draws.rects += 1
	end
end

vise = {
	log = function(s)
		local line = tostring(s)
		table.insert(world.logs, line)
		print("  [vise.log] " .. line)
	end,
	joaat = function(name)
		local text = string.lower(tostring(name or ""))
		local hash = 0
		for i = 1, #text do
			hash = hash + string.byte(text, i)
			hash = hash + bit32.lshift(hash, 10)
			hash = bit32.bxor(hash, bit32.rshift(hash, 6))
		end
		hash = hash + bit32.lshift(hash, 3)
		hash = bit32.bxor(hash, bit32.rshift(hash, 11))
		hash = hash + bit32.lshift(hash, 15)
		return hash % 4294967296
	end,
	mm3_64 = function(name)
		if name == "le_led_chevron" then
			return OBJ_MODEL
		end
		local Vehicles = require("cinecam_vehicles")
		local hash = Vehicles.hash_for_name(name)
		if hash ~= nil then
			return hash
		end
		return "0x00000000C0FFEE01"
	end,
	on_tick = function(fn)
		table.insert(tick_fns, fn)
		tick_fn = function(dt)
			for i, f in tick_fns do
				if i > 1 or world.tick_dead ~= true then
					f(dt)
				end
			end
		end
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
	story = {
		is_mission_active = function()
			return world.mission == true, nil
		end,
	},
	gameui = {
		phone = {
			is_open = function()
				return world.phone_ui
			end,
		},
		picture_load = function(path, name)
			local key = "pic:" .. tostring(name or path)
			world.pic_name[key] = tostring(name or path)
			return key
		end,
		picture_rgba = function(name, _w, _h, _pixels)
			local key = "pic:" .. tostring(name)
			world.pic_name[key] = tostring(name)
			return key
		end,
		picture_release = function(key)
			world.pic_name[key] = nil
			return true
		end,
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
		resolve = function()
			return true
		end,
		handle_valid = function(h)
			if type(h) == "string" and world.invalid_handles[h] then
				return false
			end
			return type(h) == "string" and #h == 16 and h ~= string.rep("\0", 16)
		end,
		call = function(name, sig, ...)
			local hashes = {
				["0x9F47B86CD5A28148"] = "GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV",
				["0xE374C7EB303387C6"] = "GRAPHICS::SET_SCRIPT_GFX_DRAW_ORDER",
				["0x030EFF3E882056A7"] = "MISC::GET_FRAME_COUNT",
				["0xB7AE79EB148BBA50"] = "GRAPHICS::GET_ACTUAL_SCREEN_RESOLUTION",
				["0x42128CC45D5AE796"] = "GRAPHICS::_IS_TEXTURE_IN_DICT",
			}
			local key = hashes[name] or name
			local fn = natives[key]
			if fn == nil then
				error("mock: unknown native " .. name)
			end
			if world.native_counts ~= nil then
				world.native_counts[key] = (world.native_counts[key] or 0) + 1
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
		pad_just_pressed = function(name)
			return world.pads[name] == true and not world.prev_pads[name]
		end,
		pad_axis = function(name)
			return world.axes[name] or 0
		end,
		pad_backend = function()
			return world.pad_backend
		end,
		pad_type = function()
			return world.pad_type
		end,
	},
	ui = {
		available = function()
			return world.ui_overlay ~= false
		end,
		on_hud = function(fn)
			table.insert(hud_fns, fn)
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
		draw_text = function(_, _, s)
			draws.texts += 1
			if type(s) == "string" then
				draws.strings[s] = true
			end
		end,
		draw_image = function()
			draws.images = (draws.images or 0) + 1
			return true
		end,
	},
}

local function reset_draws()
	draws.rects, draws.lines, draws.texts = 0, 0, 0
	table.clear(draws.colors)
	table.clear(draws.strings)
	draws.glow_min_r, draws.glow_lines, draws.glow_rects = math.huge, 0, 0
	draws.white_lines, draws.red_lines, draws.warm_lines, draws.white_max_y = 0, 0, 0, 0
	draws.minx, draws.maxx, draws.miny, draws.maxy = math.huge, -math.huge, math.huge, -math.huge
end

local apply_lod_pending: () -> ()
local sample_pop: () -> ()

local DT = 1 / 60
local function tick(n: number?)
	for _ = 1, n or 1 do
		update_gameplay_cam()
		table.clear(world.disabled)
		table.clear(world.enabled)
		table.clear(world.lights)
		world.ticks += 1
		table.clear(world.ghosts)
		world.lod_rewrite = false
		world.lod_scale = nil
		world.lod_scale = nil
		-- A streaming reset is visible on GET. If GET is still lagging behind a SET, the
		-- drop would be indistinguishable from that lag, so the mock waits until GET has caught up.
		-- Apply the lagging SET after the reset check, so a confirm that lands on a reset tick
		-- is still visible to the camera instead of being wiped before GET.
		if world.lod_reset_every > 0 and world.cam.rendering and world.ticks % world.lod_reset_every == 0 then
			local seen = world.lod[world.veh_handle]
			if seen ~= nil and seen >= 400 then
				world.lod[world.veh_handle] = world.lod_default
				world.lod_mesh[world.veh_handle] = world.lod_default
			end
		end
		apply_lod_pending()
		reset_draws()
		tick_fn(DT)
		sample_pop()
		if world.skip_hud ~= true then
			for _, fn in hud_fns do
				fn()
			end
		end
		table.clear(world.prev)
		for k, v in world.keys do
			world.prev[k] = v
		end
		table.clear(world.prev_pads)
		for k, v in world.pads do
			world.prev_pads[k] = v
		end
		world.mouse_pulse, world.brake_pulse = false, false
	end
end

-- The player moves the mouse: the game turns its hidden camera, and the look control reads it.
local function mouse_look(yaw: number, pitch: number?)
	world.gp_yaw += yaw
	world.gp_pitch += pitch or 0
	world.mouse_pulse = true
end

-- The player backs the car up: it rolls against its nose with reverse held. Gas wins over it.
local function back_up(speed: number)
	world.car.x -= world.fwd.x * speed / 60
	world.car.y -= world.fwd.y * speed / 60
	world.brake_pulse = true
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

-- Roof and belly stay inside the frame, not only the body middle.
local function body_in_frame(margin: number?): boolean
	local m = margin or 0.04
	local c = world.car
	local roof_ok, _, roof_y = truth_project(c.x, c.y, c.z + world.bbox[6])
	local belly_ok, _, belly_y = truth_project(c.x, c.y, c.z + world.bbox[3])
	local mid_ok = car_in_frame(m)
	return mid_ok and roof_ok and belly_ok and roof_y >= m and belly_y <= 1 - m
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

-- Distance from a world point to the car body. Negative means the point is inside the box.
local function dist_to_body(px: number, py: number, pz: number): number
	local b, c = world.bbox, world.car
	local fx, fy, fz = world.fwd.x, world.fwd.y, world.fwd.z
	local flen = math.sqrt(fx * fx + fy * fy + fz * fz)
	if flen < 1e-6 then
		fx, fy, fz = 0, 1, 0
	else
		fx, fy, fz = fx / flen, fy / flen, fz / flen
	end
	local hx, hy = fx, fy
	local hlen = math.sqrt(hx * hx + hy * hy)
	if hlen < 1e-6 then
		hx, hy = 0, 1
	else
		hx, hy = hx / hlen, hy / hlen
	end
	local rx, ry, rz = hy, -hx, 0
	local ux, uy, uz = ry * fz, -rx * fz, rx * hy - ry * hx
	local ulen = math.sqrt(ux * ux + uy * uy + uz * uz)
	if ulen < 1e-6 then
		ux, uy, uz = 0, 0, 1
	else
		ux, uy, uz = ux / ulen, uy / ulen, uz / ulen
	end
	local lean = world.lean or 0
	if math.abs(lean) > 1e-4 then
		local lc, ls = math.cos(lean), math.sin(lean)
		local nrx, nry, nrz = rx * lc - ux * ls, ry * lc - uy * ls, rz * lc - uz * ls
		ux, uy, uz = ux * lc + rx * ls, uy * lc + ry * ls, uz * lc + rz * ls
		rx, ry, rz = nrx, nry, nrz
	end
	local dx, dy, dz = px - c.x, py - c.y, pz - c.z
	local lx = dx * rx + dy * ry + dz * rz
	local ly = dx * fx + dy * fy + dz * fz
	local lz = dx * ux + dy * uy + dz * uz
	local qx = math.max(b[1] - lx, 0, lx - b[4])
	local qy = math.max(b[2] - ly, 0, ly - b[5])
	local qz = math.max(b[3] - lz, 0, lz - b[6])
	if qx == 0 and qy == 0 and qz == 0 then
		local inside = math.min(lx - b[1], b[4] - lx, ly - b[2], b[5] - ly, lz - b[3], b[6] - lz)
		return -inside
	end
	return math.sqrt(qx * qx + qy * qy + qz * qz)
end

function apply_lod_pending()
	local keep = {}
	for _, item in world.lod_pending do
		item.left -= 1
		if item.left <= 0 then
			world.lod[item.ent] = item.dist
			world.lod_mesh[item.ent] = item.dist
		else
			table.insert(keep, item)
		end
	end
	world.lod_pending = keep
end

local function hd_covers(x: number, y: number, z: number): boolean
	if world.hd == nil then
		return false
	end
	local dx, dy, dz = x - world.hd[1], y - world.hd[2], z - world.hd[3]
	return math.sqrt(dx * dx + dy * dy + dz * dz) <= (world.hd[4] or 0) + 0.05
end

local function hd_covers_near_road(): boolean
	if not hd_covers(world.car.x, world.car.y, world.car.z) then
		return false
	end
	local fx, fy = world.fwd.x, world.fwd.y
	local hlen = math.sqrt(fx * fx + fy * fy)
	if hlen < 1e-4 then
		fx, fy = 0.0, 1.0
	else
		fx, fy = fx / hlen, fy / hlen
	end
	return hd_covers(world.car.x + fx * 3.05, world.car.y + fy * 3.05, world.car.z)
end

local function note_pop(reason: string)
	world.pop_count += 1
	if #world.pop_log < 12 then
		local c = world.cam
		table.insert(
			world.pop_log,
			string.format(
				"%s | %s, %s | cam %.2f %.2f %.2f dist %.3f clip %.3f lod %s focus %s hd %s collide %s",
				reason,
				world.pop_preset,
				world.pop_body,
				c.x,
				c.y,
				c.z,
				dist_to_body(c.x, c.y, c.z),
				world.near_clip or -1,
				tostring(world.lod_mesh[world.veh_handle] or world.lod[world.veh_handle] or world.lod_default),
				tostring(world.stream_focus),
				if world.hd ~= nil then "on" else "off",
				if cam_clear() then "clear" else "hit"
			)
		)
	end
end

-- Vanilla never pops. CineCam pops when the script camera clips the body, or when it
-- writes streaming, LOD, focus or HD state the game should own.
function sample_pop()
	if not world.pop_oracle then
		return
	end
	if not world.cam.rendering then
		return
	end
	local c = world.cam
	local dist = dist_to_body(c.x, c.y, c.z)
	local clip = (world.near_clip or 0.05) + world.mesh_margin
	if dist < 0 then
		note_pop("camera inside the body")
	elseif dist < clip then
		note_pop(string.format("near plane clips the mesh (%.3f m, need %.3f m)", dist, clip))
	end
	if world.streaming_fn ~= nil and world.streaming_fn() then
		note_pop("Camera.streaming reported a hold")
	end
	if world.stream_focus ~= nil or world.focus_pos ~= nil or world.hd ~= nil
		or world.stream_cam ~= nil
		or (world.stream_frustum ~= nil and world.stream_frustum[1] == true)
		or world.lod_scale ~= nil or world.far_draw then
		note_pop("CineCam steered streaming the game should own")
	end
	local mesh = world.lod_mesh[world.veh_handle]
	if mesh ~= nil and mesh ~= world.lod_default then
		note_pop(string.format("CineCam rewrote the car LOD (%d)", mesh))
	end
	if world.lod_rewrite then
		note_pop("LOD rewrite rebuilt the HD mesh")
	end
end

local function reset_pop()
	world.pop_count = 0
	table.clear(world.pop_log)
end

local function pop_report(): string
	if world.pop_count == 0 then
		return "clear"
	end
	return string.format("%d pops, first: %s", world.pop_count, world.pop_log[1] or "?")
end

return function(require)
	local Config = require("cinecam_config")
	local Route = require("cinecam_route")
	local Arrows = require("cinecam_arrows")
	local Raster = require("cinecam_raster")
	local Combat = require("cinecam_combat")
	local Scene = require("cinecam_scene")
	require("cinecam_main")
	world.streaming_fn = require("cinecam_camera").streaming

	print("-- load")
	check(tick_fn ~= nil and hud_fn ~= nil, "entry registered on_tick and on_hud")
	check(Config.get("mission_color") == "#FF69B4" and Config.get("waypoint_color") == "#5AC8FA", "default colors")
	check(Config.get("menu_key").code == 0x71 and Config.get("cam_key").code == 0x72, "F2 / F3 defaults")
	check(Config.get("ui_theme") == "xmas", "a fresh start uses the Christmas theme")
	check(Config.set("ui_theme", "newyear") and Config.get("ui_theme") == "newyear", "New Year 2027 is an overlay theme")
	Config.reset("ui_theme")
	check(Config.get("cam_input") == "controller", "Input mode starts on Controller")
	check(Config.get("cam_autocenter") == "console", "Auto-center starts on Console")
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
	check(world.enabled[0xA987235F] == true and world.enabled[0xD2047988] == true, "driving keeps mouse look enabled so the game stays on 1:1 look")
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
			if not f.o.highlight or not rgb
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

	print("-- cutscenes and scripted scenes: CineCam stands down completely")
	local function scene_gone(label: string)
		check(not world.cam.rendering and not world.cam.exists, label .. ": the CineCam camera is gone")
		check(#shown("arrow") == 0 and #shown("road") == 0, label .. ": arrows and the road band vanish at once")
		check(draws.lines == 0 and draws.rects == 0, label .. ": nothing is drawn on the overlay")
	end
	local function arrows_back(): boolean
		return #shown("arrow") == Config.get("arrow_count") * 2
	end
	check(world.cam.rendering and arrows_back(), "CineCam and the arrows are showing before the cutscene")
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
	check(not world.cam.rendering, "CineCam waits a moment after the cutscene in case another shot follows")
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
	check(#world.render_log == renders, "CineCam never switches script cameras off under a mission's own camera")
	world.scene_cam = nil
	tick(90)
	check(world.cam.rendering and last_render().on == true, "CineCam comes back once the mission camera lets go")
	tick(90)

	-- CineCam switched off: a mission camera still hides the arrows and the road band.
	press(0x72)
	tick(240) -- past the handoff grace, and the toast is gone
	check(not world.cam.rendering and arrows_back(), string.format("CineCam off by its key, the arrows still show (%d arrows, %s)", #shown("arrow"), Scene.status()))
	world.scene_cam = 91
	tick(2)
	scene_gone("mission camera with CineCam off")
	world.scene_cam = nil
	tick(90)
	check(arrows_back() and not world.cam.rendering, "the arrows return and CineCam stays off as it was")
	press(0x72)
	tick(240)
	check(world.cam.rendering, "CineCam turns back on by its key")

	world.fade = "fading_out"
	tick(2)
	scene_gone("fade to black")
	world.fade = "out"
	tick(60)
	world.fade = "fading_in"
	tick(90)
	check(not world.cam.rendering, "CineCam stays off while the screen fades back in")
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
	local mid_x, mid_y = world.cam.x, world.cam.y
	world.driveby = true
	tick(1)
	check(world.cam.rendering, "aiming mid-blend keeps the shot on screen and reverses from where it is")
	local reverse_jump = math.sqrt((world.cam.x - mid_x) ^ 2 + (world.cam.y - mid_y) ^ 2)
	check(reverse_jump < 1.5, string.format("the reverse starts on the shot already showing (%.2f m)", reverse_jump))
	world.driveby = false
	tick(120)
	check(world.cam.rendering, "CineCam view restored after the reversal")

	print("-- reverse flip")
	local yaw_forward = world.cam.yaw
	for _ = 1, 180 do
		back_up(4)
		tick()
	end
	check(world.cam.rendering, "a chase preset keeps CineCam on screen while reversing")
	check(world.cam.y > world.car.y, string.format("reverse flip swings the chase camera to the front (cam y %.1f, car y %.1f)", world.cam.y, world.car.y))
	local reverse_cuts = 0
	local reverse_was = world.cam.rendering
	for i = 1, 90 do
		-- Crawl, pause and slide while reverse stays held. The preset shot stays on screen.
		if i % 3 == 0 then
			world.car.x += 0.35 / 60
		elseif i % 3 == 1 then
			back_up(0.4)
		else
			back_up(0.2)
		end
		tick()
		if world.cam.rendering ~= reverse_was then
			reverse_cuts += 1
			reverse_was = world.cam.rendering
		end
	end
	check(world.cam.rendering and reverse_cuts == 0, string.format("crawling and sliding in reverse keep the chase camera (%d cuts)", reverse_cuts))
	world.gas = true
	for _ = 1, 90 do
		world.car.y += 6 / 60
		tick()
	end
	check(world.cam.rendering, "gas brings the chase camera back behind the car")
	local turned = math.abs(((world.cam.yaw - yaw_forward + 180) % 360) - 180)
	check(turned < 40, string.format("gas eases the camera back behind the car (%.0f deg)", turned))
	world.gas = false
	for _ = 1, 120 do
		world.car.y += 6 / 60
		tick()
	end
	turned = math.abs(((world.cam.yaw - yaw_forward + 180) % 360) - 180)
	check(turned < 20, string.format("camera returns behind when driving forward (%.0f deg)", turned))
	Config.set("cam_reverse_flip", false)
	for _ = 1, 180 do
		back_up(4)
		tick()
	end
	check(world.cam.rendering and world.cam.y < world.car.y, "Reverse flip Off keeps the chase camera behind the car")
	world.gas = true
	for _ = 1, 90 do
		world.car.y += 6 / 60
		tick()
	end
	world.gas = false
	Config.reset("cam_reverse_flip")
	tick(40)
	local Presets = require("cinecam_presets")
	local saved_ok = Presets.save_new("Reverse user")
	check(saved_ok and Presets.active_key() ~= nil and string.sub(Presets.active_key() :: string, 1, 2) == "u:", "a user preset is active for reverse")
	for _ = 1, 180 do
		back_up(4)
		tick()
	end
	check(world.cam.rendering and world.cam.y > world.car.y, "a saved user preset keeps CineCam reverse")
	world.gas = true
	for _ = 1, 90 do
		world.car.y += 6 / 60
		tick()
	end
	world.gas = false
	Presets.delete_active()
	Presets.reset_to_default()
	tick(80)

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
	-- Hold a look, then reverse. The chase camera stays, and the flip waits until look is home.
	for _ = 1, 20 do
		mouse_look(4.5)
		world.look_lr = 1
		world.axes.RX = 1
		tick()
	end
	tick(8)
	local held_look = yaw_off_car()
	check(math.abs(held_look) > 70, string.format("look is held before reverse (%.0f deg)", held_look))
	world.look_lr, world.axes.RX = 0, 0
	for _ = 1, 120 do
		back_up(4)
		tick()
	end
	check(world.cam.rendering, "reverse keeps the chase camera even after a look")
	settle_chase()
	for i = 1, 150 do
		back_up(4)
		world.axes.RX = 1
		world.look_lr = 1
		mouse_look(3)
		tick()
	end
	world.axes.RX, world.look_lr = 0, 0
	check(world.cam.rendering, "holding look while reversing keeps the chase camera")
	-- Hidden camera swings 180 while reversing, with no look input. That is the game, not the player.
	settle_chase()
	for i = 1, 240 do
		back_up(4)
		world.gp_yaw = car_yaw_deg() + math.min(180, i * 3)
		tick()
	end
	check(world.cam.rendering, "a game reverse swing leaves the chase camera on screen")
	world.gas = true
	for i = 1, 90 do
		world.car.y += 6 / 60
		world.gp_yaw = car_yaw_deg() + math.max(0, 180 - i * 4)
		tick()
	end
	check(world.cam.rendering, "gas restores chase after a game reverse swing")
	check(math.abs(yaw_off_car()) < 20, string.format("gas restores chase after a game reverse swing (%.0f deg)", yaw_off_car()))
	world.gas = false
	-- Look while reversing, then gas. The shot comes home without wrapping around.
	settle_chase()
	for _ = 1, 180 do
		back_up(4)
		tick()
	end
	world.axes.RX = 1
	for _ = 1, 24 do
		back_up(4)
		mouse_look(3)
		tick()
	end
	world.axes.RX = 0
	check(world.cam.rendering, "look while reversing stays on the chase camera")
	world.gas = true
	local worst_gas, prev_yaw = 0.0, world.cam.yaw
	for _ = 1, 20 do
		world.car.y += 6 / 60
		tick()
		worst_gas = math.max(worst_gas, math.abs(((world.cam.yaw - prev_yaw + 180) % 360) - 180))
		prev_yaw = world.cam.yaw
	end
	for _ = 1, 70 do
		world.car.y += 6 / 60
		tick()
	end
	check(world.cam.rendering, "gas after looking in reverse brings the chase camera back")
	world.gas = false
	-- Gas while the car is still rolling backward starts the return.
	settle_chase()
	for _ = 1, 180 do
		back_up(4)
		tick()
	end
	check(world.cam.rendering and world.cam.y > world.car.y, "reverse is on the chase camera before gas")
	world.gas = true
	for _ = 1, 40 do
		back_up(2)
		tick()
	end
	check(world.cam.rendering, "gas starts the chase return even while still rolling back")
	for _ = 1, 90 do
		world.car.y += 6 / 60
		tick()
	end
	check(math.abs(yaw_off_car()) < 20, string.format("then chase is restored (%.0f deg)", yaw_off_car()))
	world.gas = false
	-- Reverse look stays on the chase camera.
	settle_chase()
	for _ = 1, 240 do
		back_up(4)
		tick()
	end
	world.axes.RX = 1
	world.look_lr = 1
	for _ = 1, 24 do
		back_up(4)
		tick()
	end
	world.axes.RX, world.look_lr = 0, 0
	check(world.cam.rendering, "a still hidden camera leaves reverse look on the chase camera")
	world.axes.RX = 1
	world.look_lr = 1
	for _ = 1, 24 do
		back_up(4)
		mouse_look(3)
		tick()
	end
	world.axes.RX, world.look_lr = 0, 0
	check(world.cam.rendering, "reverse look stays on the chase camera")
	-- The hidden camera can stay on the reverse shot after gas. Chase look must not lock there.
	settle_chase()
	for i = 1, 240 do
		back_up(4)
		world.gp_yaw = car_yaw_deg() + math.min(180, i * 3)
		tick()
	end
	world.gas = true
	for _ = 1, 120 do
		world.car.y += 6 / 60
		world.gp_yaw = car_yaw_deg() + 180
		tick()
	end
	check(world.cam.rendering, "gas brings chase back after reverse")
	check(math.abs(yaw_off_car()) < 25, string.format("gas does not lock chase look on a hidden reverse camera (%.0f deg)", yaw_off_car()))
	world.gas = false
	world.gp_yaw = car_yaw_deg()
	settle_chase()

	print("-- menu")
	press(0x71)
	check(draws.texts > 5, "F2 opens the menu on Camera")
	check(draws.strings["V2.1.1"] == true, "the header shows V2.1.1")
	tick()
	check(world.disabled[0x4CF871D0] == true, "the open menu keeps the phone button from the game")
	check(world.disabled[0x580C4473] == true, "the open menu keeps D-pad Down from the game")
	check(world.disabled[0xF1301666] == true, "the open menu keeps D-pad Right from the headlights")
	check(world.disabled[0xF1E2852C] == true, "the open menu keeps the left stick from steering")
	check(world.disabled[0xD9D0E1C0] == true, "the open menu keeps A from jumping")
	check(world.disabled[0x5B9FD4E2] == true, "the open menu keeps throttle from the game")
	check(world.disabled[0x6E1F639B] == true, "the open menu keeps brake from the game")
	press(0x26) -- up onto the tab row
	press(0x27) -- Navigation
	press(0x28) -- Turn arrows
	press(0x28) -- Road line
	press(0x28) -- Mission color
	press(0x27)
	check(Config.get("mission_color") == "#5AC8FA", "color preset cycles: " .. tostring(Config.get("mission_color")))
	press(0x28) -- Waypoint color
	press(0x28)
	press(0x28)
	press(0x28)
	press(0x28)
	press(0x28)
	press(0x28)
	press(0x28)
	press(0x28) -- Custom colors
	press(0x0D)
	press(0x28) -- Mission red
	press(0x25) -- Left: red - 5
	check(Config.get("mission_color") == "#55C8FA", "RGB channel edits the hex: " .. tostring(Config.get("mission_color")))
	press(0x08) -- back to Navigation
	require("cinecam_menu").open("more")
	press(0x28) -- Overlay theme
	press(0x28) -- Units
	press(0x28) -- Camera extras
	press(0x28) -- Input
	press(0x0D)
	require("cinecam_menu").open("input")
	press(0x27)
	check(Config.get("cam_input") == "mkb", "More > Input reaches Input mode")
	check(Config.get("cam_autocenter") == "off", "MKB sets Auto-center to Off")
	press(0x25) -- back to Controller
	check(Config.get("cam_input") == "controller", "Input mode returns to Controller")
	check(Config.get("cam_autocenter") == "console", "Controller puts Auto-center back on Console")
	require("cinecam_menu").open("camera_extras")
	press(0x27) -- Mode starts on Hotkey in this harness
	check(Config.get("cam_mode") == "auto", "menu changes the camera mode")
	press(0x28) -- garages and shops
	press(0x28) -- passenger
	press(0x28) -- reverse
	press(0x28) -- collision
	press(0x28) -- look around
	press(0x28) -- Auto-center
	press(0x27)
	check(Config.get("cam_autocenter") == "off", "More still reaches Auto-center")
	press(0x25) -- back to Console
	require("cinecam_menu").open("hotkeys")
	press(0x0D) -- Rebind "Open menu"
	tick(3) -- release stage
	press(0x78) -- F9
	check(Config.get("menu_key").code == 0x78, "menu key rebound to F9")
	tick(40)
	check(world.storage["menu_key"] ~= nil and world.storage["menu_key"].code == 0x78, "rebind saved to storage")
	check(world.storage["mission_color"] == "#55C8FA", "custom color saved to storage")
	press(0x1B)
	check(draws.texts <= 2, "Esc closes the menu")
	tick()
	check(world.disabled[0x4CF871D0] ~= true, "closing the menu gives the phone button back")
	check(world.disabled[0x5B9FD4E2] ~= true, "closing the menu gives throttle back")
	check(world.disabled[0xA987235F] ~= true and world.disabled[0xD2047988] ~= true, "closing the menu gives mouse look back")
	check(world.enabled[0xA987235F] == true and world.enabled[0xD2047988] == true, "closing the menu re-enables mouse look")
	press(0x78) -- open again with F9
	press(0x78)
	check(draws.texts <= 2, "F9 now closes the menu")
	world.ui_overlay = false
	require("cinecam_menu").open("camera")
	tick()
	check(draws.texts > 5, "the menu still draws when VISE skipped the overlay")
	check(draws.rects > 5, "the VISE UI kit menu still draws its panel")
	require("cinecam_menu").close()
	world.ui_overlay = true
	world.skip_hud = true
	require("cinecam_menu").open("camera")
	tick(12)
	check(draws.texts > 5, "the menu still draws when the overlay HUD never runs")
	check(draws.rects > 5, "the silent-overlay kit menu still draws its panel")
	require("cinecam_menu").close()
	world.skip_hud = false
	tick()
	Config.set("cam_mode", "auto")
	Config.set("road_enabled", true)
	Config.set("cam_autocenter", "console")

	print("-- controller sticks in the menu")
	local function stick_tap(name: string, v: number)
		world.axes[name] = v
		tick()
		world.axes[name] = 0
		tick()
	end
	press(0x78) -- open
	stick_tap("LY", 1) -- up onto the tab row
	stick_tap("LX", 1) -- Navigation
	stick_tap("LY", -1) -- Turn arrows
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

	print("-- mouse and typed names in the menu")
	local Menu = require("cinecam_menu")
	local Presets = require("cinecam_presets")
	press(0x78) -- open on Controller
	tick()
	local _, _, controller_cursor = Menu.cursor()
	check(not controller_cursor, "Controller menu hides the pointer")
	press(0x78)
	tick()
	Config.set("cam_input", "mkb")
	local function menu_metrics()
		local s = 1
		local menu_w = 460
		local x = 32
		local y = math.floor(0.036 * 1080)
		local header_h = math.floor(math.clamp(0.11 * 1080, 84, 124 * s))
		local tab_h = math.floor(math.clamp(0.034 * 1080, 26, 38 * s))
		local row_h = math.floor(math.clamp(0.035 * 1080, 27, 40 * s))
		local list_y = y + header_h + tab_h
		return x, list_y, row_h, menu_w, tab_h, y, header_h
	end
	local function point_cursor(px: number, py: number)
		local gain = 720
		for _ = 1, 160 do
			local x, y = Menu.cursor()
			local dx, dy = px - x, py - y
			if math.abs(dx) <= 2 and math.abs(dy) <= 2 then
				world.look_lr, world.look_ud = 0, 0
				tick()
				return
			end
			world.look_lr = math.clamp(dx / gain, -1, 1)
			world.look_ud = math.clamp(dy / gain, -1, 1)
			tick()
		end
		world.look_lr, world.look_ud = 0, 0
		tick()
	end
	local gp_yaw_before, gp_pitch_before = world.gp_yaw, world.gp_pitch
	world.cursor_x, world.cursor_y = 0.5, 0.5
	press(0x78) -- open
	tick()
	check(world.disabled[0x07CE1E61] == true, "the open menu keeps left click from firing a weapon")
	check(world.disabled[0x5B9FD4E2] == true, "the open menu keeps throttle from the game")
	check(world.disabled[0x6E1F639B] == true, "the open menu keeps brake from the game")
	check(world.disabled[0xA987235F] == true, "the open menu keeps mouse look from the game")
	local _, _, cursor_on = Menu.cursor()
	check(cursor_on, "the open menu shows a pointer")
	check(draws.lines >= 3, "the open menu draws the pointer")
	local mx, list_y, row_h = menu_metrics()
	Menu.open("navigation")
	tick()
	local arrows_before = Config.get("arrows_enabled")
	point_cursor(mx + 80, list_y + row_h * 0.5)
	press(0x01)
	check(Config.get("arrows_enabled") ~= arrows_before, "clicking Turn arrows toggles it")
	press(0x01)
	check(Config.get("arrows_enabled") == arrows_before, "a second click puts Turn arrows back")
	Menu.open("camera")
	tick()
	local dist_before = Config.get("cam_distance")
	local dist_y = list_y + 4 * row_h + row_h * 0.5
	local right = mx + 460 - 14
	local label = Config.format("cam_distance")
	local bar_w = 92
	local bar_x0 = right - #label * 7 - 12 - bar_w
	point_cursor(bar_x0, dist_y)
	press(0x01)
	check(math.abs(Config.get("cam_distance") - 1.2) < 0.05, string.format("clicking the Distance bar sets the low end (%.2f m)", Config.get("cam_distance")))
	Config.set("cam_distance", dist_before)
	-- Save preset asks for a name. Type one, then Enter.
	local save_y = list_y + 11 * row_h + row_h * 0.5
	point_cursor(mx + 80, save_y)
	press(0x01)
	press(0x4E) -- n, replaces the suggested Custom name
	press(0x49)
	press(0x47)
	press(0x48)
	press(0x54)
	press(0x20)
	press(0x52)
	press(0x55)
	press(0x4E)
	press(0x0D)
	check(Presets.label() == "night run", "typed preset name is saved: " .. Presets.label())
	local ok_rename = Presets.rename_active("Night chase")
	check(ok_rename and Presets.label() == "Night chase", "rename_active changes the custom name")
	Presets.delete_active()
	Presets.reset_to_default()
	-- Hex typing on Navigation > Custom colors
	Menu.open("colors")
	tick()
	local hex_y = list_y + 4 * row_h + row_h * 0.5 -- Mission hex is the 5th colors row
	point_cursor(mx + 80, hex_y)
	press(0x01)
	press(0x31)
	press(0x32)
	press(0x33)
	press(0x41)
	press(0x42)
	press(0x43)
	press(0x0D)
	check(Config.get("mission_color") == "#123ABC", "typed hex sets the mission color: " .. tostring(Config.get("mission_color")))
	Config.set("mission_color", "#55C8FA")
	-- A free Windows cursor reports its screen position. Follow that pointer.
	Menu.open("navigation")
	tick()
	local os_arrows = Config.get("arrows_enabled")
	world.cursor_x = (mx + 80) / 1920
	world.cursor_y = (list_y + row_h * 0.5) / 1080
	tick()
	press(0x01)
	check(Config.get("arrows_enabled") ~= os_arrows, "clicking with the Windows cursor toggles Turn arrows")
	press(0x01)
	world.cursor_x, world.cursor_y = 1910, 1070
	tick()
	local edge_x, edge_y = Menu.cursor()
	check(edge_x > 1800 and edge_y > 1000, string.format("pixel cursor reaches the far corner (%.0f, %.0f)", edge_x, edge_y))
	world.cursor_x, world.cursor_y = 0.5, 0.5
	Menu.open("camera")
	tick()
	point_cursor(1900, 1060)
	local look_x, look_y = Menu.cursor()
	check(look_x > 1800 and look_y > 1000, string.format("mouse look can move the pointer across the screen (%.0f, %.0f)", look_x, look_y))
	-- vise-mnk maps mouse look onto the virtual right stick.
	world.look_lr, world.look_ud = 0, 0
	world.cursor_x, world.cursor_y = 0.5, 0.5
	Menu.open("camera")
	tick()
	local stick_x0 = Menu.cursor()
	world.axes.RX = 0.8
	tick(8)
	world.axes.RX = 0
	tick()
	local stick_x1 = Menu.cursor()
	check(stick_x1 > stick_x0 + 40, string.format("virtual right-stick mouse moves the menu pointer (%.0f -> %.0f)", stick_x0, stick_x1))
	press(0x1B)
	world.look_lr, world.look_ud = 0, 0
	world.cursor_x, world.cursor_y = 0.5, 0.5
	tick()
	check(not Menu.is_open(), "Esc still closes the menu after mouse use")
	Config.set("cam_input", "controller")
	world.gp_yaw, world.gp_pitch = gp_yaw_before, gp_pitch_before
	tick(10)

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
	require("cinecam_road").reset() -- pieces laid during the jitter tests stay where they were put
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
	local highlight_marks = {}
	for _, f in shown() do
		highlight_marks[f.h] = { tick = f.o.highlight_tick, alpha = f.o.alpha }
	end
	tick(8)
	local highlight_again = 0
	for _, f in shown() do
		local mark = highlight_marks[f.h]
		if mark ~= nil and mark.alpha == f.o.alpha and (f.o.highlight_tick or 0) > (mark.tick or 0) then
			highlight_again += 1
		end
	end
	check(highlight_again == 0 and glowing("road", 3, 2, 1) and glowing("arrow", 3, 2, 1), string.format("a steady piece keeps its highlight without a new submission (%d resubmits)", highlight_again))
	Config.set("arrows_enabled", false)
	Config.set("road_enabled", false)
	tick(30)
	check(#shown() == 0 and Route.current().source == nil, "both off: nothing shown and the route is not read")
	Config.set("arrows_enabled", true)
	Config.set("road_enabled", true)
	world.car.x, world.car.y = 0, 40
	Arrows.reset()
	tick(60)

	print("-- road band on water")
	world.water_z = 30.0
	require("cinecam_road").reset()
	tick(90)
	local wet = shown("road")
	local lifted = #wet > 0
	local wet_bottom = wet[1] and wet[1].bottom or 0
	for _, f in wet do
		lifted = lifted and f.fz > 0.99 and f.bottom >= 30.04 and f.bottom <= 30.15
		wet_bottom = math.min(wet_bottom, f.bottom)
	end
	check(lifted, string.format("on water the band sits just above the surface (bottom %.2f m)", wet_bottom))
	world.ground_z = 10.0 -- seabed under the route
	require("cinecam_road").reset()
	tick(90)
	local seabed = shown("road")
	local on_water = #seabed > 0
	local seabed_bottom = seabed[1] and seabed[1].bottom or 0
	for _, f in seabed do
		on_water = on_water and f.bottom >= 30.04 and f.bottom <= 30.15
		seabed_bottom = math.min(seabed_bottom, f.bottom)
	end
	check(on_water, string.format("a seabed under the route does not pull the band down (bottom %.2f m)", seabed_bottom))
	world.ground_z = 30.0
	world.water_z = 24.0 -- water under a road, not the surface the band lies on
	require("cinecam_road").reset()
	tick(90)
	local dry = shown("road")
	local on_road = #dry > 0
	for _, f in dry do
		on_road = on_road and f.bottom >= world.ground_z and f.bottom <= world.ground_z + 0.06
	end
	check(on_road, "water under the road leaves the band on the asphalt")
	world.water_z = nil
	require("cinecam_road").reset()
	world.car.x, world.car.y = 0, 40
	Arrows.reset()
	tick(60)

	print("-- VISE Menu pages")
	check(world.menu_json ~= nil and string.find(world.menu_json, "CineCam: Camera", 1, true) ~= nil
		and string.find(world.menu_json, "cinecam.arrows", 1, true) ~= nil
		and string.find(world.menu_json, "cinecam.input", 1, true) ~= nil
		and string.find(world.menu_json, "CineCam: About", 1, true) ~= nil
		and string.find(world.menu_json, "HungryBamba", 1, true) ~= nil, "pages published to VISE Menu")
	world.menu_cmd = '{"session":"s1","seq":1,"menu_id":"cinecam.arrows","item_id":"arrows_enabled","type":"toggle","value":false}'
	tick(2)
	check(Config.get("arrows_enabled") == false, "VISE Menu toggle turns the arrows off")
	world.menu_cmd = '{"session":"s1","seq":2,"menu_id":"cinecam.arrows","item_id":"arrows_enabled","type":"toggle","value":true}'
	tick(2)
	local before = Config.get("show_distance")
	world.menu_cmd = '{"session":"s1","seq":3,"menu_id":"cinecam.arrows","item_id":"show_distance.up","type":"action"}'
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
	world.fwd.x, world.fwd.y = 0, 1
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = Config.get("cam_pitch")
	world.look_lr, world.look_ud = 0, 0
	world.axes.RX, world.axes.RY = 0, 0
	tick(30)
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
	-- Bug 1: the hidden camera stays put while the car turns; CineCam must stay centred anyway.
	drive(120, 0.75) -- a 90 degree turn over 2 s, no look input
	drive(45) -- the drone's own follow lag settles once the turn ends
	check(math.abs(yaw_offset()) < 4, string.format("stays centred through a turn with no look input (%.1f deg off)", yaw_offset()))
	world.fwd.x, world.fwd.y = 0, 1
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = Config.get("cam_pitch")
	drive(40)
	-- Mouse input orbits the camera.
	for _ = 1, 20 do
		mouse_look(4.5)
		tick()
	end
	tick(10)
	check(math.abs(yaw_offset() - 90) < 8, string.format("mouse movement swings the camera 90 deg (%.0f deg)", yaw_offset()))
	local pitch_before_look = world.cam.pitch
	for _ = 1, 12 do
		mouse_look(0, 1.0)
		tick()
	end
	check(world.cam.pitch > pitch_before_look + 6, string.format("mouse up and down follow the game look (%.1f -> %.1f deg)", pitch_before_look, world.cam.pitch))
	check(next(world.disabled) == nil, "looking around never disables a game control")
	check(world.enabled[0xA987235F] == true and world.enabled[0xD2047988] == true, "looking around keeps mouse look enabled")
	local snap_from = yaw_offset()
	world.look_lr = 0.45
	mouse_look(6)
	tick()
	world.look_lr = 0
	check(math.abs(yaw_offset() - snap_from) > 4, string.format("mouse look follows the game camera on the same tick (%.1f deg)", yaw_offset() - snap_from))
	check(math.abs(((world.cam.yaw - world.gp_yaw + 180) % 360) - 180) < 8, string.format("script camera yaw matches the gameplay camera yaw on the same tick (cam %.1f, game %.1f)", world.cam.yaw, world.gp_yaw))
	-- Native mouse and vise-mnk: the hidden camera can sit still while CineCam is on screen.
	local function reset_look()
		world.fwd.x, world.fwd.y = 0, 1
		world.gp_yaw = car_yaw_deg()
		world.gp_pitch = Config.get("cam_pitch")
		world.look_lr, world.look_ud = 0, 0
		world.axes.RX, world.axes.RY = 0, 0
		world.gas, world.brake = false, false
		world.disabled[0xA987235F] = nil
		world.disabled[0xD2047988] = nil
		drive(120)
	end
	reset_look()
	local frozen_from = yaw_offset()
	for _ = 1, 16 do
		world.look_lr = 0.45
		world.car.x += world.fwd.x * 10 / 60
		world.car.y += world.fwd.y * 10 / 60
		tick()
	end
	tick(30)
	check(string.find(require("cinecam_camera").status(), "look held", 1, true) ~= nil or string.find(require("cinecam_camera").status(), "look idle", 1, true) ~= nil, "a still hidden camera does not invent mouse look: " .. require("cinecam_camera").status())
	world.look_lr = 0
	tick(8)
	press(0x71) -- F2: the menu freezes look, and Debug still shows the last driving source
	tick(2)
	check(string.find(require("cinecam_camera").status(), "look ", 1, true) ~= nil, "Debug keeps the last look source after the menu opens: " .. require("cinecam_camera").status())
	press(0x71)
	tick(2)
	check(math.abs(yaw_offset() - frozen_from) < 4, string.format("a still hidden camera keeps the last game look (%.0f deg)", yaw_offset()))
	world.gas = true
	local gas_from = yaw_offset()
	for _ = 1, 16 do
		world.look_lr = 0.45
		world.car.x += world.fwd.x * 10 / 60
		world.car.y += world.fwd.y * 10 / 60
		tick()
	end
	world.look_lr = 0
	world.gas = false
	tick(8)
	mouse_look(40)
	tick()
	check(math.abs(yaw_offset() - gas_from) > 25, string.format("game look still swings the camera while gas is held (%.0f deg)", yaw_offset()))
	-- Small mouse deltas sit under the stick dead zone.
	reset_look()
	local small_from = yaw_offset()
	for _ = 1, 30 do
		world.look_lr = 0.05
		tick()
	end
	world.look_lr = 0
	tick(8)
	check(math.abs(yaw_offset() - small_from) < 3, string.format("a still hidden camera ignores a small mouse move (%.1f deg)", yaw_offset()))
	-- Look controls can read 0 after they are disabled. UNBOUND still reports the mouse.
	reset_look()
	world.disabled[0xA987235F] = true
	world.disabled[0xD2047988] = true
	local unbound_from = yaw_offset()
	for _ = 1, 16 do
		world.look_lr = 0.45
		tick()
	end
	world.look_lr = 0
	world.disabled[0xA987235F] = nil
	world.disabled[0xD2047988] = nil
	tick(8)
	check(math.abs(yaw_offset() - unbound_from) < 4, string.format("disabled look controls do not rebuild look (%.0f deg)", yaw_offset()))
	-- vise-mnk maps mouse look onto the virtual right stick.
	reset_look()
	local stick_from = yaw_offset()
	for _ = 1, 16 do
		world.axes.RX = 0.8
		tick()
	end
	world.axes.RX = 0
	tick(8)
	check(math.abs(yaw_offset() - stick_from) < 4, string.format("a still hidden camera does not rebuild stick look (%.0f deg)", yaw_offset()))
	mouse_look(35)
	tick()
	check(string.find(require("cinecam_camera").status(), "look game", 1, true) ~= nil, "the camera status reports game look: " .. require("cinecam_camera").status())
	check(math.abs(yaw_offset() - stick_from) > 20, string.format("the shot follows the gameplay camera on the same tick (%.0f deg)", yaw_offset()))
	reset_look()
	for _ = 1, 20 do
		mouse_look(4.5)
		tick()
	end
	tick(10)
	-- When the game camera swings back, CineCam follows that auto-center.
	for _ = 1, 40 do
		world.gp_yaw += (((car_yaw_deg() - world.gp_yaw + 180) % 360) - 180) * 0.2
		world.gp_pitch += (-5 - world.gp_pitch) * 0.2
		world.car.x += world.fwd.x * 10 / 60
		world.car.y += world.fwd.y * 10 / 60
		tick()
	end
	check(math.abs(yaw_offset()) < 12, string.format("CineCam follows the game camera auto-center (%.1f deg off)", yaw_offset()))
	-- Let go while driving. The hidden camera is frozen under the script cam, so CineCam
	-- returns the chase shot itself, the way vanilla does mid-drive.
	for _ = 1, 20 do
		mouse_look(4.5)
		mouse_look(0, 0.6)
		tick()
	end
	tick(10)
	local held_look = yaw_offset()
	drive(40) -- still inside the delay: the look holds
	check(math.abs(yaw_offset() - held_look) < 8, string.format("look holds through the follow delay (%.1f deg, was %.1f)", yaw_offset(), held_look))
	drive(200)
	check(math.abs(yaw_offset() - held_look) < 8, string.format("a still hidden camera keeps the look (%.1f deg, was %.1f)", yaw_offset(), held_look))
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = Config.get("cam_pitch")
	tick(45)
	check(math.abs(yaw_offset()) < 6, string.format("the shot follows the game camera home (%.1f deg off)", yaw_offset()))
	check(math.abs(world.cam.pitch - Config.get("cam_pitch")) < 6, string.format("and pitch follows the game camera (%.1f deg)", world.cam.pitch))
	-- Gas and reverse must not freeze look. After a glance, the shot still comes home.
	world.fwd.x, world.fwd.y = 0, 1
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = Config.get("cam_pitch")
	drive(30)
	for _ = 1, 20 do
		mouse_look(4.5)
		tick()
	end
	tick(10)
	world.gas = true
	drive(200)
	check(math.abs(yaw_offset()) > 60, string.format("holding gas does not invent a recenter (%.1f deg off)", yaw_offset()))
	world.gp_yaw = car_yaw_deg()
	tick(45)
	check(math.abs(yaw_offset()) < 6, string.format("holding gas still follows the game camera home (%.1f deg off)", yaw_offset()))
	world.gas = false
	world.gp_yaw = car_yaw_deg()
	for _ = 1, 20 do
		mouse_look(4.5)
		tick()
	end
	tick(10)
	world.brake = true
	for _ = 1, 200 do
		world.car.x -= world.fwd.x * 4 / 60
		world.car.y -= world.fwd.y * 4 / 60
		tick()
	end
	check(world.cam.rendering, "holding reverse keeps the chase camera on screen")
	world.brake = false
	world.gas = true
	world.gp_yaw = car_yaw_deg()
	tick(45)
	drive(40)
	check(world.cam.rendering, "gas after reverse brings the chase camera back")
	check(math.abs(yaw_offset()) < 8, string.format("gas after reverse follows the game camera home (%.1f deg off)", yaw_offset()))
	world.gas = false
	-- Hidden camera can twitch while throttle or reverse is held. That is not look input.
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = Config.get("cam_pitch")
	drive(20)
	for _ = 1, 20 do
		mouse_look(4.5)
		mouse_look(0, 0.4)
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
	check(math.abs(yaw_offset() - twitched_from) < 20, string.format("the shot stays with the game camera through a throttle twitch (%.1f deg, was %.1f)", yaw_offset(), twitched_from))
	world.gas = false
	world.gp_yaw = car_yaw_deg()
	for _ = 1, 20 do
		mouse_look(4.5)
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
	check(world.cam.rendering, "a reverse camera twitch leaves the chase camera on screen")
	world.brake = false
	world.gas = true
	drive(50)
	world.gas = false
	-- After reverse the hidden camera can sit off the car. Look must still come home.
	world.gas = true
	world.gp_yaw = car_yaw_deg()
	drive(40)
	for _ = 1, 20 do
		mouse_look(4.5)
		tick()
	end
	tick(10)
	world.gp_yaw = car_yaw_deg() + 80
	tick()
	drive(40)
	check(math.abs(yaw_offset() - 80) < 12, string.format("the shot stays with a hidden camera that stays swung out (%.1f deg off)", yaw_offset()))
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
		"CineCam never resets the hidden camera while driving")
	-- Drive-by keeps the game camera as the player left it. CineCam does not reset look.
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
	check(world.cam.rendering, "CineCam comes back after combat")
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
	check(yank_off < 26, string.format("a hidden-camera snap during a left turn follows the gameplay camera (step %.2f deg, %.1f deg off)", yank_step, yank_off))
	yank_step, yank_off = turn_step_max(-0.75, true)
	check(yank_off < 26, string.format("a hidden-camera snap during a right turn follows the gameplay camera (step %.2f deg, %.1f deg off)", yank_step, yank_off))
	-- After a turn the leftover lag eases home. A fixed catch-up step feels mechanical.
	local function recenter_after_turn(turn_deg: number): (number, number, boolean)
		world.fwd.x, world.fwd.y = 0, 1
		world.car.x, world.car.y = 0, 0
		world.gp_yaw = 0
		tick(80)
		drive(40)
		for _ = 1, 90 do
			local a = math.atan2(-world.fwd.x, world.fwd.y) + math.rad(turn_deg)
			world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
			world.car.x += world.fwd.x * 16 / 60
			world.car.y += world.fwd.y * 16 / 60
			tick()
		end
		local prev = world.cam.yaw
		local step_max, prev_off = 0.0, math.abs(yaw_offset())
		local easing = true
		for _ = 1, 70 do
			world.car.x += world.fwd.x * 16 / 60
			world.car.y += world.fwd.y * 16 / 60
			tick()
			local step = math.abs(((world.cam.yaw - prev + 180) % 360) - 180)
			step_max = math.max(step_max, step)
			local off = math.abs(yaw_offset())
			if off > prev_off + 0.35 then
				easing = false
			end
			prev_off = off
			prev = world.cam.yaw
		end
		return step_max, math.abs(yaw_offset()), easing
	end
	local left_home_step, left_home_off, left_ease = recenter_after_turn(0.75)
	check(left_ease and left_home_off < 5, string.format("after a left turn the camera eases back behind the car (%.1f deg off)", left_home_off))
	check(left_home_step < 1.15, string.format("and that left-turn recenter stays smooth (%.2f deg step)", left_home_step))
	local right_home_step, right_home_off, right_ease = recenter_after_turn(-0.75)
	check(right_ease and right_home_off < 5, string.format("after a right turn the camera eases back behind the car (%.1f deg off)", right_home_off))
	check(right_home_step < 1.15, string.format("and that right-turn recenter stays smooth (%.2f deg step)", right_home_step))
	reset_look()
	for _ = 1, 20 do
		mouse_look(4.5)
		tick()
	end
	tick(10)
	drive(70)
	local center_prev = world.cam.yaw
	local center_step = 0.0
	for _ = 1, 140 do
		world.car.x += world.fwd.x * 10 / 60
		world.car.y += world.fwd.y * 10 / 60
		tick()
		center_step = math.max(center_step, math.abs(((world.cam.yaw - center_prev + 180) % 360) - 180))
		center_prev = world.cam.yaw
	end
	check(center_step < 1.8, string.format("a still hidden camera does not snap the held look (%.2f deg step)", center_step))
	check(math.abs(yaw_offset()) > 60, string.format("CineCam does not invent a look recenter (%.1f deg off)", yaw_offset()))
	-- Auto-center stays the game's. A still hidden camera keeps the look for every setting.
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = Config.get("cam_pitch")
	drive(30)
	for _ = 1, 20 do
		mouse_look(4.5)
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
		mouse_look(4.5)
		tick()
	end
	tick(10)
	local held_hold = yaw_offset()
	drive(70)
	check(math.abs(yaw_offset() - held_hold) < 8, string.format("1.5 s does not invent a recenter while the hidden camera stays still (%.1f deg, was %.1f)", yaw_offset(), held_hold))
	drive(200)
	check(math.abs(yaw_offset() - held_hold) < 8, string.format("1.5 s still keeps the look while the hidden camera stays still (%.1f deg, was %.1f)", yaw_offset(), held_hold))
	Config.set("cam_autocenter", "console")
	world.gp_yaw = car_yaw_deg()
	drive(40)
	for _ = 1, 20 do
		mouse_look(4.5)
		tick()
	end
	tick(10)
	local held_console = yaw_offset()
	drive(200)
	check(math.abs(yaw_offset() - held_console) < 8, string.format("Console does not invent a recenter while the hidden camera stays still (%.1f deg, was %.1f)", yaw_offset(), held_console))
	world.gp_yaw = car_yaw_deg()
	tick(45)
	check(math.abs(yaw_offset()) < 6, string.format("Console follows the game camera home (%.1f deg off)", yaw_offset()))
	Config.reset("cam_autocenter")
	-- MKB keeps mouse look while driving. Gas and reverse do not bring the shot home.
	local mkb_distance, mkb_height = Config.get("cam_distance"), Config.get("cam_height")
	local mkb_pitch, mkb_fov = Config.get("cam_pitch"), Config.get("cam_fov")
	Config.set("cam_input", "mkb")
	check(Config.get("cam_autocenter") == "off", "MKB sets Auto-center Off")
	check(Config.get("cam_distance") == mkb_distance and Config.get("cam_height") == mkb_height, "MKB keeps the Controller distance and height")
	check(Config.get("cam_pitch") == mkb_pitch and Config.get("cam_fov") == mkb_fov, "MKB keeps the Controller pitch and FOV")
	Config.set("cam_autocenter", "console")
	check(Config.get("cam_autocenter") == "off", "MKB keeps Auto-center Off")
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = Config.get("cam_pitch")
	world.look_lr, world.look_ud = 0, 0
	world.axes.RX, world.axes.RY = 0, 0
	world.gas, world.brake = false, false
	drive(80)
	tick()
	check(string.find(require("cinecam_camera").status(), "input mkb", 1, true) ~= nil, "the camera status reports MKB: " .. require("cinecam_camera").status())
	check(string.find(require("cinecam_camera").status(), "center off", 1, true) ~= nil, "MKB camera status reports center off: " .. require("cinecam_camera").status())
	check(math.abs(yaw_offset()) < 6, string.format("MKB keeps the Controller chase heading (%.1f deg off)", yaw_offset()))
	check(math.abs(world.cam.pitch - Config.get("cam_pitch")) < 4, string.format("MKB keeps the Controller chase pitch (%.1f deg)", world.cam.pitch))
	world.gas = true
	local mkb_idle = yaw_offset()
	for _ = 1, 16 do
		world.look_lr = 0.45
		world.car.x += world.fwd.x * 10 / 60
		world.car.y += world.fwd.y * 10 / 60
		tick()
	end
	world.look_lr = 0
	drive(20)
	check(math.abs(yaw_offset() - mkb_idle) < 8, string.format("MKB mouse look stays put while the hidden camera stays still (%.1f deg)", yaw_offset()))
	world.keys[0x02] = true
	tick(4)
	check(world.cam.rendering, "MKB right click keeps CineCam on screen")
	world.look_lr = 0
	world.keys[0x02] = nil
	local hidden_from = yaw_offset()
	for _ = 1, 20 do
		mouse_look(4.5)
		world.car.x += world.fwd.x * 10 / 60
		world.car.y += world.fwd.y * 10 / 60
		tick()
	end
	check(math.abs(yaw_offset() - hidden_from) > 25, string.format("MKB follows the hidden camera mouse look without a right-click gate (%.0f deg)", yaw_offset()))
	local mkb_from = yaw_offset()
	for _ = 1, 16 do
		world.look_lr = 0.45
		world.car.x += world.fwd.x * 10 / 60
		world.car.y += world.fwd.y * 10 / 60
		tick()
	end
	world.look_lr = 0
	world.keys[0x02] = nil
	drive(20)
	mouse_look(40)
	tick()
	check(math.abs(yaw_offset() - mkb_from) > 25, string.format("MKB game look works while gas is held (%.0f deg)", yaw_offset()))
	local mkb_held = yaw_offset()
	drive(200)
	check(math.abs(yaw_offset() - mkb_held) < 8, string.format("MKB keeps the look while gas stays held (%.1f deg, was %.1f)", yaw_offset(), mkb_held))
	world.gas = false
	Config.set("cam_reverse_flip", false)
	world.brake = true
	world.keys[0x02] = true
	local mkb_rev_from = yaw_offset()
	for _ = 1, 16 do
		world.look_lr = 0.45
		world.car.x -= world.fwd.x * 4 / 60
		world.car.y -= world.fwd.y * 4 / 60
		tick()
	end
	world.look_lr = 0
	world.keys[0x02] = nil
	for _ = 1, 20 do
		world.car.x -= world.fwd.x * 4 / 60
		world.car.y -= world.fwd.y * 4 / 60
		tick()
	end
	world.look_lr = 0.45
	mouse_look(40)
	tick()
	world.look_lr = 0
	for _ = 1, 50 do
		world.car.x -= world.fwd.x * 4 / 60
		world.car.y -= world.fwd.y * 4 / 60
		tick()
	end
	check(world.cam.rendering, "MKB reverse keeps the chase camera on screen")
	world.brake = false
	world.gas = true
	drive(50)
	world.gas = false
	Config.reset("cam_reverse_flip")
	-- The hidden PC camera only glances. MKB mouse look follows that game look.
	world.fwd.x, world.fwd.y = 0, 1
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = Config.get("cam_pitch")
	world.look_lr, world.look_ud = 0, 0
	drive(40)
	local orbit_from = yaw_offset()
	world.keys[0x02] = true
	for _ = 1, 50 do
		world.look_lr = 0.45
		local glance = car_yaw_deg() + 35
		world.gp_yaw += math.clamp(glance - world.gp_yaw, -2, 2)
		world.car.x += world.fwd.x * 10 / 60
		world.car.y += world.fwd.y * 10 / 60
		tick()
	end
	world.look_lr = 0
	world.keys[0x02] = nil
	tick(10)
	check(math.abs(yaw_offset() - orbit_from) > 20, string.format("MKB mouse look follows the hidden camera glance (%.0f deg)", yaw_offset()))
	reset_look()
	tick(100)
	world.keys[0x02] = true
	local mkb_still = yaw_offset()
	for _ = 1, 50 do
		world.look_lr = 0.45
		world.car.x += world.fwd.x * 10 / 60
		world.car.y += world.fwd.y * 10 / 60
		tick()
	end
	world.look_lr = 0
	world.keys[0x02] = nil
	tick(8)
	check(math.abs(yaw_offset() - mkb_still) < 4, string.format("MKB keeps the last look when the hidden camera stays still (%.0f deg)", yaw_offset()))
	local pitch_before_mkb = world.cam.pitch
	for _ = 1, 16 do
		mouse_look(0, 0.6)
		tick()
	end
	tick(8)
	check(math.abs(world.cam.pitch - pitch_before_mkb) > 4, string.format("MKB pitch follows the gameplay camera (%.1f -> %.1f deg)", pitch_before_mkb, world.cam.pitch))
	-- Look back while driving forward. The mouse owns the shot until it moves again.
	world.fwd.x, world.fwd.y = 0, 1
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = Config.get("cam_pitch")
	world.look_lr, world.look_ud = 0, 0
	drive(40)
	world.gas = true
	for _ = 1, 40 do
		mouse_look(4.5)
		world.car.x += world.fwd.x * 10 / 60
		world.car.y += world.fwd.y * 10 / 60
		tick()
	end
	check(math.abs(math.abs(yaw_offset()) - 180) < 12, string.format("MKB can look back while driving forward (%.0f deg)", yaw_offset()))
	local back_held = yaw_offset()
	drive(80)
	check(math.abs(yaw_offset() - back_held) < 12, string.format("MKB look-back stays while the mouse is still (%.1f deg, was %.1f)", yaw_offset(), back_held))
	for _, key in { "b:fly_drone", "b:fly_drone_dyn", "b:chopper_chase" } do
		Presets.apply(key)
		tick(80)
		local flight_yaw = world.cam.yaw
		local flight_pitch = world.cam.pitch
		world.gp_yaw = car_yaw_deg() + 180
		world.gp_pitch = Config.get("cam_pitch") + 12
		tick(90)
		local flight_turn = math.abs(((world.cam.yaw - flight_yaw + 180) % 360) - 180)
		check(flight_turn < 12, string.format("%s keeps CineCam's shot when the mouse looks back (%.1f deg)", Presets.label(), flight_turn))
		check(math.abs(world.cam.pitch - flight_pitch) < 4, string.format("%s keeps CineCam's pitch when the mouse looks (%.1f -> %.1f)", Presets.label(), flight_pitch, world.cam.pitch))
	end
	Presets.reset_to_default()
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = Config.get("cam_pitch")
	tick(40)
	world.gp_yaw = car_yaw_deg()
	tick(10)
	for _ = 1, 20 do
		mouse_look(4.5)
		tick()
	end
	tick(8)
	local glance = yaw_offset()
	-- A game return inside 1.5 s of the last look must not take the shot home.
	for _ = 1, 20 do
		world.gp_yaw += (((car_yaw_deg() - world.gp_yaw + 180) % 360) - 180) * 0.25
		world.car.x += world.fwd.x * 10 / 60
		world.car.y += world.fwd.y * 10 / 60
		tick()
	end
	check(math.abs(yaw_offset() - glance) < 12, string.format("MKB holds the look when the game camera returns inside 1.5 s (%.1f deg, was %.1f)", yaw_offset(), glance))
	-- Game auto-center Off: the gameplay camera stays out, so CineCam never recenters.
	world.gp_yaw = car_yaw_deg() + 90
	drive(120)
	check(math.abs(yaw_offset() - glance) < 12, string.format("MKB never recenters while the game leaves the look out (%.1f deg, was %.1f)", yaw_offset(), glance))
	-- After the mouse has been still more than 1.5 s, a game return may take the shot home.
	world.gp_yaw = car_yaw_deg()
	tick(45)
	check(math.abs(yaw_offset()) < 12, string.format("MKB follows a game return after 1.5 s of still mouse (%.1f deg off)", yaw_offset()))
	world.gas = false
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = Config.get("cam_pitch")
	Config.set("cam_reverse_flip", true)
	world.brake = true
	for _ = 1, 200 do
		world.car.x -= world.fwd.x * 4 / 60
		world.car.y -= world.fwd.y * 4 / 60
		tick()
	end
	check(world.cam.rendering, "MKB reverse keeps the chase camera on screen")
	-- Hidden camera reverse swing with no mouse stays off the chase look.
	world.gp_yaw = car_yaw_deg() + 180
	tick(30)
	check(world.cam.rendering, "MKB reverse stays on the chase camera through a hidden reverse swing")
	world.brake = false
	world.gas = true
	for _ = 1, 80 do
		world.car.x += world.fwd.x * 6 / 60
		world.car.y += world.fwd.y * 6 / 60
		world.gp_yaw = car_yaw_deg() + 180
		tick()
	end
	check(world.cam.rendering, "MKB gas brings the chase camera back")
	check(math.abs(yaw_offset()) < 15, string.format("MKB gas does not lock look on a hidden reverse camera (%.1f deg off)", yaw_offset()))
	world.gas = false
	world.gp_yaw = car_yaw_deg()
	Config.reset("cam_reverse_flip")
	-- Reverse stays latched until the car rolls forward, so clear that shot before look-off.
	world.gas = true
	drive(80)
	world.gas = false
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = Config.get("cam_pitch")
	Config.set("cam_input", "controller")
	check(Config.get("cam_autocenter") == "console", "leaving MKB restores Console auto-center")
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = Config.get("cam_pitch")
	tick(90)
	Config.set("cam_look", false)
	for _ = 1, 20 do
		mouse_look(4.5)
		tick()
	end
	tick(90)
	check(math.abs(yaw_offset()) < 6, string.format("Look around off keeps the camera behind the car (%.1f deg)", yaw_offset()))
	Config.reset("cam_look")
	world.fwd.x, world.fwd.y = 0, 1
	world.car.x, world.car.y = 0, 40
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = Config.get("cam_pitch")
	tick(100)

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
	check(Config.get("arrows_enabled") == true, "arrows stay on before the loop")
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
	require("cinecam_menu").open("debug")
	tick(2)
	check(draws.texts >= 18, string.format("debug page draws its live rows (%d texts)", draws.texts))
	local Report = require("cinecam_report")
	check(world.storage.bug_report == nil and world.storage.bug_send == nil, "a ride collects nothing until the player records a session")
	Report.error("ignored before record")
	check(Report.start() == true and world.storage.bug_report == nil, "Record session starts collecting and does not save yet")
	check(Report.send() == false, "Send report waits until recording is stopped")
	tick(8)
	check(Report.stop() == true and type(world.storage.bug_report) == "table" and world.storage.bug_send == nil, "Stop recording keeps the session ready and does not send it")
	check(type(world.storage.bug_report.settings) == "table" and type(world.storage.bug_report.debug) == "table", "the saved report includes settings and debug rows")
	check(world.storage.bug_report.errors == nil or #world.storage.bug_report.errors == 0, "errors from before Record session are not kept")
	check(Report.send() == true and world.storage.bug_send == true, "Send report queues the stopped recording")
	Report.clear_saved()
	Config.set("ui_lang", "es")
	Report.start()
	check(Report.stop() == true and world.storage.bug_report.lang == "es", "a Spanish session still records the player language")
	check(world.storage.bug_report.preset_name == "Cinematic chase", "the saved report keeps the camera name in English: " .. tostring(world.storage.bug_report.preset_name))
	check(string.find(tostring(world.storage.bug_report.debug.camera or ""), "Sedan", 1, true) ~= nil, "the saved debug rows stay in English: " .. tostring(world.storage.bug_report.debug.camera))
	Config.set("ui_lang", "en")
	Report.clear_saved()
	check(world.storage.bug_report == nil and world.storage.bug_send == nil, "clearing a saved report removes the queued session")
	require("cinecam_menu").close()

	print("-- camera presets")
	local Presets = require("cinecam_presets")
	local function cam_distance(): number
		return math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
	end
	Presets.reset_to_default()
	check(Presets.label() == "Cinematic chase", "the defaults are the Cinematic chase preset: " .. Presets.label())
	Presets.cycle(1)
	check(Presets.label() == "Flying drone" and Config.get("cam_fov") == 64 and Config.format("cam_height") == "8.2 ft" and Config.get("cam_pitch") == -12, string.format("cycling loads the next built-in: %s (%s)", Presets.label(), Config.format("cam_height")))
	Presets.apply("b:street_chase")
	tick(90)
	local d_before = cam_distance()
	Presets.apply("b:fly_drone")
	tick(1)
	local d_one = cam_distance()
	tick(120)
	local d_after = cam_distance()
	check(d_one > d_before and d_after > d_before + 2.0 and d_one < d_after,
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
	check(Presets.label() == "Custom 2" and #Presets.list() == 12, "a second custom preset joins the list")
	Presets.cycle(1)
	check(Presets.label() == "Coil V15", "cycling wraps from the last custom preset to Coil V15")
	Presets.apply("u:2")
	local ok_del = Presets.delete_active()
	check(ok_del and #Presets.list() == 11 and #world.storage["camera_presets"] == 1, "delete removes the custom preset")
	world.menu_cmd = '{"session":"s1","seq":4,"menu_id":"cinecam.camera","item_id":"preset.next","type":"action"}'
	tick(30)
	check(string.find(world.menu_json, "Preset: " .. Presets.label(), 1, true) ~= nil, "VISE Menu preset row cycles and shows " .. Presets.label())
	world.storage["camera_presets"] = { { id = 1, name = "Mine", values = { cam_distance = 999 } }, { id = "x" }, "junk" }
	Presets.load()
	local mine = Presets.list()[11]
	check(#Presets.list() == 11 and mine.name == "Mine" and mine.values.cam_distance == 20, "bad saved presets are cleaned or dropped")
	Presets.apply("b:rider_close")
	check(Presets.label() == "Rider close" and Config.format("cam_distance") == "9 ft" and Config.format("cam_height") == "4 ft" and Config.format("cam_side") == "L 0.2 ft"
		and Config.get("cam_fov") == 45 and Config.get("cam_pitch") == -10 and Config.get("cam_smoothing") == 8.0,
		string.format("Rider close loads the low shoulder look (%s, %s, %s, %d deg)", Config.format("cam_distance"), Config.format("cam_height"), Config.format("cam_side"), Config.get("cam_fov")))
	Presets.apply("b:rider_far")
	check(Presets.label() == "Rider far" and Config.format("cam_distance") == "18 ft" and Config.format("cam_height") == "4.5 ft" and Config.get("cam_side") == 0
		and Config.get("cam_fov") == 55 and Config.get("cam_pitch") == 0 and Config.get("cam_smoothing") == 8.0,
		string.format("Rider far loads the low level look (%s, %s, %d deg)", Config.format("cam_distance"), Config.format("cam_height"), Config.get("cam_fov")))
	Presets.apply("b:scooter")
	check(Presets.label() == "Scooter" and Config.format("cam_distance") == "7 ft" and Config.format("cam_height") == "5 ft" and Config.get("cam_fov") == 62,
		string.format("Scooter loads the electric scooter look (%s, %s)", Config.format("cam_distance"), Config.format("cam_height")))
	Presets.reset_to_default()
	check(Presets.label() == "Cinematic chase" and world.storage["camera_preset"] == "b:cinematic", "reset loads Cinematic chase")
	Config.set("cam_height", 40)
	check(Config.format("cam_height") == "30 ft", "height is capped at 30 ft: " .. Config.format("cam_height"))
	Config.set("cam_height", 0.2)
	check(Config.get("cam_height") == 0.40, "bike heights can sit down at the bars")
	Config.set("cam_pitch", 12)
	check(Config.get("cam_pitch") == 12, "pitch can look up from a low shot")
	Config.set("cam_side", 0.6)
	check(math.abs(Config.get("cam_side") - 0.6) < 0.01, "side offset stores a right-hand shift")
	Config.set("cam_side", 0)
	-- Height and Side step half a foot.
	Config.set("cam_height", 3 / 3.28084)
	Config.step("cam_height", 1)
	check(Config.format("cam_height") == "3.5 ft", "Height steps 0.5 ft: " .. Config.format("cam_height"))
	Config.step("cam_height", -1)
	Config.step("cam_height", -1)
	check(Config.format("cam_height") == "2.5 ft", "and back down the same way: " .. Config.format("cam_height"))
	Config.set("cam_height", 3.77 / 3.28084)
	Config.step("cam_height", 1)
	check(Config.format("cam_height") == "4.5 ft", "an off-grid Height snaps to the half-foot grid: " .. Config.format("cam_height"))
	Config.step("cam_side", 1)
	check(Config.format("cam_side") == "R 0.5 ft", "Side steps 0.5 ft: " .. Config.format("cam_side"))
	Config.step("cam_side", -1)
	Config.step("cam_side", -1)
	check(Config.format("cam_side") == "L 0.5 ft", "and goes left the same way: " .. Config.format("cam_side"))
	Config.set("units", "metric")
	Config.set("cam_height", 1.2)
	Config.step("cam_height", 1)
	check(Config.format("cam_height") == "1.35 m", "metric Height steps 0.15 m: " .. Config.format("cam_height"))
	Config.reset("units")
	Config.set("cam_side", 0)
	Config.set("cam_pitch", -6)
	for _, p in Presets.list() do
		if p.key == "b:chopper_chase" then
			check(math.abs(p.values.cam_height - 100 / 3.28084) < 0.02, "built-in Chopper chase sits at 100 ft")
		else
			check(p.values.cam_height <= 30 / 3.28084 + 1e-6, "built-in " .. p.name .. " stays under 30 ft")
		end
	end
	Presets.reset_to_default()
	tick(60)

	print("-- saved settings")
	local Profile = require("cinecam_profile")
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
	Presets.apply("b:fly_drone")
	Config.set("nos_palette", "street")
	Config.flush(0, true)
	-- A fresh start.
	Config.load()
	check(Profile.startup() == true, "a fresh start loads the saved settings")
	check(Presets.active_key() == "b:street_chase" and Config.get("cam_fov") == 72 and Config.get("nos_palette") == "ice",
		string.format("and comes up exactly as saved, tweaks included (%s, FOV %d, %s)", tostring(Presets.active_key()), Config.get("cam_fov"), Config.get("nos_palette")))
	Config.set("profile_autoload", false)
	Presets.apply("b:fly_drone")
	Config.flush(0, true)
	Config.load()
	check(Profile.startup() == false and Presets.active_key() == "b:fly_drone", "with Load on start off, CineCam starts where it left off")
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

	print("-- 2.0 bodies, global presets, themes and binds")
	local Scenarios = require("cinecam_scenarios")
	local Vehicles = require("cinecam_vehicles")
	world.storage["menu_key"] = { kind = "key", code = 0x21 }
	world.storage["cam_key"] = { kind = "key", code = 0x22 }
	Config.load()
	check(Config.get("menu_key").code == 0x71 and Config.get("cam_key").code == 0x72, "old Page Up / Page Down defaults migrate to F2 / F3")
	world.storage["menu_key"] = { kind = "key", code = 0x78 }
	Config.load()
	check(Config.get("menu_key").code == 0x78, "a rebound menu key stays rebound")
	Config.reset("menu_key")
	Config.reset("cam_key")
	Config.set("drunk_enabled", false)

	world.vclass, world.vtype, world.vlabel, world.vmodel = 1, "car", "PREMIER", "stanier"
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "SEDAN_HANDLE_001"
	tick(10)
	check(Scenarios.current() == "vehicle.sedan", "a sedan uses the Sedan body")
	check(Scenarios.label("vehicle.sedan") == "Sedan", "the old Car slot is named Sedan")
	world.vclass, world.vtype, world.vmodel = 0, "car", "aphid"
	world.veh_handle = "COMPACT_HANDLE_1"
	tick(10)
	check(Scenarios.current() == "vehicle.compact", "a compact uses the Compact body")
	world.vclass, world.vtype, world.vmodel = 0, "car", "akane"
	world.veh_handle = "AKANE_HANDLE_001"
	tick(10)
	check(Scenarios.current() == "vehicle.sports", "akane stays Sports even when the game reports Compact")
	world.vclass, world.vtype, world.vmodel = 6, "car", "buffalo"
	world.veh_handle = "BUFFALO_HANDLE01"
	tick(10)
	check(Scenarios.current() == "vehicle.muscle", "buffalo stays Muscle even when the game reports Sport")
	world.vclass, world.vtype, world.vmodel = 29, "car", "dubsta"
	world.bbox = { -1.15, -2.7, -0.55, 1.15, 2.6, 1.95 }
	world.veh_handle = "DUBSTA_HANDLE_01"
	tick(10)
	check(Scenarios.current() == "vehicle.suv", "dubsta stays SUV even when the game reports Pickup")
	world.vclass, world.vtype, world.vmodel = 1, "boat", "tao"
	world.veh_handle = "TAO_HANDLE_00001"
	tick(10)
	check(Scenarios.current() == "vehicle.boat", "tao is framed as a boat")
	world.vclass, world.vtype, world.vmodel = 15, "heli", "dzy80"
	world.veh_handle = "DZY80_HANDLE_001"
	tick(10)
	check(Scenarios.current() == "vehicle.aircraft", "dzy80 is framed as aircraft")
	world.vclass, world.vtype, world.vmodel = 8, "car", "ragno"
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "RAGNO_HANDLE_001"
	tick(10)
	check(Scenarios.current() == "vehicle.super", "ragno stays Super when the model type is a car")
	world.vclass, world.vtype, world.vmodel = 8, "bike", "sanchez"
	world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
	world.veh_handle = "DIRT_HANDLE_0001"
	tick(10)
	check(Scenarios.current() == "vehicle.offroad_motorcycle", "sanchez uses Off-road motorcycle from the catalog")

	Presets.apply("b:cinematic")
	local hold_distance = Config.get("cam_distance")
	local hold_height = Config.get("cam_height")
	local hold_pitch = Config.get("cam_pitch")
	local hold_fov = Config.get("cam_fov")
	world.vclass, world.vtype, world.vmodel = 2, "car", "baller2"
	world.bbox = { -1.15, -2.7, -0.55, 1.15, 2.6, 1.95 }
	world.veh_handle = "SUV_HANDLE_00001"
	tick(10)
	check(Scenarios.current() == "vehicle.suv", "an SUV uses the SUV body")
	check(math.abs(Config.get("cam_distance") - hold_distance) < 0.01 and math.abs(Config.get("cam_height") - hold_height) < 0.01, "entering an SUV keeps the Cinematic chase look")
	check(Presets.label() == "Cinematic chase", "and the active preset stays Cinematic chase")
	world.vclass, world.vtype, world.vmodel = 8, "bike", "bati"
	world.vmodel = "carbonrs"
	world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
	world.veh_handle = "BIKE_HANDLE_0001"
	tick(10)
	check(Scenarios.current() == "vehicle.motorcycle", "a street bike uses the Motorcycle body")
	check(Presets.active_key() == "b:rider_far", "a street bike comes up on Rider far")
	Presets.apply("b:cinematic")
	tick(10)
	check(math.abs(Config.get("cam_height") - hold_height) < 0.01 and math.abs(Config.get("cam_fov") - hold_fov) < 0.01, "a bike keeps the chosen preset values")
	check(math.abs(Config.get("cam_pitch") - hold_pitch) < 0.01, "and the chosen pitch")

	world.storage["camera_scenarios"] = {
		["vehicle.car"] = { preset = "b:low_tight", values = { cam_distance = 4.5, cam_height = 1.5, cam_pitch = -4, cam_fov = 75 } },
		["vehicle.suv"] = { preset = "b:coil_v15", values = { cam_distance = 9.0, cam_height = 2.8 } },
	}
	Scenarios.load()
	world.vclass, world.vtype, world.vmodel = 2, "car", "baller2"
	world.veh_handle = "SUV_HANDLE_00002"
	tick(10)
	check(Presets.label() == "Cinematic chase" and math.abs(Config.get("cam_distance") - hold_distance) < 0.01, "old category saves do not swap the live preset")

	world.storage["saved_profile"] = {
		version = 1,
		preset = "b:street_chase",
		values = { cam_distance = 4.0, cam_height = 6 / 3.28084, cam_pitch = -13, cam_fov = 80, cam_smoothing = 4.0, cam_reverse_flip = true, cam_look = true, fx_strength = 1.0, drift_freedom = 0.6 },
	}
	Profile.load()
	check(math.abs(Config.get("cam_distance") - 4.0) < 0.05 and Presets.active_key() == "b:street_chase", "a version 1 profile restores the one global look")
	check(#Scenarios.ids() >= 20, "reserved foot slots still load")
	tick(10)
	check(world.cam.rendering, "reserved foot slots do not change the driving camera")

	press(0x71)
	press(0x28) -- Pin (Body is a label)
	press(0x28) -- Preset
	press(0x28) -- Distance
	local dist_before = Config.get("cam_distance")
	press(0x27)
	check(Config.get("cam_distance") ~= dist_before, "Camera tab sliders change live values")
	press(0x26) -- back to Preset
	local preset_before = Presets.label()
	press(0x27)
	check(Presets.label() ~= preset_before, "cycling the Camera preset changes the global look")
	press(0x1B)

	Config.set("burnout_zoom_mid", "far")
	Config.set("ui_theme", "cinecam")
	Profile.save()
	Config.reset("burnout_zoom_mid")
	Config.reset("ui_theme")
	Profile.load()
	check(Config.get("burnout_zoom_mid") == "far" and Config.get("ui_theme") == "cinecam", "Save settings restores family zooms and the theme")
	Config.reset("burnout_zoom_mid")
	Config.reset("ui_theme")

	world.vclass, world.vtype, world.vlabel, world.vmodel = 1, "car", "PREMIER", nil
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "VEH_HANDLE_00001"
	Presets.reset_to_default()
	Scenarios.clear_pin()
	Config.set("drunk_enabled", false)
	tick(60)

	print("-- look behind")
	local function yaw_off(base: number): number
		return math.abs(((world.cam.yaw - base + 180) % 360) - 180)
	end
	for _, key in { "b:coil_v15", "b:street_chase", "b:rider_close", "b:rider_far", "b:scooter", "b:cinematic", "b:fly_drone", "b:fly_drone_dyn", "b:chopper_chase", "b:low_tight" } do
		Presets.apply(key)
		tick(80)
		local base = world.cam.yaw
		world.pads.RS = true
		tick(3)
		check(yaw_off(base) > 160, string.format("%s cuts to the rear view on RS (%.0f deg)", Presets.label(), yaw_off(base)))
		world.pads.RS = nil
		tick(1)
		check(yaw_off(base) < 15, string.format("%s is back behind the car the moment RS is released (%.0f deg)", Presets.label(), yaw_off(base)))
	end
	local function shot_vals()
		local dx, dy = world.cam.x - world.car.x, world.cam.y - world.car.y
		return math.sqrt(dx * dx + dy * dy), world.cam.z - world.car.z, world.cam.pitch, world.cam.fov
	end
	for _, key in { "b:cinematic", "b:fly_drone", "b:fly_drone_dyn", "b:chopper_chase", "b:low_tight" } do
		Presets.apply(key)
		tick(90)
		local d0, h0, p0, f0 = shot_vals()
		world.pads.RS = true
		tick(3)
		local d1, h1, p1, f1 = shot_vals()
		check(math.abs(d1 - d0) < 0.35, string.format("%s RS keeps the same distance (%.2f -> %.2f)", Presets.label(), d0, d1))
		check(math.abs(h1 - h0) < 0.25, string.format("%s RS keeps the same height (%.2f -> %.2f)", Presets.label(), h0, h1))
		check(math.abs(p1 - p0) < 1.2, string.format("%s RS keeps the same pitch (%.1f -> %.1f)", Presets.label(), p0, p1))
		check(math.abs(f1 - f0) < 0.6, string.format("%s RS keeps the same FOV (%.1f -> %.1f)", Presets.label(), f0, f1))
		world.pads.RS = nil
		tick(1)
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
		-- Live, the hidden camera can stay on the rear heading after RS. Chase must not take that shot.
		world.pads.RS = true
		for i = 1, 36 do
			rear_tick(i * 5)
		end
		world.pads.RS = nil
		local stuck = 0.0
		for _ = 1, 150 do
			rear_tick(180)
			stuck = math.max(stuck, yaw_off(drive_yaw))
		end
		check(stuck < 10, string.format("%s: RS release stays in chase while the hidden camera remains reversed (worst %.1f deg)", label, stuck))
		world.gp_yaw = car_yaw_deg()
		tick(20)
	end
	world.pads.RS = true
	tick(3)
	local front = world.cam.yaw
	world.axes.RX = -1
	for _ = 1, 18 do
		mouse_look(3)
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
		mouse_look(0, 1.0)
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
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = -5
	tick(10)
	-- Release gives the earlier look back, so start the next presses from a centred one.
	Config.set("cam_look", false)
	tick(2)
	Config.set("cam_look", true)
	tick(2)
	check(yaw_off(drive_yaw) < 10, string.format("the look is centred before the next press (%.0f deg)", yaw_off(drive_yaw)))
	world.pads.RS = true
	tick(3)
	check(yaw_off(drive_yaw) > 160, "a new RS press starts centred even during the last return")
	world.pads.RS = nil
	tick()
	check(yaw_off(drive_yaw) < 10, "a second tap releases immediately")
	for _ = 1, 90 do
		world.car.y += 10 / 60
		tick()
	end
	for _ = 1, 12 do
		back_up(4)
		tick()
	end
	world.pads.RS = true
	for _ = 1, 50 do
		back_up(4)
		tick()
	end
	check(world.cam.rendering and yaw_off(drive_yaw) > 150, "RS still looks behind while backing up")
	check(yaw_off(drive_yaw) > 150, "and that rear view stays put while the car keeps rolling back")
	local rs_rel0 = math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
	local rs_worst = 0.0
	for i = 1, 90 do
		world.pads.RS = true
		if i < 30 then
			world.car.y += 8 / 60
		elseif i < 60 then
			back_up(3)
		else
			world.car.x += 4 / 60
		end
		tick()
		local rel = math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
		rs_worst = math.max(rs_worst, math.abs(rel - rs_rel0))
	end
	check(world.cam.rendering and yaw_off(drive_yaw) > 150 and rs_worst < 1.2, string.format("RS reverse stays locked on the car while it drives (%.2f m)", rs_worst))
	world.pads.RS = nil
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = -5
	tick(10)
	for _ = 1, 240 do
		back_up(4)
		tick()
	end
	check(world.cam.rendering, "sustained backing keeps the chase camera after RS")
	world.gas = true
	for _ = 1, 80 do
		world.car.y += 8 / 60
		tick()
	end
	world.gas = false
	tick(40)
	check(world.cam.rendering, "chase returns after that reverse")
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

	print("-- look behind keeps the game's mechanics")
	do
		local start_x, start_y = world.car.x, world.car.y
		local function signed(): number
			return ((world.cam.yaw - car_yaw_deg() + 180) % 360) - 180
		end
		local function off_rear(): number
			return math.abs(((signed() - 180 + 180) % 360) - 180)
		end
		local function settle(stick: boolean)
			world.pads.RS, world.look_behind = nil, false
			world.gas, world.brake = false, false
			world.look_lr, world.look_ud = 0, 0
			world.fwd.x, world.fwd.y = 0, 1
			world.gp_yaw, world.gp_pitch = car_yaw_deg(), Config.get("cam_pitch")
			world.axes.RX = if stick then 0.2 else 0
			tick()
			world.axes.RX = 0
			for _ = 1, 150 do
				world.car.y += 8 / 60
				tick()
			end
		end
		Presets.apply("b:cinematic")
		settle(true)
		world.look_behind = true
		tick()
		check(off_rear() < 15, string.format("a look-behind key gives the rear view on that frame (%.0f deg off)", off_rear()))
		world.look_behind = false
		tick()
		check(math.abs(signed()) < 10, string.format("and letting the key go gives the chase shot back (%.0f deg)", signed()))
		-- The game turns its hidden camera around while the mouse or the stick is moving.
		for _, device in { "mouse", "stick" } do
			for _, cut in { true, false } do
				settle(device == "stick")
				local worst_in, worst_out = 0.0, 0.0
				local function nudge()
					if device == "mouse" then
						world.look_lr = 0.01
					else
						world.axes.RX = 0.35
					end
				end
				world.pads.RS = true
				for i = 1, 40 do
					nudge()
					world.gp_yaw = car_yaw_deg() + (if cut then 180 else math.min(180, i * 9))
					world.car.y += 8 / 60
					tick()
					-- The stick click waits a moment for the other half of the Focus chord.
					if i > 3 then
						worst_in = math.max(worst_in, off_rear())
					end
				end
				world.pads.RS = nil
				for i = 1, 40 do
					nudge()
					world.gp_yaw = car_yaw_deg() + (if cut then 0 else math.max(0, 180 - i * 9))
					world.car.y += 8 / 60
					tick()
					worst_out = math.max(worst_out, math.abs(signed()))
				end
				world.look_lr, world.axes.RX = 0, 0
				local label = string.format("%s moving, game camera %s", device, if cut then "cuts" else "swings")
				check(worst_in < 45, string.format("%s: the rear view holds (worst %.0f deg off)", label, worst_in))
				check(worst_out < 45, string.format("%s: release goes to chase (worst %.0f deg)", label, worst_out))
			end
		end
		-- Nothing but the player moves a held rear view. Drive hard, slide, reverse, burn out and
		-- shake, with the hidden camera thrown around and the stick leaning from the click.
		local smooth_was, drunk_was = Config.get("cam_smoothing"), Config.get("drunk_enabled")
		Config.set("cam_smoothing", 3)
		Config.set("drunk_enabled", true)
		for _, key in { "b:cinematic", "b:street_chase", "b:rider_close", "b:low_tight" } do
			for _, echo in { false, true } do
				Presets.apply(key)
				settle(true)
				world.gp_echo = echo
				tick(4)
				world.pads.RS = true
				tick(3)
				local held_pitch = world.cam.pitch
				local worst, worst_pitch, worst_roll, dark = 0.0, 0.0, 0.0, 0
				for i = 1, 420 do
					local turn = if i < 200 then math.sin(i / 14) * 2.2 else 0
					local a = math.atan2(-world.fwd.x, world.fwd.y) + math.rad(turn)
					world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
					world.gas = i < 200 or i > 320
					world.brake = i >= 200
					local v = if i < 200 then 22 elseif i <= 320 then -6 else 0
					world.car.x += world.fwd.x * v / 60 + (if i < 200 then world.fwd.y * 6 / 60 else 0)
					world.car.y += world.fwd.y * v / 60
					world.gp_yaw = car_yaw_deg() + (i * 37) % 360
					world.gp_pitch = -5 + (i % 9) * 3
					world.axes.RX, world.axes.RY = 0.22, -0.18
					world.look_lr, world.look_ud = 0.3, 0.25
					tick()
					worst = math.max(worst, off_rear())
					worst_pitch = math.max(worst_pitch, math.abs(world.cam.pitch - held_pitch))
					worst_roll = math.max(worst_roll, math.abs(world.cam.roll or 0))
					if not world.cam.rendering then
						dark += 1
					end
				end
				world.axes.RX, world.axes.RY = 0, 0
				world.look_lr, world.look_ud = 0, 0
				local label = Presets.label() .. (if echo then ", echoed getters" else "")
				check(dark == 0, string.format("%s: held look-behind never leaves CineCam (%d ticks off)", label, dark))
				check(worst < 1.5, string.format("%s: nothing turns a held look-behind (worst %.2f deg)", label, worst))
				check(worst_pitch < 1.5 and worst_roll < 0.5, string.format("%s: nothing tilts it (pitch %.2f, roll %.2f deg)", label, worst_pitch, worst_roll))
				world.brake, world.gas = false, false
				local from = signed()
				for _ = 1, 20 do
					world.axes.RX = 1
					tick()
				end
				world.axes.RX = 0
				local turned = ((signed() - from + 180) % 360) - 180
				tick(40)
				local rest = ((signed() - from + 180) % 360) - 180
				check(turned < -30, string.format("%s: the stick turns it right (%.0f deg)", label, turned))
				check(math.abs(rest - turned) < 1, string.format("%s: and it stays where the player left it (%.0f -> %.0f deg)", label, turned, rest))
				world.pads.RS = nil
				world.gp_echo = false
				tick()
			end
		end
		Config.set("cam_smoothing", smooth_was)
		Config.set("drunk_enabled", drunk_was)
		Presets.apply("b:cinematic")
		-- The angle from before the press comes back.
		settle(false)
		for _ = 1, 10 do
			mouse_look(4)
			tick()
		end
		tick(12)
		local before = signed()
		world.look_behind = true
		world.gp_yaw += 180
		tick(20)
		world.look_behind = false
		world.gp_yaw -= 180
		tick()
		check(math.abs(before) > 25 and math.abs(signed() - before) < 4, string.format("release gives the earlier look back (%.0f -> %.0f deg)", before, signed()))
		for _ = 1, 150 do
			world.car.y += 8 / 60
			tick()
		end
		check(math.abs(signed() - before) < 6, string.format("and the mouse look stays there (%.0f -> %.0f deg)", before, signed()))
		-- The car turning under a hidden camera that never moves is no recenter.
		for _ = 1, 60 do
			local a = math.atan2(-world.fwd.x, world.fwd.y) + math.rad(before / 60)
			world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
			world.car.x += world.fwd.x * 8 / 60
			world.car.y += world.fwd.y * 8 / 60
			tick()
		end
		for _ = 1, 150 do
			world.car.x += world.fwd.x * 8 / 60
			world.car.y += world.fwd.y * 8 / 60
			tick()
		end
		check(math.abs(signed() - before) < 6, string.format("the car lining up with the game camera does not recenter the mouse (%.0f -> %.0f deg)", before, signed()))
		-- Reverse on the mouse, with Input mode still on Controller.
		settle(false)
		mouse_look(0.5)
		tick()
		local rev_from, worst_rev = signed(), 0.0
		for _ = 1, 240 do
			back_up(4)
			tick()
			worst_rev = math.max(worst_rev, math.abs(signed() - rev_from))
		end
		check(world.cam.rendering and worst_rev < 8, string.format("reverse keeps the mouse angle on the preset (moved %.1f deg)", worst_rev))
		settle(true)
		for _ = 1, 240 do
			back_up(4)
			tick()
		end
		check(world.cam.rendering and off_rear() < 15, string.format("reverse on the stick still swings to the front (%.0f deg off)", off_rear()))
		world.gas = true
		for _ = 1, 200 do
			world.car.y += 8 / 60
			tick()
		end
		settle(true)
		-- A pad resting off centre next to a slow mouse.
		world.axes.RX = 0.03
		local slow = signed()
		for _ = 1, 40 do
			world.look_lr = 0.06
			world.gp_yaw -= 1
			tick()
		end
		world.axes.RX, world.look_lr = 0, 0
		check(signed() - slow < -30, string.format("a resting stick does not swallow a slow mouse (%.0f deg)", signed() - slow))
		-- Later walls sit at fixed world positions, so put the car back.
		world.car.x, world.car.y = start_x, start_y
		settle(true)
		Presets.reset_to_default()
		tick(80)
	end

	print("-- look behind on every body and preset")
	local rs_presets = { "b:coil_v15", "b:street_chase", "b:rider_close", "b:rider_far", "b:scooter", "b:cinematic", "b:fly_drone", "b:fly_drone_dyn", "b:chopper_chase", "b:low_tight" }
	local rs_bodies = {
		{ name = "super", model = "ragno", vtype = "car", box = { -1.0, -2.35, -0.45, 1.0, 2.3, 1.25 } },
		{ name = "sports", model = "akane", vtype = "car", box = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.35 } },
		{ name = "sports_classic", model = "infernus2", vtype = "car", box = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 } },
		{ name = "muscle", model = "buffalo", vtype = "car", box = { -1.05, -2.4, -0.5, 1.05, 2.35, 1.4 } },
		{ name = "coupe", model = "zion2", vtype = "car", box = { -0.95, -2.25, -0.45, 0.95, 2.2, 1.35 } },
		{ name = "compact", model = "aphid", vtype = "car", box = { -0.9, -2.0, -0.45, 0.9, 1.9, 1.35 } },
		{ name = "sedan", model = "stanier", vtype = "car", box = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 } },
		{ name = "suv", model = "baller2", vtype = "car", box = { -1.15, -2.7, -0.55, 1.15, 2.6, 1.95 } },
		{ name = "pickup", model = "bison", vtype = "car", box = { -1.15, -2.9, -0.55, 1.15, 2.8, 1.9 } },
		{ name = "van", model = "speedo", vtype = "car", box = { -1.15, -2.8, -0.55, 1.15, 2.7, 2.25 } },
		{ name = "offroad", model = "kamacho", vtype = "car", box = { -1.15, -2.7, -0.55, 1.15, 2.6, 1.95 } },
		{ name = "buggy", model = "bandito", vtype = "car", box = { -0.9, -1.8, -0.4, 0.9, 1.7, 1.25 } },
		{ name = "cart", model = "caddy", vtype = "car", box = { -0.7, -1.5, -0.35, 0.7, 1.4, 1.35 } },
		{ name = "quad", model = "blazer4", vtype = "quad", box = { -0.6, -1.3, -0.35, 0.6, 1.2, 1.15 } },
		{ name = "motorcycle", model = "carbonrs", vtype = "bike", box = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 } },
		{ name = "offroad_motorcycle", model = "sanchez", vtype = "bike", box = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 } },
		{ name = "scooter", model = "eboost", vtype = "bike", box = { -0.30, -0.85, -0.25, 0.30, 0.80, 1.55 } },
		{ name = "bicycle", model = "bmx", vtype = "bicycle", box = { -0.35, -1.1, -0.3, 0.35, 1.0, 1.3 } },
		{ name = "large", model = "mule", vtype = "car", box = { -1.3, -4.2, -0.6, 1.3, 3.8, 3.2 } },
		{ name = "boat", model = "dinghy", vtype = "boat", box = { -1.2, -3.4, -0.4, 1.2, 3.2, 1.6 } },
		{ name = "aircraft", model = "maverick", vtype = "heli", box = { -2.0, -4.0, -0.6, 2.0, 4.0, 2.4 } },
	}
	local rs_miss = 0
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	for pi, key in rs_presets do
		for bi, body in rs_bodies do
			world.vmodel, world.vtype, world.boat = body.model, body.vtype, body.vtype == "boat"
			world.bbox = body.box
			world.veh_handle = string.format("RSLOOK%02d%02d%06d", pi, bi, 0)
			Presets.apply(key)
			tick(40)
			if Presets.active_key() ~= key then
				Presets.apply(key)
				tick(20)
			end
			local base = world.cam.yaw
			world.pads.RS = true
			tick(3)
			local cut = yaw_off(base) > 160 and world.cam.y > world.car.y and cam_clear()
			world.pads.RS = nil
			tick(1)
			local back = yaw_off(base) < 15 and world.cam.y < world.car.y
			if not (cut and back) then
				rs_miss += 1
				check(false, string.format("%s on a %s cuts to the rear view on RS (cut %s, back %s, yaw %.0f)", Presets.label(), body.name, tostring(cut), tostring(back), yaw_off(base)))
			end
		end
	end
	check(rs_miss == 0, string.format("RS looks behind on every body and preset (%d misses)", rs_miss))
	world.vmodel, world.vtype, world.boat = "dinghy", "boat", true
	world.bbox = { -1.2, -3.4, -0.4, 1.2, 3.2, 1.6 }
	world.veh_handle = "RSBOATBACK_00001"
	Presets.apply("b:rider_close")
	tick(40)
	for _ = 1, 20 do
		back_up(2)
		tick()
	end
	world.pads.RS = true
	tick(40)
	check(world.cam.rendering and yaw_off(car_yaw_deg()) > 160 and world.cam.y > world.car.y, string.format("RS looks behind on a boat drifting backwards (%.0f deg)", yaw_off(car_yaw_deg())))
	world.pads.RS = nil
	tick(1)
	world.vmodel, world.vtype, world.boat = "stanier", "car", false
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "VEH_HANDLE_00001"
	Presets.reset_to_default()
	tick(40)

	print("-- RS look-behind and collision")
	do
		local LEAK = "OWNLEAK_00000001"
		local GHOST = "GHOSTCAR00000001"
		world.invalid_handles[LEAK] = true
		world.invalid_handles[GHOST] = true
		local speed_was = world.speed
		world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
		local function reach(): number
			return math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
		end
		-- Something solid between the lens and the car's middle.
		local function wall_between(): boolean
			local fx, fy, fz = car_focus()
			local c = world.cam
			for _, b in world.boxes do
				local t = segment_box(c.x, c.y, c.z, fx, fy, fz, b)
				if t ~= nil and t < 0.97 then
					return true
				end
			end
			return false
		end
		local function wall(y0: number, y1: number)
			local c = world.car
			return { c.x - 30, c.y + y0, c.z - 5, c.x + 30, c.y + y1, c.z + 120 }
		end
		local bodies = {
			{ name = "sedan", model = "stanier", vtype = "car", box = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 } },
			{ name = "suv", model = "baller2", vtype = "car", box = { -1.15, -2.7, -0.55, 1.15, 2.6, 1.95 } },
			{ name = "van", model = "speedo", vtype = "car", box = { -1.15, -2.8, -0.55, 1.15, 2.7, 2.25 } },
			{ name = "large", model = "mule", vtype = "car", box = { -1.3, -4.2, -0.6, 1.3, 3.8, 3.2 } },
		}
		for pi, key in { "b:cinematic", "b:street_chase", "b:low_tight" } do
			for bi, body in bodies do
				for si, speed in { 0, 30 } do
					world.vmodel, world.vtype, world.boat = body.model, body.vtype, false
					world.bbox = body.box
					world.veh_handle = string.format("RSWALL%02d%02d%02d0000", pi, bi, si)
					world.boxes = {}
					world.speed = speed
					Presets.apply(key)
					tick(60)
					if Presets.active_key() ~= key then
						Presets.apply(key)
						tick(30)
					end
					local label = string.format("%s, %s, %d m/s", Presets.label(), body.name, speed)
					local chase_reach, chase_up = reach(), world.cam.z - world.car.z
					world.pads.RS = true
					tick(20)
					local open = reach()
					world.pads.RS = nil
					tick(20)

					-- A wall just behind the car pulls the chase boom in. RS must not carry that
					-- pull onto the rear view, and release must not wait for fresh probes.
					local back_y = body.box[2] - 1.0
					world.boxes = { wall(back_y - 0.2, back_y) }
					tick(60)
					local closest, clipped = math.huge, false
					world.pads.RS = true
					tick(2) -- the stick click waits for the other half of the Focus chord
					for _ = 1, 20 do
						tick()
						closest = math.min(closest, reach())
						clipped = clipped or not cam_clear() or dist_to_body(world.cam.x, world.cam.y, world.cam.z) < 0.1
					end
					check(closest > open - 0.4 and not clipped, string.format("%s: RS ignores the wall behind the car (closest %.1f m, open %.1f m)", label, closest, open))
					world.pads.RS = nil
					tick()
					check(world.cam.y > world.car.y + back_y and cam_clear() and dist_to_body(world.cam.x, world.cam.y, world.cam.z) > 0.1,
						string.format("%s: RS release lands back in front of the wall behind on the first frame (%s)", label, cam_report()))
					world.boxes = {}
					tick(40)

					-- A wall ahead of the car is where the rear view sits. It pulls in at once and
					-- keeps the car in frame.
					local ahead_y = body.box[5] + 2.0
					world.boxes = { wall(ahead_y, ahead_y + 0.2) }
					tick(30)
					world.pads.RS = true
					local bad, first_bad = 0, ""
					for i = 1, 30 do
						tick()
						if i > 5 and (wall_between() or not cam_clear() or not car_in_frame() or dist_to_body(world.cam.x, world.cam.y, world.cam.z) < 0.1) then
							bad += 1
							if first_bad == "" then
								first_bad = string.format("tick %d, %s", i, cam_report())
							end
						end
					end
					check(bad == 0, string.format("%s: RS stays in front of a wall ahead and keeps the car in frame (%d bad ticks%s)", label, bad, if first_bad ~= "" then ", first " .. first_bad else ""))
					world.pads.RS = nil
					world.boxes = {}
					tick(40)

					-- The probes meet the car's own body with an invalid handle. A long hood or
					-- a van nose is still the car, not a wall. A clear RS tap first, so the rear
					-- view does not start from the wall the last section just took away.
					world.pads.RS = true
					tick(10)
					world.pads.RS = nil
					tick(20)
					world.own_leak = LEAK
					tick(40)
					check(math.abs(reach() - chase_reach) < 0.4 and math.abs((world.cam.z - world.car.z) - chase_up) < 0.3,
						string.format("%s: an invalid hit on the car's own body does not move the chase shot (%.1f m back, %.1f m up, was %.1f, %.1f)", label, reach(), world.cam.z - world.car.z, chase_reach, chase_up))
					world.pads.RS = true
					local leak_close = math.huge
					for _ = 1, 20 do
						tick()
						leak_close = math.min(leak_close, reach())
					end
					check(leak_close > open - 0.4 and cam_clear() and dist_to_body(world.cam.x, world.cam.y, world.cam.z) > 0.1,
						string.format("%s: RS ignores the car's own nose behind an invalid handle (closest %.1f m, open %.1f m)", label, leak_close, open))
					world.pads.RS = nil
					world.own_leak = nil
					tick(40)

					-- A passing car whose handle did not come back must not pull the boom in or
					-- lift the lens, not even for the frames the roof probe takes.
					local settled, settled_up = reach(), world.cam.z - world.car.z
					local c = world.car
					local near_y, far_y = body.box[2] - 0.7, math.max(body.box[2] - 2.9, -settled + 0.8)
					if far_y < near_y - 0.5 then
						world.boxes = { { c.x - 1.1, c.y + far_y, c.z - 0.5, c.x + 1.1, c.y + near_y, c.z + 2.3, GHOST } }
						local ghost_close, ghost_up = math.huge, -math.huge
						for _ = 1, 30 do
							tick()
							ghost_close = math.min(ghost_close, reach())
							ghost_up = math.max(ghost_up, world.cam.z - world.car.z)
						end
						check(ghost_close > settled - 0.3 and ghost_up < settled_up + 0.3,
							string.format("%s: invalid traffic never pulls the camera in (closest %.1f m, settled %.1f m, up %.1f m, was %.1f m)", label, ghost_close, settled, ghost_up, settled_up))
						world.boxes = {}
						tick(30)
					end
				end
			end
		end
		world.speed = speed_was

		-- Every shot leaves streaming to the game, RS included.
		world.vmodel, world.vtype, world.boat = "stanier", "car", false
		world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
		world.veh_handle = "VEH_HANDLE_00001"
		Presets.apply("b:cinematic")
		tick(60)
		world.pads.RS = true
		tick(3)
		check(world.hd == nil and world.stream_focus == nil and world.focus_pos == nil, "RS on a close shot still leaves streaming to the game")
		world.pads.RS = nil
		tick(3)
		Presets.apply("b:fly_drone")
		tick(90)
		check(world.hd == nil and world.stream_focus == nil and world.focus_pos == nil, "Flying drone leaves streaming to the game")
		Presets.apply("b:chopper_chase")
		tick(90)
		check(world.cam.rendering, "Chopper chase is rendering before the streaming check")
		check(world.hd == nil and world.stream_focus == nil and world.focus_pos == nil, "Chopper chase leaves the HD area and streaming focus to the game")
		world.pads.RS = true
		tick(12)
		check(world.hd == nil and world.stream_focus == nil and world.focus_pos == nil, "RS on Chopper chase still leaves streaming to the game")
		world.pads.RS = nil
		tick(12)
		check(world.hd == nil and world.stream_focus == nil, "RS release still leaves streaming to the game")

		Presets.apply("b:chopper_chase")
		tick(120)
		world.pads.RS = true
		for _ = 1, 20 do
			tick()
			check(world.focus_pos == nil, "Chopper chase does not move streaming focus on RS")
		end
		tick(100)
		check(world.focus_pos == nil and world.stream_focus == nil, "and the rear-view shot leaves streaming focus to the game")
		world.pads.RS = nil
		tick(60)

		world.invalid_handles[LEAK] = nil
		world.invalid_handles[GHOST] = nil
		world.boxes = {}
		Presets.reset_to_default()
		tick(40)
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
	world.boat = true
	tick(2)
	Presets.apply("b:street_chase")
	tick(120)
	local boat_d, boat_h = behind(), world.cam.z - world.car.z
	check(boat_d > 20.5 and boat_h > 8, string.format("a yacht is framed from outside its hull (%.1f m back, %.1f m up)", boat_d, boat_h))
	-- A wall between the boat and the camera pulls the camera in front of it.
	world.boxes = { { -30, world.car.y - 13, 0, 30, world.car.y - 12, 120 } }
	tick(80)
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
	world.boat = false
	Presets.reset_to_default()
	tick(120)

	print("-- jet ski: the rider sits above the vehicle")
	world.bbox = { -0.6, -1.5, -0.3, 0.6, 1.5, 0.8 }
	world.veh_handle = "JETSKI_HANDLE_01"
	world.boat = true
	world.rider = true
	tick(2) -- boat category loads first
	Presets.apply("b:street_chase")
	tick(150)
	check(behind() > 1.5 + 0.62 and world.cam.z - world.car.z > 1.5 and cam_clear(),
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

	print("-- motorboats and speedboats default to Rider close")
	Presets.apply("b:cinematic")
	tick(20)
	world.vmodel, world.vtype, world.boat = "dinghy", "boat", true
	world.bbox = { -1.2, -3.4, -0.4, 1.2, 3.2, 1.6 }
	world.veh_handle = "DINGHY_HANDLE_01"
	tick(40)
	check(Presets.active_key() == "b:rider_close" and Config.format("cam_distance") == "9 ft" and Config.get("cam_fov") == 45,
		string.format("a motorboat comes up on Rider close (%s, %s)", Presets.label(), Config.format("cam_distance")))
	tick(40)
	local dinghy_close = behind()
	check(dinghy_close > 3.4 and dinghy_close < 6.2, string.format("Rider close sits behind the dinghy stern without scaling the hull (%.2f m)", dinghy_close))
	local wave_jump, prev_rx, prev_ry, prev_rz = 0, world.cam.x - world.car.x, world.cam.y - world.car.y, world.cam.z - world.car.z
	for i = 1, 120 do
		local wave = math.sin(i * 0.35)
		world.car.y += 12 / 60
		world.car.z = 30 + 0.28 * wave
		world.fwd.z = 0.20 * wave
		tick()
		local rx, ry, rz = world.cam.x - world.car.x, world.cam.y - world.car.y, world.cam.z - world.car.z
		if i > 20 then
			local step = math.sqrt((rx - prev_rx) ^ 2 + (ry - prev_ry) ^ 2 + (rz - prev_rz) ^ 2)
			wave_jump = math.max(wave_jump, step)
		end
		prev_rx, prev_ry, prev_rz = rx, ry, rz
	end
	world.car.z = 30
	world.fwd.z = 0
	tick(20)
	check(wave_jump < 0.12, string.format("Rider close stays smooth on a dinghy in waves (largest step %.3f m)", wave_jump))
	check(world.storage["camera_preset"] == "b:cinematic", "the saved global preset stays Cinematic chase")
	world.vmodel, world.vtype, world.boat = "speeder700gt", "boat", true
	world.bbox = { -1.3, -4.0, -0.4, 1.3, 3.8, 1.7 }
	world.veh_handle = "SPEEDER_HANDLE_1"
	tick(50)
	check(Presets.active_key() == "b:rider_close", "a speedboat comes up on Rider close")
	local speeder_close = behind()
	check(speeder_close > 4.0 and speeder_close < 5.5, string.format("Rider close sits just behind the speedboat stern (%.2f m)", speeder_close))
	Presets.apply("b:rider_far")
	tick(50)
	local speeder_far = behind()
	check(speeder_far > 3.0 and speeder_far < 6.2, string.format("Rider far stays near the speedboat stern without scaling the hull (%.2f m)", speeder_far))
	Presets.apply("b:rider_close")
	tick(40)
	Presets.apply("b:street_chase")
	tick(20)
	check(Presets.active_key() == "b:street_chase" and world.storage["camera_preset"] == "b:cinematic",
		"a preset picked on the boat lasts for that ride and leaves the global look alone")
	world.vmodel, world.vtype, world.boat = "yakuruna", "boat", true
	world.bbox = { -4, -20, -2, 4, 20, 8 }
	world.veh_handle = "YACHT_HANDLE_001"
	tick(40)
	check(Presets.active_key() == "b:cinematic", string.format("a yacht loads its class default, the global look (%s)", tostring(Presets.active_key())))
	world.vmodel, world.vtype, world.boat = "stanier", "car", false
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "VEH_HANDLE_00001"
	tick(40)
	check(Presets.active_key() == "b:cinematic", string.format("a car after the boats loads the global preset (%s)", tostring(Presets.active_key())))
	Presets.apply("b:cinematic")
	world.vmodel, world.vtype, world.boat = "tao", "boat", true
	world.bbox = { -1.2, -3.2, -0.4, 1.2, 3.0, 1.5 }
	world.veh_handle = "TAO_HANDLE_00001"
	tick(40)
	check(Presets.active_key() == "b:rider_close", "another motorboat comes up on Rider close again")
	world.in_vehicle = false
	tick(10)
	world.in_vehicle = true
	world.vmodel, world.vtype, world.boat = "stanier", "car", false
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "VEH_HANDLE_00002"
	tick(40)
	check(Presets.active_key() == "b:cinematic" and math.abs(Config.get("cam_distance") - 7.5) < 0.01,
		string.format("leaving the motorboat restores Cinematic chase (%s, %.1f m)", Presets.label(), Config.get("cam_distance")))
	Presets.reset_to_default()
	tick(40)

	print("-- motorcycles default to Rider far")
	Presets.apply("b:cinematic")
	tick(20)
	world.vmodel, world.vtype, world.boat = "carbonrs", "bike", false
	world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
	world.veh_handle = "CARBONRS_HANDLE1"
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	world.lean = 0
	world.ground_n = { 0, 0, 1 }
	tick(40)
	check(Presets.active_key() == "b:rider_far" and Config.format("cam_distance") == "18 ft" and Config.get("cam_fov") == 55,
		string.format("a motorcycle comes up on Rider far (%s, %s)", Presets.label(), Config.format("cam_distance")))
	check(world.storage["camera_preset"] == "b:cinematic", "the saved global preset stays Cinematic chase on a motorcycle")
	tick(40)
	local bike_far = math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
	check(bike_far > 4.6 and bike_far < 6.4, string.format("Rider far sits well back from the motorcycle (%.2f m)", bike_far))
	world.vmodel, world.vtype = "sanchez", "bike"
	world.veh_handle = "SANCHEZ_HANDLE01"
	tick(40)
	check(Presets.active_key() == "b:rider_far", "an off-road motorcycle comes up on Rider far")
	world.vmodel, world.vtype = "bmx", "bicycle"
	world.bbox = { -0.35, -1.1, -0.3, 0.35, 1.0, 1.3 }
	world.veh_handle = "BMX_HANDLE_00001"
	tick(40)
	check(Presets.active_key() == "b:rider_far", string.format("a bicycle comes up on Rider far (%s)", tostring(Presets.active_key())))
	local bmx_back = math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
	tick(60)
	bmx_back = math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
	check(bmx_back > 4.3 and bmx_back < 6.4 and math.abs(world.cam.fov - 55) < 1.5 and math.abs(world.cam.pitch) < 2.5,
		string.format("a bicycle keeps the Rider far distance, lens and pitch (%.2f m, %.1f deg FOV, %.1f deg)", bmx_back, world.cam.fov, world.cam.pitch))
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	world.car.x, world.car.y = 0, 0
	tick(50)
	local bike_yaw = world.cam.yaw
	local bicycle_peak = 0.0
	for i = 1, 70 do
		local wag = math.rad(7) * math.sin(i * 0.35)
		world.fwd.x, world.fwd.y = -math.sin(wag), math.cos(wag)
		world.car.y += 10 / 60
		tick()
		bicycle_peak = math.max(bicycle_peak, math.abs(((world.cam.yaw - bike_yaw + 180) % 360) - 180))
	end
	check(bicycle_peak < 2.2, string.format("bicycle bar corrections leave the camera yaw straight (%.2f deg)", bicycle_peak))
	world.fwd.x, world.fwd.y = 0, 1
	tick(30)
	world.vmodel, world.vtype = "eboost", "bike"
	world.bbox = { -0.30, -0.85, -0.25, 0.30, 0.80, 1.55 }
	world.veh_handle = "EBOOST_HANDLE001"
	tick(40)
	check(Scenarios.current() == "vehicle.scooter", "a Fan-E uses the Electric scooter body")
	check(Presets.active_key() == "b:scooter" and Config.format("cam_distance") == "7 ft" and Config.get("cam_fov") == 62,
		string.format("an electric scooter comes up on Scooter (%s, %s)", Presets.label(), Config.format("cam_distance")))
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	world.car.x, world.car.y = 0, 0
	tick(90)
	local scooter_yaw = world.cam.yaw
	local scooter_peak = 0.0
	for i = 1, 70 do
		local wag = math.rad(7) * math.sin(i * 0.35)
		world.fwd.x, world.fwd.y = -math.sin(wag), math.cos(wag)
		world.car.y += 12 / 60
		tick()
		scooter_peak = math.max(scooter_peak, math.abs(((world.cam.yaw - scooter_yaw + 180) % 360) - 180))
	end
	check(scooter_peak < 2.8, string.format("scooter bar corrections leave the camera yaw straight (%.2f deg)", scooter_peak))
	world.fwd.x, world.fwd.y = 0, 1
	tick(30)
	tick(40)
	local scooter_back = math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
	local scooter_up = world.cam.z - world.car.z
	check(scooter_back > 1.7 and scooter_back < 2.7, string.format("Scooter sits close behind the electric scooter (%.2f m)", scooter_back))
	check(scooter_up > 1.25 and scooter_up < 1.85, string.format("Scooter sits at helmet eye height (%.2f m)", scooter_up))
	world.vmodel, world.vtype = "mobilityscooter", "bike"
	world.veh_handle = "BOOMAZOOM_HANDL1"
	tick(40)
	check(Scenarios.current() == "vehicle.scooter", "a Boomazoom uses the Electric scooter body")
	check(Presets.active_key() == "b:scooter", "a mobility scooter comes up on Scooter")
	world.vmodel, world.vtype = "bmx", "bicycle"
	world.bbox = { -0.35, -1.1, -0.3, 0.35, 1.0, 1.3 }
	world.veh_handle = "BMX_HANDLE_00002"
	tick(40)
	check(Presets.active_key() == "b:rider_far", "a bicycle after the scooter comes up on Rider far")
	world.vmodel, world.vtype = "carbonrs", "bike"
	world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
	world.veh_handle = "CARBONRS_HANDLE2"
	tick(40)
	check(Presets.active_key() == "b:rider_far", "getting back on a motorcycle comes up on Rider far again")
	Presets.apply("b:street_chase")
	tick(20)
	check(Presets.active_key() == "b:street_chase" and world.storage["camera_preset"] ~= "b:street_chase",
		"a preset picked on the motorcycle lasts for that ride only")
	world.veh_handle = "CARBONRS_HANDLE4"
	tick(40)
	check(Presets.active_key() == "b:rider_far", string.format("another motorcycle comes up on Rider far again (%s)", tostring(Presets.active_key())))
	world.vmodel, world.vtype = "stanier", "car"
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "VEH_HANDLE_00003"
	tick(40)
	check(Presets.active_key() == world.storage["camera_preset"], string.format("a car after the ride loads the global preset (%s)", tostring(Presets.active_key())))
	Presets.apply("b:street_chase")
	tick(10)
	check(world.storage["camera_preset"] == "b:street_chase", "a preset picked on a car becomes the global look")
	world.veh_handle = "VEH_HANDLE_00005"
	tick(40)
	check(Presets.active_key() == "b:street_chase", "the next car loads that global look")
	Presets.apply("b:cinematic")
	world.vmodel, world.vtype = "carbonrs", "bike"
	world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
	world.veh_handle = "CARBONRS_HANDLE3"
	tick(40)
	world.in_vehicle = false
	tick(10)
	world.in_vehicle = true
	world.vmodel, world.vtype = "stanier", "car"
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "VEH_HANDLE_00004"
	tick(40)
	check(Presets.active_key() == "b:cinematic" and math.abs(Config.get("cam_distance") - 7.5) < 0.01,
		string.format("leaving the motorcycle restores Cinematic chase (%s, %.1f m)", Presets.label(), Config.get("cam_distance")))

	print("-- motorcycle collision, turns, wheelie and stoppie")
	world.vmodel, world.vtype, world.boat = "carbonrs", "bike", false
	world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
	world.veh_handle = "BIKECAM_HANDLE01"
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	world.lean = 0
	world.ground_n = { 0, 0, 1 }
	world.boxes = {}
	tick(80)
	check(Presets.active_key() == "b:rider_far", "the motorcycle shot is Rider far for the ride tests")
	local function bike_local()
		local fx, fy = world.fwd.x, world.fwd.y
		local fl = math.sqrt(fx * fx + fy * fy)
		fx, fy = if fl > 1e-6 then fx / fl else 0, if fl > 1e-6 then fy / fl else 1
		local rx, ry = fy, -fx
		local dx, dy = world.cam.x - world.car.x, world.cam.y - world.car.y
		return dx * rx + dy * ry, dx * fx + dy * fy, world.cam.z - world.car.z
	end
	local function bike_steps(ticks: number, step_fn): (number, number)
		local max_step, min_body = 0, math.huge
		local px, py, pz = bike_local()
		for i = 1, ticks do
			step_fn(i)
			tick()
			local rx, ry, rz = bike_local()
			max_step = math.max(max_step, math.sqrt((rx - px) ^ 2 + (ry - py) ^ 2 + (rz - pz) ^ 2))
			min_body = math.min(min_body, dist_to_body(world.cam.x, world.cam.y, world.cam.z))
			px, py, pz = rx, ry, rz
		end
		return max_step, min_body
	end
	local straight_step = bike_steps(40, function()
		world.car.y += 18 / 60
	end)
	check(straight_step < 0.02, string.format("a straight motorcycle ride stays still in the bike frame (%.3f m)", straight_step))
	local wobble_yaw = world.cam.yaw
	local wobble_peak, wobble_jerk = 0.0, 0.0
	local wobble_prev = world.cam.yaw
	local wobble_rate = nil
	for i = 1, 90 do
		local wag = math.rad(7) * math.sin(i * 0.35)
		world.fwd.x, world.fwd.y = -math.sin(wag), math.cos(wag)
		-- A real left-right correction moves the bike along the bars, not on a locked rail.
		world.car.x += world.fwd.x * 18 / 60
		world.car.y += world.fwd.y * 18 / 60
		world.lean = wag * 2.2
		tick()
		local yaw_now = world.cam.yaw
		wobble_peak = math.max(wobble_peak, math.abs(((yaw_now - wobble_yaw + 180) % 360) - 180))
		local rate = ((yaw_now - wobble_prev + 180) % 360) - 180
		if wobble_rate ~= nil then
			wobble_jerk = math.max(wobble_jerk, math.abs(rate - wobble_rate))
		end
		wobble_rate, wobble_prev = rate, yaw_now
	end
	check(wobble_jerk < 0.25, string.format("motorcycle left-right riding turns the lens without a jerk (%.3f deg/tick change)", wobble_jerk))
	check(wobble_peak > 0.4 and wobble_peak < 8.0, string.format("and the lens follows that left-right ride instead of locking straight (%.2f deg)", wobble_peak))
	check(car_in_frame(0.06), string.format("and the leaned motorcycle stays in that straight shot (%s)", cam_report()))
	world.lean = 0
	world.fwd.x, world.fwd.y = 0, 1
	tick(40)
	local heading = 0
	local turn_step, turn_body = bike_steps(90, function()
		heading += math.rad(90) / 45
		world.fwd.x, world.fwd.y = -math.sin(heading), math.cos(heading)
		world.car.x += world.fwd.x * 18 / 60
		world.car.y += world.fwd.y * 18 / 60
		world.lean = math.rad(32)
	end)
	local turn_side = select(1, bike_local())
	check(turn_step < 0.28, string.format("a hard motorcycle turn stays smooth (largest step %.3f m)", turn_step))
	check(math.abs(turn_side) < 2.4, string.format("the camera stays behind the motorcycle through the turn (%.2f m to the side)", turn_side))
	check(turn_body > 0.12 and cam_clear(), string.format("the leaned motorcycle stays clear of the lens (%.3f m)", turn_body))
	world.lean = 0
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	tick(80)
	-- A gentle steer: the lens trails the bike, turns without a jerky yaw rate, and the horizon leans after it.
	local steer = 0
	local yaw_prev = world.cam.yaw
	local rate_prev = nil
	local jerk_max, early_lag, roll_peak = 0, 0, 0
	for i = 1, 90 do
		steer += math.rad(35) / 60
		world.fwd.x, world.fwd.y = -math.sin(steer), math.cos(steer)
		world.car.x += world.fwd.x * 16 / 60
		world.car.y += world.fwd.y * 16 / 60
		world.lean = math.rad(16)
		tick()
		local rate = ((world.cam.yaw - yaw_prev + 180) % 360) - 180
		if rate_prev ~= nil then
			jerk_max = math.max(jerk_max, math.abs(rate - rate_prev))
		end
		rate_prev, yaw_prev = rate, world.cam.yaw
		if i == 20 then
			early_lag = math.abs(((car_yaw_deg() - world.cam.yaw + 180) % 360) - 180)
		end
		roll_peak = math.max(roll_peak, math.abs(world.cam.roll or 0))
	end
	check(jerk_max < 0.12, string.format("a motorcycle steer turns the lens without a jerky yaw rate (%.3f deg/tick change)", jerk_max))
	check(early_lag > 1.5, string.format("the lens trails the motorcycle into a steer (%.2f deg behind)", early_lag))
	check(roll_peak > 1.5 and roll_peak < 7.5, string.format("the horizon leans a little with the motorcycle (%.2f deg)", roll_peak))
	check(car_in_frame(0.06), string.format("the steered motorcycle stays in the shot (%s)", cam_report()))
	world.lean = 0
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	tick(80)
	local a = math.rad(30)
	world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
	world.lean = math.rad(18)
	for _ = 1, 80 do
		world.car.y += 22 / 60
		tick()
	end
	local drift_step = bike_steps(40, function()
		world.car.y += 22 / 60
	end)
	check(drift_step < 0.04, string.format("a settled motorcycle drift stays smooth (largest step %.3f m)", drift_step))
	check(cam_clear() and car_in_frame(0.02), string.format("the drifting motorcycle stays in the shot (%s)", cam_report()))
	world.lean = 0
	world.fwd.x, world.fwd.y = 0, 1
	tick(50)
	heading = 0
	-- The bike reports its real speed, so the camera is not on the parked-car wall snap.
	world.speed = 18
	local wall_step, wall_body = bike_steps(90, function()
		heading += math.rad(90) / 45
		world.fwd.x, world.fwd.y = -math.sin(heading), math.cos(heading)
		world.car.x += world.fwd.x * 18 / 60
		world.car.y += world.fwd.y * 18 / 60
		world.lean = math.rad(28)
		local c = world.car
		world.boxes = { { c.x + 2.4, c.y - 8, c.z - 1, c.x + 2.7, c.y + 8, c.z + 4 } }
	end)
	world.speed = 0
	check(wall_step < 0.34, string.format("a motorcycle turn beside a wall stays smooth (largest step %.3f m)", wall_step))
	check(wall_body > 0.12 and cam_clear() and car_in_frame(), string.format("the wall turn keeps the lens outside the motorcycle (%.3f m, %s)", wall_body, cam_report()))
	world.boxes = {}
	world.lean = 0
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	tick(50)
	local flat_up = world.cam.z - world.car.z
	local chatter_z, chatter_pitch = 0, 0
	local prev_z, prev_pitch = world.cam.z, world.cam.pitch
	for i = 1, 80 do
		world.fwd.z = 0.16 * math.sin(i * 0.7)
		world.car.y += 16 / 60
		tick()
		if i > 20 then
			chatter_z = math.max(chatter_z, math.abs(world.cam.z - prev_z))
			chatter_pitch = math.max(chatter_pitch, math.abs(world.cam.pitch - prev_pitch))
		end
		prev_z, prev_pitch = world.cam.z, world.cam.pitch
	end
	check(chatter_z < 0.06 and chatter_pitch < 2.2, string.format("motorcycle pitch chatter does not hitch the shot (%.3f m, %.2f deg)", chatter_z, chatter_pitch))
	world.fwd.z = 0
	tick(50)
	-- Rider far sits at the bars. A wheelie holds that low shot, with no jump over the helmet.
	local low_up = world.cam.z - world.car.z
	local low_step, low_prev = 0, low_up
	for _ = 1, 80 do
		world.fwd.z = 0.45
		world.car.y += 12 / 60
		tick()
		local up = world.cam.z - world.car.z
		low_step = math.max(low_step, math.abs(up - low_prev))
		low_prev = up
	end
	check(math.abs(low_prev - low_up) < 0.25 and low_step < 0.05, string.format("a wheelie holds the low Rider far shot (%.2f -> %.2f m, step %.3f)", low_up, low_prev, low_step))
	world.fwd.z = 0
	tick(60)
	-- The wheelie dip and stoppie lift belong to a shot over the rider.
	local ride_d, ride_h, ride_p, ride_f = Config.get("cam_distance"), Config.get("cam_height"), Config.get("cam_pitch"), Config.get("cam_fov")
	Config.set("cam_distance", 18 / 3.28084)
	Config.set("cam_height", 7 / 3.28084)
	Config.set("cam_pitch", -8)
	Config.set("cam_fov", 60)
	tick(120)
	flat_up = world.cam.z - world.car.z
	for _ = 1, 80 do
		world.fwd.z = 0.45
		world.car.y += 12 / 60
		tick()
	end
	local wheelie_up = world.cam.z - world.car.z
	check(wheelie_up < flat_up - 0.22, string.format("a wheelie lowers the camera (%.2f -> %.2f m)", flat_up, wheelie_up))
	check(wheelie_up > world.bbox[6] + 0.08 and cam_clear(), string.format("the wheelie shot stays above the rider (%.2f m)", wheelie_up))
	world.fwd.z = 0
	tick(60)
	flat_up = world.cam.z - world.car.z
	for _ = 1, 80 do
		world.fwd.z = -0.40
		world.car.y += 12 / 60
		tick()
	end
	local stoppie_up = world.cam.z - world.car.z
	check(stoppie_up > flat_up + 0.28, string.format("a front wheelie stop raises the camera (%.2f -> %.2f m)", flat_up, stoppie_up))
	check(car_in_frame(0.02), string.format("the stoppie shot keeps the motorcycle in frame (%s)", cam_report()))
	Config.set("cam_distance", ride_d)
	Config.set("cam_height", ride_h)
	Config.set("cam_pitch", ride_p)
	Config.set("cam_fov", ride_f)
	tick(60)
	world.fwd.z = 0
	world.lean = 0
	world.ground_n = { 0, 0, 1 }
	world.vmodel, world.vtype, world.boat = "stanier", "car", false
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "VEH_HANDLE_00001"
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	world.car.x, world.car.y, world.car.z = 0, 0, 30
	Presets.reset_to_default()
	tick(40)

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
			local flight = p.key == "b:fly_drone" or p.key == "b:fly_drone_dyn" or p.key == "b:chopper_chase"
			scene("wall 6 m behind", { wall_at(c.y - 6.2, c.y - 6.0) }, function(tag)
				if not flight then
					check(world.cam.y > c.y - 6.0, string.format("%s: the camera is in front of the wall (%s)", tag, cam_report()))
				end
			end)
			scene("wall at the bumper", { wall_at(c.y - 2.8, c.y - 2.6) }, function(tag)
				if not flight then
					check(world.cam.y > c.y - 2.6 and world.cam.z > c.z + top + 0.3, string.format("%s: the camera rises over the car, in front of the wall (%s)", tag, cam_report()))
				end
			end)
			scene("garage ceiling at 2.3 m", { { c.x - 30, c.y - 30, c.z + 2.3, c.x + 30, c.y + 30, c.z + 2.6 } }, function(tag)
				if p.key == "b:chopper_chase" then
					check(world.cam.z > c.z + 20, string.format("%s: the chopper keeps its elevation under the ceiling (%s)", tag, cam_report()))
					check(car_in_frame(0.06), string.format("%s: the chopper still shows the car (%s)", tag, cam_report()))
				elseif p.key == "b:fly_drone" or p.key == "b:fly_drone_dyn" then
					check(world.cam.z < c.z + 2.3, string.format("%s: a low ceiling keeps the drone under the deck (%s)", tag, cam_report()))
				else
					check(world.cam.z < c.z + 2.3 and c.y - world.cam.y > 2.3, string.format("%s: the camera stays under the ceiling, behind the car (%s)", tag, cam_report()))
				end
			end)
			-- A barrier just over the line from the camera to the car: the pivot clears it, the body does not.
			local _, _, fz = car_focus()
			local yb = c.y - (2.6 + math.max(0, d - 2.6) * 0.45)
			local zb = fz + (c.z + h - fz) * ((c.y - yb) / d) + 0.35
			scene("low barrier", { { c.x - 30, yb - 0.3, c.z - 5, c.x + 30, yb, zb } }, function(tag)
				if not flight then
					check(car_visible(), string.format("%s: the camera finds a spot where the barrier does not hide the car (%s)", tag, cam_report()))
				end
			end)
			scene("thin pole", { { c.x - 0.15, c.y - d * 0.5 - 0.15, c.z - 5, c.x + 0.15, c.y - d * 0.5 + 0.15, c.z + 15, POLE } }, function(tag)
				if not flight then
					check(math.abs(c.y - world.cam.y - settled_back) < 0.3, string.format("%s: a pole does not pull the camera in (%s, %.1f m before)", tag, cam_report(), settled_back))
				end
			end)
			if d >= 7 then
				scene("bus in front of a wall", { { c.x - 1.3, c.y - 5.0, c.z - 0.5, c.x + 1.3, c.y - 3.6, c.z + 4.0, BUS }, wall_at(c.y - 6.2, c.y - 6.0) }, function(tag)
					if not flight then
						check(world.cam.y > c.y - 6.0, string.format("%s: the wall behind the bus still counts (%s)", tag, cam_report()))
					end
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
	-- Backing up toward a wall: reverse stays on the chase camera, and the lens stays out of the wall.
	for _ = 1, 240 do
		back_up(4)
		world.boxes = { wall_at(world.car.y + 6.0, world.car.y + 6.2) }
		tick()
	end
	check(world.cam.rendering and cam_clear(), "reverse toward a wall keeps the chase camera out of the wall")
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
	local col_status = require("cinecam_collision").status()
	local boom_pct = tonumber(string.match(col_status, "^boom (%d+)%%"))
	check(boom_pct ~= nil and boom_pct >= 95 and string.find(col_status, "car visible", 1, true) ~= nil, "the Debug page shows the collision state: " .. col_status)
	Config.set("cam_probe_foliage", true)
	tick(3)
	check(world.probe_flags == -1, string.format("with foliage on the probes see everything (flags %s)", tostring(world.probe_flags)))
	Config.reset("cam_probe_foliage")
	tick(3)
	check(world.probe_flags == 255, string.format("and by default they skip trees, bushes and leaves (flags %s)", tostring(world.probe_flags)))
	world.gp_pitch = -5
	world.gp_yaw = car_yaw_deg()
	Presets.reset_to_default()
	tick(120)

	print("-- drunk cam")
	Config.reset("drunk_enabled")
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
	-- The shipped defaults (0.5x intensity, 0.5x speed) on every preset, car and motorcycle.
	Config.reset("drunk_intensity")
	Config.reset("drunk_speed")
	Config.set("drunk_enabled", true)
	local drunk_rides = {
		{ name = "car", model = "stanier", vtype = "car", handle = "DRUNKCAR_0000001", box = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 } },
		{ name = "motorcycle", model = "carbonrs", vtype = "bike", handle = "DRUNKBIKE_000001", box = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 } },
	}
	for _, ride in drunk_rides do
		world.vmodel, world.vtype, world.boat = ride.model, ride.vtype, false
		world.bbox = ride.box
		world.veh_handle = ride.handle
		world.boxes = {}
		world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
		for _, p in Presets.list() do
			if p.builtin then
				Presets.apply(p.key)
				tick(150)
				local rlo, rhi, plo, phi, ylo, yhi = math.huge, -math.huge, math.huge, -math.huge, math.huge, -math.huge
				for _ = 1, 900 do
					world.car.y += 10 / 60
					tick()
					local r = world.cam.roll or 0
					rlo, rhi = math.min(rlo, r), math.max(rhi, r)
					plo, phi = math.min(plo, world.cam.pitch), math.max(phi, world.cam.pitch)
					local yaw = ((world.cam.yaw + 180) % 360) - 180
					ylo, yhi = math.min(ylo, yaw), math.max(yhi, yaw)
				end
				local pitch_ok = p.key == "b:chopper_chase" or phi - plo > 0.6
				check(rhi - rlo > 2.0 and pitch_ok, string.format("drunk cam sways %s on %s (roll %.2f, pitch %.2f, yaw %.2f deg)", p.name, ride.name, rhi - rlo, phi - plo, yhi - ylo))
			end
		end
	end
	world.vmodel, world.vtype, world.boat = nil, "car", false
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "VEH_HANDLE_00001"
	Presets.reset_to_default()
	tick(60)
	Config.set("drunk_enabled", false)
	Config.reset("drunk_intensity")
	Config.reset("drunk_speed")

	print("-- elevation: hills, with height left to the road")
	tick(40)
	local flat_z, flat_pitch = world.cam.z, world.cam.pitch
	local flat_rel = world.cam.z - world.car.z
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
	check(max_step < 0.22, string.format("the climb moves the camera smoothly (largest step %.2f m)", max_step))
	check(world.cam.pitch > flat_pitch + 6, string.format("the camera looks up with the hill (%.1f -> %.1f deg)", flat_pitch, world.cam.pitch))
	local climb_rel = world.cam.z - world.car.z
	check(climb_rel < flat_rel + 0.45, string.format("a continuous climb keeps close to the usual height (%.2f m over the car, flat %.2f)", climb_rel, flat_rel))
	check(climb_rel > flat_rel - 0.30, string.format("and it does not sink under the usual height (%.2f m over the car)", climb_rel))
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	local crest_step, crest_z = 0.0, world.cam.z
	for _ = 1, 90 do
		world.car.y += 12 / 60
		tick()
		crest_step = math.max(crest_step, math.abs(world.cam.z - crest_z))
		crest_z = world.cam.z
	end
	check(crest_step < 0.18, string.format("coming over the crest eases the camera down (largest step %.2f m)", crest_step))
	check(math.abs(world.cam.pitch - Config.get("cam_pitch")) < 2.5, string.format("the camera settles back to its pitch on the flat (%.1f deg)", world.cam.pitch))
	local look_z, look_pitch = world.cam.z, world.cam.pitch
	for _ = 1, 18 do
		mouse_look(0, 1.0)
		world.car.y += 12 / 60
		tick()
	end
	check(world.cam.pitch > look_pitch + 8, string.format("mouse up and down move the camera pitch with the game look (%.1f -> %.1f deg)", look_pitch, world.cam.pitch))
	check(math.abs(world.cam.z - look_z) > 0.15, string.format("and the boom follows that look (%.1f -> %.1f)", look_z, world.cam.z))
	world.gp_pitch = Config.get("cam_pitch")
	tick(40)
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
	check(tight_climb > world.bbox[6] + 0.05, string.format("a continuous climb stays above the roof (%.2f m over the car)", tight_climb))
	check(math.abs(tight_climb - tight_flat) < 0.45, string.format("and Low and tight keeps close to its usual height (%.2f -> %.2f)", tight_flat, tight_climb))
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

	-- Street chase over a short city bridge. The look-ahead used to read the raised deck as
	-- an underpass, drop the lens to the floor, and take seconds to climb back.
	;(function()
		print("-- street chase: short bridge")
		Presets.apply("b:street_chase")
		world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
		world.car.x, world.car.y, world.car.z = 0, 0, 30
		world.ground_z = 29.5
		world.speed = 14
		tick(80)
		local street_flat = world.cam.z
		local street_rel = world.cam.z - world.car.z
		local deck_top = world.car.z + 1.45
		local deck_y0, deck_y1 = world.car.y + 14, world.car.y + 42
		world.decks = { { -10, deck_y0, 10, deck_y1, deck_top } }
		world.boxes = { { -10, deck_y0, world.ground_z, 10, deck_y1, deck_top } }
		local before_rise, floor_hits = street_flat, 0
		for _ = 1, 50 do
			world.car.y += 14 / 60
			if world.car.y >= deck_y0 and world.car.y <= deck_y1 then
				world.car.z = deck_top
			end
			tick()
			if world.car.y < deck_y0 then
				before_rise = math.max(before_rise, world.cam.z)
			end
			if world.cam.z < world.car.z + 0.55 then
				floor_hits += 1
			end
		end
		check(before_rise > street_flat + 0.35, string.format("Street chase rises before the short bridge (%.2f -> %.2f)", street_flat, before_rise))
		check(floor_hits == 0, string.format("and the lens never drops to the floor (%d ticks)", floor_hits))
		check(world.cam.z > deck_top + 0.7, string.format("on the bridge the camera stays above the deck (%.2f m)", world.cam.z - deck_top))
		for _ = 1, 80 do
			world.car.y += 14 / 60
			if world.car.y > deck_y1 then
				world.car.z = 30
			elseif world.car.y >= deck_y0 then
				world.car.z = deck_top
			end
			tick()
			if world.cam.z < world.car.z + 0.55 then
				floor_hits += 1
			end
		end
		check(floor_hits == 0, "leaving the bridge still keeps the camera off the floor")
		world.boxes = {}
		world.decks = {}
		local drop_step, prev_drop = 0.0, world.cam.z
		for _ = 1, 90 do
			world.car.y += 14 / 60
			world.car.z = 30
			tick()
			drop_step = math.max(drop_step, math.abs(world.cam.z - prev_drop))
			prev_drop = world.cam.z
		end
		check(drop_step < 0.16, string.format("after the drop the camera eases back like suspension (largest step %.2f m)", drop_step))
		check(math.abs((world.cam.z - world.car.z) - street_rel) < 0.35, string.format("and settles on the Street chase height (%.2f -> %.2f)", street_rel, world.cam.z - world.car.z))
		world.speed = 0
		world.ground_z = 30.0
		Presets.reset_to_default()
		tick(60)
	end)()

	;(function()
		local keep = { x = world.car.x, y = world.car.y, z = world.car.z, ground = world.ground_z, speed = world.speed,
			gyaw = world.gp_yaw, gpitch = world.gp_pitch, boxes = world.boxes, decks = world.decks }
		local ground_native = natives["MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD"]
		local drunk = Config.get("drunk_enabled")
		Config.set("drunk_enabled", false)
		world.boxes, world.decks = {}, {}
		world.ground_z = -100
		local road = function(_y) return 0 end
		natives["MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD"] = function(_x, y, z, out_z, out_n)
			local g = road(y) + 50
			if z < g then
				return false
			end
			local slope = road(y + 0.5) - road(y - 0.5)
			local n = math.sqrt(1 + slope * slope)
			buffer.writef32(out_z, 0, g)
			buffer.writef32(out_n, 0, 0)
			buffer.writef32(out_n, 4, -slope / n)
			buffer.writef32(out_n, 8, 1 / n)
			return true
		end
		local function heading(deg)
			local a = math.rad(deg)
			world.fwd.x, world.fwd.y, world.fwd.z = -math.sin(a), math.cos(a), 0
		end
		local function start(key)
			road = function(_y) return 0 end
			heading(0)
			world.car.x, world.car.y, world.car.z = 0, 0, 50.5
			world.gp_yaw, world.gp_pitch = 0, Config.get("cam_pitch")
			Presets.apply(key)
			tick(200)
		end
		local function go(speed)
			world.car.x += world.fwd.x * speed / 60
			world.car.y += world.fwd.y * speed / 60
			tick()
		end
		local function rel()
			local dx, dy = world.cam.x - world.car.x, world.cam.y - world.car.y
			local fl = math.sqrt(world.fwd.x ^ 2 + world.fwd.y ^ 2)
			local hx, hy = world.fwd.x / fl, world.fwd.y / fl
			return -(dx * hx + dy * hy), dx * hy - dy * hx, world.cam.z - world.car.z
		end
		local function off_deg(a, b)
			return ((a - b + 180) % 360) - 180
		end

		print("-- preset framing matches 2.0.0 on a hill")
		for _, key in { "b:coil_v15", "b:cinematic", "b:low_tight", "b:rider_close", "b:rider_far" } do
			start(key)
			local _, _, flat = rel()
			road = function(y) return math.max(0, y - 10) * 0.08 end
			local high = flat
			for _ = 1, 300 do
				local s = (road(world.car.y + 1.4) - road(world.car.y - 1.4)) / 2.8
				local n = math.sqrt(1 + s * s)
				world.fwd.x, world.fwd.y, world.fwd.z = 0, 1 / n, s / n
				world.car.y += 20 / 60 / n
				world.car.z = road(world.car.y) + 50.5
				tick()
				local _, _, up = rel()
				high = math.max(high, up)
			end
			check(high < flat + 0.25, string.format("%s keeps its height on a hill (%.2f -> %.2f m)", key, flat, high))
		end

		print("-- the lens comes down with a car that stops after a drop")
		for _, key in { "b:coil_v15", "b:cinematic", "b:street_chase" } do
			start(key)
			local _, _, flat = rel()
			world.car.z += 3
			world.car.y += 0.2
			tick(1)
			tick(120)
			world.car.z -= 3
			world.car.y += 0.2
			tick(1)
			tick(120)
			local _, _, up = rel()
			check(math.abs(up - flat) < 0.05, string.format("%s settles on its preset height while parked (%.2f, was %.2f m)", key, up, flat))
		end

		print("-- cinematic chase motion")
		start("b:cinematic")
		local rest_back, _, rest_up = rel()
		local rest_fov = world.cam.fov
		local v, far, jump, last_back = 0, rest_back, 0, rest_back
		for _ = 1, 180 do
			v = math.min(v + 8 / 60, 24)
			go(v)
			local back = rel()
			far = math.max(far, back)
			jump = math.max(jump, math.abs(back - last_back))
			last_back = back
		end
		check(far > rest_back + 0.45 and far < rest_back + 1.3, string.format("a launch drops the lens back (%.2f -> %.2f m)", rest_back, far))
		for _ = 1, 360 do
			go(24)
		end
		local cruise = rel()
		check(math.abs(cruise - rest_back) < 0.35, string.format("a steady cruise returns to the preset distance (%.2f m, preset %.2f)", cruise, rest_back))
		local near, brake_roll = cruise, 0
		last_back = cruise
		while v > 0 do
			v = math.max(0, v - 12 / 60)
			go(v)
			local back = rel()
			near = math.min(near, back)
			jump = math.max(jump, math.abs(back - last_back))
			last_back = back
			brake_roll = math.max(brake_roll, math.abs(world.cam.roll or 0))
		end
		check(near < cruise - 0.2 and near > rest_back - 0.9, string.format("hard braking brings it in (%.2f m)", near))
		check(brake_roll < 0.4, string.format("and braking never sets off the crash shake (%.2f deg)", brake_roll))
		check(jump < 0.06, string.format("the dolly glides (largest step %.3f m)", jump))
		tick(420)
		local back, _, up = rel()
		check(math.abs(back - rest_back) < 0.05 and math.abs(up - rest_up) < 0.05 and math.abs(world.cam.fov - rest_fov) < 0.1,
			string.format("and the parked shot is the preset again (%.2f m back, %.2f up, %.1f FOV)", back, up, world.cam.fov))

		for _, side in { 1, -1 } do
			start("b:cinematic")
			for _ = 1, 150 do
				go(18)
			end
			local a, lead, bank, seen, worst_x = 0, 0, 0, 0, 0
			for i = 1, 120 do
				a += side * 0.7
				heading(a)
				go(18)
				local dx, dy = world.car.x - world.cam.x, world.car.y - world.cam.y
				local boom = math.deg(math.atan2(-dx, dy))
				lead = side * off_deg(world.cam.yaw, boom)
				bank = -side * (world.cam.roll or 0)
				local half = world.cam.fov / 2
				worst_x = math.max(worst_x, math.abs(off_deg(boom, world.cam.yaw)) / half)
				-- The road 25 m on, along the arc the car is driving.
				local ahead = math.rad(a + side * 0.7 * 60 * 25 / 18 / 2)
				local px, py = world.car.x - math.sin(ahead) * 25 - world.cam.x, world.car.y + math.cos(ahead) * 25 - world.cam.y
				if i > 40 and math.abs(off_deg(math.deg(math.atan2(-px, py)), world.cam.yaw)) < half then
					seen += 1
				end
			end
			local name = if side > 0 then "left" else "right"
			check(lead > 5 and lead < 15, string.format("a %s corner turns the lens toward the exit (%.1f deg)", name, lead))
			check(bank > 0.8 and bank < 3.5, string.format("and banks the horizon with it (%.1f deg)", bank))
			check(worst_x < 0.65, string.format("the car stays well inside the frame (%.0f%% of the way out)", worst_x * 100))
			check(seen == 80, string.format("and the road ahead stays on screen (%d of 80 ticks)", seen))
		end

		-- A crash hits the rig once, then it is over.
		start("b:cinematic")
		for _ = 1, 200 do
			go(28)
		end
		local shake = 0
		for _ = 1, 45 do
			tick()
			shake = math.max(shake, math.abs(world.cam.roll or 0))
		end
		check(shake > 0.35 and shake < 2.5, string.format("a crash shakes the lens (%.2f deg)", shake))
		tick(90)
		local after = 0
		for _ = 1, 60 do
			tick()
			after = math.max(after, math.abs(world.cam.roll or 0))
		end
		check(after < 0.25, string.format("and the shake is gone two seconds later (%.2f deg)", after))

		-- With Effects at zero the preset is only a chase camera.
		start("b:cinematic")
		Config.set("fx_strength", 0)
		tick(60)
		local calm_far, calm_roll = 0, 0
		v = 0
		for _ = 1, 150 do
			v = math.min(v + 8 / 60, 24)
			go(v)
			calm_far = math.max(calm_far, (rel()))
			calm_roll = math.max(calm_roll, math.abs(world.cam.roll or 0))
		end
		check(calm_far < rest_back + 0.05 and calm_roll < 0.02, string.format("Effects at zero turns the motion off (%.2f m back, %.2f deg)", calm_far, calm_roll))

		-- Other presets never pick the motion up.
		start("b:low_tight")
		local tight_back = rel()
		local tight_far = tight_back
		v = 0
		for _ = 1, 150 do
			v = math.min(v + 8 / 60, 24)
			go(v)
			tight_far = math.max(tight_far, (rel()))
		end
		check(tight_far < tight_back + 0.05, string.format("Low and tight keeps its own distance on a launch (%.2f -> %.2f m)", tight_back, tight_far))

		natives["MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD"] = ground_native
		Config.set("drunk_enabled", drunk)
		heading(0)
		world.car.x, world.car.y, world.car.z = keep.x, keep.y, keep.z
		world.ground_z, world.speed = keep.ground, keep.speed
		world.gp_yaw, world.gp_pitch = keep.gyaw, keep.gpitch
		world.boxes, world.decks = keep.boxes, keep.decks
		Presets.reset_to_default()
		tick(120)
	end)()

	-- Nose down, backing up the hill. Chase presets keep the camera and the rider in frame.
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = Config.get("cam_pitch")
	tick(30)
	for _, key in { "b:cinematic", "b:rider_close" } do
		Presets.apply(key)
		world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
		tick(80)
		local down = math.rad(16)
		world.fwd.x, world.fwd.y, world.fwd.z = 0, math.cos(down), -math.sin(down)
		world.brake = true
		for _ = 1, 360 do
			world.car.y -= math.cos(down) * 4 / 60
			world.car.z += math.sin(down) * 4 / 60
			tick()
		end
		check(world.cam.rendering, string.format("%s keeps the chase camera on hill reverse", key))
		world.brake = false
		world.gas = true
		for _ = 1, 120 do
			world.car.y += math.cos(down) * 6 / 60
			world.car.z -= math.sin(down) * 6 / 60
			tick()
		end
		world.gas = false
		world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
		tick(80)
		check(world.cam.rendering, string.format("%s chase returns after hill reverse", key))
	end
	Presets.reset_to_default()
	tick(60)

	print("-- quick navigation: markers need the game camera")
	check(world.cam.rendering, "CineCam is showing before Quick Navigation")
	world.pads.DPAD_DOWN = true
	tick(6)
	check(world.cam.rendering, "a tap of D-pad Down does not steal the camera")
	tick(60)
	check(not world.cam.rendering, "holding D-pad Down hands the view back for markers")
	world.pads.DPAD_DOWN = nil
	tick(120)
	check(world.cam.rendering, "CineCam comes back after Quick Navigation closes")
	world.cinematic = true
	tick(45)
	check(not world.cam.rendering, "the cinematic camera keeps the game view")
	world.cinematic = false
	tick(120)
	check(world.cam.rendering, "CineCam comes back after cinematic")
	Config.set("combat_handoff", false)
	world.pads.DPAD_DOWN = true
	tick(70)
	check(not world.cam.rendering, "markers still take the view when combat handoff is off")
	world.pads.DPAD_DOWN = nil
	Config.reset("combat_handoff")
	tick(120)
	check(world.cam.rendering, "and the driving camera returns")
	world.quick_nav = true
	tick(70)
	check(not world.cam.rendering, "the Quick Navigation control yields even without D-pad Down")
	world.pads.RS = true
	tick(2)
	check(not world.cam.rendering, "R3 during Quick Navigation does not take the rear view")
	world.pads.RS = nil
	world.quick_nav = false
	tick(120)
	check(world.cam.rendering, "CineCam comes back after the Quick Navigation control lets go")
	world.pads.DPAD_DOWN = true
	tick(70)
	check(not world.cam.rendering, "markers are up before the rear-view check")
	world.pads.RS = true
	tick(2)
	world.pads.RS, world.pads.DPAD_DOWN = nil, nil
	tick(120)
	check(world.cam.rendering and math.abs(((world.cam.yaw - car_yaw_deg() + 180) % 360) - 180) < 20,
		"R3 on the marker overlay does not leave the camera looking behind")

	print("-- loadout: hold LB needs the game camera")
	check(world.cam.rendering, "CineCam is showing before the loadout")
	world.pads.LB = true
	tick(4)
	check(world.cam.rendering, "a tap of LB does not steal the camera")
	world.pads.LB = nil
	tick(4)
	world.pads.LB = true
	tick(50)
	check(not world.cam.rendering, "holding LB hands the view back for the loadout")
	world.pads.LB = nil
	tick(120)
	check(world.cam.rendering, "CineCam comes back after the loadout closes")
	Config.set("combat_handoff", false)
	world.loadout = true
	tick(50)
	check(not world.cam.rendering, "the loadout control yields even with combat handoff off")
	world.loadout = false
	Config.reset("combat_handoff")
	tick(120)
	check(world.cam.rendering, "and the driving camera returns after the loadout")
	check(next(world.disabled) == nil, "opening the loadout never disables a game control")

	print("-- burnout cam")
	local Presets_ = require("cinecam_presets")
	tick(40) -- stand still so the burnout speed gate can open
	local function burnout_on(key: string, label: string)
		Presets_.apply(key)
		tick(120)
		local chase_z, chase_yaw = world.cam.z, world.cam.yaw
		local prev_x, prev_y, prev_z = world.cam.x, world.cam.y, world.cam.z
		local burn_step = 0.0
		world.gas, world.brake = true, true
		tick(20)
		check(world.cam.z > world.car.z + 1.0, string.format("%s: a short gas-and-brake tap does not drop the camera (cam z %.1f)", label, world.cam.z))
		for _ = 1, 100 do
			tick()
			burn_step = math.max(burn_step, math.sqrt((world.cam.x - prev_x) ^ 2 + (world.cam.y - prev_y) ^ 2 + (world.cam.z - prev_z) ^ 2))
			prev_x, prev_y, prev_z = world.cam.x, world.cam.y, world.cam.z
		end
		if key == "b:fly_drone" or key == "b:fly_drone_dyn" or key == "b:chopper_chase" then
			local floor = if key == "b:chopper_chase" then 20.0 else 1.8
			check(world.cam.z > world.car.z + floor, string.format("%s: holding gas and brake keeps the aerial shot (cam z %.1f, car z %.1f)", label, world.cam.z, world.car.z))
			check(math.abs(((world.cam.yaw - chase_yaw + 180) % 360) - 180) < 12, string.format("%s: burnout does not swing the aerial shot (%.0f deg off the chase)", label, math.abs(((world.cam.yaw - chase_yaw + 180) % 360) - 180)))
		else
			check(world.cam.z < world.car.z + 0.7, string.format("%s: holding gas and brake drops the camera to the tires (cam z %.1f, car z %.1f)", label, world.cam.z, world.car.z))
			check(math.abs(((world.cam.yaw - chase_yaw + 180) % 360) - 180) > 25, string.format("%s: the burnout shot swings to the rear quarter (%.0f deg off the chase)", label, math.abs(((world.cam.yaw - chase_yaw + 180) % 360) - 180)))
		end
		check(burn_step < (if key == "b:fly_drone" or key == "b:fly_drone_dyn" or key == "b:chopper_chase" then 0.66 else 0.48), string.format("%s: the burnout hold stays smooth (largest step %.2f m)", label, burn_step))
		world.gas, world.brake = false, false
		local back_step = 0.0
		prev_x, prev_y, prev_z = world.cam.x, world.cam.y, world.cam.z
		for _ = 1, 90 do
			tick()
			back_step = math.max(back_step, math.sqrt((world.cam.x - prev_x) ^ 2 + (world.cam.y - prev_y) ^ 2 + (world.cam.z - prev_z) ^ 2))
			prev_x, prev_y, prev_z = world.cam.x, world.cam.y, world.cam.z
		end
		local back_slack = if key == "b:fly_drone" or key == "b:fly_drone_dyn" or key == "b:chopper_chase" then 1.6 else 0.6
		check(world.cam.z > chase_z - back_slack, string.format("%s: letting go eases the camera back up (%.1f)", label, world.cam.z))
		check(back_step < 0.48, string.format("%s: leaving the burnout stays smooth (largest step %.2f m)", label, back_step))
	end
	burnout_on("b:coil_v15", "Coil V15")
	burnout_on("b:fly_drone", "Flying drone")
	burnout_on("b:fly_drone_dyn", "Dynamic drone")
	burnout_on("b:chopper_chase", "Chopper chase")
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
	local left_step, prev_lx, prev_ly, prev_lz = 0.0, world.cam.x, world.cam.y, world.cam.z
	for _ = 1, 110 do
		tick()
		left_step = math.max(left_step, math.sqrt((world.cam.x - prev_lx) ^ 2 + (world.cam.y - prev_ly) ^ 2 + (world.cam.z - prev_lz) ^ 2))
		prev_lx, prev_ly, prev_lz = world.cam.x, world.cam.y, world.cam.z
	end
	local left_side, left_lift = flank()
	check(left_side < -2.5, string.format("burnout with the left stick puts the camera on the left (%.1f m)", left_side))
	check(left_lift > 1.3, string.format("and rises to the 360 diagonal (%.1f m up)", left_lift))
	check(left_step < 0.32, string.format("the left burnout 360 eases across (largest step %.2f m)", left_step))
	world.axes.LX = 0
	world.axes.RX = 1
	local right_step, prev_rx, prev_ry, prev_rz = 0.0, world.cam.x, world.cam.y, world.cam.z
	for _ = 1, 110 do
		tick()
		right_step = math.max(right_step, math.sqrt((world.cam.x - prev_rx) ^ 2 + (world.cam.y - prev_ry) ^ 2 + (world.cam.z - prev_rz) ^ 2))
		prev_rx, prev_ry, prev_rz = world.cam.x, world.cam.y, world.cam.z
	end
	local right_side, right_lift = flank()
	check(right_side > 2.5, string.format("burnout with the right stick puts the camera on the right (%.1f m)", right_side))
	check(right_lift > 1.3, string.format("the right stick 360 stays up on the diagonal (%.1f m up)", right_lift))
	check(right_step < 0.32, string.format("the right burnout 360 eases across (largest step %.2f m)", right_step))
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
		local status = require("cinecam_camera").status()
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
	check(tall_d > close_d - 0.05 and tall_d < close_d + 0.7 and string.find(tall_status, "burnout close", 1, true) ~= nil,
		string.format("a longer sedan stays on the close shot and clears the longer hull (%.2f m, %s)", tall_d, tall_status))
	world.vclass, world.vtype, world.vmodel = 6, "car", "akane"
	world.bbox = { -1.5, -3.6, -0.5, 1.5, 3.6, 1.4 }
	world.veh_handle = "SPORTFAR_HANDLE1"
	tick(40)
	local sports_d, sports_status = burnout_reach()
	check(string.find(sports_status, "burnout close", 1, true) ~= nil,
		string.format("a sports car stays on Close even with a long wide box (%.2f m, %s)", sports_d, sports_status))
	world.vmodel = nil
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
	Config.set("burnout_zoom_far", "close")
	tick(20)
	local forced_close, forced_close_status = burnout_reach()
	check(forced_close > close_d + 0.8 and string.find(forced_close_status, "burnout close", 1, true) ~= nil,
		string.format("Close family override puts the close rig on a truck and clears the hull (%.2f m, %s)", forced_close, forced_close_status))
	Config.reset("burnout_zoom_far")
	Config.set("burnout_zoom_close", "far")
	world.vclass, world.big, world.vtype = 1, false, "car"
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "VEH_HANDLE_00001"
	tick(40)
	local forced_far, forced_far_status = burnout_reach()
	check(forced_far > close_d + 1.0 and string.find(forced_far_status, "burnout far", 1, true) ~= nil,
		string.format("Far family override puts the truck shot on a sedan (%.2f m, %s)", forced_far, forced_far_status))
	Config.reset("burnout_zoom_close")
	Config.set("burnout_zoom_mid", "far")
	world.vclass, world.big, world.vtype = 1, false, "car"
	world.veh_handle = "VEH_HANDLE_00001"
	tick(40)
	local sedan_after_mid, sedan_after_mid_status = burnout_reach()
	check(math.abs(sedan_after_mid - close_d) < 0.35 and string.find(sedan_after_mid_status, "burnout close", 1, true) ~= nil,
		string.format("changing Mid family does not change a sedan Close shot (%.2f m, %s)", sedan_after_mid, sedan_after_mid_status))
	Config.reset("burnout_zoom_mid")
	world.vclass, world.vtype = 8, "bike"
	world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
	world.veh_handle = "BIKE_HANDLE_0001"
	tick(40)
	local bike_d, bike_status = burnout_reach()
	check(bike_d < close_d - 0.4 and string.find(bike_status, "burnout close", 1, true) ~= nil,
		string.format("a motorcycle uses the scaled close burnout shot (%.2f m, sedan %.2f m, %s)", bike_d, close_d, bike_status))
	world.vclass, world.big, world.vtype = 1, false, "car"
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "VEH_HANDLE_00001"
	tick(60)

	print("-- phone: the game's first-person phone view takes over")
	local Combat_ = Combat
	check(world.cam.rendering, "CineCam is showing before the phone comes out")
	world.phone_ui = true
	tick(2)
	check(world.cam.rendering, "taking out the phone starts the glide to the game view")
	tick(45)
	check(not world.cam.rendering and last_render().on == false, "taking out the phone hands the screen back to the game")
	tick(30)
	check(string.find(Combat_.status(), "phone", 1, true) ~= nil, "the handoff is for the phone: " .. Combat_.status())
	check(not world.cam.exists, "the phone gets the screen with no CineCam camera left active")
	check(world.hd == nil and world.stream_focus == nil, "the phone leaves streaming focus and the HD area to the game")
	check(world.stream_frustum == nil or world.stream_frustum[1] == false, "the phone leaves the streaming frustum to the game")
	world.phone_ui = false
	tick(120)
	check(world.cam.rendering, "CineCam glides back after the phone is put away")

	print("-- phone camera apps keep the screen")
	world.phone_ui = true
	tick(45)
	world.scene_cam = 93 -- the phone camera app's own camera
	world.phone_ui = false -- the phone checks drop out while the app is open
	tick(180)
	check(not world.cam.rendering and not world.cam.exists, "CineCam stays off while a phone app's camera has the screen")
	check(world.hd == nil and world.stream_focus == nil, "a phone app's camera keeps streaming to itself")
	world.scene_cam = nil
	tick(180)
	check(world.cam.rendering, "CineCam comes back once the phone app lets go")
	Config.set("combat_handoff", false)
	Config.set("combat_hide_arrows", false)
	world.phone = true
	tick(45)
	check(not world.cam.rendering, "the phone hands off even with the combat handoff turned off")
	world.phone = false
	tick(120)
	check(world.cam.rendering, "and comes back after")
	Config.reset("combat_handoff")
	Config.reset("combat_hide_arrows")

	print("-- garages and mod shops: CineCam stands down completely")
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
	-- Driving slowly into a garage interior.
	world.interior, world.speed = 21, 3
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
	world.interior, world.speed = 0, 0
	tick(40)
	Config.set("garage_off", false)
	shop_on()
	tick(30)
	check(world.cam.rendering, "the menu switch keeps CineCam on in the shop")
	shop_off()
	tick(40)
	Config.reset("garage_off")

	print("-- passenger seats and mission firefights stay vanilla")
	check(world.cam.rendering, "CineCam is showing while driving")
	check(Config.get("passenger_cam") == false, "passenger seats keep the game camera by default")
	world.driver_ped = "NPC_DRIVER_00001"
	tick(10)
	check(not world.cam.rendering and last_render().on == false, "a passenger seat hands the screen to the game at once")
	local passenger_probes = world.probes
	tick(40)
	check(world.probes == passenger_probes and not world.cam.rendering, "and CineCam stays fully off in the passenger seat")
	Config.set("passenger_cam", true)
	tick(80)
	check(world.cam.rendering, "CineCam as passenger brings the driving camera back in that seat")
	Config.reset("passenger_cam")
	tick(10)
	check(not world.cam.rendering, "turning CineCam as passenger off returns the seat to the game camera")
	world.driver_ped = nil
	tick(80)
	check(world.cam.rendering, "taking the wheel brings CineCam back")
	-- Choppers, planes and boats use the same passenger stand-down as cars.
	local rides = {
		{ name = "chopper", model = "maverick", vtype = "heli", boat = false, seat = 0 },
		{ name = "plane", model = "shamal", vtype = "plane", boat = false, seat = 1 },
		{ name = "boat", model = "dinghy", vtype = "boat", boat = true, seat = 0 },
	}
	for _, ride in rides do
		world.vmodel, world.vtype, world.boat = ride.model, ride.vtype, ride.boat
		world.bbox = if ride.vtype == "boat" then { -1.2, -3.4, -0.4, 1.2, 3.2, 1.6 } else { -2.0, -4.0, -0.6, 2.0, 4.0, 2.4 }
		world.veh_handle = if ride.name == "chopper" then "CHOPPERPASS00001" elseif ride.name == "plane" then "PLANEPASSENG0001" else "BOATPASSENGE0001"
		world.driver_ped = "NPC_DRIVER_00001"
		world.player_seat = ride.seat
		tick(40)
		check(not world.cam.rendering, "a " .. ride.name .. " passenger seat keeps the game camera")
		world.driver_ped, world.player_seat = nil, nil
		tick(80)
		check(world.cam.rendering, "flying or driving the " .. ride.name .. " brings CineCam back")
	end
	world.vmodel, world.vtype, world.boat = "maverick", "heli", false
	world.bbox = { -2.0, -4.0, -0.6, 2.0, 4.0, 2.4 }
	world.veh_handle = "HELIGUNNER000001"
	world.driver_ped = "NPC_DRIVER_00001"
	world.player_seat, world.turret_seat = 2, 2
	tick(40)
	check(not world.cam.rendering, "a chopper turret seat keeps the game camera")
	world.driver_ped, world.player_seat, world.turret_seat = nil, nil, nil
	world.empty_driver = true
	world.player_seat, world.turret_seat = 2, 2
	tick(40)
	check(not world.cam.rendering, "a chopper gunner seat stays vanilla when the pilot seat is empty")
	world.empty_driver, world.player_seat, world.turret_seat = nil, nil, nil
	tick(80)
	check(world.cam.rendering, "taking the chopper stick brings CineCam back")
	world.driver_seat, world.player_seat = 0, 0
	world.veh_handle = "HELIDRIVERSEAT01"
	tick(40)
	check(world.cam.rendering, "a chopper whose driver seat is not -1 still keeps CineCam while flying")
	world.driver_seat, world.player_seat = nil, nil
	world.vmodel, world.vtype, world.boat = "stanier", "car", false
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "VEH_HANDLE_00001"
	tick(40)
	check(world.cam.rendering, "the car is driving again after the aircraft and boat seats")
	world.mission = true
	tick(40)
	check(world.cam.rendering, "driving in a mission keeps CineCam")
	world.shooting = true
	tick(5)
	check(not world.cam.rendering, "shooting in a mission stands CineCam down at once")
	world.shooting = false
	tick(120)
	check(not world.cam.rendering, "and it stays vanilla while the mission firefight is still recent")
	tick(240)
	check(world.cam.rendering, "a quiet stretch after the firefight brings CineCam back")
	check(Config.apply_snapshot({ mission_off = true }) == 0, "a leftover mission_off snapshot is ignored")
	tick(10)
	check(world.cam.rendering, "a leftover mission_off save still keeps CineCam while driving a mission")
	Config.set("passenger_cam", true)
	world.driver_ped = "NPC_DRIVER_00001"
	tick(80)
	check(world.cam.rendering, "CineCam as passenger also runs in a mission passenger seat")
	world.shooting = true
	tick(5)
	check(not world.cam.rendering, "shooting from that passenger seat still stands the mission fight down")
	world.shooting = false
	world.driver_ped = nil
	Config.reset("passenger_cam")
	tick(360)
	check(world.cam.rendering, "the mission drive comes back after the passenger fight")
	world.mission = false
	tick(80)
	check(world.cam.rendering, "CineCam is back after the mission")
	world.shooting = true
	tick(2)
	check(world.cam.rendering, "free-roam shooting keeps CineCam on screen while the handoff glides")
	tick(40)
	check(not world.cam.rendering, "free-roam shooting still hands off to the game view")
	world.shooting = false
	tick(80)
	check(world.cam.rendering, "CineCam is back after the free-roam drive-by")

	print("-- override preset: Home forces one preset on every vehicle")
	do
		local P = require("cinecam_presets")
		Config.reset("override_enabled")
		Config.set("override_preset", "")
		P.apply("b:cinematic")
		tick(20)
		world.vmodel, world.vtype, world.boat = "carbonrs", "bike", false
		world.bbox = { -0.40, -1.12, -0.30, 0.40, 1.12, 0.65 }
		world.veh_handle = "OVERRIDEBIKE0001"
		tick(40)
		check(P.active_key() == "b:rider_far", "a motorcycle comes up on Rider far before the override")
		press(0x24)
		tick(10)
		check(Config.get("override_enabled") == true and Config.get("override_preset") == "b:cinematic", string.format("Home turns the override on with the global preset (%s)", tostring(Config.get("override_preset"))))
		check(P.active_key() == "b:cinematic", string.format("the override loads on the motorcycle (%s)", tostring(P.active_key())))
		press(0x24)
		tick(10)
		check(Config.get("override_enabled") == false and P.active_key() == "b:rider_far", string.format("Home again turns it off and the motorcycle gets Rider far back (%s)", tostring(P.active_key())))
		Config.set("override_preset", "b:street_chase")
		press(0x24)
		tick(10)
		check(Config.get("override_enabled") == true and P.active_key() == "b:street_chase", string.format("Home turns on the picked preset (%s)", tostring(P.active_key())))
		world.vmodel, world.vtype = "stanier", "car"
		world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
		world.veh_handle = "OVERRIDECAR00001"
		tick(40)
		check(P.active_key() == "b:street_chase", "the override keeps loading on a car")
		world.pads.SHARE = true
		tick()
		world.pads.SHARE = nil
		tick(10)
		check(Config.get("override_enabled") == true and P.active_key() == "b:street_chase", "the pad Share button does not switch the override")
		check(Config.set("override_key", { kind = "pad", name = "SHARE" }) == false, "the override key rejects a pad bind")
		press(0x24)
		tick(10)
		check(Config.get("override_enabled") == false and P.active_key() == "b:cinematic", string.format("Home again brings the global preset back (%s)", tostring(P.active_key())))
		Config.reset("override_enabled")
		Config.reset("override_preset")
		Config.reset("override_key")
		world.veh_handle = "VEH_HANDLE_00001"
		tick(30)
	end

	print("-- focus and highlights: the view stays where it is")
	;(function()
		local function turned(base: number): number
			return math.abs(((world.cam.yaw - base + 180) % 360) - 180)
		end
		-- The car is parked in these checks, so any change in the shot is the camera's own.
		local held
		local function mark()
			held = { x = world.cam.x, y = world.cam.y, z = world.cam.z, yaw = world.cam.yaw, pitch = world.cam.pitch, fov = world.cam.fov }
		end
		local function change(): number
			local dx, dy, dz = world.cam.x - held.x, world.cam.y - held.y, world.cam.z - held.z
			return math.max(math.sqrt(dx * dx + dy * dy + dz * dz), turned(held.yaw), math.abs(world.cam.pitch - held.pitch), math.abs(world.cam.fov - held.fov))
		end
		-- Runs ticks and returns the largest change from the mark, and whether CineCam kept the screen.
		local function watch(ticks: number, step: ((number) -> ())?): (number, boolean)
			local worst, shown = 0, true
			for i = 1, ticks do
				if step ~= nil then
					step(i)
				end
				tick()
				worst = math.max(worst, change())
				shown = shown and world.cam.rendering
			end
			return worst, shown
		end
		local function count_logs(text: string): number
			local n = 0
			for _, line in world.logs do
				if string.find(line, text, 1, true) then
					n += 1
				end
			end
			return n
		end
		local function start_chord()
			world.pads.LS, world.pads.RS = true, true
			world.time_scale = 0.35
		end
		local function lift_chord()
			world.pads.LS, world.pads.RS = nil, nil
		end

		Presets_.apply("b:cinematic")
		settle_chase()
		tick(300)
		mark()
		local before = count_logs("Focus hold")
		start_chord()
		local worst, shown = watch(45)
		check(count_logs("Focus hold") > before, "LS + RS is seen as Focus")
		check(shown and worst < 0.3, string.format("LS + RS leaves the shot alone (%.2f)", worst))
		lift_chord()
		worst, shown = watch(30, function()
			world.gp_yaw += 2
		end)
		check(shown and worst < 0.3, string.format("the hidden camera turning during Focus does not move the shot (%.2f)", worst))
		world.gas = true
		worst, shown = watch(30)
		world.gas = false
		check(shown and worst < 0.3, string.format("gas during Focus does not move the shot (%.2f)", worst))
		world.gp_yaw = car_yaw_deg()
		world.time_scale = 1
		worst, shown = watch(150)
		check(shown and worst < 0.3, string.format("the shot stays as Focus ends (%.2f)", worst))

		-- A look to the side has to survive the game centring its own camera.
		for _, kind in { "a highlight", "LS + RS" } do
			settle_chase()
			tick(60)
			local centre = world.cam.yaw
			for _ = 1, 15 do
				world.gp_yaw += 3
				world.look_lr, world.axes.RX = 1, 1
				tick()
			end
			world.look_lr, world.axes.RX = 0, 0
			tick(60)
			check(turned(centre) > 30, string.format("the player looks to the side before %s (%.0f deg)", kind, turned(centre)))
			mark()
			if kind == "a highlight" then
				world.interactive_focus = true
			else
				start_chord()
			end
			tick()
			lift_chord()
			world.gp_yaw = car_yaw_deg()
			worst, shown = watch(30)
			check(shown and worst < 0.3, string.format("%s keeps the angle the player had (%.2f)", kind, worst))
			world.interactive_focus = false
			world.time_scale = 1
			worst, shown = watch(180)
			check(shown and worst < 0.3, string.format("and that angle is still there after %s (%.2f)", kind, worst))
		end

		settle_chase()
		tick(60)
		world.interactive_focus = true
		tick(5)
		local from = world.cam.yaw
		world.axes.RX = 1
		tick(20)
		world.axes.RX = 0
		tick(2)
		check(turned(from) > 10, string.format("the right stick still looks around during Focus (%.0f deg)", turned(from)))
		mark()
		worst = watch(30)
		check(worst < 0.3, string.format("and the view stays where the player put it (%.2f)", worst))
		world.interactive_focus = false
		tick(60)
		check(next(world.disabled) == nil, "Focus never disables a game control")
		check(turned(from) > 10, "parked, the look from Focus stays after it ends")
		world.gp_yaw = car_yaw_deg()
		local biggest, last = 0, world.cam.yaw
		for _ = 1, 420 do
			world.car.y += 12 / 60
			tick()
			biggest = math.max(biggest, turned(last))
			last = world.cam.yaw
		end
		check(turned(car_yaw_deg()) < 5 and biggest < 6, string.format("driving on eases that look home (%.0f deg left, largest step %.1f deg)", turned(car_yaw_deg()), biggest))

		-- The frame rate climbs when Focus ends. Against the baseline frozen during Focus that
		-- read as a slowed clock, and Focus never let go.
		settle_chase()
		local released = count_logs("Focus released")
		start_chord()
		tick(2)
		lift_chord()
		tick(45)
		world.time_scale = 1
		world.frame_time = 1 / 90
		local over = 0
		while count_logs("Focus released") == released and over < 600 do
			tick()
			over += 1
		end
		world.frame_time = nil
		check(over <= 150, string.format("a faster frame after Focus still ends it (%d ticks)", over))

		local function drive_on()
			settle_chase()
			for _ = 1, 90 do
				world.car.y += 8 / 60
				tick()
			end
			return world.cam.yaw
		end
		local start = drive_on()
		world.pads.RS = true
		tick(3)
		check(turned(start) > 160, "a separate R3 still looks behind after the Focus chord")
		world.pads.RS = nil
		tick(4)

		-- R3 a frame ahead of L3 is still the chord.
		start = drive_on()
		mark()
		world.pads.RS = true
		tick(1)
		local flash = turned(start)
		world.pads.LS = true
		for _ = 1, 20 do
			tick()
			flash = math.max(flash, turned(start))
		end
		check(flash < 1, string.format("R3 just ahead of L3 never flashes the rear view (%.1f deg)", flash))
		lift_chord()
		tick(90)

		print("-- focus chord release on a stuck pad report")
		world.ability_meter = 100
		settle_chase()
		tick(300)
		mark()
		released = count_logs("Focus released")
		world.pads.LS, world.pads.RS = true, true
		worst, shown = watch(200)
		check(shown and worst < 0.3, string.format("a stuck LS + RS report leaves the shot alone (%.2f)", worst))
		check(count_logs("Focus released") > released, "and Focus still lets go of it")
		local started = false
		for _, line in world.logs do
			if string.find(line, "Focus hold", 1, true) and string.find(line, "pad=sdl3", 1, true) and string.find(line, "LS=true", 1, true) then
				started = true
			end
		end
		check(started, "Focus start logs the pad backend and the stick clicks")
		lift_chord()
		tick(20)
		start = drive_on()
		world.pads.RS = true
		tick(3)
		check(turned(start) > 160, "R3 after a stuck Focus chord still looks behind")
		world.pads.RS = nil
		tick(4)
		check(string.find(require("cinecam_camera").status(), "pad sdl3", 1, true) ~= nil, "Debug camera status shows the pad backend: " .. require("cinecam_camera").status())

		Presets_.apply("b:fly_drone")
		tick(120)
		world.focus = true
		world.time_scale = 0.35
		mark()
		_, shown = watch(45)
		check(shown, "Flying drone keeps its shot through Focus")
		world.focus = false
		world.time_scale = 1
		tick(60)
		Presets_.apply("b:cinematic")
		settle_chase()

		for _, handoff in { true, false } do
			Config.set("combat_handoff", handoff)
			tick(60)
			local resets = world.gp_resets
			mark()
			world.focus = true
			world.aimcam = true
			worst, shown = watch(45)
			check(shown and worst < 0.3, string.format("an aim camera reported by Focus is no drive-by, combat handoff %s (%.2f)", tostring(handoff), worst))
			check(world.gp_resets == resets, "Focus does not reset the game camera")
			world.focus = false
			world.aimcam = false
			tick(90)
		end
		Config.reset("combat_handoff")

		-- The game may put its own camera on screen for Focus. CineCam must not fight it.
		world.focus_takes_view = true
		world.focus = true
		tick(12)
		check(not world.cam.rendering, "CineCam steps aside when the game puts its own camera up for Focus")
		world.focus = false
		world.focus_takes_view = false
		tick(120)
		check(world.cam.rendering, "and glides back after that Focus")

		print("-- focus mode during a drive-by")
		world.driveby = true
		tick(60)
		check(not world.cam.rendering, "drive-by has the screen")
		world.focus = true
		world.aimcam = true
		world.driveby = false -- the game may stop reporting the drive-by while focus aims
		local resets_focus = world.gp_resets
		tick(180)
		check(not world.cam.rendering, "focus mode keeps the drive-by view instead of bringing CineCam back")
		check(world.gp_resets == resets_focus, "and the game's aim is left alone")
		world.focus = false
		world.aimcam = false
		tick(240)
		check(world.cam.rendering, "CineCam comes back once focus and the drive-by end")
		world.focus = true
		tick(45)
		check(world.cam.rendering, "unarmed Focus keeps the CineCam shot")
		resets_focus = world.gp_resets
		world.driveby = true
		tick(60)
		check(not world.cam.rendering and world.gp_resets == resets_focus, "a drive-by started during focus hands over without resetting the aim")
		world.driveby = false
		world.focus = false
		tick(240)
	end)()

	print("-- speed, nitro and drift")
	local Fx = require("cinecam_fx")
	Presets.reset_to_default()
	world.fwd.x, world.fwd.y = 0, 1
	local function drive(speed: number, ticks: number)
		for _ = 1, ticks do
			world.car.y += speed / 60
			tick()
		end
	end
	drive(5, 120)
	check(world.cam.rendering, "CineCam is showing for the speed tests")
	local base_fov = world.cam.fov
	check(math.abs(base_fov - 50) < 1.5, string.format("no extra lens at city speed (%.1f deg)", base_fov))
	-- Long enough for the launch to settle, so the nitro numbers start from a steady cruise.
	drive(55, 420)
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
	world.nitro = false
	drive(55, 80)
	local boat_fov = world.cam.fov
	world.nitro = true
	drive(55, 120)
	wind_n, streak_n = Fx.counts()
	check(math.abs(world.cam.fov - boat_fov) < 0.5 and streak_n == 0 and wind_n == 0, string.format("boats get no speed effects (%.1f deg)", world.cam.fov))
	world.nitro = false
	world.vtype = "car"
	world.boat = false
	world.veh_handle = "VEH_HANDLE_00001"
	drive(5, 120)

	drive(15, 60)

	-- Ordinary cornering at speed: the car goes where it points, so it is not a drift.
	local Dynamics = require("cinecam_dynamics")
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

	-- High and flight views keep following the car. A slide must not swing those shots
	-- toward the travel direction or drop them onto the 360 flank.
	local function slide_jitter(key: string, label: string)
		Presets.apply(key)
		world.fwd.x, world.fwd.y = 0, 1
		world.car.x, world.car.y = 0, 0
		drive(20, 90)
		local a = math.rad(32)
		world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
		local yaw_step, pos_step = 0.0, 0.0
		local prev_yaw, prev_x, prev_y, prev_z = world.cam.yaw, world.cam.x, world.cam.y, world.cam.z
		local high_before = world.cam.z - world.car.z
		for i = 1, 150 do
			world.car.y += 24 / 60
			if i % 8 == 0 then
				world.fwd.x, world.fwd.y = -math.sin(a + math.rad(6)), math.cos(a + math.rad(6))
			elseif i % 8 == 4 then
				world.fwd.x, world.fwd.y = -math.sin(a - math.rad(6)), math.cos(a - math.rad(6))
			end
			tick()
			yaw_step = math.max(yaw_step, math.abs(((world.cam.yaw - prev_yaw + 180) % 360) - 180))
			local dx, dy, dz = world.cam.x - prev_x, world.cam.y - prev_y, world.cam.z - prev_z
			pos_step = math.max(pos_step, math.sqrt(dx * dx + dy * dy + dz * dz))
			prev_yaw, prev_x, prev_y, prev_z = world.cam.yaw, world.cam.x, world.cam.y, world.cam.z
		end
		-- A drift corner keeps the drone behind the car so the road ahead stays in view.
		local yaw_lim = if key == "b:fly_drone" then 14.0 else 3.2
		local pos_lim = if key == "b:fly_drone" then 3.2 else 1.4
		check(yaw_step < yaw_lim, string.format("%s stays steady through a hard slide (%.2f deg yaw step)", label, yaw_step))
		check(pos_step < pos_lim, string.format("%s does not hitch through a hard slide (%.2f m step)", label, pos_step))
		check(car_in_frame(0.08), string.format("%s keeps the car in the slide shot (%s)", label, cam_report()))
		return high_before
	end
	slide_jitter("b:fly_drone", "Flying drone")
	check(world.cam.z - world.car.z > 2.0, string.format("Flying drone stays off the 360 flank through the slide (%.1f m)", world.cam.z - world.car.z))
	slide_jitter("b:chopper_chase", "Chopper chase")
	check(world.cam.z - world.car.z > 20, string.format("Chopper chase stays high through the slide (%.1f m)", world.cam.z - world.car.z))
	Presets.reset_to_default()
	world.fwd.x, world.fwd.y = 0, 1
	drive(5, 120)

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
	local old = Presets.list()[11]
	check(old.name == "Old" and old.values.fx_strength == 1.5 and old.values.drift_freedom == 0.85, "custom presets from 1.0 load with the default effect levels")
	check(old.values.combat_handoff == true and old.values.nos_enabled == true, "and with the default combat and nitro switches")
	Config.set("combat_handoff", false)
	Config.set("nos_enabled", false)
	local ok_user = Presets.save_new()
	local saved = Presets.current()
	check(ok_user and saved ~= nil and saved.values.combat_handoff == false and saved.values.nos_enabled == false,
		"a user preset stores combat and effects with the camera look")
	Config.set("combat_handoff", true)
	Config.set("nos_enabled", true)
	Presets.apply(saved.key)
	check(Config.get("combat_handoff") == false and Config.get("nos_enabled") == false, "loading that user preset restores combat and effects")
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
	check(world.lod[world.veh_handle] == nil or world.lod[world.veh_handle] == world.lod_default, "the car's detail distance stays with the game when the view closes")
	check(world.stream_focus == nil and world.hd == nil, "streaming focus and the HD area stay with the game when the view closes")
	r = last_render()
	check(r.on == false, "render handed back to the game")
	check(#shown() == 0 and next(world.objects) ~= nil, "every arrow and road piece is hidden, and the objects wait for the next drive")
	local made = world.object_count

	print("-- auto mode")
	world.in_vehicle = true
	tick(10)
	check(world.cam.exists and world.cam.rendering, "auto mode starts the CineCam view on entry")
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
	check(#shown("arrow") == 4 and #shown("road") >= 18 and require("cinecam_props").count() <= 32,
		"both the standing arrows and road band reacquire missing objects without a route change")

	print("-- script removed")
	unload_fn("removed")
	check(next(world.objects) == nil, "removing the script deletes every object it made")

	print("-- catalog, class fallback, preset hold and collision on every body")
	-- Script unload shuts the camera down. Auto mode starts it again on a fresh entry.
	world.in_vehicle = false
	tick(5)
	world.in_vehicle = true
	world.vmodel, world.vtype, world.boat = "stanier", "car", false
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "VEH_HANDLE_00001"
	tick(20)
	check(world.cam.rendering, "CineCam is rendering for catalog and collision checks: " .. require("cinecam_camera").status())
	local Vehicles_ = require("cinecam_vehicles")
	local Scenarios_ = require("cinecam_scenarios")
	local function type_for(body: string): string
		if body == "boat" then
			return "boat"
		end
		if body == "aircraft" then
			return "heli"
		end
		if body == "quad" then
			return "quad"
		end
		if body == "motorcycle" or body == "offroad_motorcycle" or body == "scooter" then
			return "bike"
		end
		if body == "bicycle" then
			return "bicycle"
		end
		return "car"
	end
	local function handle_for(i: number): string
		return string.format("MDLHANDLE_%06d", i)
	end
	check(Vehicles_.count() == 329, string.format("the VISE catalog has every base model (%d)", Vehicles_.count()))
	local catalog_miss = 0
	for i, name in Vehicles_.names() do
		local body = Vehicles_.body_for_name(name)
		world.vmodel = name
		world.vtype = type_for(body or "sedan")
		world.vclass = 1
		world.boat = body == "boat"
		world.bbox = if body == "boat" then { -1.2, -3.4, -0.4, 1.2, 3.2, 1.6 }
			elseif body == "aircraft" then { -2.0, -4.0, -0.6, 2.0, 4.0, 2.4 }
			elseif body == "large" then { -1.3, -4.2, -0.6, 1.3, 3.8, 3.2 }
			elseif body == "suv" or body == "pickup" or body == "van" or body == "offroad" then { -1.15, -2.7, -0.55, 1.15, 2.6, 1.95 }
			elseif body == "scooter" then { -0.30, -0.85, -0.25, 0.30, 0.80, 1.55 }
			elseif body == "motorcycle" or body == "offroad_motorcycle" or body == "bicycle" or body == "quad" then { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
			else { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
		world.veh_handle = handle_for(i)
		tick(3)
		if Scenarios_.current() ~= Vehicles_.category_id(body) then
			catalog_miss += 1
			check(false, string.format("%s resolved to %s, expected %s", name, Scenarios_.current(), tostring(body)))
		end
	end
	check(catalog_miss == 0, string.format("every VISE model resolves to the expected body (%d misses)", catalog_miss))

	world.vmodel = nil
	world.boat = false
	local class_expect = {
		[0] = "vehicle.compact",
		[1] = "vehicle.sedan",
		[2] = "vehicle.suv",
		[3] = "vehicle.coupe",
		[4] = "vehicle.muscle",
		[5] = "vehicle.sports_classic",
		[6] = "vehicle.sports",
		[7] = "vehicle.super",
		[8] = "vehicle.motorcycle",
		[9] = "vehicle.offroad",
		[10] = "vehicle.large",
		[11] = "vehicle.large",
		[12] = "vehicle.van",
		[13] = "vehicle.bicycle",
		[14] = "vehicle.boat",
		[15] = "vehicle.aircraft",
		[16] = "vehicle.aircraft",
		[17] = "vehicle.large",
		[18] = "vehicle.sedan",
		[19] = "vehicle.large",
		[20] = "vehicle.large",
		[21] = "vehicle.large",
		[22] = "vehicle.buggy",
		[23] = "vehicle.cart",
		[29] = "vehicle.pickup",
	}
	for class_id = 0, 29 do
		world.vclass = class_id
		world.vtype = if class_id == 8 then "bike" elseif class_id == 13 then "bicycle" elseif class_id == 14 then "boat" elseif class_id == 15 then "heli" elseif class_id == 16 then "plane" else "car"
		world.boat = class_id == 14
		world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
		world.veh_handle = string.format("CLASSHANDLE_%04d", class_id)
		tick(3)
		local want = class_expect[class_id] or "vehicle.sedan"
		check(Scenarios_.current() == want, string.format("class %d falls back to %s (%s)", class_id, want, Scenarios_.current()))
	end

	local hold_presets = { "b:cinematic", "b:street_chase", "b:low_tight" }
	local hold_rides = {
		{ model = "stanier", body = "sedan", box = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 } },
		{ model = "baller2", body = "suv", box = { -1.15, -2.7, -0.55, 1.15, 2.6, 1.95 } },
		{ model = "bison", body = "pickup", box = { -1.15, -2.9, -0.55, 1.15, 2.8, 1.9 } },
		{ model = "carbonrs", body = "motorcycle", box = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 } },
		{ model = "eboost", body = "scooter", box = { -0.30, -0.85, -0.25, 0.30, 0.80, 1.55 } },
		{ model = "dinghy", body = "boat", box = { -1.2, -3.4, -0.4, 1.2, 3.2, 1.6 } },
		{ model = "mule", body = "large", box = { -1.3, -4.2, -0.6, 1.3, 3.8, 3.2 } },
	}
	for _, key in hold_presets do
		Presets.apply(key)
		local dist, height, pitch, fov = Config.get("cam_distance"), Config.get("cam_height"), Config.get("cam_pitch"), Config.get("cam_fov")
		for i, ride in hold_rides do
			world.vmodel = ride.model
			world.vtype = type_for(ride.body)
			world.vclass = 1
			world.boat = ride.body == "boat"
			world.bbox = ride.box
			world.veh_handle = string.format("HOLDHNDL%08d", i + string.byte(key, 3) * 10)
			tick(8)
			if ride.model == "dinghy" then
				check(Presets.active_key() == "b:rider_close", string.format("a dinghy comes up on Rider close from %s", key))
				Presets.apply(key)
				tick(8)
			end
			if ride.model == "carbonrs" then
				check(Presets.active_key() == "b:rider_far", string.format("a motorcycle comes up on Rider far from %s", key))
				Presets.apply(key)
				tick(8)
			end
			if ride.model == "eboost" then
				check(Presets.active_key() == "b:scooter", string.format("an electric scooter comes up on Scooter from %s", key))
				Presets.apply(key)
				tick(8)
			end
			check(
				math.abs(Config.get("cam_distance") - dist) < 0.01
					and math.abs(Config.get("cam_height") - height) < 0.01
					and math.abs(Config.get("cam_pitch") - pitch) < 0.01
					and math.abs(Config.get("cam_fov") - fov) < 0.01
					and Presets.active_key() == key,
				string.format("%s stays put on a %s", Presets.label(), ride.body)
			)
		end
	end

	local bodies = {
		{ name = "compact", model = "aphid", box = { -0.9, -2.0, -0.45, 0.9, 1.9, 1.35 } },
		{ name = "sedan", model = "stanier", box = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 } },
		{ name = "suv", model = "baller2", box = { -1.15, -2.7, -0.55, 1.15, 2.6, 1.95 } },
		{ name = "pickup", model = "bison", box = { -1.15, -2.9, -0.55, 1.15, 2.8, 1.9 } },
		{ name = "van", model = "speedo", box = { -1.15, -2.8, -0.55, 1.15, 2.7, 2.25 } },
		{ name = "motorcycle", model = "carbonrs", box = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 } },
		{ name = "scooter", model = "eboost", box = { -0.30, -0.85, -0.25, 0.30, 0.80, 1.55 } },
		{ name = "quad", model = "blazer4", box = { -0.6, -1.3, -0.35, 0.6, 1.2, 1.15 } },
		{ name = "boat", model = "dinghy", box = { -1.2, -3.4, -0.4, 1.2, 3.2, 1.6 } },
		{ name = "large", model = "mule", box = { -1.3, -4.2, -0.6, 1.3, 3.8, 3.2 } },
		{ name = "aircraft", model = "maverick", box = { -2.0, -4.0, -0.6, 2.0, 4.0, 2.4 } },
	}
	Presets.apply("b:cinematic")
	world.speed = 0
	tick(40)
	local TRAFFIC = "TRAFFIC_BODY_001"
	world.entity_types[TRAFFIC] = 2
	world.ent_bbox[TRAFFIC] = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	for i, body in bodies do
		world.vmodel = body.model
		world.vtype = type_for(body.name)
		world.boat = body.name == "boat"
		world.bbox = body.box
		world.veh_handle = string.format("BODYHANDLE_%05d", i)
		world.boxes = {}
		tick(50)
		local settled = math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
		local preset = Presets.active_key()
		local dist = Config.get("cam_distance")
		local c = world.car
		world.boxes = { { c.x - 30, c.y - 6.2, c.z - 5, c.x + 30, c.y - 6.0, c.z + 120 } }
		tick(40)
		check(car_in_frame() and cam_clear(), string.format("%s: wall behind keeps the car in shot (%s)", body.name, cam_report()))
		world.boxes = { { c.x - 30, c.y - 2.8, c.z - 5, c.x + 30, c.y - 2.6, c.z + 120 } }
		tick(40)
		check(cam_clear() and car_in_frame(), string.format("%s: wall at the bumper stays out of the mesh (%s)", body.name, cam_report()))
		local ceil_z = c.z + math.max(2.3, body.box[6] + 0.45)
		world.boxes = { { c.x - 30, c.y - 30, ceil_z, c.x + 30, c.y + 30, ceil_z + 0.3 } }
		tick(80)
		check(world.cam.z < ceil_z and car_in_frame(), string.format("%s: a ceiling keeps the camera under it (%s)", body.name, cam_report()))
		world.boxes = { { c.x - 30, c.y - 4.2, c.z - 5, c.x + 30, c.y - 4.0, c.z + 0.9 } }
		tick(40)
		check(car_visible() and cam_clear(), string.format("%s: a low barrier does not hide the car (%s)", body.name, cam_report()))
		world.boxes = { { c.x - 1.1, c.y - 5.4, c.z - 0.5, c.x + 1.1, c.y - 3.2, c.z + 1.6, TRAFFIC } }
		tick(90)
		local after_pass = math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
		check(after_pass > settled - 0.8, string.format("%s: a passing car does not collapse the boom (%.1f m, settled %.1f m)", body.name, after_pass, settled))
		world.type_fail = true
		tick(20)
		local after_fail = math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
		check(after_fail > settled - 0.8, string.format("%s: a failed entity-type read still passes traffic (%.1f m)", body.name, after_fail))
		world.type_fail = false
		world.boxes = { { c.x - 1.05, c.y - 2.5, c.z - 0.5, c.x + 1.05, c.y - 0.4, c.z + 1.5, TRAFFIC } }
		tick(20)
		-- Traffic passes through the boom. A lens set below the car's own roof can sit inside
		-- a car that has crashed into the tail, so only the framing is checked there.
		local low_shot = world.cam.z - c.z < body.box[6]
		check((low_shot or cam_clear()) and car_in_frame(), string.format("%s: overlapping traffic does not shove the lens into the mesh (%s)", body.name, cam_report()))
		world.boxes = { { c.x + 0.9, c.y - 2.4, c.z - 0.5, c.x + 2.2, c.y + 2.2, c.z + 1.5, TRAFFIC } }
		tick(20)
		check(cam_clear() and car_in_frame(), string.format("%s: a flank scrape keeps the car in frame (%s)", body.name, cam_report()))
		world.fwd.z = 0.18
		world.boxes = { { c.x - 1.1, c.y + 2.0, c.z - 0.4, c.x + 1.1, c.y + 3.6, c.z + 1.5, TRAFFIC } }
		tick(20)
		check(cam_clear() and car_in_frame(), string.format("%s: a rear-end bump keeps the lens outside the body (%s)", body.name, cam_report()))
		world.fwd.z = 0
		world.boxes = {}
		tick(80)
		local recovered = math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
		check(math.abs(recovered - settled) < 1.2, string.format("%s: the camera eases back without a snap (%.1f m, settled %.1f m)", body.name, recovered, settled))
		check(world.lod[world.veh_handle] == nil or world.lod[world.veh_handle] == world.lod_default, string.format("%s: LOD stays with the game after the hits (%s)", body.name, tostring(world.lod[world.veh_handle])))
		check(Presets.active_key() == preset and math.abs(Config.get("cam_distance") - dist) < 0.01, body.name .. ": the chosen preset is unchanged after collision")
	end

	local BAD = "BADHANDLE_000001"
	world.invalid_handles[BAD] = true
	world.ent_bbox[BAD] = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.vmodel = "stanier"
	world.vtype = "car"
	world.boat = false
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "VEH_HANDLE_00001"
	tick(40)
	local clear_back = world.car.y - world.cam.y
	world.boxes = { { world.car.x - 1.1, world.car.y - 5.2, world.car.z - 0.5, world.car.x + 1.1, world.car.y - 3.0, world.car.z + 1.6, BAD } }
	tick(30)
	check(world.car.y - world.cam.y > clear_back - 0.8, string.format("an invalid hit handle next to the car is not treated as a wall (%.1f m)", world.car.y - world.cam.y))
	world.boxes = {}
	world.invalid_handles[BAD] = nil

	print("-- body framing for every preset")
	local Presets_ = require("cinecam_presets")
	local Config_ = require("cinecam_config")
	world.in_vehicle = true
	if not world.cam.rendering then
		press(0x72)
	end
	tick(30)
	check(world.cam.rendering, "CineCam is rendering for body framing: " .. require("cinecam_camera").status())
	local function chase_back(): number
		return math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
	end
	local function chase_up(): number
		return world.cam.z - world.car.z
	end
	local frame_bodies = {
		{ name = "super", model = "ragno", vtype = "car", box = { -1.0, -2.35, -0.45, 1.0, 2.3, 1.25 } },
		{ name = "sports", model = "akane", vtype = "car", box = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.35 } },
		{ name = "sports_classic", model = "infernus2", vtype = "car", box = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 } },
		{ name = "muscle", model = "buffalo", vtype = "car", box = { -1.05, -2.4, -0.5, 1.05, 2.35, 1.4 } },
		{ name = "coupe", model = "zion2", vtype = "car", box = { -0.95, -2.25, -0.45, 0.95, 2.2, 1.35 } },
		{ name = "compact", model = "aphid", vtype = "car", box = { -0.9, -2.0, -0.45, 0.9, 1.9, 1.35 } },
		{ name = "sedan", model = "stanier", vtype = "car", box = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 } },
		{ name = "suv", model = "baller2", vtype = "car", box = { -1.15, -2.7, -0.55, 1.15, 2.6, 1.95 } },
		{ name = "pickup", model = "bison", vtype = "car", box = { -1.15, -2.9, -0.55, 1.15, 2.8, 1.9 } },
		{ name = "van", model = "speedo", vtype = "car", box = { -1.15, -2.8, -0.55, 1.15, 2.7, 2.25 } },
		{ name = "offroad", model = "kamacho", vtype = "car", box = { -1.15, -2.7, -0.55, 1.15, 2.6, 1.95 } },
		{ name = "buggy", model = "bandito", vtype = "car", box = { -0.9, -1.8, -0.4, 0.9, 1.7, 1.25 } },
		{ name = "cart", model = "caddy", vtype = "car", box = { -0.7, -1.5, -0.35, 0.7, 1.4, 1.35 } },
		{ name = "quad", model = "blazer4", vtype = "quad", box = { -0.6, -1.3, -0.35, 0.6, 1.2, 1.15 } },
		{ name = "motorcycle", model = "carbonrs", vtype = "bike", box = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 } },
		{ name = "offroad_motorcycle", model = "sanchez", vtype = "bike", box = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 } },
		{ name = "scooter", model = "eboost", vtype = "bike", box = { -0.30, -0.85, -0.25, 0.30, 0.80, 1.55 } },
		{ name = "bicycle", model = "bmx", vtype = "bicycle", box = { -0.35, -1.1, -0.3, 0.35, 1.0, 1.3 } },
		{ name = "large", model = "mule", vtype = "car", box = { -1.3, -4.2, -0.6, 1.3, 3.8, 3.2 } },
		{ name = "boat", model = "dinghy", vtype = "boat", box = { -1.2, -3.4, -0.4, 1.2, 3.2, 1.6 } },
		{ name = "aircraft", model = "maverick", vtype = "heli", box = { -2.0, -4.0, -0.6, 2.0, 4.0, 2.4 } },
	}
	local builtin_keys = {
		"b:coil_v15",
		"b:street_chase",
		"b:rider_close",
		"b:rider_far",
		"b:scooter",
		"b:cinematic",
		"b:fly_drone",
		"b:fly_drone_dyn",
		"b:chopper_chase",
		"b:low_tight",
	}
	Config_.set("drunk_enabled", false)
	Scenarios_.clear_pin()
	world.boxes = {}
	world.rider = false
	local frame_fail = 0
	for pi, key in builtin_keys do
		Presets_.apply(key)
		local dist, height, pitch, fov = Config_.get("cam_distance"), Config_.get("cam_height"), Config_.get("cam_pitch"), Config_.get("cam_fov")
		for i, body in frame_bodies do
			world.vmodel = body.model
			world.vtype = body.vtype
			world.vclass = 1
			world.boat = body.vtype == "boat"
			world.bbox = body.box
			world.veh_handle = string.format("FB%02d%02d%010d", pi, i, 0)
			tick(50)
			if Presets_.active_key() ~= key then
				-- The ride borrowed its own look first. Give the glide back time to land.
				Presets_.apply(key)
				tick(90)
			end
			local outside = cam_clear()
			local framed = car_in_frame(0.02)
			local held = Presets_.active_key() == key
				and math.abs(Config_.get("cam_distance") - dist) < 0.01
				and math.abs(Config_.get("cam_height") - height) < 0.01
				and math.abs(Config_.get("cam_pitch") - pitch) < 0.01
				and math.abs(Config_.get("cam_fov") - fov) < 0.01
			if not (outside and framed and held) then
				frame_fail += 1
				check(false, string.format("%s on %s stays framed (%s, in frame %s, preset held %s)", Presets_.label(), body.name, cam_report(), tostring(framed), tostring(held)))
			end
		end
	end
	check(frame_fail == 0, string.format("every built-in preset frames all 21 bodies (%d misses)", frame_fail))

	world.vmodel, world.vtype, world.boat = "stanier", "car", false
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "FRAMESEDAN_00001"
	Presets_.apply("b:cinematic")
	tick(50)
	local sedan_back, sedan_up = chase_back(), chase_up()
	world.vmodel, world.vtype = "carbonrs", "bike"
	world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
	world.veh_handle = "FRAMEBIKE_000001"
	tick(50)
	check(Presets_.active_key() == "b:rider_far", "a motorcycle comes up on Rider far from Cinematic chase")
	Presets_.apply("b:cinematic")
	tick(50)
	check(chase_back() < sedan_back - 1.0, string.format("Cinematic chase sits closer on a motorcycle (%.1f m vs sedan %.1f m)", chase_back(), sedan_back))
	check(car_in_frame(0.02), string.format("and the motorcycle stays in the shot (%s)", cam_report()))
	check(math.abs(Config_.get("cam_distance") - 7.5) < 0.01 and Presets_.active_key() == "b:cinematic", "the motorcycle shot keeps the Cinematic chase preset values")

	Presets_.apply("b:rider_close")
	tick(50)
	local rider_back = chase_back()
	check(math.abs(rider_back - 9 / 3.28084) < 0.7, string.format("Rider close stays at the Rider framing on a motorcycle (%.2f m)", rider_back))
	check(rider_back > (9 / 3.28084) * 0.70, string.format("Rider close is not pulled in again by the motorcycle profile (%.2f m)", rider_back))
	check(math.abs((world.cam.z - world.car.z) - 4 / 3.28084) < 0.25, string.format("Rider close keeps its low motorcycle height (%.2f m)", world.cam.z - world.car.z))
	check(math.abs(world.cam.fov - 45) < 1.5, string.format("Rider close keeps its motorcycle lens (%.1f deg)", world.cam.fov))
	Presets_.apply("b:rider_far")
	tick(50)
	check(math.abs(world.cam.fov - 55) < 1.5, string.format("Rider far keeps its motorcycle lens (%.1f deg)", world.cam.fov))
	check(math.abs(world.cam.pitch) < 1.5, string.format("Rider far keeps its level motorcycle pitch (%.1f deg)", world.cam.pitch))
	check(math.abs((world.cam.z - world.car.z) - 4.5 / 3.28084) < 0.25, string.format("Rider far keeps its low motorcycle height (%.2f m)", world.cam.z - world.car.z))
	Presets_.apply("b:street_chase")
	tick(50)
	local street_back = chase_back()
	check(math.abs(street_back - 4.0) < 0.35, string.format("Street chase keeps its span on a motorcycle (%.2f m)", street_back))
	check(math.abs(world.cam.pitch - (-13)) < 1.5, string.format("Street chase keeps its motorcycle pitch (%.1f deg)", world.cam.pitch))
	check(math.abs(world.cam.fov - 80) < 1.5, string.format("Street chase keeps its motorcycle lens (%.1f deg)", world.cam.fov))

	world.vmodel, world.vtype = "aphid", "car"
	world.bbox = { -0.9, -2.0, -0.45, 0.9, 1.9, 1.35 }
	world.veh_handle = "FRAMECOMP_000001"
	Presets_.apply("b:cinematic")
	tick(50)
	check(chase_back() < sedan_back - 0.4, string.format("a compact sits closer than a sedan on Cinematic chase (%.1f m vs %.1f m)", chase_back(), sedan_back))

	world.vmodel, world.vtype, world.boat = "stanier", "car", false
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "FRAMESEDAN_00002"
	world.storage["camera_presets"] = {}
	Presets_.load()
	Presets_.apply("b:cinematic")
	tick(40)
	local saved_ok = Presets_.save_new("Body fit")
	world.vmodel, world.vtype = "carbonrs", "bike"
	world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
	world.veh_handle = "FRAMEBIKE_000002"
	tick(50)
	check(Presets_.active_key() == "b:rider_far", "a custom look still comes up on Rider far on a motorcycle")
	Presets_.apply("u:1")
	tick(50)
	check(saved_ok and chase_back() < 6.2 and math.abs(Config_.get("cam_distance") - 7.5) < 0.01, string.format("a custom preset adapts on a motorcycle without rewriting the saved distance (%.1f m)", chase_back()))
	Presets_.delete_active()

	world.vmodel, world.vtype = "stanier", "car"
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "FRAMESEDAN_00003"
	Presets_.apply("b:cinematic")
	tick(50)
	local before_pin = chase_back()
	world.vmodel, world.vtype = "carbonrs", "bike"
	world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
	world.veh_handle = "FRAMEPINBK_00001"
	Scenarios_.pin_current("vehicle.motorcycle")
	tick(50)
	check(Presets_.active_key() == "b:rider_far", "pinning a motorcycle comes up on Rider far")
	Presets_.apply("b:cinematic")
	tick(40)
	check(chase_back() < before_pin - 1.0 and Presets_.active_key() == "b:cinematic" and math.abs(Config_.get("cam_distance") - 7.5) < 0.01, string.format("Pin this vehicle reframes as a motorcycle and keeps Cinematic chase (%.1f m)", chase_back()))
	Scenarios_.clear_pin()
	tick(40)

	Presets_.apply("b:cinematic")
	tick(30)
	check(string.find(require("cinecam_camera").status(), "m back", 1, true) ~= nil, "Debug camera status reports the adapted chase distance: " .. require("cinecam_camera").status())

	local catalog_pose_miss = 0
	for i, name in Vehicles_.names() do
		local body = Vehicles_.body_for_name(name)
		world.vmodel = name
		world.vtype = type_for(body or "sedan")
		world.vclass = 1
		world.boat = body == "boat"
		local box = if body == "boat" then { -1.2, -3.4, -0.4, 1.2, 3.2, 1.6 }
			elseif body == "aircraft" then { -2.0, -4.0, -0.6, 2.0, 4.0, 2.4 }
			elseif body == "large" then { -1.3, -4.2, -0.6, 1.3, 3.8, 3.2 }
			elseif body == "suv" or body == "pickup" or body == "van" or body == "offroad" then { -1.15, -2.7, -0.55, 1.15, 2.6, 1.95 }
			elseif body == "scooter" then { -0.30, -0.85, -0.25, 0.30, 0.80, 1.55 }
			elseif body == "motorcycle" or body == "offroad_motorcycle" or body == "bicycle" or body == "quad" then { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
			else { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
		-- Same class, different hulls: some models sit taller or longer than the class default.
		if i % 3 == 0 then
			box[6] += 0.45
		elseif i % 3 == 1 then
			box[2] -= 0.35
			box[5] += 0.25
		end
		world.bbox = box
		world.veh_handle = string.format("POSEHNDL%08d", i)
		tick(50)
		if Presets_.active_key() ~= "b:cinematic" then
			Presets_.apply("b:cinematic")
			tick(40)
		end
		if not cam_clear() or not car_in_frame(0.02) or not body_in_frame(0.04) or Presets_.active_key() ~= "b:cinematic" then
			catalog_pose_miss += 1
			check(false, string.format("%s Cinematic chase stays outside the body (clear %s, body %s, %s)", name, tostring(cam_clear()), tostring(body_in_frame(0.04)), cam_report()))
		end
	end
	check(catalog_pose_miss == 0, string.format("every VISE model stays framed on Cinematic chase (%d misses)", catalog_pose_miss))

	print("-- screen ratio across catalog sizes")
	world.vmodel, world.vtype, world.boat = "stanier", "car", false
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "RATIOSEDAN_00001"
	Presets_.apply("b:cinematic")
	tick(50)
	local _, _, sedan_ratio = car_in_frame()
	local ratio_miss = 0
	local ratio_rides = {
		{ name = "tall sedan", model = "stanier", body = "sedan", vtype = "car", box = { -1.0, -2.4, -0.5, 1.0, 2.4, 2.15 } },
		{ name = "long sports", model = "akane", body = "sports", vtype = "car", box = { -1.05, -2.9, -0.45, 1.05, 2.8, 1.25 } },
		{ name = "lifted pickup", model = "bison", body = "pickup", vtype = "car", box = { -1.2, -3.1, -0.7, 1.2, 3.0, 2.45 } },
		{ name = "high van", model = "speedo", body = "van", vtype = "car", box = { -1.2, -3.0, -0.55, 1.2, 2.9, 2.55 } },
		{ name = "low bike", model = "carbonrs", body = "motorcycle", vtype = "bike", box = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 } },
		{ name = "bus", model = "mule", body = "large", vtype = "car", box = { -1.35, -4.6, -0.6, 1.35, 4.2, 3.4 } },
	}
	for i, ride in ratio_rides do
		world.vmodel = ride.model
		world.vtype = ride.vtype
		world.bbox = ride.box
		world.veh_handle = string.format("RATIOHND%08d", i)
		tick(50)
		if Presets_.active_key() ~= "b:cinematic" then
			Presets_.apply("b:cinematic")
			tick(40)
		end
		local _, _, sy = car_in_frame()
		local held = Presets_.active_key() == "b:cinematic" and math.abs(Config_.get("cam_distance") - 7.5) < 0.01
		if not (cam_clear() and body_in_frame(0.03) and held and math.abs(sy - sedan_ratio) < 0.08) then
			ratio_miss += 1
			check(false, string.format("%s keeps the sedan screen ratio (sy %.3f vs %.3f, %s)", ride.name, sy, sedan_ratio, cam_report()))
		end
	end
	check(ratio_miss == 0, string.format("taller and longer hulls keep the sedan screen ratio (%d misses)", ratio_miss))

	print("-- look elevation stays framed")
	local look_presets = { "b:street_chase", "b:low_tight", "b:cinematic" }
	local look_rides = {
		{ name = "sedan", model = "stanier", vtype = "car", box = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 } },
		{ name = "van", model = "speedo", vtype = "car", box = { -1.15, -2.8, -0.55, 1.15, 2.7, 2.25 } },
		{ name = "truck", model = "mule", vtype = "car", box = { -1.3, -4.2, -0.6, 1.3, 3.8, 3.2 } },
	}
	world.pop_oracle = true
	local look_miss = 0
	for _, key in look_presets do
		Presets_.apply(key)
		tick(40)
		for i, ride in look_rides do
			world.vmodel = ride.model
			world.vtype = ride.vtype
			world.bbox = ride.box
			world.veh_handle = string.format("LOOK%04d%08d", string.byte(key, 3), i)
			tick(40)
			for _, step in { 1.0, -1.0 } do
				reset_pop()
				for _ = 1, 16 do
					world.gp_pitch += step
					tick()
				end
				if not (cam_clear() and body_in_frame(0.03) and world.pop_count == 0) then
					look_miss += 1
					check(false, string.format("%s look on %s stays framed (%s, pop %d)", Presets_.label(), ride.name, cam_report(), world.pop_count))
				end
				world.gp_pitch = Config_.get("cam_pitch")
				tick(80)
			end
		end
	end
	world.pop_oracle = false
	check(look_miss == 0, string.format("look up and down keep the body framed (%d misses)", look_miss))

	world.vmodel = nil
	world.vclass, world.vtype, world.vlabel = 1, "car", "PREMIER"
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "VEH_HANDLE_00001"
	world.boat = false
	Presets_.reset_to_default()
	tick(40)

	-- The game owns the car LOD. CineCam never writes it back.
	world.lod[world.veh_handle] = world.lod_default
	world.lod_mesh[world.veh_handle] = world.lod_default
	local lod_sets_before = world.lod_sets
	tick(2)
	check(world.lod_mesh[world.veh_handle] == world.lod_default, "a game LOD reset stays with the game")
	check(world.lod_sets == lod_sets_before, "and CineCam does not write the car LOD")

	world.vmodel = nil
	world.vclass, world.vtype, world.vlabel = 1, "car", "PREMIER"
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "VEH_HANDLE_00001"
	world.boat = false
	world.type_fail = false
	Presets.reset_to_default()
	tick(40)

	print("-- model pop oracle")
	local function pop_scene(label: string, ticks: number, extra: (() -> ())?)
		reset_pop()
		if extra ~= nil then
			extra()
		end
		tick(ticks)
		check(world.pop_count == 0, string.format("%s: no model pop (%s)", label, pop_report()))
	end

	world.pop_oracle = true
	world.lod_lag = 2
	world.lod_reset_every = 45
	world.mesh_margin = 0.12

	-- Vanilla baseline: CineCam off, same drive, oracle stays quiet.
	press(0x72)
	tick(20)
	check(not world.cam.rendering, "F3 turns CineCam off for the vanilla baseline")
	reset_pop()
	for _ = 1, 90 do
		world.car.y += 12 / 60
		tick()
	end
	check(world.pop_count == 0, "vanilla view never pops with CineCam off")
	press(0x72)
	tick(40)
	check(world.cam.rendering, "CineCam is back on for the pop scenes")

	world.speed = 42
	reset_pop()
	for _ = 1, 120 do
		world.car.y += 42 / 60
		tick()
	end
	check(world.pop_count == 0, string.format("high speed drive: no model pop (%s)", pop_report()))
	check(world.hd == nil and world.stream_focus == nil, "a high speed close shot still leaves streaming to the game")
	check(world.lod_mesh[world.veh_handle] == nil or world.lod_mesh[world.veh_handle] == world.lod_default, "and the car LOD stays with the game at speed")
	world.speed = 0

	-- GET never confirms: keep-alive or retry writes would rebuild the HD mesh and pop.
	world.lod_get_stuck = true
	world.lod_reset_every = 0
	tick(20)
	local stuck_sets = world.lod_sets
	pop_scene("GET never confirms ordinary drive", 90)
	check(world.lod_sets == stuck_sets, string.format("a stuck GET does not rewrite LOD (%d)", world.lod_sets - stuck_sets))
	world.lod_get_stuck = false
	world.lod_reset_every = 45
	tick(20)

	local pop_presets = { "b:coil_v15", "b:street_chase", "b:rider_close", "b:rider_far", "b:scooter", "b:cinematic", "b:fly_drone", "b:fly_drone_dyn", "b:chopper_chase", "b:low_tight" }
	local pop_bodies = {
		{ name = "compact", model = "aphid", vtype = "car", box = { -0.9, -2.0, -0.45, 0.9, 1.9, 1.35 } },
		{ name = "sedan", model = "stanier", vtype = "car", box = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 } },
		{ name = "suv", model = "baller2", vtype = "car", box = { -1.15, -2.7, -0.55, 1.15, 2.6, 1.95 } },
		{ name = "pickup", model = "bison", vtype = "car", box = { -1.15, -2.9, -0.55, 1.15, 2.8, 1.9 } },
		{ name = "van", model = "speedo", vtype = "car", box = { -1.15, -2.8, -0.55, 1.15, 2.7, 2.25 } },
		{ name = "bike", model = "carbonrs", vtype = "bike", box = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 } },
		{ name = "scooter", model = "eboost", vtype = "bike", box = { -0.30, -0.85, -0.25, 0.30, 0.80, 1.55 } },
		{ name = "boat", model = "dinghy", vtype = "boat", box = { -1.2, -3.4, -0.4, 1.2, 3.2, 1.6 } },
		{ name = "truck", model = "mule", vtype = "car", box = { -1.3, -4.2, -0.6, 1.3, 3.8, 3.2 } },
		{ name = "bicycle", model = "bmx", vtype = "bicycle", box = { -0.35, -1.1, -0.3, 0.35, 1.0, 1.3 } },
		{ name = "aircraft", model = "maverick", vtype = "heli", box = { -2.0, -4.0, -0.6, 2.0, 4.0, 2.4 } },
		{ name = "quad", model = "blazer4", vtype = "quad", box = { -0.6, -1.3, -0.35, 0.6, 1.2, 1.15 } },
		{ name = "buggy", model = "bandito", vtype = "car", box = { -0.9, -1.8, -0.4, 0.9, 1.7, 1.25 } },
	}
	local POP_TRAFFIC = "POPTRAFFIC_00001"
	local POP_BAD = "POPBADHANDLE_001"
	world.entity_types[POP_TRAFFIC] = 2
	world.ent_bbox[POP_TRAFFIC] = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.invalid_handles[POP_BAD] = true
	world.ent_bbox[POP_BAD] = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }

	for pi, preset in pop_presets do
		Presets.apply(preset)
		tick(50)
		for i, body in pop_bodies do
			world.vmodel = body.model
			world.vtype = body.vtype
			world.boat = body.vtype == "boat"
			world.bbox = body.box
			world.veh_handle = string.format("POPCAR%02d%02d%06d", pi, i, 0)
			world.boxes = {}
			tick(40)
			if Presets.active_key() ~= preset then
				Presets.apply(preset)
				tick(20)
			end
			local tag = Presets.label() .. ", " .. body.name
			world.pop_preset = Presets.label()
			world.pop_body = body.name
			local sets_before = world.veh_lod_sets
			pop_scene(tag .. " ordinary drive", 80, function()
				world.car.y += 0
			end)
			check(world.veh_lod_sets == sets_before, string.format("%s: ordinary drive does not write the car LOD (%d)", tag, world.veh_lod_sets - sets_before))

			if body.vtype ~= "boat" then
				pop_scene(tag .. " burnout", 90, function()
					world.gas, world.brake = true, true
				end)
				world.gas, world.brake = false, false
				tick(40)
				pop_scene(tag .. " 360", 80, function()
					world.gas, world.brake = true, true
					world.axes.RX = 1
				end)
				world.gas, world.brake = false, false
				world.axes.RX = nil
				tick(40)
				pop_scene(tag .. " reverse", 70, function()
					world.car.y -= 0
				end)
				world.gas = true
				for _ = 1, 50 do
					back_up(3)
					tick()
				end
				world.gas = false
				tick(30)
			end
			pop_scene(tag .. " look behind", 40, function()
				world.pads.RS = true
			end)
			world.pads.RS = nil
			tick(20)

			Config.reset("drunk_enabled")
			pop_scene(tag .. " drunk sway", 90)
			Config.set("drunk_enabled", false)

			local c = world.car
			pop_scene(tag .. " traffic pass", 40, function()
				world.boxes = { { c.x - 1.1, c.y - 5.4, c.z - 0.5, c.x + 1.1, c.y - 3.2, c.z + 1.6, POP_TRAFFIC } }
			end)
			world.type_fail = true
			pop_scene(tag .. " failed entity type", 30)
			world.type_fail = false
			pop_scene(tag .. " invalid hit handle", 30, function()
				world.boxes = { { c.x - 1.1, c.y - 5.2, c.z - 0.5, c.x + 1.1, c.y - 3.0, c.z + 1.6, POP_BAD } }
			end)
			pop_scene(tag .. " flank scrape", 30, function()
				world.boxes = { { c.x + 0.9, c.y - 2.4, c.z - 0.5, c.x + 2.2, c.y + 2.2, c.z + 1.5, POP_TRAFFIC } }
			end)
			pop_scene(tag .. " rear bump", 30, function()
				world.fwd.z = 0.18
				world.boxes = { { c.x - 1.1, c.y + 2.0, c.z - 0.4, c.x + 1.1, c.y + 3.6, c.z + 1.5, POP_TRAFFIC } }
			end)
			world.fwd.z = 0
			world.boxes = {}
			tick(30)

			pop_scene(tag .. " wall behind", 40, function()
				world.boxes = { { c.x - 30, c.y - 6.2, c.z - 5, c.x + 30, c.y - 6.0, c.z + 120 } }
			end)
			pop_scene(tag .. " wall at bumper", 40, function()
				world.boxes = { { c.x - 30, c.y - 2.8, c.z - 5, c.x + 30, c.y - 2.6, c.z + 120 } }
			end)
			local ceil_z = c.z + math.max(2.3, body.box[6] + 0.45)
			pop_scene(tag .. " ceiling", 40, function()
				world.boxes = { { c.x - 30, c.y - 30, ceil_z, c.x + 30, c.y + 30, ceil_z + 0.3 } }
			end)
			pop_scene(tag .. " low barrier", 40, function()
				world.boxes = { { c.x - 30, c.y - 4.2, c.z - 5, c.x + 30, c.y - 4.0, c.z + 0.9 } }
			end)
			world.boxes = {}
			tick(40)
			local rs_wall = body.box[2] - 1.0
			pop_scene(tag .. " look behind with a wall behind", 40, function()
				world.boxes = { { c.x - 30, c.y + rs_wall - 0.2, c.z - 5, c.x + 30, c.y + rs_wall, c.z + 120 } }
				world.pads.RS = true
			end)
			world.pads.RS = nil
			pop_scene(tag .. " look behind released at the wall", 20)
			world.boxes = {}
			tick(30)
			reset_pop()
			local rs_from = world.car.y
			world.pads.RS = true
			for _ = 1, 40 do
				world.car.y += 14 / 60
				tick()
			end
			world.pads.RS = nil
			check(world.pop_count == 0, string.format("%s look behind at speed: no model pop (%s)", tag, pop_report()))
			tick(10)
			world.car.y = rs_from
			tick(30)
			tick(6)

			pop_scene(tag .. " LOD reset", 20, function()
				world.lod[world.veh_handle] = world.lod_default
				world.lod_mesh[world.veh_handle] = world.lod_default
			end)
			pop_scene(tag .. " focus drop", 16, function()
				world.stream_focus = nil
			end)
			pop_scene(tag .. " HD area drop", 16, function()
				world.hd = nil
			end)
		end
	end

	world.invalid_handles[POP_BAD] = nil
	world.pop_oracle = false
	world.lod_lag = 0
	world.lod_reset_every = 0
	world.vmodel = nil
	world.vclass, world.vtype, world.vlabel = 1, "car", "PREMIER"
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "VEH_HANDLE_00001"
	world.boat = false
	world.boxes = {}
	Presets.reset_to_default()
	Config.set("drunk_enabled", false)
	tick(40)

	print("-- flying drone and chopper chase")
	world.vmodel, world.vtype, world.boat = "stanier", "car", false
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "FLIGHTSEDAN_0001"
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	world.car.x, world.car.y, world.car.z = 0, 0, 30
	world.boxes = {}
	Config.set("drunk_enabled", false)
	world.lod_scale, world.veh_lod_mul = nil, nil
	Presets.apply("b:fly_drone")
	tick(90)
	check(Presets.active_key() == "b:fly_drone" and math.abs(Config.get("cam_distance") - 6.5) < 0.01, "Flying drone keeps its preset values")
	check(world.cam.y < world.car.y - 4.0, string.format("Flying drone starts behind the car (%.1f m)", world.car.y - world.cam.y))
	check(car_in_frame(0.04) and cam_clear(), string.format("Flying drone keeps the parked car in frame (%s)", cam_report()))
	check(world.cam.pitch > -22 and world.cam.pitch < -6, string.format("Flying drone looks down the road, not at the roof (%.1f deg)", world.cam.pitch))
	check(world.hd == nil and world.stream_focus == nil, "Flying drone leaves streaming to the game")
	check(world.stream_frustum == nil or world.stream_frustum[1] == false, "Flying drone leaves the streaming view to the game")
	check(world.far_draw == false, "Flying drone does not force far vehicles (frame cost)")
	check(string.find(require("cinecam_camera").status(), "stream game", 1, true) ~= nil, "Debug reports the game streams Flying drone: " .. require("cinecam_camera").status())
	local drone_up0 = world.cam.z - world.car.z
	check(drone_up0 > 1.9 and drone_up0 < 3.0, string.format("Flying drone rests just over the roof, under signs and decks (%.2f m)", drone_up0))
	local road_ok = truth_project(world.car.x, world.car.y + 16, world.car.z + 0.4)
	check(road_ok, "Flying drone keeps the road ahead in the parked shot")
	local drone_rest = world.cam.z - world.car.z
	local drone_fov_rest = world.cam.fov
	local drone_fast = drone_rest
	for _ = 1, 220 do
		world.car.y += 36 / 60
		tick()
		drone_fast = math.max(drone_fast, world.cam.z - world.car.z)
	end
	check(drone_fast > drone_rest + 0.06, string.format("Flying drone climbs a little as speed rises (%.2f -> %.2f m)", drone_rest, drone_fast))
	local straight_ahead = -math.huge
	local lift_min, lift_max = math.huge, -math.huge
	local lift_step = 0.0
	local prev_up = world.cam.z - world.car.z
	for _ = 1, 280 do
		world.car.y += 38 / 60
		tick()
		straight_ahead = math.max(straight_ahead, world.cam.y - world.car.y)
		local up = world.cam.z - world.car.z
		lift_min = math.min(lift_min, up)
		lift_max = math.max(lift_max, up)
		lift_step = math.max(lift_step, math.abs(up - prev_up))
		prev_up = up
	end
	check(straight_ahead < -2.0, string.format("Flying drone stays behind on a fast straight (%.1f m along)", straight_ahead))
	check(lift_max - lift_min > 0.05, string.format("Flying drone keeps a smooth lift on flat asphalt (%.2f m)", lift_max - lift_min))
	check(lift_step < 0.18, string.format("and that lift never jumps (%.3f m)", lift_step))
	check(car_in_frame(0.05), string.format("and the car stays in the straight shot (%s)", cam_report()))
	check(world.cam.pitch > -22, string.format("Flying drone still looks down the road at speed (%.1f deg)", world.cam.pitch))
	check(world.cam.z - world.car.z < 9.0, string.format("Flying drone stays in a road shot, not overhead (%.1f m up)", world.cam.z - world.car.z))
	check(world.cam.z - world.car.z > 1.9, string.format("Flying drone stays off the road on a fast straight (%.1f m up)", world.cam.z - world.car.z))
	check(lift_max < 3.1, string.format("Flying drone never climbs into the sign band at speed (%.2f m up)", lift_max))
	check(world.lod_scale == nil, string.format("Flying drone leaves the LOD scale alone (%s)", tostring(world.lod_scale)))
	check(world.veh_lod_mul == nil, string.format("Flying drone leaves the vehicle LOD multiplier alone (%s)", tostring(world.veh_lod_mul)))
	check(truth_project(world.car.x + world.fwd.x * 18, world.car.y + world.fwd.y * 18, world.car.z + 0.4), "and the road ahead stays in the fast straight shot")
	check(math.abs(world.cam.fov - drone_fov_rest) > 0.4, string.format("Flying drone zooms as the shot changes (%.1f -> %.1f)", drone_fov_rest, world.cam.fov))
	check(Config.get("drone_autozoom") == true and Config.get("drone_fov_min") == 48 and Config.get("drone_fov_max") == 82, "drone zoom limits start at 48 and 82")
	Config.set("drone_fov_min", 60)
	Config.set("drone_fov_max", 64)
	tick(40)
	check(world.cam.fov >= 59.5 and world.cam.fov <= 64.5, string.format("Flying drone stays inside the zoom limits (%.1f deg)", world.cam.fov))
	Config.set("drone_autozoom", false)
	tick(50)
	local held_fov = world.cam.fov
	for _ = 1, 80 do
		world.car.y += 30 / 60
		tick()
	end
	check(math.abs(world.cam.fov - held_fov) < 1.2, string.format("drone auto-zoom off holds the lens (%.1f -> %.1f)", held_fov, world.cam.fov))
	Config.reset("drone_autozoom")
	Config.reset("drone_fov_min")
	Config.reset("drone_fov_max")
	world.fwd.x, world.fwd.y = 0, 1
	tick(40)
	local straight_fov = world.cam.fov
	for _ = 1, 90 do
		world.car.y += 34 / 60
		tick()
	end
	local fast_fov = world.cam.fov
	check(fast_fov > straight_fov + 0.3, string.format("a fast straight opens the drone lens (%.1f -> %.1f)", straight_fov, fast_fov))
	local turn_fov = fast_fov
	for i = 1, 70 do
		local a = math.rad(70) * i / 70
		world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
		world.car.x += world.fwd.x * 22 / 60
		world.car.y += world.fwd.y * 22 / 60
		tick()
		turn_fov = world.cam.fov
	end
	check(math.abs(turn_fov - fast_fov) > 0.4, string.format("a hard turn changes the drone zoom (%.1f -> %.1f)", fast_fov, turn_fov))
	check(turn_fov >= Config.get("drone_fov_min") - 0.2 and turn_fov <= Config.get("drone_fov_max") + 0.2, string.format("the turn zoom stays inside the limits (%.1f deg)", turn_fov))
	world.fwd.x, world.fwd.y = 0, 1
	tick(30)
	for _ = 1, 180 do
		world.car.y += 6 / 60
		tick()
	end
	check(world.cam.y < world.car.y, string.format("Flying drone eases back behind the car as it slows (%.1f m)", world.cam.y - world.car.y))
	check(car_in_frame(0.05), string.format("and the car stays in frame on the way home (%s)", cam_report()))

	-- Drift corners: nose left of travel, then nose right of travel. Stay behind and look ahead.
	world.fwd.x, world.fwd.y = 0, 1
	Presets.apply("b:fly_drone")
	tick(70)
	local left_along = -math.huge
	local left_a = math.rad(32)
	world.fwd.x, world.fwd.y = -math.sin(left_a), math.cos(left_a)
	for _ = 1, 160 do
		world.car.y += 26 / 60
		tick()
		left_along = math.max(left_along, (world.cam.x - world.car.x) * world.fwd.x + (world.cam.y - world.car.y) * world.fwd.y)
	end
	check(left_along < -2.0, string.format("Flying drone stays behind on a left drift corner (%.1f m along)", left_along))
	check(car_in_frame(0.06), string.format("and the car stays in the left drift shot (%s)", cam_report()))
	check(truth_project(world.car.x + world.fwd.x * 16, world.car.y + world.fwd.y * 16, world.car.z + 0.4), "and the road ahead stays in the left drift shot")
	world.fwd.x, world.fwd.y = 0, 1
	for _ = 1, 140 do
		world.car.y += 10 / 60
		tick()
	end
	local right_along = -math.huge
	local right_a = -math.rad(32)
	world.fwd.x, world.fwd.y = -math.sin(right_a), math.cos(right_a)
	for _ = 1, 160 do
		world.car.y += 26 / 60
		tick()
		right_along = math.max(right_along, (world.cam.x - world.car.x) * world.fwd.x + (world.cam.y - world.car.y) * world.fwd.y)
	end
	check(right_along < -2.0, string.format("Flying drone stays behind on a right drift corner (%.1f m along)", right_along))
	check(car_in_frame(0.06), string.format("and the car stays in the right drift shot (%s)", cam_report()))
	check(truth_project(world.car.x + world.fwd.x * 16, world.car.y + world.fwd.y * 16, world.car.z + 0.4), "and the road ahead stays in the right drift shot")
	world.fwd.x, world.fwd.y = 0, 1
	tick(50)

	world.fwd.x, world.fwd.y = 0, 1
	Presets.apply("b:fly_drone")
	tick(80)
	local turn_miss = 0
	for i = 1, 100 do
		local a = math.rad(80) * i / 100
		world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
		world.car.x += world.fwd.x * 20 / 60
		world.car.y += world.fwd.y * 20 / 60
		tick()
		if not car_in_frame(0.06) then
			turn_miss += 1
		end
	end
	check(turn_miss == 0, string.format("Flying drone keeps the car in frame through a left turn (%d misses)", turn_miss))
	world.fwd.x, world.fwd.y = 0, 1
	tick(40)
	turn_miss = 0
	local drone_yaw_step = 0.0
	local drone_prev_yaw = world.cam.yaw
	for i = 1, 100 do
		local a = -math.rad(80) * i / 100
		world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
		world.car.x += world.fwd.x * 20 / 60
		world.car.y += world.fwd.y * 20 / 60
		tick()
		if not car_in_frame(0.06) then
			turn_miss += 1
		end
		drone_yaw_step = math.max(drone_yaw_step, math.abs(((world.cam.yaw - drone_prev_yaw + 180) % 360) - 180))
		drone_prev_yaw = world.cam.yaw
	end
	check(turn_miss == 0, string.format("Flying drone keeps the car in frame through a right turn (%d misses)", turn_miss))
	check(drone_yaw_step < 2.8, string.format("Flying drone keeps turn yaw gentle (%.2f deg step)", drone_yaw_step))
	local turn_along = (world.cam.x - world.car.x) * world.fwd.x + (world.cam.y - world.car.y) * world.fwd.y
	check(turn_along < -2.0, string.format("Flying drone stays behind through the hard turn (%.1f m along)", turn_along))
	check(truth_project(world.car.x + world.fwd.x * 16, world.car.y + world.fwd.y * 16, world.car.z + 0.4), "and the road ahead stays in the hard-turn shot")

	world.fwd.x, world.fwd.y = 0, 1
	world.car.x, world.car.y = 0, 0
	Presets.apply("b:fly_drone")
	tick(80)
	world.entity_types["TRAFFIC_A"] = 2
	world.entity_types["TRAFFIC_B"] = 2
	world.entity_types["TRAFFIC_C"] = 2
	local miss_yaw = 0.0
	local miss_prev = world.cam.yaw
	local miss_along = -math.huge
	for i = 1, 90 do
		world.car.y += 28 / 60
		world.boxes = {
			{ world.car.x - 3.4, world.car.y - 8.0, 0, world.car.x - 1.2, world.car.y - 3.2, 2.2, "TRAFFIC_A" },
			{ world.car.x + 1.4, world.car.y - 6.5, 0, world.car.x + 3.6, world.car.y - 1.8, 2.2, "TRAFFIC_B" },
			{ world.car.x - 2.2, world.car.y + 2.4, 0, world.car.x + 2.2, world.car.y + 6.8, 2.2, "TRAFFIC_C" },
		}
		tick()
		miss_yaw = math.max(miss_yaw, math.abs(((world.cam.yaw - miss_prev + 180) % 360) - 180))
		miss_prev = world.cam.yaw
		miss_along = math.max(miss_along, (world.cam.x - world.car.x) * world.fwd.x + (world.cam.y - world.car.y) * world.fwd.y)
	end
	world.boxes = {}
	check(miss_along < -2.0, string.format("Flying drone stays behind through close traffic (%.1f m along)", miss_along))
	check(miss_yaw < 2.8, string.format("and close traffic does not whip the drone around (%.2f deg step)", miss_yaw))
	check(truth_project(world.car.x, world.car.y + 16, world.car.z + 0.4), "and the road ahead stays in the near-miss shot")

	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	world.car.x, world.car.y = 0, 0
	Presets.apply("b:chopper_chase")
	tick(120)
	check(Presets.active_key() == "b:chopper_chase" and math.abs(Config.get("cam_distance") - 16.0) < 0.01, "Chopper chase keeps its preset values")
	local chopper_up = world.cam.z - world.car.z
	local chopper_z = world.cam.z
	local chopper_pitch = world.cam.pitch
	check(math.abs(chopper_up - 100 / 3.28084) < 0.9, string.format("Chopper chase sits at 100 ft (%.1f m)", chopper_up))
	check(chopper_up >= 85 / 3.28084 - 0.2 and chopper_up <= 115 / 3.28084 + 0.2, string.format("Chopper chase stays inside 85 to 115 ft (%.1f m)", chopper_up))
	check(world.stream_frustum == nil or world.stream_frustum[1] == false, "Chopper chase leaves the streaming frustum to the game")
	check(world.focus_pos == nil and world.stream_focus == nil, "Chopper chase leaves streaming focus to the game")
	check(world.far_draw == false, "Chopper chase leaves far vehicle draw to the game")
	check(world.lod_scale == nil, "Chopper chase leaves the LOD scale to the game")
	check(world.hd == nil, "Chopper chase leaves the HD area to the game")
	check(car_in_frame(0.05) and cam_clear(), string.format("Chopper chase keeps the car in frame (%s)", cam_report()))
	check(world.cam.pitch > -52, string.format("Chopper chase looks along the road, not straight down (%.1f deg)", world.cam.pitch))
	check(math.abs(world.cam.pitch - Config.get("cam_pitch")) < 1.2, string.format("Chopper chase keeps the Pitch slider (%.1f deg, slider %.1f)", world.cam.pitch, Config.get("cam_pitch")))
	check(math.abs(Config.get("cam_pitch") - (-38)) < 0.01, "built-in Chopper chase keeps its -38 deg pitch")
	check(truth_project(world.car.x, world.car.y + 16, world.car.z + 0.4), "Chopper chase keeps the road ahead in the shot")
	local chopper_fov = world.cam.fov
	for _ = 1, 120 do
		world.car.y += 34 / 60
		tick()
	end
	check(math.abs((world.cam.z - world.car.z) - chopper_up) < 0.35, string.format("Chopper chase holds height as speed rises (%.1f -> %.1f m)", chopper_up, world.cam.z - world.car.z))
	check(math.abs(world.cam.z - chopper_z) < 0.35, string.format("Chopper chase holds elevation as speed rises (%.2f -> %.2f)", chopper_z, world.cam.z))
	check(math.abs(world.cam.pitch - chopper_pitch) < 1.2, string.format("Chopper chase holds pitch as speed rises (%.1f -> %.1f deg)", chopper_pitch, world.cam.pitch))
	check(math.abs(world.cam.fov - chopper_fov) > 0.3, string.format("Chopper chase zooms as the stand-off changes (%.1f -> %.1f)", chopper_fov, world.cam.fov))
	check(car_in_frame(0.05), string.format("and the car stays in the chopper shot (%s)", cam_report()))
	local hill_z = world.cam.z
	local hill_pitch = world.cam.pitch
	local slope = math.rad(8)
	for _ = 1, 70 do
		world.car.y += math.cos(slope) * 16 / 60
		world.car.z += math.sin(slope) * 16 / 60
		world.fwd.z = math.sin(slope)
		tick()
	end
	check(math.abs(world.cam.z - hill_z) < 0.45, string.format("a short climb leaves Chopper chase elevation alone (%.2f -> %.2f)", hill_z, world.cam.z))
	check(math.abs(world.cam.pitch - hill_pitch) < 1.2, string.format("and the lens pitch stays put (%.1f -> %.1f deg)", hill_pitch, world.cam.pitch))
	local rel_hill = world.cam.z - world.car.z
	check(rel_hill >= 85 / 3.28084 - 0.25 and rel_hill <= 115 / 3.28084 + 0.25, string.format("the short climb stays inside 85 to 115 ft (%.1f m)", rel_hill))
	for _ = 1, 90 do
		world.car.y += math.cos(slope) * 16 / 60
		world.car.z += math.sin(slope) * 16 / 60
		tick()
	end
	rel_hill = world.cam.z - world.car.z
	check(rel_hill >= 85 / 3.28084 - 0.25, string.format("a longer climb lifts Chopper chase only enough to stay at 85 ft (%.1f m)", rel_hill))
	check(rel_hill <= 115 / 3.28084 + 0.25, string.format("and that climb stays inside 115 ft (%.1f m)", rel_hill))
	world.fwd.z = 0
	world.fwd.x, world.fwd.y = 0, 1
	world.car.z = 30
	Presets.apply("b:chopper_chase")
	tick(80)

	world.fwd.x, world.fwd.y = 0, 1
	tick(40)
	turn_miss = 0
	local yaw_step = 0.0
	local prev_yaw = world.cam.yaw
	for i = 1, 100 do
		local a = math.rad(70) * i / 100
		world.fwd.x, world.fwd.y = -math.sin(a), math.cos(a)
		world.car.x += world.fwd.x * 22 / 60
		world.car.y += world.fwd.y * 22 / 60
		tick()
		if not car_in_frame(0.06) then
			turn_miss += 1
		end
		yaw_step = math.max(yaw_step, math.abs(((world.cam.yaw - prev_yaw + 180) % 360) - 180))
		prev_yaw = world.cam.yaw
	end
	check(turn_miss == 0, string.format("Chopper chase keeps the car in frame through a left turn (%d misses)", turn_miss))
	check(yaw_step < 2.4, string.format("Chopper chase keeps turn yaw gentle (%.2f deg step)", yaw_step))

	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	world.car.x, world.car.y = 0, 40
	local overpass = { world.car.x - 30, world.car.y - 10, world.car.z + 4.0, world.car.x + 30, world.car.y + 10, world.car.z + 5.6 }
	Presets.apply("b:chopper_chase")
	tick(80)
	world.boxes = { overpass }
	tick(90)
	check(world.cam.z > world.car.z + 20, string.format("an overpass leaves Chopper chase at its elevation (%.1f m up)", world.cam.z - world.car.z))
	check(car_in_frame(0.06), string.format("and the heli still shows the car (%s)", cam_report()))
	check(cam_clear(), string.format("and the heli stays out of the overpass (%s)", cam_report()))
	world.boxes = {}
	tick(100)
	check(world.cam.z > world.car.z + 20, string.format("Chopper chase stays high after the overpass (%.1f m up)", world.cam.z - world.car.z))
	world.boxes = { overpass }
	Presets.apply("b:fly_drone")
	tick(140)
	check(world.cam.z < world.car.z + 4.0 - 0.25, string.format("an overpass with room keeps Flying drone under the deck (%.1f m up)", world.cam.z - world.car.z))
	check(world.cam.z > world.car.z + 1.45, string.format("and that deck shot stays off the road (%.1f m up)", world.cam.z - world.car.z))
	check(cam_clear(), string.format("and the drone stays out of the overpass (%s)", cam_report()))
	Presets.apply("b:cinematic")
	tick(140)
	check(world.cam.z < world.car.z + 2.5, string.format("a low overpass pulls Cinematic chase down under the deck (%.1f m up)", world.cam.z - world.car.z))
	check(cam_clear(), string.format("and Cinematic chase stays out of the overpass (%s)", cam_report()))
	world.boxes = {}
	tick(60)

	print("-- drone tunnel shot")
	local function tunnel_shot(key: string, label: string, roof_max: number)
		world.boxes = {}
		world.fwd.x, world.fwd.y = 0, 1
		world.car.x, world.car.y = 0, 0
		world.speed = 12
		Presets.apply(key)
		tick(100)
		local open_z = world.cam.z - world.car.z
		local open_fov = world.cam.fov
		world.boxes = { { -18, -8, world.car.z + 4.4, 18, 56, world.car.z + 5.8 } }
		tick(140)
		check(world.cam.z - world.car.z < roof_max, string.format("%s drops just over the roof in a tunnel (%.1f m, was %.1f m)", label, world.cam.z - world.car.z, open_z))
		check(require("cinecam_collision").tunnel() > 0.5, string.format("%s marks the tunnel (%.2f)", label, require("cinecam_collision").tunnel()))
		check(math.abs(open_fov - world.cam.fov) < 3.5, string.format("%s keeps its own lens in a tunnel (%.1f -> %.1f)", label, open_fov, world.cam.fov))
		check(truth_project(world.car.x, world.car.y + 8, world.car.z + 0.35), label .. " keeps the road ahead in the tunnel shot")
		check(cam_clear(), string.format("%s stays out of the tunnel ceiling (%s)", label, cam_report()))
		world.boxes = {}
		tick(80)
	end
	tunnel_shot("b:fly_drone_dyn", "Dynamic drone", 3.8)
	tunnel_shot("b:fly_drone", "Flying drone", 3.7)
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	world.car.x, world.car.y = 0, 0
	Presets.apply("b:chopper_chase")
	tick(120)
	local chop_open = world.cam.z - world.car.z
	world.boxes = { { -18, -8, world.car.z + 4.4, 18, 56, world.car.z + 5.8 } }
	local chop_step = 0.0
	local prev_z = world.cam.z
	for _ = 1, 160 do
		tick()
		chop_step = math.max(chop_step, math.abs(world.cam.z - prev_z))
		prev_z = world.cam.z
	end
	check(world.cam.z - world.car.z > 20, string.format("Chopper chase keeps its elevation in a tunnel (%.1f m, was %.1f m)", world.cam.z - world.car.z, chop_open))
	check(math.abs((world.cam.z - world.car.z) - chop_open) < 1.2, string.format("and the tunnel does not move the heli height (%.1f -> %.1f m)", chop_open, world.cam.z - world.car.z))
	check(car_in_frame(0.06), string.format("and the tunnel chopper still shows the car (%s)", cam_report()))
	check(chop_step < 1.15, string.format("and the tunnel hold stays smooth (%.2f m)", chop_step))
	world.boxes = {}
	chop_step = 0.0
	prev_z = world.cam.z
	for _ = 1, 160 do
		tick()
		chop_step = math.max(chop_step, math.abs(world.cam.z - prev_z))
		prev_z = world.cam.z
	end
	check(world.cam.z - world.car.z > 20, string.format("Chopper chase stays high after the tunnel (%.1f m)", world.cam.z - world.car.z))
	check(chop_step < 1.15, string.format("and leaving the tunnel stays smooth (%.2f m)", chop_step))

	print("-- trees and drone elevation")
	world.boxes = {}
	Presets.apply("b:cinematic")
	tick(90)
	local cine_back = world.car.y - world.cam.y
	local cine_z = world.cam.z
	local tree = { world.car.x - 0.35, world.car.y - cine_back * 0.55 - 0.35, world.car.z - 0.2, world.car.x + 0.35, world.car.y - cine_back * 0.55 + 0.35, world.car.z + 8.0 }
	world.boxes = { tree }
	tick(90)
	check(math.abs((world.car.y - world.cam.y) - cine_back) < 0.45, string.format("a tree does not yank Cinematic chase in (%.1f m, was %.1f m)", world.car.y - world.cam.y, cine_back))
	check(math.abs(world.cam.z - cine_z) < 1.05, string.format("and the tree does not hop the camera (%.2f m)", math.abs(world.cam.z - cine_z)))
	check(car_in_frame(), string.format("Cinematic chase keeps the car in frame past a tree (%s)", cam_report()))
	Presets.apply("b:fly_drone")
	tick(100)
	local fly_back = world.car.y - world.cam.y
	world.boxes = { { world.car.x - 0.4, world.car.y - fly_back * 0.5 - 0.4, world.car.z - 0.2, world.car.x + 0.4, world.car.y - fly_back * 0.5 + 0.4, world.car.z + 10.0 } }
	tick(90)
	check(math.abs((world.car.y - world.cam.y) - fly_back) < 0.7, string.format("a tree does not yank Flying drone in (%.1f m, was %.1f m)", world.car.y - world.cam.y, fly_back))
	world.boxes = {}
	tick(40)

	local function canopy_dodge(key: string, label: string)
		Presets.apply(key)
		tick(120)
		local home_x, home_y = world.cam.x, world.cam.y
		local canopy = {}
		for i = -2, 2 do
			for j = -2, 2 do
				table.insert(canopy, {
					world.cam.x + i * 0.7 - 0.28,
					world.cam.y + j * 0.7 - 0.28,
					world.car.z + 1.2,
					world.cam.x + i * 0.7 + 0.28,
					world.cam.y + j * 0.7 + 0.28,
					world.car.z + 40.0,
				})
			end
		end
		world.boxes = canopy
		local step = 0.0
		local prev_x, prev_y = world.cam.x, world.cam.y
		for _ = 1, 140 do
			tick()
			step = math.max(step, math.sqrt((world.cam.x - prev_x) ^ 2 + (world.cam.y - prev_y) ^ 2))
			prev_x, prev_y = world.cam.x, world.cam.y
		end
		local moved = math.sqrt((world.cam.x - home_x) ^ 2 + (world.cam.y - home_y) ^ 2)
		check(moved > 2.4, string.format("%s slides out of a tree canopy (%.1f m)", label, moved))
		check(car_in_frame(0.08), string.format("%s still shows the car from the canopy dodge (%s)", label, cam_report()))
		check(step < 0.85, string.format("%s canopy dodge stays smooth (%.2f m)", label, step))
		world.boxes = {}
		step = 0.0
		prev_x, prev_y = world.cam.x, world.cam.y
		for _ = 1, 160 do
			tick()
			step = math.max(step, math.sqrt((world.cam.x - prev_x) ^ 2 + (world.cam.y - prev_y) ^ 2))
			prev_x, prev_y = world.cam.x, world.cam.y
		end
		local back = math.sqrt((world.cam.x - home_x) ^ 2 + (world.cam.y - home_y) ^ 2)
		check(back < 2.2, string.format("%s eases back after the canopy (%.1f m)", label, back))
		check(step < 0.85, string.format("%s canopy return stays smooth (%.2f m)", label, step))
	end
	canopy_dodge("b:fly_drone", "Flying drone")
	canopy_dodge("b:chopper_chase", "Chopper chase")

	Presets.apply("b:fly_drone")
	tick(80)
	local fly_lo, fly_hi = world.cam.z, world.cam.z
	for _ = 1, 720 do
		tick()
		fly_lo = math.min(fly_lo, world.cam.z)
		fly_hi = math.max(fly_hi, world.cam.z)
		if fly_hi - fly_lo > 0.12 then
			break
		end
	end
	check(fly_hi - fly_lo > 0.12, string.format("Flying drone eases through a random elevation change (%.2f m)", fly_hi - fly_lo))

	print("-- drone shots ignore reverse, burnout and the 360")
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	world.car.x, world.car.y = 0, 40
	world.boxes = {}
	world.speed = 0
	for _, shot in { { "b:fly_drone", "Flying drone", 2.0 }, { "b:fly_drone_dyn", "Dynamic drone", 1.5 } } do
		Presets.apply(shot[1])
		tick(120)
		local hold_z = world.cam.z - world.car.z
		local hold_yaw = world.cam.yaw
		world.gas, world.brake = true, true
		tick(120)
		check(world.cam.z - world.car.z > shot[3], string.format("%s burnout keeps the drone height (%.1f m)", shot[2], world.cam.z - world.car.z))
		check(math.abs(((world.cam.yaw - hold_yaw + 180) % 360) - 180) < 12, string.format("%s burnout keeps the drone yaw", shot[2]))
		world.axes.LX = 1
		tick(80)
		check(world.cam.z - world.car.z > shot[3], string.format("%s burnout 360 keeps the drone height (%.1f m)", shot[2], world.cam.z - world.car.z))
		world.axes.LX = 0
		world.gas, world.brake = false, false
		tick(40)
		world.speed = -6
		for _ = 1, 90 do
			back_up(6)
			tick()
		end
		check(world.cam.y < world.car.y - 2.0, string.format("%s stays behind while reversing (%.1f m)", shot[2], world.car.y - world.cam.y))
		check(world.cam.z - world.car.z > shot[3], string.format("%s stays high while reversing (%.1f m)", shot[2], world.cam.z - world.car.z))
		world.speed = 0
		tick(40)
		check(math.abs((world.cam.z - world.car.z) - hold_z) < 2.4, string.format("%s returns to the drone height after reverse (%.1f m)", shot[2], world.cam.z - world.car.z))
		check(world.cam.exists and world.cam.rendering, string.format("%s keeps CineCam on screen while reversing", shot[2]))
	end
	Presets.apply("b:chopper_chase")
	tick(120)
	world.speed = -6
	for _ = 1, 90 do
		back_up(6)
		tick()
	end
	check(world.cam.exists and world.cam.rendering, "Chopper chase keeps CineCam on screen while reversing")
	world.speed = 0
	tick(40)

	world.car.x, world.car.y = 0, 0
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	Presets.apply("b:fly_drone")
	tick(90)
	local fly_open = world.cam.z - world.car.z
	-- A deck lower than the drone shot: it drops only as far as that underside forces.
	world.boxes = { { world.car.x - 30, world.car.y + 14, world.car.z + 2.9, world.car.x + 30, world.car.y + 34, world.car.z + 4.5 } }
	tick(36)
	check(world.cam.z - world.car.z < fly_open - 0.15, string.format("Flying drone starts lowering before a low bridge (%.2f -> %.2f m)", fly_open, world.cam.z - world.car.z))
	world.boxes = {}
	tick(50)

	print("-- drone bridge lag and catch-up")
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	world.car.x, world.car.y = 0, 0
	world.boxes = {}
	world.speed = 18
	for _, shot in { { "b:fly_drone", "Flying drone", 2.5 }, { "b:fly_drone_dyn", "Dynamic drone", 2.5 } } do
		world.car.x, world.car.y = 0, 0
		world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
		world.boxes = {}
		Presets.apply(shot[1])
		tick(100)
		local rest_back = world.car.y - world.cam.y
		local rest_h = world.cam.z - world.car.z
		world.boxes = { { -30, 22, world.car.z + 4.0, 30, 48, world.car.z + 5.6 } }
		local min_back = rest_back
		local min_h = rest_h
		for _ = 1, 220 do
			world.car.y += 18 / 60
			tick()
			min_back = math.min(min_back, world.car.y - world.cam.y)
			min_h = math.min(min_h, world.cam.z - world.car.z)
		end
		check(min_h < world.car.z + 4.0 - world.car.z - 0.25, string.format("%s stays under the bridge (%.2f m)", shot[2], min_h))
		check(min_h > rest_h - 0.45, string.format("%s keeps its own height under a deck with room (%.2f m, was %.2f m)", shot[2], min_h, rest_h))
		check(min_back > rest_back - 1.6, string.format("%s keeps its stand-off under the bridge (%.1f m, was %.1f m)", shot[2], min_back, rest_back))
		world.boxes = {}
		for _ = 1, 160 do
			world.car.y += 18 / 60
			tick()
		end
		check(math.abs((world.cam.z - world.car.z) - rest_h) < 0.6, string.format("%s is back on its shot after the bridge (%.2f m, was %.2f m)", shot[2], world.cam.z - world.car.z, rest_h))
	end
	world.speed = 0
	world.boxes = {}

	world.vmodel, world.vtype = "carbonrs", "bike"
	world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
	world.veh_handle = "FLIGHTBIKE_00001"
	Presets.apply("b:fly_drone")
	tick(50)
	if Presets.active_key() ~= "b:fly_drone" then
		Presets.apply("b:fly_drone")
		tick(30)
	end
	check(Presets.active_key() == "b:fly_drone" and car_in_frame(0.05), string.format("Flying drone stays global on a motorcycle (%s)", cam_report()))
	check(world.cam.z - world.car.z < 4.2, string.format("Flying drone sits closer and lower on a motorcycle (%.1f m up)", world.cam.z - world.car.z))
	world.vmodel, world.vtype, world.boat = "stanier", "car", false
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "FLIGHTSEDAN_0002"
	world.boxes = {}
	Presets.apply("b:fly_drone")
	tick(90)
	local fly_car_h = world.cam.z - world.car.z
	local fly_car_back = world.car.y - world.cam.y
	check(fly_car_h < 5.2 and fly_car_back < 12.0, string.format("Flying drone sits closer and lower on a car (%.1f m up, %.1f m back)", fly_car_h, fly_car_back))

	print("-- drone furniture, clustered bridges and dynamic blend")
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	world.car.x, world.car.y = 0, 0
	world.boxes = {}
	world.speed = 16
	for _, shot in { { "b:fly_drone", "Flying drone" }, { "b:fly_drone_dyn", "Dynamic drone" } } do
		world.car.x, world.car.y = 0, 0
		world.boxes = {}
		Presets.apply(shot[1])
		tick(100)
		local open_h = world.cam.z - world.car.z
		local open_back = world.car.y - world.cam.y
		-- The dynamic drone drifts on its own, so it gets a wider band.
		local drift = if shot[1] == "b:fly_drone_dyn" then 0.9 else 0.0
		-- A street sign over the lane is local, not a deck.
		world.boxes = { { world.car.x - 1.1, world.car.y + 6.0, world.car.z + 4.6, world.car.x + 1.1, world.car.y + 6.35, world.car.z + 5.3 } }
		tick(80)
		check((world.cam.z - world.car.z) > open_h - 0.35 - drift and (world.cam.z - world.car.z) > 1.8, string.format("%s ignores a street sign (%.2f m, was %.2f m)", shot[2], world.cam.z - world.car.z, open_h))
		check(math.abs((world.car.y - world.cam.y) - open_back) < 1.4 + drift * 1.4, string.format("%s does not pull in for a street sign (%.1f m)", shot[2], world.car.y - world.cam.y))
		world.boxes = { { world.car.x - 0.7, world.car.y + 5.4, world.car.z + 5.0, world.car.x + 0.7, world.car.y + 5.7, world.car.z + 6.4 } }
		tick(70)
		check((world.cam.z - world.car.z) > open_h - 0.35 - drift and (world.cam.z - world.car.z) > 1.8, string.format("%s ignores a traffic lamp (%.2f m, was %.2f m)", shot[2], world.cam.z - world.car.z, open_h))
		world.boxes = { { world.car.x + 1.6, world.car.y - open_back * 0.45 - 0.18, world.car.z - 0.2, world.car.x + 1.96, world.car.y - open_back * 0.45 + 0.18, world.car.z + 8.5 } }
		tick(80)
		check(math.abs((world.car.y - world.cam.y) - open_back) < 1.4 + drift * 1.4, string.format("%s does not pull in for a street light pole (%.1f m)", shot[2], world.car.y - world.cam.y))
		check((world.cam.z - world.car.z) > open_h - 1.15 - drift, string.format("%s ignores a street light pole (%.2f m, was %.2f m)", shot[2], world.cam.z - world.car.z, open_h))
		world.boxes = {}
		tick(40)
	end
	world.car.x, world.car.y = 0, 0
	world.boxes = {}
	Presets.apply("b:fly_drone")
	tick(90)
	world.boxes = {
		{ -30, 18, world.car.z + 4.0, 30, 30, world.car.z + 5.6 },
		{ -30, 36, world.car.z + 4.0, 30, 48, world.car.z + 5.6 },
	}
	local gap_h = math.huge
	for _ = 1, 170 do
		world.car.y += 16 / 60
		tick()
		if world.car.y > 31 and world.car.y < 35 then
			gap_h = math.min(gap_h, world.cam.z - world.car.z)
		end
	end
	check(gap_h < 2.6, string.format("two short decks keep the bridge camera through the gap (%.2f m)", gap_h))
	world.boxes = {}
	world.speed = 0
	tick(80)

	world.vmodel, world.vtype, world.boat = "stanier", "car", false
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.boxes = {}
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	world.speed = 0
	Presets.apply("b:fly_drone_dyn")
	tick(120)
	local dyn_slow_back = world.car.y - world.cam.y
	local dyn_slow_h = world.cam.z - world.car.z
	world.speed = 32
	for _ = 1, 200 do
		world.car.y += 32 / 60
		tick()
	end
	check(world.car.y - world.cam.y > dyn_slow_back + 0.6, string.format("dynamic flying drone opens from the slow car shot (%.1f -> %.1f m)", dyn_slow_back, world.car.y - world.cam.y))
	check(world.cam.z - world.car.z > dyn_slow_h + 0.15, string.format("dynamic flying drone lifts from the slow car shot (%.1f -> %.1f m)", dyn_slow_h, world.cam.z - world.car.z))
	check(car_in_frame(0.06), string.format("dynamic flying drone keeps the car in the fast shot (%s)", cam_report()))
	world.speed = 0
	world.vmodel, world.vtype = "carbonrs", "bike"
	world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
	Presets.apply("b:fly_drone_dyn")
	tick(140)
	if Presets.active_key() ~= "b:fly_drone_dyn" then
		Presets.apply("b:fly_drone_dyn")
		tick(40)
	end
	world.speed = 4
	for _ = 1, 80 do
		world.car.y += 4 / 60
		tick()
	end
	local bike_slow_h = world.cam.z - world.car.z
	world.speed = 30
	for _ = 1, 180 do
		world.car.y += 30 / 60
		tick()
	end
	check(world.cam.z - world.car.z > bike_slow_h + 0.12, string.format("dynamic flying drone lifts from Rider close toward the top view (%.1f -> %.1f m)", bike_slow_h, world.cam.z - world.car.z))
	check(car_in_frame(0.06), string.format("dynamic flying drone keeps the motorcycle in frame (%s)", cam_report()))
	world.speed = 18
	world.boxes = { { world.car.x - 30, world.car.y + 8, world.car.z + 4.0, world.car.x + 30, world.car.y + 48, world.car.z + 5.6 } }
	local dyn_bridge_h = world.cam.z - world.car.z
	for _ = 1, 140 do
		world.car.y += 18 / 60
		tick()
		dyn_bridge_h = math.min(dyn_bridge_h, world.cam.z - world.car.z)
	end
	check(dyn_bridge_h < 4.0 - 0.25, string.format("dynamic flying drone stays under the bridge (%.2f m)", dyn_bridge_h))
	world.boxes = {}
	world.speed = 0

	print("-- dynamic flying drone moods from speed and time")
	do
		local FlightMod = require("cinecam_flight")
		world.vmodel, world.vtype, world.boat = "stanier", "car", false
		world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
		world.veh_handle = "FLIGHTMOOD_00001"
		world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
		world.car.x, world.car.y = 0, 0
		world.speed = 30
		Presets.apply("b:fly_drone_dyn")
		for _ = 1, 90 do
			world.car.y += 30 / 60
			tick()
		end
		local early_h, early_back, early_fov = world.cam.z - world.car.z, world.car.y - world.cam.y, world.cam.fov
		local early_pursuit = select(1, FlightMod.dynamic_mood())
		local max_step = 0
		local px, py, pz = world.cam.x - world.car.x, world.cam.y - world.car.y, world.cam.z - world.car.z
		for _ = 1, 420 do
			world.car.y += 30 / 60
			tick()
			local x, y, z = world.cam.x - world.car.x, world.cam.y - world.car.y, world.cam.z - world.car.z
			max_step = math.max(max_step, math.sqrt((x - px) ^ 2 + (y - py) ^ 2 + (z - pz) ^ 2))
			px, py, pz = x, y, z
		end
		local pursuit = select(1, FlightMod.dynamic_mood())
		local late_h, late_back, late_fov = world.cam.z - world.car.z, world.car.y - world.cam.y, world.cam.fov
		check(early_pursuit < 0.1 and pursuit > 0.6, string.format("a long high-speed run starts the pursuit shot (%.2f -> %.2f)", early_pursuit, pursuit))
		check(late_h > early_h + 0.3, string.format("the pursuit shot climbs (%.2f -> %.2f m)", early_h, late_h))
		check(late_back > early_back + 1.0, string.format("the pursuit shot pulls back (%.1f -> %.1f m)", early_back, late_back))
		check(late_fov > early_fov + 2.0, string.format("the pursuit shot opens the lens (%.1f -> %.1f deg)", early_fov, late_fov))
		check(max_step < 0.25, string.format("the pursuit shot animates in smoothly (largest step %.3f m)", max_step))
		check(car_in_frame(0.06), string.format("and the car stays in the pursuit shot (%s)", cam_report()))
		world.speed = 0
		tick(420)
		local after_pursuit, _, showcase = FlightMod.dynamic_mood()
		check(after_pursuit < 0.3 and showcase > 0.5, string.format("a long stop eases out of pursuit into the showcase shot (pursuit %.2f, showcase %.2f)", after_pursuit, showcase))
		check(world.car.y - world.cam.y < late_back - 1.0, string.format("the showcase shot comes in closer (%.1f m, pursuit %.1f m)", world.car.y - world.cam.y, late_back))
		check(car_in_frame(0.06), string.format("and the car stays in the showcase shot (%s)", cam_report()))
		world.speed = 16
		local glide_lo, glide_hi = math.huge, -math.huge
		for i = 1, 1200 do
			world.car.y += 16 / 60
			tick()
			if i > 600 then
				local back = world.car.y - world.cam.y
				glide_lo, glide_hi = math.min(glide_lo, back), math.max(glide_hi, back)
			end
		end
		local _, glide = FlightMod.dynamic_mood()
		check(glide > 0.6, string.format("a long cruise starts the glide shot (%.2f)", glide))
		check(glide_hi - glide_lo > 0.6, string.format("the glide shot pushes in and out over time (%.2f m)", glide_hi - glide_lo))
		-- Live motion: left-right and up-down drift, farther back when higher, closer when lower.
		local n, sum_z, sum_b, sum_zb, sum_zz = 0, 0, 0, 0, 0
		local side_lo, side_hi, z_lo, z_hi = math.huge, -math.huge, math.huge, -math.huge
		local move_step = 0
		local mx, my, mz = world.cam.x - world.car.x, world.cam.y - world.car.y, world.cam.z - world.car.z
		for _ = 1, 900 do
			world.car.y += 16 / 60
			tick()
			local side = world.cam.x - world.car.x
			local z = world.cam.z - world.car.z
			local back = world.car.y - world.cam.y
			side_lo, side_hi = math.min(side_lo, side), math.max(side_hi, side)
			z_lo, z_hi = math.min(z_lo, z), math.max(z_hi, z)
			n += 1
			sum_z += z
			sum_b += back
			sum_zb += z * back
			sum_zz += z * z
			local x, y = world.cam.x - world.car.x, world.cam.y - world.car.y
			move_step = math.max(move_step, math.sqrt((x - mx) ^ 2 + (y - my) ^ 2 + (z - mz) ^ 2))
			mx, my, mz = x, y, z
		end
		local cov = sum_zb / n - (sum_z / n) * (sum_b / n)
		local var = sum_zz / n - (sum_z / n) ^ 2
		local slope = if var > 1e-6 then cov / var else 0
		check(side_hi - side_lo > 1.2, string.format("the dynamic drone drifts left and right (%.2f m)", side_hi - side_lo))
		check(z_hi - z_lo > 0.35, string.format("the dynamic drone drifts up and down (%.2f m)", z_hi - z_lo))
		check(slope > 0.8, string.format("climbing pulls the dynamic drone back and dropping brings it in (%.2f m back per m up)", slope))
		check(move_step < 0.2, string.format("and that drift stays smooth (largest step %.3f m)", move_step))
		check(car_in_frame(0.06), string.format("and the car stays in the drifting shot (%s)", cam_report()))
		-- The lens opens as speed climbs.
		world.speed = 8
		for _ = 1, 300 do
			world.car.y += 8 / 60
			tick()
		end
		local slow_fov = world.cam.fov
		world.speed = 38
		for _ = 1, 300 do
			world.car.y += 38 / 60
			tick()
		end
		check(world.cam.fov > slow_fov + 4.0, string.format("the dynamic drone lens opens with speed (%.1f -> %.1f deg)", slow_fov, world.cam.fov))
		world.speed = 0
		tick(60)
	end

	print("-- drones and low rider shots on long climbs and descents")
	do
		local hill = math.rad(14)
		local function ride_hill(dir: number, ticks: number, v: number): (number, number, number)
			world.fwd.x, world.fwd.y, world.fwd.z = 0, math.cos(hill), dir * math.sin(hill)
			-- The road tilts with the slope, so a bike reads a hill and not a wheelie.
			world.ground_n = { 0, -dir * math.sin(hill), math.cos(hill) }
			world.speed = v
			local lo, hi, step = math.huge, -math.huge, 0
			local pz = world.cam.z - world.car.z
			for i = 1, ticks do
				world.car.y += math.cos(hill) * v / 60
				world.car.z += dir * math.sin(hill) * v / 60
				world.ground_z = world.car.z
				tick()
				local rel = world.cam.z - world.car.z
				if i > 60 then
					lo, hi = math.min(lo, rel), math.max(hi, rel)
				end
				step = math.max(step, math.abs(rel - pz))
				pz = rel
			end
			return lo, hi, step
		end
		local ground0 = world.ground_z
		for _, key in { "b:fly_drone", "b:fly_drone_dyn" } do
			world.vmodel, world.vtype, world.boat = "stanier", "car", false
			world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
			world.veh_handle = "DRONEHILL_000001"
			world.car.x, world.car.y = 0, 0
			world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
			Presets.apply(key)
			tick(60)
			-- The flat baseline is at the same speed, since the drone rises a little with speed.
			local flat_lo, flat_hi = ride_hill(0, 300, 22)
			local flat = (flat_lo + flat_hi) / 2
			local drift = (flat_hi - flat_lo) / 2
			local up_lo, up_hi, up_step = ride_hill(1, 300, 22)
			check(up_lo > 1.4 and up_lo > flat - drift - 0.6 and up_hi < flat + drift + 1.0, string.format("%s rides a long climb over the car (%.2f to %.2f m, flat %.2f m)", Presets.label(), up_lo, up_hi, flat))
			check(up_step < 0.2, string.format("%s climbs smoothly (largest step %.3f m)", Presets.label(), up_step))
			check(car_in_frame(0.04), string.format("%s keeps the car in frame on the climb (%s)", Presets.label(), cam_report()))
			local dn_lo, dn_hi, dn_step = ride_hill(-1, 300, 22)
			check(dn_lo > flat - drift - 0.6 and dn_hi < flat + drift + 2.0, string.format("%s rides a long descent without floating off or grinding (%.2f to %.2f m, flat %.2f m)", Presets.label(), dn_lo, dn_hi, flat))
			check(dn_step < 0.2, string.format("%s descends smoothly (largest step %.3f m)", Presets.label(), dn_step))
			check(car_in_frame(0.04), string.format("%s keeps the car in frame on the descent (%s)", Presets.label(), cam_report()))
		end
		world.vmodel, world.vtype, world.boat = "carbonrs", "bike", false
		world.bbox = { -0.40, -1.12, -0.30, 0.40, 1.12, 0.65 }
		world.veh_handle = "RIDERHILL_000001"
		world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
		tick(60)
		Presets.apply("b:rider_far")
		tick(120)
		ride_hill(-1, 300, 18)
		local back = world.car.y - world.cam.y
		local road_behind = back * math.tan(hill)
		local over_road = (world.cam.z - world.car.z) - road_behind
		check(over_road > 0.55, string.format("Rider far keeps the lens off the road behind on a steep descent (%.2f m over it)", over_road))
		check(car_in_frame(0.04), string.format("and the rider stays in that descent shot (%s)", cam_report()))
		-- Road rising under a low lens and falling away again. The floor used to cut the
		-- shot straight up and straight back down to the preset height.
		world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
		world.ground_z = world.car.z - 0.6
		world.ground_n = { 0, 0, 1 }
		world.speed = 0
		tick(120)
		local rest_z = world.cam.z
		local deck = { world.cam.x - 2, world.cam.y - 2, world.cam.x + 2, world.cam.y + 0.4, rest_z - 0.05 }
		table.insert(world.decks, deck)
		local up_step, prev_up = 0, world.cam.z
		for _ = 1, 40 do
			tick()
			up_step = math.max(up_step, math.abs(world.cam.z - prev_up))
			prev_up = world.cam.z
		end
		check(world.cam.z > deck[5] + 0.12, string.format("Rider far clears the road that rose under the lens (%.2f m over it)", world.cam.z - deck[5]))
		check(up_step < 0.12, string.format("and it rises without a cut (largest step %.3f m)", up_step))
		table.remove(world.decks, table.find(world.decks, deck))
		local down_step, prev_down = 0, world.cam.z
		for _ = 1, 120 do
			tick()
			down_step = math.max(down_step, math.abs(world.cam.z - prev_down))
			prev_down = world.cam.z
		end
		check(down_step < 0.05, string.format("Rider far eases back down when that road falls away (largest step %.3f m)", down_step))
		check(math.abs(world.cam.z - rest_z) < 0.05, string.format("and settles on its own height (%.2f -> %.2f)", rest_z, world.cam.z))
		world.ground_z = ground0
		world.ground_n = { 0, 0, 1 }
		world.speed = 0
		world.vmodel, world.vtype = "stanier", "car"
		world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
		world.veh_handle = "VEH_HANDLE_00001"
		Presets.reset_to_default()
		tick(80)
	end
	world.vmodel, world.vtype, world.boat = "stanier", "car", false
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.vmodel, world.vtype, world.boat = "stanier", "car", false
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "FLIGHTLOOK_00001"
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	Presets.apply("b:fly_drone")
	tick(80)
	local look_base = world.cam.yaw
	local look_pitch0 = world.cam.pitch
	for _ = 1, 24 do
		world.gp_yaw += 3.0
		tick()
	end
	local look_turned = math.abs(((world.cam.yaw - look_base + 180) % 360) - 180)
	check(look_turned < 12, string.format("Flying drone keeps CineCam's shot when the mouse looks (%.1f deg)", look_turned))
	for _ = 1, 10 do
		world.gp_pitch += 1.0
		tick()
	end
	check(math.abs(world.cam.pitch - look_pitch0) < 4, string.format("Flying drone keeps CineCam's pitch when the mouse looks (%.1f -> %.1f)", look_pitch0, world.cam.pitch))
	Presets.apply("b:fly_drone_dyn")
	tick(80)
	local dyn_yaw = world.cam.yaw
	local dyn_pitch = world.cam.pitch
	for _ = 1, 24 do
		world.gp_yaw += 3.0
		world.gp_pitch += 1.0
		tick()
	end
	check(math.abs(((world.cam.yaw - dyn_yaw + 180) % 360) - 180) < 12, string.format("Dynamic drone keeps CineCam's shot when the mouse looks (%.1f deg)", math.abs(((world.cam.yaw - dyn_yaw + 180) % 360) - 180)))
	check(math.abs(world.cam.pitch - dyn_pitch) < 4, string.format("Dynamic drone keeps CineCam's pitch when the mouse looks (%.1f -> %.1f)", dyn_pitch, world.cam.pitch))
	Presets.apply("b:chopper_chase")
	tick(80)
	local chop_yaw = world.cam.yaw
	local chop_pitch = world.cam.pitch
	for _ = 1, 24 do
		world.gp_yaw += 3.0
		world.gp_pitch += 1.0
		tick()
	end
	check(math.abs(((world.cam.yaw - chop_yaw + 180) % 360) - 180) < 12, string.format("Chopper chase keeps CineCam's shot when the mouse looks (%.1f deg)", math.abs(((world.cam.yaw - chop_yaw + 180) % 360) - 180)))
	check(math.abs(world.cam.pitch - chop_pitch) < 4, string.format("Chopper chase keeps CineCam's pitch when the mouse looks (%.1f -> %.1f)", chop_pitch, world.cam.pitch))
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = Config.get("cam_pitch")
	tick(90)
	world.vmodel, world.vtype, world.boat = "stanier", "car", false
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "VEH_HANDLE_00001"
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	Presets.reset_to_default()
	tick(40)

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

	print("-- chase height and pitch sliders")
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = Config.get("cam_pitch")
	tick(30)
	world.vmodel, world.vtype, world.boat = "stanier", "car", false
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "CHASESLIDER_0001"
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	world.car.x, world.car.y, world.car.z = 0, 0, 30
	world.boxes = {}
	world.speed = 0
	Config.set("drunk_enabled", false)
	local chase_rides = {
		{ name = "sedan", model = "stanier", vtype = "car", box = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }, preset = "b:cinematic" },
		{ name = "van", model = "speedo", vtype = "car", box = { -1.2, -3.0, -0.55, 1.2, 2.9, 2.55 }, preset = "b:cinematic" },
		{ name = "motorcycle", model = "carbonrs", vtype = "bike", box = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }, preset = "b:rider_close" },
	}
	for i, ride in chase_rides do
		world.vmodel = ride.model
		world.vtype = ride.vtype
		world.bbox = ride.box
		world.veh_handle = string.format("CHASESLIDE%06d", i)
		tick(40)
		Presets.apply(ride.preset)
		tick(80)
		local up0 = world.cam.z - world.car.z
		local pitch0 = world.cam.pitch
		local height0 = Config.get("cam_height")
		local pitch_slider = Config.get("cam_pitch")
		Config.set("cam_height", 9 / 3.28084)
		tick(90)
		local up1 = world.cam.z - world.car.z
		local pitch1 = world.cam.pitch
		check(up1 > up0 + 0.45, string.format("%s Height slider raises the camera (%.2f -> %.2f m)", ride.name, up0, up1))
		check(math.abs(pitch1 - pitch0) < 1.5, string.format("%s Height slider keeps the lens pitch (%.1f -> %.1f deg)", ride.name, pitch0, pitch1))
		Config.set("cam_height", height0)
		tick(80)
		Config.set("cam_pitch", math.min(18, pitch_slider + 8))
		tick(90)
		local up2 = world.cam.z - world.car.z
		local pitch2 = world.cam.pitch
		check(pitch2 > pitch0 + 4, string.format("%s Pitch slider tilts the lens (%.1f -> %.1f deg)", ride.name, pitch0, pitch2))
		check(math.abs(up2 - up0) < 0.35, string.format("%s Pitch slider leaves camera height alone (%.2f -> %.2f m)", ride.name, up0, up2))
		Config.set("cam_pitch", pitch_slider)
		tick(40)
	end
	world.vmodel, world.vtype, world.boat = "stanier", "car", false
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "CHASESLIDER_END1"
	Presets.apply("b:cinematic")
	tick(40)

	print("-- unsaved look height and pitch")
	local saved_ok = Presets.save_new("Height seed")
	check(saved_ok, "saved a custom look for the unsaved Height check")
	Config.set("cam_height", 9 / 3.28084)
	Config.set("cam_pitch", -11)
	tick(80)
	Presets.delete_active()
	tick(40)
	check(Presets.label() == "Unsaved look", "deleting the custom look leaves an unsaved camera: " .. Presets.label())
	local unsaved_up0 = world.cam.z - world.car.z
	local unsaved_pitch0 = world.cam.pitch
	Config.set("cam_height", 14 / 3.28084)
	tick(90)
	local unsaved_up1 = world.cam.z - world.car.z
	local unsaved_pitch1 = world.cam.pitch
	check(unsaved_up1 > unsaved_up0 + 0.45, string.format("unsaved Height slider raises the camera (%.2f -> %.2f m)", unsaved_up0, unsaved_up1))
	check(math.abs(unsaved_pitch1 - unsaved_pitch0) < 1.5, string.format("unsaved Height slider keeps the lens pitch (%.1f -> %.1f deg)", unsaved_pitch0, unsaved_pitch1))
	Config.set("cam_pitch", -3)
	tick(90)
	local unsaved_up2 = world.cam.z - world.car.z
	local unsaved_pitch2 = world.cam.pitch
	check(unsaved_pitch2 > unsaved_pitch0 + 4, string.format("unsaved Pitch slider tilts the lens (%.1f -> %.1f deg)", unsaved_pitch0, unsaved_pitch2))
	check(math.abs(unsaved_up2 - unsaved_up1) < 0.35, string.format("unsaved Pitch slider leaves camera height alone (%.2f -> %.2f m)", unsaved_up1, unsaved_up2))
	Presets.apply("b:cinematic")
	tick(40)

	print("-- drone height and pitch sliders")
	world.vmodel, world.vtype, world.boat = "stanier", "car", false
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.veh_handle = "DRONESLIDER_0001"
	world.vmodel, world.vtype, world.boat = "stanier", "car", false
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	world.car.x, world.car.y, world.car.z = 0, 0, 30
	world.boxes = {}
	world.speed = 0
	Config.set("drunk_enabled", false)
	for _, key in { "b:fly_drone", "b:fly_drone_dyn", "b:chopper_chase" } do
		Presets.apply(key)
		tick(220)
		local h0 = world.cam.z - world.car.z
		local p0 = world.cam.pitch
		local base_h = Config.get("cam_height")
		local base_p = Config.get("cam_pitch")
		if key == "b:fly_drone" or key == "b:fly_drone_dyn" then
			Config.set("cam_height", 9.0)
			tick(220)
			h0 = world.cam.z - world.car.z
			Config.set("cam_height", base_h)
			tick(220)
			local h1 = world.cam.z - world.car.z
			check(h1 < h0 - 0.8, string.format("Flying drone height slider lowers the shot (%.2f -> %.2f m)", h0, h1))
			Config.set("cam_height", 0.75)
			tick(160)
			local low_h = world.cam.z - world.car.z
			check(low_h > world.bbox[6] + 0.2, string.format("%s low Height still clears the roof (%.2f m)", Presets.label(), low_h))
			check(low_h < 2.05, string.format("%s follows its own low Height instead of a fixed floor (%.2f m)", Presets.label(), low_h))
		else
			Config.set("cam_height", math.max(0.75, base_h - 2.0))
			tick(220)
			local h1 = world.cam.z - world.car.z
			check(h1 < h0 - 0.8, string.format("%s height slider lowers the shot (%.2f -> %.2f m)", Presets.label(), h0, h1))
			if key == "b:chopper_chase" then
				local p_h = world.cam.pitch
				check(math.abs(p_h - p0) < 4, string.format("%s height slider keeps the lens pitch (%.1f -> %.1f deg)", Presets.label(), p0, p_h))
			end
			if key == "b:chopper_chase" then
				check(h1 >= 85 / 3.28084 - 0.25 and h0 <= 115 / 3.28084 + 0.25, string.format("Chopper chase height stays inside 85 to 115 ft (%.2f -> %.2f m)", h0, h1))
			end
		end
		Config.set("cam_height", base_h)
		tick(120)
		Config.set("cam_pitch", math.min(0, base_p + 10))
		tick(100)
		local p1 = world.cam.pitch
		check(p1 > p0 + 6, string.format("%s pitch slider tilts the lens (%.1f -> %.1f deg)", Presets.label(), p0, p1))
		Config.set("cam_pitch", base_p)
		tick(40)
	end

	print("-- rider low pose and side")
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = Config.get("cam_pitch")
	tick(30)
	world.vmodel, world.vtype, world.boat = "carbonrs", "bike", false
	world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
	world.veh_handle = "RIDERLOW_0000001"
	world.boxes = {}
	world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
	world.car.x, world.car.y, world.car.z = 0, 0, 30
	world.speed = 0
	tick(40)
	Presets.apply("b:rider_close")
	tick(90)
	Config.set("cam_height", 0.55)
	Config.set("cam_pitch", 8)
	world.gp_pitch = -5
	tick(120)
	check(Presets.active_key() == "b:rider_close" and world.cam.rendering and world.cam.z - world.car.z < 1.05, string.format("Rider close can sit below eye level (%.2f m)", world.cam.z - world.car.z))
	check(world.cam.pitch > 2.0, string.format("Rider close pitch can look up from the bars (%.1f deg)", world.cam.pitch))
	local mid_x = world.cam.x
	Config.set("cam_side", 0.8)
	tick(90)
	check(world.cam.x > mid_x + 0.35, string.format("Side slider shifts Rider close to the right (%.2f -> %.2f)", mid_x, world.cam.x))
	Config.set("cam_side", 0)
	Config.set("cam_height", 5 / 3.28084)
	Config.set("cam_pitch", -4)
	world.vmodel, world.vtype = "stanier", "car"
	world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
	Presets.reset_to_default()
	tick(40)

	print("-- real motorcycle box: the bike is 0.65 m tall, the rider sits above it")
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = Config.get("cam_pitch")
	tick(30)
	do
		local RIDER_HEAD = 1.9
		world.vmodel, world.vtype, world.boat = "carbonrs", "bike", false
		world.bbox = { -0.40, -1.12, -0.30, 0.40, 1.12, 0.65 }
		world.veh_handle = "REALBIKE_0000001"
		world.rider = true
		world.boxes = {}
		world.lean = 0
		world.speed = 0
		world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
		world.car.x, world.car.y, world.car.z = 0, 0, 30
		local function inside_rider(): boolean
			local c, p = world.cam, world.car
			return math.abs(c.x - p.x) < 0.45 and math.abs(c.y - p.y) < 0.45 and c.z > p.z + 0.25 and c.z < p.z + RIDER_HEAD + 0.05
		end
		local function local_cam(): (number, number, number)
			local fx, fy = world.fwd.x, world.fwd.y
			local fl = math.sqrt(fx * fx + fy * fy)
			fx, fy = fx / fl, fy / fl
			local dx, dy = world.cam.x - world.car.x, world.cam.y - world.car.y
			return dx * fy - dy * fx, dx * fx + dy * fy, world.cam.z - world.car.z
		end
		-- One scene: step runs every tick. Reports the worst jump, height over the head and look swing.
		local function ride(label: string, ticks: number, step: (number) -> ())
			local px, py, pz = local_cam()
			local pp = world.cam.pitch
			local worst, top, pitch_jump, in_rider = 0, -math.huge, 0, 0
			for i = 1, ticks do
				step(i)
				tick()
				local x, y, z = local_cam()
				local d = math.sqrt((x - px) ^ 2 + (y - py) ^ 2 + (z - pz) ^ 2)
				worst = math.max(worst, d)
				top = math.max(top, z)
				pitch_jump = math.max(pitch_jump, math.abs(world.cam.pitch - pp))
				if inside_rider() then
					in_rider += 1
				end
				px, py, pz, pp = x, y, z, world.cam.pitch
			end
			return worst, top, pitch_jump, in_rider
		end
		local function cruise(speed: number)
			return function()
				world.car.x += world.fwd.x * speed / 60
				world.car.y += world.fwd.y * speed / 60
			end
		end
		for _, key in { "b:rider_far", "b:rider_close", "b:scooter", "b:street_chase", "b:cinematic", "b:low_tight", "b:coil_v15" } do
			world.boxes = {}
			world.lean = 0
			world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
			Presets.apply(key)
			tick(150)
			local name = Presets.label()
			local _, _, rest_z = local_cam()
			local scenes = {}
			local function add(label: string, ticks: number, setup: (() -> ())?, step: (number) -> ())
				if setup ~= nil then
					setup()
				end
				local w, t, pj, ir = ride(label, ticks, step)
				table.insert(scenes, { label = label, worst = w, top = t, pitch = pj, rider = ir })
				world.boxes = {}
				world.lean = 0
				world.fwd.z = 0
				tick(30)
			end
			add("straight", 120, nil, cruise(16))
			local heading = 0
			for _, dir in { 1, -1 } do
				add(if dir > 0 then "left lean turn" else "right lean turn", 120, nil, function()
					heading += dir * math.rad(70) / 60
					world.fwd.x, world.fwd.y = -math.sin(heading), math.cos(heading)
					world.lean = -dir * math.rad(30)
					cruise(16)()
				end)
			end
			heading = 0
			world.fwd.x, world.fwd.y = 0, 1
			tick(60)
			add("wall alongside in a turn", 120, nil, function()
				heading += math.rad(50) / 60
				world.fwd.x, world.fwd.y = -math.sin(heading), math.cos(heading)
				world.lean = math.rad(24)
				cruise(14)()
				local c = world.car
				world.boxes = { { c.x + 1.8, c.y - 8, c.z - 1, c.x + 2.1, c.y + 8, c.z + 4 } }
			end)
			heading = 0
			world.fwd.x, world.fwd.y = 0, 1
			tick(60)
			add("traffic close behind", 90, nil, function(i)
				cruise(14)()
				local c = world.car
				local gap = 1.2 + 0.8 * math.sin(i * 0.08)
				world.boxes = { { c.x - 1.0, c.y - 1.12 - gap - 4.6, c.z - 0.5, c.x + 1.0, c.y - 1.12 - gap, c.z + 1.0, "TRAFFIC_BODY_001" } }
			end)
			add("overpass", 160, function()
				local c = world.car
				world.boxes = { { c.x - 30, c.y + 20, c.z + 4.6, c.x + 30, c.y + 44, c.z + 6.0 } }
			end, cruise(16))
			-- Riding on after the span is where the bridge hold used to let go in one frame.
			add("after the overpass", 220, nil, cruise(16))
			add("lamp post beside the lane", 100, function()
				local c = world.car
				world.boxes = { { c.x + 1.4, c.y + 18, c.z - 0.5, c.x + 1.65, c.y + 18.25, c.z + 7.5, "POLE_HANDLE_0001" } }
			end, cruise(16))
			add("sign gantry over the lane", 100, function()
				local c = world.car
				world.boxes = { { c.x - 6, c.y + 18, c.z + 4.4, c.x + 6, c.y + 18.4, c.z + 5.4 } }
			end, cruise(16))
			add("hard braking", 60, nil, function(i)
				cruise(math.max(0, 20 - i * 0.5))()
			end)
			for _, sc in scenes do
				check(sc.worst < 0.30 and sc.pitch < 4.0 and sc.rider == 0 and sc.top < math.max(rest_z, RIDER_HEAD) + 0.6,
					string.format("%s, real motorcycle, %s: no snap or jump over the rider (step %.3f m, pitch jump %.2f deg, top %.2f m, rest %.2f m, in rider %d)",
						name, sc.label, sc.worst, sc.pitch, sc.top, rest_z, sc.rider))
			end
		end
		world.rider = false
		world.boxes = {}
		world.lean = 0
		world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
		world.vmodel, world.vtype = "stanier", "car"
		world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
		world.veh_handle = "VEH_HANDLE_00001"
		Presets.reset_to_default()
		tick(40)
	end

	print("-- live regressions: crashes, a drifting hidden camera, walls and buildings")
	do
		world.vmodel, world.vtype, world.boat = "stanier", "car", false
		world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
		world.veh_handle = "LIVESEDAN_000001"
		world.rider = false
		world.lean = 0
		Config.set("drunk_enabled", false)
		local function wrap(a: number): number
			return ((a + 180) % 360) - 180
		end
		local function face(deg: number)
			local a = math.rad(deg)
			world.fwd.x, world.fwd.y, world.fwd.z = -math.sin(a), math.cos(a), 0
		end
		local function roll(speed: number)
			world.car.x += world.fwd.x * speed / 60
			world.car.y += world.fwd.y * speed / 60
		end
		local function off_car(): number
			return wrap(world.cam.yaw - car_yaw_deg())
		end
		local function fresh(key: string, speed: number)
			world.boxes = {}
			world.gas, world.brake = false, false
			world.look_lr, world.look_ud = 0, 0
			world.axes.RX, world.axes.RY = 0, 0
			face(0)
			world.car.x, world.car.y, world.car.z = 0, 0, 30
			world.gp_yaw = 0
			world.gp_pitch = -5
			world.speed = speed
			-- A look left by the last preset must not carry into this one.
			press(0x72)
			tick(24)
			press(0x72)
			tick(36)
			Presets.reset_to_default()
			tick(5)
			Presets.apply(key)
			for _ = 1, 120 do
				roll(speed)
				tick()
			end
		end
		-- Lens position against the car, so driving itself never counts as a jump.
		local function rel(): (number, number, number)
			return world.cam.x - world.car.x, world.cam.y - world.car.y, world.cam.z - world.car.z
		end
		local function watch(ticks: number, step: ((number) -> ())?): (number, number, number)
			local px, py, pz = rel()
			local pyaw = world.cam.yaw
			local worst, yaw_worst, off_worst = 0, 0, 0
			for i = 1, ticks do
				if step ~= nil then
					step(i)
				end
				tick()
				local x, y, z = rel()
				worst = math.max(worst, math.sqrt((x - px) ^ 2 + (y - py) ^ 2 + (z - pz) ^ 2))
				yaw_worst = math.max(yaw_worst, math.abs(wrap(world.cam.yaw - pyaw)))
				off_worst = math.max(off_worst, math.abs(off_car()))
				px, py, pz, pyaw = x, y, z, world.cam.yaw
			end
			return worst, yaw_worst, off_worst
		end

		local chase = { "b:street_chase", "b:cinematic", "b:low_tight", "b:coil_v15", "b:rider_far", "b:rider_close" }
		for _, input in { "controller", "mkb" } do
			Config.set("cam_input", input)
			for _, key in chase do
				-- The car turns around while the hidden camera stays on its old heading. A crash
				-- then shakes that camera. Nobody touched the stick or the mouse.
				fresh(key, 14)
				local name = Presets.label() .. ", " .. input
				for i = 1, 150 do
					face(math.min(180, i * 1.4))
					roll(14)
					tick()
				end
				for _ = 1, 60 do
					roll(14)
					tick()
				end
				local _, shake_yaw, shake_off = watch(90, function(i)
					world.gas = i % 30 < 15
					roll(14)
					if i % 12 < 4 then
						world.gp_yaw += if i % 2 == 0 then 1.6 else -1.2
						world.gp_pitch += if i % 2 == 0 then 0.9 else -0.7
					end
				end)
				world.gas = false
				check(shake_yaw < 2 and shake_off < 8, string.format("%s: a shaken hidden camera never moves the shot (step %.1f deg, %.1f deg off the car)", name, shake_yaw, shake_off))

				-- Hit something head on: the car bounces back for a second and a half, no reverse held.
				local _, bounce_yaw, bounce_off = watch(90, function(i)
					roll(-5)
					world.gp_yaw += if i < 8 then 9 else 0
				end)
				check(bounce_yaw < 2 and bounce_off < 10, string.format("%s: a crash rebound stays behind the car (step %.1f deg, %.1f deg off)", name, bounce_yaw, bounce_off))
				local _, roll_yaw, roll_off = watch(180, function()
					roll(-4)
				end)
				check(roll_yaw < 2 and roll_off < 10, string.format("%s: rolling back with nothing held keeps the chase shot (step %.1f deg, %.1f deg off)", name, roll_yaw, roll_off))

				-- A real look still works after all of that, and starts from the shot on screen.
				local before = off_car()
				mouse_look(3)
				roll(8)
				tick()
				check(math.abs(wrap(off_car() - before)) < 8, string.format("%s: the first mouse move starts from the shot on screen (%.1f deg)", name, wrap(off_car() - before)))
				for _ = 1, 20 do
					mouse_look(3)
					roll(8)
					tick()
				end
				check(math.abs(wrap(off_car() - before)) > 45, string.format("%s: and the mouse still turns the shot (%.0f deg)", name, wrap(off_car() - before)))
			end
		end
		Config.set("cam_input", "controller")

		-- A wall that turns up behind the car pulls the lens in quickly, never in one frame.
		for _, key in chase do
			for _, speed in { 0, 6, 20 } do
				fresh(key, speed)
				local name = string.format("%s at %d m/s", Presets.label(), speed)
				local gap = math.max(2.9, (world.car.y - world.cam.y) * 0.5)
				local function behind()
					local c = world.car
					world.boxes = { { c.x - 30, c.y - gap - 0.3, c.z - 5, c.x + 30, c.y - gap, c.z + 60 } }
				end
				local pull = watch(45, function()
					roll(speed)
					behind()
				end)
				check(pull < 0.55, string.format("%s: a wall pulls the lens in without a jump (%.2f m step)", name, pull))
				check(cam_clear() and car_in_frame(), string.format("%s: and it ends up in front of that wall (%s)", name, cam_report()))
				local out = watch(120, function()
					roll(speed)
					world.boxes = {}
				end)
				check(out < 0.35, string.format("%s: and it eases back out (%.2f m step)", name, out))
				-- Buildings with gaps between them slide past the boom.
				local pass = watch(150, function(i)
					roll(speed)
					if i % 24 < 12 then
						behind()
					else
						world.boxes = {}
					end
				end)
				check(pass < 0.55, string.format("%s: gaps between walls never snap the lens (%.2f m step)", name, pass))
				world.boxes = {}
			end
		end

		-- Chopper chase in a city.
		local function sight_blocked(): boolean
			local c, p = world.cam, world.car
			for _, b in world.boxes do
				if segment_box(p.x, p.y, p.z + 1.6, c.x, c.y, c.z, b) ~= nil then
					return true
				end
			end
			return false
		end
		local function reach(): number
			local x, y, z = rel()
			return math.sqrt(x * x + y * y + z * z)
		end
		for _, side in { 1, -1 } do
			for _, speed in { 10, 20, 32 } do
				fresh("b:chopper_chase", speed)
				local name = string.format("Chopper chase, buildings on the %s, %d m/s", if side > 0 then "right" else "left", speed)
				local open, open_up = reach(), world.cam.z - world.car.z
				local c = world.car
				local y0 = c.y + 40
				-- Both sides are solid, so the only way through is the zoom.
				local town = {
					{ math.min(9 * side, 40 * side), y0, c.z - 2, math.max(9 * side, 40 * side), y0 + 200, c.z + 45 },
					{ math.min(-9 * side, -40 * side), y0, c.z - 2, math.max(-9 * side, -40 * side), y0 + 200, c.z + 45 },
				}
				world.boxes = town
				local inside, hidden, out, closest, seen = 0, 0, 0, math.huge, 0
				local ticks = math.ceil((40 + 200 + 30) / speed * 60)
				local step, yaw_step = watch(ticks, function()
					if world.car.y > y0 + 5 then
						seen += 1
						closest = math.min(closest, reach())
						if not cam_clear() then
							inside += 1
						end
						if sight_blocked() then
							hidden += 1
						end
						if not car_in_frame(0.02) then
							out += 1
						end
					end
					roll(speed)
				end)
				check(inside == 0, string.format("%s: the lens is never inside a building (%d of %d ticks)", name, inside, seen))
				check(hidden <= seen * 0.03, string.format("%s: buildings do not hide the car (%d of %d ticks)", name, hidden, seen))
				check(closest < open * 0.75, string.format("%s: it zooms in toward the car (%.1f m, open %.1f m)", name, closest, open))
				check(out == 0, string.format("%s: the car stays in frame (%d of %d ticks)", name, out, seen))
				check(step < 1.15 and yaw_step < 3, string.format("%s: the zoom is smooth (%.2f m step, %.1f deg step)", name, step, yaw_step))
				local back = watch(300, function()
					roll(speed)
				end)
				check(math.abs(reach() - open) < 2.5 and math.abs(world.cam.z - world.car.z - open_up) < 0.5,
					string.format("%s: it eases back to its height once they are passed (%.1f m, was %.1f m)", name, reach(), open))
				check(back < 1.0, string.format("%s: and that climb is smooth (%.2f m step)", name, back))
			end
		end
		-- Buildings on the right only. The heli cuts to the mirrored left side and stays high.
		for _, collision in { true, false } do
			fresh("b:chopper_chase", 18)
			Config.set("cam_collision", collision)
			tick(20)
			local open_up = world.cam.z - world.car.z
			local c = world.car
			local y0 = c.y + 36
			local town = {}
			for i = 0, 4 do
				table.insert(town, { 8, y0 + i * 32, c.z - 2, 42, y0 + i * 32 + 24, c.z + 48 })
			end
			world.boxes = town
			local inside, seen, left, high = 0, 0, 0, 0
			local ticks = math.ceil((36 + 170) / 18 * 60)
			watch(ticks, function()
				if world.car.y > y0 + 4 then
					seen += 1
					if not cam_clear() then
						inside += 1
					end
					if world.cam.x < world.car.x - 4 then
						left += 1
					end
					if world.cam.z - world.car.z > 20 then
						high += 1
					end
				end
				roll(18)
			end)
			local tag = if collision then "collision on" else "collision off"
			check(inside == 0, string.format("Chopper chase, buildings on the right, %s: the lens stays out of the buildings (%d of %d ticks)", tag, inside, seen))
			check(left > seen * 0.7, string.format("Chopper chase, buildings on the right, %s: it cuts to the left side (%d of %d ticks)", tag, left, seen))
			check(high > seen * 0.7, string.format("Chopper chase, buildings on the right, %s: it stays high after the cut (%d of %d ticks, was %.1f m)", tag, high, seen, open_up))
			world.boxes = {}
			Config.reset("cam_collision")
			watch(180, function()
				roll(18)
			end)
			check(world.cam.x > world.car.x + 4, string.format("Chopper chase, %s: a clear right side brings the heli back (cam x %.1f, car x %.1f)", tag, world.cam.x, world.car.x))
		end

		-- Real frames are never even. The car then covers a little more or less road each tick,
		-- and a lens placed from that raw speed shakes the car while look-behind is held.
		;(function()
			local seed = 11
			local function uneven(speed: number)
				seed = (seed * 16807) % 2147483647
				roll(speed * (1 + 0.15 * (seed / 2147483647 * 2 - 1)))
			end
			for _, key in { "b:fly_drone", "b:fly_drone_dyn", "b:chopper_chase", "b:street_chase", "b:cinematic", "b:low_tight", "b:coil_v15", "b:rider_far", "b:rider_close" } do
				for _, speed in { 12, 28 } do
					fresh(key, speed)
					watch(120, function()
						uneven(speed)
					end)
					local name = string.format("%s at %d m/s", Presets.label(), speed)
					local before = { rel() }
					world.pads.RS = true
					for _ = 1, 6 do
						uneven(speed)
						tick()
					end
					local flipped = { rel() }
					local step, yaw_step = watch(180, function()
						uneven(speed)
					end)
					check(step < 0.08 and yaw_step < 0.25, string.format("%s: look-behind holds the car still on uneven frames (%.3f m, %.2f deg a frame)", name, step, yaw_step))
					check(before[2] * flipped[2] < 0, string.format("%s: and it is the rear view (%.1f m, then %.1f m)", name, before[2], flipped[2]))
					world.pads.RS = nil
					for _ = 1, 4 do
						uneven(speed)
						tick()
					end
					local after = { rel() }
					local off = math.sqrt((after[1] - before[1]) ^ 2 + (after[2] - before[2]) ^ 2 + (after[3] - before[3]) ^ 2)
					check(off < 1.6, string.format("%s: letting go gives the same shot back (%.2f m off)", name, off))
				end
			end
		end)()

		-- Crash shot: the heli stays put, the lens zooms in and tilts, and the game slows down.
		;(function()
			local CHOPPER = "b:chopper_chase"
			local function calm(key: string, speed: number)
				world.engine_health = 1.0
				world.lean = 0
				world.time_scale = 1
				fresh(key, speed)
				tick(200)
				world.time_writes = 0
			end
			local function lens_off(): number
				local x, y, z = rel()
				local _, sx, sy = car_in_frame(0.02)
				return if x * x + y * y + z * z > 0 then math.max(math.abs(sx - 0.5), math.abs(sy - 0.5)) else 1
			end

			for _, case in { "engine", "hit", "roll" } do
				calm(CHOPPER, 25)
				local rx, ry, rz = rel()
				local rest_fov, rest_roll = world.cam.fov, world.cam.roll or 0
				check(world.time_scale == 1, case .. ": a calm drive runs at normal speed")
				local slowest, tightest, tilt, moved, off, last_slow = 1, 999, 0, 0, 0, 0
				local step_fov, was_fov = 0, world.cam.fov
				for i = 1, 420 do
					if case == "engine" and i == 2 then
						world.engine_health = 0.52
					elseif case == "hit" and i == 2 then
						world.speed = 6
					elseif case == "roll" then
						world.lean = if i < 100 then i / 100 * 2 * math.pi else 0
					end
					roll(world.speed)
					tick()
					local x, y, z = rel()
					moved = math.max(moved, math.sqrt((x - rx) ^ 2 + (y - ry) ^ 2 + (z - rz) ^ 2))
					slowest = math.min(slowest, world.time_scale)
					tightest = math.min(tightest, world.cam.fov)
					tilt = math.max(tilt, math.abs((world.cam.roll or 0) - rest_roll))
					step_fov = math.max(step_fov, math.abs(world.cam.fov - was_fov))
					was_fov = world.cam.fov
					if world.time_scale < 0.5 then
						off = math.max(off, if i > 60 then lens_off() else 0)
					end
					if world.time_scale < 1 then
						last_slow = i
					end
				end
				check(slowest < 0.4 and slowest > 0.3, string.format("Chopper chase, %s: slow motion comes in (%.2fx)", case, slowest))
				check(last_slow < 330 and world.time_scale == 1, string.format("Chopper chase, %s: normal speed is back after %.1f s", case, last_slow / 60))
				check(tightest < rest_fov * 0.5, string.format("Chopper chase, %s: the lens zooms in (%.1f, was %.1f)", case, tightest, rest_fov))
				check(moved < 6, string.format("Chopper chase, %s: the heli keeps its place (%.1f m)", case, moved))
				check(tilt > 3 and tilt < 8, string.format("Chopper chase, %s: with a slight tilt (%.1f deg)", case, tilt))
				check(off < 0.2, string.format("Chopper chase, %s: the car sits near the middle of the shot (%.2f)", case, off))
				check(step_fov < 6, string.format("Chopper chase, %s: the zoom never snaps (%.1f deg step)", case, step_fov))
				check(math.abs(world.cam.fov - rest_fov) < 4, string.format("Chopper chase, %s: the lens eases back out (%.1f, was %.1f)", case, world.cam.fov, rest_fov))
			end

			-- Ordinary driving stays at normal speed.
			calm(CHOPPER, 35)
			for _ = 1, 170 do
				world.speed = math.max(0, world.speed - 12 / 60)
				roll(world.speed)
				tick()
			end
			check(world.time_writes == 0, "full braking is not a crash")
			calm(CHOPPER, 20)
			world.engine_health = 0.60
			tick(400)
			world.time_writes = 0
			for _ = 1, 12 do
				world.engine_health -= 0.016
				tick(10)
			end
			check(world.time_writes == 0, "bullets chipping at a damaged engine do not slow the game")

			-- A car that never stops rolling still gets normal speed back.
			calm(CHOPPER, 25)
			world.lean = math.rad(170)
			tick(330)
			check(world.time_scale == 1, string.format("an endless roll still ends the slow motion (%.2fx)", world.time_scale))

			-- Whatever takes the shot away gives normal speed back.
			local function slowed(): boolean
				calm(CHOPPER, 25)
				world.speed = 5
				tick(30)
				return world.time_scale < 0.5
			end
			check(slowed(), "a hit slows the game before each hand-back check")
			world.in_vehicle = false
			tick(3)
			check(world.time_scale == 1, "leaving the car gives normal speed back")
			world.in_vehicle = true
			tick(5)
			slowed()
			world.cutscene = true
			tick(2)
			check(world.time_scale == 1, "a cutscene gives normal speed back")
			world.cutscene = false
			tick(120)
			slowed()
			world.phone_ui = true
			tick(2)
			check(world.time_scale == 1, "taking out the phone gives normal speed back")
			world.phone_ui = false
			tick(240)
			slowed()
			Presets.apply("b:cinematic")
			tick(2)
			check(world.time_scale == 1, "switching the preset gives normal speed back")
			slowed()
			world.tick_dead = true
			tick(2)
			check(world.time_scale == 1, "a stopped CineCam tick cannot leave the game slowed")
			world.tick_dead = nil
			tick(5)
			slowed()
			unload_fn("reload")
			check(world.time_scale == 1, "a script reload gives normal speed back")

			-- Slow motion that belongs to the game stays with the game.
			calm(CHOPPER, 25)
			world.time_scale = 0.6
			world.speed = 5
			tick(60)
			check(world.time_scale == 0.6 and world.time_writes == 0, "a mission's own slow motion is left alone")
			slowed()
			world.time_scale = 0.2
			tick(200)
			check(world.time_scale == 0.2, string.format("and one that starts during a crash is never written over (%.2fx)", world.time_scale))
			world.time_scale = 1

			-- Effects at zero keeps the zoom only. No other preset touches the clock.
			calm(CHOPPER, 25)
			Config.set("fx_strength", 0)
			local rest_fov = world.cam.fov
			world.speed = 5
			tick(45)
			check(world.time_writes == 0 and world.cam.fov < rest_fov * 0.6, "Effects strength at zero turns the slow motion off and keeps the zoom")
			for _, key in { "b:cinematic", "b:street_chase", "b:rider_far", "b:fly_drone", "b:fly_drone_dyn" } do
				calm(key, 25)
				world.speed = 5
				world.engine_health = 0.3
				world.lean = math.rad(170)
				tick(60)
				check(world.time_writes == 0, Presets.label() .. " leaves the game speed alone in a crash")
			end
			world.engine_health = 1.0
			world.lean = 0
			world.time_scale = 1
		end)()

		world.boxes = {}
		world.speed = 0
		face(0)
		world.car.x, world.car.y, world.car.z = 0, 0, 30
		world.gp_yaw = 0
		world.veh_handle = "VEH_HANDLE_00001"
		Config.reset("cam_input")
		Config.reset("cam_autocenter")
		Presets.reset_to_default()
		tick(60)
	end

	print("-- per-frame cost: native calls and probes per preset")
	do
		world.vmodel, world.vtype, world.boat = "stanier", "car", false
		world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
		world.veh_handle = "COSTSEDAN_000001"
		world.boxes = {}
		world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
		world.car.x, world.car.y, world.car.z = 0, 0, 30
		world.speed = 18
		local per_tick = {}
		local counts_hd = 0
		for _, key in { "b:cinematic", "b:street_chase", "b:fly_drone", "b:fly_drone_dyn", "b:chopper_chase" } do
			Presets.apply(key)
			for _ = 1, 120 do
				world.car.y += 18 / 60
				tick()
			end
			world.native_counts = {}
			local N = 300
			for _ = 1, N do
				world.car.y += 18 / 60
				tick()
			end
			local counts = world.native_counts
			world.native_counts = nil
			if key == "b:chopper_chase" then
				counts_hd = counts["STREAMING::SET_HD_AREA"] or 0
			end
			local total, rows = 0, {}
			for name, n in counts do
				total += n
				table.insert(rows, { name = name, n = n })
			end
			table.sort(rows, function(a, b)
				return a.n > b.n
			end)
			local top = {}
			for i = 1, math.min(10, #rows) do
				table.insert(top, string.format("%s %.1f", rows[i].name, rows[i].n / N))
			end
			per_tick[key] = { total = total / N, probes = (counts["SHAPETEST::START_SHAPE_TEST_LOS_PROBE"] or 0) / N, streaming = 0 }
			for name, n in counts do
				if string.find(name, "STREAMING::", 1, true) then
					per_tick[key].streaming += n / N
				end
			end
			print(string.format("COST %s: %.1f natives/tick, %.1f probes/tick, %.1f streaming/LOD/tick | %s", Presets.label(), total / N, per_tick[key].probes, per_tick[key].streaming, table.concat(top, ", ")))
		end
		local chase = per_tick["b:cinematic"]
		local chopper = per_tick["b:chopper_chase"]
		check(chase.streaming == 0 and per_tick["b:street_chase"].streaming == 0,
			string.format("close shots leave streaming to the game (%.1f and %.1f streaming/LOD calls per frame)", chase.streaming, per_tick["b:street_chase"].streaming))
		for _, key in { "b:fly_drone", "b:fly_drone_dyn", "b:chopper_chase" } do
			local d = per_tick[key]
			check(d.total < chase.total * 1.6 and d.probes < chase.probes * 1.6 and d.streaming == 0,
				string.format("%s costs about what a chase shot costs per frame (%.1f vs %.1f natives, %.1f vs %.1f probes, %.1f streaming)",
					key, d.total, chase.total, d.probes, chase.probes, d.streaming))
		end
		check((counts_hd or 0) == 0, string.format("Chopper chase leaves the HD area to the game (%.2f per tick)", (counts_hd or 0) / 300))
		check(chopper.streaming == 0, string.format("Chopper chase leaves streaming to the game (%.1f streaming/LOD calls per frame)", chopper.streaming))
		world.speed = 0
		Presets.reset_to_default()
		tick(40)
	end

	print("-- drones under real bridges")
	world.gp_yaw = car_yaw_deg()
	world.gp_pitch = Config.get("cam_pitch")
	tick(30)
	do
		local rides = {
			{ name = "sedan", model = "stanier", vtype = "car", box = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }, rider = false },
			{ name = "motorcycle", model = "carbonrs", vtype = "bike", box = { -0.40, -1.12, -0.30, 0.40, 1.12, 0.65 }, rider = true },
		}
		local function spans(kind: string, c)
			local function deck(y0: number, y1: number, under: number)
				return { c.x - 40, c.y + y0, c.z + under, c.x + 40, c.y + y1, c.z + under + 1.2 }
			end
			if kind == "high overpass" then
				return { deck(40, 58, 6.5) }
			elseif kind == "normal overpass" then
				return { deck(40, 58, 4.8) }
			elseif kind == "low overpass" then
				return { deck(40, 56, 3.6) }
			elseif kind == "two spans with a gap" then
				return { deck(40, 54, 4.8), deck(64, 78, 4.8) }
			end
			-- Deck on pillars beside the lanes.
			return {
				deck(40, 58, 4.8),
				{ c.x - 7.5, c.y + 46, c.z - 1, c.x - 6.5, c.y + 52, c.z + 4.8 },
				{ c.x + 6.5, c.y + 46, c.z - 1, c.x + 7.5, c.y + 52, c.z + 4.8 },
			}
		end
		local function local_cam(): (number, number, number)
			local dx, dy = world.cam.x - world.car.x, world.cam.y - world.car.y
			return dx, dy, world.cam.z - world.car.z
		end
		for ri, ride in rides do
			world.vmodel, world.vtype, world.boat = ride.model, ride.vtype, false
			world.bbox = ride.box
			world.rider = ride.rider
			world.veh_handle = string.format("DRONEBRIDGE%05d", ri)
			for _, key in { "b:fly_drone", "b:fly_drone_dyn" } do
				for _, kind in { "high overpass", "normal overpass", "low overpass", "two spans with a gap", "overpass on pillars" } do
					world.boxes = {}
					table.clear(world.decks)
					world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
					world.car.x, world.car.y, world.car.z = 0, 0, 30
					world.speed = 18
					Presets.apply(key)
					for i = 1, 150 do
						world.car.y += 18 / 60
						tick()
						-- A motorcycle comes up on its own rider look first.
						if i == 20 and Presets.active_key() ~= key then
							Presets.apply(key)
						end
					end
					world.boxes = spans(kind, world.car)
					-- A ground query from above a deck lands on its top, as it does in the game.
					for _, b in world.boxes do
						if b[4] - b[1] > 20 then
							table.insert(world.decks, { b[1], b[2], b[4], b[5], b[6] })
						end
					end
					local px, py, pz = local_cam()
					local pp, pyaw = world.cam.pitch, world.cam.yaw
					local open_back, open_fov = -py, world.cam.fov
					local step, pitch_jump, yaw_jump, out, inside, low = 0, 0, 0, 0, 0, math.huge
					local first = world.boxes[1]
					local under_y0, under_y1 = first[2] + 6, first[5] - 2
					local under_n, drone_n, worst_under = 0, 0, ""
					for _ = 1, 360 do
						world.car.y += 18 / 60
						tick()
						local x, y, z = local_cam()
						if world.car.y > under_y0 and world.car.y < under_y1 then
							under_n += 1
							local back = -y
							local under_deck = world.cam.z < first[3] - 0.25
							local band = if key == "b:fly_drone_dyn" then 1.0 else 0.0
							if math.abs(back - open_back) < 1.6 + band * 1.2 and math.abs(world.cam.fov - open_fov) < 4.0 + band * 2.0 and under_deck then
								drone_n += 1
							elseif worst_under == "" then
								worst_under = string.format("back %.2f (open %.2f), fov %.1f (open %.1f), up %.2f, deck at %.2f",
									back, open_back, world.cam.fov, open_fov, z, first[3] - world.car.z)
							end
						end
						step = math.max(step, math.sqrt((x - px) ^ 2 + (y - py) ^ 2 + (z - pz) ^ 2))
						pitch_jump = math.max(pitch_jump, math.abs(world.cam.pitch - pp))
						yaw_jump = math.max(yaw_jump, math.abs(((world.cam.yaw - pyaw + 180) % 360) - 180))
						if not car_in_frame(0.02) then
							out += 1
						end
						if not cam_clear() then
							inside += 1
						end
						low = math.min(low, z)
						px, py, pz, pp, pyaw = x, y, z, world.cam.pitch, world.cam.yaw
					end
					check(step < 0.35 and pitch_jump < 3.0 and yaw_jump < 3.0 and out == 0 and inside == 0 and low > 0.9,
						string.format("%s on %s, %s: smooth under the bridge (step %.3f m, pitch jump %.2f, yaw jump %.2f deg, out of frame %d, inside %d, lowest %.2f m)",
							Presets.label(), ride.name, kind, step, pitch_jump, yaw_jump, out, inside, low))
					check(under_n > 0 and drone_n >= under_n * 0.9,
						string.format("%s on %s, %s: keeps the drone distance and lens under the deck (%d of %d ticks, first miss: %s)",
							Presets.label(), ride.name, kind, drone_n, under_n, worst_under))
					for _ = 1, 300 do
						world.car.y += 18 / 60
						tick()
					end
					local back_up = if ride.rider then 1.7 else 1.9
					check(world.cam.z - world.car.z > back_up and world.car.y - world.cam.y > 4.5,
						string.format("%s on %s, %s: back to the drone after the span (%.2f m up, %.2f m back)",
							Presets.label(), ride.name, kind, world.cam.z - world.car.z, world.car.y - world.cam.y))
				end
			end
		end
		world.rider = false
		world.boxes = {}
		table.clear(world.decks)
		world.speed = 0
		world.vmodel, world.vtype = "stanier", "car"
		world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
		world.veh_handle = "VEH_HANDLE_00001"
		world.car.x, world.car.y, world.car.z = 0, 0, 30
		Presets.reset_to_default()
		tick(40)
	end

	;(function()
		print("-- 0.9.2 look echo, shop probe and scene yield logs")
		local function yaw_offset(): number
			return ((world.cam.yaw - car_yaw_deg() + 180) % 360) - 180
		end
		Presets_.apply("b:cinematic")
		world.fwd.x, world.fwd.y = 0, 1
		world.gp_echo = false
		world.gp_yaw = car_yaw_deg()
		world.gp_pitch = Config.get("cam_pitch")
		world.look_lr, world.look_ud = 0, 0
		world.axes.RX, world.axes.RY = 0, 0
		tick(80)
		check(world.cam.rendering, "CineCam is rendering for the echo look check")
		world.gp_echo = true
		tick(8)
		local still_from = yaw_offset()
		for _ = 1, 24 do
			world.car.y += 10 / 60
			tick()
		end
		check(math.abs(yaw_offset() - still_from) < 6, string.format("echoed gameplay getters do not copy the script camera as look (%.1f deg)", yaw_offset() - still_from))
		local stick_from = yaw_offset()
		for _ = 1, 20 do
			world.axes.RX = 0.85
			world.car.y += 10 / 60
			tick()
		end
		world.axes.RX = 0
		tick(6)
		check(math.abs(yaw_offset() - stick_from) > 12, string.format("when gameplay getters echo the script camera, the stick still looks (%.0f deg)", yaw_offset() - stick_from))
		check(yaw_offset() < stick_from, "and pushing right turns the view right")
		local mouse_from, pitch_from = yaw_offset(), world.cam.pitch
		for _ = 1, 20 do
			world.look_lr, world.look_ud = 0.6, -0.4
			world.car.y += 10 / 60
			tick()
		end
		world.look_lr, world.look_ud = 0, 0
		tick(6)
		check(yaw_offset() < mouse_from - 10, string.format("the mouse turns the view right there too (%.0f deg)", yaw_offset() - mouse_from))
		check(world.cam.pitch > pitch_from + 2, string.format("and mouse up looks up (%.1f -> %.1f deg)", pitch_from, world.cam.pitch))
		world.gp_echo = false
		world.gp_yaw = car_yaw_deg()
		tick(20)

		world.speed = 0.2
		tick(4)
		local probes = 0
		for _, line in world.logs do
			if string.find(line, "cinecam: shop probe", 1, true) then
				probes += 1
			end
		end
		world.speed = 0.35
		tick(4)
		world.speed = 0.1
		tick(4)
		local probes_after = 0
		for _, line in world.logs do
			if string.find(line, "cinecam: shop probe", 1, true) then
				probes_after += 1
			end
		end
		check(probes_after == probes, string.format("shop probe stays quiet while only speed ticks (%d -> %d)", probes, probes_after))
		world.speed = 12
		tick(10)

		local yields = 0
		for _, line in world.logs do
			if string.find(line, "cinecam: scene yield (cutscene)", 1, true) then
				yields += 1
			end
		end
		world.cutscene = true
		tick(2)
		world.cutscene = false
		tick(90)
		local yields_after = 0
		for _, line in world.logs do
			if string.find(line, "cinecam: scene yield (cutscene)", 1, true) then
				yields_after += 1
			end
		end
		check(yields_after == yields + 1, string.format("a cutscene logs one scene yield (%d -> %d)", yields, yields_after))
		check(world.cam.rendering, "CineCam comes back after the logged cutscene")
	end)()

	print("-- about page")
	require("cinecam_menu").open("about")
	tick(2)
	local about_text = ""
	for s in draws.strings do
		about_text ..= s .. "\n"
	end
	check(draws.strings["HungryBamba"] == true, "About credits HungryBamba")
	check(string.find(about_text, "@etaif725 on GitHub", 1, true) ~= nil, "About shows the GitHub handle")
	check(string.find(about_text, "VISE by letilav0", 1, true) ~= nil, "About credits VISE")
	check(string.find(about_text, "skuza", 1, true) == nil, "About does not credit skuza")
	check(string.find(about_text, "PEVsufferer", 1, true) ~= nil, "About says ViceCam was created by PEVsufferer")
	check(string.find(about_text, "controller", 1, true) ~= nil, "About says CineCam is controller-first")
	check(string.find(about_text, "MKB", 1, true) ~= nil, "About says MKB support may be lacking for the time being")
	check(string.find(about_text, "planned for", 1, true) ~= nil and string.find(about_text, "the future", 1, true) ~= nil, "About says better MKB support is planned for the future")
	;(function()
		print("-- chopper traffic stays solid")
		local npc = "NPC_CAR_00000001"
		local function park_npc()
			world.npcs = { { h = npc, x = world.car.x + 3.0, y = world.car.y + 6.0, z = world.car.z } }
			world.entity_types[npc] = 2
		end
		local function ghosted(): boolean
			return world.ghosts[npc] == true
		end
		world.boxes = {}
		world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
		world.car.x, world.car.y = 0, 0
		world.speed = 14
		Presets.apply("b:chopper_chase")
		tick(120)
		park_npc()
		tick(20)
		check(world.cam.rendering, "Chopper chase is rendering for the traffic check")
		check(not ghosted(), "open-road Chopper chase keeps collision with a nearby NPC car")
		check(world.load_collision[world.veh_handle] ~= true, "Chopper chase leaves collision loading to the game")
		check(world.coll_car < 0, string.format("Chopper chase leaves collision requests to the game (%d)", world.coll_car))

		local overpass = { world.car.x - 30, world.car.y - 16, world.car.z + 4.0, world.car.x + 30, world.car.y + 16, world.car.z + 5.6 }
		world.boxes = { overpass }
		tick(90)
		park_npc()
		tick(8)
		check(world.cam.z > world.car.z + 20, string.format("the heli stays high while traffic passes under the deck (%.1f m up)", world.cam.z - world.car.z))
		check(not ghosted(), "under a bridge Chopper chase keeps traffic solid")

		world.boxes = {}
		tick(50)
		park_npc()
		tick(8)
		check(not ghosted(), "and so does leaving the bridge")

		Config.set("cam_collision", false)
		world.boxes = {
			{ 4, world.car.y - 30, world.car.z - 2, 10, world.car.y + 30, world.car.z + 40 },
			{ -10, world.car.y - 30, world.car.z - 2, -4, world.car.y + 30, world.car.z + 40 },
		}
		tick(50)
		park_npc()
		tick(8)
		check(not ghosted(), "a car hidden between buildings on Chopper chase keeps traffic solid")
		world.boxes = {}
		Config.reset("cam_collision")
		tick(80)
		park_npc()
		tick(8)
		check(not ghosted(), "a clear Chopper chase view keeps traffic collision after the buildings")

		world.boxes = {
			{ 8, world.car.y - 20, world.car.z - 2, 42, world.car.y + 40, world.car.z + 48 },
		}
		tick(90)
		park_npc()
		tick(8)
		check(world.cam.x < world.car.x - 4, string.format("a building on the right cuts Chopper chase to the left (cam x %.1f)", world.cam.x))
		check(not ghosted(), "a mirrored Chopper chase view that still shows the car keeps traffic collision")
		world.boxes = {}
		tick(80)

		Presets.apply("b:street_chase")
		tick(80)
		world.boxes = { overpass }
		tick(60)
		park_npc()
		tick(8)
		check(not ghosted(), "Street chase never ghosts NPC cars under a bridge")
		world.boxes = {}
		Presets.apply("b:fly_drone")
		tick(80)
		world.boxes = { { world.car.x - 30, world.car.y - 16, world.car.z + 4.0, world.car.x + 30, world.car.y + 16, world.car.z + 5.6 } }
		tick(80)
		park_npc()
		tick(8)
		check(not ghosted(), "Flying drone never ghosts NPC cars under a bridge")
		world.boxes = {}
		world.npcs = {}
		Presets.apply("b:cinematic")
		tick(40)
	end)()

	check(draws.strings["V2.1.1"] == true, "About keeps the V2.1.1 header version")
	require("cinecam_menu").close()

	print("-- language")
	;(function()
		local I18n = require("cinecam_i18n")
		local Hud = require("cinecam_hud")
		local Menu = require("cinecam_menu")
		Config.set("ui_lang", "en")
		check(I18n.lang() == "en" and I18n.t("tab.camera") == "Camera", "English is the default menu language")
		check(I18n.t("preset.cinematic") == "Cinematic chase", "English keeps the Cinematic chase preset name")

		local en = I18n.table("en")
		for _, code in I18n.LANGS do
			if code ~= "en" then
				local other = I18n.table(code)
				local missing = 0
				for key in en do
					if type(other[key]) ~= "string" then
						missing += 1
					end
				end
				check(missing == 0, code .. " has every English UI key")
				check(other["tab.camera"] ~= en["tab.camera"], code .. " translates the Camera tab")
			end
		end

		local ru = I18n.table("ru")
		local held = ru["tab.camera"]
		ru["tab.camera"] = nil
		Config.set("ui_lang", "ru")
		check(I18n.t("tab.camera") == "Camera", "a missing Russian key falls back to English")
		ru["tab.camera"] = held

		I18n.set_lang("zz")
		check(I18n.lang() == "en" and I18n.t("tab.more") == "More", "an unsupported language code falls back to English")
		check(Config.snapshot().ui_lang == nil, "a camera preset snapshot leaves ui_lang out")

		Menu.open("more")
		tick(2)
		check(draws.strings["Language"] == true and draws.strings["English"] == true, "More shows the Language row in English")
		press(0x27)
		check(Config.get("ui_lang") == "es", "Right on Language cycles to Spanish")
		tick()
		check(draws.strings["Cámara"] == true and draws.strings["Idioma"] == true, "F2 tabs and the Language row switch to Spanish")
		check(draws.strings["Español"] == true, "the Language value uses the native Spanish name")
		tick(40)
		check(world.storage["ui_lang"] == "es", "the Language picker saves ui_lang")

		Config.set("ui_lang", "ru")
		tick(20)
		check(world.menu_json ~= nil and string.find(world.menu_json, "Язык: Русский", 1, true) ~= nil, "VISE Menu Language row refreshes in Russian")

		Config.set("ui_lang", "es")
		Presets.apply("b:cinematic")
		check(Presets.label() == "Persecución cinematográfica", "built-in preset names translate")
		if not Presets.slots_full() then
			local user_name = "Mi vista"
			local ok_user = Presets.save_new(user_name)
			check(ok_user and Presets.active_name() == user_name, "a user preset keeps the saved name")
			Config.set("ui_lang", "ru")
			check(Presets.active_name() == user_name and Presets.label() == user_name, "user preset names stay as saved after a language change")
			local long = string.rep("я", 40)
			local ok_long, _ = Presets.save_new(long)
			local saved = Presets.active_name() or ""
			local chars, i = 0, 1
			while i <= #saved do
				local b = string.byte(saved, i)
				i += if b >= 240 then 4 elseif b >= 224 then 3 elseif b >= 192 then 2 else 1
				chars += 1
			end
			check(ok_long and chars == 32, string.format("preset names cap at 32 characters (%d)", chars))
		end

		check(Hud.covers("Русский Камера") and Hud.covers("Українська Камера"), "kit glyphs cover Russian and Ukrainian")
		check(Hud.covers("¿Cámara áéíóúñ¡") and Hud.covers("Français âêîôûù"), "kit glyphs cover Spanish and French accents")
		check(Hud.covers("Deutsch ßÄÖÜ") and Hud.covers("Português ãõâê"), "kit glyphs cover German and Portuguese accents")

		Menu.close()
		world.ui_overlay = false
		Config.set("ui_lang", "ru")
		Menu.open("camera")
		tick(2)
		local glyphs_loaded, words_loaded = false, false
		for _, name in world.pic_name do
			if string.find(tostring(name), "cinecam_text", 1, true) ~= nil then
				glyphs_loaded = true
			end
			if string.find(tostring(name), "cinecam_words_ru", 1, true) ~= nil then
				words_loaded = true
			end
		end
		check(draws.texts > 5, "the kit path still draws the Russian menu")
		check(glyphs_loaded, "the kit path loads CineCam's font sheet for Russian")
		check(words_loaded, "the kit path loads the Russian word sheet")
		Config.set("ui_lang", "uk")
		Menu.open("camera")
		tick(2)
		check(draws.texts > 5, "the kit path still draws the Ukrainian menu")
		Menu.close()

		-- A question mark or a replacement character in place of a letter is how a table
		-- saved in the wrong encoding shows up.
		for _, code in I18n.LANGS do
			local bad = {}
			for key, line in I18n.table(code) do
				local marks = select(2, string.gsub(line, "%?", ""))
				local expected = select(2, string.gsub(en[key] or "", "%?", ""))
				if marks > expected or string.find(line, "\239\191\189", 1, true) ~= nil then
					table.insert(bad, key)
				end
			end
			check(#bad == 0, code .. " table has no broken letters " .. table.concat(bad, ", "))
		end

		-- The game shows 360 script sprites a frame. Past that the end of the page is gone,
		-- and the description is drawn last.
		local sprites = 0
		local uv0 = natives["GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV"]
		natives["GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV"] = function(...)
			sprites += 1
			return if uv0 ~= nil then uv0(...) else nil
		end
		local pages = {
			"camera", "navigation", "presets", "more", "input", "camera_extras",
			"effects", "colors", "combat", "hotkeys", "saved", "about",
		}
		for _, code in I18n.LANGS do
			Config.set("ui_lang", code)
			local most, where = 0, ""
			for _, page in pages do
				Menu.open(page)
				for row = 1, 18 do
					sprites = 0
					tick(1)
					if sprites > most then
						most, where = sprites, page .. " row " .. row
					end
					press(0x28)
				end
				Menu.close()
			end
			check(most > 50 and most < 350, string.format("%s pages fit the sprite limit (%d on %s)", code, most, where))
			if code ~= "en" then
				local font = { size = 20 }
				local _, plain = Hud.measure("Mais", font)
				local _, accents = Hud.measure("Câmera", font)
				check(plain == accents, code .. " lines keep one height with and without accents")
			end
		end
		natives["GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV"] = uv0
		world.ui_overlay = true
		Config.set("ui_lang", "en")
		Presets.apply("b:cinematic")
		tick()
	end)()

	print(string.format("\n%d passed, %d failed", passed, failed))
	if failed > 0 then
		error("tests failed")
	end
end
