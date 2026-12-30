-- Picture controls
start_driving()

local Picture = require("cinecam_picture")

local sat = vise.joaat("postfx_desaturation")
local exposure = vise.joaat("postfx_exposure")
local contrast = vise.joaat("postfx_contrast_amount")
local filter = vise.joaat("color_temperature_target")
local tint = vise.joaat("color_temperature_tint")
local grade_on = vise.joaat("postfx_color_grading_enabled")
local grade_r = vise.joaat("postfx_color_grading_global_gain_r")
local grade_g = vise.joaat("postfx_color_grading_global_gain_g")
local grade_b = vise.joaat("postfx_color_grading_global_gain_b")
local alt_on = vise.joaat("postfx_color_grading_alt_enabled")
local alt_b = vise.joaat("postfx_color_grading_alt_global_gain_b")
local vignette = vise.joaat("postfx_vignette_intensity")
local blur = vise.joaat("postfx_motionblur_strength_scale")
world.timecycle[sat] = 0.70
world.timecycle[exposure] = 0.00
world.timecycle[contrast] = 1.00
world.timecycle[filter] = 0.20
world.timecycle[tint] = 0.10
world.timecycle[grade_on] = 0.00
world.timecycle[grade_r] = 0.80
world.timecycle[grade_g] = 1.00
world.timecycle[grade_b] = 1.00
world.timecycle[alt_on] = 0.00
world.timecycle[alt_b] = 1.00
world.timecycle[blur] = 1.00

local function held(id)
	return world.timecycle_hold[id]
end

local looks = require("cinecam_picture_presets")
if TEST_V3 then
	tick(40)
	check(Config.get("picture_enabled") == false and held(exposure) == nil and held(grade_on) == nil,
		"V3 startup keeps Original and holds no picture channels")
	assert(looks.apply("b:original"))
end
tick(4)
check(Config.get("picture_enabled") == false and Config.get("picture_temp") == 6500 and Config.get("picture_sat") == 1
	and Config.get("picture_exposure") == 0 and Config.get("picture_contrast") == 1, "Original uses the neutral game values")
check(held(exposure) == nil and held(filter) == nil and held(grade_on) == nil and Picture.status() == "off", "off holds no timecycle override")

Menu.open("home")
tick(2)
check(draws.strings["Picture"] == true, "Home links to Picture")
Menu.open("picture")
tick(2)
check(draws.strings["Picture controls"] and draws.strings["Preset"] and draws.strings["Show original"]
	and draws.strings["Color & light"], "Picture keeps look comparison and the color editor together")
for _ = 1, 3 do press(0x28) end
press(0x0D)
check(draws.strings["Color temperature"], "the color editor exposes grading controls")
check(draws.strings["6500 K Natural"] == true, "Natural temperature shows the lamp value")
if TEST_V3 then
	local fields = { "picture_tint", "picture_shadows", "picture_highlights", "picture_hdr" }
	for _, layout in Config.schema("ui_layout").options do
		Config.set("ui_layout", layout)
		Menu.open("grading")
		tick(2)
		for _ = 1, 4 do press(0x28) end
		for _, key in fields do
			local _, view = Menu.view()
			assert(view.rows[view.sel].id == key)
			press(0x27)
			check(Config.get(key) == 0.05, layout .. " adjusts " .. key)
			press(0x25)
			press(0x28)
		end
		check(draws.strings["Filmmaker Mode"], layout .. " reaches Filmmaker")
		press(0x28)
		check(draws.strings["Reset picture"], layout .. " reaches Reset")
	end
	Menu.close()
	for i, key in fields do
		world.menu_cmd = string.format('{"session":"grade","seq":%d,"menu_id":"cinecam.picture","item_id":"%s.up","type":"action"}', i, key)
		tick(2)
		check(Config.get(key) == 0.05, "VISE steps " .. key)
		Config.reset(key)
	end
else
	check(draws.strings["Filmmaker Mode"], "Filmmaker remains reachable")
	check(draws.strings["Reset picture"], "Picture reset stays with the sliders")
end
check(string.find(world.menu_json, "cinecam.picture", 1, true) ~= nil
	and string.find(world.menu_json, "CineCam: Picture", 1, true) ~= nil, "VISE Menu publishes the Picture page")

Config.set("picture_enabled", true)
if TEST_V3 then
	tick(2)
	check(next(world.timecycle_hold) == nil, "an enabled but neutral look holds nothing")
end
Config.set("picture_exposure", 0.4)
Config.set("picture_temp", 3200)
Config.set("picture_sat", 1.2)
Config.set("picture_contrast", 1.1)
tick(4)
check(math.abs((held(exposure) or -99) - 0.4) < 0.001, "exposure adds to the game value")
local warm = Picture.gains(3200)
check(warm[1] > 1.2 and warm[3] < 0.6, "a warm lamp raises red and lowers blue")
check(math.abs(0.2126 * warm[1] + 0.7152 * warm[2] + 0.0722 * warm[3] - 1) < 0.001, "temperature keeps white at the same brightness")
check(held(grade_on) == 1 and held(alt_on) == 1, "a lamp away from Natural turns both color grades on")
check(math.abs((held(grade_r) or -99) - 0.80 * warm[1]) < 0.001 and math.abs((held(grade_b) or -99) - warm[3]) < 0.001,
	"the lamp gain multiplies the game's own color grade")
check(math.abs((held(alt_b) or -99) - warm[3]) < 0.001, "the alt grade gets the same blue gain")
check(held(filter) == nil, "a warm lamp leaves the game color filter alone")
check(math.abs((held(sat) or -99) - 0.84) < 0.001, "saturation scales the game color")
check(math.abs((held(contrast) or -99) - 1.10) < 0.001, "contrast scales the game contrast")
check(Config.format("picture_temp") == "3200 K Warm", "warm temperature shows the lamp name")

Config.set("picture_temp", 9000)
tick(2)
check((held(grade_b) or 0) > 1.1 and (held(grade_r) or 9) < 0.80 and Config.format("picture_temp") == "9000 K Cold",
	"a cold lamp raises blue and lowers red")
check((held(filter) or 99) < 0.20, "a cold lamp fades the game's yellow filter")

Config.set("picture_temp", 5400)
tick(2)
check((held(grade_b) or 9) < 1 and (held(grade_b) or 0) > warm[3] and Config.format("picture_temp") == "5400 K",
	"an in-between lamp warms less than a 3200 K lamp")

Config.set("picture_temp", 6500)
tick(2)
check(held(filter) == nil and held(grade_on) == nil and held(grade_b) == nil and held(alt_on) == nil,
	"Natural gives the game colors back")

Config.set("picture_temp", 3200)
Config.set("picture_compare", true)
tick(2)
check(held(exposure) == nil and held(grade_b) == nil and held(grade_on) == nil and Picture.status() == "comparing original",
	"Show original gives the game picture back and keeps the sliders")
check(Config.get("picture_exposure") == 0.4, "compare does not wipe the saved exposure")

Config.set("picture_compare", false)
tick(2)
check(math.abs((held(exposure) or -99) - 0.4) < 0.001 and held(grade_b) ~= nil, "leaving compare puts the picture back")

world.timecycle[exposure] = 0.25
tick(40)
check(math.abs((held(exposure) or -99) - 0.65) < 0.001, "the override follows a later game exposure")

world.timecycle_hold[grade_b] = nil
tick(200)
check(held(grade_b) ~= nil, "an override lost to a reload is sent again")

Config.set("picture_filmmaker", true)
Config.set("picture_temp", 6500)
tick(2)
check(held(filter) == 0 and held(tint) == 0 and held(blur) == 0 and held(vignette) == 0 and held(grade_on) == nil,
	"Filmmaker Mode clears the yellow filter, motion blur and vignette")

Config.set("picture_enabled", false)
tick(2)
check(held(exposure) == nil and held(contrast) == nil and held(filter) == nil and held(blur) == nil,
	"turning picture off clears every override")

Config.set("picture_enabled", true)
tick(2)
looks.reset_original()
tick(2)
if TEST_V3 then
	check(Config.get("picture_enabled") == false and held(exposure) == nil, "reset restores Original")
	local sr = vise.joaat("postfx_color_grading_shadows_gain_r")
	local sb = vise.joaat("postfx_color_grading_shadows_gain_b")
	local hr = vise.joaat("postfx_color_grading_highlights_gain_r")
	local hb = vise.joaat("postfx_color_grading_highlights_gain_b")
	local low = vise.joaat("postfx_exposure_lowlights_percent")
	local high = vise.joaat("postfx_exposure_highlights_percent")
	local pivot = vise.joaat("postfx_contrast_pivot")
	world.timecycle[low], world.timecycle[high], world.timecycle[pivot] = 0.2, 0.2, 0.18
	Config.set("picture_enabled", true)
	Config.set("picture_temp", 6500)
	Config.set("picture_sat", 1)
	Config.set("picture_exposure", 0)
	Config.set("picture_contrast", 1)
	Config.set("picture_hdr", 1)
	tick()
	check(held(grade_r) == nil and held(grade_on) == 1 and held(sr) > 1 and held(hr) < 1
		and held(low) < 0.2 and held(high) < 0.2 and held(pivot) < 0.18, "HDR look works at neutral Kelvin")
	local sets = world.timecycle_sets
	tick(20)
	check(world.timecycle_sets == sets, "stable frames do not rewrite the grade")
	assert(looks.apply("b:the_one"))
	tick()
	check(held(tint) < 0 and held(grade_b) == nil and held(contrast) > 1.2 and held(sat) < 0.70
		and not held(pivot) and not held(low) and not held(high),
		"The One holds a green Matrix tint without a cold blue grade")
	assert(looks.apply("b:saturday_hue"))
	tick()
	check(held(sat) > 1.3 and held(grade_r) > 0.8, "Saturday Hue boosts saturation and warmth")
	assert(looks.apply("b:quarter_mile"))
	tick()
	check(held(sr) < held(sb) and held(hr) > held(hb), "Quarter Mile splits teal shadows from amber highlights")
	world.timecycle[sb] = 0/0
	tick(70)
	local logs = 0
	for _, line in world.logs do
		if line:find("postfx_color_grading_shadows_gain_b", 1, true) then logs += 1 end
	end
	check(held(sr) == nil and held(sb) == nil and held(hr) ~= nil and logs == 1,
		"a missing blue channel releases the RGB band and logs once")
	world.timecycle[sb] = 1
	assert(looks.apply("b:cape_hour"))
	tick()
	check(held(sr) < held(sb) and held(hr) > held(hb) and held(sat) > 1.1, "Cape Hour recovers split color")
	assert(looks.apply("b:neon_after_dark"))
	tick()
	check(held(tint) > 0.1 and held(sr) < held(sb) and held(grade_b) > 1, "Neon After Dark mixes cool shadows and magenta")
	Config.set("picture_compare", true)
	tick()
	check(next(world.timecycle_hold) == nil, "compare clears every extended grade channel")
	Config.set("picture_compare", false)
	tick()
	check(held(sr) ~= nil and held(low) ~= nil, "leaving compare restores split and HDR")
	world.cutscene = true
	tick(2)
	check(next(world.timecycle_hold) == nil, "cutscenes clear the extended grade")
	world.cutscene = false
	tick(60)
	assert(looks.apply("b:original"))
	tick()
	check(next(world.timecycle_hold) == nil, "Original clears the entire V3 grade")
else
	check(Config.get("picture_enabled") == false and Config.get("picture_exposure") == 0 and held(exposure) == nil,
		"reset restores the original picture in one step")
end

Config.set("picture_enabled", true)
Config.set("picture_contrast", 1.25)
Config.set("picture_temp", 3200)
tick(2)
check(held(contrast) ~= nil and held(grade_b) ~= nil, "contrast and temperature are held before the script unloads")

Menu.close()
tick(2)
press(0x23)
tick(4)
check(Config.get("picture_enabled") == false and held(grade_b) == nil and held(contrast) == nil,
	"End turns picture controls off and gives the game picture back")
press(0x23)
tick(4)
check(Config.get("picture_enabled") == true and Config.get("picture_temp") == 3200 and held(grade_b) ~= nil,
	"End turns the same picture sliders back on")
world.pads.SHARE = true
tick()
world.pads.SHARE = nil
tick(4)
check(Config.get("picture_enabled") == true, "the pad Share button does not switch picture controls")
Menu.open("picture")
tick(2)
press(0x23)
tick(2)
check(Config.get("picture_enabled") == true, "End does nothing while the CineCam menu is open")
Menu.close()
tick(2)

if TEST_V3 then
	assert(looks.apply("b:quarter_mile"))
	tick(2)
	check(held(tint) ~= nil, "extended grade active before unload")
end
unload_fn("removed")
check(next(world.timecycle_hold) == nil, "unload leaves no orphaned holds")
check(held(contrast) == nil and held(exposure) == nil and held(grade_b) == nil and held(grade_on) == nil,
	"removing the script gives the picture back to the game")
