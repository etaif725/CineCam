--!nonstrict
-- Reads vehicle data and draws on the game tick, under the game's own UI.
local Config = require("cinecam_config")
local Features = require("cinecam_features")
local Presets = require("cinecam_hud_presets")
local Instruments = require("cinecam_instruments")
local Hazards = require("cinecam_hazards")
local Hud = require("cinecam_hud")

local DriveHud = {}
local vehicle, category, design, lastFrame
local state = { enabled = {}, ratios = {} }
local nextKitCheck, blinkStart, nextRpm = 0, 0, 0
local nextFuel, nextCharge, nextHealth = 0, 0, 0
local equipped, reservoir = false, nil
local capacity, level = buffer.create(4), buffer.create(4)
local widths = { small = 410, normal = 510, large = 620 }
local NOS_LEVEL, NOS_CAPACITY = 0xA7726941, 0xDCF98A34
local HANDLING = "0x5649534556484746"
local HANDLING_BUDGET_MS = 2
local slowHandling = false

function DriveHud.export()
	return { slowHandling = slowHandling }
end

function DriveHud.adopt(saved)
	slowHandling = type(saved) == "table" and saved.slowHandling == true
end

local function read(name, signature, veh)
	local ok, value = pcall(vise.native.call, name, signature, veh)
	if ok then return value end
	return nil
end

local function fraction(amount, total)
	if type(total) == "number" and total > 0 and total < math.huge
		and type(amount) == "number" and amount >= 0 and amount < math.huge then
		return math.min(amount / total, 1)
	end
	return nil
end

local function petrol(veh)
	buffer.writef32(capacity, 0, -1)
	buffer.writef32(level, 0, -1)
	local ok = pcall(vise.native.call, "VEHICLE::_GET_VEHICLE_PETROL_CAPACITY_AND_LEVEL",
		"h,buf,buf->", veh, capacity, level)
	if not ok then return nil end
	return fraction(buffer.readf32(level, 0), buffer.readf32(capacity, 0))
end

local function handling(veh, field)
	if slowHandling then return nil end
	local millis = vise.perf and vise.perf.now_ms
	local timer = millis or (vise.time and vise.time.clock)
	local start = timer and timer()
	local ok, found, value = pcall(vise.native.call, HANDLING, "h,u32->b,f32", veh, field)
	if start then
		local cost = (timer() - start) * (if millis then 1 else 1000)
		if cost > HANDLING_BUDGET_MS then
			slowHandling = true
			vise.log(string.format("cinecam: NOS handling read took %.2f ms, using activation only", cost))
			return nil
		end
	end
	return if ok and found == true then value else nil
end

function DriveHud.hide(release)
	if release then Instruments.release() end
	if not vehicle then return end
	vehicle, category, design, lastFrame = nil, nil, nil, nil
	state.design = nil
	nextKitCheck, nextFuel, nextCharge, nextHealth, nextRpm = 0, 0, 0, 0, 0
	equipped, reservoir = false, nil
	state.left, state.right, state.hazard, state.nos = nil, nil, nil, nil
	state.warning, state.criticalSince = nil, nil
	table.clear(state.ratios)
end

local function nitrous(ctx, supported)
	if not supported then
		equipped, reservoir, state.nos = false, nil, nil
		nextKitCheck, nextCharge = 0, 0
		return
	end
	local now, veh = ctx.clock, ctx.veh
	if now >= nextKitCheck or (ctx.nitro and not equipped) then
		nextKitCheck = now + 1
		equipped = ctx.nitro or read("VEHICLE::_HAS_NITROUS", "h->b", veh) == true
		if not equipped then
			reservoir, nextCharge = nil, 0
		elseif not slowHandling and (not reservoir or reservoir <= 0) then
			reservoir = handling(veh, NOS_CAPACITY)
			nextCharge = 0
		end
	end
	if not equipped or slowHandling then
		state.nos = nil
	elseif now >= nextCharge or state.firing ~= ctx.nitro then
		state.nos = if reservoir then fraction(handling(veh, NOS_LEVEL), reservoir) else nil
		nextCharge = now + (if state.nos == nil then 0.5 elseif ctx.nitro then 0.08 else 0.2)
	end
end

local function unit_for(id, metric, values)
	if metric then return "kmh" end
	if (id == "vehicle.boat" or id == "vehicle.aircraft") and Instruments.has_knots(values) then return "kts" end
	return "mph"
end

local function speed_of(ctx, unit)
	local meters = math.abs(ctx.hud_speed or (ctx.motion and ctx.motion.speed) or 0)
	if unit == "kmh" then return meters * 3.6 end
	if unit == "kts" then return meters * 1.9438444924 end
	return meters * 2.2369362921
end

-- Report the cached readings the cluster actually uses, including between polls.
local function sensors(ctx, show, ratios)
	if equipped and slowHandling then
		Features.set("sensors", "blocked", "slow_read", true, true)
	elseif ctx.hud_speed == nil then
		if ctx.motion and ctx.motion.speed ~= nil then
			Features.set("sensors", "active", "motion_fallback", true, true)
		else
			Features.set("sensors", "failed", "speed_read", true, true)
		end
	elseif equipped and ratios.nos == nil then
		Features.set("sensors", "blocked", "activation_only", true, true)
	elseif show.fuel and ratios.fuel == nil then
		Features.set("sensors", "blocked", "no_fuel", true, true)
	elseif show.rpm and ratios.rpm == nil then
		Features.set("sensors", "blocked", "no_rpm", true, true)
	else
		Features.set("sensors", "active", if equipped then "nos_level" else "readings", true, true)
	end
end

function DriveHud.update(ctx, id)
	if vehicle ~= ctx.veh or category ~= id then
		DriveHud.hide(false)
		vehicle, category = ctx.veh, id
	end
	local preset = Presets.resolve(id)
	design = preset and preset.values or nil
	if not design then
		Features.set("hud", "unsupported", "vehicle", true, false)
		Features.set("sensors", "unsupported", "vehicle", true, false)
		Instruments.release()
		return
	end
	local ok, frame = pcall(vise.native.call, "0x030EFF3E882056A7", "->i32")
	if ok and type(frame) == "number" then
		if frame == lastFrame then return end
		lastFrame = frame
	end
	local cfg, show, ratios = Config.values, state.enabled, state.ratios
	show.rpm = cfg.hud_rpm and design["rpm.on"] ~= false
	show.fuel = cfg.hud_fuel and design["fuel.on"] ~= false
	nitrous(ctx, cfg.hud_nos and design["nos.on"] ~= false)
	show.nos = equipped
	state.nosStatus = equipped and slowHandling
	state.time, state.firing = ctx.clock, ctx.nitro
	state.metric = Config.measurement_system() ~= "imperial"
	state.unit = unit_for(id, state.metric, design)
	state.width = widths[cfg.drive_hud_size] or widths.normal
	state.low = cfg.drive_hud_height == "low"
	state.speed = speed_of(ctx, state.unit)
	ratios.speed = Instruments.ratio(design, "speed", state.speed, state.unit)
	ratios.nos = state.nos
	local motion = ctx.motion
	local forward = if motion then motion.vx * ctx.fx + motion.vy * ctx.fy else 0
	state.gear = if state.speed < 0.5 then "N" elseif not motion or not motion.confident then nil
		elseif forward > 0.1 then "D" elseif forward < -0.1 then "R" else nil
	if not show.fuel then
		nextFuel, ratios.fuel = 0, nil
	elseif ctx.clock >= nextFuel then
		nextFuel = ctx.clock + 0.2
		ratios.fuel = petrol(ctx.veh)
	end
	if ctx.clock >= nextHealth then
		nextHealth = ctx.clock + 0.2
		local health = read("VEHICLE::GET_VEHICLE_ENGINE_HEALTH", "h->f32", ctx.veh)
		state.warning = if type(health) ~= "number" or not (health >= 0 and health <= 0.70) then nil
			elseif health <= 0.35 then "red" else "yellow"
		state.criticalSince = if state.warning == "red" then state.criticalSince or ctx.clock else nil
	end
	if not show.rpm then
		nextRpm, ratios.rpm = 0, nil
	elseif ctx.clock >= nextRpm then
		nextRpm = ctx.clock + 1 / 45
		local rpm = read("VEHICLE::GET_VEHICLE_ENVEFF_SCALE", "h->f32", ctx.veh)
		ratios.rpm = Instruments.ratio(design, "rpm", rpm, state.unit)
	end
	local left, right, hazard = Hazards.indicators(ctx.veh)
	if left ~= state.left or right ~= state.right or hazard ~= state.hazard then blinkStart = ctx.clock end
	state.left, state.right, state.hazard = left, right, hazard
	state.blinkOn = (ctx.clock - blinkStart) % 0.8 < 0.4
	state.leftOn = state.blinkOn and (state.left or state.hazard)
	state.rightOn = state.blinkOn and (state.right or state.hazard)
	state.hazardOn = state.blinkOn and state.hazard
	state.lowFuel = ratios.fuel ~= nil and ratios.fuel <= 0.15
	state.nosOn = ctx.nitro == true
	-- Global gauge switches hide a gauge without rewriting the HUD preset.
	local draw = table.clone(design)
	if not show.rpm then draw["rpm.on"] = false end
	if not show.fuel then draw["fuel.on"] = false end
	if not show.nos then draw["nos.on"] = false end
	state.design = draw
	sensors(ctx, show, ratios)
	-- The VISE overlay covers the game's own UI, so the vehicle HUD never uses it.
	local count, reason = Instruments.draw(draw, state, Hud.viewport())
	if count > 0 then
		Features.set("hud", "active", Features.preset(preset.key), true, true)
	elseif reason == "picture_load" then
		Features.set("hud", "failed", reason, true, true)
	elseif reason == "no_renderer" then
		Features.set("hud", "unsupported", reason, true, false)
	else
		Features.set("hud", "blocked", reason or "no_gauges", true, true)
	end
end

function DriveHud.design()
	return state.design or design
end

return DriveHud
