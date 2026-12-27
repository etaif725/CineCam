-- Burnout zoom: three families
start_driving()

local function burnout_reach(): (number, string)
	world.gas, world.brake = true, true
	tick(130)
	local d = math.sqrt((world.cam.x - world.car.x) ^ 2 + (world.cam.y - world.car.y) ^ 2)
	local status = require("cinecam_camera").status()
	world.gas, world.brake = false, false
	tick(90)
	return d, status
end
world.vclass, world.big, world.vtype = 1, false, "car"
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "VEH_HANDLE_00001"
tick(40)
local close_d, close_status = burnout_reach()
check(close_d > 2.4 and close_d < 3.6 and string.find(close_status, "burnout close", 1, true) ~= nil,
	string.format("a sedan keeps the close burnout shot (%.2f m, %s)", close_d, close_status))
world.bbox = { -1.12, -2.7, -0.55, 1.12, 2.65, 1.92 }
world.veh_handle = "SEDAN_HANDLE_001"
tick(40)
local tall_d, tall_status = burnout_reach()
check(tall_d > close_d - 0.05 and tall_d < close_d + 0.7 and string.find(tall_status, "burnout close", 1, true) ~= nil,
	string.format("a longer sedan stays on the close shot and clears the longer hull (%.2f m, %s)", tall_d, tall_status))
world.vclass, world.vtype, world.vmodel = 6, "car", "akane"
world.bbox = { -1.5, -3.6, -0.5, 1.5, 3.6, 1.4 }
world.veh_handle = "SPORTFAR_HANDLE1"
tick(40)
local sports_d, sports_status = burnout_reach()
check(string.find(sports_status, "burnout close", 1, true) ~= nil,
	string.format("a sports car stays on Close even with a long wide box (%.2f m, %s)", sports_d, sports_status))
world.vmodel = nil
world.vclass = 2
world.bbox = { -1.15, -2.7, -0.55, 1.15, 2.6, 1.95 }
world.veh_handle = "SUV_HANDLE_00001"
tick(40)
local suv_d, suv_status = burnout_reach()
check(suv_d > close_d + 0.6 and string.find(suv_status, "burnout mid", 1, true) ~= nil,
	string.format("an SUV pulls the burnout camera further out (%.2f m, sedan %.2f m, %s)", suv_d, close_d, suv_status))
world.vclass, world.big = 17, true -- service bus, still a supported large hull
world.bbox = { -1.3, -4.2, -0.6, 1.3, 3.8, 3.2 }
world.veh_handle = "TRUCK_HANDLE_001"
tick(40)
local truck_d, truck_status = burnout_reach()
check(truck_d > suv_d + 0.6 and string.find(truck_status, "burnout far", 1, true) ~= nil,
	string.format("a truck pulls further still (%.2f m, SUV %.2f m, %s)", truck_d, suv_d, truck_status))
Config.set("burnout_zoom_far", "close")
tick(20)
local forced_close, forced_close_status = burnout_reach()
check(forced_close > close_d + 0.8 and string.find(forced_close_status, "burnout close", 1, true) ~= nil,
	string.format("Close family override puts the close rig on a truck and clears the hull (%.2f m, %s)", forced_close, forced_close_status))
Config.reset("burnout_zoom_far")
Config.set("burnout_zoom_close", "far")
world.vclass, world.big, world.vtype = 1, false, "car"
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "VEH_HANDLE_00001"
tick(40)
local forced_far, forced_far_status = burnout_reach()
check(forced_far > close_d + 1.0 and string.find(forced_far_status, "burnout far", 1, true) ~= nil,
	string.format("Far family override puts the truck shot on a sedan (%.2f m, %s)", forced_far, forced_far_status))
Config.reset("burnout_zoom_close")
Config.set("burnout_zoom_mid", "far")
world.vclass, world.big, world.vtype = 1, false, "car"
world.veh_handle = "VEH_HANDLE_00001"
tick(40)
local sedan_after_mid, sedan_after_mid_status = burnout_reach()
check(math.abs(sedan_after_mid - close_d) < 0.35 and string.find(sedan_after_mid_status, "burnout close", 1, true) ~= nil,
	string.format("changing Mid family does not change a sedan Close shot (%.2f m, %s)", sedan_after_mid, sedan_after_mid_status))
Config.reset("burnout_zoom_mid")
world.vclass, world.vtype = 8, "bike"
world.bbox = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 }
world.veh_handle = "BIKE_HANDLE_0001"
tick(40)
local bike_d, bike_status = burnout_reach()
check(bike_d < close_d - 0.4 and string.find(bike_status, "burnout close", 1, true) ~= nil,
	string.format("a motorcycle uses the scaled close burnout shot (%.2f m, sedan %.2f m, %s)", bike_d, close_d, bike_status))
world.vclass, world.big, world.vtype = 1, false, "car"
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "VEH_HANDLE_00001"
tick(60)
