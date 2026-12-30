--!nonstrict
-- Handing the screen back to the game. While the player aims or shoots from a vehicle, or has
-- the phone out, the mod steps aside: the camera glides back to the game's own view (drive-by
-- or the first-person phone view) and the arrows fade out. When that has been quiet for
-- the return delay, both come back the same way.
--
-- Quick Navigation (held D-pad Down), the loadout wheel (held LB), and the cinematic camera
-- take the view. Those need the game's own camera, so markers and the loadout work as vanilla.
-- Focus needs the gameplay camera on its first frame, even with combat handoff off.
-- Garages and shops stand CineCam down before this runs.
--
-- `level` is how much of the CineCam view is showing (1 = all of it, 0 = the game's view). It
-- moves at 1 / blend_seconds, so reversing mid-blend takes only the time already travelled.

local Config = require("cinecam_config")

local Combat = {}

local MIN_EASE_MS = 250 -- never reverse a visible glide in just a few frames
local FOCUS_EASE_MS = 250 -- engine blends to the live game camera while the stick is already free
-- Focus already confirmed that it ended before it let go, so CineCam comes back at once, as
-- quickly as it left. After Dead Eye in a drive-by, a short wait covers aim flags that drop
-- for a few frames.
local FOCUS_AIM_RETURN = 0.10
local CABIN_RETURN = 0.25 -- seconds the first-person phone view must be gone before the chase returns

local phase = "active" -- "active" | "out" | "game" | "in"
local level = 1.0
local last_hot = -math.huge
local reason = ""
local by_phone = false -- the current handoff is for the phone (it always hands off)
local by_cabin = false -- that phone view is first person: the driver is hidden, so cut, never glide
local by_nav = false -- Quick Navigation or cinematic: the game camera has to be free
local by_focus = false -- Focus owns the view until its release delay expires
local after_focus = false -- Focus or Dead Eye was part of this handoff, even if aim outlasted it
local aimed = false -- so was aiming or shooting
local by_loadout = false -- hold LB / Tab: the loadout wheel needs the game camera and right stick
local function smoothstep(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function call_bool(name: string, sig: string, ...): boolean
	local ok, v = pcall(vise.native.call, name, sig, ...)
	return ok and v == true
end

-- Things only the player does on purpose: the aim key, a drive-by, shooting.
local function detect_deliberate(ctx, cfg): (boolean, string)
	if cfg.aim_key_enabled and Config.bind_down(cfg.aim_key) then
		-- On MKB, right click is look around. Left click is the controller right trigger.
		local mkb_look = cfg.cam_input == "mkb" and cfg.aim_key ~= nil and cfg.aim_key.kind == "key" and cfg.aim_key.code == 0x02
		if not mkb_look then
			return true, "aim key"
		end
	end
	if call_bool("PED::IS_PED_DOING_DRIVEBY", "h->b", ctx.ped) then
		return true, "drive-by"
	end
	if call_bool("PED::IS_PED_SHOOTING", "h->b", ctx.ped) then
		return true, "shooting"
	end
	return false, ""
end

local function detect_combat(ctx, cfg): (boolean, string)
	local hot, why = detect_deliberate(ctx, cfg)
	if hot then
		return hot, why
	end
	-- The main tick filters residual Focus flags for both combat paths.
	if ctx.free_aim then
		return true, "free aim"
	end
	if ctx.aim_cam then
		return true, "aim camera"
	end
	return false, ""
end

local function reset()
	phase = "active"
	level = 1.0
	last_hot = -math.huge
	reason = ""
	by_phone = false
	by_cabin = false
	by_nav = false
	by_focus = false
	by_loadout = false
	after_focus, aimed = false, false
end

Combat.reset = reset

-- Returns:
--   suspended:    the CineCam camera must not render (the game has the view)
--   ease_ms:      ease time for a suspend change made this tick, or nil
--   arrow_factor: 0..1 multiplier for arrow alpha
--   view_factor:  0..1 how much of the CineCam view is on screen (for the speed effects)
function Combat.tick(dt: number, ctx, cfg): (boolean, number?, number, number)
	if not ctx.in_vehicle then
		reset()
		return false, nil, 1.0, 1.0
	end

	local hot, why = false, ""
	if ctx.phone then
		hot, why = true, "phone"
		by_phone = true
		if ctx.phone_first then
			by_cabin = true
		elseif ctx.phone_camera then
			by_cabin = false
		end
		by_nav = false
		by_focus = false
		by_loadout = false
	elseif ctx.focus then
		hot, why = true, "focus"
		by_focus, after_focus = true, true
		aimed = aimed or ctx.aim_cam == true or ctx.free_aim == true
		by_phone, by_nav, by_loadout = false, false, false
	elseif ctx.nav then
		hot, why = true, "markers"
		by_nav = true
		by_phone = false
		by_focus = false
		by_loadout = false
	elseif ctx.loadout then
		hot, why = true, "loadout"
		by_loadout = true
		by_phone = false
		by_nav = false
		by_focus = false
	elseif cfg.cam_framing_only or cfg.combat_handoff or cfg.combat_hide_arrows then
		hot, why = detect_combat(ctx, cfg)
		if hot then
			aimed = true
			by_phone = false
			by_nav = false
			by_focus = false
			by_loadout = false
		end
	end
	if hot then
		last_hot = ctx.clock
		reason = why
	end
	if phase == "active" and not hot then
		by_phone = false
		by_nav = false
		by_focus = false
		by_loadout = false
		after_focus, aimed = false, false
	end

	if not by_phone then
		by_cabin = false
	end
	if by_phone or by_nav or by_loadout then
		after_focus, aimed = false, false
	end

	local return_delay = if after_focus then (if aimed then math.min(cfg.return_delay, FOCUS_AIM_RETURN) else 0)
		elseif by_cabin then math.min(cfg.return_delay, CABIN_RETURN) else cfg.return_delay
	local calm = not hot and ctx.clock - last_hot >= return_delay
	local blend = cfg.blend_seconds
	local ease_ms: number? = nil

	local function start_out()
		phase = "out"
		ease_ms = math.max(MIN_EASE_MS, level * blend * 1000)
	end
	local function start_in()
		phase = "in"
		ease_ms = if after_focus then math.min(FOCUS_EASE_MS, blend * 1000)
			else math.max(MIN_EASE_MS, (1 - level) * blend * 1000)
	end

	if (by_cabin or by_focus) and hot then
		if phase ~= "game" then
			phase, level = "game", 0
			ease_ms = if by_focus then math.min(FOCUS_EASE_MS, blend * 1000) else 0
		end
	elseif by_cabin and phase == "game" then
		if calm then
			phase, level, ease_ms = "active", 1, 0
		end
	elseif phase == "active" then
		if hot then
			start_out()
		end
	elseif phase == "out" then
		-- A phone app needs a complete release even when the configured return
		-- delay is shorter than the glide. Don't reverse it halfway through.
		if calm and not by_phone then
			start_in()
		else
			level -= dt / blend
			if level <= 0 then
				level = 0
				phase = "game"
			end
		end
	elseif phase == "game" then
		if calm then
			start_in()
		end
	elseif phase == "in" then
		if hot then
			start_out()
		else
			level += dt / (if after_focus then math.min(FOCUS_EASE_MS / 1000, blend) else blend)
			if level >= 1 then
				level = 1
				phase = "active"
			end
		end
	end

	local stepping_aside = phase == "out" or phase == "game"
	local hands_off = by_phone or by_nav or by_focus or by_loadout or cfg.combat_handoff
	-- Keep navigation fades independent of the lens. Framing only leaves
	-- special views to the game immediately, without a preset return delay.
	local suspended = if cfg.cam_framing_only then hot else hands_off and stepping_aside
	local hide_arrows = by_phone or by_nav or by_focus or by_loadout or cfg.combat_hide_arrows
	local arrow_factor = if hide_arrows then smoothstep(level) else 1.0
	local view_factor = if hands_off then smoothstep(level) else 1.0
	if cfg.cam_framing_only or not hands_off then
		ease_ms = nil
	end
	return suspended, ease_ms, arrow_factor, view_factor
end

-- Neither the phone nor Focus can share an active script camera.
function Combat.clean_screen(): boolean
	return (by_phone or by_focus) and (phase == "out" or phase == "game")
end

-- Stable across a glide, unlike the percentage in the menu row.
function Combat.report_state(): (string, string?)
	return phase, if phase == "active" then nil else reason
end

function Combat.status(): string
	if phase == "active" then
		return "clear"
	end
	return string.format("%s %.0f%% (%s)", phase, level * 100, reason)
end

return Combat
