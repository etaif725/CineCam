start_driving()
Presets.reset_to_default()
local function selectRow(id)
	for _ = 1, 7 do
		local _, m = Menu.view()
		if m.rows[m.sel].id == id then return m.rows[m.sel] end
		press(0x28)
	end
	error("missing row: " .. id)
end

Menu.open("effects")
selectRow("nitro")
press(0x0D)
local _, nitro = Menu.view()
check(#nitro.rows == 6 and nitro.rows[5].label == "Edge streaks" and nitro.rows[6].label == "3D wind streaks",
	"both streak selectors sit directly on Nitro effects")
check(selectRow("nos_streak_style").value == "Classic", "existing boost keeps Classic by default")
press(0x25)
check(selectRow("nos_streak_style").value == "Off" and not Config.get("nos_streaks") and Config.get("nos_wind"),
	"left turns off only the edge streaks")
press(0x25)
check(selectRow("nos_streak_style").value == "Neon" and Config.get("nos_streaks"), "left wraps from Off to Neon")
Config.set("nos_wind", false)
check(selectRow("nos_wind_style").value == "Off", "previously disabled wind stays off")
press(0x0D)
check(selectRow("nos_wind_style").value == "Classic" and Config.get("nos_wind"), "select cycles wind to Classic in place")
selectRow("nos_wind_style")
press(0x27)
check(selectRow("nos_wind_style").value == "Pulse" and selectRow("nos_streak_style").value == "Neon",
	"Camera effects lets you mix both streak styles")
Menu.open("drift")
check(selectRow("drift_trails").value == "Off", "drift trails start off")
press(0x27)
check(selectRow("tire_smoke").value == "Off", "smoke starts off")
press(0x25)
check(Config.get("smoke_left_color") == "#FFFFFF" and Config.get("smoke_right_color") == "#FFFFFF",
	"smoke starts white on both sides")
selectRow("smoke_colors")
press(0x0D)
check(selectRow("smoke_mix").value == "60%", "the color mix starts at 60%")
press(0x27)
check(selectRow("smoke_mix").value == "65%", "the slider moves the mix")
selectRow("smoke_left")
press(0x0D)
selectRow("smoke_left_color")
press(0x27)
check(Config.get("smoke_left_color") == "#00E5FF" and Config.get("smoke_right_color") == "#FFFFFF",
	"the left color changes alone")
Menu.open("smoke_colors")
local left = selectRow("smoke_left")
check(left.value == "Cyan" and left.swatch == "#00E5FF", "the side row shows its color")
Menu.open("smoke_left")
local hex = selectRow("smoke_left_color_hex")
check(hex.value == "#00E5FF" and hex.swatch == "#00E5FF", "the hex row shows the same color chip")
Menu.close()
local styles = { nos_wind_style = "pulse", nos_streak_style = "neon", drift_trails = "neon", tire_smoke = "dense" }
local saved = Presets.save_new("Night run")
assert(saved)
local key = Presets.current().key
for id, expected in styles do
	assert(Config.get(id) == expected, id)
	Config.reset(id)
end
Presets.load()
assert(Presets.apply(key))
for id, expected in styles do
	check(Config.get(id) == expected, "user preset restores " .. id)
end
check(Config.get("smoke_left_color") == "#00E5FF" and math.abs(Config.get("smoke_mix") - .65) < 1e-6, "a preset change keeps the smoke colors")
Menu.open("smoke_colors")
selectRow("reset")
press(0x0D)
check(Config.get("smoke_left_color") == "#FFFFFF" and Config.get("smoke_mix") == .6, "reset brings back white smoke")
Menu.close()
