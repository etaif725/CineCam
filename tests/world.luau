-- The mock game every test runs in: a mock `vise` plus a small simulated world.
-- tests/run.py puts one test from tests/<section>/ after this and runs it with luau.exe.
--
-- The mock "game" deliberately reports camera rotation in DEGREES and a HORIZONTAL field of
-- view, so the projection lock has to find a non-default convention.

-- VISE's Luau has no utf8 or coroutine library. Match that so a menu draw cannot hide behind luau.exe.
utf8 = nil
coroutine = nil
-- Offline tests have no 120000-step cap, so a word sheet can be read in one go.
cinecam_fast_words = true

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
	leaving = false, -- GET_VEHICLE still has the car while IS_PED_IN_ANY_VEHICLE is false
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
	handbrake = false,
	burnout = false,
	look = 0.0, -- radians of look offset while the gameplay camera follows the car
	gp_yaw = 0.0, -- the gameplay camera's absolute yaw (degrees)
	gp_pitch = -5.0,
	gp_follow = false,
	gp_echo = false, -- GET_GAMEPLAY_CAM_* report the camera on screen
	gp_hold = false, -- a look is held, so the hidden camera keeps its world heading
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
	phone_task = false,
	phone_ui = false, -- vise.gameui.phone.is_open()
	phone_first_person = false,
	cell_camera = false,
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

-- The game's own gameplay camera. While CineCam renders it still reports its own heading.
-- With nobody looking it follows the car. A held look keeps the world heading. A test that
-- writes gp_yaw keeps that value for the tick, so reverse swings and crash shakes stay intact.
local gp_written = 0.0
local function update_gameplay_cam()
	local changed = math.abs(world.gp_yaw - gp_written) > 0.001
	if changed then
		if math.abs(((world.gp_yaw - car_yaw_deg() + 180) % 360) - 180) < 1.0 and world.look_lr == 0 and not world.mouse_pulse then
			world.gp_hold = false
			world.look = 0
		else
			world.gp_hold = true
		end
	elseif not world.gp_hold then
		world.gp_yaw = car_yaw_deg() + math.deg(world.look)
	end
	gp_written = world.gp_yaw
end

local function gameplay_cam()
	local yaw = math.rad(world.gp_yaw)
	local distance = world.gp_distance or 6
	return {
		x = world.car.x + math.sin(yaw) * distance,
		y = world.car.y - math.cos(yaw) * distance,
		z = world.car.z + (world.gp_height or 2),
		pitch = world.gp_pitch,
		yaw = world.gp_yaw,
		fov = world.gp_fov or 50.0,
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
natives["ENTITY::IS_ENTITY_VISIBLE"] = function(h)
	return h == world.veh_handle and not world.phone_hidden
end
natives["ENTITY::IS_ENTITY_ON_SCREEN"] = function(h)
	return h == world.veh_handle and not world.phone_hidden
end
natives["ENTITY::GET_ENTITY_ALPHA"] = function(h)
	if h == world.veh_handle then
		world.phone_samples = (world.phone_samples or 0) + 1
	end
	return if world.phone_hidden then 0 else 255
end
natives["PED::GET_VEHICLE_PED_IS_USING"] = function()
	return if world.in_vehicle or world.leaving then world.veh_handle else string.rep("\0", 16)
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
natives["CAMERA::GET_FINAL_RENDERED_CAM_NEAR_CLIP"] = function()
	return world.near_clip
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
natives["CAMERA::GET_GAMEPLAY_CAM_RELATIVE_HEADING"] = function()
	return world.relative_yaw
end
natives["CAMERA::GET_GAMEPLAY_CAM_RELATIVE_PITCH"] = function()
	return world.relative_pitch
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
	world.gp_hold = false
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
natives["MISC::IS_STUNT_JUMP_IN_PROGRESS"] = function()
	return world.stunt_jump == true
end
local function control_value(control)
	if control == 0x5B9FD4E2 then
		return if world.gas then 1 else 0
	end
	if control == 0xF1E2852C then
		return world.steer or 0
	end
	if control == 0xA987235F then
		-- INPUT_LOOK_LR, the mouse: right positive
		if world.look_lr ~= 0 then return world.look_lr end
		if world.mouse_pulse then return world.mouse_x or 0.05 end
		return world.axes.RX or 0
	end
	if control == 0xD2047988 then
		if world.look_ud ~= 0 then return world.look_ud end
		return world.mouse_y or -(world.axes.RY or 0) -- INPUT_LOOK_UD: down positive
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
	return (world.axes.RX or 0) == 0 and (world.axes.RY or 0) == 0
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
natives["MOBILE::_IS_CELL_CAM_ACTIVE_FOR_PED"] = function(ped)
	return world.cell_camera
end
natives["CAMERA::IS_FIRST_PERSON_CAMERA_ACTIVE"] = function()
	return world.phone_first_person
end
natives["PED::IS_PED_RUNNING_MOBILE_PHONE_TASK"] = function()
	return world.phone_task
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
	return world.free_aim == true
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
	table.insert(probe_list, { ax, ay, az, bx, by, bz, ignore, pending = world.probe_wait })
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
	if p.pending and p.pending > 0 then
		p.pending -= 1
		return 1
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

world.timecycle = world.timecycle or {}
world.timecycle_hold = world.timecycle_hold or {}
natives["VISE::_GET_TIMECYCLE_VAR"] = function(id)
	assert(type(id) == "number", "timecycle var is a joaat hash")
	if world.timecycle_missing then
		error("timecycle natives missing")
	end
	local v = world.timecycle[id]
	if type(v) ~= "number" then
		return 1
	end
	return v
end
natives["VISE::_SET_TIMECYCLE_VAR_OVERRIDE"] = function(id, value)
	assert(type(id) == "number" and type(value) == "number")
	world.timecycle_hold[id] = value
	world.timecycle_sets = (world.timecycle_sets or 0) + 1
	return true
end
natives["VISE::_CLEAR_TIMECYCLE_VAR_OVERRIDE"] = function(id)
	assert(type(id) == "number")
	local had = world.timecycle_hold[id] ~= nil
	world.timecycle_hold[id] = nil
	return had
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
	return world.objects[h] ~= nil or h == world.veh_handle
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

-- Indicators: `world.signals.dead` ignores the setter, as an unproven native might.
world.signals = { left = false, right = false, hazard = false, sent = {}, dead = false }
world.junctions = {} -- { x, y, z } centres with an entrance 12 m to the south
natives["VEHICLE::SET_VEHICLE_INDICATOR_LIGHTS"] = function(veh, left, on)
	assert(type(veh) == "string" and type(left) == "boolean" and type(on) == "boolean", "(vehicle, is_left, on)")
	local side = if left then "left" else "right"
	table.insert(world.signals.sent, side .. (if on then " on" else " off"))
	if not world.signals.dead then
		world.signals[side] = on
	end
end
natives["VEHICLE::_GET_LIGHTS_STATE"] = function(_veh, light)
	assert(light == 0xE91D4563 or light == 0xF9C8D7FC or light == 0x45497C0D, "a known indicator light")
	return if light == 0xE91D4563 then world.signals.left elseif light == 0xF9C8D7FC then world.signals.right else world.signals.hazard
end
natives["VEHICLE::_SET_LIGHTS_STATE"] = function(veh, light, on, a, b)
	assert(type(veh) == "string" and light == 0x45497C0D and type(on) == "boolean" and a == 0 and b == 0, "(vehicle, light, on, 0, 0)")
	table.insert(world.signals.sent, "hazard" .. (if on then " on" else " off"))
	if not world.signals.dead then
		world.signals.hazard = on
	end
end
natives["PATH::_GET_JUNCTION_ID_CLOSEST_TO_COORDS"] = function(x, y, _z, out)
	assert(type(out) == "buffer", "(pos, int*)")
	for i, j in world.junctions do
		if (x - j[1]) ^ 2 + (y - j[2]) ^ 2 < 2500 then
			buffer.writei32(out, 0, i)
			return true
		end
	end
	return false
end
natives["PATH::_GET_JUNCTION_ENTRANCE_CLOSEST_TO_COORDS"] = function(id, x, y, _z)
	local j = world.junctions[id]
	return if j and (x - j[1]) ^ 2 + (y - j[2] + 12) ^ 2 < 900 then 0 else -1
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
				["0x5649534556484746"] = "VISE::_GET_VEHICLE_HANDLING_F32",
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
		load_font = function(path, px)
			-- Font handles are opaque. The overlay fallback tests override this
			-- loader with pending handles and a limited or exhausted font pool.
			world.fonts = world.fonts or {}
			local key = path .. ":" .. px
			if not world.fonts[key] then
				world.fontCount = (world.fontCount or 0) + 1
				world.fonts[key] = world.fontCount
			end
			return world.fonts[key]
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
		push_clip_rect = function()
			draws.clips = (draws.clips or 0) + 1
		end,
		pop_clip_rect = function() end,
	},
}

natives["VEHICLE::IS_VEHICLE_ON_ALL_WHEELS"] = function() return not world.car.airborne end
natives["VEHICLE::_IS_VEHICLE_HANDBRAKE_ON"] = function() return world.handbrake == true end
natives["VEHICLE::IS_VEHICLE_IN_BURNOUT"] = function() return world.burnout == true end

-- The native boundary is shared by the installed controller and the stricter
-- identity-aware fixture used to model a second script replacing the task.
function world.drive_fixture()
	local car = { task = false, flag = false, allowed = false, starts = 0, refreshes = 0, stops = 0, clears = 0,
		requests = {}, styles = {}, limit = 13, halts = 0, braking = false, resets = 0 }
	-- Requested cruise speed is independent of motion and pedal feedback.
	natives["SHAPETEST::GET_SHAPE_TEST_RESULT_INCLUDING_MATERIAL"] = function(handle,hit,point,normal,material,entity)
		local p = probe_list[handle]
		assert(p[1]==p[4] and p[2]==p[5] and p[3]>p[6] and p[7]==VEH)
		assert(buffer.len(entity)==16 and entity~=material)
		if p.pending and p.pending>0 then p.pending-=1 return 1 end
		local id = if car.material then car.material(p[1],p[2]) else 0x10DD5498
		buffer.writei32(hit,0,if id then 1 else 0)
		buffer.writef32(normal,8,1)
		buffer.writeu32(material,0,id or 0)
		return 2
	end
	natives["PAD::_GET_INPUT_ACTION_FOR_SCRIPT"] = function(hash)
		return if hash==0xC0531F82 then "0x0000000000000123" else "0x0000000000000000"
	end
	natives["VEHICLE::SET_VEHICLE_CHEAT_POWER_INCREASE"] = function(veh,delta)
		assert(veh==VEH and delta>=0 and delta<=0.32)
		car.torque = delta
		car.torqueWrites = (car.torqueWrites or 0)+1
	end
	natives["VEHICLE::_HAS_NITROUS"] = function() return false end
	natives["VEHICLE::IS_VEHICLE_ON_ALL_WHEELS"] = function() return not car.airborne end
	natives["ENTITY::HAS_ENTITY_COLLIDED_WITH_ANYTHING"] = function() return car.hit == true end
	natives["VEHICLE::_ALLOW_AUTOPILOT_FOR_VEHICLE"] = function(veh, allowed)
		assert(veh == VEH)
		car.allowed = allowed
	end
	natives["TASK::_TASK_VEHICLE_IS_AUTOPILOT_ACTIVE"] = function(veh)
		assert(veh == VEH)
		return car.task
	end
	natives["VEHICLE::_GET_AUTOPILOT_ACTIVE"] = function(veh)
		assert(veh == VEH)
		return car.flag
	end
	natives["VEHICLE::_GET_SEGMENT_SPEED_LIMIT_FOR_VEHICLE"] = function(veh, mph)
		assert(veh == VEH and mph == false)
		if car.limit_error then error("no road data") end
		return car.limit
	end
	natives["TASK::_TASK_VEHICLE_AUTOPILOT_TO_COORD"] = function(veh, mode, x, y, z, speed, style)
		car.starts += 1
		if car.task then car.refreshes += 1 end
		car.missionSpeed,car.missionStyle = speed,tonumber(style)
		local points = world.routes[car.expectedSlot or 0]
		local goal = points[#points]
		assert(car.allowed and veh == VEH and mode == 1 and bit32.band(tonumber(style), 0x4000002) == 0x4000002)
		car.style = style
		assert(x == goal[1] and y == goal[2] and z == goal[3])
		car.speed = speed
		if car.start_error then error("native unavailable") end
		if not car.refuse then car.id, car.task = {}, not car.delayed end
	end
	natives["TASK::SET_DRIVE_TASK_DRIVING_STYLE"] = function(ped, style)
		assert(ped == PED and car.task and type(style) == "string")
		car.style = style
		table.insert(car.styles, style)
	end
	natives["TASK::SET_DRIVE_TASK_MAX_CRUISE_SPEED"] = function(ped, speed)
		assert(ped == PED and car.task)
		car.max = speed
	end
	natives["TASK::SET_DRIVE_TASK_CRUISE_SPEED"] = function(ped, speed)
		table.insert(car.requests, speed)
		assert(ped == PED and car.task and speed >= 0 and car.max == speed)
		if car.pace_error then error("pace rejected") end
		car.speed = speed
	end
	natives["VEHICLE::_SET_AUTOPILOT_ACTIVE"] = function(veh, on)
		assert(veh == VEH)
		if on then
			assert(car.allowed)
			car.flag = not car.task_only
			return
		end
		car.stops += 1
		assert(on == false)
		if car.stop_error then error("failed stop") end
		-- The switches alone left the coordinate task running in game.
		car.flag = false
		if not car.task then car.id = nil end
	end
	natives["TASK::_CLEAR_VEHICLE_TASKS_IMMEDIATELY"] = function(veh)
		assert(veh == VEH and car.task)
		car.clears += 1
		if not car.stuck then car.task, car.id = false, nil end
	end
	natives["VEHICLE::IS_VEHICLE_BEING_BROUGHT_TO_HALT"] = function(veh)
		assert(veh == VEH)
		return car.braking
	end
	natives["VEHICLE::BRING_VEHICLE_TO_HALT"] = function(veh, distance, duration, a, b)
		assert(veh == VEH and not car.task and not car.allowed and not car.braking)
		assert(distance > 0 and duration > 0 and not a and not b)
		car.halts += 1
		car.braking, car.distance = true, distance
	end
	natives["VEHICLE::STOP_BRINGING_VEHICLE_TO_HALT"] = function(veh)
		assert(veh == VEH and car.braking)
		car.braking = false
	end
	natives["VEHICLE::IS_VEHICLE_STOPPED_AT_TRAFFIC_LIGHTS"] = function(veh)
		return if veh == VEH then car.red == true else car.leadRed == true
	end
	natives["VEHICLE::SET_VEHICLE_BRAKE"] = function(veh, amount)
		assert(veh == VEH and car.task and (amount==1 or amount==0))
		car.footBrake = amount>0
	end
	natives["VEHICLE::RESET_VEHICLE_STUCK_TIMER"] = function(veh, kind)
		assert(veh == VEH and kind == 3)
		car.resets += 1
	end
	local drive = require("cinecam_drive")._test({
		call = function(name, sig, ...)
			if name == "TASK::_TASK_VEHICLE_AUTOPILOT_TO_COORD" then
				assert(sig == "h,i32,v3,f32,u64->")
			elseif name=="VEHICLE::SET_VEHICLE_BRAKE" or name=="VEHICLE::SET_VEHICLE_CHEAT_POWER_INCREASE" then
				assert(sig=="h,f32->")
			elseif name=="SHAPETEST::GET_SHAPE_TEST_RESULT_INCLUDING_MATERIAL" then
				assert(sig=="i32,buf,buf,buf,buf,buf->u32")
			end
			return vise.native.call(name, sig, ...)
		end,
		handle_valid = vise.native.handle_valid,
		task_id = function(veh, ped)
			assert(veh == VEH and ped == PED)
			return car.id
		end,
	})
	return drive, car
end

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
		world.mouse_x, world.mouse_y = nil, nil
	end
end

-- The player moves the mouse: the game turns its hidden camera, and the look control reads it.
local function mouse_look(yaw: number, pitch: number?)
	world.look += math.rad(yaw)
	world.gp_hold = true
	world.gp_yaw = car_yaw_deg() + math.deg(world.look)
	world.gp_pitch += pitch or 0
	if yaw ~= 0 then
		world.mouse_pulse = true
		world.mouse_x = -math.sign(yaw) * 0.05
	end
	if pitch and pitch ~= 0 then
		world.mouse_y = math.clamp(-pitch * 0.75, -1, 1)
	end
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
	-- Cinematic chase cuts away on clear stretches. A test that measures its steady
	-- home shot sets world.hold_chase, and every other test runs with cuts on.
	local Director = require("cinecam_director")
	local cut = Director.update
	Director.update = function(...)
		if not world.hold_chase then
			cut(...)
		end
	end


	local Presets = require("cinecam_presets")
	local Profile = require("cinecam_profile")
	local Scenarios = require("cinecam_scenarios")
	local Menu = require("cinecam_menu")

	-- Starting points. A test begins on foot with nothing set, and calls the one it needs.
	local function start_driving(mode: string?)
		Config.set("cam_mode", mode or "hotkey")
		Config.set("drunk_enabled", false)
		world.in_vehicle = true
		tick(10)
		if not world.cam.rendering then
			press(0x72)
		end
		tick(80)
	end
	-- Driving north with a left turn 80 m ahead, the arrows standing and the road band laid.
	local function start_on_route(mode: string?)
		start_driving(mode)
		Config.set("arrows_enabled", true)
		Config.set("road_enabled", true)
		world.car.x, world.car.y = 0, 40
		world.fwd.x, world.fwd.y = 0, 1
		world.routes[0] = l_route(30, true)
		Arrows.reset()
		require("cinecam_road").reset()
		tick(240)
	end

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

	local function scene_gone(label: string)
		check(not world.cam.rendering and not world.cam.exists, label .. ": the CineCam camera is gone")
		check(#shown("arrow") == 0 and #shown("road") == 0, label .. ": arrows and the road band vanish at once")
		check(draws.lines == 0 and draws.rects == 0, label .. ": nothing is drawn on the overlay")
	end
	local function arrows_back(): boolean
		return #shown("arrow") == Config.get("arrow_count") * 2
	end

	local function yaw_off_car(): number
		return ((world.cam.yaw - car_yaw_deg() + 180) % 360) - 180
	end
	local function settle_chase()
		world.fwd.x, world.fwd.y = 0, 1
		world.gp_yaw = car_yaw_deg()
		world.gp_pitch = -5
		world.look = 0
		world.gp_hold = false
		world.gas, world.brake = false, false
		world.look_lr, world.look_ud = 0, 0
		world.axes.RX, world.axes.RY = 0, 0
		for _ = 1, 90 do
			world.car.y += 8 / 60
			tick()
		end
	end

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

	local function gap_ok(row_list, i: number, sign: number): boolean
		if i == 1 then
			return true
		end
		local want = if i % 2 == 0 then 1.1 * 0.55 else 1.1 * (1.9 - 0.55)
		return math.abs((row_list[i].x - row_list[i - 1].x) * sign - want) < 0.02
	end

	local function cam_distance(): number
		return math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
	end
	local function yaw_off(base: number): number
		return math.abs(((world.cam.yaw - base + 180) % 360) - 180)
	end
	local function behind(): number
		return math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
	end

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
