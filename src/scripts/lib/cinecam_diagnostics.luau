-- Read-only, opt-in frame recorder. Keep transitions instead of a frame dump.
local Camera = require("cinecam_camera")
local Combat = require("cinecam_combat")
local Scene = require("cinecam_scene")
local Presets = require("cinecam_presets")
local Features = require("cinecam_features")

local Diagnostics = {}
-- Opt-in at build time only. No player setting, report state or hot export.
function Diagnostics.start_drive()
	Diagnostics.drive = require("cinecam_incidents").new()
	return Diagnostics.drive
end

function Diagnostics.drive_step(ctx, raster, dt)
	local drive = Diagnostics.drive
	if not drive then return end
	local ok, err
	if raster then
		if not ctx.trace then return end
		ok, err = pcall(drive.finish, drive, ctx, raster)
	else
		ok, err = pcall(drive.begin, drive, ctx, dt)
	end
	if not ok then
		Diagnostics.drive, ctx.trace = nil, nil
		vise.log("cinejump disabled: " .. string.sub(tostring(err), 1, 180))
	end
end

local MAX_ROWS = 64
local FOLLOW_MS = 250
local stats, timeline, measure_size
local prev, row
local prev_vehicle, prev_x, prev_y, prev_z
local follow_at, last_burst
-- Scratch samples are never exported. Only aggregate timing counts leave this module.
local timing, prior
local timing_keys = {
	"timed_frames", "tick_game_diff_ms", "tick_game_max_diff_ms", "frame_gaps", "duplicate_ticks",
	"moving_pairs", "repeated_positions", "refreshed_positions", "position_current", "position_previous", "position_unclear",
	"lens_current", "lens_previous", "lens_unmatched",
}

function Diagnostics.reset(restored, row_size)
	measure_size = row_size
	stats = if restored then restored.stats else {
		frames = 0, worst_frame_ms = 0, frames_over_50ms = 0,
		lens_steps_over_80cm = 0, max_step_cm = 0, max_fov_step_deg = 0,
		visibility_changes = 0, phone_changes = 0, view_changes = 0,
		missing_visibility_frames = 0, dropped_rows = 0,
	}
	-- A recording can have started before these counters were installed.
	for _, key in timing_keys do
		stats[key] = stats[key] or 0
	end
	timing, prior = {}, {}
	timeline = if restored then restored.timeline else {}
	-- A hot reload is not a jump. Never carry live handles across it.
	prev, row = {}, {}
	prev_vehicle, prev_x, prev_y, prev_z = nil, nil, nil, nil
	follow_at, last_burst = nil, -math.huge
end

function Diagnostics.export()
	return { stats = stats, timeline = timeline }
end

local function read(name, sig, expected, ...)
	local ok, value = pcall(vise.native.call, name, sig, ...)
	if ok and type(value) == expected and (expected ~= "number" or value - value == 0) then
		return value
	end
	return nil
end

local function distance(x, y, z)
	return math.sqrt(x * x + y * y + z * z)
end

local function finite(v)
	return type(v) == "number" and v - v == 0
end

local function measure_timing(ctx, dt, dx, dy, dz)
	if ctx.refreshed then stats.refreshed_positions += 1 end
	local game_dt = read("MISC::GET_FRAME_TIME", "->f32", "number")
	if not game_dt or game_dt <= 0 or game_dt > 1 then return end
	local diff = math.round(math.abs(dt - game_dt) * 1000)
	stats.timed_frames += 1
	stats.tick_game_diff_ms += diff
	stats.tick_game_max_diff_ms = math.max(stats.tick_game_max_diff_ms, diff)
	local frame = read("MISC::GET_FRAME_COUNT", "->i32", "number")
	if not frame then return end
	timing.frame, timing.dt = frame, game_dt
	-- Judge the game's own samples, not the position CineCam corrected from them.
	timing.x, timing.y, timing.z = ctx.sx, ctx.sy, ctx.sz
	timing.px, timing.py, timing.pz = ctx.px, ctx.py, ctx.pz
	local ok, vx, vy, vz = pcall(vise.native.call, "ENTITY::GET_ENTITY_VELOCITY", "h,i32->v3", ctx.veh, -1)
	if ok and finite(vx) and finite(vy) and finite(vz) then
		timing.vx, timing.vy, timing.vz = vx, vy, vz
	end
	local settled, x, y, z = Camera.settled_pose()
	if settled and row.own_screen == true then
		timing.cx, timing.cy, timing.cz = x, y, z
	end
	if ctx.veh ~= prev_vehicle or not prior.frame then return end
	if frame ~= prior.frame + 1 then
		if frame == prior.frame then stats.duplicate_ticks += 1
		else stats.frame_gaps += 1 end
		return
	end
	local mx, my, mz = ctx.sx - prior.x, ctx.sy - prior.y, ctx.sz - prior.z
	local moved = distance(mx, my, mz)
	if moved > 30 then return end
	-- The final camera getter may still expose the previous frame on this thread.
	-- Compare world positions only when the two writes are distinguishable.
	if timing.cx and prior.cx and finite(dx) and finite(dy) and finite(dz)
		and distance(x - prior.cx, y - prior.cy, z - prior.cz) > 0.10 then
		local rx, ry, rz = ctx.px + dx, ctx.py + dy, ctx.pz + dz
		if distance(rx - x, ry - y, rz - z) < 0.04 then stats.lens_current += 1
		elseif distance(rx - prior.cx, ry - prior.cy, rz - prior.cz) < 0.04 then
			stats.lens_previous += 1
			row.previous_lens = true
		else stats.lens_unmatched += 1 end
	end
	if not timing.vx or not prior.vx then return end
	-- Use the same midpoint velocity for both hypotheses. Ignore tiny changes in
	-- frame time and abrupt velocity changes (impacts, sharp turns, reversals).
	local ux, uy, uz = (vx + prior.vx) / 2, (vy + prior.vy) / 2, (vz + prior.vz) / 2
	local speed = distance(ux, uy, uz)
	if speed < 5 or distance(vx - prior.vx, vy - prior.vy, vz - prior.vz) > speed * 0.15 then return end
	stats.moving_pairs += 1
	if moved < 0.0001 then
		stats.repeated_positions += 1
		return
	end
	local separation = speed * math.abs(game_dt - prior.dt)
	if separation < 0.05 then return end
	local now = distance(mx - ux * game_dt, my - uy * game_dt, mz - uz * game_dt)
	local last = distance(mx - ux * prior.dt, my - uy * prior.dt, mz - uz * prior.dt)
	local tolerance = math.min(separation * 0.4, 0.02 + moved * 0.10)
	if now < tolerance then stats.position_current += 1
	elseif last < tolerance then stats.position_previous += 1
	else stats.position_unclear += 1 end
end

local function measure(ctx)
	if not ctx.in_vehicle then
		row.view = "on foot"
		return nil
	end
	-- Do not probe vehicle or camera natives during a scene or stand-down.
	if ctx.stunt or ctx.stand_reason or Scene.active() then
		row.view = if ctx.stunt then "stunt jump" else ctx.stand_reason or Scene.reason()
		return nil
	end
	row.preset = Features.preset(Presets.active_key())
	row.phase, row.reason = Combat.report_state()
	row.focus, row.focus_taken = ctx.focus, ctx.focus_taken
	row.phone = ctx.phone
	row.phone_ui, row.phone_active, row.phone_task = ctx.phone_ui, ctx.phone_active, ctx.phone_task
	row.phone_first, row.cell_cam = ctx.phone_first, ctx.phone_camera
	row.visible = read("ENTITY::IS_ENTITY_VISIBLE", "h->b", "boolean", ctx.veh)
	row.on_screen = read("ENTITY::IS_ENTITY_ON_SCREEN", "h->b", "boolean", ctx.veh)
	row.alpha = read("ENTITY::GET_ENTITY_ALPHA", "h->i32", "number", ctx.veh)
	row.lod_dist = read("ENTITY::GET_ENTITY_LOD_DIST", "h->i32", "number", ctx.veh)
	local near = read("CAMERA::GET_FINAL_RENDERED_CAM_NEAR_CLIP", "->f32", "number")
	if near then row.near_mm = math.round(near * 1000) end
	if row.visible == nil or row.on_screen == nil or row.alpha == nil then
		stats.missing_visibility_frames += 1
	end
	local speed = read("ENTITY::GET_ENTITY_SPEED", "h->f32", "number", ctx.veh)
	if speed then row.speed_kmh = math.round(speed * 3.6) end
	return Camera.report_frame(ctx, row)
end

local function save(frame, cause)
	if not frame.frame or (#timeline > 0 and timeline[#timeline].frame == frame.frame) then
		return
	end
	local entry = table.clone(frame)
	entry.cause = cause
	if measure_size then entry._bytes = measure_size(entry) end
	if #timeline >= MAX_ROWS then
		table.remove(timeline, 1)
		stats.dropped_rows += 1
	end
	table.insert(timeline, entry)
end

local function transition(same)
	if not prev.frame then return "start" end
	local view = row.view ~= prev.view or row.phase ~= prev.phase or row.reason ~= prev.reason
		or row.own_screen ~= prev.own_screen
	local phone = row.phone_ui ~= prev.phone_ui or row.phone_active ~= prev.phone_active or row.phone_task ~= prev.phone_task
		or row.phone_first ~= prev.phone_first or row.cell_cam ~= prev.cell_cam or row.phone ~= prev.phone
	local visibility = row.visible ~= prev.visible or row.on_screen ~= prev.on_screen or row.alpha ~= prev.alpha
	if view then stats.view_changes += 1 end
	if same and row.phase and prev.phase then
		if phone then stats.phone_changes += 1 end
		if visibility then stats.visibility_changes += 1 end
	end
	if view then return "view" end
	if not same and row.phase then return "vehicle" end
	if visibility then return "visibility" end
	if phone then return "phone" end
	if row.lod_dist ~= prev.lod_dist then return "LOD distance" end
	if row.focus ~= prev.focus or row.focus_taken ~= prev.focus_taken then return "focus" end
	if row.preset ~= prev.preset then return "preset" end
	if row.echo ~= prev.echo then return "echo" end
	if row.blocked ~= prev.blocked or row.obstruction ~= prev.obstruction then return "collision" end
	return nil
end

function Diagnostics.frame(dt, clock, ctx)
	table.clear(row)
	stats.frames += 1
	row.frame, row.ms, row.dt_ms = stats.frames, math.round(clock * 1000), math.round(dt * 1000)
	stats.worst_frame_ms = math.max(stats.worst_frame_ms, row.dt_ms)
	if dt > 0.05 then stats.frames_over_50ms += 1 end
	local x, y, z = measure(ctx)
	table.clear(timing)
	if row.phase then measure_timing(ctx, dt, x, y, z) end
	-- Match a previous-frame lens to its own car sample. Otherwise a hitch
	-- registers the extra distance the car travelled as a camera jump.
	if row.previous_lens then
		x, y, z = x + ctx.px - prior.px, y + ctx.py - prior.py, z + ctx.pz - prior.pz
		row.range_cm, row.height_cm = math.round(distance(x, y, z) * 100), math.round(z * 100)
	end
	prior, timing = timing, prior
	local same = ctx.veh ~= nil and ctx.veh == prev_vehicle
	if same and x and prev_x then
		local dx, dy, dz = x - prev_x, y - prev_y, z - prev_z
		row.step_cm = math.round(math.sqrt(dx * dx + dy * dy + dz * dz) * 100)
		stats.max_step_cm = math.max(stats.max_step_cm, row.step_cm)
		if row.step_cm > 80 then stats.lens_steps_over_80cm += 1 end
		row.fov_step_deg = math.round((row.fov_deg - prev.fov_deg) * 10) / 10
		stats.max_fov_step_deg = math.max(stats.max_fov_step_deg, math.abs(row.fov_step_deg))
	end
	local cause = transition(same)
	-- Sustained low FPS or a fast orbit should not evict every other incident.
	if not cause and row.ms - last_burst >= 1000 then
		if (row.step_cm or 0) > 80 then cause = "lens step"
		elseif math.abs(row.fov_step_deg or 0) > 4 then cause = "FOV step"
		elseif dt > 0.05 then cause = "slow frame" end
		if cause then last_burst = row.ms end
	end
	if cause then
		save(prev, "before")
		save(row, cause)
		follow_at = row.ms + FOLLOW_MS
	elseif follow_at and row.ms >= follow_at then
		save(row, "after")
		follow_at = nil
	end
	prev_vehicle, prev_x, prev_y, prev_z = ctx.veh, x, y, z
	prev, row = row, prev
end

function Diagnostics.finish()
	save(prev, "stop")
end

return Diagnostics
