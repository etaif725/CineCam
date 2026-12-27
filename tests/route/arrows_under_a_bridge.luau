-- Arrows: under a bridge
start_on_route()
local row

world.decks = { { -8, 100, 8, 140, world.ground_z + 4.5 } } -- underside about 3.5 m up
row = fresh_row()
local tops_ok, lowered = #row == 4, false
for _, f in row do
	tops_ok = tops_ok and f.top <= world.ground_z + 3.5 - 0.4 + 0.01
	lowered = lowered or f.bottom < world.ground_z + 2.55
end
check(tops_ok and lowered, string.format("the row drops to stay under the deck (top %.2f m)", (row[1] and row[1].top or 0) - world.ground_z))
world.decks = { { -8, 100, 8, 140, world.ground_z + 3.4 } } -- underside 2.4 m up: no room
row = fresh_row()
check(#row == 0 and string.find(Arrows.status(), "no room under the bridge", 1, true) ~= nil,
	"a deck too low to clear the cars hides the row: " .. Arrows.status())
world.decks = {}
fresh_row()
