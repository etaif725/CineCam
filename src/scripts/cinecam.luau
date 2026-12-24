--!nonstrict
-- CineCam for VISE 0.9.8.
--
-- A fully tunable driving camera (the Cinematic chase look by default), neon turn chevrons and a road band
-- driven by the GPS route (pink for missions, light blue for the player waypoint), a graceful handoff to
-- the game's own camera while aiming or shooting from a vehicle, and an in-game menu.
--
-- F2 opens the menu, F3 toggles the camera (both rebindable in the menu). The
-- same settings are also in VISE Menu under Extensions & Custom Menus.
-- Camera natives run in on_tick. The overlay HUD draws arrows, streaks and the menu.
-- When VISE skipped the overlay, the same tick draws the menu with the VISE UI kit.

local VERSION = "2.1.1"
local Config = require("cinecam_config")
local Camera = require("cinecam_camera")
local Collision = require("cinecam_collision")
local Combat = require("cinecam_combat")
local Route = require("cinecam_route")
local Raster = require("cinecam_raster")
local Arrows = require("cinecam_arrows")
local Road = require("cinecam_road")
local Props = require("cinecam_props")
local Menu = require("cinecam_menu")
local Hud = require("cinecam_hud")
local ViseMenu = require("cinecam_vise_menu")
local Presets = require("cinecam_presets")
local Scenarios = require("cinecam_scenarios")
local Dynamics = require("cinecam_dynamics")
local Fx = require("cinecam_fx")
local Profile = require("cinecam_profile")
local Scene = require("cinecam_scene")
local Crash = require("cinecam_crash")
local Report = require("cinecam_report")
local I18n = require("cinecam_i18n")
local IN_VEHICLE_TRUST_SECONDS = 3.0

Config.load()

local clock = 0.0
local was_in_vehicle = false
local pending_restore = false

local hot = vise.hot.take()
if type(hot) == "table" then
	Camera.adopt(hot.camera)
	Props.adopt(hot.props)
	was_in_vehicle = hot.was_in_vehicle == true
	Presets.load() -- a script edit: keep the look on screen, unsaved changes included
	Scenarios.load()
	Report.begin(VERSION, hot.report)
else
	Profile.startup() -- a fresh start: the saved settings, or the preset last loaded or saved
	Report.begin(VERSION)
end
vise.hot.keep(function()
	return { camera = Camera.export(), was_in_vehicle = was_in_vehicle, props = Props.export(), report = Report.export() }
end)

local ctx = {
	in_vehicle = false,
	ped = nil :: string?,
	player = nil :: number?,
	veh = nil :: string?,
	px = 0.0,
	py = 0.0,
	pz = 0.0,
	fx = 0.0,
	fy = 1.0,
	fz = 0.0, -- vehicle nose up or down, so the camera can follow a hill
	clock = 0.0,
	boat = false, -- boats and jet skis: no reverse flip (they bob and drift backwards)
	phone = false, -- the phone is out: the game's own first-person phone view takes over
	focus = false, -- LS + RS, or a highlight: the shot stays and only the player moves it
	focus_taken = false, -- the game put its own camera on screen for this Focus
	rear_source = "none", -- which input asked for look-behind, for the log
	rear_was = false, -- rear_button on the last tick
	rear_button = false, -- look-behind after Focus, Quick Navigation and the Focus chord have had the press
	nitro = false, -- nitro is firing on the vehicle
	menu = false, -- the CineCam menu is open: the right stick navigates it instead of looking around
	nav = false, -- Quick Navigation or the cinematic camera has the view
	loadout = false, -- hold LB / Tab: the game's loadout wheel needs the game camera
	shop = false, -- mod shop or car shop: CineCam stands down completely
	garage = false, -- the car is in a garage interior: CineCam stands down completely
	driver = true, -- the player is in the driver seat
	gas = false, -- throttle held
	brake = false, -- brake or reverse held
}

-- PED::IS_PED_IN_ANY_VEHICLE takes three flags on 1.0.2.1 ("h,b,b,b->b"). All false asks for
-- "fully inside". If it never answers true while the player has a vehicle, the mod falls back
-- to the vehicle handle alone rather than never activating.
local in_any_trust: boolean? = nil
local unconfirmed_time = 0.0

local function native(name: string, sig: string, ...): (boolean, ...any)
	return pcall(vise.native.call, name, sig, ...)
end

local function native_true(name: string, sig: string, ...): boolean
	local ok, v = native(name, sig, ...)
	return ok and v == true
end

-- GTA VI control hashes seen in the game's own scripts on 1.0.2.1.
local INPUT_VEH_ACCELERATE = 0x5B9FD4E2
local INPUT_VEH_BRAKE = 0x6E1F639B
local INPUT_VEH_LOOK_BEHIND = 0xCAE9B017 -- R3 or the player's own key
local INPUT_QUICK_NAVIGATION = 0xDE471B4D
local INPUT_OPEN_WHEEL_MENU = 0xAC4BD4F1 -- hold LB / Tab: loadout. A tap holsters.

local function control_held(hash: number): boolean
	for _, pad in { 0, 2 } do
		local ok, value = native("PAD::GET_CONTROL_NORMAL", "i32,u32->f32", pad, hash)
		if ok and type(value) == "number" and value >= 0.5 then
			return true
		end
		if native_true("PAD::IS_CONTROL_PRESSED", "i32,u32->b", pad, hash) then
			return true
		end
	end
	return false
end

local function axis_held(name: string): boolean
	local ok, value = pcall(vise.input.pad_axis, name)
	return ok and type(value) == "number" and value >= 0.5
end

-- Quick Navigation opens after D-pad Down is held. A tap only flashes the HUD, so the handoff
-- waits until the hold is long enough to be the marker screen.
local NAV_HOLD = 0.28
local nav_held = 0.0

local function cinematic_on(): boolean
	return native_true("CAMERA::IS_CINEMATIC_CAM_RENDERING", "->b")
end

local function nav_active(dt: number, menu_open: boolean): boolean
	if cinematic_on() then
		nav_held = 0
		return true
	end
	if menu_open or not ctx.in_vehicle then
		nav_held = 0
		return false
	end
	local ok, down = pcall(vise.input.pad_is_down, "DPAD_DOWN")
	if (ok and down == true) or control_held(INPUT_QUICK_NAVIGATION) then
		nav_held += dt
	else
		nav_held = 0
	end
	return nav_held >= NAV_HOLD
end

-- Loadout opens after LB / Tab is held. A tap holsters, so the handoff waits until the
-- hold is long enough to be the wheel. The script camera otherwise swallows that hold.
local LOADOUT_HOLD = 0.18
local loadout_held = 0.0

local function loadout_active(dt: number, menu_open: boolean): boolean
	if menu_open or not ctx.in_vehicle then
		loadout_held = 0
		return false
	end
	local ok, down = pcall(vise.input.pad_is_down, "LB")
	if (ok and down == true) or control_held(INPUT_OPEN_WHEEL_MENU) then
		loadout_held += dt
	else
		loadout_held = 0
	end
	return loadout_held >= LOADOUT_HOLD
end

-- Phone out (signatures verified on 1.0.2.1): the VISE phone bridge reports the phone screen,
-- and the two ped natives cover calls and the phone animation.
local function phone_out(ped: string): boolean
	local gameui = vise.gameui
	if gameui ~= nil and gameui.phone ~= nil then
		local ok, open = pcall(gameui.phone.is_open)
		if ok and open == true then
			return true
		end
	end
	return native_true("MOBILE::_IS_PED_MOBILE_PHONE_ACTIVE", "h->b", ped)
		or native_true("PED::IS_PED_RUNNING_MOBILE_PHONE_TASK", "h,b->b", ped, false)
end

-- The phone camera and streaming apps put their own camera on screen, and the phone checks
-- above can drop out while one of them is open. Once the phone has the view it keeps it
-- until the game's own camera is back. The view check only counts once it has answered
-- true on this build, so a native that never reports cannot hold the phone forever.
local phone_held = false
local game_view_trust = false

local function game_view_on(): boolean
	local on = native_true("CAMERA::IS_GAMEPLAY_CAM_RENDERING", "->b")
		or native_true("CAMERA::_IS_VEHICLE_CAM_RENDERING", "->b")
	if on then
		game_view_trust = true
	end
	return on or not game_view_trust
end

local function read_phone(ped: string): boolean
	if phone_out(ped) then
		phone_held = true
	elseif phone_held and game_view_on() then
		phone_held = false
	end
	return phone_held
end

-- Focus belongs to the game, and the shot stays as it is. LS+RS only starts it. After the
-- sticks come up, driving Focus can keep going with the ability flag off, so a slowed clock
-- or a draining Focus meter also counts. A short delay covers a flicker.
local FOCUS_RELEASE_DELAY = 0.75
local FOCUS_TIME_SCALE = 0.92
local FOCUS_METER_DROP = 0.002
-- Frame time is a weak signal. It is compared with a baseline frozen during Focus, and the
-- frame rate climbs when the Focus effects end, so it could hold the handoff for many seconds.
-- It only carries the hold this long past the chord, the ability flags, the script time
-- scale or a draining meter.
local FOCUS_SLOW_GRACE = 1.0
-- A GameInput DualSense report can keep LS and RS down after the player let go.
-- Chord-only Focus with a normal clock cannot last past this, then the clicks
-- stay ignored until both go up.
local FOCUS_CHORD_CAP = 1.0
local focus_vehicle = nil
local focus_until = -math.huge
local focus_strong_at = -math.huge
local focus_why = ""
local consumed_rs = false
-- The two clicks of the Focus chord rarely land on the same frame. Without this wait, R3
-- first showed the rear view for a frame or two before Focus.
local RS_CHORD_WAIT = 0.04
local rs_t = 0.0
local focus_meter = nil :: number?
local frame_base = nil :: number?
local chord_held = 0.0
local chord_stuck = false
local focus_on = false
local FOCUS_TAKEN_TIME = 0.05 -- the game's camera has to be up this long to count
local focus_lost_t = 0.0
local scene_yielded = false

local function pad_down(name: string): boolean
	local ok, down = pcall(vise.input.pad_is_down, name)
	return ok and down == true
end

local function pad_just(name: string): boolean
	local input = vise.input
	if input == nil or input.pad_just_pressed == nil then
		return false
	end
	local ok, down = pcall(input.pad_just_pressed, name)
	return ok and down == true
end

local function pad_field(name: string): string
	local input = vise.input
	if input == nil or input[name] == nil then
		return "none"
	end
	local ok, value = pcall(input[name])
	if ok and value ~= nil and tostring(value) ~= "" then
		return tostring(value)
	end
	return "none"
end

local function read_scale(): number?
	local ok, scale = native("MISC::_GET_SCRIPT_TIME_SCALE", "->f32")
	if ok and type(scale) == "number" and scale == scale then
		return scale
	end
	return nil
end

local function read_frame(): number?
	local ok, frame = native("MISC::GET_FRAME_TIME", "->f32")
	if ok and type(frame) == "number" and frame == frame and frame > 0 then
		return frame
	end
	return nil
end

local function read_meter(): number?
	if ctx.ped == nil then
		return nil
	end
	local ok, meter = native("PLAYER::_GET_PLAYER_SPECIAL_ABILITY_METER", "h,i32->f32", ctx.ped, 0)
	if ok and type(meter) == "number" and meter == meter then
		return meter
	end
	return nil
end

-- Slowed time only extends a Focus that already started. A mission slow-mo on its own
-- must not steal the driving camera. Frame time is compared with a live baseline so
-- 90 or 120 fps does not look like Focus.
-- Returns the script time scale check, then the frame-time guess.
local function clock_slowed(holding: boolean): (boolean, boolean)
	local scale = read_scale()
	local by_scale = scale ~= nil and scale < FOCUS_TIME_SCALE
	local frame = read_frame()
	if frame == nil then
		return by_scale, false
	end
	if frame_base == nil then
		frame_base = frame
		return by_scale, false
	end
	if not holding then
		frame_base += (frame - frame_base) * 0.08
		return by_scale, false
	end
	return by_scale, frame < frame_base * FOCUS_TIME_SCALE
end

local function meter_draining(): boolean
	local meter = read_meter()
	if meter == nil then
		return false
	end
	local draining = focus_meter ~= nil and meter < (focus_meter :: number) - FOCUS_METER_DROP
	focus_meter = meter
	return draining
end

local function read_focus(dt: number)
	if focus_vehicle ~= ctx.veh then
		focus_vehicle = ctx.veh
		focus_until = -math.huge
		focus_strong_at = -math.huge
		consumed_rs = false
		focus_meter = nil
		frame_base = nil
		chord_held = 0
		chord_stuck = false
		focus_on = false
		ctx.focus_taken = false
	end

	local was_held = clock < focus_until
	local was_on = focus_on
	local ls = pad_down("LS")
	local rs = pad_down("RS")
	local chord_now = ls and rs
	if not chord_now then
		chord_held = 0
		chord_stuck = false
	elseif not chord_stuck then
		chord_held += dt
	end

	local ability = native_true("PLAYER::IS_SPECIAL_ABILITY_ACTIVE", "h,i32->b", ctx.ped, 0)
	local interactive = ctx.player ~= nil and native_true("PLAYER::_IS_PLAYER_INTERACTIVE_FOCUSING", "i32->b", ctx.player)
	local scaled, frame_slow = clock_slowed(was_held or chord_now or ability or interactive)
	local slowed = scaled or frame_slow
	local draining = meter_draining()
	local focus_live = ability or interactive or scaled or draining
	-- A chord that never lifts, with no Focus effect and a normal clock, is a stuck click.
	if chord_now and not chord_stuck and not focus_live and chord_held >= FOCUS_CHORD_CAP then
		local fresh = pad_just("LS") or pad_just("RS")
		if not fresh then
			chord_stuck = true
		end
	end
	local chord = chord_now and not chord_stuck
	local started = chord or ability or interactive
	if started or (was_held and (draining or scaled)) then
		focus_strong_at = clock
		focus_until = clock + FOCUS_RELEASE_DELAY
		focus_why = if chord then "chord" elseif ability then "ability" elseif interactive then "interactive" elseif draining then "meter" else "time scale"
	elseif was_held and frame_slow and clock - focus_strong_at < FOCUS_SLOW_GRACE then
		focus_until = clock + FOCUS_RELEASE_DELAY
		focus_why = "frame time"
	end
	ctx.focus = clock < focus_until
	focus_on = ctx.focus
	if not ctx.focus then
		ctx.focus_taken = false
		focus_lost_t = 0
	elseif not ctx.focus_taken then
		focus_lost_t = if Scene.screen_taken(Camera.handle(), (Camera.settled_pose())) then focus_lost_t + dt else 0
		if focus_lost_t >= FOCUS_TAKEN_TIME then
			ctx.focus_taken = true
			vise.log("cinecam: the game put its own camera on screen for Focus")
		end
	end
	if ctx.focus and not was_on then
		vise.log(string.format(
			"cinecam: Focus hold chord=%s ability=%s interactive=%s slowed=%s drain=%s scale=%s meter=%s pad=%s type=%s LS=%s RS=%s",
			tostring(chord),
			tostring(ability),
			tostring(interactive),
			tostring(slowed),
			tostring(draining),
			tostring(read_scale()),
			tostring(read_meter()),
			pad_field("pad_backend"),
			pad_field("pad_type"),
			tostring(ls),
			tostring(rs)
		))
	elseif was_on and not ctx.focus then
		vise.log(string.format("cinecam: Focus released, last held by %s %.1fs before", focus_why, clock - focus_strong_at))
	end

	-- The game's own look-behind control also covers a keyboard key. Releasing LS first, or
	-- pressing R3 on the marker overlay or loadout, must not become a rear shot.
	local by_control = control_held(INPUT_VEH_LOOK_BEHIND)
	local rear = rs or by_control
	consumed_rs = rear and (consumed_rs or chord or ctx.focus or ctx.nav or ctx.loadout or ctx.menu == true)
	rs_t = if rs then rs_t + dt else 0
	local waiting = rs and rs_t < RS_CHORD_WAIT and not ctx.rear_was
	ctx.rear_button = rear and not consumed_rs and not waiting
	ctx.rear_was = ctx.rear_button
	if rear then
		ctx.rear_source = if rs and by_control then "R3 and game control" elseif rs then "R3" else "game control"
	end
end

-- The driver seat. Passenger, truck-bed, turret and gunner seats keep the game
-- camera unless CineCam as passenger is on. Cars, choppers, planes and boats all
-- use the same seat check. Driver seat is usually -1, and the vehicle can name a
-- different driver seat. Until a seat native has once named the player as the
-- driver, only a confirmed non-driver seat counts as a passenger seat.
local driver_trust = false
local driver_logged = false

local function driver_seat_index(veh): number
	local ok, idx = native("VEHICLE::_GET_DRIVER_SEAT_INDEX", "h->i32", veh)
	if ok and type(idx) == "number" then
		return idx
	end
	return -1
end

local function log_passenger(turret: boolean)
	if driver_logged then
		return
	end
	driver_logged = true
	if turret then
		vise.log("cinecam: the player is in a turret seat")
	else
		vise.log("cinecam: the player is not in the driver seat")
	end
end

local function player_in_seat(ped, veh, seat): boolean
	local ok, seat_ped = native("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", veh, seat)
	return ok and vise.native.handle_valid(seat_ped) and seat_ped == ped
end

local function is_driver(ped, veh): boolean
	local driver_seat = driver_seat_index(veh)
	if player_in_seat(ped, veh, driver_seat) or (driver_seat ~= -1 and player_in_seat(ped, veh, -1)) then
		driver_trust = true
		return true
	end
	local ok_seat, seat = native("PED::GET_SEAT_PED_IS_USING", "h->i32", ped)
	if ok_seat and type(seat) == "number" then
		if seat == driver_seat or seat == -1 then
			driver_trust = true
			return true
		end
		if seat >= 0 then
			log_passenger(native_true("VEHICLE::IS_TURRET_SEAT", "h,i32->b", veh, seat))
			return false
		end
	end
	-- Seat index unread: fall back to whoever sits in the driver seat.
	local ok, seat_ped = native("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", veh, driver_seat)
	if not ok then
		return true
	end
	local valid = vise.native.handle_valid(seat_ped)
	if valid and seat_ped == ped then
		driver_trust = true
		return true
	end
	local passenger = valid or driver_trust
	if passenger then
		log_passenger(false)
	end
	return not passenger
end

-- Story missions: shooting, aiming or a drive-by marks a scripted firefight. CineCam stays
-- off until it has been quiet for MISSION_CALM seconds.
local MISSION_CALM = 5.0
local mission_hot_until = -math.huge

local function mission_active(): boolean
	local story = vise.story
	if story == nil or story.is_mission_active == nil then
		return false
	end
	local ok, on = pcall(story.is_mission_active)
	return ok and on == true
end

local function mission_combat(): boolean
	if not ctx.in_vehicle or ctx.ped == nil or not mission_active() then
		mission_hot_until = -math.huge
		return false
	end
	-- Focus can report an aim camera. That is not a firefight, and five quiet seconds after
	-- it would keep the game camera long after Focus ended.
	if native_true("PED::IS_PED_SHOOTING", "h->b", ctx.ped)
		or native_true("PED::IS_PED_DOING_DRIVEBY", "h->b", ctx.ped)
		or (not ctx.focus and native_true("CAMERA::IS_AIM_CAM_ACTIVE", "->b"))
	then
		mission_hot_until = clock + MISSION_CALM
	end
	return clock < mission_hot_until
end

local function read_context(dt: number)
	ctx.clock = clock
	ctx.in_vehicle = false
	ctx.driver = true
	ctx.veh = nil
	ctx.phone = false
	ctx.focus = false
	ctx.rear_button = false
	ctx.boat = false
	ctx.nitro = false
	ctx.fz = 0
	ctx.nav = false
	ctx.loadout = false
	ctx.gas = false
	ctx.brake = false
	local ok_ped, ped = native("PLAYER::PLAYER_PED_ID", "->h")
	if not ok_ped or not vise.native.handle_valid(ped) then
		ctx.ped = nil
		return
	end
	ctx.ped = ped
	local ok_id, player = native("PLAYER::PLAYER_ID", "->i32")
	ctx.player = if ok_id and type(player) == "number" then player else nil

	local ok_dead, dead = native("ENTITY::IS_ENTITY_DEAD", "h->b", ped)
	if ok_dead and dead == true then
		return
	end
	local ok_veh, veh = native("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
	if not ok_veh or not vise.native.handle_valid(veh) then
		unconfirmed_time = 0
		return
	end

	if in_any_trust ~= false then
		local ok_in, inside = native("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", ped, false, false, false)
		if ok_in and inside == true then
			in_any_trust = true
			unconfirmed_time = 0
		else
			if in_any_trust == nil then
				unconfirmed_time += dt
				if unconfirmed_time > IN_VEHICLE_TRUST_SECONDS then
					in_any_trust = false
					vise.log("cinecam: IS_PED_IN_ANY_VEHICLE never confirmed; using the vehicle handle")
				end
			end
			if in_any_trust ~= false then
				return -- entering or leaving
			end
		end
	end

	local ok_pos, x, y, z = native("ENTITY::GET_ENTITY_COORDS", "h,b->v3", veh, true)
	local ok_fwd, fx, fy, fz = native("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", veh)
	if not ok_pos or not ok_fwd or type(x) ~= "number" or type(fx) ~= "number" then
		return
	end
	ctx.veh = veh
	ctx.px, ctx.py, ctx.pz = x, y, z
	ctx.fx, ctx.fy = fx, fy
	ctx.fz = if type(fz) == "number" and fz - fz == 0 then fz else 0
	ctx.in_vehicle = true
	ctx.driver = is_driver(ped, veh)
	ctx.boat = native_true("PED::IS_PED_IN_ANY_BOAT", "h->b", ped) -- verified "h->b" on 1.0.2.1
	ctx.phone = read_phone(ped)
	ctx.nitro = native_true("VEHICLE::IS_NITROUS_ACTIVE", "h->b", veh)
	ctx.gas = control_held(INPUT_VEH_ACCELERATE) or axis_held("RT")
	ctx.brake = control_held(INPUT_VEH_BRAKE) or axis_held("LT")
end

-- Mod shops and car shops stop the car, often freeze it, shut the engine off, lock the doors
-- and put it in the shop interior. The first check required every one of those at once, and
-- the shop never matched, so CineCam kept the camera. A stopped car now counts when it is
-- frozen, or when it is inside an interior with the engine off, the doors locked, or player
-- control taken away.
local SHOP_HOLD = 0.12
local SHOP_RELEASE = 0.25
local shop_held = 0.0
local shop_gone = 0.0
local shop_logged = false
local shop_probe = ""
-- Garages: the car is inside an interior and moving slowly. An interior entered at
-- road speed is a tunnel bore, so it never counts as a garage.
local GARAGE_SPEED = 7.0 -- m/s
local GARAGE_ENTRY_MAX = 12.0 -- m/s
local GARAGE_HOLD = 0.5
local GARAGE_RELEASE = 0.8
local garage_held = 0.0
local garage_gone = 0.0
local garage_room = 0
local garage_entry = 0.0
local garage_on = false
local stood_down = false

local function truthy(v: any): boolean
	return v == true or v == 1
end

-- The valid interior the car (or the player) is in, or 0 outside.
local function current_interior(): number
	local ok_interior, interior = native("INTERIOR::GET_INTERIOR_FROM_ENTITY", "h->i32", ctx.veh)
	if (not ok_interior or type(interior) ~= "number" or interior == 0) and ctx.ped ~= nil then
		ok_interior, interior = native("INTERIOR::GET_INTERIOR_FROM_ENTITY", "h->i32", ctx.ped)
	end
	if not ok_interior or type(interior) ~= "number" or interior == 0 then
		return 0
	end
	local ok_valid, valid = native("INTERIOR::IS_VALID_INTERIOR", "i32->b", interior)
	if ok_valid and not truthy(valid) then
		return 0
	end
	return interior
end

local function shop_condition(): boolean
	if not ctx.in_vehicle or ctx.veh == nil then
		return false
	end
	if not shop_logged then
		shop_logged = true
		vise.log("cinecam: mod shop check uses freeze, engine, speed, interior and door lock")
	end

	local ok_speed, speed = native("ENTITY::GET_ENTITY_SPEED", "h->f32", ctx.veh)
	local ok_stopped, stopped_native = native("VEHICLE::IS_VEHICLE_STOPPED", "h->b", ctx.veh)
	local stopped = (ok_speed and type(speed) == "number" and speed <= 0.6) or (ok_stopped and truthy(stopped_native))
	if not stopped then
		return false
	end

	local ok_frozen, frozen = native("ENTITY::_IS_ENTITY_FROZEN", "h->b", ctx.veh)
	if not ok_frozen then
		ok_frozen, frozen = native("ENTITY::_IS_ENTITY_FROZEN", "h,i32->b", ctx.veh, 0)
	end
	local ok_engine, engine = native("VEHICLE::GET_IS_VEHICLE_ENGINE_RUNNING", "h->b", ctx.veh)
	local ok_lock, lock = native("VEHICLE::GET_VEHICLE_DOOR_LOCK_STATUS", "h->i32", ctx.veh)
	local interior = current_interior()
	local inside = interior ~= 0

	local frozen_now = ok_frozen and truthy(frozen)
	local engine_off = ok_engine and not truthy(engine)
	local locked = ok_lock and type(lock) == "number" and lock >= 2
	-- PLAYER::IS_PLAYER_CONTROL_ON faults the game on this build, so the shop check stays
	-- with the car: frozen, or stopped in an interior with the engine off or the doors locked.
	local shop = frozen_now or (inside and (engine_off or locked)) or (engine_off and locked)

	local probe = string.format(
		"frozen=%s engine=%s interior=%s lock=%s shop=%s",
		tostring(frozen),
		tostring(engine),
		tostring(interior),
		tostring(lock),
		tostring(shop)
	)
	if probe ~= shop_probe then
		shop_probe = probe
		vise.log("cinecam: shop probe " .. probe)
	end
	return shop
end

local function garage_condition(): boolean
	if not ctx.in_vehicle or ctx.veh == nil then
		garage_room = 0
		return false
	end
	local room = current_interior()
	local ok_speed, got = native("ENTITY::GET_ENTITY_SPEED", "h->f32", ctx.veh)
	local speed = if ok_speed and type(got) == "number" then math.abs(got) else 0.0
	if room ~= garage_room then
		garage_room = room
		garage_entry = speed
	end
	if room == 0 or garage_entry > GARAGE_ENTRY_MAX then
		return false
	end
	-- Once in, the garage holds until the car leaves the interior.
	return garage_on or speed < GARAGE_SPEED
end

local function read_shop(dt: number)
	if shop_condition() then
		shop_held += dt
		shop_gone = 0
	else
		shop_gone += dt
		if shop_gone >= SHOP_RELEASE then
			shop_held = 0
		end
	end
	ctx.shop = shop_held >= SHOP_HOLD and shop_gone < SHOP_RELEASE
	if garage_condition() then
		garage_held += dt
		garage_gone = 0
	else
		garage_gone += dt
		if garage_gone >= GARAGE_RELEASE then
			garage_held = 0
		end
	end
	garage_on = garage_held >= GARAGE_HOLD and garage_gone < GARAGE_RELEASE
	ctx.garage = garage_on
end

-- The override preset loads on every vehicle class while it is on.
local function toggle_override()
	local _, message = Presets.toggle_override()
	Menu.toast(message)
	vise.log("cinecam: " .. message)
end

local function restore_all()
	Camera.shutdown()
	Arrows.reset()
	Road.reset()
	Props.destroy()
	Fx.reset()
	Raster.clear()
	Menu.close()
end

vise.events.on("vise.mods.restore_all", function()
	pending_restore = true
end)

vise.on_unload(function(reason: string)
	if reason == "shutdown" then
		return -- natives are unavailable and the game is closing
	end
	Crash.release()
	if reason == "reload" then
		return -- the new version adopted the camera and the objects through vise.hot
	end
	Config.flush(0, true)
	Camera.shutdown()
	Props.destroy()
end)

Menu.set_info("camera", Camera.status)
Menu.set_info("collision", Collision.status)
Menu.set_info("combat", Combat.status)
Menu.set_info("scene", Scene.status)
Menu.set_info("route", Route.status)
Menu.set_info("turn", Arrows.status)
Menu.set_info("road", Road.status)
Menu.set_info("objects", Props.status)
Menu.set_info("projection", Raster.status)
Menu.set_info("raster", Raster.span_status)
Menu.set_info("motion", Dynamics.status)
Menu.set_info("profile", Profile.status)
Menu.set_info("fx", Fx.status)
Menu.set_info("vise_menu", ViseMenu.status)
Menu.set_info("report", Report.status)
Menu.set_info("category", function()
	return Scenarios.label(Camera.category())
end)
Menu.set_version(VERSION)
local last_bind = "none"
Menu.set_info("keys", function()
	return last_bind
end)
Report.set_status(function()
	return {
		camera = Camera.status(),
		collision = Collision.status(),
		keys = last_bind,
		motion = Dynamics.status(),
		fx = Fx.status(),
		combat = Combat.status(),
		scene = Scene.status(),
		route = Route.status(),
		turn = Arrows.status(),
		road = Road.status(),
		objects = Props.status(),
		projection = Raster.status(),
		raster = Raster.span_status(),
		vise_menu = ViseMenu.status(),
		preset = Presets.label(),
	}
end)
local function toggle_view()
	local cfg = Config.values
	if not cfg.cam_enabled then
		Menu.toast(I18n.t("toast.off_menu"))
	elseif Scene.active() then
		Menu.toast(I18n.t("toast.scene"))
	elseif not ctx.in_vehicle then
		Menu.toast(I18n.t("toast.vehicle"))
	else
		Menu.toast(if Camera.toggle() then I18n.t("toast.on") else I18n.t("toast.off"))
	end
end

ViseMenu.init({
	toggle_view = toggle_view,
	open_overlay = function()
		Menu.open("hotkeys")
	end,
})

if not vise.native.available() then
	vise.log("cinecam: loaded offline (natives unavailable) v" .. VERSION)
else
	vise.log("cinecam: ready (" .. Config.bind_label(Config.values.menu_key) .. " menu, " .. Config.bind_label(Config.values.cam_key) .. " camera) v" .. VERSION)
end
Menu.toast(I18n.t("toast.binds", Config.bind_label(Config.values.menu_key), Config.bind_label(Config.values.cam_key)), 3.2)

local last_tick_error = ""
local last_hud_error = ""

local function tick(dt: number)
	if not vise.native.available() then
		return
	end
	dt = math.clamp(if dt > 0 then dt else 1 / 60, 0.0005, 0.1)
	clock += dt
	local cfg = Config.values

	if pending_restore then
		pending_restore = false
		restore_all()
		return
	end

	read_context(dt)
	if not ctx.in_vehicle then
		phone_held = false
	end
	if ctx.in_vehicle and not was_in_vehicle then
		Camera.set_desired(cfg.cam_enabled and cfg.cam_mode == "auto")
	elseif not ctx.in_vehicle and was_in_vehicle then
		Camera.set_desired(false)
		Arrows.reset()
		Road.reset()
		Props.park_all()
		Fx.reset()
	end
	was_in_vehicle = ctx.in_vehicle

	Report.tick(dt)
	ViseMenu.tick(dt)
	local menu_used = Menu.tick(dt)
	if Config.bind_pressed(cfg.menu_key) then
		last_bind = Config.bind_label(cfg.menu_key) .. " menu"
	end
	if not menu_used and Config.bind_pressed(cfg.cam_key) then
		last_bind = Config.bind_label(cfg.cam_key) .. " camera"
		toggle_view()
	end
	if not menu_used and not Menu.is_open() and Config.bind_pressed(cfg.override_key) then
		last_bind = "override preset"
		toggle_override()
	end
	Scenarios.flush()

	ctx.menu = Menu.is_open()
	if ctx.menu then
		ctx.gas = false
		ctx.brake = false
	end

	ctx.nav = nav_active(dt, ctx.menu)
	ctx.loadout = loadout_active(dt, ctx.menu)
	if ctx.in_vehicle then
		read_focus(dt)
	else
		scene_yielded = false
	end
	read_shop(dt)

	-- Garages, shops, passenger and gunner seats, and mission firefights: CineCam stands down completely.
	-- The game camera, the shop menus and scripted sequences run as vanilla.
	-- CineCam as passenger keeps the driving camera on in those seats, including
	-- chopper, plane and boat passenger and gunner seats.
	local stand_why = nil
	if ctx.in_vehicle then
		if not ctx.driver and not cfg.passenger_cam then
			stand_why = "passenger seat"
		elseif mission_combat() then
			stand_why = "mission combat"
		elseif cfg.garage_off and ctx.shop then
			stand_why = "shop"
		elseif cfg.garage_off and ctx.garage then
			stand_why = "garage"
		end
	end
	if stand_why ~= nil then
		if not stood_down then
			stood_down = true
			Report.note("stand", stand_why)
			vise.log("cinecam: standing down (" .. stand_why .. ")")
			Camera.yield_to_scene(false)
			Combat.reset()
			Arrows.reset()
			Road.reset()
			Props.park_all()
			Fx.reset()
			Raster.clear()
		end
		Props.tick(dt, ctx)
		Config.flush(dt)
		return
	elseif stood_down then
		stood_down = false
		vise.log("cinecam: back after standing down")
	end

	-- A cutscene or scripted scene: everything CineCam draws or renders stands down at once,
	-- like the phone, whatever the combat settings say. Markers and the loadout take the
	-- game camera, and Focus can, so those stay with the combat handoff.
	local in_scene, scene_started = Scene.tick(ctx, Camera.handle(), Camera.rendering(), (Camera.settled_pose()), ctx.focus == true)
	if not ctx.in_vehicle then
		focus_vehicle = nil
		focus_on = false
	end
	local game_handoff = ctx.focus or ctx.nav or ctx.loadout or ctx.phone
	local scene_why = Scene.reason()
	local hard_scene = in_scene and (scene_why == "cutscene" or scene_why == "screen fade")
	if in_scene and (hard_scene or not game_handoff) then
		if scene_started then
			if not scene_yielded then
				scene_yielded = true
				vise.log("cinecam: scene yield (" .. tostring(scene_why) .. ")")
			end
			Camera.yield_to_scene(Scene.foreign_camera())
			Combat.reset()
			Arrows.reset()
			Road.reset()
			Props.park_all()
			Fx.reset()
			Raster.clear()
		end
		nav_held = 0
		loadout_held = 0
		Props.tick(dt, ctx)
		Config.flush(dt)
		return
	end
	if not in_scene then
		scene_yielded = false
	end
	local suspended, ease_ms, arrow_factor, view_factor = Combat.tick(dt, ctx, cfg)
	Camera.tick(dt, ctx, cfg, suspended, ease_ms, Combat.clean_screen())
	Route.tick(dt, ctx, cfg)

	Raster.begin_frame()
	local settled = false
	if ctx.in_vehicle then
		Raster.calibrate(ctx.px, ctx.py, ctx.pz + 1.0, clock)
		local ok_pose, x, y, z, pitch, yaw, fov, roll = Camera.settled_pose()
		settled = ok_pose
		if settled then
			Raster.override_pose(x, y, z, pitch, yaw, fov, roll)
		end
	end
	Fx.build(dt, ctx, cfg, if settled then view_factor else 0)
	Raster.end_frame(dt)

	-- Arrows and the road band are game objects: they never touch the raster.
	Props.tick(dt, ctx)
	Road.build(dt, ctx, cfg, Route.current(), arrow_factor)
	Arrows.build(dt, ctx, cfg, Route.current(), arrow_factor)

	Config.flush(dt)
end

local function hud_draw(name: string, fn, w: number, h: number)
	local ok, err = pcall(fn, w, h)
	if not ok then
		local text = name .. ": " .. tostring(err)
		if text ~= last_hud_error then
			last_hud_error = text
			Report.error("hud " .. text)
			vise.log("cinecam: hud failed: " .. text)
		end
	end
end

local function draw_game_menu(dt: number)
	if not vise.native.available() or Hud.overlay() then
		return
	end
	Hud.begin(dt)
	local w, h = Hud.viewport()
	hud_draw("menu", function()
		Menu.draw()
	end, w, h)
	Hud.finish()
end

vise.on_tick(function(dt: number)
	Hud.step(dt)
	local ok, err = pcall(tick, dt)
	if not ok then
		local text = tostring(err)
		if text ~= last_tick_error then
			last_tick_error = text
			Report.error("tick " .. text)
			vise.log("cinecam: tick failed: " .. text)
		end
	end
	local drawn, draw_err = pcall(draw_game_menu, dt)
	if not drawn then
		local text = "menu: " .. tostring(draw_err)
		if text ~= last_hud_error then
			last_hud_error = text
			Report.error("hud " .. text)
			vise.log("cinecam: hud failed: " .. text)
		end
	end
end)

-- Its own callback: an error above cannot leave the game in slow motion.
vise.on_tick(function()
	if vise.native.available() then
		Crash.guard()
	end
end)

vise.ui.on_hud(function()
	Hud.note_overlay()
	if not Hud.overlay() then
		return
	end
	local w, h = Hud.viewport()
	Raster.set_viewport(w, h)
	hud_draw("arrows", function()
		Raster.draw()
	end, w, h)
	hud_draw("streaks", Fx.draw_over, w, h)
	hud_draw("menu", function()
		Menu.draw()
	end, w, h)
end)
