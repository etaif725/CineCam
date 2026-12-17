--!nonstrict
-- ViceCam for VODKA 0.7.7 (VISE Luau).
--
-- A fully tunable driving camera (the Coil V15 drone look by default), solid 3D turn chevrons driven by the
-- GPS route (pink for missions, light blue for the player waypoint), a graceful handoff to
-- the game's own camera while aiming or shooting from a vehicle, and an in-game menu.
--
-- Page Up opens the menu, Page Down toggles the camera (both rebindable in the menu). The
-- same settings are also in VISE Menu under Extensions & Custom Menus.
-- All natives run in on_tick; the HUD callback only draws what the tick prepared.

local Config = require("vicecam_config")
local Camera = require("vicecam_camera")
local Combat = require("vicecam_combat")
local Route = require("vicecam_route")
local Raster = require("vicecam_raster")
local Arrows = require("vicecam_arrows")
local Menu = require("vicecam_menu")
local ViseMenu = require("vicecam_vise_menu")
local Presets = require("vicecam_presets")

local IN_VEHICLE_TRUST_SECONDS = 3.0

Config.load()

local clock = 0.0
local was_in_vehicle = false
local pending_restore = false

local hot = vise.hot.take()
if type(hot) == "table" then
	Camera.adopt(hot.camera)
	was_in_vehicle = hot.was_in_vehicle == true
	Presets.load() -- a script edit: keep the look on screen, unsaved changes included
else
	Presets.startup() -- a fresh start: come up with the preset last loaded or saved
end
vise.hot.keep(function()
	return { camera = Camera.export(), was_in_vehicle = was_in_vehicle }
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
	clock = 0.0,
	boat = false, -- boats and jet skis: no reverse flip (they bob and drift backwards)
	phone = false, -- the phone is out: the game's own first-person phone view takes over
	focus = false, -- focus mode / Dead Eye: ViceCam leaves the camera exactly as it is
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
	local ok_fwd, fx, fy = native("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", veh)
	if not ok_pos or not ok_fwd or type(x) ~= "number" or type(fx) ~= "number" then
		return
	end
	ctx.veh = veh
	ctx.px, ctx.py, ctx.pz = x, y, z
	ctx.fx, ctx.fy = fx, fy
	ctx.in_vehicle = true
	ctx.boat = native_true("PED::IS_PED_IN_ANY_BOAT", "h->b", ped) -- verified "h->b" on 1.0.2.1
	ctx.phone = phone_out(ped)
	ctx.focus = focus_active(ped)
end

local function restore_all()
	Camera.shutdown()
	Arrows.reset()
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
		return -- the new version adopted the camera through vise.hot
	end
	Config.flush(0, true)
	Camera.shutdown()
end)

Menu.set_info("camera", Camera.status)
Menu.set_info("combat", Combat.status)
Menu.set_info("route", Route.status)
Menu.set_info("turn", Arrows.status)
Menu.set_info("occlusion", Arrows.occlusion_status)
Menu.set_info("projection", Raster.status)
Menu.set_info("raster", Raster.span_status)
Menu.set_info("vise_menu", ViseMenu.status)

local function toggle_view()
	local cfg = Config.values
	if not cfg.cam_enabled then
		Menu.toast("ViceCam is turned off in the menu")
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

vise.on_tick(function(dt: number)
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
	end
	was_in_vehicle = ctx.in_vehicle

	ViseMenu.tick(dt)
	local menu_used = Menu.tick(dt)
	if not menu_used and Config.bind_pressed(cfg.cam_key) then
		toggle_view()
	end

	local suspended, ease_ms, arrow_factor = Combat.tick(dt, ctx, cfg)
	Camera.tick(dt, ctx, cfg, suspended, ease_ms)
	Route.tick(dt, ctx, cfg)

	Raster.begin_frame()
	if ctx.in_vehicle then
		Raster.calibrate(ctx.px, ctx.py, ctx.pz + 1.0, clock)
		local settled, x, y, z, pitch, yaw, fov, roll = Camera.settled_pose()
		if settled then
			Raster.override_pose(x, y, z, pitch, yaw, fov, roll)
		end
	end
	Arrows.build(dt, ctx, cfg, Route.current(), arrow_factor)
	Raster.end_frame(dt)

	Config.flush(dt)
end)

vise.ui.on_hud(function()
	local w, h = vise.ui.viewport_size()
	Raster.set_viewport(w, h)
	Raster.draw()
	Menu.draw()
end)
