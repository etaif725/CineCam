-- Observe the completed tick. No probes, storage reads or localized text here.
local Features = require("cinecam_features")
local Camera = require("cinecam_camera")
local Combat = require("cinecam_combat")
local Cinema = require("cinecam_cinema")
local Director = require("cinecam_director")
local Vanilla = require("cinecam_vanilla")
local Presets = require("cinecam_presets")
local PicturePresets = require("cinecam_picture_presets")
local HudPresets = require("cinecam_hud_presets")
local Config = require("cinecam_config")
local Profile = require("cinecam_profile")
local Menu = require("cinecam_menu")
local Preview = require("cinecam_menu_preview")
local Route = require("cinecam_route")
local Arrows = require("cinecam_arrows")
local Road = require("cinecam_road")
local Scene = require("cinecam_scene")
local set = Features.set

local function navigation(ctx, cfg, pause)
	local route = Route.current()
	local preview = ctx.preview
	local source = not pause and route.source
	local why = pause or (if route.ignored == "arrived" then "arrived" elseif route.ignored then "ignored_mission" else "no_route")
	if source then
		why = if preview and not preview.fresh then "stale" elseif preview and not preview.confident then "uncertain"
			elseif route.remaining <= Route.ARRIVAL_RANGE then "approach" elseif route.turn then "turn" else "tracking"
	end
	set("route", if source then "active" else "idle", why, source or "none", true)
	local track = Arrows.state()
	if not cfg.arrows_enabled then
		set("arrows", "disabled", "setting", false, true)
	elseif not source or not track.active then
		set("arrows", "idle", if source then "no_confirmed_turn" else why, true, true)
	elseif track.row and track.row.hidden then
		set("arrows", "blocked", "clearance", true, true)
	elseif not track.lit_at then
		set("arrows", "blocked", if track.alpha > 0.003 then "waiting_for_props" else "hidden", true, true)
	else
		set("arrows", "active", if track.uturn then "uturn" elseif track.miss_since then "route_lost" else track.side, true, true)
	end
	if not cfg.road_enabled then
		set("road", "disabled", "setting", false, true)
	elseif not source or #Road.pieces() == 0 then
		set("road", "idle", if source then "no_segments" else why, true, true)
	else
		local placed = false
		for _, piece in Road.pieces() do
			if piece.h ~= nil then placed = true break end
		end
		set("road", if placed then "active" else "blocked", if placed then source else "no_visible_props", true, true)
	end
end

local function camera(ctx, cfg, pause)
	local render, key = Preview.camera()
	local preset = Features.preset(key)
	local _, combat = Combat.report_state()
	local native = Vanilla.native(key)
	local rendering = Camera.rendering()
	local state = if not cfg.cam_enabled then "disabled" elseif pause then "blocked"
		elseif rendering then "active" elseif native then "native" elseif not Camera.desired() then "idle" else "blocked"
	local reason = if not cfg.cam_enabled then "setting" elseif pause then pause
		elseif combat and combat ~= "" then combat elseif not Camera.desired() then "toggle"
		elseif render ~= cfg then "preview" elseif cfg.cam_framing_only then "framing_only"
		elseif native then "stock_match" elseif rendering then "cinecam" else "game_camera"
	set("camera", state, reason, preset, pause ~= "unsupported vehicle")
	local mode, detail = Vanilla.reading(key)
	if detail == "measured" and not Presets.measured_stock() then detail = "edited" end
	set("calibration", if ctx.in_vehicle then mode else "idle", if ctx.in_vehicle then detail else "on_foot", Vanilla.active(key), true)
	local sway, why = Camera.sway_reading()
	set("drunk", if not cfg.drunk_enabled then "disabled" elseif pause then "blocked" else sway,
		if not cfg.drunk_enabled then "setting" else pause or why, cfg.drunk_enabled, sway ~= "unsupported")
	local movie = Cinema.active(key)
	if movie and rendering and not pause and not cfg.cam_framing_only then
		local shot, why = Director.reading()
		set("director", shot, why, true, true)
	else
		set("director", if movie then "blocked" else "idle", if movie then reason else "other_preset", movie, true)
	end
	local class = ctx.in_vehicle and Camera.category() or nil
	local forced = Presets.override_key()
	local assigned = class and Presets.class_key(class)
	set("overrides", if forced then "forced" elseif assigned then "assigned" elseif Presets.ride_auto() then "borrowed" else "default",
		class or "on_foot", Features.preset(Presets.active_key()), true)
	local measured = ctx.in_vehicle and Camera.measured_category()
	local hudForced = measured and cfg.hud_override_enabled and HudPresets.car_class(measured)
	set("hud_class", if hudForced then "forced" elseif measured and HudPresets.class_key(measured) then "assigned" else "default",
		measured or "none", cfg.hud_override_enabled, true)
end

return function(ctx, garage, hudClass, ok)
	local cfg = Config.values
	local pause = if not ok then "tick_failed" elseif ctx.stunt then "stunt" elseif garage then "garage"
		elseif ctx.stand_reason then ctx.stand_reason elseif Scene.active() then Scene.reason() elseif not ctx.in_vehicle then "on_foot" else nil
	camera(ctx, cfg, pause)
	navigation(ctx, cfg, pause)
	if not hudClass then
		local hidden = if not cfg.drive_hud_enabled then "setting" elseif Menu.panel_visible() then "studio"
			elseif pause then pause elseif not ctx.driver_confirmed then "no_driver" else "screen_or_vehicle"
		set("hud", if cfg.drive_hud_enabled then "blocked" else "disabled", hidden, cfg.drive_hud_enabled, true)
		set("sensors", "idle", "hud_hidden", cfg.drive_hud_enabled, true)
	end
	if pause or cfg.cam_framing_only then
		local why = pause or "framing_only"
		set("smoke", if cfg.tire_smoke == "off" then "disabled" else "blocked", why, cfg.tire_smoke, true)
		set("trails", if cfg.drift_trails == "off" then "disabled" else "blocked", why, cfg.drift_trails, true)
		set("braking", if cfg.brake_fov then "blocked" else "disabled", why, cfg.brake_fov, true)
		local rumble = cfg.speed_rumble or (cfg.nos_enabled and cfg.nos_rumble)
		set("rumble", if rumble then "blocked" else "disabled", why, rumble, true)
		set("drift", if cfg.drift_enabled then "blocked" else "disabled", why, cfg.drift_enabled, true)
		set("nitro", if cfg.nos_enabled then "blocked" else "disabled", why, cfg.nos_enabled, true)
		set("crash", if cfg.crash_slowmo then "blocked" else "disabled", why, cfg.crash_slowmo, true)
	end
	set("studio", if Preview.active() then "preview" elseif Menu.is_open() then "open" else "idle", cfg.ui_theme, cfg.ui_layout, true)
	set("picture_preset", if cfg.picture_compare then "compare" else "selected", Features.preset(PicturePresets.active_key()), cfg.picture_enabled, true)
	set("input", cfg.cam_input, cfg.ui_button_style, cfg.cam_autocenter, true)
	set("display", Config.measurement_system(), cfg.ui_lang, cfg.units, true)
	Profile.observe()
end
