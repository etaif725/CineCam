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
