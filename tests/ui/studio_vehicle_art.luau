-- Trace the actual menu sprites, including all four cards in Contact Sheet.
start_driving("auto")
local Hud = require("cinecam_hud")
local Preview = require("cinecam_menu_preview")
local Vehicles = require("cinecam_vehicles")
local Scenarios = require("cinecam_scenarios")
local Diagram = require("cinecam_diagram")
local RealisticArt = require("cinecam_realistic_art")
local real = "cinecam_ui/studio/vehicles/real/right/"
local images = {}
local missing = {}
local gridX, gridY, scale
local byPath = {}
for _,art in RealisticArt do byPath[art.path] = art end
local lenses = {}
local beams = {}
local original = Hud.image
Hud.image = function(path, x, y, w, h, ...)
	if path:match("_grid%.png$") then
		gridX, gridY, scale = x, y, w / 390
	elseif path:match("/beam_") or path:match("/beam%.png$") then
		local tip = if path:match("_up%.png$") then y+h elseif path:match("_down%.png$") then y else y+h/2
		beams[#lenses+1] = {x=(x-gridX)/scale,y=(tip-gridY)/scale,path=path}
	elseif path:find(real, 1, true) then
		local art = byPath[path]
		assert(math.abs(w/h - art.w/art.h) < .001, "stretched " .. path)
		assert(math.abs(x+w/2 - gridX - 296*scale) < .01, "off center " .. path)
		assert(math.abs(y+h*art.bottom/art.h - gridY - 124*scale) < .01, "off ground " .. path)
		assert(w <= 154*scale+.01 and h <= 84*scale+.01, "oversized " .. path)
		table.insert(images, path)
		return not missing[path]
	elseif path:match("_camera%.png$") and path:find("/studio/diagram/", 1, true) then
		table.insert(lenses, {x=(x-gridX)/scale+30, y=(y-gridY+h/2)/scale})
	elseif path:find("/studio/diagram/", 1, true) then
		table.insert(images, path)
		return not missing[path]
	end
	return original(path, x, y, w, h, ...)
end

local function draw()
	table.clear(images)
	table.clear(lenses)
	table.clear(beams)
	world.ticks += 1
	Hud.begin(1/60)
	Menu.draw()
	Hud.finish()
end

local prefix = "cinecam_ui/studio/diagram/"
for _, style in {"sidepanel", "blueprint"} do
	Config.set("ui_layout", style)
	Menu.open("home")
	for _, theme in Config.schema("ui_theme").options do
		Config.set("ui_theme", theme)
		for _, body in Vehicles.BODIES do
			local id = Vehicles.category_id(body)
			Preview.update({veh=1}, id, nil, false, true)
			local _, m = Menu.view()
			assert(m.classLabel == Scenarios.label(id), id)
			draw()
			local expected = real .. (if body == "scooter" then "electric_scooter" else body) .. ".png"
			assert(#images == (if style == "contact_sheet" then 4 else 1), style .. "/" .. id .. ": " .. #images)
			for _, path in images do assert(path == expected, path .. " vs " .. expected) end
			assert(#lenses == #images)
			for i,lens in lenses do
				local beam = beams[i]
				assert(beam and math.abs(beam.x-lens.x)<.01 and math.abs(beam.y-lens.y)<.01, "gradient detached from lens")
				local p = if style == "contact_sheet" then m.slots[Menu.view().slots[i].index] else nil
				local pose = Diagram.project(id, if p then p.key else m.diagramKey, if p then p.values else m.values, m.diagramFit)
				assert(math.abs(pose.x-lens.x)<.01 and math.abs(pose.y-lens.y)<.01, "wrong preset pose " .. id)
			end
		end
		check(true, style .. "/" .. theme .. " renders every class")
	end
	Menu.close()
end

Config.set("ui_layout", "sidepanel")
for _,pair in {{"b:chopper_chase","beam_steep_down.png"},{"b:rider_far","themes/newyear/beam.png"}} do
	Config.set("ui_theme","newyear")
	Presets.apply(pair[1])
	Menu.open("home")
	Preview.update({veh=1}, "vehicle.motorcycle", nil, false, true)
	draw()
	check(beams[1] and beams[1].path:find(pair[2],1,true) ~= nil, pair[1] .. " gradient")
	Menu.close()
end
Menu.open("home")
Preview.update({}, nil, nil, false, true)
draw()
local outline = "black"
check(#images == 1 and images[1] == prefix .. outline .. "_car.png", "on foot uses the original car")
Preview.update({veh=1}, "vehicle.boat", nil, false, true)
missing[real .. "boat.png"] = true
draw()
check(#images == 2 and images[1] == real .. "boat.png" and images[2] == prefix .. outline .. "_boat.png",
	"missing realistic art falls back to the class outline")
missing[prefix .. outline .. "_boat.png"] = true
draw()
check(#images == 3 and images[3] == prefix .. outline .. "_car.png", "missing outline falls back to the original car")
table.clear(missing)
Menu.close()

tick(2)
Menu.open("presets")
local function selectRow(id)
	local _, m = Menu.view()
	for _ = 1, #m.rows do
		if m.rows[m.sel].id == id then return m end
		press(0x28)
		_, m = Menu.view()
	end
	error("missing row " .. id)
end
selectRow("actions")
press(0x0D)
local start = selectRow("assign")
press(0x27)
local target = selectRow("assign")
check(target.diagramClass ~= start.diagramClass and target.classLabel == start.classLabel
	and Scenarios.label(target.diagramClass) == target.rows[target.sel].value,
	"Assign previews the selected class without changing the live vehicle")
check(selectRow("clear").diagramClass == target.diagramClass, "Clear previews the same target")
Menu.close()

local function project(id, key, fit)
	return Diagram.project(id, key, Presets.find(key).values, fit)
end
local bike = "vehicle.motorcycle"
local street = project(bike, "b:street_chase")
local px = street.width/2.7
check(math.abs((296-street.x)/px - (4-1.4+1.35)) < .001
	and math.abs((124-street.y)/px - (6/3.28084+.35)) < .001 and street.pitch == -13,
	"Street chase on a motorcycle uses the origin, ground clearance and a single metre scale")
local near, far = project(bike,"b:rider_close"), project(bike,"b:rider_far")
check(near.x > street.x and street.x > far.x and near.y > street.y, "Rider and Street chase placement")
local count = 0
for _,body in Vehicles.BODIES do
	for _,p in Presets.list() do
		local pose = Diagram.project(Vehicles.category_id(body), p.key, p.values)
		assert(pose.x >= 55.99 and pose.y >= 39.99 and pose.y < 124 and pose.x < 296-pose.width/2,
			body .. "/" .. p.key)
		count += 1
	end
end
check(count >= 252, count .. " class and preset pairs keep the camera behind the vehicle and inside the diagram")

world.vmodel, world.vtype, world.veh_handle = "carbonrs", "bike", "DIAGRAMBIKE00001"
world.bbox = {-.45,-1.65,-.4,.45,1.35,1.4}
tick(8)
Presets.apply("b:street_chase")
Menu.open("home")
local _, current = Menu.view()
local fit = current.diagramFit
assert(current.diagramClass == bike and fit and math.abs(fit.length-3)<.001, "missing measured bike")
local live = project(bike,"b:street_chase",fit)
check(math.abs((296-live.x)*3/live.width - 3.85)<.001 and math.abs(live.x-street.x)>1,
	"actual model length and asymmetric rear extent override the class default")
check(require("cinecam_camera").diagram_fit(world.veh_handle, "vehicle.sedan")==nil,
	"browsing another class cannot reuse the measured bike")
