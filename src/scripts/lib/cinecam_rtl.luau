--!nonstrict
-- Visual order for Hebrew and Arabic-script UI text.
-- Word sheets store already-shaped sprites keyed by the logical word.
-- Letter fallback uses this so typed names still read in the right direction.

local Rtl = {}

local function codes(text: string): { number }
	local out = {}
	local i, n = 1, #text
	while i <= n do
		local b = string.byte(text, i)
		local code, extra = b, 0
		if b >= 0xF0 then
			code, extra = b - 0xF0, 3
		elseif b >= 0xE0 then
			code, extra = b - 0xE0, 2
		elseif b >= 0xC0 then
			code, extra = b - 0xC0, 1
		end
		for k = 1, extra do
			local c = string.byte(text, i + k) or 0x80
			code = code * 64 + (c - 0x80)
		end
		table.insert(out, code)
		i += 1 + extra
	end
	return out
end

local function utf8(code: number): string
	if code < 0x80 then
		return string.char(code)
	elseif code < 0x800 then
		return string.char(0xC0 + math.floor(code / 64), 0x80 + code % 64)
	elseif code < 0x10000 then
		return string.char(0xE0 + math.floor(code / 4096), 0x80 + math.floor(code / 64) % 64, 0x80 + code % 64)
	end
	return string.char(
		0xF0 + math.floor(code / 262144),
		0x80 + math.floor(code / 4096) % 64,
		0x80 + math.floor(code / 64) % 64,
		0x80 + code % 64
	)
end

-- Isolated, final, initial, medial presentation forms for joining letters.
local FORMS = {
	[0x0621] = { 0xFE80 },
	[0x0622] = { 0xFE81, 0xFE82 },
	[0x0623] = { 0xFE83, 0xFE84 },
	[0x0624] = { 0xFE85, 0xFE86 },
	[0x0625] = { 0xFE87, 0xFE88 },
	[0x0626] = { 0xFE89, 0xFE8A, 0xFE8B, 0xFE8C },
	[0x0627] = { 0xFE8D, 0xFE8E },
	[0x0628] = { 0xFE8F, 0xFE90, 0xFE91, 0xFE92 },
	[0x0629] = { 0xFE93, 0xFE94 },
	[0x062A] = { 0xFE95, 0xFE96, 0xFE97, 0xFE98 },
	[0x062B] = { 0xFE99, 0xFE9A, 0xFE9B, 0xFE9C },
	[0x062C] = { 0xFE9D, 0xFE9E, 0xFE9F, 0xFEA0 },
	[0x062D] = { 0xFEA1, 0xFEA2, 0xFEA3, 0xFEA4 },
	[0x062E] = { 0xFEA5, 0xFEA6, 0xFEA7, 0xFEA8 },
	[0x062F] = { 0xFEA9, 0xFEAA },
	[0x0630] = { 0xFEAB, 0xFEAC },
	[0x0631] = { 0xFEAD, 0xFEAE },
	[0x0632] = { 0xFEAF, 0xFEB0 },
	[0x0633] = { 0xFEB1, 0xFEB2, 0xFEB3, 0xFEB4 },
	[0x0634] = { 0xFEB5, 0xFEB6, 0xFEB7, 0xFEB8 },
	[0x0635] = { 0xFEB9, 0xFEBA, 0xFEBB, 0xFEBC },
	[0x0636] = { 0xFEBD, 0xFEBE, 0xFEBF, 0xFEC0 },
	[0x0637] = { 0xFEC1, 0xFEC2, 0xFEC3, 0xFEC4 },
	[0x0638] = { 0xFEC5, 0xFEC6, 0xFEC7, 0xFEC8 },
	[0x0639] = { 0xFEC9, 0xFECA, 0xFECB, 0xFECC },
	[0x063A] = { 0xFECD, 0xFECE, 0xFECF, 0xFED0 },
	[0x0641] = { 0xFED1, 0xFED2, 0xFED3, 0xFED4 },
	[0x0642] = { 0xFED5, 0xFED6, 0xFED7, 0xFED8 },
	[0x0643] = { 0xFED9, 0xFEDA, 0xFEDB, 0xFEDC },
	[0x0644] = { 0xFEDD, 0xFEDE, 0xFEDF, 0xFEE0 },
	[0x0645] = { 0xFEE1, 0xFEE2, 0xFEE3, 0xFEE4 },
	[0x0646] = { 0xFEE5, 0xFEE6, 0xFEE7, 0xFEE8 },
	[0x0647] = { 0xFEE9, 0xFEEA, 0xFEEB, 0xFEEC },
	[0x0648] = { 0xFEED, 0xFEEE },
	[0x0649] = { 0xFEEF, 0xFEF0 },
	[0x064A] = { 0xFEF1, 0xFEF2, 0xFEF3, 0xFEF4 },
	[0x067E] = { 0xFB56, 0xFB57, 0xFB58, 0xFB59 },
	[0x0686] = { 0xFB7A, 0xFB7B, 0xFB7C, 0xFB7D },
	[0x0698] = { 0xFB8A, 0xFB8B },
	[0x06A9] = { 0xFB8E, 0xFB8F, 0xFB90, 0xFB91 },
	[0x06AF] = { 0xFB92, 0xFB93, 0xFB94, 0xFB95 },
	[0x06BA] = { 0xFB9E, 0xFB9F },
	[0x06BE] = { 0xFBAA, 0xFBAB, 0xFBAC, 0xFBAD },
	[0x06C1] = { 0xFBA6, 0xFBA7, 0xFBA8, 0xFBA9 },
	[0x06CC] = { 0xFBFC, 0xFBFD, 0xFBFE, 0xFBFF },
	[0x06D2] = { 0xFBAE, 0xFBAF },
	[0x0679] = { 0xFB66, 0xFB67, 0xFB68, 0xFB69 },
	[0x0688] = { 0xFB88, 0xFB89 },
	[0x0691] = { 0xFB8C, 0xFB8D },
}

local function joins_left(code: number): boolean
	local forms = FORMS[code]
	return forms ~= nil and #forms == 4
end

local function joins_right(code: number): boolean
	return FORMS[code] ~= nil
end

local function rtl_letter(code: number): boolean
	return (code >= 0x0590 and code <= 0x08FF) or (code >= 0xFB1D and code <= 0xFDFF) or (code >= 0xFE70 and code <= 0xFEFF)
end

local function ltr_letter(code: number): boolean
	return (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122)
end

function Rtl.shape(text: string): string
	local src = codes(text)
	local out = {}
	for i, code in src do
		local forms = FORMS[code]
		if not forms then
			table.insert(out, code)
		else
			local prev, next_ = src[i - 1], src[i + 1]
			local link_prev = prev ~= nil and joins_left(prev)
			local link_next = next_ ~= nil and joins_right(next_)
			if #forms == 1 then
				table.insert(out, forms[1])
			elseif #forms == 2 then
				table.insert(out, if link_prev then forms[2] else forms[1])
			elseif link_prev and link_next then
				table.insert(out, forms[4])
			elseif link_prev then
				table.insert(out, forms[2])
			elseif link_next then
				table.insert(out, forms[3])
			else
				table.insert(out, forms[1])
			end
		end
	end
	local chars = {}
	for _, code in out do
		table.insert(chars, utf8(code))
	end
	return table.concat(chars)
end

function Rtl.visual(text: string): string
	local shaped = Rtl.shape(text)
	local src = codes(shaped)
	local runs = {}
	for _, code in src do
		local kind = if rtl_letter(code) then "rtl" elseif ltr_letter(code) then "ltr" else "neutral"
		local last = runs[#runs]
		if last and (last.kind == kind or kind == "neutral" or last.kind == "neutral") then
			if last.kind == "neutral" then last.kind = kind end
			table.insert(last.codes, code)
		else
			table.insert(runs, { kind = kind, codes = { code } })
		end
	end
	local chars = {}
	for i = #runs, 1, -1 do
		local run = runs[i]
		if run.kind == "rtl" then
			for j = #run.codes, 1, -1 do
				table.insert(chars, utf8(run.codes[j]))
			end
		else
			for _, code in run.codes do
				table.insert(chars, utf8(code))
			end
		end
	end
	return table.concat(chars)
end

local function token_kind(token: string): string
	if token:match("^%s*$") then
		return "neutral"
	end
	local rtl, ltr = false, false
	for _, code in codes(token) do
		if rtl_letter(code) then
			rtl = true
		elseif ltr_letter(code) then
			ltr = true
		end
	end
	if rtl then
		return "rtl"
	elseif ltr then
		return "ltr"
	end
	return "neutral"
end

-- Reorder words for a left-to-right draw of an RTL sentence. Each word stays
-- in logical order so the word sheets still match.
function Rtl.order(text: string): string
	local parts = {}
	for gap, word in string.gmatch(text, "(%s*)(%S*)") do
		if gap ~= "" then
			table.insert(parts, gap)
		end
		if word ~= "" then
			table.insert(parts, word)
		end
	end
	local rev = {}
	for i = #parts, 1, -1 do
		table.insert(rev, parts[i])
	end
	local i = 1
	while i <= #rev do
		if token_kind(rev[i]) == "ltr" then
			local j = i
			while j < #rev do
				local nextKind = token_kind(rev[j + 1])
				if nextKind == "ltr" then
					j += 1
				elseif nextKind == "neutral" and j + 1 < #rev and token_kind(rev[j + 2]) == "ltr" then
					j += 2
				else
					break
				end
			end
			local a, b = i, j
			while a < b do
				rev[a], rev[b] = rev[b], rev[a]
				a += 1
				b -= 1
			end
			i = j + 1
		else
			i += 1
		end
	end
	return table.concat(rev)
end

return Rtl
