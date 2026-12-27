-- Config validation
start_driving()

check(not Config.set("arrow_count", "lots"), "rejects a non-number")
Config.set("arrow_count", 99)
check(Config.get("arrow_count") == 4, "clamps to the maximum")
Config.set("arrow_count", 0)
check(Config.get("arrow_count") == 1, "clamps to the minimum")
Config.apply_snapshot({ chevron_count = 6 })
check(Config.get("arrow_count") == 3, "a save from before arrows came in pairs carries over (6 chevrons -> 3 arrows)")
Config.apply_snapshot({ chevron_count = 6, arrow_count = 1 })
check(Config.get("arrow_count") == 1, "and the arrow count wins when a save has both")
check(not Config.set("waypoint_color", "#12345"), "rejects a bad hex")
check(Config.set("waypoint_color", "a0b1c2") and Config.get("waypoint_color") == "#A0B1C2", "normalizes hex without #")
