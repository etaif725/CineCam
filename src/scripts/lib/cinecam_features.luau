-- Current readings power Debug. Only an armed report owns history or counters.
-- Sources pass stable codes, never localized labels, handles or free-form logs.
local Features = {}
local live = {}
local session, measure
local ms = 0
local MAX_CHANGES = 72

-- Only pass library-resolved keys here. User slot IDs and names stay local.
function Features.preset(key)
	if not key then return "" end
	return if string.sub(key, 1, 2) == "b:" then key else "custom"
end

function Features.status(key)
	local row = live[key]
	if not row then return "not observed" end
	return if row.reason == "" then row.state else row.state .. ": " .. row.reason
end

local function observe(key, row)
	local summary = session.features[key]
	if not summary then
		summary = { changes = 0, activations = 0 }
		session.features[key] = summary
	elseif summary.state == row.state and summary.reason == row.reason
		and summary.configured == row.configured and summary.supported == row.supported then
		return
	else
		summary.changes += 1
		local change = table.clone(row)
		change.ms, change.feature = ms, key
		change._bytes = measure(change)
		local list = session.changes
		if #list >= MAX_CHANGES then
			table.remove(list, 1)
			session.dropped += 1
		end
		table.insert(list, change)
	end
	if row.state == "active" and summary.state ~= "active" then summary.activations += 1 end
	if row.state == "failed" then
		summary.failures = (summary.failures or 0) + 1
		summary.last_failure = row.reason
	end
	summary.state, summary.reason = row.state, row.reason
	summary.configured, summary.supported = row.configured, row.supported
end

function Features.set(key, state, reason, configured, supported)
	local row = live[key]
	reason = reason or ""
	if not row then
		row = {}
		live[key] = row
	elseif row.state == state and row.reason == reason and row.configured == configured
		and row.supported == supported and (not session or session.features[key]) then
		return
	end
	row.state, row.reason, row.configured, row.supported = state, reason, configured, supported
	if session then observe(key, row) end
end

function Features.start(size, restored, clock)
	measure = size
	ms = math.round((clock or 0) * 1000)
	session = restored or { features = {}, changes = {}, dropped = 0 }
	if not restored then
		for key, row in live do observe(key, row) end
	else
		for key, row in restored.features do
			live[key] = { state = row.state, reason = row.reason, configured = row.configured, supported = row.supported }
		end
	end
end

function Features.time(clock)
	ms = math.round(clock * 1000)
end

function Features.export()
	return session
end

function Features.stop()
	session, measure = nil, nil
end

return Features
