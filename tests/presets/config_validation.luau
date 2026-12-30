-- Config validation
start_driving()

check(Config.format("corner_strength") == (if TEST_V3 then "Off" else "65%")
	and Config.get("brake_fov") == TEST_V3, "corner and braking defaults")
Config.set("corner_strength", -1)
check(Config.get("corner_strength") == 0 and Config.format("corner_strength") == "Off", "zero disables corner anticipation")
Config.set("corner_strength", 2)
check(Config.get("corner_strength") == 1, "corner strength caps at 100%")
check(Config.get("drive_profile") == (if TEST_V3 then "hurry" else "sloth")
	and Config.get("drive_arrival") == true, "default drive profile and arrival")
check(not Config.set("drive_profile", "Mad Max") and not Config.set("drive_arrival", "true"), "drive preferences require valid types and IDs")
for _, id in { "sloth", "chill", "standard", "hurry", "mad_max" } do
	check(Config.validate("drive_profile", id) == id, "accepted speed profile: " .. id)
end

check(not Config.set("arrow_count", "lots"), "rejects a non-number")
Config.set("arrow_count", 99)
check(Config.get("arrow_count") == 4, "clamps to the maximum")
Config.set("arrow_count", 0)
check(Config.get("arrow_count") == 1, "clamps to the minimum")
Config.apply_snapshot({ chevron_count = 6 })
check(Config.get("arrow_count") == 3, "a save from before arrows came in pairs carries over (6 chevrons -> 3 arrows)")
Config.apply_snapshot({ chevron_count = 6, arrow_count = 1 })
check(Config.get("arrow_count") == 1, "and the arrow count wins when a save has both")
check(Config.get("picture_enabled") == false and Config.get("picture_temp") == 6500
	and Config.get("picture_filmmaker") == false
	and Config.get("picture_key").code == 0x23
	and Config.format("picture_temp") == "6500 K Natural"
	and Config.format("picture_exposure") == "+0.0 EV", "Picture startup values")
if TEST_V3 then
	check(Config.validate("picture_sat", 5) == 3 and Config.validate("picture_contrast", 5) == 2.5
		and Config.validate("picture_exposure", -8) == -3.5, "extended V3 grade limits")
	for _, key in {"picture_tint", "picture_shadows", "picture_highlights", "picture_hdr"} do
		check(Config.get(key) == 0 and Config.validate(key, -2) == (if key == "picture_hdr" then 0 else -1)
			and Config.validate(key, 2) == 1 and Config.format(key, Config.stepped(key, 0, 1)) == "5%",
			"neutral default, bounds and step: " .. key)
	end
end
check(Config.set("picture_key", { kind = "pad", name = "SHARE" }) == false, "the picture key rejects a pad bind")
Config.reset("picture_key")
Config.set("picture_exposure", 9)
check(Config.get("picture_exposure") == (if TEST_V3 then 3 else 1.5), "positive exposure cap")
Config.set("picture_sat", -1)
check(Config.get("picture_sat") == 0, "saturation can reach black and white")
check(not Config.set("picture_temp", "warm"), "rejects a non-number temperature")
Config.set("picture_temp", 2000)
check(Config.get("picture_temp") == 2700, "temperature caps at a warm lamp")
Config.set("picture_temp", 12000)
check(Config.get("picture_temp") == 10000, "temperature caps at a cold lamp")
Config.apply_snapshot({ picture_temp = 0.2 })
check(Config.get("picture_temp") == 5740, "an old tint temperature maps onto lamp Kelvin")
Config.reset("picture_temp")
Config.reset("picture_sat")
Config.reset("picture_exposure")
check(not Config.set("waypoint_color", "#12345"), "rejects a bad hex")
check(Config.set("waypoint_color", "a0b1c2") and Config.get("waypoint_color") == "#A0B1C2", "normalizes hex without #")
