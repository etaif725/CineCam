-- Close approach (near-plane clipping)
start_driving()

for _ = 1, 140 do
	world.car.y += 0.6
	tick()
	if draws.nan > 0 or draws.minx < 0 or draws.maxy > VH then
		break
	end
end
check(draws.nan == 0 and (draws.rects == 0 or (draws.minx >= 0 and draws.maxx <= VW)), "driving through the turn stays clean")
