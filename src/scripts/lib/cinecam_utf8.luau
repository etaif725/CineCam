--!nonstrict
-- VISE's Luau has no utf8 library. Walk bytes the same way the UI kit does.

local Utf8 = {}

function Utf8.next_at(text: string, at: number): number?
	if at < 1 or at > #text then
		return nil
	end
	local b = string.byte(text, at)
	if b == nil then
		return nil
	end
	local extra = 0
	if b >= 0xF0 then
		extra = 3
	elseif b >= 0xE0 then
		extra = 2
	elseif b >= 0xC0 then
		extra = 1
	end
	return math.min(#text + 1, at + 1 + extra)
end

function Utf8.len(text: string): number
	local n, i = 0, 1
	while i <= #text do
		local stop = Utf8.next_at(text, i)
		if stop == nil then
			break
		end
		n += 1
		i = stop
	end
	return n
end

return Utf8
