--!nonstrict
-- ViceCam for VODKA 0.7.7 (VISE Luau).
--
-- A fully tunable driving camera (the Coil V15 drone look by default), neon turn chevrons and a road band
-- driven by the GPS route (pink for missions, light blue for the player waypoint), a graceful handoff to
-- the game's own camera while aiming or shooting from a vehicle, and an in-game menu.
--
-- Page Up opens the menu, Page Down toggles the camera (both rebindable in the menu). The
-- same settings are also in VISE Menu under Extensions & Custom Menus.
-- All natives run in on_tick; the HUD callback only draws what the tick prepared.

local Config = require("vicecam_config")
local Camera = require("vicecam_camera")
local Collision = require("vicecam_collision")
local Combat = require("vicecam_combat")
local Route = require("vicecam_route")
local Raster = require("vicecam_raster")
local Arrows = require("vicecam_arrows")
local Road = require("vicecam_road")
local Props = require("vicecam_props")
local Menu = require("vicecam_menu")
local ViseMenu = require("vicecam_vise_menu")
local Presets = require("vicecam_presets")
local Dynamics = require("vicecam_dynamics")
local Fx = require("vicecam_fx")
local Profile = require("vicecam_profile")
local Scene = require("vicecam_scene")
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
else
	Profile.startup() -- a fresh start: the saved settings, or the preset last loaded or saved
end
vise.hot.keep(function()
	return { camera = Camera.export(), was_in_vehicle = was_in_vehicle, props = Props.export() }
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
	focus = false, -- focus mode / Dead Eye: ViceCam leaves the camera exactly as it is
	nitro = false, -- nitro is firing on the vehicle
	menu = false, -- the ViceCam menu is open: the right stick navigates it instead of looking around
	nav = false, -- Quick Navigation or the cinematic camera has the view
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
	if ok and down == true then
		nav_held += dt
	else
		nav_held = 0
	end
	return nav_held >= NAV_HOLD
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

-- Focus mode / Dead Eye (verified: "h,i32->b" with ability slot 0, and "i32->b" with the
-- player index).
local function focus_active(ped: string): boolean
	if native_true("PLAYER::IS_SPECIAL_ABILITY_ACTIVE", "h,i32->b", ped, 0) then
		return true
	end
	return ctx.player ~= nil and native_true("PLAYER::_IS_PLAYER_INTERACTIVE_FOCUSING", "i32->b", ctx.player)
end

local function read_context(dt: number)
	ctx.clock = clock
	ctx.in_vehicle = false
	ctx.veh = nil
	ctx.phone = false
	ctx.focus = false
	ctx.boat = false
	ctx.nitro = false
	ctx.fz = 0
	ctx.nav = false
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
					vise.log("vicecam: IS_PED_IN_ANY_VEHICLE never confirmed; using the vehicle handle")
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
	ctx.boat = native_true("PED::IS_PED_IN_ANY_BOAT", "h->b", ped) -- verified "h->b" on 1.0.2.1
	ctx.phone = phone_out(ped)
	ctx.focus = focus_active(ped)
	ctx.nitro = native_true("VEHICLE::IS_NITROUS_ACTIVE", "h->b", veh)
	ctx.gas = control_held(INPUT_VEH_ACCELERATE) or axis_held("RT")
	ctx.brake = control_held(INPUT_VEH_BRAKE) or axis_held("LT")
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
local function toggle_view()
	local cfg = Config.values
	if not cfg.cam_enabled then
		Menu.toast("ViceCam is turned off in the menu")
	elseif Scene.active() then
		Menu.toast("ViceCam waits for the scene to end")
	elseif not ctx.in_vehicle then
		Menu.toast("Get in a vehicle to use ViceCam")
	else
		Menu.toast(if Camera.toggle() then "ViceCam ON" else "ViceCam OFF")
	end
end

ViseMenu.init({
	toggle_view = toggle_view,
	open_overlay = function()
		Menu.open("hotkeys")
	end,
})

if not vise.native.available() then
	vise.log("vicecam: loaded offline (natives unavailable)")
else
	vise.log("vicecam: ready (Page Up menu, Page Down camera)")
end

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

	ViseMenu.tick(dt)
	local menu_used = Menu.tick(dt)
	if not menu_used and Config.bind_pressed(cfg.cam_key) then
		toggle_view()
	end

	ctx.menu = Menu.is_open()

	-- A cutscene or scripted scene: everything ViceCam draws or renders stands down at once,
	-- like the phone, whatever the combat settings say.
	local in_scene, scene_started = Scene.tick(ctx, Camera.handle(), Camera.rendering(), (Camera.settled_pose()))
	if in_scene then
		if scene_started then
			Camera.yield_to_scene(Scene.foreign_camera())
			Combat.reset()
			Arrows.reset()
			Road.reset()
			Props.park_all()
			Fx.reset()
			Raster.clear()
		end
		nav_held = 0
		Props.tick(dt, ctx)
		Config.flush(dt)
		return
	end

	ctx.nav = nav_active(dt, ctx.menu)
	local suspended, ease_ms, arrow_factor, view_factor = Combat.tick(dt, ctx, cfg)
	Camera.tick(dt, ctx, cfg, suspended, ease_ms)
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

vise.on_tick(function(dt: number)
	local ok, err = pcall(tick, dt)
	if not ok then
		local text = tostring(err)
		if text ~= last_tick_error then
			last_tick_error = text
			vise.log("vicecam: tick failed: " .. text)
		end
	end
end)

local function hud_draw(name: string, fn, w: number, h: number)
	local ok, err = pcall(fn, w, h)
	if not ok then
		local text = name .. ": " .. tostring(err)
		if text ~= last_hud_error then
			last_hud_error = text
			vise.log("vicecam: hud failed: " .. text)
		end
	end
end

vise.ui.on_hud(function()
	local w, h = vise.ui.viewport_size()
	Raster.set_viewport(w, h)
	hud_draw("arrows", function()
		Raster.draw()
	end, w, h)
	hud_draw("streaks", Fx.draw_over, w, h)
	hud_draw("menu", function()
		Menu.draw()
	end, w, h)
end)
