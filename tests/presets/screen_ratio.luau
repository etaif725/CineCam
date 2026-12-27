-- Screen ratio across catalog sizes
local Presets_ = require("cinecam_presets")
local Config_ = require("cinecam_config")
start_driving()

world.vmodel, world.vtype, world.boat = "stanier", "car", false
world.bbox = { -1.0, -2.3, -0.5, 1.0, 2.3, 1.4 }
world.veh_handle = "RATIOSEDAN_00001"
Presets_.apply("b:cinematic")
tick(50)
local _, _, sedan_ratio = car_in_frame()
local ratio_miss = 0
local ratio_rides = {
	{ name = "tall sedan", model = "stanier", body = "sedan", vtype = "car", box = { -1.0, -2.4, -0.5, 1.0, 2.4, 2.15 } },
	{ name = "long sports", model = "akane", body = "sports", vtype = "car", box = { -1.05, -2.9, -0.45, 1.05, 2.8, 1.25 } },
	{ name = "lifted pickup", model = "bison", body = "pickup", vtype = "car", box = { -1.2, -3.1, -0.7, 1.2, 3.0, 2.45 } },
	{ name = "high van", model = "speedo", body = "van", vtype = "car", box = { -1.2, -3.0, -0.55, 1.2, 2.9, 2.55 } },
	{ name = "low bike", model = "carbonrs", body = "motorcycle", vtype = "bike", box = { -0.45, -1.4, -0.35, 0.45, 1.3, 1.4 } },
	{ name = "bus", model = "bus2", body = "large", vtype = "car", box = { -1.35, -4.6, -0.6, 1.35, 4.2, 3.4 } },
}
for i, ride in ratio_rides do
	world.vmodel = ride.model
	world.vtype = ride.vtype
	world.bbox = ride.box
	world.veh_handle = string.format("RATIOHND%08d", i)
	tick(50)
	if Presets_.active_key() ~= "b:cinematic" then
		Presets_.apply("b:cinematic")
		tick(40)
	end
	local _, _, sy = car_in_frame()
	local held = Presets_.active_key() == "b:cinematic" and math.abs(Config_.get("cam_distance") - 7.5) < 0.01
	if not (cam_clear() and body_in_frame(0.03) and held and math.abs(sy - sedan_ratio) < 0.08) then
		ratio_miss += 1
		check(false, string.format("%s keeps the sedan screen ratio (sy %.3f vs %.3f, %s)", ride.name, sy, sedan_ratio, cam_report()))
	end
end
check(ratio_miss == 0, string.format("taller and longer hulls keep the sedan screen ratio (%d misses)", ratio_miss))
