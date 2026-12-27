-- Arrows: snapped to the road node
start_on_route()
local row = fresh_row()
local mx = row_mean(row)

local mx_plain = mx
world.node_shift = { 1.2, 0 }
row = fresh_row()
mx = row_mean(row)
check(math.abs(mx - mx_plain - 1.2) < 0.1, string.format("a node 1.2 m off the corner moves the row onto the road (x %.2f -> %.2f)", mx_plain, mx))
world.node_shift = { 30, 0 }
row = fresh_row()
mx = row_mean(row)
check(math.abs(mx - mx_plain) < 0.1, string.format("a node 30 m away is not trusted (x %.2f)", mx))
world.node_shift = { 0, 0 }
