start_driving("auto")
local Actions = require("cinecam_preset_actions")
local Picture = require("cinecam_picture_presets")
for scope, lib in {camera=Presets,picture=Picture} do
	local active = lib.active_key()
	local field = if scope == "camera" then "cam_height" else "picture_sat"
	local initial = Config.get(field)
	local ok, _, id = Actions.run(scope,"new",nil,{name="Night"})
	check(ok and id == "u:1" and lib.active_key() == active,"create without activation: " .. scope)
	local draft = Actions.get(scope,id)
	draft.values[field] = initial + .2
	check(lib.find(id).values[field] == initial, "detached draft")
	check(Actions.run(scope,"save",id,{confirmed=true,values=draft.values}) and Config.get(field) == initial
		and lib.active_key() == active and lib.find(id).values[field] == initial+.2, "inactive save leaves live values alone")
	check(not Actions.run(scope,"new",nil,{name="Night"}), "reject duplicate name")
	check(not Actions.run(scope,"delete",active,{confirmed=true}), "built-in delete refused")
	check(not Actions.run(scope,"rename",active,{name="Other"}), "built-in rename refused")
	local setter = vise.storage.set
	vise.storage.set = function(k,v)
		if k == scope .. "_presets" then return false end
		return setter(k,v)
	end
	check(not Actions.run(scope,"rename",id,{name="Lost"}) and lib.find(id).name == "Night"
		and world.storage[scope .. "_presets"][1].name == "Night", "write failure does not publish")
	vise.storage.set = setter
	check(Actions.run(scope,"rename",id,{name="Blue"}) and lib.find(id).name == "Blue", "stable ID after rename")
	if scope == "camera" then
		local before = Presets.persist_key()
		check(Actions.run(scope,"assign",id,{class="vehicle.suv"}) and Presets.persist_key() == before, "class-only assignment")
		check(Actions.run(scope,"force",id,{confirmed=true}) and Presets.override_key() == id,"explicit forced camera")
	else
		check(not Actions.run(scope,"assign",id,{class="vehicle.sedan"}),"picture cannot assign cameras")
	end
	Profile.save()
	check(not Actions.run(scope,"delete",id,{}), "deletion needs confirmation")
	check(Actions.run(scope,"delete",id,{confirmed=true}) and lib.find(id) == nil,"confirmed deletion")
	Profile.load()
	check(lib.find(id) == nil and not Presets.override_key() and Presets.class_key("vehicle.suv") == nil,"startup has no stale references")
	for i=1,10 do assert(Actions.run(scope,"new",nil,{name="Slot "..i})) end
	check(not Actions.run(scope,"new",nil,{name="Overflow"}) and lib.slots_full(),"ten independent slots")
end
Config.set("ui_layout","blueprint")
Config.set("ui_button_style","ps5")
Config.apply_snapshot({cam_fov=56})
check(Config.get("ui_layout")=="blueprint" and Config.get("ui_button_style")=="ps5","old startup profile preserves Studio settings")
