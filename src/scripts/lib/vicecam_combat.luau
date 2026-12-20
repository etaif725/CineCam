--!nonstrict
-- Handing the screen back to the game. While the player aims or shoots from a vehicle, or has
-- the phone out, the mod steps aside: the camera eases back to the game's own view (drive-by,
-- or the first-person phone view) and the arrows fade out. When that has been quiet for the
-- return delay, both come back the same way.
--
-- Unarmed Focus, Quick Navigation (held D-pad Down), the loadout wheel (held LB),
-- the cinematic camera and a mod shop take the view. Those need the game's own camera,
-- so Focus look and highlights, markers, the loadout and the shop all work as vanilla.
-- Focus never brings ViceCam back over a drive-by.
-- A shop preview leaves ViceCam on screen until the preview key is pressed again.
--
-- `level` is how much of the ViceCam view is showing (1 = all of it, 0 = the game's view). It
-- moves at 1 / blend_seconds, so reversing mid-blend takes only the time already travelled.

local Config = require("vicecam_config")

local Combat = {}

local MIN_EASE_MS = 50

local phase = "active" -- "active" | "out" | "game" | "in"
local level = 1.0
local last_hot = -math.huge
local reason = ""
local by_phone = false -- the current handoff is for the phone (it always hands off)
local by_nav = false -- Quick Navigation or cinematic: the game camera has to be free
local by_focus = false -- unarmed Focus: the game's own look and highlights need the screen
local by_loadout = false -- hold LB / Tab: the loadout wheel needs the game camera and right stick
local by_shop = false -- mod shop: the game's customization camera needs the screen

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
		return true, "aim key"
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
	by_shop = false
end

Combat.reset = reset

-- Returns:
--   suspended:    the ViceCam camera must not render (the game has the view)
--   ease_ms:      ease time for a suspend change made this tick, or nil
--   arrow_factor: 0..1 multiplier for arrow alpha
--   view_factor:  0..1 how much of the ViceCam view is on screen (for the speed effects)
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
		by_shop = false
	elseif ctx.nav then
		hot, why = true, "markers"
		by_nav = true
		by_phone = false
		by_focus = false
		by_loadout = false
		by_shop = false
	elseif ctx.loadout then
		hot, why = true, "loadout"
		by_loadout = true
		by_phone = false
		by_nav = false
		by_focus = false
		by_shop = false
	elseif ctx.shop and not ctx.shop_preview then
		-- Shops keep the game camera unless the menu allows ViceCam, or the preview key is on.
		hot, why = true, "mod shop"
		by_shop = true
		by_phone = false
		by_nav = false
		by_focus = false
		by_loadout = false
	elseif ctx.focus then
		-- Vanilla Focus look and highlights need the game camera on the same frame.
		hot, why = true, "focus"
		by_focus = true
		by_phone = false
		by_nav = false
		by_loadout = false
		by_shop = false
	elseif cfg.combat_handoff or cfg.combat_hide_arrows then
		hot, why = detect_combat(ctx, cfg)
		if hot then
			by_phone = false
			by_nav = false
			by_focus = false
			by_loadout = false
			by_shop = false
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
		by_shop = false
	end

	local calm = ctx.clock - last_hot >= cfg.return_delay
	-- The preview key is a direct request. Do not wait out the combat return delay.
	if ctx.shop_preview and reason == "mod shop" then
		calm = true
	end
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
			-- Focus and a mod shop already have the game camera coming up. Hand off at once
			-- so ViceCam does not fight that view.
			if by_focus or by_shop then
				ease_ms = 0
			end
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
	local hands_off = by_phone or by_nav or by_focus or by_loadout or by_shop or cfg.combat_handoff
	local suspended = hands_off and stepping_aside
	local hide_arrows = by_phone or by_nav or by_focus or by_loadout or by_shop or cfg.combat_hide_arrows
	local arrow_factor = if hide_arrows then smoothstep(level) else 1.0
	local view_factor = if hands_off then smoothstep(level) else 1.0
	if not hands_off then
		ease_ms = nil
	end
	return suspended, ease_ms, arrow_factor, view_factor
end

function Combat.status(): string
	if phase == "active" then
		return "clear"
	end
	return string.format("%s %.0f%% (%s)", phase, level * 100, reason)
end

return Combat
