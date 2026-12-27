-- Arrows: the camera does not move them
start_on_route()
local row = fresh_row()

local before = {}
for _, f in row do
	before[f.h] = { x = f.o.x, y = f.o.y, z = f.o.z, moves = f.o.moves }
end
for i = 1, 120 do
	world.axes.RX = if i < 60 then 1 else -1 -- swing the camera around the car and back
	tick()
end
world.axes.RX = 0
world.cam.fov = 90
tick(60)
local still = true
for h, b in before do
	local o = obj(h)
	still = still and o ~= nil and o.moves == b.moves and o.x == b.x and o.y == b.y and o.z == b.z
end
check(still, "looking around never moves or re-places a chevron")
