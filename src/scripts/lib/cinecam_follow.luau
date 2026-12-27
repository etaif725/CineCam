-- One angular spring per rig. Radians, positive left. The translation anchor
-- always belongs to the current vehicle sample, never to this filter.
local Follow = {}

local function wrap(angle: number): number
	return (angle + math.pi) % (2 * math.pi) - math.pi
end

function Follow.reset(state, heading: number?)
	state.target, state.yaw, state.rate = heading, heading, 0
end

function Follow.step(state, heading: number, dt: number, stiffness: number): (number, number)
	if state.target == nil or dt <= 0 then
		Follow.reset(state, heading)
		return heading, 0
	end
	-- Exact critically damped step for a target that moves between samples.
	-- Treating it as stationary at the end of the frame adds a frame-time
	-- dependent lead, particularly noticeable on alternating short/long ticks.
	local x = wrap(state.yaw - state.target)
	local speed = wrap(heading - state.target) / dt
	local w = stiffness
	local e = math.exp(-w * dt)
	local n = (state.rate + speed + w * x) * dt
	state.rate = speed + (state.rate - speed - w * n) * e
	state.yaw = wrap(heading + (x + n) * e + 2 * speed * (e - 1) / w)
	state.target = heading
	return state.yaw, state.rate
end

return Follow
