if not TEST_V3 then return end
local Report = require("cinecam_report")
local Features = require("cinecam_features")
local Signals = require("cinecam_signals")
local Pages = require("cinecam_menu_pages")
start_driving()
tick(10)
check(Features.export() == nil and Features.status("camera") ~= "not observed",
	"Debug gets current readings without starting history")
Report.start()
tick(2)
local initial = Report.build()
check(initial.report_schema == 3 and initial.features.camera and initial.features.profile,
	"a recording begins with a baseline even if no feature changes")
for _, group in Pages.debug_groups do
	for _, entry in group.readings do
		local key = entry[1]
		local row = initial.features[key]
		check(row and type(row.state) == "string" and type(row.reason) == "string"
			and type(row.changes) == "number", "live and recorded readings for " .. key)
	end
end
local missing = {}
for key in Config.values do
	if Config.schema(key) and initial.settings[key] == nil then table.insert(missing, key) end
end
check(#missing == 0, "every runtime setting has report coverage: " .. table.concat(missing, ", "))
Config.set("signals_enabled", false)
Config.set("drive_hud_enabled", false)
Config.set("cam_framing_only", true)
Config.set("picture_enabled", true)
tick(3)
local blocked = Report.build().features
check(blocked.signals.state == "disabled" and blocked.hud.state == "disabled"
	and blocked.picture.reason == "framing_only", "distinguishes feature switches from a framing veto")
Config.set("cam_framing_only", false)
Config.set("picture_compare", true)
Config.set("signals_enabled", true)
tick(2)
local ctx = { in_vehicle = true, driver = true, veh = world.veh_handle, motion = { speed = 10 }, px = 0, py = 0, fx = 0, fy = 1 }
local preview = { fresh = true, confident = true, source = "waypoint", progress = 0,
	turn = { side = "right", cx = 0, cy = 20, z = 0, angle = 90, ahead = 20, ax = 0, ay = 1, ex = 1, ey = 0 } }
world.signals.left, world.signals.right = false, false
Signals.tick(1 / 60, ctx, Config.values, preview, true)
Signals.tick(1 / 60, ctx, Config.values, preview, true)
world.signals.left, world.signals.right = false, false
Signals.tick(1.3, ctx, Config.values, preview, true)
local seen = false
for _, row in Report.build().changes do
	if row.feature == "signals" and row.reason == "cancelled by the game or the player" then seen = true end
end
check(seen, "cancellation between two periodic samples survives")
local before = Report.build()
Report.begin("3.0.0", Report.export())
check(Report.build().features.signals.changes == before.features.signals.changes, "hot reload retains feature counters")
Report.error("tick C:\\Users\\private-name\\cinecam_camera.luau:72: attempt to index 'private-name'")
Features.set("picture", "failed", "first_use_lock", true, false)
for i = 1, 145 do
	Report.frame_start(0.05)
	Features.set("picture", "active", if i % 2 == 0 then "applied" else "preview", true, true)
	Report.tick(0.05)
end
check(Report.stop() and not world.storage.bug_send and not Features.export(), "stop saves locally and disarms history")
local payload = world.storage.bug_report
local changes = payload.changes
check(#changes <= 72 and payload.diagnostics.trimmed_changes > 0 and payload.features.picture.last_failure == "first_use_lock",
	"long sessions keep failure summaries after old transitions expire")
local previous = 0
local ordered = true
for _, row in changes do
	if row.ms < previous or row._bytes or row.veh or row.x or row.y or row.z then ordered = false end
	previous = row.ms
end
check(ordered and previous > 0, "time-ordered transitions contain no scratch fields or locations")
check(not string.find(payload.errors[1].text, "private-name", 1, true)
	and string.find(payload.errors[1].text, "cinecam_camera.luau:72", 1, true)
	and payload.debug.keys == nil and Features.preset("u:5678") == "custom", "redacts paths, personal strings and last key")
Config.set("picture_compare", false)
tick(2)
check(Report.send() and payload.settings.picture_compare and payload.features.picture.reason == "preview"
	and world.storage.bug_send, "sending later preserves the stopped recording")
Report.clear_saved()
