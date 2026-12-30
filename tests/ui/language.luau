-- Language
start_driving()

;(function()
	local I18n = require("cinecam_i18n")
	local Hud = require("cinecam_hud")
	local Menu = require("cinecam_menu")
	Config.set("ui_lang", "en")
	check(I18n.lang() == "en" and I18n.t("tab.camera") == "Camera", "English is the default menu language")
	check(I18n.t("preset.cinematic") == "Cinematic chase", "English keeps the Cinematic chase preset name")

	local en = I18n.table("en")
	for _, code in I18n.LANGS do
		if TEST_V3 then
			Config.set("ui_lang", code)
			Hud.set_language(code)
			local lines = I18n.table(code)
			local missing = {}
			for _, key in {"row.debug_calibration","row.debug_director","row.debug_sensors","row.debug_offer",
				"row.debug_traffic","row.debug_studio","report.sent","toast.bug_sent"} do
				if not lines[key] or not Hud.covers(lines[key]) then table.insert(missing,key) end
			end
			check(#missing == 0, code .. " debug and queue glyph coverage " .. table.concat(missing,", "))
			check(lines["toast.bug_sent"]:find(lines["report.sent"],1,true) == 1,
				code .. " toast and status use the same queue wording")
		end
		if code ~= "en" then
			local other = I18n.table(code)
			local missing = 0
			for key in en do
				if type(other[key]) ~= "string" then
					missing += 1
				end
			end
			check(missing == 0, code .. " has every English UI key")
			check(other["tab.camera"] ~= en["tab.camera"], code .. " translates the Camera tab")
		end
	end
	Hud.set_language("en")

	local ru = I18n.table("ru")
	local held = ru["tab.camera"]
	ru["tab.camera"] = nil
	Config.set("ui_lang", "ru")
	check(I18n.t("tab.camera") == "Camera", "a missing Russian key falls back to English")
	ru["tab.camera"] = held

	I18n.set_lang("zz")
	check(I18n.lang() == "en" and I18n.t("tab.more") == "More", "an unsupported language code falls back to English")
	check(Config.snapshot().ui_lang == nil, "a camera preset snapshot leaves ui_lang out")

	Menu.open("more")
	tick(2)
	check(draws.strings["Language"] == true and draws.strings["English"] == true, "More shows the Language row in English")
	press(0x27)
	check(Config.get("ui_lang") == "es", "Right on Language cycles to Spanish")
	tick()
	check(draws.strings["Cámara"] == true and draws.strings["Idioma"] == true, "F2 tabs and the Language row switch to Spanish")
	check(draws.strings["Español"] == true, "the Language value uses the native Spanish name")
	tick(40)
	check(world.storage["ui_lang"] == "es", "the Language picker saves ui_lang")

	Config.set("ui_lang", "ru")
	tick(20)
	check(world.menu_json ~= nil and string.find(world.menu_json, "Язык: Русский", 1, true) ~= nil, "VISE Menu Language row refreshes in Russian")

	Config.set("ui_lang", "es")
	Presets.apply("b:cinematic")
	check(Presets.label() == "Persecución cinematográfica", "built-in preset names translate")
	if not Presets.slots_full() then
		local user_name = "Mi vista"
		local ok_user = Presets.save_new(user_name)
		check(ok_user and Presets.active_name() == user_name, "a user preset keeps the saved name")
		Config.set("ui_lang", "ru")
		check(Presets.active_name() == user_name and Presets.label() == user_name, "user preset names stay as saved after a language change")
		local long = string.rep("я", 40)
		local ok_long, _ = Presets.save_new(long)
		local saved = Presets.active_name() or ""
		local chars, i = 0, 1
		while i <= #saved do
			local b = string.byte(saved, i)
			i += if b >= 240 then 4 elseif b >= 224 then 3 elseif b >= 192 then 2 else 1
			chars += 1
		end
		check(ok_long and chars == 32, string.format("preset names cap at 32 characters (%d)", chars))
	end

	check(Hud.covers("Русский Камера") and Hud.covers("Українська Камера"), "kit glyphs cover Russian and Ukrainian")
	check(Hud.covers("¿Cámara áéíóúñ¡") and Hud.covers("Français âêîôûù"), "kit glyphs cover Spanish and French accents")
	check(Hud.covers("Deutsch ßÄÖÜ") and Hud.covers("Português ãõâê"), "kit glyphs cover German and Portuguese accents")
	Config.set("ui_lang", "he")
	Hud.set_language("he")
	check(I18n.rtl() and Hud.covers("עברית"), "kit glyphs cover Hebrew")
	Config.set("ui_lang", "ar")
	Hud.set_language("ar")
	check(I18n.rtl() and Hud.covers("العربية"), "kit glyphs cover Arabic")
	Config.set("ui_lang", "ja")
	Hud.set_language("ja")
	check(Hud.covers("日本語"), "kit glyphs cover Japanese")
	Config.set("ui_lang", "ko")
	Hud.set_language("ko")
	check(Hud.covers("한국어"), "kit glyphs cover Korean")
	Config.set("ui_lang", "zh")
	Hud.set_language("zh")
	check(Hud.covers("繁體中文"), "kit glyphs cover Traditional Chinese")
	Config.set("ui_lang", "en")
	Hud.set_language("en")

	Menu.close()
	world.ui_overlay = false
	Config.set("ui_lang", "ru")
	Menu.open("camera")
	tick(2)
	local glyphs_loaded, words_loaded = false, false
	for _, name in world.pic_name do
		if string.find(tostring(name), "cinecam_text", 1, true) ~= nil then
			glyphs_loaded = true
		end
		if string.find(tostring(name), "cinecam_words_ru", 1, true) ~= nil then
			words_loaded = true
		end
	end
	check(draws.texts > 5, "the kit path still draws the Russian menu")
	check(glyphs_loaded, "the kit path loads CineCam's font sheet for Russian")
	check(words_loaded, "the kit path loads the Russian word sheet")
	Config.set("ui_lang", "uk")
	Menu.open("camera")
	tick(2)
	check(draws.texts > 5, "the kit path still draws the Ukrainian menu")
	Menu.close()

	-- A question mark or a replacement character in place of a letter is how a table
	-- saved in the wrong encoding shows up.
	for _, code in I18n.LANGS do
		local bad = {}
		for key, line in I18n.table(code) do
			local marks = select(2, string.gsub(line, "%?", ""))
			local expected = select(2, string.gsub(en[key] or "", "%?", ""))
			if marks > expected or string.find(line, "\239\191\189", 1, true) ~= nil then
				table.insert(bad, key)
			end
		end
		check(#bad == 0, code .. " table has no broken letters " .. table.concat(bad, ", "))
	end

	-- The game shows 360 script sprites a frame. Past that the end of the page is gone,
	-- and the description is drawn last.
	local sprites = 0
	local uv0 = natives["GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV"]
	natives["GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV"] = function(...)
		sprites += 1
		return if uv0 ~= nil then uv0(...) else nil
	end
	local pages = {
		"camera", "navigation", "presets", "more", "input", "camera_extras",
		"effects", "picture", "colors", "combat", "hotkeys", "saved", "about",
	}
	for _, code in I18n.LANGS do
		Config.set("ui_lang", code)
		local most, where = 0, ""
		for _, page in pages do
			Menu.open(page)
			for row = 1, 18 do
				sprites = 0
				tick(1)
				if sprites > most then
					most, where = sprites, page .. " row " .. row
				end
				press(0x28)
			end
			Menu.close()
		end
		check(most > 50 and most < 380, string.format("%s pages fit the sprite limit (%d on %s)", code, most, where))
		if code ~= "en" then
			local font = { size = 20 }
			local _, plain = Hud.measure("Mais", font)
			local _, accents = Hud.measure("Câmera", font)
			check(plain == accents, code .. " lines keep one height with and without accents")
		end
	end
	natives["GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV"] = uv0
	world.ui_overlay = true
	Config.set("ui_lang", "en")
	Presets.apply("b:cinematic")
	tick()

	-- Cycling left from English lands on Chinese, then Korean, Japanese,
	-- Urdu, Persian, Arabic and Hebrew. Each one has to draw, and the
	-- previous language's pictures have to leave or the next load runs out.
	world.ui_overlay = false
	local function sheet_loaded(token: string): boolean
		for _, name in world.pic_name do
			if string.find(tostring(name), token, 1, true) ~= nil then
				return true
			end
		end
		return false
	end
	for _, code in { "zh", "ko", "ja", "ur", "fa", "ar", "he", "en" } do
		Config.set("ui_lang", code)
		Hud.set_language(code)
		Menu.open("home")
		tick(8)
		check(draws.texts > 5, code .. " still draws the menu when reached from English")
		if code == "zh" then
			check(sheet_loaded("cinecam_words_zh") or sheet_loaded("cinecam_text_zh"),
				"Chinese loads its own sheets")
		elseif code == "ko" then
			check(not sheet_loaded("cinecam_words_zh") and not sheet_loaded("cinecam_text_zh"),
				"leaving Chinese releases its sheets")
			check(sheet_loaded("cinecam_words_ko") or sheet_loaded("cinecam_text_ko"),
				"Korean loads its own sheets")
		elseif code == "en" then
			check(not sheet_loaded("cinecam_words_he") and not sheet_loaded("cinecam_text_he"),
				"returning to English releases the Hebrew sheets")
		end
		Menu.close()
	end
	world.ui_overlay = true
	Config.set("ui_lang", "en")
	Hud.set_language("en")
end)()
