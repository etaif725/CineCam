-- Model pop oracle
start_driving()

local function pop_scene(label: string, ticks: number, extra: (() -> ())?)
	reset_pop()
	if extra ~= nil then
		extra()
	end
	tick(ticks)
	check(world.pop_count == 0, string.format("%s: no model pop (%s)", label, pop_report()))
end

world.pop_oracle = true
world.lod_lag = 2
world.lod_reset_every = 45
world.mesh_margin = 0.12

-- Vanilla baseline: CineCam off, same drive, oracle stays quiet.
press(0x72)
tick(math.floor(Config.get("blend_seconds") / DT / 2))
check(world.cam.rendering, "F3 keeps the glide on screen halfway through the configured blend")
tick(math.ceil(Config.get("blend_seconds") / DT / 2) + 2)
check(not world.cam.rendering, "F3 turns CineCam off for the vanilla baseline")
reset_pop()
for _ = 1, 90 do
	world.car.y += 12 / 60
	tick()
end
check(world.pop_count == 0, "vanilla view never pops with CineCam off")
press(0x72)
tick(40)
check(world.cam.rendering, "CineCam is back on for the pop scenes")

world.speed = 42
reset_pop()
for _ = 1, 120 do
	world.car.y += 42 / 60
	tick()
end
check(world.pop_count == 0, string.format("high speed drive: no model pop (%s)", pop_report()))
check(world.hd == nil and world.stream_focus == nil, "a high speed close shot still leaves streaming to the game")
check(world.lod_mesh[world.veh_handle] == nil or world.lod_mesh[world.veh_handle] == world.lod_default, "and the car LOD stays with the game at speed")
world.speed = 0

-- GET never confirms: keep-alive or retry writes would rebuild the HD mesh and pop.
world.lod_get_stuck = true
world.lod_reset_every = 0
tick(20)
local stuck_sets = world.lod_sets
pop_scene("GET never confirms ordinary drive", 90)
check(world.lod_sets == stuck_sets, string.format("a stuck GET does not rewrite LOD (%d)", world.lod_sets - stuck_sets))
world.lod_get_stuck = false
world.lod_reset_every = 45
tick(20)

local pop_presets = { "b:coil_v15", "b:street_chase", "b:rider_close", "b:rider_far", "b:scooter", "b:cinematic", "b:fly_drone", "b:fly_drone_dyn", "b:chopper_chase", "b:low_tight" }
local pop_bodies = {
	{ name = "compact", model = "aphid", vtype = "car", box = { -0.9, -2.0, -0.45, 0.9, 1.9, 1.35 } },
	{ name = "sedan", model = "stanier", vtype = "car", box = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 } },
	{ name = "suv", model = "baller2", vtype = "car", box = { -1.15, -2.7, -0.55, 1.15, 2.6, 1.95 } },
	{ name = "pickup", model = "bison", vtype = "car", box = { -1.15, -2.9, -0.55, 1.15, 2.8, 1.9 } },
	{ name = "van", model = "speedo", vtype = "car", box = { -1.15, -2.8, -0.55, 1.15, 2.7, 2.25 } },
	{ name = "bike", model = "carbonrs", vtype = "bike", box = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 } },
	{ name = "scooter", model = "eboost", vtype = "bike", box = { -0.30, -0.85, -0.25, 0.30, 0.80, 1.55 } },
	{ name = "boat", model = "dinghy", vtype = "boat", box = { -1.2, -3.4, -0.4, 1.2, 3.2, 1.6 } },
	{ name = "bus", model = "bus2", vtype = "car", box = { -1.3, -4.2, -0.6, 1.3, 3.8, 3.2 } },
	{ name = "bicycle", model = "bmx", vtype = "bicycle", box = { -0.35, -1.1, -0.3, 0.35, 1.0, 1.3 } },
	{ name = "aircraft", model = "maverick", vtype = "heli", box = { -2.0, -4.0, -0.6, 2.0, 4.0, 2.4 } },
	{ name = "quad", model = "blazer4", vtype = "quad", box = { -0.6, -1.3, -0.35, 0.6, 1.2, 1.15 } },
	{ name = "buggy", model = "bandito", vtype = "car", box = { -0.9, -1.8, -0.4, 0.9, 1.7, 1.25 } },
}
local POP_TRAFFIC = "POPTRAFFIC_00001"
local POP_BAD = "POPBADHANDLE_001"
world.entity_types[POP_TRAFFIC] = 2
world.ent_bbox[POP_TRAFFIC] = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.invalid_handles[POP_BAD] = true
world.ent_bbox[POP_BAD] = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }

for pi, preset in pop_presets do
	Presets.apply(preset)
	tick(50)
	for i, body in pop_bodies do
		world.vmodel = body.model
		world.vtype = body.vtype
		world.boat = body.vtype == "boat"
		world.bbox = body.box
		world.veh_handle = string.format("POPCAR%02d%02d%06d", pi, i, 0)
		world.boxes = {}
		tick(40)
		if Presets.active_key() ~= preset then
			Presets.apply(preset)
			tick(20)
		end
		local tag = Presets.label() .. ", " .. body.name
		world.pop_preset = Presets.label()
		world.pop_body = body.name
		local sets_before = world.veh_lod_sets
		pop_scene(tag .. " ordinary drive", 80, function()
			world.car.y += 0
		end)
		check(world.veh_lod_sets == sets_before, string.format("%s: ordinary drive does not write the car LOD (%d)", tag, world.veh_lod_sets - sets_before))

		if body.vtype ~= "boat" then
			pop_scene(tag .. " burnout", 90, function()
				world.gas, world.brake = true, true
			end)
			world.gas, world.brake = false, false
			tick(40)
			pop_scene(tag .. " 360", 80, function()
				world.gas, world.brake = true, true
				world.axes.RX = 1
			end)
			world.gas, world.brake = false, false
			world.axes.RX = nil
			tick(40)
			pop_scene(tag .. " reverse", 70, function()
				world.car.y -= 0
			end)
			world.gas = true
			for _ = 1, 50 do
				back_up(3)
				tick()
			end
			world.gas = false
			tick(30)
		end
		pop_scene(tag .. " look behind", 40, function()
			world.pads.RS = true
		end)
		world.pads.RS = nil
		tick(20)

		Config.reset("drunk_enabled")
		pop_scene(tag .. " drunk sway", 90)
		Config.set("drunk_enabled", false)

		local c = world.car
		pop_scene(tag .. " traffic pass", 40, function()
			world.boxes = { { c.x - 1.1, c.y - 5.4, c.z - 0.5, c.x + 1.1, c.y - 3.2, c.z + 1.6, POP_TRAFFIC } }
		end)
		world.type_fail = true
		pop_scene(tag .. " failed entity type", 30)
		world.type_fail = false
		pop_scene(tag .. " invalid hit handle", 30, function()
			world.boxes = { { c.x - 1.1, c.y - 5.2, c.z - 0.5, c.x + 1.1, c.y - 3.0, c.z + 1.6, POP_BAD } }
		end)
		pop_scene(tag .. " flank scrape", 30, function()
			world.boxes = { { c.x + 0.9, c.y - 2.4, c.z - 0.5, c.x + 2.2, c.y + 2.2, c.z + 1.5, POP_TRAFFIC } }
		end)
		pop_scene(tag .. " rear bump", 30, function()
			world.fwd.z = 0.18
			world.boxes = { { c.x - 1.1, c.y + 2.0, c.z - 0.4, c.x + 1.1, c.y + 3.6, c.z + 1.5, POP_TRAFFIC } }
		end)
		world.fwd.z = 0
		world.boxes = {}
		tick(30)

		pop_scene(tag .. " wall behind", 40, function()
			world.boxes = { { c.x - 30, c.y - 6.2, c.z - 5, c.x + 30, c.y - 6.0, c.z + 120 } }
		end)
		pop_scene(tag .. " wall at bumper", 40, function()
			world.boxes = { { c.x - 30, c.y - 2.8, c.z - 5, c.x + 30, c.y - 2.6, c.z + 120 } }
		end)
		local ceil_z = c.z + math.max(2.3, body.box[6] + 0.45)
		pop_scene(tag .. " ceiling", 40, function()
			world.boxes = { { c.x - 30, c.y - 30, ceil_z, c.x + 30, c.y + 30, ceil_z + 0.3 } }
		end)
		pop_scene(tag .. " low barrier", 40, function()
			world.boxes = { { c.x - 30, c.y - 4.2, c.z - 5, c.x + 30, c.y - 4.0, c.z + 0.9 } }
		end)
		world.boxes = {}
		tick(40)
		local rs_wall = body.box[2] - 1.0
		pop_scene(tag .. " look behind with a wall behind", 40, function()
			world.boxes = { { c.x - 30, c.y + rs_wall - 0.2, c.z - 5, c.x + 30, c.y + rs_wall, c.z + 120 } }
			world.pads.RS = true
		end)
		world.pads.RS = nil
		pop_scene(tag .. " look behind released at the wall", 20)
		world.boxes = {}
		tick(30)
		reset_pop()
		local rs_from = world.car.y
		world.pads.RS = true
		for _ = 1, 40 do
			world.car.y += 14 / 60
			tick()
		end
		world.pads.RS = nil
		check(world.pop_count == 0, string.format("%s look behind at speed: no model pop (%s)", tag, pop_report()))
		tick(10)
		world.car.y = rs_from
		tick(30)
		tick(6)

		pop_scene(tag .. " LOD reset", 20, function()
			world.lod[world.veh_handle] = world.lod_default
			world.lod_mesh[world.veh_handle] = world.lod_default
		end)
		pop_scene(tag .. " focus drop", 16, function()
			world.stream_focus = nil
		end)
		pop_scene(tag .. " HD area drop", 16, function()
			world.hd = nil
		end)
	end
end

world.invalid_handles[POP_BAD] = nil
world.pop_oracle = false
world.lod_lag = 0
world.lod_reset_every = 0
world.vmodel = nil
world.vclass, world.vtype, world.vlabel = 1, "car", "PREMIER"
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "VEH_HANDLE_00001"
world.boat = false
world.boxes = {}
Presets.reset_to_default()
Config.set("drunk_enabled", false)
tick(40)
