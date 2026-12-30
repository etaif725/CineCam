--!nonstrict
-- CineCam V3 for VISE 1.x and later.
--
-- A fully tunable driving camera (the Vanilla close look by default), neon turn chevrons and a road band
-- driven by the GPS route (pink for missions, light blue for the player waypoint), a graceful handoff to
-- the game's own camera while aiming or shooting from a vehicle, and an in-game menu.
--
-- F2 opens the menu, F3 toggles the camera (both rebindable in the menu). The
-- same settings are also in VISE Menu under Extensions & Custom Menus.
-- Camera natives and the vehicle instruments run in on_tick. The overlay draws arrows, streaks and the menu.
-- Vehicle HUD v4f uses the kit cluster layout and transparent lamps.
-- When VISE skipped the overlay, the same tick draws the menu with the VISE UI kit.

local VERSION = "3.0.0"
local Config = require("cinecam_config")
local Camera = require("cinecam_camera")
local Collision = require("cinecam_collision")
local Combat = require("cinecam_combat")
local Route = require("cinecam_route")
local Motion = require("cinecam_motion")
local Drive = require("cinecam_drive")
local Traffic = require("cinecam_traffic")
local Cinema = require("cinecam_cinema")
local Raster = require("cinecam_raster")
local Arrows = require("cinecam_arrows")
local Road = require("cinecam_road")
local Signals = require("cinecam_signals")
local Hazards = require("cinecam_hazards")
local Props = require("cinecam_props")
local Menu = require("cinecam_menu")
local Preview = require("cinecam_menu_preview")
local Hud = require("cinecam_hud")
local DriveHud = require("cinecam_drive_hud")
local ViseMenu = require("cinecam_vise_menu")
local Presets = require("cinecam_presets")
local PicturePresets = require("cinecam_picture_presets")
local HudPresets = require("cinecam_hud_presets")
local Scenarios = require("cinecam_scenarios")
local Dynamics = require("cinecam_dynamics")
local Fx = require("cinecam_fx")
local Picture = require("cinecam_picture")
local Profile = require("cinecam_profile")
local Scene = require("cinecam_scene")
local Crash = require("cinecam_crash")
local Report = require("cinecam_report")
local Diagnostics = require("cinecam_diagnostics")
local Readings = require("cinecam_readings")
local Features = require("cinecam_features")
local TRACE_DRIVE = false
if TRACE_DRIVE then Diagnostics.start_drive() end
local I18n = require("cinecam_i18n")
local IN_VEHICLE_TRUST_SECONDS = 3.0

Config.load()

local clock = 0.0
local was_in_vehicle = false
local pending_restore = false
-- A shop or garage that stood CineCam down keeps it down until the car is out of the interior.
local held_inside, garage_paused = false, false

local hot = vise.hot.take()
if type(hot) == "table" then
	Camera.adopt(hot.camera)
	Props.adopt(hot.props)
	Hazards.adopt(hot.hazards)
	DriveHud.adopt(hot.driveHud)
	was_in_vehicle = hot.was_in_vehicle == true
	held_inside = hot.held_inside == true
	Presets.load() -- a script edit: keep the look on screen, unsaved changes included
	PicturePresets.load()
	HudPresets.load()
	Scenarios.load()
	Report.begin(VERSION, hot.report)
else
	Profile.startup() -- a fresh start: the saved settings, or the preset last loaded or saved
	Report.begin(VERSION)
end
vise.hot.keep(function()
	return { camera = Camera.export(), was_in_vehicle = was_in_vehicle, held_inside = held_inside or garage_paused,
		props = Props.export(), hazards = Hazards.export(), driveHud = DriveHud.export(), report = Report.export() }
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
	stunt = false, -- the game owns the entire stunt jump, including inputs and HUD
	boat = false, -- boats and jet skis: no reverse flip (they bob and drift backwards)
	phone = false, -- the phone is out: the game's own first-person phone view takes over
	focus = false, -- LS + RS or a highlight: the gameplay camera owns the view
	focus_taken = false, -- the game had already taken the screen before we yielded
	rear_source = "none", -- which input asked for look-behind, for the log
	rear_was = false, -- rear_button on the last tick
	rear_button = false, -- look-behind after Focus, Quick Navigation and the Focus chord have had the press
	rear_hold = false, -- look-behind is down, including the short wait before the rear shot
	nitro = false, -- nitro is firing on the vehicle
	menu = false, -- the CineCam menu is open: the right stick navigates it instead of looking around
	nav = false, -- Quick Navigation or the cinematic camera has the view
	loadout = false, -- hold LB / Tab: the game's loadout wheel needs the game camera
	shop = false, -- mod shop or car shop: CineCam stands down completely
	garage = false, -- the car is in a garage interior: CineCam stands down completely
	driver = true, -- the player is in the driver seat
	gas = false, -- throttle held
	brake = false, -- brake or reverse held
	steer = 0.0, -- signed player input, positive right
	autodrive = false,
	drive_allowed = false,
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
local INPUT_VEH_MOVE_LR = 0xF1E2852C
local INPUT_VEH_LOOK_BEHIND = 0xCAE9B017 -- R3 or the player's own key
local INPUT_QUICK_NAVIGATION = 0xDE471B4D
local INPUT_OPEN_WHEEL_MENU = 0xAC4BD4F1 -- hold LB / Tab: loadout. A tap holsters.

local function control_held(hash: number, threshold: number?): boolean
	for _, pad in { 0, 2 } do
		-- The driving task can mask the normal action while the physical
		-- pedal is down. Read the unbound action for takeover as well.
		if threshold and Drive.needed() then
			local raw, pressure = native("PAD::GET_CONTROL_UNBOUND_NORMAL", "i32,u32->f32", pad, hash)
			if raw and type(pressure) == "number" and pressure >= threshold then return true end
		end
		local ok, value = native("PAD::GET_CONTROL_NORMAL", "i32,u32->f32", pad, hash)
		if ok and type(value) == "number" and value >= (threshold or 0.5) then
			return true
		end
		if native_true("PAD::IS_CONTROL_PRESSED", "i32,u32->b", pad, hash) then
			return true
		end
	end
	return false
end

local function axis_held(name: string, threshold: number): boolean
	local ok, value = pcall(vise.input.pad_axis, name)
	return ok and type(value) == "number" and value >= threshold
end

-- Use the player's steering action, not the road wheel angle. The latter
-- also moves under AI control and would immediately cancel its own trip.
local function steering(): number
	local ok, x = pcall(vise.input.pad_axis, "LX")
	local value = if ok and type(x) == "number" and x == x then x else 0
	local read, action = native("PAD::GET_CONTROL_NORMAL", "i32,u32->f32", 0, INPUT_VEH_MOVE_LR)
	if read and type(action) == "number" and math.abs(action) > math.abs(value) then
		value = action
	end
	if Drive.needed() then
		local raw, steer = native("PAD::GET_CONTROL_UNBOUND_NORMAL", "i32,u32->f32", 0, INPUT_VEH_MOVE_LR)
		if raw and type(steer) == "number" and math.abs(steer) > math.abs(value) then value = steer end
	end
	return math.clamp(value, -1, 1)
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

-- A banner and a connected call can both report an open phone. A single
-- false handoff here would force an entire exit glide and camera rebuild.
local PHONE_VIEW_CONFIRM = 0.075
local phone_since = nil :: number?
local phone_vehicle = nil :: string?

local function reset_phone()
	phone_vehicle, phone_since = nil, nil
end

local function phone_view(ped: string): boolean
	if phone_vehicle ~= ctx.veh then
		reset_phone()
		phone_vehicle = ctx.veh
	end
	local gameui = vise.gameui
	local visible = false
	if gameui ~= nil and gameui.phone ~= nil then
		local ok, open = pcall(gameui.phone.is_open)
		visible = ok and open == true
	end
	local active = native_true("MOBILE::_IS_PED_MOBILE_PHONE_ACTIVE", "h->b", ped)
	local task = native_true("PED::IS_PED_RUNNING_MOBILE_PHONE_TASK", "h,b->b", ped, false)
	-- In-car apps can enter first person without an open UI flag. The
	-- phone task stays up even when ACTIVE drops while browsing contacts.
	local using_phone = visible or active or task
	local cell = using_phone and native_true("MOBILE::_IS_CELL_CAM_ACTIVE_FOR_PED", "h->b", ped)
	local first = using_phone and native_true("CAMERA::IS_FIRST_PERSON_CAMERA_ACTIVE", "->b")
	ctx.phone_ui, ctx.phone_active, ctx.phone_task = visible, active, task
	ctx.phone_first, ctx.phone_camera = first, cell
	if not first then
		phone_since = nil
	elseif phone_since == nil then
		phone_since = clock
		-- Release any crash slow motion immediately, independently of the lens.
		Crash.release()
	end
	-- In its first-person phone view the game hides the driver's head and body. From a chase
	-- shot that is an empty car with an arm holding a phone, so the game has to get the screen.
	-- CineCam owns the screen here, so never wait for another camera to show up first.
	return cell or (phone_since ~= nil and clock - phone_since >= PHONE_VIEW_CONFIRM)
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
	if phone_view(ped) then
		Crash.release()
		phone_held = true
	elseif phone_held and game_view_on() then
		phone_held = false
	end
	return phone_held
end

-- Release the script camera on the first Focus frame. Driving highlights
-- can outlast both stick clicks without ever setting the ability flags.
local FOCUS_RELEASE_DELAY = 0.15
local HIGHLIGHT_TIME_RATIO = 0.92
local FOCUS_METER_DROP = 0.002
local HIGHLIGHT_WINDOW = 0.15
local HIGHLIGHT_SETTLE = 0.55
local HIGHLIGHT_LIMIT = 30
-- Once a highlight has really slowed the game, this much continuous normal time ends it. It
-- has to outlast the full-speed gaps of about ten frames that a highlight can have.
local NORMAL_WINDOW = 0.20
local NORMAL_RATIO = 0.975
local pace_host, pace_game = {}, {}
local pace_confirmed = false
local highlight_start = nil :: number?
local highlight_game, highlight_real = 0, 0
local highlight_ratio = nil :: number?
-- A GameInput DualSense report can keep LS and RS down after the player let go.
-- Chord-only Focus with a normal clock cannot last past this, then the clicks
-- stay ignored until both go up.
local FOCUS_CHORD_CAP = 1.0
local focus_vehicle = nil
local focus_clock = 0
local focus_real = nil :: number?
local focus_until = -math.huge
local focus_strong_at = -math.huge
local focus_why = ""
local consumed_rs = false
-- The two clicks of the Focus chord rarely land on the same frame. Without this wait, R3
-- first showed the rear view for a frame or two before Focus.
local RS_CHORD_WAIT = 0.04
local rs_t = 0.0
local focus_meter = nil :: number?
local chord_held = 0.0
local chord_stuck = false
local focus_on = false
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

-- Compare game time with elapsed host ticks over a window. A frame-rate
-- change shortens both. A highlight can slow only the game by as little
-- as 20%. A normal window must not disarm the next one during a dropout.
local function driving_highlight(dt: number, new_chord: boolean): boolean
	if new_chord then
		highlight_start = focus_clock
		highlight_game, highlight_real, highlight_ratio = 0, 0, nil
	end
	if not highlight_start then
		return false
	end
	if focus_clock - highlight_start >= HIGHLIGHT_LIMIT then
		highlight_start = nil
		return false
	end
	local frame = read_frame()
	if frame then
		highlight_real += dt
		highlight_game += frame
		if highlight_real >= HIGHLIGHT_WINDOW then
			highlight_ratio = highlight_game / highlight_real
			highlight_game, highlight_real = 0, 0
			return highlight_ratio < HIGHLIGHT_TIME_RATIO
		end
	end
	return false
end

-- True once Focus has been seen working and game time then ran normally for a full window.
local function focus_ended(dt: number, holding: boolean, live: boolean): boolean
	local frame = if holding then read_frame() else nil
	if not frame then
		if not holding then
			table.clear(pace_host)
			table.clear(pace_game)
			pace_confirmed = false
		end
		return false
	end
	table.insert(pace_host, dt)
	table.insert(pace_game, frame)
	local host, game = 0, 0
	for i = 1, #pace_host do
		host += pace_host[i]
		game += pace_game[i]
	end
	while host - pace_host[1] >= NORMAL_WINDOW do
		host -= table.remove(pace_host, 1) :: number
		game -= table.remove(pace_game, 1) :: number
	end
	if host < NORMAL_WINDOW - 1e-6 then
		pace_confirmed = pace_confirmed or live
		return false
	end
	local ratio = game / host
	pace_confirmed = pace_confirmed or live or ratio < HIGHLIGHT_TIME_RATIO
	return pace_confirmed and not live and ratio >= NORMAL_RATIO
end

-- Do not start a return glide over a player still panning the game camera.
-- Only an existing stick chord arms this, never a normal chase look.
local function highlight_look(): boolean
	if not highlight_start or chord_stuck then return false end
	local ok_x, x = pcall(vise.input.pad_axis, "RX")
	local ok_y, y = pcall(vise.input.pad_axis, "RY")
	return (ok_x and type(x) == "number" and math.abs(x) > 0.20)
		or (ok_y and type(y) == "number" and math.abs(y) > 0.20)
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
		focus_real = nil
		ctx.focus_aim_cam, ctx.focus_free_aim = false, false
		ctx.aim_cam, ctx.free_aim = false, false
		focus_until = -math.huge
		focus_strong_at = -math.huge
		consumed_rs = false
		focus_meter = nil
		highlight_start, highlight_ratio = nil, nil
		chord_held = 0
		chord_stuck = false
		focus_on = false
		ctx.focus_taken = false
	end

	-- Keep the host tick used by the driving traces independent of the
	-- optional clock used for release deadlines.
	local host_dt = dt
	if vise.time ~= nil and vise.time.clock ~= nil then
		local ok, now = pcall(vise.time.clock)
		if ok and type(now) == "number" and now == now then
			if focus_real ~= nil and now > focus_real then
				dt = math.min(0.1, now - focus_real)
			end
			focus_real = now
		end
	end
	focus_clock += dt
	local was_held = focus_clock < focus_until
	local was_on = focus_on
	local ls = pad_down("LS")
	local rs = pad_down("RS")
	ctx.rs_down = rs
	local chord_now = ls and rs and not ctx.menu
	local new_chord = chord_now and chord_held == 0
	if not chord_now then
		chord_held = 0
		chord_stuck = false
	elseif not chord_stuck then
		chord_held += dt
	end

	local ability = native_true("PLAYER::IS_SPECIAL_ABILITY_ACTIVE", "h,i32->b", ctx.ped, 0)
	local interactive = ctx.player ~= nil and native_true("PLAYER::_IS_PLAYER_INTERACTIVE_FOCUSING", "i32->b", ctx.player)
	local slowed = driving_highlight(host_dt, new_chord)
	local draining = meter_draining()
	local focus_live = ability or interactive or draining
	-- A stuck click and unrelated slow motion must not keep each other alive.
	if chord_now and not chord_stuck and not focus_live and chord_held >= FOCUS_CHORD_CAP then
		local fresh = pad_just("LS") or pad_just("RS")
		if not fresh then
			chord_stuck = true
		end
	end
	local chord = chord_now and not chord_stuck
	local started = chord or ability or interactive
	local ended = focus_ended(host_dt, was_held or started, ability or interactive)
	if started or (was_held and draining) then
		focus_strong_at = focus_clock
		focus_until = focus_clock + (if highlight_start then HIGHLIGHT_SETTLE else FOCUS_RELEASE_DELAY)
		focus_why = if chord then "chord" elseif ability then "ability" elseif interactive then "interactive" else "meter"
	elseif was_held and ended and not highlight_look() then
		focus_until = focus_clock
	elseif was_held and slowed then
		focus_until = focus_clock + HIGHLIGHT_SETTLE
		focus_why = "driving highlight"
	elseif was_held and highlight_look() then
		focus_until = focus_clock + HIGHLIGHT_SETTLE
		focus_why = "stick look"
	end
	ctx.focus = focus_clock < focus_until
	focus_on = ctx.focus
	-- Focus can raise both flags for several seconds after the highlight.
	-- Ignore only the still-high signal, not a new aim press or a drive-by.
	local aim_cam = native_true("CAMERA::IS_AIM_CAM_ACTIVE", "->b")
	local free_aim = ctx.player ~= nil and native_true("PLAYER::IS_PLAYER_FREE_AIMING", "i32->b", ctx.player)
	-- An aim already active before Focus keeps ownership. Once a flag drops,
	-- its next rising edge belongs to the player again.
	ctx.focus_aim_cam = aim_cam and (ctx.focus_aim_cam or (ctx.focus and not ctx.aim_cam))
	ctx.focus_free_aim = free_aim and (ctx.focus_free_aim or (ctx.focus and not ctx.free_aim))
	ctx.aim_cam = aim_cam and not ctx.focus_aim_cam
	ctx.free_aim = free_aim and not ctx.focus_free_aim
	if not ctx.focus then
		ctx.focus_taken = false
		highlight_start = nil
	elseif not was_on then
		ctx.focus_taken = Scene.screen_taken(Camera.handle(), (Camera.settled_pose()))
		Crash.release()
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
		vise.log(string.format("cinecam: Focus released, last signal %s, %.1fs since input, game/host=%.2f, residual aim=%s free=%s",
			focus_why, focus_clock - focus_strong_at, highlight_ratio or -1, tostring(ctx.focus_aim_cam), tostring(ctx.focus_free_aim)))
	end

	-- The game's own look-behind control also covers a keyboard key. Releasing LS first, or
	-- pressing R3 on the marker overlay or loadout, must not become a rear shot.
	local by_control = control_held(INPUT_VEH_LOOK_BEHIND)
	local rear = rs or by_control
	consumed_rs = rear and (consumed_rs or chord or ctx.focus or ctx.nav or ctx.loadout or ctx.menu == true)
	rs_t = if rs then rs_t + dt else 0
	local waiting = rs and rs_t < RS_CHORD_WAIT and not ctx.rear_was
	ctx.rear_hold = rear and not consumed_rs
	ctx.rear_button = ctx.rear_hold and not waiting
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

-- Keep the camera's permissive fallback, but never change game time on a guessed seat.
local function is_driver(ped, veh): (boolean, boolean)
	local driver_seat = driver_seat_index(veh)
	if player_in_seat(ped, veh, driver_seat) or (driver_seat ~= -1 and player_in_seat(ped, veh, -1)) then
		driver_trust = true
		return true, true
	end
	local ok_seat, seat = native("PED::GET_SEAT_PED_IS_USING", "h->i32", ped)
	if ok_seat and type(seat) == "number" then
		if seat == driver_seat or seat == -1 then
			driver_trust = true
			return true, true
		end
		if seat >= 0 then
			log_passenger(native_true("VEHICLE::IS_TURRET_SEAT", "h,i32->b", veh, seat))
			return false, false
		end
	end
	-- Seat index unread: fall back to whoever sits in the driver seat.
	local ok, seat_ped = native("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", veh, driver_seat)
	if not ok then
		return true, false
	end
	local valid = vise.native.handle_valid(seat_ped)
	if valid and seat_ped == ped then
		driver_trust = true
		return true, true
	end
	local passenger = valid or driver_trust
	if passenger then
		log_passenger(false)
	end
	return not passenger, false
end

-- Story missions: shooting, aiming or a drive-by marks a scripted firefight. CineCam stays
-- off until it has been quiet for MISSION_CALM seconds.
local MISSION_CALM = 5.0
local mission_hot_until = -math.huge

local function mission_active(): boolean?
	local story = vise.story
	if story == nil or story.is_mission_active == nil then
		return nil
	end
	local ok, on, err = pcall(story.is_mission_active)
	return if ok and err == nil and type(on) == "boolean" then on else nil
end

local function mission_combat(): boolean
	if not ctx.in_vehicle or ctx.ped == nil or not ctx.mission then
		mission_hot_until = -math.huge
		return false
	end
	-- Focus can report an aim camera. That is not a firefight, and five quiet seconds after
	-- it would keep the game camera long after Focus ended.
	if native_true("PED::IS_PED_SHOOTING", "h->b", ctx.ped)
		or native_true("PED::IS_PED_DOING_DRIVEBY", "h->b", ctx.ped)
		or (not ctx.focus and ctx.aim_cam)
	then
		mission_hot_until = clock + MISSION_CALM
	end
	return clock < mission_hot_until
end

-- A repeated coordinate alone is not permission to predict. Check the vehicle's
-- actual transform once on the first repeat after motion. Accept it only if the
-- root moved by a plausible game step. Never advance a stationary or frozen car.
local function refresh_position()
	local veh = ctx.veh
	local ok, x, y, z = native("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", veh, 0, 0, 0)
	if not ok or type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" then return end
	local dx, dy, dz = x - ctx.px, y - ctx.py, z - ctx.pz
	local dist2 = dx * dx + dy * dy + dz * dz
	if not (dist2 > 0.0001 and dist2 < 30 * 30) then return end
	local live, frozen = native("ENTITY::_IS_ENTITY_FROZEN", "h->b", veh)
	if not live or frozen ~= false then return end
	local timed, step = native("MISC::GET_FRAME_TIME", "->f32")
	if not timed or type(step) ~= "number" or not (step > 0 and step <= 0.25) then return end
	local moving, vx, vy, vz = native("ENTITY::GET_ENTITY_VELOCITY", "h,i32->v3", veh, -1)
	if not moving or type(vx) ~= "number" or type(vy) ~= "number" or type(vz) ~= "number" then return end
	local ex, ey, ez = dx - vx * step, dy - vy * step, dz - vz * step
	if ex * ex + ey * ey + ez * ez < dist2 * 0.04 then
		ctx.px, ctx.py, ctx.pz = x, y, z
		ctx.refreshed = true
	end
end

-- The script can read the car one frame late while the game has already moved it. The
-- camera then sat a full step behind for a frame or more, and the car popped forward in
-- the shot. An open phone brings that about once a second. Heavy acceleration, a hard
-- stop and a crest at speed change the velocity quickly too, and that is still the same
-- road, not a crash. The game's own clock and the car's speed say how far it went, so
-- the missing step is carried until the coordinates catch up. A stall can hide two or
-- three frames, and a late streak can keep reporting the previous pose after the first
-- miss. Nothing is carried when the car stops, crashes, teleports or is frozen.
local LATE_START = 0.45 -- share of one step the coordinates must miss before this acts
local LATE_TRACK = 0.06 -- while a step is carried, smaller differences count too
local LATE_MAX = 3.2 -- never carry more than this many steps
local LATE_MISS = 1.7 -- a miss longer than this many steps is a teleport, not a delay
local LATE_FIT = 12 -- ordinary frames that must match the clock first
local LATE_FADE = 1.2 -- per second: a delay that stays eases out
local LATE_TURN = 4.0 -- radians per second: a faster spin is never carried

local late = { veh = nil :: any, x = 0.0, y = 0.0, z = 0.0, vx = 0.0, vy = 0.0, vz = 0.0,
	ox = 0.0, oy = 0.0, oz = 0.0, frame = nil :: number?, fit = 0,
	fx = 0.0, fy = 0.0, fz = 0.0, turn = 0.0, rise = 0.0, held = 0.0, beat = false,
	stall = 0 }

-- Coordinates can keep advancing and still be a frame behind. The transform
-- offset is the other reading of the same car. If that one has already taken
-- the missing step, use it. A stall can hide two or three frames, so the
-- offset may sit farther ahead of the stale read than one step. It still has
-- to be a plausible continuation of the last pose, or a teleport would yank
-- the camera. A late streak over a sharp crest otherwise keeps the previous
-- pitch and the car jumps when the nose drops.
local function catch_offset()
	if ctx.refreshed then return end
	local veh = ctx.veh
	local ok, x, y, z = native("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", veh, 0, 0, 0)
	if not ok or type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" then return end
	local dx, dy, dz = x - ctx.px, y - ctx.py, z - ctx.pz
	local dist2 = dx * dx + dy * dy + dz * dz
	if not (dist2 > 0.0001 and dist2 < 30 * 30) then return end
	local live, frozen = native("ENTITY::_IS_ENTITY_FROZEN", "h->b", veh)
	if not live or frozen ~= false then return end
	local timed, step = native("MISC::GET_FRAME_TIME", "->f32")
	if not timed or type(step) ~= "number" or not (step > 0 and step <= 0.25) then return end
	local moving, vx, vy, vz = native("ENTITY::GET_ENTITY_VELOCITY", "h,i32->v3", veh, -1)
	if not moving or type(vx) ~= "number" or type(vy) ~= "number" or type(vz) ~= "number" then return end
	local speed = math.sqrt(vx * vx + vy * vy + vz * vz)
	if speed < 3 then return end
	local dist = math.sqrt(dist2)
	local travel = speed * step
	if dist < travel * LATE_START or dist > travel * LATE_MAX then return end
	local along = (dx * vx + dy * vy + dz * vz) / speed
	if along < dist * 0.9 then return end
	local from_x, from_y, from_z = ctx.px, ctx.py, ctx.pz
	if late.veh == veh then
		from_x, from_y, from_z = late.x, late.y, late.z
	end
	local mx, my, mz = x - from_x, y - from_y, z - from_z
	local moved = math.sqrt(mx * mx + my * my + mz * mz)
	if moved > travel * LATE_MAX + 0.35 then return end
	if moved > 0.0001 then
		local along_move = (mx * vx + my * vy + mz * vz) / speed
		if along_move < moved * 0.85 then return end
	end
	-- Stale coordinates can sit behind the last live pose. Compare progress
	-- along the velocity, not the unsigned distance, or a two-frame stall
	-- looks like the coordinates moved farther than the transform.
	local coord_along = ((ctx.px - from_x) * vx + (ctx.py - from_y) * vy + (ctx.pz - from_z) * vz) / speed
	local offset_along = (mx * vx + my * vy + mz * vz) / speed
	if offset_along < coord_along + travel * LATE_START then return end
	ctx.px, ctx.py, ctx.pz = x, y, z
	ctx.refreshed = true
end

local function wrap_angle(a: number): number
	return (a + math.pi) % (2 * math.pi) - math.pi
end

-- The car's heading is read with its position, so a late position comes with a late heading.
-- In a turn the camera then paused for a frame and swung twice as far on the next.
local function steady_heading(known: boolean, passed: number, step: number)
	local fx, fy, fz = ctx.fx, ctx.fy, ctx.fz
	local same = fx == late.fx and fy == late.fy and fz == late.fz
	local yaw = math.atan2(-fx, fy)
	local was = math.atan2(-late.fx, late.fy)
	local was_z = late.fz
	late.fx, late.fy, late.fz = fx, fy, fz
	if not known or passed < 0 or passed > 1 or step <= 0 or step > 0.25 then
		late.turn, late.rise, late.held = 0, 0, 0
		return
	end
	if passed == 1 then
		local speed = math.sqrt(late.vx * late.vx + late.vy * late.vy + late.vz * late.vz)
		local behind = ctx.late > speed * step * LATE_START
		if same and behind and (late.turn ~= 0 or late.rise ~= 0) then
			late.held += step
		else
			local span = step + late.held
			local turn = wrap_angle(yaw - was) / span
			local rise = (fz - was_z) / span
			if math.abs(turn) > LATE_TURN or math.abs(rise) > LATE_TURN then
				turn, rise = 0, 0
			end
			late.turn, late.rise, late.held = turn, rise, 0
		end
	end
	if late.held > 0 and late.held <= 0.1 then
		local a = late.turn * late.held
		local c, s = math.cos(a), math.sin(a)
		-- RAGE yaw turns counter-clockwise, the same way as an ordinary rotation.
		ctx.fx, ctx.fy = fx * c - fy * s, fx * s + fy * c
		ctx.fz = math.clamp(fz + late.rise * late.held, -1, 1)
	end
end

local function steady_position()
	local veh, x, y, z = ctx.veh, ctx.px, ctx.py, ctx.pz
	ctx.sx, ctx.sy, ctx.sz = x, y, z -- as the game reported it, for the recorders
	local ok_t, step = native("MISC::GET_FRAME_TIME", "->f32")
	local ok_f, frame = native("MISC::GET_FRAME_COUNT", "->i32")
	local ok_v, vx, vy, vz = native("ENTITY::GET_ENTITY_VELOCITY", "h,i32->v3", veh, -1)
	ctx.frozen = ok_t and step == 0
	if not (ok_t and ok_f and ok_v) or type(step) ~= "number" or type(frame) ~= "number"
		or type(vx) ~= "number" or type(vy) ~= "number" or type(vz) ~= "number" then
		late.veh = nil
		return
	end
	local mx, my, mz = x - late.x, y - late.y, z - late.z
	local known = late.veh == veh and late.frame ~= nil
	local passed = if known then frame - (late.frame :: number) else 0
	ctx.game_frame = frame
	local prev_vx, prev_vy, prev_vz = late.vx, late.vy, late.vz
	late.veh, late.frame = veh, frame
	late.x, late.y, late.z = x, y, z
	late.vx, late.vy, late.vz = vx, vy, vz
	if not known or passed < 0 or passed > 1 or step <= 0 or step > 0.25 then
		late.ox, late.oy, late.oz = 0, 0, 0
		late.beat = false
		late.stall = 0
		late.fit = if known then late.fit else 0
		steady_heading(false, passed, step)
		return
	end
	if passed == 1 then
		ctx.game_step = step
		ctx.late_beat = late.beat
		late.beat = false
		local speed = math.sqrt(vx * vx + vy * vy + vz * vz)
		local prev_speed = math.sqrt(prev_vx * prev_vx + prev_vy * prev_vy + prev_vz * prev_vz)
		local travel = speed * step
		-- How much of this frame's travel the coordinates are missing.
		local rx, ry, rz = vx * step - mx, vy * step - my, vz * step - mz
		local miss = math.sqrt(rx * rx + ry * ry + rz * rz)
		local moved = math.sqrt(mx * mx + my * my + mz * mz)
		local carried = late.ox ~= 0 or late.oy ~= 0 or late.oz ~= 0
		-- A crest or a hard pedal changes velocity without leaving the road. A crash
		-- drops speed or turns the car around, and that still clears the carry.
		local crash = (prev_speed - speed) > 1.5 + prev_speed * 0.12
			or (prev_speed > 3 and speed > 3 and vx * prev_vx + vy * prev_vy + vz * prev_vz < 0)
		if moved < travel * 0.35 then
			late.stall += 1
		else
			late.stall = 0
		end
		-- A stopped car can keep a leftover speed. A real stall catches up within
		-- three frames; longer than that is not a late read.
		if speed < 3 or crash or late.stall > 3 or miss > travel * LATE_MISS then
			late.ox, late.oy, late.oz, late.fit, late.stall = 0, 0, 0, 0, 0
		elseif miss > travel * (if carried then LATE_TRACK else LATE_START) then
			local along = (rx * vx + ry * vy + rz * vz) / speed
			local nx, ny, nz = late.ox + rx, late.oy + ry, late.oz + rz
			local live, frozen = native("ENTITY::_IS_ENTITY_FROZEN", "h->b", veh)
			if late.fit >= LATE_FIT and math.abs(along) > miss * 0.9 and live and frozen == false
				and math.sqrt(nx * nx + ny * ny + nz * nz) <= travel * LATE_MAX then
				late.ox, late.oy, late.oz = nx, ny, nz
				ctx.late_beat, late.beat = true, true
			else
				late.ox, late.oy, late.oz, late.fit = 0, 0, 0, 0
			end
		else
			late.fit = math.min(late.fit + 1, 60)
			local keep = math.exp(-LATE_FADE * step)
			late.ox, late.oy, late.oz = late.ox * keep, late.oy * keep, late.oz * keep
		end
		if late.ox * late.ox + late.oy * late.oy + late.oz * late.oz < 1e-6 then
			late.ox, late.oy, late.oz = 0, 0, 0
		end
	end
	ctx.late = math.sqrt(late.ox * late.ox + late.oy * late.oy + late.oz * late.oz)
	ctx.px, ctx.py, ctx.pz = x + late.ox, y + late.oy, z + late.oz
	steady_heading(true, passed, step)
end

-- A late read comes with an early tick, and the tick after it comes late. The game's own
-- frames stay even through both. The camera runs on the game's clock for those frames, or
-- its follow and its measure of the car's speed stutter. Slow motion keeps the real clock.
local function camera_step(dt: number): number
	local game = ctx.game_step
	if game == nil or not ctx.late_beat or game < dt * 0.4 or game > dt * 2.5 then
		return dt
	end
	return math.clamp(game, 0.0005, 0.1)
end

local function read_context(dt: number)
	local last_vehicle, was_moving = ctx.veh, ctx.was_moving
	ctx.refreshed, ctx.check_position, ctx.was_moving = false, false, false
	ctx.clock = clock
	ctx.stand_reason = nil
	ctx.stunt = false
	ctx.in_vehicle = false
	ctx.driver = true
	ctx.veh = nil
	ctx.phone = false
	ctx.focus = false
	ctx.rear_button = false
	ctx.rear_hold = false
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
	if last_vehicle == veh then
		ctx.was_moving = x ~= ctx.raw_x or y ~= ctx.raw_y or z ~= ctx.raw_z
		ctx.check_position = was_moving and not ctx.was_moving
	end
	ctx.veh = veh
	ctx.px, ctx.py, ctx.pz = x, y, z
	ctx.raw_x, ctx.raw_y, ctx.raw_z, ctx.late = x, y, z, 0
	ctx.game_frame, ctx.game_step, ctx.late_beat = nil, nil, false
	ctx.frozen = false
	ctx.sx, ctx.sy, ctx.sz = x, y, z
	ctx.fx, ctx.fy = fx, fy
	ctx.fz = if type(fz) == "number" and fz - fz == 0 then fz else 0
	ctx.in_vehicle = true
	ctx.stunt = Scene.stunt_active(clock, Camera.handle())
	if ctx.stunt then
		return
	end
	ctx.driver, ctx.driver_confirmed = is_driver(ped, veh)
	ctx.boat = native_true("PED::IS_PED_IN_ANY_BOAT", "h->b", ped) -- verified "h->b" on 1.0.2.1
	ctx.phone = read_phone(ped)
	ctx.nitro = native_true("VEHICLE::IS_NITROUS_ACTIVE", "h->b", veh)
	-- Hand control back on a light pedal press. Keep the existing half-travel
	-- threshold for ordinary camera effects and reverse detection.
	local pedal = if Drive.needed() then 0.12 else 0.5
	ctx.gas = control_held(INPUT_VEH_ACCELERATE, pedal) or axis_held("RT", pedal)
	ctx.brake = control_held(INPUT_VEH_BRAKE, pedal) or axis_held("LT", pedal)
end

-- Yield on entry. Only debounce the exit: a shop can move the car, unlock
-- the doors or change interiors while it sets up the next preview.
-- These locations also report unlocked, moving vehicles during previews.
-- Unlisted locations use the same generic entrance checks below.
local garage = {
	rooms = { [157953] = true, [293633] = true, [402433] = true },
	clear_time = 0,
}
local SHOP_RELEASE = 0.25
local shop_gone = math.huge
local shop_logged = false
local shop_probe = ""
-- Yield at the garage doorway, but ignore high-speed tunnel entries even
-- when traffic slows inside. Explicit shop signals take priority.
local GARAGE_ENTRY_MAX = 12.0 -- m/s
local GARAGE_RELEASE = 0.8
local outside_for = 0.0
local garage_room = 0
local stood_down = false

local function truthy(v: any): boolean
	return v == true or v == 1
end

-- The valid interior the car (or the player) is in, or 0 outside.
local function current_interior(): number
	local ok_interior, interior
	if ctx.veh ~= nil then
		ok_interior, interior = native("INTERIOR::GET_INTERIOR_FROM_ENTITY", "h->i32", ctx.veh)
	end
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

local function shop_condition(interior: number): boolean
	if not ctx.in_vehicle or ctx.veh == nil then
		garage.vehicle, garage.lock = nil, nil
		return false
	end
	if not shop_logged then
		shop_logged = true
		vise.log("cinecam: mod shop check uses freeze, engine, speed, interior and door lock")
	end

	local ok_speed, speed = native("ENTITY::GET_ENTITY_SPEED", "h->f32", ctx.veh)
	ctx.hud_speed = if ok_speed and type(speed) == "number" and speed >= 0 and speed < math.huge then speed else nil
	local ok_stopped, stopped_native = native("VEHICLE::IS_VEHICLE_STOPPED", "h->b", ctx.veh)
	local stopped = (ok_speed and type(speed) == "number" and speed <= 0.6) or (ok_stopped and truthy(stopped_native))
	-- In the live shop sequence the same car goes from unlocked to locked
	-- outside, then the game starts its shot, then the interior appears.
	-- A car that was already locked must not trip this at every red light.
	local ok_lock, lock = native("VEHICLE::GET_VEHICLE_DOOR_LOCK_STATUS", "h->i32", ctx.veh)
	local locked = ok_lock and type(lock) == "number" and lock >= 2
	local door_entry = garage.vehicle == ctx.veh and garage.lock == 1 and lock == 2
		and (stopped or (ctx.hud_speed ~= nil and ctx.hud_speed <= GARAGE_ENTRY_MAX))
	garage.vehicle, garage.lock = ctx.veh, if ok_lock then lock else nil
	if not stopped and interior == 0 and not door_entry then
		return false
	end

	local ok_frozen, frozen = native("ENTITY::_IS_ENTITY_FROZEN", "h->b", ctx.veh)
	if not ok_frozen then
		ok_frozen, frozen = native("ENTITY::_IS_ENTITY_FROZEN", "h,i32->b", ctx.veh, 0)
	end
	local ok_engine, engine = native("VEHICLE::GET_IS_VEHICLE_ENGINE_RUNNING", "h->b", ctx.veh)
	local inside = interior ~= 0

	local frozen_now = ok_frozen and truthy(frozen)
	local engine_off = ok_engine and not truthy(engine)
	local shop = garage.rooms[interior] == true or door_entry or (inside and (frozen_now or locked))
		or (stopped and (frozen_now or (engine_off and (inside or locked))))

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

local function read_shop(dt: number)
	-- A missing vehicle handle during customization does not mean the player
	-- left the building. Follow the player's interior until the visit ends.
	local room = if ctx.in_vehicle or held_inside then current_interior() else 0
	local shop = shop_condition(room)
	local entered = room ~= garage_room
	garage_room = room
	shop_gone = if shop then 0 else shop_gone + dt
	ctx.shop = shop_gone < SHOP_RELEASE
	if room ~= 0 then
		outside_for = 0
		if shop or (entered and ctx.in_vehicle and (garage_paused or (ctx.hud_speed or 0) <= GARAGE_ENTRY_MAX)) then
			held_inside = true
		end
	elseif held_inside then
		outside_for += dt
		if outside_for >= GARAGE_RELEASE then
			held_inside, outside_for = false, 0
		end
	end
	ctx.garage = held_inside
end

-- The override preset loads on every vehicle class while it is on.
local function toggle_override()
	local _, message = Presets.toggle_override()
	Menu.toast(message)
	vise.log("cinecam: " .. message)
end

-- Picture controls stay on the sliders. End only flips them on and off.
local function toggle_picture()
	if Config.get("cam_framing_only") then
		Menu.toast(I18n.t("desc.framing_only"))
		return
	end
	if Config.get("picture_enabled") == true then
		Config.set("picture_enabled", false)
		Menu.toast(I18n.t("toast.picture_off"))
		vise.log("cinecam: picture off")
		return
	end
	if Picture.available() ~= true then
		Menu.toast(I18n.t("toast.picture_unavailable"))
		return
	end
	Config.set("picture_compare", false)
	Config.set("picture_enabled", true)
	Menu.toast(I18n.t("toast.picture_on"))
	vise.log("cinecam: picture on")
end

local function stop_trip()
	Menu.update_drive_offer(Drive,0,nil,false)
	Signals.release()
	Hazards.pause()
	Motion.reset()
	Route.reset()
	ctx.motion, ctx.preview = nil, nil
	ctx.autodrive, ctx.drive_allowed = false, false
	if Drive.needed() then
		local message = Drive.stop()
		-- A blocked vehicle or scene can cancel a queued Start before
		-- Drive.tick sees it. Don't leave F2 capturing controls in silence.
		Menu.release_drive_input(true)
		ctx.menu = false
		Menu.toast(I18n.t(message or "drive.unavailable"))
	end
end

local function restore_all()
	stop_trip()
	Hazards.release("mods restored")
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
	DriveHud.hide(true)
	stop_trip()
	Crash.release()
	Picture.release()
	Hud.release_sheets()
	if reason == "reload" then
		return -- the new version adopted the camera and the objects through vise.hot
	end
	Hazards.release("script removed")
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
Menu.set_info("picture", Picture.status)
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
		motion = Dynamics.status(),
		fx = Fx.status(),
		picture = Picture.status(),
		combat = Combat.status(),
		scene = Scene.status(),
		route = Route.status(),
		turn = Arrows.status(),
		road = Road.status(),
		signals = Features.status("signals"),
		hazards = Features.status("hazards"),
		objects = Props.status(),
		projection = Raster.status(),
		raster = Raster.span_status(),
		vise_menu = ViseMenu.status(),
		preset = Features.preset(Presets.active_key()),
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

Menu.toggle_view = toggle_view
-- VISE Menu pages are added one at a time after load so the callback stays in budget.
ViseMenu.prepare({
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
local lost_view_time, view_retried = 0, false

local function yield_view(foreign: boolean)
	Traffic.resetView()
	stop_trip()
	Camera.yield_to_scene(foreign)
	Combat.reset()
	Arrows.reset()
	Road.reset()
	Props.park_all()
	Fx.reset()
	Raster.clear()
end

-- Run before any menu, hotkey, Focus or driving input. A shop camera may
-- already be rendering, in which case only destroy our own handle.
local function yield_to_garage(dt, cfg)
	read_shop(dt)
	local inside = cfg.garage_off and (ctx.shop or ctx.garage)
	if not inside and garage_paused and cfg.garage_off and ctx.in_vehicle then
		-- Room 0 and a one-frame glimpse of gameplay can both occur between
		-- shop shots. Wait for continuous gameplay after leaving the room.
		garage.clear_time = if Scene.shop_exit_ready() then garage.clear_time + dt else 0
		inside = garage.clear_time < 0.45
	else
		garage.clear_time = 0
	end
	if not inside then
		if garage_paused then
			vise.log(string.format("cinecam: garage released, stock view steady %.2fs", garage.clear_time))
			garage.clear_time = 0
		end
		garage_paused = false
		return false
	end
	ctx.stand_reason = if ctx.shop then "shop" else "garage"
	if not garage_paused or Camera.handle() ~= nil or Camera.rendering() then
		garage_paused = true
		local own = Camera.handle()
		-- Only touch the global render switch if our camera is positively
		-- on screen. A stale handle or failed read is not proof of ownership.
		local showing = own ~= nil and native_true("CAMERA::IS_CAM_RENDERING", "i32->b", own)
		Menu.release_drive_input(true)
		Preview.update(ctx, nil, "studio.handoff", true, false)
		ctx.menu, ctx.rear_was = false, false
		nav_held, loadout_held, rs_t = 0, 0, 0
		phone_held, focus_vehicle = false, nil
		reset_phone()
		Props.take_adopted()
		yield_view(not showing)
		Hazards.release("garage")
		Report.note("stand", ctx.stand_reason)
		local remaining = "none on entry"
		if own ~= nil then
			local ok, exists = native("CAMERA::DOES_CAM_EXIST", "i32->b", own)
			remaining = if ok then tostring(exists) else "unknown"
		end
		vise.log(string.format("cinecam: standing down (%s) interior=%d own_on_screen=%s own_exists_after=%s",
			ctx.stand_reason, garage_room, tostring(showing), remaining))
	end
	Config.flush(dt)
	return true
end

local effects_paused = false
local hud_class
-- The vehicle HUD stays up in free roam and missions. Camera handoffs for the
-- phone, Focus, highlight, drive-by and Dead Eye do not hide it. Cutscenes,
-- fades, stunts, garages and shops still do.
local function note_drive_hud()
	local cfg = Config.values
	if not cfg.drive_hud_enabled or Menu.panel_visible() then return end
	if not ctx.in_vehicle or not ctx.driver_confirmed or ctx.mission == nil then return end
	if ctx.stunt or garage_paused or ctx.shop or ctx.garage then return end
	if native_true("ANIMSCENE::_IS_CUTSCENE_PLAYING", "->b")
		or native_true("CAMERA::IS_SCREEN_FADED_OUT", "->b")
		or native_true("CAMERA::IS_SCREEN_FADING_OUT", "->b")
		or native_true("CAMERA::IS_SCREEN_FADING_IN", "->b") then
		return
	end
	if Scene.active() then
		local why = Scene.reason()
		if why == "cutscene" or why == "screen fade" or why == "stunt jump" or why == "scripted camera" then
			return
		end
	end
	hud_class = Camera.measured_category()
end

local function tick(dt: number)
	hud_class = nil
	local raw_dt = dt
	ctx.trace = nil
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

	local was_stunt = ctx.stunt
	read_context(dt)
	if not ctx.stunt and yield_to_garage(dt, cfg) then return end
	if not ctx.in_vehicle then
		phone_held = false
		reset_phone()
	end
	if ctx.in_vehicle and not was_in_vehicle then
		Camera.set_desired(cfg.cam_enabled and cfg.cam_mode == "auto")
	elseif not ctx.in_vehicle and was_in_vehicle then
		Camera.set_desired(false)
		-- Getting out drops CineCam's driving work. Destination hazards
		-- still run later this tick and can switch the lights on.
		stop_trip()
		Arrows.reset()
		Road.reset()
		Props.park_all()
		Fx.reset()
		Raster.clear()
	end
	was_in_vehicle = ctx.in_vehicle

	-- The stunt minigame owns all inputs, even on the first tick. Bypass
	-- menu capture and hotkeys as well as navigation, Focus and combat.
	if ctx.stunt then
		if not was_stunt then
			if Menu.is_open() then
				Menu.close(true)
			end
			ctx.menu, ctx.rear_was = false, false
			nav_held, loadout_held, rs_t = 0, 0, 0
			phone_held, focus_vehicle = false, nil
			reset_phone()
			yield_view(Scene.foreign_camera())
			vise.log("cinecam: scene yield (stunt jump)")
		end
		return
	end

	if Menu.is_open() or Config.bind_pressed(cfg.menu_key) then
		local category = if ctx.in_vehicle then Camera.refresh_class() else nil
		local reason = if not category then "toast.vehicle" elseif not cfg.cam_enabled or not Camera.desired() then "studio.handoff" else nil
		Preview.update(ctx, category, reason,
			stood_down or scene_yielded or ctx.phone or ctx.shop or ctx.garage or ctx.focus or
			(ctx.in_vehicle and (not category or (not ctx.driver and not cfg.passenger_cam))), Menu.is_open())
	end
	ViseMenu.tick(dt)
	local menu_used = Menu.tick(dt)
	if Menu.take_preview() and ctx.in_vehicle and cfg.cam_enabled and cfg.cam_mode == "auto" then
		Camera.set_desired(true)
		view_retried = false
		vise.log("cinecam: preview " .. tostring(Presets.active_key()) .. " FX=" .. tostring(cfg.fx_strength))
	end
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
	if not menu_used and not Menu.is_open() and Config.bind_pressed(cfg.picture_key) then
		last_bind = "picture"
		toggle_picture()
	end
	Scenarios.flush()

	ctx.menu = Menu.is_open()
	ctx.steer = if ctx.in_vehicle and not ctx.menu then steering() else 0
	if ctx.menu and not Drive.needed() then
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
	-- Passenger and gunner seats, unsupported vehicles and mission firefights.
	-- Vehicle exclusions take priority over passenger mode and preset overrides.
	local stand_why = nil
	if ctx.in_vehicle then
		ctx.mission = mission_active()
		if Camera.vanilla_only(ctx) then
			stand_why = "unsupported vehicle"
		elseif not ctx.driver and not cfg.passenger_cam then
			stand_why = "passenger seat"
		elseif mission_combat() then
			stand_why = "mission combat"
		end
	end
	if stand_why ~= nil then
		Preview.update(ctx, nil, "studio.handoff", true, ctx.menu)
		ctx.stand_reason = stand_why
		if stood_down and Drive.needed() then stop_trip() end
		if not stood_down then
			stood_down = true
			Report.note("stand", stand_why)
			vise.log("cinecam: standing down (" .. stand_why .. ")")
			yield_view(Scene.screen_taken(Camera.handle(), (Camera.settled_pose())))
		end
		-- Mission firefights hand the camera back. The vehicle HUD stays up.
		if stand_why == "mission combat" then
			if ctx.in_vehicle then
				ctx.motion = Motion.update(if raw_dt > 0.1 then raw_dt else dt, ctx)
			end
			note_drive_hud()
		end
		Props.tick(dt, ctx)
		Config.flush(dt)
		return
	elseif stood_down then
		stood_down = false
		vise.log("cinecam: back after standing down")
	end

	-- A cutscene or scripted scene: everything CineCam draws or renders stands down at once,
	-- like the phone, whatever the combat settings say. Focus, markers and the
	-- loadout use the handoff state machine below.
	local in_scene, scene_started = Scene.tick(ctx, Camera.handle(), Camera.rendering(), (Camera.settled_pose()), ctx.focus == true)
	if not ctx.in_vehicle then
		focus_vehicle = nil
		focus_on = false
	end
	local game_handoff = ctx.focus or ctx.nav or ctx.loadout or ctx.phone
	local scene_why = Scene.reason()
	local hard_scene = in_scene and (scene_why == "cutscene" or scene_why == "screen fade")
	if in_scene and (hard_scene or Scene.foreign_camera() or not game_handoff) then
		Preview.update(ctx, nil, "studio.handoff", true, ctx.menu)
		if scene_yielded and Drive.needed() then stop_trip() end
		if scene_started or not scene_yielded then
			if not scene_yielded then
				scene_yielded = true
				vise.log("cinecam: scene yield (" .. tostring(scene_why) .. ")")
			end
			yield_view(Scene.foreign_camera())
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
	if Diagnostics.drive and ctx.in_vehicle and Camera.rendering() then
		Diagnostics.drive_step(ctx, nil, raw_dt)
	end
	if ctx.check_position and Camera.rendering() then
		refresh_position()
		ctx.was_moving = ctx.refreshed
	end
	-- Both camera paths need the vehicle sample from the frame being drawn.
	if ctx.in_vehicle and Camera.rendering() then
		catch_offset()
		steady_position()
	else
		late.veh = nil
	end
	local suspended, ease_ms, arrow_factor, view_factor = Combat.tick(dt, ctx, cfg)
	if suspended and ease_ms ~= nil then
		local _, reason = Combat.report_state()
		vise.log(string.format("cinecam: camera handoff (%s), Focus=%s, requested blend=%.0f ms, already taken=%s",
			tostring(reason), tostring(ctx.focus), ease_ms, tostring(ctx.focus_taken)))
	end
	-- Only a positive free-roam reading permits Cinematic crash time. Include
	-- pending shop/garage entries before the normal camera handoff timers fire.
	local driving = ctx.in_vehicle and ctx.driver_confirmed and ctx.mission ~= nil
		and not (suspended or in_scene or game_handoff or ctx.phone_ui or ctx.phone_active or ctx.phone_task)
		and not (ctx.shop or ctx.garage)
	local free_roam = driving and ctx.mission == false
	ctx.crash_safe = free_roam and not ctx.menu
	-- The pose still uses the current transform. Longer motion estimates
	-- describe intent only. One GPS read serves all consumers this frame.
	local step = if ctx.in_vehicle then camera_step(dt) else dt
	ctx.motion = Motion.update(if raw_dt > 0.1 then raw_dt else step, ctx)
	Camera.sync_source(ctx, cfg)
	Preview.update(ctx, if ctx.in_vehicle then Camera.category() else nil,
		if not cfg.cam_enabled or not Camera.desired() then "studio.handoff" else nil,
		suspended or in_scene or game_handoff or ctx.shop or ctx.garage or ctx.phone_ui or ctx.phone_active or ctx.phone_task, ctx.menu)
	local renderCfg, renderKey = Preview.camera()
	local preview_camera = ctx.in_vehicle and cfg.cam_enabled and Camera.desired()
		and not (cfg.cam_framing_only or suspended or ctx.boat)
		and (Cinema.active(renderKey) or (renderCfg.corner_strength > 0 and renderCfg.fx_strength > 0))
	if raw_dt > 0.5 then Route.reset() end
	if raw_dt > 0.1 then Traffic.resetView() end
	local key = Presets.active_key()
	local coil = ctx.in_vehicle and Drive.available()
		and (Camera.is_coil(ctx) or (key == "b:coil_v15" and cfg.cam_enabled and Camera.desired()))
	Route.tick(dt, ctx, cfg, coil or preview_camera or Drive.needed() or Signals.needed(ctx, cfg) or Hazards.needed(ctx, cfg))
	ctx.preview = Route.preview()
	local road_vehicle = Camera.road_vehicle(ctx)
	Hazards.tick(dt, ctx, cfg, ctx.preview, road_vehicle)
	Signals.tick(dt, ctx, cfg, ctx.preview, road_vehicle and not Hazards.on(ctx.veh))
	ctx.route_drive_allowed = (coil or Drive.needed()) and driving and Camera.road_car(ctx) and not (ctx.free_aim or ctx.aim_cam)
	Menu.update_drive_offer(Drive,raw_dt,if coil then ctx else nil,not menu_used and ctx.route_drive_allowed)
	-- Camera enablement, free look and preset selection are deliberately
	-- absent here. Menu navigation ignores steering but never a pedal.
	if Drive.needed() then
		ctx.drive_allowed = free_roam and ctx.route_drive_allowed
		local wasActive = Drive.active()
		local message = Drive.tick(dt, ctx, cfg, ctx.preview)
		if ctx.menu and wasActive and (not Drive.active() or message == "drive.lost") then
			Menu.release_drive_input()
			ctx.menu = false
		end
		if message then Menu.toast(I18n.t(message)) end
	end
	local engaged = Drive.engaged()
	ctx.driveReleased = ctx.autodrive and not engaged
	ctx.autodrive = engaged
	ctx.roadView = nil
	local observe = Cinema.active(key) and cfg.cam_enabled and Camera.desired() and not cfg.cam_framing_only and Camera.road_car(ctx)
		and ctx.driver and not (ctx.menu or suspended or game_handoff or ctx.focus or in_scene)
	if observe and not engaged then
		ctx.roadView = Traffic.manualView(ctx, vise.native, dt)
	else
		Traffic.resetView()
		if observe then ctx.roadView = Drive.roadView(ctx) end
	end
	-- A hot reload or a game handoff can leave a valid handle writing to a
	-- hidden camera. Rejoin from gameplay once, never over another script.
	if Scene.gameplay_instead() and Camera.desired() and cfg.cam_enabled and not suspended
		and not game_handoff and not ctx.aim_cam and not ctx.free_aim and not ctx.phone_ui then
		lost_view_time += dt
		if lost_view_time >= 0.35 and not view_retried then
			view_retried = true
			Camera.yield_to_scene(true)
			vise.log("cinecam: gameplay replaced settled camera, restoring preset")
		end
	else
		lost_view_time = 0
		if not Camera.desired() or suspended then view_retried = false end
	end
	Camera.tick(step, ctx, renderCfg, suspended, ease_ms, Combat.clean_screen(), if renderCfg ~= cfg then renderKey else nil)
	if view_retried and Camera.settled_pose() and not Scene.gameplay_instead()
		and native_true("CAMERA::IS_CAM_RENDERING", "i32->b", Camera.handle()) then
		view_retried = false
		vise.log("cinecam: camera back on screen")
	end

	if ctx.in_vehicle then
		Raster.begin_frame()
		local settled = false
		Raster.calibrate(ctx.px, ctx.py, ctx.pz + 1.0, clock)
		if ctx.trace then Diagnostics.drive_step(ctx, Raster, raw_dt) end
		local ok_pose, x, y, z, pitch, yaw, fov, roll = Camera.settled_pose()
		settled = ok_pose
		if settled then
			Raster.override_pose(x, y, z, pitch, yaw, fov, roll)
		end
		if cfg.cam_framing_only then
			if not effects_paused then Fx.reset() end
			effects_paused = true
		else
			effects_paused = false
			Fx.build(dt, ctx, renderCfg, if settled then view_factor else 0, Camera.axles(ctx))
		end
		Raster.end_frame(dt)
	else
		-- Drop the overlay instead of sampling the game camera every on-foot frame.
		if not cfg.cam_framing_only then effects_paused = false end
		Raster.clear()
	end

	-- Arrows and the road band are game objects: they never touch the raster.
	Props.tick(dt, ctx)
	Road.build(dt, ctx, cfg, Route.current(), arrow_factor)
	Arrows.build(dt, ctx, cfg, Route.current(), arrow_factor)

	note_drive_hud()
	Config.flush(dt)
end

local function hud_call(name: string, fn, ...): boolean
	local ok, err = pcall(fn, ...)
	if not ok then
		local text = name .. ": " .. tostring(err)
		if text ~= last_hud_error then
			last_hud_error = text
			Report.error("hud " .. text)
			vise.log("cinecam: hud failed: " .. text)
		end
	end
	return ok
end

local function draw_parking(w: number, h: number)
	if ctx.in_vehicle and Drive.active() and not Combat.clean_screen() then
		Drive.drawParking(Raster, Hud, w, h)
	end
end

local function draw_interfaces(w: number, h: number)
	hud_call("parking", draw_parking, w, h)
	hud_call("menu", Menu.draw)
end

local function draw_game_menu(dt: number)
	if ctx.stunt or garage_paused or not vise.native.available() or Hud.overlay() then
		return
	end
	Hud.begin(dt)
	draw_interfaces(Hud.viewport())
	Hud.finish()
end

-- The overlay keeps drawing the last published effects when ticks stop or game time
-- stands still, which left smoke hanging over the pause menu.
local STALE_MS = 200
local ticked_at = nil
local function now_ms(): number?
	local read = vise.perf and vise.perf.now_ms
	return if read then read() else nil
end

local function world_running(): boolean
	local now = now_ms()
	return not ctx.frozen and not (now and ticked_at and now - ticked_at > STALE_MS)
end

vise.on_tick(function(dt: number)
	ticked_at = now_ms()
	if Report.recording() then Report.frame_start(dt) end
	local stepped, step_err = pcall(Hud.step, dt)
	if not stepped then
		local text = "hud step: " .. tostring(step_err)
		Report.error(text)
		if text ~= last_hud_error then
			last_hud_error = text
			vise.log("cinecam: " .. text)
		end
	end
	local ok, err = pcall(tick, dt)
	if not ok or not hud_class or not hud_call("vehicle HUD", DriveHud.update, ctx, hud_class) then
		DriveHud.hide(garage_paused or not Config.values.drive_hud_enabled or not ctx.in_vehicle)
	end
	if vise.native.available() then
		local observed, issue = pcall(Readings, ctx, garage_paused, if ok then hud_class else nil, ok)
		if not observed then Report.error("readings " .. tostring(issue)) end
	end
	-- Observe the completed frame, including early returns for scenes and
	-- stunts. Keep real frame time before the solver's 100 ms clamp.
	if Report.recording() and vise.native.available() then
		local sampled, problem = pcall(Report.tick, dt, if ok then ctx else nil)
		if not sampled then
			Report.error("diagnostics " .. tostring(problem))
		end
	end
	if not ok then
		Preview.stop()
		pcall(stop_trip)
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

-- Picture overrides are independent of the camera tick, so a stand-down or
-- scene return cannot leave last frame's grade stuck, and on-foot play still
-- sees the player's picture.
vise.on_tick(function(dt: number)
	if not vise.native.available() then
		return
	end
	local why = Scene.reason()
	local paused = Config.values.cam_framing_only or ctx.stunt or garage_paused or (Scene.active() and (why == "cutscene" or why == "screen fade"))
	local ok, err = pcall(Picture.tick, dt, paused, Preview.picture(Menu.is_open()))
	if not ok then
		Features.set("picture", "failed", "tick", Config.values.picture_enabled, true)
		Report.error("picture " .. tostring(err))
		error(err)
	end
end)

vise.ui.on_hud(function()
	Hud.note_overlay()
	if ctx.stunt or garage_paused or not Hud.overlay_available() then
		return
	end
	local w, h = Hud.viewport()
	Raster.set_viewport(w, h)
	if world_running() then
		hud_call("smoke", Fx.draw_under, w, h)
		hud_call("arrows", Raster.draw)
		hud_call("streaks", Fx.draw_over, w, h)
	end
	-- The interfaces may already have drawn on the tick if
	-- the overlay ran out of font slots. Keep the driving effects live.
	if not Hud.overlay() then return end
	draw_interfaces(w, h)
end)
