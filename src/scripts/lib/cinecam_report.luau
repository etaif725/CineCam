--!nonstrict
-- Session bug report. CineCam collects nothing until the player presses Record session.
-- Stop recording keeps that session ready. Send report queues it, and the installer
-- helper posts it while the player stays in the game.

local Config = require("cinecam_config")
local Presets = require("cinecam_presets")
local I18n = require("cinecam_i18n")
local Diagnostics = require("cinecam_diagnostics")

local Report = {}

local SAMPLE_EVERY = 5.0
local MAX_SAMPLES = 36
local MAX_EVENTS = 40
local MAX_ERRORS = 16
-- Both report receivers accept 48,000 canonical JSON characters.
local REPORT_BUDGET = 47000
local STORAGE_KEY = "bug_report"
local SEND_KEY = "bug_send"

local version = "2.1.2"
local started_at = 0.0
local clock = 0.0
local sample_accum = 0.0
local samples = {}
local events = {}
local errors = {}
local last_error = ""
local recording = false
local saved = false
local send_requested = false
local status_fn: (() -> { [string]: string })? = nil

local function now_stamp(): string
	if type(vise.time) == "table" and type(vise.time.date) == "function" then
		local ok, text = pcall(vise.time.date, "!%Y-%m-%dT%H:%M:%SZ")
		if ok and type(text) == "string" then
			return text
		end
	end
	return ""
end

-- Only the fixed header and row sizes are visited on Stop. Recursively sizing
-- a whole drive in that callback can kill the shared camera and menu tick.
local json_size
local function push_limited(list, item, limit: number)
	item._bytes = json_size(item)
	table.insert(list, item)
	while #list > limit do
		table.remove(list, 1)
	end
end

local function copy_list(list, legacy_size)
	local out = {}
	for i, item in list do
		local row = table.clone(item)
		-- A session restored from an older version has no size cache.
		row._bytes = row._bytes or legacy_size
		out[i] = row
	end
	return out
end

local function clear_buffers()
	Diagnostics.reset(nil, json_size)
	clock = 0
	sample_accum = 0
	samples = {}
	events = {}
	errors = {}
	last_error = ""
end

local function clear_saved()
	pcall(vise.storage.set, STORAGE_KEY, nil)
	pcall(vise.storage.set, SEND_KEY, nil)
	saved = false
	send_requested = false
end

function Report.begin(mod_version: string, restored: any?)
	version = if type(mod_version) == "string" and mod_version ~= "" then mod_version else version
	if type(restored) == "table" then
		Diagnostics.reset(restored.diagnostics, json_size)
		started_at = tonumber(restored.started_at) or 0
		clock = tonumber(restored.clock) or 0
		sample_accum = tonumber(restored.sample_accum) or 0
		samples = if type(restored.samples) == "table" then restored.samples else {}
		events = if type(restored.events) == "table" then restored.events else {}
		errors = if type(restored.errors) == "table" then restored.errors else {}
		last_error = tostring(restored.last_error or "")
		recording = restored.recording == true
		saved = restored.saved == true
		send_requested = restored.send_requested == true
		return
	end
	started_at = 0
	recording = false
	saved = false
	send_requested = false
	clear_buffers()
end

function Report.export()
	return {
		diagnostics = Diagnostics.export(),
		started_at = started_at,
		clock = clock,
		sample_accum = sample_accum,
		samples = samples,
		events = events,
		errors = errors,
		last_error = last_error,
		recording = recording,
		saved = saved,
		send_requested = send_requested,
	}
end

function Report.set_status(fn: () -> { [string]: string })
	status_fn = fn
end

function Report.note(kind: string, text: string)
	if not recording or type(text) ~= "string" or text == "" then
		return
	end
	push_limited(events, {
		t = math.round(clock * 1000) / 1000,
		kind = tostring(kind or "event"),
		text = string.sub(text, 1, 240),
	}, MAX_EVENTS)
end

function Report.error(text: string)
	if not recording or type(text) ~= "string" or text == "" or text == last_error then
		return
	end
	last_error = text
	push_limited(errors, {
		t = math.round(clock * 1000) / 1000,
		text = string.sub(text, 1, 400),
	}, MAX_ERRORS)
	Report.note("error", text)
end

local function live_debug(): { [string]: string }
	if status_fn == nil then
		return {}
	end
	local ok, rows = pcall(status_fn)
	if not ok or type(rows) ~= "table" then
		return { report = "debug snapshot failed" }
	end
	local out = {}
	for key, value in rows do
		out[tostring(key)] = string.sub(tostring(value or ""), 1, 240)
	end
	return out
end

function Report.recording(): boolean
	return recording
end

function Report.tick(dt: number, ctx)
	if not recording then
		return
	end
	dt = math.max(0, dt or 0)
	clock += dt
	if ctx then
		Diagnostics.frame(dt, clock, ctx)
	end
	sample_accum += dt
	if #samples > 0 and sample_accum < SAMPLE_EVERY then
		return
	end
	sample_accum = 0
	local debug = I18n.using("en", live_debug)
	push_limited(samples, {
		t = math.floor(clock * 10 + 0.5) / 10,
		preset = Presets.active_key() or "",
		camera = debug.camera or "",
		collision = debug.collision or "",
		combat = debug.combat or "",
		motion = debug.motion or "",
		scene = debug.scene or "",
		route = debug.route or "",
	}, MAX_SAMPLES)
end

-- Upper bound for the compact JSON emitted by send_report.js. Count UTF-8
-- bytes, escaped strings and separators once per immutable row.
json_size = function(value): number
	if type(value) == "string" then
		local _, escaped = string.gsub(value, '["\\]', "")
		local _, controls = string.gsub(value, "%c", "")
		return #value + 2 + escaped + controls * 5
	elseif type(value) == "number" then
		return if math.abs(value) < 1e15 and value == math.floor(value) then #tostring(value) else 25
	elseif type(value) ~= "table" then
		return 5
	end
	if type(value._bytes) == "number" then return value._bytes end
	local size = 2
	for k, v in value do
		if type(k) == "string" then size += json_size(k) + 1 end
		size += json_size(v) + 1
	end
	return size
end

local function fit_report(payload, budget)
	local size = json_size(payload) + 128
	local function trim(list, keep)
		while size > budget and #list > keep do
			size -= json_size(table.remove(list, 1)) + 1
		end
	end
	-- Give transitions priority over repeated debug rows. Keep the newest
	-- evidence and the whole-session counters even on a very long drive.
	local rows, samples_before = #payload.timeline, #payload.samples
	trim(payload.samples, 1)
	trim(payload.events, 2)
	trim(payload.timeline, 4)
	trim(payload.errors, 1)
	trim(payload.samples, 0)
	trim(payload.events, 0)
	trim(payload.timeline, 0)
	trim(payload.errors, 0)
	payload.diagnostics.dropped_rows += rows - #payload.timeline
	payload.diagnostics.trimmed_samples = (payload.diagnostics.trimmed_samples or 0) + samples_before - #payload.samples
	for _, list in { payload.timeline, payload.samples, payload.events, payload.errors } do
		for _, item in list do item._bytes = nil end
	end
	return payload
end

function Report.build()
	local player_lang = I18n.lang()
	return I18n.using("en", function()
		local capture = Diagnostics.export()
		return fit_report({
			diagnostics = table.clone(capture.stats),
			timeline = copy_list(capture.timeline, 2000),
			version = version,
			lang = player_lang,
			input = tostring(Config.get("cam_input") or ""),
			preset = Presets.active_key() or "",
			started_at = started_at,
			submitted_at = now_stamp(),
			session_seconds = math.floor(clock + 0.5),
			settings = Config.snapshot(),
			preset_name = Presets.label(),
			debug = live_debug(),
			samples = copy_list(samples, 10000),
			events = copy_list(events, 2000),
			errors = copy_list(errors, 2600),
		}, REPORT_BUDGET)
	end)
end

function Report.status(): string
	if recording then
		return I18n.t("report.armed")
	end
	if send_requested then
		return I18n.t("report.sent")
	end
	if saved then
		return I18n.t("report.saved")
	end
	return I18n.t("report.idle")
end

function Report.start(): (boolean, string)
	clear_saved()
	clear_buffers()
	started_at = if type(vise.time) == "table" and type(vise.time.now) == "function" then (vise.time.now() or 0) else 0
	recording = true
	Report.note("session", "Recording started")
	return true, I18n.t("toast.bug_confirm")
end

function Report.stop(): (boolean, string)
	if not recording then
		return false, I18n.t("toast.bug_need_record")
	end
	Report.note("session", "Recording stopped")
	recording = false
	Diagnostics.finish()
	local payload = Report.build()
	-- A saved send request must never apply to the new recording.
	local cleared, send = pcall(vise.storage.set, SEND_KEY, nil)
	if not cleared or send == false then
		local ok, queued = pcall(vise.storage.get, SEND_KEY)
		if not ok or queued then return false, I18n.t("toast.bug_fail") end
	end
	local stored, result = pcall(vise.storage.set, STORAGE_KEY, payload)
	if not stored or result == false then
		-- The local VISE limit includes presets and settings in the same store.
		-- Retry with only recent detail, retaining all whole-session counters.
		local function keep_last(list, n)
			local drop = math.max(0, #list - n)
			return table.move(list, drop + 1, #list, 1, {}), drop
		end
		local dropped, trimmed
		payload.timeline, dropped = keep_last(payload.timeline, 4)
		payload.samples, trimmed = keep_last(payload.samples, 1)
		payload.events = keep_last(payload.events, 2)
		payload.errors = keep_last(payload.errors, 1)
		payload.diagnostics.dropped_rows += dropped
		payload.diagnostics.trimmed_samples += trimmed
		stored, result = pcall(vise.storage.set, STORAGE_KEY, payload)
	end
	if not stored or result == false then
		local d = payload.diagnostics
		vise.log(string.format("cinecam: report save failed, timing: moving=%d current=%d previous=%d repeated=%d refreshed=%d gaps=%d",
			d.moving_pairs, d.position_current, d.position_previous, d.repeated_positions, d.refreshed_positions, d.frame_gaps))
		return false, I18n.t("toast.bug_fail")
	end
	saved = true
	send_requested = false
	return true, I18n.t("toast.bug_saved")
end

function Report.send(): (boolean, string)
	if recording then
		return false, I18n.t("toast.bug_need_stop")
	end
	if not saved then
		return false, I18n.t("toast.bug_need_record")
	end
	local marked, result = pcall(vise.storage.set, SEND_KEY, true)
	if not marked or result == false then
		return false, I18n.t("toast.bug_fail")
	end
	send_requested = true
	return true, I18n.t("toast.bug_sent")
end

function Report.clear_saved()
	clear_saved()
end

return Report
