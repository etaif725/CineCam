--!nonstrict
-- CineCam draw bridge. The F2 menu and toast use the VISE overlay when that HUD is live.
-- VODKA frame generation puts VISE 0.9.8 in frame-gen safe mode, which skips the DX12
-- overlay, so on_hud never runs. In that case this module draws the same menu with the
-- VISE 0.9.8 UI kit (ui_kit_draw), which paints with the game's script sprites on the tick.

local Hud = {}

local Glyphs = require("cinecam_glyphs")
local WORDS: { [string]: any } = {
	en = require("cinecam_words_en"),
	es = require("cinecam_words_es"),
	ru = require("cinecam_words_ru"),
	uk = require("cinecam_words_uk"),
	fr = require("cinecam_words_fr"),
	de = require("cinecam_words_de"),
	pt = require("cinecam_words_pt"),
}

local SCREEN = "GRAPHICS::GET_ACTUAL_SCREEN_RESOLUTION"
local SCREEN_HASH = "0xB7AE79EB148BBA50"

local overlay_logged = false
local kit_logged = false
local fail_logged = false
local kit: any = nil
local kit_tried = false
local using_kit = false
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

function Hud.step(_dt: number?)
	ticks += 1
end

function Hud.note_overlay()
	overlay_tick = ticks
end

function Hud.overlay(): boolean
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
	if overlay_tick < 0 and ticks < OVERLAY_GRACE then
		return true
	end
	return false
end

function Hud.sprites(): boolean
	return not Hud.overlay()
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
	return if ok then id else nil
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

function Hud.set_language(code: string)
	language = if WORDS[code] ~= nil then code else "en"
end

function Hud.long_text(on: boolean)
	long_text = on
end

local function uses_sheet(text: string): boolean
	return long_text or language ~= "en" or string.find(text, "[\127-\255]") ~= nil
end

-- Word lists are kept as text and read the first time a language is shown.
local word_cuts: { [string]: any } = {}

local function word_cut(px: number): any
	local cuts = WORDS[language]
	local cut = cuts[#cuts]
	for _, c in cuts do
		if c.size >= px * 0.9 then
			cut = c
			break
		end
	end
	local key = language .. cut.size
	local ready = word_cuts[key]
	if ready == nil then
		ready = { size = cut.size, sheets = cut.sheets, words = {} }
		for word, sheet, x, y, w, h, left, top, adv in
			string.gmatch(cut.words, "(%S+) (%d+) (%d+) (%d+) (%d+) (%d+) (%S+) (%S+) (%S+)")
		do
			ready.words[word] = {
				tonumber(sheet), tonumber(x), tonumber(y), tonumber(w), tonumber(h),
				tonumber(left), tonumber(top), tonumber(adv),
			}
		end
		word_cuts[key] = ready
	end
	return ready
end

local function sheet_picture(): any
	local Draw = load_kit()
	if Draw == nil or Draw.picture == nil then
		return nil
	end
	return Draw.picture(Glyphs.file)
end

-- The smallest cut at least as big as the text on screen, else the biggest.
local function sheet_font(px: number): any
	for _, f in Glyphs.fonts do
		if f.size >= px * 0.95 then
			return f
		end
	end
	return Glyphs.fonts[#Glyphs.fonts]
end

local function sheet_width(text: string, px: number): number
	local font = sheet_font(px)
	local w = 0
	for _, code in utf8_codes(text) do
		w += (font.glyphs[code] or font.glyphs[63])[7]
	end
	return w * px / font.size
end

function Hud.covers(text: string): boolean
	for _, font in Glyphs.fonts do
		for _, code in utf8_codes(text) do
			if font.glyphs[code] == nil then
				return false
			end
		end
	end
	return true
end

function Hud.measure(text: string, font: number?): (number, number)
	if Hud.overlay() then
		local ui = vise.ui
		if ui ~= nil and ui.measure_text ~= nil then
			local ok, w, h = pcall(ui.measure_text, text, font)
			if ok and type(w) == "number" and w > 0 and type(h) == "number" and h > 0 then
				return w, h
			end
		end
	end
	local px = font_px(font)
	local Draw = load_kit()
	if not uses_sheet(text) and Draw ~= nil and Draw.measure ~= nil then
		local size = to_ui(px)
		local w = Draw.measure(text, size, "plain")
		local h = if Draw.line_height ~= nil then Draw.line_height(size, "plain") else size
		return from_ui(w), from_ui(h)
	end
	return sheet_width(text, px), px * Glyphs.line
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
		local pic = sheet_picture()
		if pic ~= nil and kit.image ~= nil then
			local pen, top = to_ui(x), to_ui(y)
			local color = kit_color(c, alpha)
			local cut = sheet_font(px)
			local scale = to_ui(px) / cut.size
			local aw, ah = Glyphs.width, Glyphs.height
			local function letters(part: string)
				for _, code in utf8_codes(part) do
					local g = cut.glyphs[code] or cut.glyphs[63]
					local gx, gy, gw, gh = g[1], g[2], g[3], g[4]
					if gw > 0 then
						kit.image(pic, pen + g[5] * scale, top + g[6] * scale, gw * scale, gh * scale, color, {
							gx / aw,
							gy / ah,
							(gx + gw) / aw,
							(gy + gh) / ah,
						})
					end
					pen += g[7] * scale
				end
			end
			-- Text bigger than the word sheets (the version number) stays sharp as letters.
			local whole = word_cut(px)
			local fits = px <= whole.size * 1.2
			local wscale = to_ui(px) / whole.size
			for gap, word in string.gmatch(s, "(%s*)(%S*)") do
				if gap ~= "" then
					letters(gap)
				end
				local g = if fits then whole.words[word] else nil
				local sheet = if g ~= nil then whole.sheets[g[1]] else nil
				local art = if sheet ~= nil then kit.picture(sheet.file) else nil
				if art ~= nil then
					kit.image(art, pen + g[6] * wscale, top + g[7] * wscale, g[4] * wscale, g[5] * wscale, color, {
						g[2] / sheet.width,
						g[3] / sheet.height,
						(g[2] + g[4]) / sheet.width,
						(g[3] + g[5]) / sheet.height,
					})
					pen += g[8] * wscale
				elseif word ~= "" then
					letters(word)
				end
			end
			return
		end
	end
	kit.text(s, to_ui(x), to_ui(y), { size = to_ui(px), color = kit_color(c, alpha), face = "plain" })
end

function Hud.image(path: string, x: number, y: number, w: number, h: number): boolean
	if Hud.overlay() then
		if vise.ui.draw_image == nil then
			return false
		end
		local ok, drawn = pcall(vise.ui.draw_image, path, x, y, w, h, 1, 1, 1, 1)
		return ok and drawn == true
	end
	if not using_kit or kit == nil or kit.picture == nil or kit.image == nil then
		return false
	end
	local pic = kit.picture(path)
	if pic == nil then
		-- picture_load tops out at 2048 px a side. The original banner and logo
		-- stay on disk for the overlay. The kit draws the matching *_fit.png.
		local fit = string.gsub(path, "%.png$", "_fit.png")
		if fit ~= path then
			pic = kit.picture(fit)
		end
	end
	if pic == nil then
		return false
	end
	kit.image(pic, to_ui(x), to_ui(y), to_ui(w), to_ui(h))
	return true
end

function Hud.solid_fill(): boolean
	return Hud.sprites()
end

return Hud
