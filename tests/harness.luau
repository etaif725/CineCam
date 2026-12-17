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
	fwd = { x = 0.0, y = 1.0 },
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
	veh_handle = "VEH_HANDLE_00001",
	vtype = "car", -- what IS_THIS_MODEL_A_* reports for the current vehicle
	rider = false, -- add a collision box for the player's own body (skipped when the probe ignores the player)
	boat = false, -- PED::IS_PED_IN_ANY_BOAT
	bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }, -- local min xyz, max xyz (a car)
	phone = false, -- MOBILE::_IS_PED_MOBILE_PHONE_ACTIVE
	phone_ui = false, -- vise.gameui.phone.is_open()
	focus = false, -- PLAYER::IS_SPECIAL_ABILITY_ACTIVE
	aimcam = false, -- CAMERA::IS_AIM_CAM_ACTIVE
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
		return world.cam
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
natives["ENTITY::GET_ENTITY_COORDS"] = function()
	return world.car.x, world.car.y, world.car.z
end
natives["ENTITY::GET_ENTITY_FORWARD_VECTOR"] = function()
	return world.fwd.x, world.fwd.y, 0
end
natives["CAMERA::CREATE_CAMERA_WITH_PARAMS"] = function()
	world.cam.exists = true
	return 77
end
natives["CAMERA::DOES_CAM_EXIST"] = function(cam)
	return cam == 77 and world.cam.exists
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
end
natives["CAMERA::SET_CAM_ROT"] = function(_, rx, ry, rz)
	world.cam.pitch, world.cam.roll, world.cam.yaw = math.deg(rx), math.deg(ry), math.deg(rz)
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
natives["CAMERA::IS_AIM_CAM_ACTIVE"] = function()
	return world.aimcam
end
natives["ENTITY::GET_ENTITY_MODEL"] = function()
	return "0x00000000C0FFEE01"
end
for kind, name in { car = "CAR", bike = "BIKE", quad = "QUADBIKE", bicycle = "BICYCLE" } do
	natives["VEHICLE::IS_THIS_MODEL_A_" .. name] = function(model)
		assert(model == "0x00000000C0FFEE01", "model id passed through as u64")
		return world.vtype == kind
	end
end
natives["PED::IS_PED_IN_ANY_BOAT"] = function()
	return world.boat
end
natives["ENTITY::_GET_ENTITY_LOCAL_BOUNDING_BOX"] = function(_, lo, hi)
	for i = 1, 3 do
		buffer.writef32(lo, (i - 1) * 4, world.bbox[i])
		buffer.writef32(hi, (i - 1) * 4, world.bbox[i + 3])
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
	return false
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
	table.insert(probe_list, { ax, ay, az, bx, by, bz, ignore })
	return #probe_list
end
natives["SHAPETEST::GET_SHAPE_TEST_RESULT"] = function(handle, hit, out_end)
	local p = probe_list[handle]
	if p == nil then
		return 0
	end
	local best = nil
	local boxes = table.clone(world.boxes)
	if world.rider and p[7] ~= PED then
		local c = world.car
		table.insert(boxes, { c.x - 0.4, c.y - 0.4, c.z + 0.3, c.x + 0.4, c.y + 0.4, c.z + 1.9 })
	end
	for _, box in boxes do
		local t = segment_box(p[1], p[2], p[3], p[4], p[5], p[6], box)
		if t ~= nil and (best == nil or t < best) then
			best = t
		end
	end
	buffer.writei32(hit, 0, if best then 1 else 0)
	if best then
		buffer.writef32(out_end, 0, p[1] + (p[4] - p[1]) * best)
		buffer.writef32(out_end, 4, p[2] + (p[5] - p[2]) * best)
		buffer.writef32(out_end, 8, p[3] + (p[6] - p[3]) * best)
	end
	return 2
end

local tick_fn, hud_fn = nil, nil
local draws = { rects = 0, lines = 0, texts = 0, nan = 0, minx = math.huge, maxx = -math.huge, miny = math.huge, maxy = -math.huge }

vise = {
	log = function(s)
		print("  [vise.log] " .. tostring(s))
	end,
	joaat = function()
		return 12345
	end,
	on_tick = function(fn)
		tick_fn = fn
	end,
	on_unload = function() end,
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
		pad_is_down = function()
			return false
		end,
		pad_just_pressed = function()
			return false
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
		draw_rect = function(x, y, w, h)
			if x ~= x or y ~= y or w ~= w or h ~= h then
				draws.nan += 1
			end
			draws.rects += 1
			draws.minx = math.min(draws.minx, x)
			draws.maxx = math.max(draws.maxx, x + w)
			draws.miny = math.min(draws.miny, y)
			draws.maxy = math.max(draws.maxy, y + h)
		end,
		draw_line = function()
			draws.lines += 1
		end,
		draw_text = function()
			draws.texts += 1
		end,
	},
}

local function reset_draws()
	draws.rects, draws.lines, draws.texts = 0, 0, 0
	draws.minx, draws.maxx, draws.miny, draws.maxy = math.huge, -math.huge, math.huge, -math.huge
end

local DT = 1 / 60
local function tick(n: number?)
	for _ = 1, n or 1 do
		update_gameplay_cam()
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

return function(require)
	local Config = require("vicecam_config")
	local Route = require("vicecam_route")
	local Arrows = require("vicecam_arrows")
	local Raster = require("vicecam_raster")
	local Combat = require("vicecam_combat")
	require("vicecam_main")

	print("-- load")
	check(tick_fn ~= nil and hud_fn ~= nil, "entry registered on_tick and on_hud")
	check(Config.get("mission_color") == "#FF69B4" and Config.get("waypoint_color") == "#5AC8FA", "default colors")
	check(Config.get("menu_key").code == 0x21 and Config.get("cam_key").code == 0x22, "Page Up / Page Down defaults")

	print("-- on foot")
	tick(30)
	check(not world.cam.exists, "no camera on foot")

	print("-- enter vehicle, hotkey mode")
	world.in_vehicle = true
	tick(10)
	check(not world.cam.exists, "hotkey mode does not start the camera by itself")
	press(0x22)
	check(world.cam.exists and world.cam.rendering, "Page Down starts the ViceCam view")
	local r = last_render()
	check(r ~= nil and r.on == true and r.ms == 250 and r.ease == true, "user toggle eases in over 250 ms")
	tick(60)
	local behind = world.cam.y < world.car.y and world.cam.z > world.car.z + 3
	check(behind, string.format("camera sits behind and above the car (cam y %.1f, z %.1f)", world.cam.y, world.cam.z))
	check(math.abs(world.cam.pitch - Config.get("cam_pitch")) < 0.01, "camera pitch follows the setting")
	check(world.minimap_cam == 77, "minimap follows the ViceCam camera while it renders")

	print("-- projection lock")
	tick(240)
	local status = Raster.status()
	check(string.find(status, "locked: rot deg, fov deg horiz", 1, true) ~= nil, "projection locks the mock's convention: " .. status)

	print("-- waypoint route, left turn")
	world.routes[0] = l_route(30, true)
	tick(30)
	local state = Route.current()
	check(state.source == "waypoint" and state.slot == 0, "waypoint route read from slot 0: " .. Route.status())
	check(state.turn ~= nil and state.turn.side == "left", "left turn detected")
	if state.turn then
		check(math.abs(state.turn.y - 120) < 6, string.format("turn located at the corner (y %.1f)", state.turn.y))
		check(math.abs(state.turn.angle - 90) < 15, string.format("turn angle about 90 deg (%.1f)", state.turn.angle))
	end
	tick(60)
	check(draws.rects > 50, string.format("solid chevrons drawn (%d spans, %d edges)", draws.rects, draws.lines))
	check(draws.minx >= 0 and draws.maxx <= VW and draws.miny >= 0 and draws.maxy <= VH, "spans stay inside the viewport")
	check(world.probes > 0, "occlusion probes issued")
	check(world.slot_violations == 0, "no GPS slot outside 0..3 was touched")

	print("-- mission route wins")
	world.routes[2] = l_route(30, false)
	tick(30)
	state = Route.current()
	check(state.source == "mission" and state.slot == 2, "mission route from slot 2 takes over: " .. Route.status())
	check(state.turn ~= nil and state.turn.side == "right", "right turn on the mission route")
	world.routes[2] = nil
	tick(30)
	check(Route.current().source == "waypoint", "back to the waypoint when the mission route ends")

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
	check(draws.rects == 0, "arrows hidden in combat")
	world.driveby = false
	tick(30)
	check(not world.cam.rendering, "still in game view during the return delay")
	tick(30)
	r = last_render()
	check(r.on == true and math.abs(r.ms - 600) < 1, "eases back in over 600 ms after the return delay")
	tick(60)
	check(draws.rects > 50, "arrows back after combat")

	print("-- reversal mid-blend")
	world.driveby = true
	tick(60) -- fully in the game view
	world.driveby = false
	tick(48) -- the 0.8 s return delay ends and the blend back in starts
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
	for _ = 1, 120 do
		world.car.y -= 4 / 60
		tick()
	end
	local turned = math.abs(((world.cam.yaw - yaw_forward + 180) % 360) - 180)
	check(turned > 150, string.format("camera swings to the front while reversing (%.0f deg)", turned))
	for _ = 1, 180 do
		world.car.y += 6 / 60
		tick()
	end
	turned = math.abs(((world.cam.yaw - yaw_forward + 180) % 360) - 180)
	check(turned < 20, string.format("camera returns behind when driving forward (%.0f deg)", turned))

	print("-- menu")
	press(0x21)
	check(draws.texts > 5, "Page Up opens the menu")
	press(0x0D) -- Camera page
	press(0x28) -- Mode
	press(0x27) -- Right: hotkey -> auto
	check(Config.get("cam_mode") == "auto", "menu changes the camera mode")
	press(0x08) -- back to root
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

	print("-- arrow placement matches the game's projection")
	world.car.x, world.car.y = 0, 40
	world.routes[0] = l_route(30, true)
	tick(90)
	local on, ax, ay = truth_project(0, 120 + 6, 30 + 1.4)
	ax, ay = ax * VW, ay * VH
	check(on and ax >= draws.minx - 2 and ax <= draws.maxx + 2 and ay >= draws.miny - 2 and ay <= draws.maxy + 2,
		string.format("row anchor (%.0f, %.0f) lies inside the drawn chevrons [%.0f..%.0f] x [%.0f..%.0f]",
			ax, ay, draws.minx, draws.maxx, draws.miny, draws.maxy))
	check(draws.nan == 0, "no NaN reaches the overlay")

	print("-- occlusion: a pillar hides part of the row")
	local clear_rects = draws.rects
	-- Camera sits at about (0, 31); the row spans x = -1.8..1.8 at y = 126. A pillar at
	-- y = 100..102, x = 0.3..3 covers the rays to the +x side of the row.
	world.boxes = { { 0.3, 100, 0, 3, 102, 80 } }
	tick(60)
	local track, occ = Arrows.state()
	local blocked = 0
	for _, t in occ.target do
		if t < 0.5 then
			blocked += 1
		end
	end
	local frac = blocked / #occ.target
	check(frac > 0.2 and frac < 0.7, string.format("about half the probe cells blocked (%d of %d)", blocked, #occ.target))
	check(draws.rects < clear_rects * 0.85 and draws.rects > clear_rects * 0.2,
		string.format("drawn area shrinks behind the pillar (%d -> %d spans)", clear_rects, draws.rects))
	local _, px = truth_project(1.5, 101, 31.4)
	check(draws.maxx < px * VW + 40, "nothing is drawn far past the pillar's edge")
	world.boxes = {}
	tick(60)
	check(draws.rects > clear_rects * 0.9, "arrows come back when the pillar is gone")

	print("-- stability: route jitter does not reset the arrows")
	local base_route = l_route(30, true)
	local min_alpha, resets = math.huge, 0
	local last_vis = track.vis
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
	-- Let go while driving: it swings back behind the car like vanilla.
	drive(200)
	check(math.abs(yaw_offset()) < 8, string.format("recentres after the player lets go (%.1f deg off)", yaw_offset()))
	-- Bug 2 and 3: the hidden camera is kept behind the car and level whenever nobody looks around.
	world.gp_pitch = -85
	drive(60)
	check(math.abs(world.gp_pitch + 5) < 0.01 and math.abs(((world.gp_yaw - car_yaw_deg() + 180) % 360) - 180) < 1,
		"the hidden camera is reset behind the car and level while idle")
	-- And the handoff to drive-by starts the game camera from there, even if it had drifted.
	world.gp_pitch = -85
	world.gp_yaw = car_yaw_deg() + 140
	world.driveby = true
	tick(1)
	check(math.abs(world.gp_pitch + 5) < 0.01 and math.abs(((world.gp_yaw - car_yaw_deg() + 180) % 360) - 180) < 1,
		"drive-by starts from a level camera behind the car, like vanilla")
	local resets = world.gp_resets
	drive(60)
	check(world.gp_resets == resets, "the game camera is left alone while the game has the screen")
	world.driveby = false
	drive(120)
	check(world.cam.rendering and math.abs(yaw_offset()) < 6, string.format("back to a centred ViceCam view after combat (%.1f deg off)", yaw_offset()))
	-- A build where the hidden camera does follow the car.
	world.gp_follow = true
	drive(120, -0.75)
	drive(45)
	check(math.abs(yaw_offset()) < 4, string.format("stays centred when the hidden camera follows the car (%.1f deg off)", yaw_offset()))
	world.gp_follow = false
	Config.set("cam_look", false)
	for _ = 1, 20 do
		world.gp_yaw += 4.5
		tick()
	end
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

	print("-- debug page")
	press(0x78) -- F9 opens the menu now
	for _ = 1, 5 do
		press(0x28)
	end
	press(0x0D)
	tick(2)
	check(draws.texts >= 14, string.format("debug page draws its live rows (%d texts)", draws.texts))
	press(0x78)

	print("-- camera presets")
	local Presets = require("vicecam_presets")
	local function cam_distance(): number
		return math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
	end
	check(Presets.label() == "Coil V15", "the defaults are the Coil V15 preset: " .. Presets.label())
	Presets.cycle(1)
	check(Presets.label() == "Street chase" and Config.get("cam_fov") == 80 and Config.format("cam_height") == "6 ft" and Config.get("cam_pitch") == -13, "cycling loads the next built-in: " .. Presets.label())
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
	check(Presets.label() == "Coil V15" and world.storage["camera_preset"] == "b:coil_v15", "reset loads Coil V15")
	Config.set("cam_height", 40)
	check(Config.format("cam_height") == "30 ft", "height is capped at 30 ft: " .. Config.format("cam_height"))
	for _, p in Presets.list() do
		check(p.values.cam_height <= 30 / 3.28084 + 1e-6, "built-in " .. p.name .. " stays under 30 ft")
	end
	Presets.reset_to_default()
	tick(60)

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
	local lo, hi = roll_range(120)
	check(hi - lo < 0.01, "steady with the drunk cam off")
	Config.set("drunk_enabled", true)
	tick(120)
	lo, hi = roll_range(360)
	check(hi - lo > 4 and hi < 10 and lo > -10, string.format("a car sways with the drunk cam on (roll %.1f to %.1f deg)", lo, hi))
	check(string.find(Raster.status(), "roll -", 1, true) ~= nil, "the arrows follow the roll: the roll direction was checked and flipped (" .. Raster.status() .. ")")
	local span1 = hi - lo
	Config.set("drunk_intensity", 2.0)
	tick(60)
	lo, hi = roll_range(360)
	check(hi - lo > span1 * 1.6, string.format("intensity 2.0 sways about twice as far (%.1f vs %.1f deg)", hi - lo, span1))
	Config.reset("drunk_intensity")
	world.vtype = "bike"
	world.veh_handle = "BIKE_HANDLE_0001"
	tick(60)
	lo, hi = roll_range(240)
	check(hi - lo > 3, "bikes get it too")
	world.vtype = "boat"
	world.veh_handle = "BOAT_HANDLE_0002"
	tick(180)
	lo, hi = roll_range(120)
	check(hi - lo < 0.05, string.format("boats stay steady (roll range %.2f deg)", hi - lo))
	world.vtype = "car"
	world.veh_handle = "VEH_HANDLE_00001"
	Config.set("drunk_enabled", false)
	tick(240)
	lo, hi = roll_range(60)
	check(math.abs(lo) < 0.05 and math.abs(hi) < 0.05, "turning it off fades back to steady")
	Config.reset("drunk_enabled")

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

	print("-- focus mode: the view stays exactly as it is")
	tick(60)
	local yaw_before = world.cam.yaw
	local resets_before = world.gp_resets
	local renders_before = #world.render_log
	world.focus = true
	world.aimcam = true -- focus raises the aim camera
	for _ = 1, 60 do
		world.gp_yaw += 3 -- the game turns its hidden camera toward targets
		tick()
	end
	check(world.cam.rendering and #world.render_log == renders_before, "focus mode does not hand off, even with the aim camera up")
	check(math.abs(world.cam.yaw - yaw_before) < 0.5, string.format("focus mode does not move the camera (%.2f deg)", world.cam.yaw - yaw_before))
	check(world.gp_resets == resets_before, "focus mode leaves the game's camera alone")
	world.focus = false
	world.aimcam = false
	tick(60)
	check(world.cam.rendering, "ViceCam carries on after focus mode")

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
	-- Aiming on purpose while focus is already on still hands the screen over, without a reset.
	world.focus = true
	world.aimcam = true
	tick(30)
	check(world.cam.rendering, "focus alone still leaves the ViceCam view")
	resets_focus = world.gp_resets
	world.driveby = true
	tick(60)
	check(not world.cam.rendering and world.gp_resets == resets_focus, "a drive-by started during focus hands over without resetting the aim")
	world.driveby = false
	world.focus = false
	world.aimcam = false
	tick(150)

	print("-- leave vehicle")
	world.in_vehicle = false
	tick(40)
	check(not world.cam.exists, "camera released after leaving the vehicle")
	r = last_render()
	check(r.on == false, "render handed back to the game")

	print("-- auto mode")
	world.in_vehicle = true
	tick(10)
	check(world.cam.exists and world.cam.rendering, "auto mode starts the ViceCam view on entry")

	print("-- config validation")
	check(not Config.set("chevron_count", "lots"), "rejects a non-number")
	Config.set("chevron_count", 99)
	check(Config.get("chevron_count") == 6, "clamps to the maximum")
	check(not Config.set("waypoint_color", "#12345"), "rejects a bad hex")
	check(Config.set("waypoint_color", "a0b1c2") and Config.get("waypoint_color") == "#A0B1C2", "normalizes hex without #")

	print(string.format("\n%d passed, %d failed", passed, failed))
	if failed > 0 then
		error("tests failed")
	end
end
