-- Look elevation stays framed
local Presets_ = require("cinecam_presets")
local Config_ = require("cinecam_config")
start_driving()

local look_presets = { "b:street_chase", "b:low_tight", "b:cinematic" }
local look_rides = {
	{ name = "sedan", model = "stanier", vtype = "car", box = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 } },
	{ name = "van", model = "speedo", vtype = "car", box = { -1.15, -2.8, -0.55, 1.15, 2.7, 2.25 } },
	{ name = "bus", model = "bus2", vtype = "car", box = { -1.3, -4.2, -0.6, 1.3, 3.8, 3.2 } },
}
world.pop_oracle = true
local look_miss = 0
for _, key in look_presets do
	Presets_.apply(key)
	tick(40)
	for i, ride in look_rides do
		world.vmodel = ride.model
		world.vtype = ride.vtype
		world.bbox = ride.box
		world.veh_handle = string.format("LOOK%04d%08d", string.byte(key, 3), i)
		tick(40)
		for _, step in { 1.0, -1.0 } do
			reset_pop()
			for _ = 1, 16 do
				mouse_look(0, step)
				tick()
			end
			if not (cam_clear() and body_in_frame(0.03) and world.pop_count == 0) then
				look_miss += 1
				check(false, string.format("%s look on %s stays framed (%s, pop %d)", Presets_.label(), ride.name, cam_report(), world.pop_count))
			end
			world.gp_pitch = Config_.get("cam_pitch")
			tick(80)
		end
	end
end
world.pop_oracle = false
check(look_miss == 0, string.format("look up and down keep the body framed (%d misses)", look_miss))

world.vmodel = nil
world.vclass, world.vtype, world.vlabel = 1, "car", "PREMIER"
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "VEH_HANDLE_00001"
world.boat = false
Presets_.reset_to_default()
tick(40)

-- The game owns the car LOD. CineCam never writes it back.
world.lod[world.veh_handle] = world.lod_default
world.lod_mesh[world.veh_handle] = world.lod_default
local lod_sets_before = world.lod_sets
tick(2)
check(world.lod_mesh[world.veh_handle] == world.lod_default, "a game LOD reset stays with the game")
check(world.lod_sets == lod_sets_before, "and CineCam does not write the car LOD")

world.vmodel = nil
world.vclass, world.vtype, world.vlabel = 1, "car", "PREMIER"
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "VEH_HANDLE_00001"
world.boat = false
world.type_fail = false
Presets.reset_to_default()
tick(40)
