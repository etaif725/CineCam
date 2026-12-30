--!nonstrict
-- Turn signals ahead of GPS turns. The game owns the lights: this only switches one on
-- before a turn on the route and off again after it.
--
--   VEHICLE::SET_VEHICLE_INDICATOR_LIGHTS "h,b,b->": vehicle, left side, on
--   VEHICLE::_GET_LIGHTS_STATE "h,u32->b": whether a named light is on
--   PATH::_GET_JUNCTION_ID_CLOSEST_TO_COORDS "v3,buf->b": junction centre within 50 m
--   PATH::_GET_JUNCTION_ENTRANCE_CLOSEST_TO_COORDS "i32,v3->i32": its entrance within 30 m, or -1
--
-- A signal the player or the game set, or cancelled, is left alone for that turn.

local Features = require("cinecam_features")
local Signals = {}

local LIGHT = { left = 0xE91D4563, right = 0xF9C8D7FC }

local LEAD_SECONDS = 4.5
local LEAD_MIN = 30.0 -- metres. Also covers waiting at the line, where there is no arrival time
local LEAD_MAX = 110.0
local SHARP_DEG = 60.0 -- a corner this sharp signals even where no junction is on record
local SAME_TURN = 15.0 -- metres a corner may shift between route reads
local FORGET = 60.0 -- metres past a handled turn before it may signal again
local AT_TURN = 40.0 -- metres
local ALIGNED = math.cos(math.rad(20)) -- on the exit road
local STRAIGHT = math.cos(math.rad(30)) -- still on the approach heading
local PASSED = 15.0 -- metres beyond the corner on the approach heading: the turn was not taken
local RAMP_ENTRY = 25.0 -- metres into a sweeping ramp
local LOST_ROUTE = 0.75
local LOST_TURN = 3.0 -- seconds of driving without a trusted match
local SETTLE = 0.4 -- between two signals, so the last one is not read as the player's
local RESEND = 0.5
local MAX_SENDS = 3
local CANCELLED = 1.2 -- longer than the dark half of a blink
local JUNCTION_RETRY = 0.5

local lit = nil :: any
local handled = nil :: { x: number, y: number, reached: boolean }?
local wait = 0.0
local junction = { x = math.huge, y = math.huge, found = false, retry = 0.0 }
local junction_id = buffer.create(16)
local last_event = "idle"

local function call(name: string, sig: string, ...): (boolean, any)
	return pcall(vise.native.call, name, sig, ...)
end

local function near(ax: number, ay: number, bx: number, by: number, reach: number): boolean
	return (ax - bx) ^ 2 + (ay - by) ^ 2 < reach * reach
end

local function light_on(veh, side: string): boolean
	local ok, on = call("VEHICLE::_GET_LIGHTS_STATE", "h,u32->b", veh, LIGHT[side])
	return ok and on == true
end

local function send(veh, side: string, on: boolean)
	call("VEHICLE::SET_VEHICLE_INDICATOR_LIGHTS", "h,b,b->", veh, side == "left", on)
end

local function note(text: string)
	last_event = text
	vise.log("cinecam: signal " .. text)
end

local function finish(why: string, same_vehicle: boolean, switch_off: boolean)
	local was = lit
	lit = nil
	wait = SETTLE
	if switch_off then
		local exists = same_vehicle
		if not exists then
			local ok, yes = call("ENTITY::DOES_ENTITY_EXIST", "h->b", was.veh)
			exists = ok and yes == true
		end
		if exists then
			send(was.veh, was.side, false)
		end
	end
	note(string.format("%s off (%s%s)", was.side, why, if was.seen then "" else ", light never read back as on"))
	Features.set("signals", if was.seen then "idle" else "unconfirmed", why, true, true)
end

local function at_junction(x: number, y: number, z: number, dt: number): boolean
	if not near(x, y, junction.x, junction.y, SAME_TURN) then
		junction.x, junction.y, junction.found, junction.retry = x, y, false, 0
	end
	junction.retry -= dt
	if junction.found or junction.retry > 0 then
		return junction.found
	end
	junction.retry = JUNCTION_RETRY -- the game loads junctions around the player
	buffer.fill(junction_id, 0, 0)
	local ok, found = call("PATH::_GET_JUNCTION_ID_CLOSEST_TO_COORDS", "v3,buf->b", x, y, z, junction_id)
	if ok and found == true then
		local ok_entrance, index = call("PATH::_GET_JUNCTION_ENTRANCE_CLOSEST_TO_COORDS", "i32,v3->i32",
			buffer.readi32(junction_id, 0), x, y, z)
		junction.found = ok_entrance and type(index) == "number" and index >= 0
	end
	return junction.found
end

local function side_of(turn): string
	return if turn.uturn then "left" else turn.side
end

-- One signal per turn. A corner may signal again once the car has been there and gone.
local function handle(x: number, y: number)
	handled = { x = x, y = y, reached = false }
end

local function forget_handled(x: number, y: number)
	if handled == nil then
		return
	end
	if near(x, y, handled.x, handled.y, AT_TURN) then
		handled.reached = true
	elseif not near(x, y, handled.x, handled.y, if handled.reached then FORGET else LEAD_MAX + AT_TURN) then
		handled = nil
	end
end

-- A turn close enough to signal, and not just a bend in the road.
local function wanted(turn, speed: number, dt: number): (boolean, boolean)
	if turn.ahead <= 0 or turn.ahead > math.clamp(speed * LEAD_SECONDS, LEAD_MIN, LEAD_MAX) then
		return false, false
	end
	local known = at_junction(turn.cx, turn.cy, turn.z, dt)
	return turn.uturn or known or (math.abs(turn.angle) >= SHARP_DEG and not turn.long), known
end

local function follow(turn)
	lit.x, lit.y = turn.cx, turn.cy
	lit.ax, lit.ay, lit.ex, lit.ey = turn.ax, turn.ay, turn.ex, turn.ey
	lit.lost = 0
end

-- Why the signal should end now, or nil. The second value says the turn is behind us.
local function ended(dt: number, ctx, preview, speed: number): (string?, boolean)
	if preview == nil or not preview.fresh then
		lit.lost += dt
		return if lit.lost >= LOST_ROUTE then "route gone" else nil, false
	end
	local turn = preview.turn
	if turn ~= nil and near(turn.cx, turn.cy, lit.x, lit.y, SAME_TURN) then
		if side_of(turn) ~= lit.side then
			return "route changed", false
		end
		follow(turn)
		return if turn.long and preview.progress > turn.entry + RAMP_ENTRY then "on the ramp" else nil, true
	end

	-- The route no longer reports this turn: it was driven, skipped, or the route changed.
	local len = math.sqrt(ctx.fx * ctx.fx + ctx.fy * ctx.fy)
	local hx, hy = 0, 0
	if len > 1e-3 then
		hx, hy = ctx.fx / len, ctx.fy / len
	end
	if hx * lit.ex + hy * lit.ey > ALIGNED and near(ctx.px, ctx.py, lit.x, lit.y, AT_TURN) then
		return "turn done", true
	end
	local past = (ctx.px - lit.x) * lit.ax + (ctx.py - lit.y) * lit.ay
	if past > PASSED and hx * lit.ax + hy * lit.ay > STRAIGHT then
		return "turn not taken", true
	end
	if preview.confident and past < -LEAD_MIN then
		return "route changed", false
	end
	if speed > 1 then
		lit.lost += dt
	end
	return if lit.lost >= LOST_TURN then "turn left behind" else nil, true
end

-- True once the light has been on and then stayed off without our asking.
local function cancelled(dt: number): boolean
	if light_on(lit.veh, lit.side) then
		lit.seen, lit.dark = true, 0
		return false
	end
	lit.dark += dt
	if lit.seen then
		return lit.dark >= CANCELLED
	end
	if lit.sends < MAX_SENDS and lit.dark >= RESEND * lit.sends then
		lit.sends += 1
		send(lit.veh, lit.side, true)
	end
	return false
end

-- Whether the route has to be read for this driver.
function Signals.needed(ctx, cfg): boolean
	return cfg.signals_enabled == true and ctx.in_vehicle == true and ctx.driver == true and not ctx.boat
end

function Signals.tick(dt: number, ctx, cfg, preview, road_vehicle: boolean)
	wait = math.max(0, wait - dt)
	local allowed = Signals.needed(ctx, cfg) and road_vehicle
	if lit ~= nil then
		local same = ctx.in_vehicle and ctx.veh == lit.veh
		if not allowed or not same then
			finish(if same then "stood down" else "left the vehicle", same, true)
			return
		end
	end
	if not allowed then
		handled = nil
		Features.set("signals", if cfg.signals_enabled then "blocked" else "disabled",
			if not cfg.signals_enabled then "setting" elseif not ctx.driver then "no_driver" else "vehicle_or_hazards", cfg.signals_enabled, true)
		return
	end
	local speed = if ctx.motion then ctx.motion.speed or 0 else 0
	forget_handled(ctx.px, ctx.py)
	local turn = preview and preview.fresh and preview.confident and preview.turn

	if lit ~= nil then
		if cancelled(dt) then
			handle(lit.x, lit.y)
			finish("cancelled by the game or the player", true, false)
			return
		end
		local why, behind = ended(dt, ctx, preview, speed)
		if why == nil then
			return
		end
		if behind then
			handle(lit.x, lit.y)
			-- Two turns the same way, such as a median crossing: one signal covers both.
			if turn and side_of(turn) == lit.side and not near(turn.cx, turn.cy, lit.x, lit.y, SAME_TURN)
				and wanted(turn, speed, dt) then
				follow(turn)
				Features.set("signals", "active", "linked_" .. lit.side, true, true)
				return
			end
		end
		finish(why, true, true)
		return
	end

	if wait > 0 then return end
	if not turn then
		Features.set("signals", "idle", if not preview then "no_route" elseif not preview.fresh then "stale"
			elseif not preview.confident then "uncertain" else "no_turn", true, true)
		return
	end
	if handled ~= nil and near(turn.cx, turn.cy, handled.x, handled.y, SAME_TURN) then
		return
	end
	local signal, known = wanted(turn, speed, dt)
	if not signal then
		Features.set("signals", "idle", if turn.ahead > math.clamp(speed * LEAD_SECONDS, LEAD_MIN, LEAD_MAX)
			then "outside_lead" else "turn_filtered", true, true)
		return
	end
	if light_on(ctx.veh, "left") or light_on(ctx.veh, "right") then
		handle(turn.cx, turn.cy)
		note("left alone, one is already on")
		Features.set("signals", "blocked", "manual_indicator", true, true)
		return
	end
	local side = side_of(turn)
	lit = { veh = ctx.veh, side = side, seen = false, dark = 0, sends = 1, lost = 0 }
	follow(turn)
	send(ctx.veh, side, true)
	Features.set("signals", "active", if turn.uturn then "uturn_left" else side, true, true)
	note(string.format("%s on, %.0f m before a %.0f degree %s (%s, %s route)", side, turn.ahead, math.abs(turn.angle),
		if turn.uturn then "U-turn" else "turn", if known then "junction" else "no junction on record", tostring(preview.source)))
end

-- Give the lights back at once: scenes, shops, unload.
function Signals.release()
	if lit ~= nil then
		finish("stood down", false, true)
	end
	handled = nil
	junction.x, junction.y = math.huge, math.huge
end

function Signals.indicators(veh): (boolean, boolean)
	-- Keep an automatic signal active across the lamp's dark phase. Also
	-- reflect signals set outside CineCam without taking control of them.
	if lit and lit.veh == veh then return lit.side == "left", lit.side == "right" end
	return light_on(veh, "left"), light_on(veh, "right")
end

function Signals.status(): string
	return if lit ~= nil then lit.side .. " on" else last_event
end

return Signals
