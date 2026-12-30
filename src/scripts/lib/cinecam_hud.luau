--!nonstrict
-- CineCam draw bridge. The F2 menu and toast use the VISE overlay when that HUD is live.
-- Frame generation puts VISE 0.9.8 in frame-gen safe mode, which skips the DX12
-- overlay, so on_hud never runs. In that case this module draws the same menu with the
-- VISE 0.9.8 UI kit (ui_kit_draw), which paints with the game's script sprites on the tick.

local Hud = {}

local I18n = require("cinecam_i18n")
local Rtl = require("cinecam_rtl")
local Utf8 = require("cinecam_utf8")
local Glyphs = require("cinecam_glyphs")
local Advances = require("cinecam_font_metrics")
local WORD_LANGS = {
	en = true, es = true, ru = true, uk = true, fr = true, de = true, pt = true,
	he = true, ar = true, fa = true, ur = true, ja = true, ko = true, zh = true,
}
local SCRIPT_LANGS = { he = true, ar = true, fa = true, ur = true, ja = true, ko = true, zh = true }
local WORDS: { [string]: any } = {}
local SCRIPT_GLYPHS: { [string]: any } = {}
-- Language sheets are 2048 px pictures. VISE keeps each one until it is
-- released, and a failed load stays failed, so the previous language has to
-- give its sheets back before the next one can draw.
local sheet_pics: { [string]: any } = {}
local sheet_warned: { [string]: boolean } = {}
local sheet_lang = ""
local sheet_step_error = ""

local function forget(name: string)
	if type(package) == "table" and type(package.loaded) == "table" then
		package.loaded[name] = nil
	end
end

local function release_sheets()
	local ui = vise and vise.gameui
	for path, pic in sheet_pics do
		if type(pic) == "table" and pic.key and ui and ui.picture_release then
			pcall(ui.picture_release, pic.key)
		end
		sheet_pics[path] = nil
	end
	table.clear(sheet_warned)
end

function Hud.release_sheets()
	release_sheets()
	sheet_lang = ""
end

local function drop_other_langs(keep: string)
	if sheet_lang ~= "" and sheet_lang ~= keep then
		release_sheets()
	end
	sheet_lang = keep
	for code, cuts in WORDS do
		if code ~= keep then
			if type(cuts) == "table" then
				for _, cut in cuts do
					if type(cut) == "table" and type(cut.parts) == "table" then
						for _, part in cut.parts do
							forget(part)
						end
					end
				end
			end
			WORDS[code] = nil
			forget("cinecam_words_" .. code)
		end
	end
	for code in SCRIPT_GLYPHS do
		if code ~= keep then
			SCRIPT_GLYPHS[code] = nil
			forget("cinecam_glyphs_" .. code)
		end
	end
end

local function words_of(code: string): any
	if not WORD_LANGS[code] then
		code = "en"
	end
	drop_other_langs(code)
	local held = WORDS[code]
	if held == nil then
		local ok, loaded = pcall(require, "cinecam_words_" .. code)
		if not ok or type(loaded) ~= "table" then
			vise.log("cinecam: word sheet for " .. code .. " failed to load")
			if code ~= "en" then
				local ok_en, english = pcall(require, "cinecam_words_en")
				held = if ok_en and type(english) == "table" then english else {}
				WORDS[code] = held
				return held
			end
			WORDS[code] = {}
			return WORDS[code]
		end
		held = loaded
		WORDS[code] = held
	end
	return held
end

local function script_glyphs(code: string): any
	if not SCRIPT_LANGS[code] then
		return Glyphs
	end
	drop_other_langs(code)
	local held = SCRIPT_GLYPHS[code]
	if held == nil then
		local ok, loaded = pcall(require, "cinecam_glyphs_" .. code)
		if not ok or type(loaded) ~= "table" then
			vise.log("cinecam: glyph sheet for " .. code .. " failed to load")
			return Glyphs
		end
		held = loaded
		SCRIPT_GLYPHS[code] = held
	end
	return held
end

local function sheet_art(path: string): any
	local held = sheet_pics[path]
	if held ~= nil then
		return held
	end
	local ui = vise and vise.gameui
	if type(ui) ~= "table" or type(ui.picture_load) ~= "function" then
		return nil
	end
	local tex = "cinecam_sheet_" .. string.gsub(path, "[^%w]", "_")
	local ok, key = pcall(ui.picture_load, path, tex)
	if not ok or type(key) ~= "string" then
		if not sheet_warned[path] then
			sheet_warned[path] = true
			vise.log("cinecam: sheet picture " .. path .. " failed to load")
		end
		return nil
	end
	local pic = { key = key, name = tex }
	sheet_pics[path] = pic
	return pic
end

local SCREEN = "GRAPHICS::GET_ACTUAL_SCREEN_RESOLUTION"
local SCREEN_HASH = "0xB7AE79EB148BBA50"

local overlay_logged = false
local kit_logged = false
local fail_logged = false
local kit: any = nil
local kit_tried = false
local using_kit = false
local sheet_menu = false
local screen_w, screen_h = 1920, 1080
local screen_w_buf, screen_h_buf = buffer.create(8), buffer.create(8)
local skipped = false
local clock = 0.0
local ticks = 0
local overlay_tick = -1
-- Overlay probe waits 2 s after the first tick. Wait a little longer before
-- treating a claimed overlay as dead, so a late HUD still wins.
local OVERLAY_GRACE = 180
local OVERLAY_STALE = 5

local function ncall(name: string, hash: string, sig: string, ...): (boolean, ...any)
	local native = vise.native
	if native == nil or native.call == nil then
		return false
	end
	-- 1.0.2.1 names can fail to resolve at run time. VISE's own kit calls by hash.
	local ok, a, b, c = pcall(native.call, hash, sig, ...)
	if ok then
		return true, a, b, c
	end
	return pcall(native.call, name, sig, ...)
end

local function overlay_claimed(): boolean
	local ui = vise.ui
	if ui == nil then
		return false
	end
	if ui.available ~= nil then
		local ok, on = pcall(ui.available)
		return ok and on == true
	end
	return ui.draw_rect ~= nil
end

function Hud.note_overlay()
	overlay_tick = ticks
end

function Hud.overlay_available(startupGrace: number?): boolean
	if not overlay_claimed() then
		if not overlay_logged then
			overlay_logged = true
			vise.log("cinecam: VISE overlay is unavailable")
		end
		return false
	end
	if overlay_tick >= 0 and ticks - overlay_tick <= OVERLAY_STALE then
		return true
	end
	if overlay_tick < 0 and ticks < (startupGrace or OVERLAY_GRACE) then
		return true
	end
	return false
end

function Hud.overlay(): boolean
	if sheet_menu then return false end
	-- VISE 0.9.8 accepts the TTF but omits Cyrillic from its custom atlas.
	-- Decide before the tick/HUD split, even on the first frame after a
	-- reload. Unlike font exhaustion this fallback ends on language change.
	local lang = I18n.lang()
	if I18n.sheet(lang) and kit and kit.picture and kit.image
		and vise.gameui and vise.gameui.picture_load and vise.native.available() then
		return false
	end
	return Hud.overlay_available()
end

function Hud.use_sheet_menu()
	if sheet_menu or not kit then return end
	sheet_menu = true
	vise.log("cinecam: no overlay fonts ready, using scaled menu text sheets")
end

function Hud.sprites(): boolean
	return not Hud.overlay()
end

-- Includes sprites already submitted by parking and other kit users this frame.
Hud.SPRITE_LIMIT = 360
function Hud.sprite_count(): number
	return if using_kit and kit and kit.count then kit.count() else 0
end

-- Load the kit while this script is still loading, so Draw.hook_overlay can
-- register its HUD callback. A later require cannot add that callback.
local function load_kit(): any
	if kit_tried then
		return kit
	end
	kit_tried = true
	local ok, Draw = pcall(require, "ui_kit_draw")
	if ok and type(Draw) == "table" and Draw.begin_frame ~= nil and Draw.rect ~= nil and Draw.text ~= nil then
		kit = Draw
	else
		kit = nil
		if not ok then
			vise.log("cinecam: VISE UI kit failed to load (" .. tostring(Draw) .. ")")
		end
	end
	return kit
end

load_kit()

local function ui_scale(): number
	return 1080 / math.max(screen_h, 1)
end

local function to_ui(v: number): number
	return v * ui_scale()
end

local function from_ui(v: number): number
	return v / ui_scale()
end

local function kit_color(c: { number }, a: number?): { number }
	local alpha = a or c[4] or 1
	return { (c[1] or 0) * 255, (c[2] or 0) * 255, (c[3] or 0) * 255, alpha }
end

local function read_screen()
	buffer.fill(screen_w_buf, 0, 0)
	buffer.fill(screen_h_buf, 0, 0)
	local ok = ncall(SCREEN, SCREEN_HASH, "buf,buf->", screen_w_buf, screen_h_buf)
	if ok then
		local sw, sh = buffer.readi32(screen_w_buf, 0), buffer.readi32(screen_h_buf, 0)
		if sw >= 320 and sh >= 200 and sw <= 16384 and sh <= 16384 then
			screen_w, screen_h = sw, sh
			return
		end
	end
	local ui = vise.ui
	if ui ~= nil and ui.viewport_size ~= nil then
		local vok, vw, vh = pcall(ui.viewport_size)
		if vok and type(vw) == "number" and type(vh) == "number" and vw > 0 and vh > 0 then
			screen_w, screen_h = vw, vh
		end
	end
end

function Hud.viewport(): (number, number)
	if Hud.overlay() then
		local ui = vise.ui
		if ui ~= nil and ui.viewport_size ~= nil then
			local ok, vw, vh = pcall(ui.viewport_size)
			if ok and type(vw) == "number" and type(vh) == "number" and vw > 0 and vh > 0 then
				screen_w, screen_h = vw, vh
				return vw, vh
			end
		end
	end
	read_screen()
	return screen_w, screen_h
end

function Hud.begin(dt: number?)
	clock += dt or 0
	skipped = false
	using_kit = false
	if Hud.overlay() then
		return
	end
	read_screen()
	local Draw = load_kit()
	if Draw ~= nil then
		using_kit = true
		if Draw.set_screen ~= nil then
			Draw.set_screen(screen_w, screen_h)
		end
		Draw.begin_frame(dt)
		if not kit_logged then
			kit_logged = true
			local backend = if Draw.backend ~= nil then Draw.backend() else "game"
			vise.log("cinecam: menu draws with the VISE UI kit (" .. tostring(backend) .. ")")
		end
		return
	end
	if not fail_logged then
		fail_logged = true
		vise.log("cinecam: VISE UI kit is missing, the menu cannot draw")
	end
	skipped = true
end

function Hud.finish()
	if Hud.overlay() or skipped then
		return
	end
	if using_kit and kit ~= nil and kit.end_frame ~= nil then
		kit.end_frame()
	end
end

function Hud.load_font(path: string, px: number): number?
	if not Hud.overlay() then
		return math.clamp(math.floor(px + 0.5), 6, 128)
	end
	local ui = vise.ui
	if ui == nil or ui.load_font == nil then
		return nil
	end
	local ok, id = pcall(ui.load_font, path, math.clamp(math.floor(px + 0.5), 6, 128))
	return if ok and type(id) == "number" and id > 0 then id else nil
end

-- A valid handle may still be waiting for the next atlas rebuild. VISE
-- draws the default font for these handles, regardless of the requested px.
function Hud.font_ready(id: number): boolean
	local ui = vise.ui
	if not ui.push_font or not ui.pop_font then return true end
	local ok, pushed = pcall(ui.push_font, id)
	if not ok or not pushed then return false end
	ui.pop_font()
	return true
end

local function font_px(font: number?): number
	if type(font) == "number" and font >= 6 and font <= 128 then
		return font
	end
	return 16
end

local function utf8_codes(text: string): { number }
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

-- The game's menu font has a few accents and no Cyrillic. A translated menu is drawn
-- from CineCam's own sheets instead, every line of it, so two typefaces never mix.
-- English keeps the game's font for its rows. Its long text comes from the sheets too:
-- the game shows 360 sprites a frame, and letter by letter a page needs over 500.
local language = "en"
local long_text = false

local function glyphs(): any
	return script_glyphs(language)
end

function Hud.set_language(code: string)
	language = if WORD_LANGS[code] then code else "en"
	-- A language the overlay can draw still has to release the previous
	-- sheet. Chinese, Korean, and Japanese are the ones that fill the heap.
	drop_other_langs(language)
end

function Hud.long_text(on: boolean)
	long_text = on
end

local function uses_sheet(text: string): boolean
	return long_text or language ~= "en" or string.find(text, "[\127-\255]") ~= nil
end

-- Word lists stay as text. VISE stops a callback at 120000 steps, and parsing a
-- whole sheet in one go ran past that on the first F2 draw.
local word_cuts: { [string]: any } = {}
local word_jobs: { [string]: any } = {}
local warmed_lang = ""
local PARSE_LINES = if cinecam_fast_words == true then 1000000 else 200
local EMPTY_CUT = { size = 24, sheets = {}, words = {}, longest = 1 }

local function cut_for(px: number): any
	local cuts = words_of(language)
	local cut = cuts[#cuts]
	for _, c in cuts do
		if c.size >= px * 0.9 then
			cut = c
			break
		end
	end
	return cut
end

local function parse_chunk(key: string, cut: any)
	if word_cuts[key] ~= nil then
		return
	end
	local job = word_jobs[key]
	if job == nil then
		job = {
			size = cut.size,
			sheets = cut.sheets,
			words = {},
			longest = 1,
			parts = cut.parts,
			text = cut.words,
			part = 1,
			pos = 1,
		}
		word_jobs[key] = job
	end
	local n = 0
	while n < PARSE_LINES do
		local text = job.text
		if text == nil and job.parts ~= nil then
			local name = job.parts[job.part]
			if name == nil then
				break
			end
			text = require(name)
			job.text = text
			job.pos = 1
		end
		if text == nil then
			break
		end
		local len = #text
		local pos = job.pos
		if pos > len then
			if job.parts ~= nil and job.parts[job.part + 1] ~= nil then
				job.part += 1
				job.text = nil
			else
				job.pos = pos
				break
			end
		else
			local nl = string.find(text, "\n", pos, true) or (len + 1)
			local line = string.gsub(string.sub(text, pos, nl - 1), "\r", "")
			job.pos = nl + 1
			if line ~= "" then
				local word, sheet, x, y, w, h, left, top, adv =
					string.match(line, "^(%S+) (%d+) (%d+) (%d+) (%d+) (%d+) (%S+) (%S+) (%S+)$")
				if word ~= nil then
					job.words[word] = {
						tonumber(sheet), tonumber(x), tonumber(y), tonumber(w), tonumber(h),
						tonumber(left), tonumber(top), tonumber(adv),
					}
					if #word > job.longest then job.longest = #word end
				end
			end
			n += 1
		end
	end
	local done = false
	if job.parts ~= nil then
		done = job.parts[job.part] == nil or (job.parts[job.part + 1] == nil and job.text ~= nil and job.pos > #job.text)
	else
		done = job.text ~= nil and job.pos > #job.text
	end
	if done then
		word_cuts[key] = { size = job.size, sheets = job.sheets, words = job.words, longest = job.longest }
		word_jobs[key] = nil
	end
end

local function word_cut(px: number): any
	local cut = cut_for(px)
	local key = language .. cut.size
	-- Tests draw without a game tick. Parse the list now instead of dropping
	-- back to one sprite per letter.
	if word_cuts[key] == nil and PARSE_LINES >= 1000000 then
		parse_chunk(key, cut)
	end
	return word_cuts[key] or EMPTY_CUT
end

-- Overlay Latin menus keep the game font. Sheet languages, and any menu that
-- fell back to the kit, need the word list before the first draw.
local function needs_words(): boolean
	local code = I18n.lang()
	if not WORD_LANGS[code] then
		return false
	end
	if I18n.sheet(code) then
		return true
	end
	return sheet_menu or not Hud.overlay()
end

function Hud.words_ready(): boolean
	if not needs_words() then
		return true
	end
	local code = I18n.lang()
	if WORDS[code] == nil then
		return false
	end
	local cuts = WORDS[code]
	for _, cut in cuts do
		if word_cuts[code .. cut.size] == nil then
			return false
		end
	end
	return true
end

local function warm_words()
	local code = I18n.lang()
	if WORD_LANGS[code] then
		language = code
	end
	if not needs_words() then
		return
	end
	if warmed_lang ~= language then
		table.clear(word_cuts)
		table.clear(word_jobs)
		words_of(language)
		warmed_lang = language
		-- Loading a sheet is its own tick in the game. Tests read the whole list at once.
		if PARSE_LINES < 1000000 then
			return
		end
	end
	local cuts = words_of(language)
	for _, cut in cuts do
		local key = language .. cut.size
		if word_cuts[key] == nil then
			parse_chunk(key, cut)
			if PARSE_LINES < 1000000 then
				return
			end
		end
	end
end

function Hud.step(_dt: number?)
	ticks += 1
	-- A sheet load runs on the tick. An error here used to stop the handler,
	-- and the menu stayed closed until the script was edited.
	local ok, err = pcall(warm_words)
	if not ok then
		local text = tostring(err)
		if text ~= sheet_step_error then
			sheet_step_error = text
			vise.log("cinecam: word sheet step failed: " .. text)
		end
	else
		sheet_step_error = ""
	end
end

local function sheet_picture(): any
	local pack = glyphs()
	if type(pack) ~= "table" or type(pack.file) ~= "string" then
		return nil
	end
	return sheet_art(pack.file)
end

-- The smallest cut at least as big as the text on screen, else the biggest.
local function sheet_font(px: number): any
	local pack = glyphs()
	for _, f in pack.fonts do
		if f.size >= px * 0.95 then
			return f
		end
	end
	return pack.fonts[#pack.fonts]
end

local function match_word(words: { [string]: any }, longest: number, text: string, at: number): (string?, number)
	local last = math.min(#text, at + longest - 1)
	for stop = last, at, -1 do
		local piece = string.sub(text, at, stop)
		if words[piece] then
			return piece, stop
		end
	end
	return nil, at
end

-- Use the same word advances as text(), including at 4K. A larger word cut
-- scaled up slightly costs one sprite instead of one per letter.
local function sheet_metrics(text: string, px: number): (number, number)
	local font = sheet_font(px)
	local whole = word_cut(px)
	local w, count = 0, 0
	-- Scale the word cut instead of dropping to letters. A title a bit larger
	-- than the sheet still has to stay one shaped sprite, including at 4K.
	local fits = next(whole.words) ~= nil
	for gap, word in string.gmatch(text, "(%s*)(%S*)") do
		if gap ~= "" then
			for _, code in utf8_codes(gap) do
				local glyph = font.glyphs[code] or font.glyphs[63]
				w += glyph[7] * px / font.size
				if glyph[3] > 0 then count += 1 end
			end
		end
		local rest = word
		while rest ~= "" do
			local g = if fits then whole.words[rest] else nil
			local used = rest
			if not g and fits then
				local piece = match_word(whole.words, whole.longest, rest, 1)
				if piece then
					g = whole.words[piece]
					used = piece
				end
			end
			if g then
				w += g[8] * px / whole.size
				count += 1
				rest = string.sub(rest, #used + 1)
			else
				-- Shape the rest of the word together. One letter at a time
				-- cannot join Arabic, and a lone Hebrew letter never reverses.
				local draw = if I18n.rtl() then Rtl.visual(rest) else rest
				for _, code in utf8_codes(draw) do
					local glyph = font.glyphs[code] or font.glyphs[63]
					w += glyph[7] * px / font.size
					if glyph[3] > 0 then count += 1 end
				end
				rest = ""
			end
		end
	end
	return w, count
end

function Hud.text_cost(text: string, font: number?): number
	if Hud.overlay() then return 0 end
	if not uses_sheet(text) then return #text end
	local _, count = sheet_metrics(text, font_px(font))
	return count
end

function Hud.covers(text: string): boolean
	for _, font in glyphs().fonts do
		for _, code in utf8_codes(if I18n.rtl() then Rtl.shape(text) else text) do
			if font.glyphs[code] == nil then
				return false
			end
		end
	end
	return true
end

function Hud.measure(text: string, font: number?, requestedPx: number?, face: string?): (number, number)
	if Hud.overlay() then
		-- VISE returns an opaque font handle. Its numeric value is unrelated
		-- to font size. Some overlay builds measure the default font instead.
		local expected = nil
		if requestedPx and face then
			local widths = Advances[face]
			local total = 0
			for _, code in utf8_codes(text) do total += widths[code] or 1024 end
			expected = total * requestedPx / 1024
		end
		local ui = vise.ui
		if ui ~= nil and ui.measure_text ~= nil then
			local ok, w, h = pcall(ui.measure_text, text, font)
			if ok and type(w) == "number" and w > 0 and type(h) == "number" and h > 0 then
				if expected and requestedPx then
					if w < expected * .82 or w > expected * 1.18 or math.abs(h-requestedPx) > requestedPx*.25 then
						return expected, requestedPx
					end
					return w, requestedPx
				end
				return w, h
			end
		end
		if expected and requestedPx then return expected, requestedPx end
	end
	local px = font_px(font)
	local Draw = load_kit()
	if not uses_sheet(text) and Draw ~= nil and Draw.measure ~= nil then
		local size = to_ui(px)
		local w = Draw.measure(text, size, "plain")
		local h = if Draw.line_height ~= nil then Draw.line_height(size, "plain") else size
		return from_ui(w), from_ui(h)
	end
	return sheet_metrics(text, px), px * glyphs().line
end

function Hud.rect(x: number, y: number, w: number, h: number, c: { number }, a: number?, rounding: number?)
	local alpha = a or c[4] or 1
	if Hud.overlay() then
		vise.ui.draw_rect(x, y, w, h, c[1], c[2], c[3], alpha, rounding or 0)
		return
	end
	if not using_kit or kit == nil then
		return
	end
	kit.rect(to_ui(x), to_ui(y), to_ui(w), to_ui(h), kit_color(c, alpha))
end

function Hud.outline(x: number, y: number, w: number, h: number, c: { number }, a: number?, rounding: number?)
	local alpha = a or c[4] or 1
	if Hud.overlay() then
		if vise.ui.draw_rect_outline ~= nil then
			vise.ui.draw_rect_outline(x, y, w, h, c[1], c[2], c[3], alpha, rounding or 0, 1)
		end
		return
	end
	if not using_kit or kit == nil then
		return
	end
	if kit.frame ~= nil then
		kit.frame(to_ui(x), to_ui(y), to_ui(w), to_ui(h), 1, kit_color(c, alpha))
		return
	end
	Hud.rect(x, y, w, 1, c, alpha)
	Hud.rect(x, y + h - 1, w, 1, c, alpha)
	Hud.rect(x, y, 1, h, c, alpha)
	Hud.rect(x + w - 1, y, 1, h, c, alpha)
end

function Hud.line(x1: number, y1: number, x2: number, y2: number, c: { number }, t: number)
	if Hud.overlay() then
		vise.ui.draw_line(x1, y1, x2, y2, c[1], c[2], c[3], c[4] or 1, t)
		return
	end
	if not using_kit or kit == nil or kit.line == nil then
		return
	end
	-- The game turns script sprites the other way round from the kit's maths, so a slanted
	-- line comes out mirrored. Swapping its ends puts the chevrons and the pointer right.
	if kit.backend ~= nil and kit.backend() == "game" then
		y1, y2 = y2, y1
	end
	kit.line(to_ui(x1), to_ui(y1), to_ui(x2), to_ui(y2), math.max(1, to_ui(t)), kit_color(c, c[4] or 1))
end

function Hud.text(x: number, y: number, s: string, c: { number }, font: number?, a: number?)
	local alpha = a or c[4] or 1
	if Hud.overlay() then
		vise.ui.draw_text(math.floor(x + 0.5), math.floor(y + 0.5), s, c[1], c[2], c[3], alpha, font)
		return
	end
	if s == nil or s == "" or not using_kit or kit == nil then
		return
	end
	local px = font_px(font)
	if uses_sheet(s) then
		if I18n.rtl() then
			s = Rtl.order(s)
		end
		local pic = sheet_picture()
		if pic ~= nil and kit.image ~= nil then
			local pen, top = to_ui(x), to_ui(y)
			local color = kit_color(c, alpha)
			local cut = sheet_font(px)
			local scale = to_ui(px) / cut.size
			local pack = glyphs()
			local function letters(part: string)
				local draw = if I18n.rtl() then Rtl.visual(part) else part
				for _, code in utf8_codes(draw) do
					local g = cut.glyphs[code] or cut.glyphs[63]
					local sheet = pack.files and pack.files[g[8] or 1]
					local atlas = if sheet then sheet_art(sheet.file) else pic
					local aw = if sheet then sheet.width else pack.width
					local ah = if sheet then sheet.height else pack.height
					local gx, gy, gw, gh = g[1], g[2], g[3], g[4]
					if gw > 0 and atlas then
						kit.image(atlas, pen + g[5] * scale, top + g[6] * scale, gw * scale, gh * scale, color, {
							gx / aw,
							gy / ah,
							(gx + gw) / aw,
							(gy + gh) / ah,
						})
					end
					pen += g[7] * scale
				end
			end
			-- Scale the word cut for titles larger than the sheet. Letter fallback
			-- is only for a word the sheet does not have.
			local whole = word_cut(px)
			local fits = next(whole.words) ~= nil
			local wscale = to_ui(px) / whole.size
			local function stamp(g, sheet, art)
				kit.image(art, pen + g[6] * wscale, top + g[7] * wscale, g[4] * wscale, g[5] * wscale, color, {
					g[2] / sheet.width,
					g[3] / sheet.height,
					(g[2] + g[4]) / sheet.width,
					(g[3] + g[5]) / sheet.height,
				})
				pen += g[8] * wscale
			end
			for gap, word in string.gmatch(s, "(%s*)(%S*)") do
				if gap ~= "" then
					letters(gap)
				end
				local rest = word
				while rest ~= "" do
					local g = if fits then whole.words[rest] else nil
					local used = rest
					if not g and fits then
						local piece = match_word(whole.words, whole.longest, rest, 1)
						if piece then
							g = whole.words[piece]
							used = piece
						end
					end
					local sheet = if g ~= nil then whole.sheets[g[1]] else nil
					local art = if sheet ~= nil then sheet_art(sheet.file) else nil
					if art ~= nil then
						stamp(g, sheet, art)
						rest = string.sub(rest, #used + 1)
					else
						-- Draw the unmatched rest as one run so Rtl.visual can
						-- reverse Hebrew and join Arabic. A single letter does neither.
						letters(rest)
						rest = ""
					end
				end
			end
			return
		end
	end
	kit.text(s, to_ui(x), to_ui(y), { size = to_ui(px), color = kit_color(c, alpha), face = "plain" })
end

local white = { 1, 1, 1, 1 }
function Hud.image(path: string, x: number, y: number, w: number, h: number, tint: { number }?, opacity: number?): boolean
	if Hud.overlay() then
		if vise.ui.draw_image == nil then
			return false
		end
		local ok, drawn = pcall(vise.ui.draw_image, path, x, y, w, h,
			if tint then tint[1] else 1, if tint then tint[2] else 1, if tint then tint[3] else 1, opacity or 1)
		return ok and drawn == true
	end
	if not using_kit or kit == nil or kit.picture == nil or kit.image == nil then
		return false
	end
	local pic = kit.picture(path)
	if pic == nil then
		-- picture_load tops out at 2048 px a side. The original banner and logo
		-- stay on disk for the overlay. The kit draws the matching *_fit.png.
		if string.find(path, "/studio/", 1, true) then return false end
		local fit = string.gsub(path, "%.png$", "_fit.png")
		if fit ~= path then
			pic = kit.picture(fit)
		end
	end
	if pic == nil then
		return false
	end
	local color = if tint or opacity then kit_color(tint or white, opacity) else nil
	if Hud.flip_images then
		kit.image(pic, to_ui(x), to_ui(y), to_ui(w), to_ui(h), color, { 1, 0, 0, 1 })
	else
		kit.image(pic, to_ui(x), to_ui(y), to_ui(w), to_ui(h), color)
	end
	return true
end

-- Crop a packed atlas sprite and tint it. Overlay clips the unused atlas area.
function Hud.image_crop(path: string, x: number, y: number, w: number, h: number,
	u: number, v: number, u2: number, v2: number, tint: { number }?, opacity: number?): boolean
	if w <= 0 or h <= 0 or (opacity or 1) <= 0 or u2 <= u or v2 <= v then return false end
	local r = if tint then tint[1] else 1
	local g = if tint then tint[2] else 1
	local b = if tint then tint[3] else 1
	local a = opacity or 1
	if Hud.overlay() then
		if vise.ui.draw_image == nil or vise.ui.push_clip_rect == nil or vise.ui.pop_clip_rect == nil then
			return false
		end
		local sw, sh = w / (u2 - u), h / (v2 - v)
		local left, top = math.round(x), math.round(y)
		vise.ui.push_clip_rect(left, top, math.max(1, math.round(x + w) - left), math.max(1, math.round(y + h) - top))
		local ok, drawn = pcall(vise.ui.draw_image, path, x - u * sw, y - v * sh, sw, sh, r, g, b, a)
		vise.ui.pop_clip_rect()
		return ok and drawn == true
	end
	return Hud.image(path, x, y, w, h, tint, a)
end

-- Screen-pixel clip. Overlay stacks clips. The kit keeps one rectangle, so
-- this bridge restores the previous rectangle when a clip ends.
local clips = {}
local function apply_clip()
	local c = clips[#clips]
	if Hud.overlay() then
		return
	end
	if using_kit and kit and kit.clip then
		if c then
			kit.clip({ to_ui(c[1]), to_ui(c[2]), to_ui(c[3]), to_ui(c[4]) })
		else
			kit.clip(nil)
		end
	end
end
function Hud.clip(x: number?, y: number?, w: number?, h: number?)
	if x == nil then
		if clips[#clips] == nil then
			return
		end
		table.remove(clips)
		if Hud.overlay() and vise.ui.pop_clip_rect then
			vise.ui.pop_clip_rect()
		else
			apply_clip()
		end
		return
	end
	table.insert(clips, { x, y or 0, w or 0, h or 0 })
	if Hud.overlay() then
		if vise.ui.push_clip_rect then
			local left, top = math.round(x), math.round(y or 0)
			vise.ui.push_clip_rect(left, top, math.max(1, math.round(x + (w or 0)) - left), math.max(1, math.round((y or 0) + (h or 0)) - top))
		end
	else
		apply_clip()
	end
end

function Hud.solid_fill(): boolean
	return Hud.sprites()
end

return Hud
