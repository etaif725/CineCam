--!nonstrict
-- Which wheels are driven, and how hard each axle is slipping.
-- 1.0.2.1 has no drive-bias native and VISE's handling table has no such field, so the
-- layout comes from the model. Models outside the table use the usual layout for their
-- body, and `assumed` says so.
local Vehicles = require("cinecam_vehicles")
local Drivetrain = {}

local BY_MODEL = {}
local function set(kind, names)
	for name in string.gmatch(names, "%S+") do BY_MODEL[name] = kind end
end
set("fwd", "blista2 sugoi penumbra asterope2 feroci primo meritlx minivan")
set("awd", "sultan elegy penumbraff tailgater2 jugular drafter raiden neon paragon italirsx tempesta thrax "
	.. "caracara4x4 contender guardiantx2 sandking_4dr sandkingxt")
set("rwd", "banshee coquette coquette2 coquette4 futo cypher growler comet7 cometretro emerus "
	.. "cheetah2 infernus2 mambagt stanier stanierg2 emperor")

local BY_BODY = { compact = "fwd", suv = "awd", offroad = "awd" }

local HANDBRAKE_SPEED = 5 -- m/s
local vehicle, model, body, kind, assumed = nil, nil, nil, "rwd", true

function Drivetrain.reset()
	vehicle = nil
end

function Drivetrain.identify(veh, vehicleModel, vehicleBody)
	if veh ~= vehicle or vehicleModel ~= model or vehicleBody ~= body then
		vehicle, model, body = veh, vehicleModel, vehicleBody
		local known = BY_MODEL[Vehicles.name_for_model(model) or ""]
		kind, assumed = known or BY_BODY[body] or "rwd", known == nil
	end
	return kind, assumed
end

-- 0..1 slip for the front and rear axle. A burnout spins the driven wheels, including a
-- handbrake burnout. A slide loads the rear tires first, and driven front tires join in
-- while they pull. The handbrake locks the rear axle on every layout.
function Drivetrain.slip(slide, speed, burnout, gas, handbrake)
	if burnout then
		if kind == "fwd" then return 1, 0 end
		return if kind == "awd" then .8 else 0, 1
	end
	local front, rear = 0, slide
	if kind == "awd" then
		front = slide * (if gas then .6 else .35)
	elseif kind == "fwd" then
		front, rear = slide * (if gas then .8 else .4), slide * .6
	end
	if handbrake and speed > HANDBRAKE_SPEED then
		front *= .5
		rear = math.max(rear, math.min(1, speed / 14))
	end
	return front, rear
end

function Drivetrain.status()
	if vehicle == nil then return "drive unknown" end
	return string.upper(kind) .. (if assumed then " (assumed)" else "")
end

return Drivetrain
