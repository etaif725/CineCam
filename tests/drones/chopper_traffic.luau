-- Chopper traffic stays solid
start_driving()

local npc = "NPC_CAR_00000001"
local function park_npc()
	world.npcs = { { h = npc, x = world.car.x + 3.0, y = world.car.y + 6.0, z = world.car.z } }
	world.entity_types[npc] = 2
end
local function ghosted(): boolean
	return world.ghosts[npc] == true
end
world.boxes = {}
world.fwd.x, world.fwd.y, world.fwd.z = 0, 1, 0
world.car.x, world.car.y = 0, 0
world.speed = 14
Presets.apply("b:chopper_chase")
tick(120)
park_npc()
tick(20)
check(world.cam.rendering, "Chopper chase is rendering for the traffic check")
check(not ghosted(), "open-road Chopper chase keeps collision with a nearby NPC car")
check(world.load_collision[world.veh_handle] ~= true, "Chopper chase leaves collision loading to the game")
check(world.coll_car < 0, string.format("Chopper chase leaves collision requests to the game (%d)", world.coll_car))

local overpass = { world.car.x - 30, world.car.y - 16, world.car.z + 4.0, world.car.x + 30, world.car.y + 16, world.car.z + 5.6 }
world.boxes = { overpass }
tick(90)
park_npc()
tick(8)
check(world.cam.z > world.car.z + 20, string.format("the heli stays high while traffic passes under the deck (%.1f m up)", world.cam.z - world.car.z))
check(not ghosted(), "under a bridge Chopper chase keeps traffic solid")

world.boxes = {}
tick(50)
park_npc()
tick(8)
check(not ghosted(), "and so does leaving the bridge")

Config.set("cam_collision", false)
world.boxes = {
	{ 4, world.car.y - 30, world.car.z - 2, 10, world.car.y + 30, world.car.z + 40 },
	{ -10, world.car.y - 30, world.car.z - 2, -4, world.car.y + 30, world.car.z + 40 },
}
tick(50)
park_npc()
tick(8)
check(not ghosted(), "a car hidden between buildings on Chopper chase keeps traffic solid")
world.boxes = {}
Config.reset("cam_collision")
tick(80)
park_npc()
tick(8)
check(not ghosted(), "a clear Chopper chase view keeps traffic collision after the buildings")

world.boxes = {
	{ 8, world.car.y - 20, world.car.z - 2, 42, world.car.y + 40, world.car.z + 48 },
}
tick(90)
park_npc()
tick(8)
check(world.cam.x < world.car.x - 4, string.format("a building on the right cuts Chopper chase to the left (cam x %.1f)", world.cam.x))
check(not ghosted(), "a mirrored Chopper chase view that still shows the car keeps traffic collision")
world.boxes = {}
tick(80)

Presets.apply("b:street_chase")
tick(80)
world.boxes = { overpass }
tick(60)
park_npc()
tick(8)
check(not ghosted(), "Street chase never ghosts NPC cars under a bridge")
world.boxes = {}
Presets.apply("b:fly_drone")
tick(80)
world.boxes = { { world.car.x - 30, world.car.y - 16, world.car.z + 4.0, world.car.x + 30, world.car.y + 16, world.car.z + 5.6 } }
tick(80)
park_npc()
tick(8)
check(not ghosted(), "Flying drone never ghosts NPC cars under a bridge")
world.boxes = {}
world.npcs = {}
Presets.apply("b:cinematic")
tick(40)
