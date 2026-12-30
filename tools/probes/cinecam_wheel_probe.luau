--!nonstrict
-- Temporary read-only recorder. Copy it to VODKA\scripts, drive, then delete it.
-- It answers one question: do the wheel bones turn with the wheels? If they do, CineCam can
-- measure which wheels spin under power and stop relying on a model table.
-- The rotation native has never run in this mod. Its signature was read from the handler,
-- so save the game before loading this.
local BONES = { "wheel_lf", "wheel_rf", "wheel_lr", "wheel_rr" }
local PER_CAR = 300 -- 30 s of turning wheels for each car
local clock, next_at, lines, total = 0, 0, 0, 0
local last = ""
local vehicle, index = nil, {}
local stopped = false

local function call(name, sig, ...)
	return pcall(vise.native.call, name, sig, ...)
end

local function tick(dt)
	clock += dt
	if clock < next_at or total >= 3000 then return end
	next_at = clock + .1
	local ok, ped = call("PLAYER::PLAYER_PED_ID", "->h")
	if not ok or not vise.native.handle_valid(ped) then return end
	local got, veh = call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
	if not got or not vise.native.handle_valid(veh) then vehicle = nil return end
	if veh ~= vehicle then
		vehicle, index, lines, last = veh, {}, 0, ""
		local known, model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", veh)
		vise.log("wheel_probe: car model " .. (if known then tostring(model) else "unknown"))
		local _, px, py, pz = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", veh, true)
		for i, name in BONES do
			local found, bone = call("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,u32->i32", veh, vise.joaat(name))
			index[i] = if found and type(bone) == "number" and bone >= 0 then bone else nil
			local at = "none"
			if index[i] then
				local read, x, y, z = call("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", veh, index[i])
				if read and type(x) == "number" and type(px) == "number" then
					at = string.format("%.2f %.2f %.2f", x - px, y - py, z - pz)
				end
			end
			vise.log(string.format("wheel_probe: %s index %s offset %s", name, tostring(bone), at))
		end
	end
	if lines >= PER_CAR then return end
	local _, speed = call("ENTITY::GET_ENTITY_SPEED", "h->f32", veh)
	local parts = {}
	for i = 1, 4 do
		local text = "-"
		if index[i] then
			local read, x, y, z = call("ENTITY::_GET_WORLD_ROTATION_OF_ENTITY_BONE", "h,i32,b,i32->v3", veh, index[i], false, 2)
			text = if read and type(x) == "number" then string.format("%.1f/%.1f/%.1f", x, y, z) else "error"
		end
		parts[i] = text
	end
	-- A parked car repeats the same angles. Skip those, so the limit covers driving only.
	local text = table.concat(parts, " ")
	if text == last then return end
	last = text
	lines += 1
	total += 1
	vise.log(string.format("wheel_probe %.2f: %.1f m/s %s", clock, tonumber(speed) or -1, text))
end

vise.on_tick(function(dt)
	if stopped or not vise.native.available() then return end
	local ok, err = pcall(tick, dt)
	if not ok then
		stopped = true
		vise.log("wheel_probe stopped: " .. tostring(err))
	end
end)