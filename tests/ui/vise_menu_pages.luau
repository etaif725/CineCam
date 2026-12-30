-- VISE Menu pages
start_driving()
Config.set("arrows_enabled", true)

check(world.menu_json ~= nil and string.find(world.menu_json, "CineCam: Camera", 1, true) ~= nil
	and string.find(world.menu_json, "cinecam.arrows", 1, true) ~= nil
	and string.find(world.menu_json, "cinecam.input", 1, true) ~= nil
	and string.find(world.menu_json, "CineCam: About", 1, true) ~= nil
	and string.find(world.menu_json, "HungryBamba", 1, true) ~= nil, "pages published to VISE Menu")
world.menu_cmd = '{"session":"s1","seq":1,"menu_id":"cinecam.arrows","item_id":"arrows_enabled","type":"toggle","value":false}'
tick(2)
check(Config.get("arrows_enabled") == false, "VISE Menu toggle turns the arrows off")
world.menu_cmd = '{"session":"s1","seq":2,"menu_id":"cinecam.arrows","item_id":"arrows_enabled","type":"toggle","value":true}'
tick(2)
local before = Config.get("show_distance")
world.menu_cmd = '{"session":"s1","seq":3,"menu_id":"cinecam.arrows","item_id":"show_distance.up","type":"action"}'
tick(30)
local expected = Config.format("show_distance")
check(Config.get("show_distance") > before and string.find(world.menu_json, "Appear within: " .. expected, 1, true) ~= nil,
	"VISE Menu '+' steps the value and the label shows " .. expected)
Config.set("units", "metric")
tick(30)
check(string.find(world.menu_json, "Appear within: " .. Config.format("show_distance"), 1, true) ~= nil
	and string.find(Config.format("show_distance"), " m", 1, true) ~= nil, "labels follow the units setting")
Config.set("units", "imperial")
Config.reset("show_distance")
tick(2)

Config.set("cam_fov", 62)
assert(Profile.save())
Config.set("cam_fov", 70)
world.menu_cmd = '{"session":"s1","seq":4,"menu_id":"cinecam.saved","item_id":"profile.load","type":"action"}'
tick(2)
local _, prompt = Menu.view()
check(prompt.confirm and prompt.confirm.sel == 2 and Config.get("cam_fov") == 70, "VISE Load waits for explicit confirmation")
press(0x25)
press(0x0D)
check(Config.get("cam_fov") == 62, "VISE Load restores the same profile as F2")
Menu.close()
world.menu_cmd = '{"session":"s1","seq":5,"menu_id":"cinecam.saved","item_id":"profile.clear","type":"action"}'
tick(2)
press(0x0D)
check(Profile.exists(), "VISE Clear defaults to No")
Menu.close()

if TEST_V3 then
	local Features = require("cinecam_features")
	local I18n = require("cinecam_i18n")
	local debugPage
	for _, page in require("menu_bridge").new()._shared do
		if page.id == "cinecam.debug" then debugPage = page end
	end
	assert(debugPage)
	local original = Features.status
	for _, lang in {"en","es"} do
		Config.set("ui_lang",lang)
		Features.status = function(key) return "active: " .. key end
		tick(20)
		local index = 3 -- Record, Stop and Send stay first.
		local function expect(id, label)
			index += 1
			local item = debugPage._items[index]
			assert(item.id == id and item.label == label and not item.on_action, id)
			assert(world.menu_json:find(label, 1, true), "not published: " .. label)
		end
		for _, group in require("cinecam_menu_pages").debug_groups do
			expect("group." .. group.id, "[" .. I18n.t(group.title) .. "]")
			for _, entry in group.readings do
				expect("live." .. entry[1], I18n.t("row." .. entry[2]) .. ": " .. Features.status(entry[1]))
			end
		end
		check(index == 40, lang .. " VISE publishes five read-only groups and 32 live readings")
	end
	Features.status = original
	Config.set("ui_lang","en")
end
