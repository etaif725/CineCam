-- F2 side elevation. All distances are metres until the final uniform projection.
local Vehicles = require("cinecam_vehicles")
local Config = require("cinecam_config")
local Flight = require("cinecam_flight")
local Presets = require("cinecam_presets")
local Vanilla = require("cinecam_vanilla")
local Art = require("cinecam_realistic_art")
local Diagram = {}

-- Representative boxes for Assign/Clear, on foot, or unavailable model bounds.
-- Length, rear overhang from origin, top, bottom, width (same axes as Camera).
local boxes = {
	super = {4.65, 2.35, 1.25, -.45, 2}, sports = {4.6, 2.3, 1.35, -.5, 2},
	sports_classic = {4.6, 2.3, 1.4, -.5, 2}, muscle = {4.75, 2.4, 1.4, -.5, 2.1},
	coupe = {4.45, 2.25, 1.35, -.45, 1.9}, compact = {3.9, 2, 1.35, -.45, 1.8},
	sedan = {4.6, 2.3, 1.4, -.5, 2}, suv = {5.3, 2.7, 1.95, -.55, 2.3},
	pickup = {5.7, 2.9, 1.9, -.55, 2.3}, van = {5.5, 2.8, 2.25, -.55, 2.3},
	offroad = {5.3, 2.7, 1.95, -.55, 2.3}, buggy = {3.5, 1.8, 1.25, -.4, 1.8},
	cart = {2.9, 1.5, 1.35, -.35, 1.4}, quad = {2.5, 1.3, 1.15, -.35, 1.2},
	motorcycle = {2.7, 1.4, 1.4, -.35, .9}, offroad_motorcycle = {2.7, 1.4, 1.4, -.35, .9},
	scooter = {1.65, .85, 1.55, -.25, .6}, bicycle = {2.1, 1.1, 1.3, -.3, .7},
	large = {8, 4.2, 3.2, -.6, 2.6}, boat = {6.6, 3.4, 1.6, -.4, 2.4},
	aircraft = {8, 4, 2.4, -.6, 4},
}

local function reference(body)
	local dims = boxes[body] or boxes.sedan
	local family = Vehicles.family(body)
	return {
		measured = true, length = dims[1], back = dims[2], top = dims[3], bottom = dims[4], width = dims[5],
		gap = if family == "far" then .62 elseif family == "mid" then .54 else .48,
		rider = Vehicles.frame(body).rider_native or body == "quad" or body == "boat",
		rider_boat = body == "boat",
	}
end

local function pose(body, key, cfg, fit, liveBox)
	local d, h = cfg.cam_distance, cfg.cam_height
	local pitch, fov = cfg.cam_pitch or 0, cfg.cam_fov or 50
	if liveBox and Vanilla.pose(key) and not Presets.builtin_overrides()[key] then
		-- A calibrated stock shot already includes the current vehicle dimensions.
		d = math.max(d, fit.back + fit.gap)
	else
		if cfg == Config.values then
			local seed = Presets.find(key)
			if seed then
				fit.seed_distance, fit.seed_height = seed.values.cam_distance, seed.values.cam_height
			end
		end
		d, h, pitch, fov = Vehicles.adapt_look(body, key, d, h, pitch, fov, fit)
	end
	if Vehicles.flight_preset(key) then
		return Flight.diagram_pose(key, fit, body, d, h, pitch, fov, fit.top * Vehicles.FOCUS_UP)
	end
	-- Level-road chase clearances, without movement, collision probes or free look.
	local bike = body == "motorcycle" or body == "offroad_motorcycle" or body == "scooter"
	if not ((bike or body == "bicycle") and h < fit.top - .02) then h = math.max(h, fit.top + .1) end
	local tail = fit.back + fit.gap + (if fit.rider_boat then Vehicles.BOAT_CLEAR elseif bike then Vehicles.BIKE_CLEAR else 0)
	if fit.rider_boat and Vehicles.rider_preset(key) then
		local reach = math.max(fit.back, fit.length - fit.back) + fit.gap
		tail = math.sqrt(reach^2 + (fit.width/2 + fit.gap)^2) + Vehicles.BOAT_CLEAR
	elseif d < tail then
		h = math.max(h, fit.top + fit.gap)
	end
	return math.max(d, tail), math.max(h, .32), pitch, fov
end

function Diagram.project(category, key, cfg, measured)
	local body = Vehicles.body_from_category(category) or "sedan"
	local fit = if measured then table.clone(measured) else reference(body)
	local distance, height, pitch, fov = pose(body, key, cfg, fit, measured ~= nil)
	local art = Art[category]
	local aspect = if art then art.h/art.w else 52/154
	-- Distance is from the vehicle origin, not the bumper. A large or high
	-- shot zooms out the entire scene instead of pinning the lens to an edge.
	local behind = distance - fit.back + fit.length/2
	local above = math.max(.01, height - fit.bottom)
	-- Share a scale for normal shots. Extra room behind and above the lens
	-- keeps its position responsive even when a long boom forces a zoom out.
	local scale = math.min(32, 154/fit.length, 84/(aspect*fit.length), 240/(behind+1.4), 84/(above+.48))
	local x = 296 - behind*scale
	-- At helicopter altitudes the vehicle would be only a few pixels wide.
	-- Enlarge the marker around its center without moving the projected lens.
	local marker = math.min(48, 2*(296-x-3))
	return {
		x = x, y = 124 - above*scale,
		width = math.max(fit.length*scale, marker), pitch = pitch, fov = fov,
	}
end

return Diagram
