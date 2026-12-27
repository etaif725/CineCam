-- Opt-in report timeline
start_driving()

local report = require("cinecam_report")
local old_dt, old_hud = DT, world.skip_hud
world.skip_hud, DT = true, 1 / 60
world.speed, world.look, world.gp_yaw, world.gp_pitch = 0, 0, 0, -5
world.fwd.x, world.fwd.y = 0, 1
world.veh_handle = "REPORT_TEST_0001"
tick(150)
local idle = world.phone_samples
world.phone_ui = true
tick(2)
world.phone_ui = false
tick()
check(world.phone_samples == idle, "no vehicle visibility polling before recording")
report.start()
tick(3)
local lod_before, writes = world.lod[world.veh_handle], world.lod_sets
world.lod[world.veh_handle] = 42
tick()
world.lod[world.veh_handle] = lod_before
tick()
local trace = report.build().timeline
check(trace[#trace - 1].lod_dist == 42 and trace[#trace - 1].near_mm > 0 and world.lod_sets == writes,
	"report measures LOD and rendered near clip without rewriting the vehicle")
world.interactive_focus = true
tick(5)
world.interactive_focus = false
tick(60)
world.pads.RS = true
tick(8)
world.pads.RS = nil
tick(10)
DT = 0.18
tick()
DT = 1 / 60
report.begin("2.1.2", report.export())
world.driveby = true
tick(60)
world.driveby = false
tick(160)
world.stunt_jump = true
tick(3)
world.stunt_jump = false
tick(150)
check(report.stop() and world.storage.bug_send == nil, "a hot-reloaded recording stops without sending")
local payload = world.storage.bug_report
local stats = payload.diagnostics
check(stats.worst_frame_ms == 180 and stats.frames_over_50ms == 1, "the raw hitch survives camera dt clamping and reload")
check(stats.max_step_cm > 80 and stats.lens_steps_over_80cm >= 2, "relative lens motion records both look-behind jumps")
local seen, previous, private = {}, 0, true
for _, row in payload.timeline do
	seen[row.cause], seen[row.view] = true, true
	if row.reason then seen[row.reason] = true end
	if row.frame <= previous or row.x or row.y or row.z or row.veh or row.ped or row.handle or row.px then private = false end
	previous = row.frame
end
check(private and seen.before and seen.after and seen.focus and seen["stunt jump"] and seen["drive-by"] and seen.rear,
	"ordered before/after frames explain Focus, rear view, combat and stunt transitions without handles or coordinates")
local stored_frames = stats.frames
tick(3)
check(report.send() and stats.frames == stored_frames and world.storage.bug_send, "Send queues the frozen diagnostic snapshot")
report.clear_saved()
report.start()
check(report.build().diagnostics.frames == 0, "starting again clears previous frame statistics")
local read_alpha = natives["ENTITY::GET_ENTITY_ALPHA"]
natives["ENTITY::GET_ENTITY_ALPHA"] = function() error("unavailable") end
tick()
natives["ENTITY::GET_ENTITY_ALPHA"] = read_alpha
check(report.build().diagnostics.missing_visibility_frames == 1, "unavailable visibility data is distinct from an invisible vehicle")
for i = 1, 190 do
	world.phone_ui = i % 2 == 1
	report.error(string.rep("x", 380) .. tostring(i))
	report.tick(5.1)
	tick()
end
local recording = report.export()
local cached = true
for _, list in { recording.diagnostics.timeline, recording.events, recording.errors, recording.samples } do
	for _, row in list do cached = cached and type(row._bytes) == "number" end
end
check(cached, "long recordings measure rows during capture, before Stop runs in the menu tick")
report.begin("2.1.2", recording)
report.stop()
payload = world.storage.bug_report
local function encoded_size(v)
	if type(v) == "string" then return #string.format("%q", v) end
	if type(v) ~= "table" then return #tostring(v) end
	local bytes = 2
	for k, item in v do
		if type(k) == "string" then bytes += #k + 3 end
		bytes += encoded_size(item) + 1
	end
	return bytes
end
local bytes = encoded_size(payload)
check(bytes <= 48000 and #payload.timeline <= 64 and payload.diagnostics.dropped_rows > 0
	and payload.timeline[#payload.timeline].frame == 191 and #payload.errors > 0,
	string.format("long report keeps newest evidence under both receiver limits (%d bytes)", bytes))
local clean = true
for _, list in { payload.timeline, payload.samples, payload.events, payload.errors } do
	for _, row in list do clean = clean and row._bytes == nil end
end
local menu = require("cinecam_menu")
local sent = report.send()
menu.close(true)
local last_y = world.cam.y
world.car.y += 1
press(113)
check(clean and sent and menu.is_open() and world.cam.rendering and math.abs(world.cam.y - last_y) > 0.5,
	"queued report omits internal sizes and leaves the chase camera and F2 responsive")
menu.close(true)
local store, attempts = vise.storage.set, 0
vise.storage.set = function(key, value)
	if key == "bug_report" and value then
		attempts += 1
		if encoded_size(value) > 15000 then return false end
	end
	return store(key, value)
end
report.start()
for i = 1, 65 do
	world.phone_ui = i % 2 == 0
	tick()
end
local saved = report.stop()
vise.storage.set = store
payload = world.storage.bug_report
check(saved and attempts == 2 and payload.diagnostics.frames == 65 and payload.diagnostics.dropped_rows > 0
	and payload.timeline[#payload.timeline].frame == 65 and world.storage.bug_send == nil,
	"a full local store retries with the counters and most recent evidence without sending")
report.clear_saved()
DT, world.skip_hud = old_dt, old_hud
