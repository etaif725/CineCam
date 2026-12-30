--!nonstrict
-- Tire effects. Drift trails join the last few rear-axle positions in world space.
-- Smoke comes from whichever wheels the drivetrain says are slipping.
local Config = require("cinecam_config")
local Features = require("cinecam_features")
local Raster = require("cinecam_raster")
local Drivetrain = require("cinecam_drivetrain")
local Smoke = require("cinecam_smoke")
local Wheels = {}
local NEON = { { .1, .88, 1 }, { 1, .16, .64 } }
local EMBER = { { 1, .32, .06 }, { 1, .32, .06 } }
local CORE = { 1, .95, .85 }
local SAMPLE, CAP, TRAIL = 1 / 30, 12, .26
-- Smoke starts before the drift camera. Vanilla tires already smoke on a light slide.
local SMOKE_SLIP, SMOKE_FULL, SMOKE_SPEED = math.rad(6), math.rad(24), 4
local BURNOUT_HOLD, BURNOUT_SPEED = .5, 8
local history = {}
for i = 1, CAP do history[i] = {} end
local head, count, clock, next_sample = 0, 0, 0, 0
local vehicle, connected, was_smoking = nil, false, false
local current, car, slips = {}, {}, {}
local burn_t = 0

function Wheels.reset()
	vehicle, connected, was_smoking = nil, false, false
	head, count, clock, next_sample = 0, 0, 0, 0
	burn_t = 0
	Smoke.reset()
	Drivetrain.reset()
end

local function axle(p, axles, slide)
	local along, up = -axles.rear, axles.bottom
	p.x = car.x + car.fx * along + car.ux * up
	p.y = car.y + car.fy * along + car.uy * up
	p.z = car.z + car.fz * along + car.uz * up
	p.dx, p.dy = car.rx * axles.track, car.ry * axles.track
	p.time, p.slide = clock, slide
end

local function frame(ctx, state)
	local fx, fy, fz = ctx.fx, ctx.fy, ctx.fz
	local flat = math.sqrt(fx * fx + fy * fy)
	local rx, ry = fy / flat, -fx / flat
	car.x, car.y, car.z = ctx.px, ctx.py, ctx.pz
	car.fx, car.fy, car.fz, car.rx, car.ry = fx, fy, fz, rx, ry
	car.ux, car.uy, car.uz = ry * fz, -rx * fz, rx * fy - ry * fx
	car.vx, car.vy = state.vx, state.vy
end

local function on_road(name)
	local ok, value = pcall(vise.native.call, name, "h->b", vehicle)
	return ok and value == true
end

local function smoothstep(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Drift-camera slide stays at 0 until 12 degrees. Smoke follows the measured slip.
local function smoke_slide(state)
	local slip = math.abs(state.slip or 0)
	local speed = state.speed or 0
	return smoothstep((slip - SMOKE_SLIP) / (SMOKE_FULL - SMOKE_SLIP))
		* smoothstep((speed - SMOKE_SPEED) / 4)
end

local function trails(axles, slide, colors)
	local newer = nil
	local drawn = false
	local active = slide > .025
	if active then
		if not connected or clock >= next_sample then
			head = head % CAP + 1
			local p = history[head]
			axle(p, axles, slide)
			p.join = connected
			count = math.min(count + 1, CAP)
			next_sample = if connected then math.max(clock, next_sample + SAMPLE) else clock + SAMPLE
		else
			axle(current, axles, slide)
			current.join = true
			newer = current
		end
	end
	connected = active
	for i = 0, count - 1 do
		local p = history[(head - 1 - i) % CAP + 1]
		local age = clock - p.time
		if age >= TRAIL then
			count = i
			break
		end
		if newer and newer.join and (p.x - newer.x)^2 + (p.y - newer.y)^2 + (p.z - newer.z)^2 < 25 then
			for side = -1, 1, 2 do
				local x, y, z = p.x + side * p.dx, p.y + side * p.dy, p.z
				if Raster.depth(x, y, z) > 1 then
					local nx, ny = newer.x + side * newer.dx, newer.y + side * newer.dy
					local fade = (1 - age / TRAIL) * math.min(p.slide, newer.slide)
					local rgb = colors[if side < 0 then 1 else 2]
					Raster.segment(x, y, z, nx, ny, newer.z, rgb, fade * .35, 13 * fade)
					Raster.segment(x, y, z, nx, ny, newer.z, rgb, fade, 5 * fade)
					Raster.segment(x, y, z, nx, ny, newer.z, CORE, fade * .9, 1.5)
					drawn = true
				end
			end
		end
		newer = p
	end
	return drawn
end

local function wheel_gate(key, mode, why)
	if not mode then
		Features.set(key, "disabled", "setting", false, why ~= "no_axles")
	elseif why == "no_axles" or why == "no_renderer" then
		Features.set(key, "unsupported", why, mode, false)
	elseif why then
		Features.set(key, "blocked", why, mode, true)
	end
end

function Wheels.build(dt, ctx, cfg, view, state, axles)
	local colors = if cfg.drift_trails == "neon" then NEON elseif cfg.drift_trails == "ember" then EMBER else nil
	local smoking = cfg.tire_smoke == "mist" or cfg.tire_smoke == "dense"
	-- Tire smoke is its own switch. Vanilla presets keep Effects strength at 0.
	local trails_on = colors ~= nil and cfg.fx_strength > 0
	local why = if not axles then "no_axles" elseif not (trails_on or smoking) then nil
		elseif view <= 0 then "no_view" elseif not Raster.camera().ok then "no_camera"
		elseif ctx.fx^2 + ctx.fy^2 < .01 then "vertical" else nil
	local smoke_gate = why or (if smoking and not (vise.ui and vise.ui.draw_image) then "no_renderer" else nil)
	wheel_gate("smoke", smoking and cfg.tire_smoke, smoke_gate)
	wheel_gate("trails", colors and cfg.drift_trails, why or (if not trails_on then "strength" else nil))
	if why or not (trails_on or smoking) then
		if vehicle then Wheels.reset() end
		return
	end
	if vehicle ~= ctx.veh or dt > .2 then Wheels.reset() end
	vehicle = ctx.veh
	clock += dt
	frame(ctx, state)
	local _, assumed = Drivetrain.identify(vehicle, axles.model, axles.body)
	local strength = math.min(1, (if cfg.fx_strength > 0 then cfg.fx_strength else 1) * view)
	local speed = state.speed or 0
	local held = smoking and on_road("VEHICLE::_IS_VEHICLE_HANDBRAKE_ON")
	local game_burn = smoking and on_road("VEHICLE::IS_VEHICLE_IN_BURNOUT")
	-- Camera burnout waits on foot brake, look-behind and a chase shot. Smoke follows the tires.
	local asking = smoking and ctx.gas == true and speed < BURNOUT_SPEED
		and (ctx.brake == true or held)
	if asking then
		burn_t += dt
	else
		burn_t = 0
	end
	local burnout = game_burn or burn_t >= BURNOUT_HOLD
	local handbrake = held and speed > 5
	local slip = if smoking then smoke_slide(state) else 0
	local front, rear = Drivetrain.slip(slip, speed, burnout, ctx.gas, handbrake)
	local slide = if trails_on then state.slide * math.min(1, cfg.fx_strength * view) else 0
	local slipping = smoking and math.max(front, rear) > .03
	local grounded = (slide > .025 or slipping)
		and on_road("VEHICLE::IS_VEHICLE_ON_ALL_WHEELS")

	if trails_on then
		local drawn = trails(axles, if grounded then slide else 0, colors)
		if slide > .025 and not grounded then
			Features.set("trails", "blocked", "not_grounded", cfg.drift_trails, true)
		elseif drawn then
			Features.set("trails", "active", "rear", cfg.drift_trails, true)
		else
			Features.set("trails", "idle", if connected then "no_segment" else "no_slide", cfg.drift_trails, true)
		end
	else
		count, connected = 0, false
	end
	if smoking then
		if not grounded then front, rear = 0, 0 end
		slips[1], slips[2], slips[3], slips[4] = front, front, rear, rear
		-- Slow motion slows the smoke too. A trail stays tied to the car's own frames.
		local step = ctx.game_step
		if type(step) ~= "number" or step <= 0 or step > dt then step = dt end
		Smoke.paint(Config.color("smoke_left_color"), Config.color("smoke_right_color"), cfg.smoke_mix)
		Smoke.build(step, car, axles, slips, cfg.tire_smoke, strength, math.min(1, view))
		if not smoke_gate then
			if slipping and not grounded then
				Features.set("smoke", "blocked", "not_grounded", cfg.tire_smoke, true)
			elseif slipping then
				-- Report the emitting axles, not the model or the pedal inputs.
				local wheels = if front <= .03 then "rear" elseif rear <= .03 then "front" else "all"
				Features.set("smoke", "active", if assumed then "assumed_" .. wheels else wheels, cfg.tire_smoke, true)
			elseif Smoke.live() > 0 then
				Features.set("smoke", "active", "fading", cfg.tire_smoke, true)
			else
				Features.set("smoke", "idle", "no_slip", cfg.tire_smoke, true)
			end
		end
	elseif was_smoking then
		Smoke.reset()
	end
	was_smoking = smoking
end

function Wheels.status()
	return string.format("%s, smoke %d", Drivetrain.status(), Smoke.live())
end

Wheels.draw_smoke = Smoke.draw

return Wheels
