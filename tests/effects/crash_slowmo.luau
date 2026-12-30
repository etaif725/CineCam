world.hold_chase, world.skip_hud = true, true
start_driving("auto")
local function cruise()
	world.lean, world.speed = 0, 25
	tick(240)
	assert(world.time_scale == 1)
	world.time_writes = 0
end

-- Save a custom camera before changing the global settings. Applying it must
-- never restore the old switch, intensity or deadline.
assert(Presets.save_new("Impact test"))
Config.set("crash_strength", .95)
Config.set("crash_seconds", 1)
for _, preset in Presets.list() do
	assert(Presets.apply(preset.key))
	cruise()
	assert(Config.get("crash_slowmo") and Config.get("crash_strength") == .95 and Config.get("crash_seconds") == 1)
	world.speed = 2
	tick(30)
	check(math.abs(world.time_scale - .05) < .005, preset.name .. " reaches 5% speed, independent of preset FX strength")
	tick(31)
	check(world.time_scale == 1, preset.name .. " returns to normal within one real second")
end

Presets.apply("b:street_chase")
Config.set("crash_strength", .25)
Config.set("crash_seconds", 5)
cruise()
world.lean = math.rad(120)
tick(260)
check(math.abs(world.time_scale - .75) < .005, "a sustained roll can stay at 75% speed past four seconds")
tick(35)
check(world.time_scale > .75 and world.time_scale < 1, "the return ramp fits inside the limit")
tick(6)
check(world.time_scale == 1, "a five-second limit includes the whole fade")
world.time_writes = 0
tick(190)
check(world.time_writes == 0, "the same rollover cannot restart after cooldown")

cruise()
world.speed = 4
tick(25)
assert(world.time_scale < 1)
Config.set("crash_slowmo", false)
tick()
check(world.time_scale == 1, "turning off slow motion releases the clock on the next tick")
Presets.apply("b:cinematic")
cruise()
world.speed = 5
tick(30)
check(world.time_writes == 0, "preset changes leave the global switch off")

-- Even when solver dt is tiny, count wall time including a stalled frame.
local now = 0
vise.time = { clock = function() return now end }
Config.set("crash_slowmo", true)
Config.set("crash_seconds", 1)
Config.set("crash_strength", .95)
world.speed = 25
for _ = 1, 180 do now += .02 tick() end
world.speed = 4
now += .02
tick()
DT = .001
for _ = 1, 20 do now += .02 tick() end
assert(world.time_scale < .06)
now += .61
tick()
check(world.time_scale == 1, "a long frame counts against the real-time limit")
