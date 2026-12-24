--!nonstrict
-- Session bug report. CineCam collects nothing until the player presses Record session.
-- Stop recording keeps that session on this PC. Send report marks it, and
-- Send CineCam report posts it. Nothing leaves this PC unless the player sends it.

local Config = require("cinecam_config")
local Presets = require("cinecam_presets")
local I18n = require("cinecam_i18n")

local Report = {}

local SAMPLE_EVERY = 5.0
local MAX_SAMPLES = 36
local MAX_EVENTS = 40
local MAX_ERRORS = 16
local STORAGE_KEY = "bug_report"
local SEND_KEY = "bug_send"

local version = "2.1.1"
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

local function push_limited(list, item, limit: number)
	table.insert(list, item)
	while #list > limit do
		table.remove(list, 1)
	end
end

local function copy_list(list)
	local out = {}
	for i, item in list do
		if type(item) == "table" then
			local row = {}
			for key, value in item do
				row[key] = value
			end
			out[i] = row
		else
			out[i] = item
		end
	end
	return out
end

local function clear_buffers()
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
		t = math.floor(clock * 10 + 0.5) / 10,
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
		t = math.floor(clock * 10 + 0.5) / 10,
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

function Report.tick(dt: number)
	if not recording then
		return
	end
	clock += math.max(0, dt or 0)
	sample_accum += math.max(0, dt or 0)
	if sample_accum < SAMPLE_EVERY then
		return
	end
	sample_accum = 0
	local debug = I18n.using("en", live_debug)
	push_limited(samples, {
		t = math.floor(clock * 10 + 0.5) / 10,
		preset = Presets.active_key() or "",
		camera = debug.camera or "",
		collision = debug.collision or "",
		scene = debug.scene or "",
		route = debug.route or "",
	}, MAX_SAMPLES)
end

function Report.build()
	local player_lang = I18n.lang()
	return I18n.using("en", function()
		return {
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
			samples = copy_list(samples),
			events = copy_list(events),
			errors = copy_list(errors),
		}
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
	local payload = Report.build()
	local stored = pcall(vise.storage.set, STORAGE_KEY, payload)
	if not stored then
		return false, I18n.t("toast.bug_fail")
	end
	pcall(vise.storage.set, SEND_KEY, nil)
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
	local marked = pcall(vise.storage.set, SEND_KEY, true)
	if not marked then
		return false, I18n.t("toast.bug_fail")
	end
	send_requested = true
	return true, I18n.t("toast.bug_sent")
end

function Report.clear_saved()
	clear_saved()
end

return Report
