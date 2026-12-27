-- Projection lock
start_driving()

tick(240)
local status = Raster.status()
check(string.find(status, "locked: rot deg, fov deg horiz", 1, true) ~= nil, "projection locks the mock's convention: " .. status)
