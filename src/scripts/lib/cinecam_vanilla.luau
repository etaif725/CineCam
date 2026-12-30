--!nonstrict
-- VISE 1.0.2.1 has no verified vehicle view index getter/setter pair.
-- Identify the current stock view by its settled pose. Never write a ped
-- view mode, lock the game camera, or synthesize camera-cycle input.
local Vanilla = {}
local keys = { "b:vanilla_close", "b:vanilla_normal", "b:vanilla_far" }
local model, measured, nativeKey
local capture

function Vanilla.active(key)
	return table.find(keys, key) ~= nil
end

local function valid(p)
	return type(p) == "table" and type(p.cam_distance) == "number" and p.cam_distance >= 3 and p.cam_distance <= 20
		and type(p.cam_height) == "number" and p.cam_height >= 0.6 and p.cam_height <= 8
		and type(p.cam_pitch) == "number" and p.cam_pitch >= -35 and p.cam_pitch <= 5
		and type(p.cam_fov) == "number" and p.cam_fov >= 40 and p.cam_fov <= 90
end

function Vanilla.release()
	nativeKey, capture = nil, nil
end

function Vanilla.vehicle(id)
	Vanilla.release()
	model, measured = id and tostring(id), nil
	if not model then return end
	local ok, data = pcall(vise.storage.get, "camera_vanilla")
	if not ok or type(data) ~= "table" or data.model ~= model then return end
	local last = 0
	for _, key in keys do
		local p = data[key]
		if not valid(p) or p.cam_distance - last < 0.45 then return end
		last = p.cam_distance
	end
	measured = data
end

function Vanilla.pose(key)
	return measured and measured[key]
end

function Vanilla.native(key)
	return nativeKey ~= nil and nativeKey == key
end

function Vanilla.reading(key)
	if capture and #capture.views < 3 then
		return "measuring", if #capture.views == 0 then "settling" elseif #capture.views == 1 then "one_view" else "two_views"
	end
	if Vanilla.native(key) then return "active", "game_camera" end
	if not Vanilla.active(key) then return "idle", "other_preset" end
	return if measured then "active" else "idle", if measured then "measured" else "fallback"
end

local function same(a, b)
	return a and b and math.abs(a.cam_distance - b.cam_distance) < 0.1
		and math.abs(a.cam_height - b.cam_height) < 0.08
		and math.abs(a.cam_pitch - b.cam_pitch) < 0.5 and math.abs(a.cam_fov - b.cam_fov) < 0.5
end

-- Require three distinct, stable views at the same parking spot. Keep the
-- old set until a full new set is available. Interrupted sets never mix.
function Vanilla.sample(dt, ctx, pose)
	if not model then return false end
	if not valid(pose) then
		-- Cycling can briefly pass through first person. Never count
		-- transition frames toward a settled view.
		if capture then
			capture.pose, capture.time = nil, 0
			capture.gap = (capture.gap or 0) + dt
			if capture.gap > 0.6 then capture = nil end
		end
		return false
	end
	if not capture or (capture.x - ctx.px)^2 + (capture.y - ctx.py)^2 > 0.25 then
		capture = { x = ctx.px, y = ctx.py, views = {} }
	end
	local c = capture
	c.gap = 0
	if not same(c.pose, pose) then
		c.pose, c.time = pose, 0
		return false
	end
	c.time += dt
	if c.time < 0.8 or #c.views == 3 then return false end
	for _, view in c.views do
		if math.abs(view.cam_distance - pose.cam_distance) < 0.45 then return false end
	end
	table.insert(c.views, pose)
	if #c.views < 3 then return false end
	table.sort(c.views, function(a, b) return a.cam_distance < b.cam_distance end)
	local data = { model = model }
	for i, key in keys do data[key] = c.views[i] end
	measured = data
	local ok = pcall(vise.storage.set, "camera_vanilla", data)
	vise.log("cinecam: measured three stock views for " .. model .. (if ok then "" else " (session only)"))
	return true
end

-- On F3 return only, keep gameplay if it already shows the selected
-- stock mode. Its own camera-cycle button remains in charge until release.
function Vanilla.resume(key, pose)
	if capture and capture.time >= 0.8 and same(capture.pose, pose) and same(Vanilla.pose(key), pose) then
		nativeKey = key
	end
	capture = nil
end

return Vanilla
