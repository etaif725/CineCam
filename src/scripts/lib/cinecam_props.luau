--!nonstrict
-- A small pool of real game objects for the turn arrows and the road band. The engine draws
-- them, so the camera never moves them and cars and people cover them. The
-- highlight is submitted every shown frame so far pieces keep their colour and glow.
-- Poses and alpha are cached.
--
-- Natives (1.0.2.1):
--   VISE::_CREATE_OBJECT  "u64,v3,b->i32"  queues a spawn and gives no handle: the object is
--     found afterwards by OBJECT::GET_CLOSEST_OBJECT_OF_TYPE "v3,f32,u64,u64,b->h" at the
--     place it was asked for (each request uses its own place, away from parked objects).
--   OBJECT::DELETE_OBJECT "buf->" takes the 16-byte handle by pointer.
--   SET_ENTITY_ROTATION takes radians on this build (Rz * Rx * Ry, order 2). The first pose is
--     read back through GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS and switches to degrees if not.
--   GRAPHICS::_SET_HIGHLIGHT_FOR_ENTITY "h,b,v3->": shared HDR colour, per-object enable.
--   WATER::GET_WATER_HEIGHT_NO_WAVES "v3,buf->b": calm water height, so a route over water
--     sits on the surface instead of the seabed.
-- A see-through object is drawn dithered, which shimmers with TAA, so partial alpha is only
-- used while an object fades in or out.

local Props = {}

local MODEL_NAME = "le_led_chevron"
-- The model's axes: the way its ">" points, and the way its face looks.
local TIP = { 0, 1, 0 }
local FACE = { 0, 0, 1 }
-- Its size before the game has loaded it (the pose is redone once it is measured).
local FALLBACK_MIN = { -0.45, -0.5, -0.04 }
local FALLBACK_MAX = { 0.45, 0.5, 0.04 }

local MAX_POOL = 32
local SPAWN_WAIT = 3.0 -- seconds before a request that brought nothing is given up
local SPAWN_RETRY = 1.0
local SPAWN_FAILS = 6 -- requests in a row that brought nothing before spawning stops
local FIND_RADIUS = 2.5
local PARK_DEPTH = 40.0 -- metres under the player where hidden objects wait
local ASK_DEPTH = 46.0
local CHECK_EVERY = 1.0 -- seconds between existence checks
local ALPHA_STEPS = 16
local LOD = 2000
local HIGHLIGHT_GAIN = 26 -- near the previous turn glow at 72% brightness (40 * 0.72 * 0.88)

local pool: { any } = {}
local by_handle: { [string]: any } = {}
local demand: { [string]: number } = {}
local pending: any = nil
local fails = 0
local disabled = false
local next_spawn = 0.0
local next_check = 0.0
local check_index = 1
local clock = 0.0
local park_x, park_y, park_z = 0.0, 0.0, -PARK_DEPTH
local model: string? = nil
local dims_min, dims_max = FALLBACK_MIN, FALLBACK_MAX
local measured = false
local degrees = false
local convention_checked = false
local hl_r, hl_g, hl_b = 1.0, 1.0, 1.0
local spawned_total = 0
local adopt_list: { string }? = nil
local generation = 0

local dims_lo, dims_hi = buffer.create(16), buffer.create(16)
local delete_buf = buffer.create(16)

local function call(name: string, sig: string, ...): (boolean, ...any)
	return pcall(vise.native.call, name, sig, ...)
end

local function model_key(): string?
	if model == nil and vise.mm3_64 ~= nil then
		local ok, key = pcall(vise.mm3_64, MODEL_NAME)
		if ok and type(key) == "string" then
			model = key
		end
	end
	return model
end

local function exists(h: string): boolean
	local ok, yes = call("ENTITY::DOES_ENTITY_EXIST", "h->b", h)
	return ok and yes == true
end

local function measure()
	if measured then
		return
	end
	local key = model_key()
	if key == nil then
		return
	end
	buffer.fill(dims_lo, 0, 0)
	buffer.fill(dims_hi, 0, 0)
	local ok = call("MISC::GET_MODEL_DIMENSIONS", "u64,buf,buf->", key, dims_lo, dims_hi)
	if not ok then
		return
	end
	local lo = { buffer.readf32(dims_lo, 0), buffer.readf32(dims_lo, 4), buffer.readf32(dims_lo, 8) }
	local hi = { buffer.readf32(dims_hi, 0), buffer.readf32(dims_hi, 4), buffer.readf32(dims_hi, 8) }
	local span = 0
	for i = 1, 3 do
		if not (lo[i] - lo[i] == 0 and hi[i] - hi[i] == 0) then
			return
		end
		span += (hi[i] - lo[i]) ^ 2
	end
	if span > 0.01 then
		dims_min, dims_max = lo, hi
		measured = true
		generation += 1 -- poses and heights were worked out from the fallback size
		for _, slot in pool do
			slot.posed_at = nil
		end
	end
end

local function park(slot, index: number)
	call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", slot.h, false)
	call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", slot.h, park_x + index * 2.0, park_y, park_z, false, false, false, 0.0)
	slot.shown = false
	slot.alpha = -1
	slot.posed_at = nil
	slot.hl_step = -1
end

local function prepare(h: string)
	call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", h, true)
	call("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", h, false, false, false)
	call("ENTITY::SET_ENTITY_LOD_DIST", "h,i32->", h, LOD)
	local slot = { h = h, owner = nil :: string?, shown = false, alpha = -1, posed_at = nil :: any, hl_step = -1 }
	table.insert(pool, slot)
	by_handle[h] = slot
	park(slot, #pool)
	measure()
end

local function find_near(x: number, y: number, z: number): string?
	local key = model_key()
	if key == nil then
		return nil
	end
	for _, mission in { true, false } do
		local ok, h = call("OBJECT::GET_CLOSEST_OBJECT_OF_TYPE", "v3,f32,u64,u64,b->h", x, y, z, FIND_RADIUS, key, 0, mission)
		if ok and vise.native.handle_valid(h) and by_handle[h] == nil and exists(h) then
			local got, is = call("ENTITY::GET_ENTITY_MODEL", "h->u64", h)
			if got and type(is) == "string" and string.upper(is) == string.upper(key) then
				return h
			end
		end
	end
	return nil
end

local function wanted(): number
	local n = 0
	for _, count in demand do
		n += count
	end
	return math.min(n, MAX_POOL)
end

local function spawn_step()
	if pending ~= nil then
		local h = find_near(pending.x, pending.y, pending.z)
		if h ~= nil then
			pending = nil
			fails = 0
			spawned_total += 1
			prepare(h)
		elseif clock - pending.t > SPAWN_WAIT then
			pending = nil
			fails += 1
			next_spawn = clock + SPAWN_RETRY
			if fails >= SPAWN_FAILS then
				disabled = true
				vise.log(string.format("cinecam: %s never arrived after %d requests; the arrows are off for this drive", MODEL_NAME, fails))
			end
		end
		return
	end
	if disabled or clock < next_spawn or #pool >= wanted() then
		return
	end
	local key = model_key()
	if key == nil then
		disabled = true
		vise.log("cinecam: vise.mm3_64 is missing. For turn arrows, check that you have the latest VISE release.")
		return
	end
	local x, y, z = park_x + 60 + (#pool % 8) * 3, park_y + 60, math.clamp(park_z - (ASK_DEPTH - PARK_DEPTH), -2600, 2600)
	local ok, queued = call("VISE::_CREATE_OBJECT", "u64,v3,b->i32", key, x, y, z, false)
	if not ok then
		disabled = true
		vise.log("cinecam: VISE::_CREATE_OBJECT is unavailable. Check your VISE version and GTA VI build for turn arrow support.")
		return
	end
	if queued == 0 then
		next_spawn = clock + 2 -- every spawn slot is busy: ask again soon
		return
	end
	pending = { x = x, y = y, z = z, t = clock }
end

-- Spread the visibility refresh over a second, one object at most per tick.
local function check_alive()
	if clock < next_check or #pool == 0 then
		return
	end
	next_check = clock + CHECK_EVERY / #pool
	if check_index > #pool then
		check_index = 1
	end
	local slot = pool[check_index]
	if not exists(slot.h) then
		by_handle[slot.h] = nil
		table.remove(pool, check_index)
		return
	end
	if slot.shown then
		call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", slot.h, true)
	end
	check_index += 1
end

-- Once per tick, before the arrows and the road band ask for objects.
function Props.tick(dt: number, ctx)
	clock += dt
	Props.take_adopted()
	if ctx.in_vehicle then
		park_x, park_y = ctx.px, ctx.py
		park_z = math.clamp(ctx.pz - PARK_DEPTH, -2600, 2600)
	end
	check_alive()
	spawn_step()
end

-- How many objects `owner` would like; the pool grows toward the sum, one spawn at a time.
function Props.demand(owner: string, n: number)
	demand[owner] = math.max(0, n)
end

-- A streamed-out object is removed by check_alive. Its road piece or turn slot can
-- outlive it, so validate the cached handle before deciding it still has a prop.
function Props.acquire(owner: string, current: string?): string?
	local existing = if current ~= nil then by_handle[current] else nil
	if existing ~= nil and existing.owner == owner then
		return current
	end
	for _, slot in pool do
		if slot.owner == nil then
			slot.owner = owner
			return slot.h
		end
	end
	return nil
end

-- Hides an object and puts it back in the pool.
function Props.release(h: string?)
	local slot = if h ~= nil then by_handle[h] else nil
	if slot == nil then
		return
	end
	slot.owner = nil
	park(slot, table.find(pool, slot) or 1)
end

-- Releases every object `owner` holds.
function Props.release_owner(owner: string)
	for i, slot in pool do
		if slot.owner == owner then
			slot.owner = nil
			park(slot, i)
		end
	end
	demand[owner] = 0
end

-- Size of the model: min and max corners in its own axes.
function Props.dims(): ({ number }, { number })
	return dims_min, dims_max
end

-- Goes up when the model's real size replaces the fallback, so callers lay things out again.
function Props.generation(): number
	return generation
end

-- Rotation whose columns carry the model's side, tip and face axes into the world.
local function rotation(tx: number, ty: number, tz: number, fx: number, fy: number, fz: number)
	-- side = tip x face (the model's +X, since its tip is +Y and its face +Z)
	local sx, sy, sz = ty * fz - tz * fy, tz * fx - tx * fz, tx * fy - ty * fx
	return {
		{ sx, tx, fx },
		{ sy, ty, fy },
		{ sz, tz, fz },
	}
end

-- Euler angles (radians) for R = Rz(z) * Rx(x) * Ry(y).
local function euler(m): (number, number, number)
	local s = math.clamp(m[3][2], -1, 1)
	local x = math.asin(s)
	if math.abs(s) > 0.9999 then
		return x, 0, math.atan2(m[2][1], m[1][1])
	end
	return x, math.atan2(-m[3][1], m[3][3]), math.atan2(-m[1][2], m[2][2])
end

local function apply(m, v): (number, number, number)
	return m[1][1] * v[1] + m[1][2] * v[2] + m[1][3] * v[3],
		m[2][1] * v[1] + m[2][2] * v[2] + m[2][3] * v[3],
		m[3][1] * v[1] + m[3][2] * v[2] + m[3][3] * v[3]
end

-- Extent of the model along a world direction for a rotation (min, max of its box).
function Props.extent(tx: number, ty: number, tz: number, fx: number, fy: number, fz: number, dx: number, dy: number, dz: number): (number, number)
	local m = rotation(tx, ty, tz, fx, fy, fz)
	local lo, hi = math.huge, -math.huge
	for i = 0, 7 do
		local c = {
			if bit32.band(i, 1) ~= 0 then dims_max[1] else dims_min[1],
			if bit32.band(i, 2) ~= 0 then dims_max[2] else dims_min[2],
			if bit32.band(i, 4) ~= 0 then dims_max[3] else dims_min[3],
		}
		local x, y, z = apply(m, c)
		local h = x * dx + y * dy + z * dz
		lo, hi = math.min(lo, h), math.max(hi, h)
	end
	return lo, hi
end

local function set_rotation(h: string, ex: number, ey: number, ez: number)
	local k = if degrees then 180 / math.pi else 1
	call("ENTITY::SET_ENTITY_ROTATION", "h,v3,i32,b->", h, ex * k, ey * k, ez * k, 2, true)
end

-- Puts an object's box centre at (cx, cy, cz), its tip along t and its face along f (unit,
-- perpendicular). Nothing is sent when the same pose was already set.
function Props.pose(h: string, cx: number, cy: number, cz: number, tx: number, ty: number, tz: number, fx: number, fy: number, fz: number)
	local slot = by_handle[h]
	if slot == nil then
		return
	end
	local key = string.format("%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f", cx, cy, cz, tx, ty, tz, fx, fy, fz)
	if slot.posed_at == key then
		return
	end
	local m = rotation(tx, ty, tz, fx, fy, fz)
	local mid = {
		(dims_min[1] + dims_max[1]) * 0.5,
		(dims_min[2] + dims_max[2]) * 0.5,
		(dims_min[3] + dims_max[3]) * 0.5,
	}
	local ox, oy, oz = apply(m, mid)
	local ex, ey, ez = euler(m)
	set_rotation(h, ex, ey, ez)
	call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", h, cx - ox, cy - oy, cz - oz, false, false, false, 0.0)
	slot.posed_at = key

	if not convention_checked then
		local ok_o, px, py, pz = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, false)
		local ok_t, qx, qy, qz = call("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", h, TIP[1], TIP[2], TIP[3])
		if ok_o and ok_t and type(px) == "number" and type(qx) == "number" then
			local err = math.sqrt((qx - px - tx) ^ 2 + (qy - py - ty) ^ 2 + (qz - pz - tz) ^ 2)
			if err > 0.05 and not degrees then
				degrees = true
				vise.log(string.format("cinecam: object rotation read back %.2f off in radians; using degrees", err))
				set_rotation(h, ex, ey, ez)
			else
				convention_checked = true
			end
		end
	end
end

-- The menu and scene lights use display RGB. The prop needs a much brighter
-- highlight in daylight. Boost the dominant channel and roll off weaker ones
-- before bloom, otherwise the blue and pink both wash out towards white.
function Props.set_highlight(r: number, g: number, b: number)
	local peak = math.max(r, g, b)
	if peak <= 0 then
		hl_r, hl_g, hl_b = 0, 0, 0
		return
	end
	local intensity = HIGHLIGHT_GAIN * peak
	hl_r = intensity * (r / peak) ^ 4
	hl_g = intensity * (g / peak) ^ 4
	hl_b = intensity * (b / peak) ^ 4
end

-- Return actual visibility after alpha quantization so hidden props cast no light.
function Props.show(h: string, alpha: number): boolean
	local slot = by_handle[h]
	if slot == nil then
		return false
	end
	local step = math.clamp(math.floor(alpha * ALPHA_STEPS + 0.5), 0, ALPHA_STEPS)
	if step ~= slot.alpha then
		if slot.shown ~= (step > 0) then
			slot.shown = step > 0
			call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", h, slot.shown)
		end
		if step >= ALPHA_STEPS then
			call("ENTITY::RESET_ENTITY_ALPHA", "h->", h)
		elseif step > 0 then
			call("ENTITY::SET_ENTITY_ALPHA", "h,i32,b->", h, math.floor(step / ALPHA_STEPS * 255 + 0.5), false)
		end
		slot.alpha = step
	end
	-- Keep the highlight on every shown frame. Far objects can lose it otherwise,
	-- and a GPS arrow has to stay in full colour until it disappears.
	if slot.shown then
		call("GRAPHICS::_SET_HIGHLIGHT_FOR_ENTITY", "h,b,v3->", h, true, hl_r, hl_g, hl_b)
		slot.hl_r, slot.hl_g, slot.hl_b = hl_r, hl_g, hl_b
		slot.hl_step = step
	else
		slot.hl_step = -1
	end
	return slot.shown
end

-- Hides every object (they stay in the pool for the next drive).
function Props.park_all()
	for i, slot in pool do
		slot.owner = nil
		park(slot, i)
	end
	table.clear(demand)
	fails, disabled = 0, false
end

-- Deletes every object (the script is being removed, or the mods are restored).
function Props.destroy()
	for _, slot in pool do
		call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", slot.h, false)
		buffer.writestring(delete_buf, 0, slot.h)
		call("OBJECT::DELETE_OBJECT", "buf->", delete_buf)
	end
	table.clear(pool)
	table.clear(by_handle)
	table.clear(demand)
	pending = nil
end

-- Handles to hand to the next version of the script on a hot reload.
function Props.export(): { string }
	local out = {}
	for _, slot in pool do
		table.insert(out, slot.h)
	end
	return out
end

-- Takes back the objects an earlier version of the script left (hot reload). Runs on the
-- first tick, since natives are not available while the script loads.
function Props.adopt(list: any)
	if type(list) == "table" then
		adopt_list = {}
		for _, h in list do
			if type(h) == "string" then
				table.insert(adopt_list :: { string }, h)
			end
		end
	end
end

function Props.take_adopted()
	if adopt_list == nil then
		return
	end
	for _, h in adopt_list :: { string } do
		if #pool < MAX_POOL and by_handle[h] == nil and vise.native.handle_valid(h) and exists(h) then
			prepare(h)
		end
	end
	adopt_list = nil
end

-- World queries ------------------------------------------------------------------------------

local ground_z, ground_n = buffer.create(16), buffer.create(16)
local water_h = buffer.create(16)
local node_pos, node_heading = buffer.create(16), buffer.create(16)
local GROUND_PROBES = { 0.5, 1.5, 3.0, 6.0 }
local WATER_SLACK = 0.2 -- water this close under the ground still counts as the surface

-- The first surface below (x, y, from_z): its height and up normal, or nil.
local function surface_below(x: number, y: number, from_z: number): (number?, number, number, number)
	buffer.fill(ground_z, 0, 0)
	buffer.fill(ground_n, 0, 0)
	local ok, found = call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD", "v3,buf,buf->b", x, y, from_z, ground_z, ground_n)
	if not ok or found ~= true then
		return nil, 0, 0, 1
	end
	local z = buffer.readf32(ground_z, 0)
	local nx, ny, nz = buffer.readf32(ground_n, 0), buffer.readf32(ground_n, 4), buffer.readf32(ground_n, 8)
	if not (z - z == 0) or z == 0 then
		return nil, 0, 0, 1
	end
	local len = math.sqrt(nx * nx + ny * ny + nz * nz)
	if not (len > 0.5 and nz / len > 0.7) then
		return z, 0, 0, 1
	end
	return z, nx / len, ny / len, nz / len
end

-- Calm water height at (x, y), or nil on dry land.
local function water_at(x: number, y: number, z: number): number?
	buffer.fill(water_h, 0, 0)
	local ok, found = call("WATER::GET_WATER_HEIGHT_NO_WAVES", "v3,buf->b", x, y, z, water_h)
	if not ok or found ~= true then
		return nil
	end
	local h = buffer.readf32(water_h, 0)
	if not (h - h == 0) then
		return nil
	end
	return h
end

-- The road surface nearest `expect_z` (the route's own height), so a bridge above or a road
-- below is not picked: height and up normal. Falls back to `expect_z` and straight up.
-- Over water the surface is the water itself, flat, so a seabed under the route is ignored.
-- The last return is true when that surface is water.
function Props.road_surface(x: number, y: number, expect_z: number): (number, number, number, number, boolean, boolean)
	local best, best_e, bnx, bny, bnz = expect_z, 4.0, 0, 0, 1
	local found = false
	for _, lift in GROUND_PROBES do
		local z, nx, ny, nz = surface_below(x, y, expect_z + lift)
		if z ~= nil then
			local e = math.abs(z - expect_z)
			if e < best_e then
				best, best_e, bnx, bny, bnz, found = z, e, nx, ny, nz, true
			end
			if e < 0.6 then
				break
			end
		end
	end
	local water = water_at(x, y, expect_z)
	local on_water = false
	if water ~= nil then
		-- A missing ground hit falls back to the route height. Water only wins when it
		-- is the surface, so a bridge over water keeps the deck even if the deck probe misses.
		local surface = if found then best else expect_z
		if water >= surface - WATER_SLACK then
			best, bnx, bny, bnz, found, on_water = math.max(surface, water), 0, 0, 1, true, true
		end
	end
	return best, bnx, bny, bnz, found, on_water
end

-- Height of the underside of anything over the road at (x, y) within `reach` metres (a bridge
-- deck or an overpass), or nil when the sky is clear that far up.
function Props.ceiling(x: number, y: number, road_z: number, reach: number, deck: number): number?
	local z = surface_below(x, y, road_z + reach)
	if z ~= nil and z > road_z + 1.0 then
		return z - deck
	end
	return nil
end

-- The nearest vehicle road node to (x, y, z): its position, or nil.
function Props.road_node(x: number, y: number, z: number): (number?, number, number)
	buffer.fill(node_pos, 0, 0)
	buffer.fill(node_heading, 0, 0)
	local ok, found = call("PATH::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING", "v3,buf,buf,i32->b", x, y, z, node_pos, node_heading, 1)
	if not ok or found ~= true then
		return nil, 0, 0
	end
	local nx, ny, nz = buffer.readf32(node_pos, 0), buffer.readf32(node_pos, 4), buffer.readf32(node_pos, 8)
	if not (nx - nx == 0 and ny - ny == 0 and nz - nz == 0) or (nx == 0 and ny == 0) then
		return nil, 0, 0
	end
	return nx, ny, nz
end

function Props.count(): number
	return #pool
end

function Props.limit(): number
	return MAX_POOL
end

function Props.status(): string
	local used = 0
	for _, slot in pool do
		if slot.owner ~= nil then
			used += 1
		end
	end
	local state = if disabled then ", spawning off" elseif pending ~= nil then ", spawning" else ""
	return string.format("%d/%d objects, %d in use, want %d%s%s", #pool, MAX_POOL, used, wanted(), if measured then "" else ", size not measured", state)
end

return Props
