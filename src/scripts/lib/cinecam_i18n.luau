--!nonstrict
-- CineCam UI strings. English is the source of truth. Missing keys fall back to English.
-- The live language is Config ui_lang. Unknown codes fall back to en.

local Config = require("cinecam_config")

local I18n = {}

I18n.LANGS = { "en", "es", "ru", "uk", "fr", "de", "pt", "he", "ar", "fa", "ur", "ja", "ko", "zh" }

I18n.NATIVE = {
	en = "English",
	es = "Español",
	ru = "Русский",
	uk = "Українська",
	fr = "Français",
	de = "Deutsch",
	pt = "Português",
	he = "עברית",
	ar = "العربية",
	fa = "فارسی",
	ur = "اردو",
	ja = "日本語",
	ko = "한국어",
	zh = "繁體中文",
}

-- Load one language at a time. VISE keeps a 16 MiB Luau heap, and the
-- fourteen tables plus their word sheets do not fit together.
local TABLES: { [string]: { [string]: string } } = {}

local function forget(name: string)
	if type(package) == "table" and type(package.loaded) == "table" then
		package.loaded[name] = nil
	end
end

local function lang_table(code: string): { [string]: string }
	local held = TABLES[code]
	if held == nil then
		local ok, loaded = pcall(require, "cinecam_lang_" .. code)
		if not ok or type(loaded) ~= "table" then
			if code ~= "en" then
				return lang_table("en")
			end
			return {}
		end
		held = loaded
		TABLES[code] = held
	end
	-- require keeps every table it has loaded. VISE only has a 16 MiB heap,
	-- so drop the previous language once this one is in hand. English stays
	-- because a missing key falls back to it.
	for other in TABLES do
		if other ~= "en" and other ~= code then
			TABLES[other] = nil
			forget("cinecam_lang_" .. other)
		end
	end
	return held
end

local RTL = { he = true, ar = true, fa = true, ur = true }
local SHEET = { ru = true, uk = true, he = true, ar = true, fa = true, ur = true, ja = true, ko = true, zh = true }
local CJK = { ja = true, ko = true, zh = true }

local function known(code: any): boolean
	return type(code) == "string" and I18n.NATIVE[code] ~= nil
end

local forced_lang: string? = nil

function I18n.lang(): string
	if forced_lang ~= nil then
		return forced_lang
	end
	local code = Config.get("ui_lang")
	return if known(code) then code else "en"
end

-- Run a callback with a temporary language. Does not write ui_lang.
function I18n.using(code: string, fn: () -> any): any
	local previous = forced_lang
	forced_lang = if known(code) then code else "en"
	local ok, result = pcall(fn)
	forced_lang = previous
	if not ok then
		error(result)
	end
	return result
end

function I18n.set_lang(code: string): boolean
	if not known(code) then
		code = "en"
	end
	return Config.set("ui_lang", code)
end

function I18n.native(code: string?): string
	if type(code) == "string" and I18n.NATIVE[code] ~= nil then
		return I18n.NATIVE[code]
	end
	return I18n.NATIVE.en
end

function I18n.rtl(code: string?): boolean
	return RTL[code or I18n.lang()] == true
end

function I18n.sheet(code: string?): boolean
	return SHEET[code or I18n.lang()] == true
end

function I18n.cjk(code: string?): boolean
	return CJK[code or I18n.lang()] == true
end

-- Quotes wrap a preset name or setting value when it appears inside UI text.
function I18n.quoted(text: any): string
	if type(text) ~= "string" then
		text = if text == nil then "" else tostring(text)
	end
	if text == "" then
		return text
	end
	local first, last = string.sub(text, 1, 1), string.sub(text, -1)
	if (first == "\"" and last == "\"") or (first == "'" and last == "'") then
		return text
	end
	return "\"" .. text .. "\""
end

function I18n.t(key: string, ...: any): string
	local lang = I18n.lang()
	local table_ = lang_table(lang)
	local text = table_[key]
	if type(text) ~= "string" then
		text = lang_table("en")[key]
	end
	if type(text) ~= "string" then
		return key
	end
	if select("#", ...) > 0 then
		local ok, formatted = pcall(string.format, text, ...)
		if ok then
			return formatted
		end
	end
	return text
end

function I18n.units_label(): string
	local mode = Config.get("units")
	return I18n.t(if mode == "auto" then "enum.units_auto" else "enum." .. mode)
end

function I18n.setting_help(key: string): string
	if key == "desc.distance" then
		return I18n.t(key, I18n.quoted(Config.format_distance(10 * 0.3048)))
	elseif key == "desc.height" then
		return I18n.t(key, I18n.quoted(Config.format_distance(85 * 0.3048)), I18n.quoted(Config.format_distance(115 * 0.3048)))
	end
	return I18n.t(key)
end

function I18n.keys(code: string?): { string }
	local table_ = lang_table(if known(code) then code :: string else "en")
	local out = {}
	for key in table_ do
		table.insert(out, key)
	end
	table.sort(out)
	return out
end

function I18n.table(code: string?): { [string]: string }
	return lang_table(if known(code) then code :: string else "en")
end

return I18n
