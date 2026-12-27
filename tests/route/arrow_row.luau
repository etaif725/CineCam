-- Arrows: a row across the far side of the turn, above the cars
start_on_route()

local row = fresh_row()
local mx, my = row_mean(row)
check(#row == 4 and math.abs(my - 124) < 0.1, string.format("the row stands across the far side of the corner (y %.1f, corner at 120), %d chevrons", my, #row))
check(math.abs(mx - 1.0) < 0.1, string.format("its middle sits on the approach line, a little to the outside of the turn (x %.2f)", mx))
-- The model's tip is 1.1 m long: an arrow's two chevrons sit 0.6 m apart, arrows 2.1 m apart.
local side_by_side, pointing, facing, above = true, true, true, true
for i, f in row do
	side_by_side = side_by_side and math.abs(f.y - 124) < 0.05 and gap_ok(row, i, -1)
	pointing = pointing and f.tx < -0.99 -- a left turn: the tips point west
	facing = facing and f.fy < -0.99 -- the faces look back down the approach, at the car
	above = above and math.abs(f.bottom - world.ground_z - 2.6) < 0.05 and math.abs(f.bottom - row[1].bottom) < 1e-3
end
check(side_by_side, "two arrows of two nested chevrons each, side by side, right to left into a left turn")
check(pointing and facing, "tips point into the turn, faces look at the arriving car")
check(above, string.format("the row is level, above car roofs (bottom %.2f m over the road)", (row[1] and row[1].bottom or 0) - world.ground_z))

local right_row = fresh_row(true)
local rmx, rmy = row_mean(right_row)
local mirrored = #right_row == 4 and math.abs(rmy - 124) < 0.1 and math.abs(rmx + 1.0) < 0.1
for i, f in right_row do
	mirrored = mirrored and f.tx > 0.99 and f.fy < -0.99 and gap_ok(right_row, i, 1)
end
check(mirrored, string.format("a right turn mirrors it: left to right, tips east, middle to the outside (x %.2f)", rmx))

for _, n in { 1, 3, 4 } do
	Config.set("arrow_count", n)
	local r = fresh_row()
	local rx = row_mean(r)
	local ok = #r == n * 2 and math.abs(rx - 1.0) < 0.05
	for i = 1, #r do
		ok = ok and gap_ok(r, i, -1)
	end
	check(ok, string.format("Arrows %d: %d chevrons in %d pairs, centred the same way (x %.2f)", n, #r, n, rx))
end
Config.reset("arrow_count")
row = fresh_row()
