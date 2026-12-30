local Drive = require("cinecam_drive")
local Route = require("cinecam_route")
local _, car = world.drive_fixture()
local function fraction()
	return select(2,Menu.view()).driveOffer
end
local function pad(name)
	world.pads[name] = true
	tick()
	world.pads[name] = nil
	tick()
end
local function route(slot,y)
	world.routes = {[slot]={{0,0,30},{0,y,30}}}
	Route.requestRefresh()
	tick()
end
start_driving("auto")
world.car.x,world.car.y,world.car.z = 0,0,30
Config.set("arrows_enabled",false)
Config.set("road_enabled",false)
assert(Presets.apply("b:street_chase"))
route(0,500)
check(not fraction(),"no offer outside Coil V15")
assert(Presets.apply("b:coil_v15"))
tick()
check(fraction()==1 and not Drive.needed(),"Coil offers a trip with both navigation layers hidden")
tick(210)
check(math.abs(fraction()-.5)<.001,"half the bar remains at 3.5 seconds")
tick(210)
check(not fraction() and not Drive.needed(),"seven seconds expires without starting")
press(0x0D)
tick(40)
check(not fraction() and car.starts==0,"no repeat on GPS refresh or late answer")
route(0,600)
pad("B")
tick(30)
check(not fraction() and car.starts==0,"B declines a new waypoint once")
route(0,700)
Menu.open("home")
tick(3)
check(not fraction(),"F2 hides the offer")
Menu.close()
tick(2)
check(fraction()~=nil and not Drive.needed(),"offer resumes after F2 without a queued response")
world.gas = true
press(0x0D)
check(fraction()~=nil and car.starts==0,"held accelerator prevents a start")
world.gas = false
press(0x0D)
check(Drive.engaged() and car.starts==1 and not fraction(),"Enter starts the offered waypoint once")
world.brake = true
tick()
world.brake = false
tick(30)
check(not fraction() and not Drive.active(),"takeover does not re-offer the same trip")
route(0,800)
world.routes[0][2][2] = 900
press(0x0D)
check(car.starts==1 and not Drive.needed(),"an endpoint change before the GPS refresh cannot redirect Yes")
world.routes = {}
Route.requestRefresh()
tick(2)
check(not fraction(),"clearing the map cancels the prompt")

world.mission = true
for slot=1,3 do
	car.expectedSlot = slot
	route(slot,1000+slot*100)
	check(fraction()==1,"mission slot "..slot.." gets a fresh notification")
	pad("A")
	check(Drive.engaged() and car.starts==1+slot and not fraction(),"A/Cross starts the displayed mission endpoint "..slot)
	world.routes = {}
	tick(2)
	check(not Drive.active(),"lost mission route immediately releases control")
end
world.mission = false
Config.set("override_preset","b:coil_v15")
assert(Presets.apply("b:street_chase"))
Config.set("override_enabled",true)
route(0,1400)
check(fraction()==1,"an active Coil override counts")
Config.set("override_enabled",false)
press(0x0D)
check(not fraction() and not Drive.needed() and car.starts==4,"leaving Coil cancels a simultaneous Yes")
Config.set("override_enabled",true)
tick()
press(0x08)
check(not fraction() and not Drive.needed(),"Backspace dismisses the offer")

Config.set("override_enabled",false)
-- The Auto Drive fixture verifies every task against the original handle.
local raidenHandle = world.veh_handle
world.vmodel,world.veh_handle = "neon","VEH_HANDLE_00002"
tick(3)
-- Vehicle entry resolves the class fallback after the override is removed.
local beforeOffer = Presets.active_key()
world.in_vehicle = false
tick(3)
route(0,1600)
check(not fraction(),"a route on foot waits for a vehicle")
world.vmodel,world.veh_handle = "raiden",raidenHandle
world.in_vehicle = true
tick(3)
check(fraction() and beforeOffer ~= "b:coil_v15" and Presets.active_key() == beforeOffer,
	"entering a Raiden offers the existing GPS route without changing the preset")
tick(60)
local before = fraction()
assert(Presets.apply("b:coil_v15"))
tick()
check(fraction() and fraction()<before,"matching both Coil triggers does not restart the countdown")
assert(Presets.apply("b:fly_drone"))
tick()
check(fraction() and fraction()<before,"a drone preset keeps the same Raiden offer")
pad("B")
assert(Presets.apply("b:street_chase"))
tick()
check(not fraction(),"a dismissed Raiden offer stays dismissed across preset changes")
world.mission,car.expectedSlot = true,2
route(2,1800)
check(fraction()==1,"Raiden also offers a new mission route on Street chase")
press(0x0D)
check(Drive.engaged() and car.starts==5,"Raiden Yes starts the mission trip on a different preset")
world.brake = true
tick()
world.brake,world.mission = false,false
route(0,2000)
check(fraction()~=nil,"another waypoint prompts again in the Raiden")
world.vmodel,world.veh_handle = "neon","VEH_HANDLE_00003"
tick(3)
check(not fraction() and not Drive.needed(),"switching to another sports car clears the Raiden offer")
check(world.slot_violations==0,"only the four valid GPS slots are used")
