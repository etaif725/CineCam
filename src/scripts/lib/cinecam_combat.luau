--!nonstrict
-- Handing the screen back to the game. While the player aims or shoots from a vehicle, or has
-- the phone out, the mod steps aside: the camera glides back to the game's own view (drive-by
-- or the first-person phone view) and the arrows fade out. When that has been quiet for
-- the return delay, both come back the same way.
--
-- Quick Navigation (held D-pad Down), the loadout wheel (held LB), and the cinematic camera
-- take the view. Those need the game's own camera, so markers and the loadout work as vanilla.
-- Focus and highlights keep the CineCam shot, so nothing moves when they start or end. If the
-- game puts its own camera on screen for Focus, CineCam steps aside and glides back after.
-- Focus never brings CineCam back over a drive-by. Garages and shops stand CineCam down
-- before this runs.
--
-- `level` is how much of the CineCam view is showing (1 = all of it, 0 = the game's view). It
-- moves at 1 / blend_seconds, so reversing mid-blend takes only the time already travelled.

local Config = require("cinecam_config")

local Combat = {}

local MIN_EASE_MS = 50
-- Focus already waits out its own release delay before it lets go, so the full combat
-- return delay on top only kept the game camera up longer.
local FOCUS_RETURN = 0.25

local phase = "active" -- "active" | "out" | "game" | "in"
local level = 1.0
local last_hot = -math.huge
local reason = ""
local by_phone = false -- the current handoff is for the phone (it always hands off)
local by_nav = false -- Quick Navigation or cinematic: the game camera has to be free
local by_focus = false -- the game put its own camera on screen for Focus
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
	if ctx.player ~= nil and call_bool("PLAYER::IS_PLAYER_FREE_AIMING", "i32->b", ctx.player) then
		return true, "free aim"
	end
	if call_bool("CAMERA::IS_AIM_CAM_ACTIVE", "->b") then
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
	by_nav = false
	by_focus = false
	by_loadout = false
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
		by_nav = false
		by_focus = false
		by_loadout = false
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
	elseif ctx.focus and ctx.focus_taken then
		hot, why = true, "focus"
		by_focus = true
		by_phone = false
		by_nav = false
		by_loadout = false
	elseif cfg.combat_handoff or cfg.combat_hide_arrows then
		if ctx.focus then
			-- Focus can report an aim camera and free aim. Only the player's own aim counts, and
			-- a drive-by that already has the screen keeps it until Focus ends.
			hot, why = detect_deliberate(ctx, cfg)
			local combat_view = (phase == "out" or phase == "game") and not (by_phone or by_nav or by_loadout or by_focus)
			if not hot and combat_view then
				hot, why = true, reason
			end
		else
			hot, why = detect_combat(ctx, cfg)
		end
		if hot then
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
	end

	local return_delay = if by_focus then math.min(cfg.return_delay, FOCUS_RETURN) else cfg.return_delay
	local calm = ctx.clock - last_hot >= return_delay
	local blend = cfg.blend_seconds
	local ease_ms: number? = nil

	local function start_out()
		phase = "out"
		ease_ms = math.max(MIN_EASE_MS, level * blend * 1000)
	end
	local function start_in()
		phase = "in"
		ease_ms = math.max(MIN_EASE_MS, (1 - level) * blend * 1000)
	end

	if phase == "active" then
		if hot then
			start_out()
		end
	elseif phase == "out" then
		if calm then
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
			level += dt / blend
			if level >= 1 then
				level = 1
				phase = "active"
			end
		end
	end

	local stepping_aside = phase == "out" or phase == "game"
	local hands_off = by_phone or by_nav or by_focus or by_loadout or cfg.combat_handoff
	local suspended = hands_off and stepping_aside
	local hide_arrows = by_phone or by_nav or by_focus or by_loadout or cfg.combat_hide_arrows
	local arrow_factor = if hide_arrows then smoothstep(level) else 1.0
	local view_factor = if hands_off then smoothstep(level) else 1.0
	if not hands_off then
		ease_ms = nil
	end
	return suspended, ease_ms, arrow_factor, view_factor
end

-- The phone is taking or holding the view. Its camera and streaming apps render the world
-- from their own lens, so CineCam must not steer streaming or keep a script camera active.
function Combat.clean_screen(): boolean
	return by_phone and (phase == "out" or phase == "game")
end

function Combat.status(): string
	if phase == "active" then
		return "clear"
	end
	return string.format("%s %.0f%% (%s)", phase, level * 100, reason)
end

return Combat
