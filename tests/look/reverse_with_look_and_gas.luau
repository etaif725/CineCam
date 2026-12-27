-- Reverse yields to look, and gas restores chase
start_driving()

settle_chase()
-- Hold a look, then reverse. The chase camera stays, and the flip waits until look is home.
for _ = 1, 20 do
	mouse_look(4.5)
	world.look_lr = 1
	world.axes.RX = 1
	tick()
end
tick(8)
local held_look = yaw_off_car()
check(math.abs(held_look) > 70, string.format("look is held before reverse (%.0f deg)", held_look))
world.look_lr, world.axes.RX = 0, 0
for _ = 1, 120 do
	back_up(4)
	tick()
end
check(world.cam.rendering, "reverse keeps the chase camera even after a look")
settle_chase()
for i = 1, 150 do
	back_up(4)
	world.axes.RX = 1
	world.look_lr = 1
	mouse_look(3)
	tick()
end
world.axes.RX, world.look_lr = 0, 0
check(world.cam.rendering, "holding look while reversing keeps the chase camera")
-- Hidden camera swings 180 while reversing, with no look input. That is the game, not the player.
settle_chase()
for i = 1, 240 do
	back_up(4)
	world.gp_yaw = car_yaw_deg() + math.min(180, i * 3)
	tick()
end
check(world.cam.rendering, "a game reverse swing leaves the chase camera on screen")
world.gas = true
for i = 1, 90 do
	world.car.y += 6 / 60
	world.gp_yaw = car_yaw_deg() + math.max(0, 180 - i * 4)
	tick()
end
check(world.cam.rendering, "gas restores chase after a game reverse swing")
check(math.abs(yaw_off_car()) < 20, string.format("gas restores chase after a game reverse swing (%.0f deg)", yaw_off_car()))
world.gas = false
-- Look while reversing, then gas. The shot comes home without wrapping around.
settle_chase()
for _ = 1, 180 do
	back_up(4)
	tick()
end
world.axes.RX = 1
for _ = 1, 24 do
	back_up(4)
	mouse_look(3)
	tick()
end
world.axes.RX = 0
check(world.cam.rendering, "look while reversing stays on the chase camera")
world.gas = true
local worst_gas, prev_yaw = 0.0, world.cam.yaw
for _ = 1, 20 do
	world.car.y += 6 / 60
	tick()
	worst_gas = math.max(worst_gas, math.abs(((world.cam.yaw - prev_yaw + 180) % 360) - 180))
	prev_yaw = world.cam.yaw
end
for _ = 1, 70 do
	world.car.y += 6 / 60
	tick()
end
check(world.cam.rendering, "gas after looking in reverse brings the chase camera back")
world.gas = false
-- Gas while the car is still rolling backward starts the return.
settle_chase()
for _ = 1, 180 do
	back_up(4)
	tick()
end
check(world.cam.rendering and world.cam.y > world.car.y, "reverse is on the chase camera before gas")
world.gas = true
for _ = 1, 40 do
	back_up(2)
	tick()
end
check(world.cam.rendering, "gas starts the chase return even while still rolling back")
for _ = 1, 90 do
	world.car.y += 6 / 60
	tick()
end
check(math.abs(yaw_off_car()) < 20, string.format("then chase is restored (%.0f deg)", yaw_off_car()))
world.gas = false
-- Reverse look stays on the chase camera.
settle_chase()
for _ = 1, 240 do
	back_up(4)
	tick()
end
world.axes.RX = 1
world.look_lr = 1
for _ = 1, 24 do
	back_up(4)
	tick()
end
world.axes.RX, world.look_lr = 0, 0
check(world.cam.rendering, "a still hidden camera leaves reverse look on the chase camera")
world.axes.RX = 1
world.look_lr = 1
for _ = 1, 24 do
	back_up(4)
	mouse_look(3)
	tick()
end
world.axes.RX, world.look_lr = 0, 0
check(world.cam.rendering, "reverse look stays on the chase camera")
-- The hidden camera can stay on the reverse shot after gas. Chase look must not lock there.
settle_chase()
for i = 1, 240 do
	back_up(4)
	world.gp_yaw = car_yaw_deg() + math.min(180, i * 3)
	tick()
end
world.gas = true
for _ = 1, 120 do
	world.car.y += 6 / 60
	world.gp_yaw = car_yaw_deg() + 180
	tick()
end
check(world.cam.rendering, "gas brings chase back after reverse")
check(math.abs(yaw_off_car()) < 25, string.format("gas does not lock chase look on a hidden reverse camera (%.0f deg)", yaw_off_car()))
world.gas = false
world.gp_yaw = car_yaw_deg()
settle_chase()
