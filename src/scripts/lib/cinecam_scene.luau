--!nonstrict
-- Cutscenes and the game's own scripted scenes. While one plays, CineCam lets go of the
-- screen completely: no camera, no arrows, no road band, no speed effects, whatever the
-- combat handoff is set to. When every sign of the scene has been gone for SETTLE seconds,
-- the driving camera eases back.
--
-- Signs of a scene (natives as named in the 1.0.2.1 native map):
--   * a stunt jump is running (MISC::IS_STUNT_JUMP_IN_PROGRESS "->b")
--   * a cutscene is playing (ANIMSCENE::_IS_CUTSCENE_PLAYING "->b")
--   * the screen is faded out, or fading out or in (CAMERA::IS_SCREEN_FADED_OUT and friends)
--   * CineCam's camera is settled on screen, yet CAMERA::IS_CAM_RENDERING says it is not
--     showing: another script's camera took over
--   * CineCam is off the screen, and neither the gameplay, vehicle nor cinematic camera renders
--
-- Focus can put the game camera on screen. While Focus is up, a missing gameplay report is
-- not a mission script cam.
--
-- The two camera checks only count once the native has answered true on this build, so a
-- wrong answer cannot keep CineCam off for good.
--
-- Nothing here runs on foot. CineCam has nothing on screen then, and the game faults on some
-- natives while the world is still loading (the opening cutscene of a save).

local Scene = {}

local SETTLE = 1.0 -- seconds of calm before CineCam returns, so shots and fades can chain
-- Seconds after CineCam leaves the screen before the game's view must be back: the longest
-- handoff blend is 1.5 s, and the gameplay camera may not report itself while it blends in.
local HANDOFF_GRACE = 2.0

local active = false
local reason = ""
local last_hot = -math.huge
local last_own = -math.huge -- when CineCam last had its camera on screen
local other_cam = false -- another script's camera took CineCam's place on screen
local own_trust = false -- IS_CAM_RENDERING has reported CineCam's settled camera on screen
local view_trust = false -- the gameplay or vehicle camera has reported itself on screen
local probed: { [string]: boolean } = {}

local function call(name: string, sig: string, ...): (boolean, ...any)
	-- Logged once each, so a native that faults the game is the last CineCam line in vise.log.
	if not probed[name] then
		probed[name] = true
		vise.log("cinecam: scene check uses " .. name)
	end
	return pcall(vise.native.call, name, sig, ...)
end

local function call_bool(name: string, sig: string, ...): boolean
	local ok, v = call(name, sig, ...)
	return ok and v == true
end

-- CineCam's camera should be on screen but is not.
local function own_cam_lost(own_cam: number?, own_settled: boolean): boolean
	if own_cam == nil or not own_settled then
		return false
	end
	local ok, on = call("CAMERA::IS_CAM_RENDERING", "i32->b", own_cam)
	if not ok or type(on) ~= "boolean" then
		return false
	end
	if on then
		own_trust = true
		return false
	end
	-- Focus, Dead Eye and a drive-by take the game camera. That is not a mission script cam.
	if
		call_bool("CAMERA::IS_AIM_CAM_ACTIVE", "->b")
		or call_bool("CAMERA::IS_GAMEPLAY_CAM_RENDERING", "->b")
		or call_bool("CAMERA::_IS_VEHICLE_CAM_RENDERING", "->b")
	then
		return false
	end
	return own_trust
end

-- CineCam is off the screen and the game's own views are too.
local function game_view_gone(clock: number): boolean
	if not active and clock - last_own < HANDOFF_GRACE then
		return false
	end
	if call_bool("CAMERA::IS_GAMEPLAY_CAM_RENDERING", "->b") or call_bool("CAMERA::_IS_VEHICLE_CAM_RENDERING", "->b") then
		view_trust = true
		return false
	end
	return view_trust and not call_bool("CAMERA::IS_CINEMATIC_CAM_RENDERING", "->b")
end

-- Checked before menus and controls. The stunt can start before its director
-- takes the screen, or during a blend when the usual settled check is unsafe.
function Scene.stunt_active(clock: number, own_cam: number?): boolean
	local running = call_bool("MISC::IS_STUNT_JUMP_IN_PROGRESS", "->b")
	if not running and not (active and reason == "stunt jump") then
		return false
	end
	if running or call_bool("CAMERA::IS_CINEMATIC_CAM_RENDERING", "->b") or game_view_gone(clock) then
		last_hot = clock
	elseif clock - last_hot >= SETTLE then
		active, other_cam, reason = false, false, ""
		return false
	end
	active, reason = true, "stunt jump"
	-- Never switch off all script cameras under the game's own stunt shot.
	other_cam = own_cam ~= nil and not call_bool("CAMERA::IS_CAM_RENDERING", "i32->b", own_cam)
	return true
end

local function detect(clock: number, own_cam: number?, own_rendering: boolean, own_settled: boolean, focusing: boolean): (boolean, string)
	other_cam = false
	if call_bool("ANIMSCENE::_IS_CUTSCENE_PLAYING", "->b") then
		return true, "cutscene"
	end
	if
		call_bool("CAMERA::IS_SCREEN_FADED_OUT", "->b")
		or call_bool("CAMERA::IS_SCREEN_FADING_OUT", "->b")
		or call_bool("CAMERA::IS_SCREEN_FADING_IN", "->b")
	then
		return true, "screen fade"
	end
	if focusing then
		return false, ""
	end
	if own_cam_lost(own_cam, own_settled) then
		other_cam = true
		return true, "scripted camera"
	end
	if not own_rendering and game_view_gone(clock) then
		return true, "scripted camera"
	end
	return false, ""
end

-- own_cam: the CineCam camera handle, or nil. own_rendering: CineCam has it on screen or is
-- easing it in. own_settled: on screen with no ease running.
-- Returns whether a scene has the screen, and whether it took it this tick.
function Scene.tick(ctx, own_cam: number?, own_rendering: boolean, own_settled: boolean, game_view: boolean?): (boolean, boolean)
	if ctx.ped == nil or not ctx.in_vehicle then
		active = false
		other_cam = false
		return false, false
	end
	if own_rendering then
		last_own = ctx.clock
	end
	local holding_game = game_view == true or ctx.focus == true
	local hot, why = detect(ctx.clock, own_cam, own_rendering, own_settled, holding_game)
	if hot then
		last_hot = ctx.clock
		reason = why
		if not active then
			active = true
			return true, true
		end
	elseif active and ctx.clock - last_hot >= SETTLE then
		active = false
	end
	return active, false
end

-- CineCam's settled camera is up, yet the game shows something else. Only counts once the
-- native has answered true on this build.
function Scene.screen_taken(own_cam: number?, own_settled: boolean): boolean
	if own_cam == nil or not own_settled or not own_trust then
		return false
	end
	local ok, on = call("CAMERA::IS_CAM_RENDERING", "i32->b", own_cam)
	return ok and on == false
end

-- A shop's or garage's own camera is on screen. Unlike the settled checks this also works
-- mid-blend and right after a reload, so CineCam never switches that camera off.
function Scene.shop_camera(own_cam: number?): boolean
	if own_cam ~= nil then
		local ok, on = call("CAMERA::IS_CAM_RENDERING", "i32->b", own_cam)
		if not ok or type(on) ~= "boolean" then
			return false
		end
		if on then
			own_trust = true
			return false
		end
	end
	local ok_game, game = call("CAMERA::IS_GAMEPLAY_CAM_RENDERING", "->b")
	if not ok_game or type(game) ~= "boolean" then
		return false
	end
	if game or call_bool("CAMERA::_IS_VEHICLE_CAM_RENDERING", "->b") then
		view_trust = true
		return false
	end
	return not (call_bool("CAMERA::IS_AIM_CAM_ACTIVE", "->b") or call_bool("CAMERA::IS_CINEMATIC_CAM_RENDERING", "->b"))
end

-- Whether the camera checks have answered true at least once on this build.
function Scene.trusted(): boolean
	return own_trust or view_trust
end

function Scene.active(): boolean
	return active
end

-- Another script's camera is on screen, so script cameras must not be switched off.
function Scene.foreign_camera(): boolean
	return other_cam
end

function Scene.reason(): string
	return reason
end

function Scene.status(): string
	if active then
		return "paused (" .. reason .. ")"
	end
	return "clear"
end

return Scene
