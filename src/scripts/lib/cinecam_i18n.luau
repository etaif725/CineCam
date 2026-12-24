--!nonstrict
-- CineCam UI strings. English is the source of truth. Missing keys fall back to English.
-- The live language is Config ui_lang. Unknown codes fall back to en.

local Config = require("cinecam_config")

local I18n = {}

I18n.LANGS = { "en", "es", "ru", "uk", "fr", "de", "pt" }

I18n.NATIVE = {
	en = "English",
	es = "Español",
	ru = "Русский",
	uk = "Українська",
	fr = "Français",
	de = "Deutsch",
	pt = "Português",
}

local TABLES: { [string]: { [string]: string } } = {
	en = require("cinecam_lang_en"),
	es = require("cinecam_lang_es"),
	ru = require("cinecam_lang_ru"),
	uk = require("cinecam_lang_uk"),
	fr = require("cinecam_lang_fr"),
	de = require("cinecam_lang_de"),
	pt = require("cinecam_lang_pt"),
}

local function known(code: any): boolean
	return type(code) == "string" and TABLES[code] ~= nil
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

function I18n.t(key: string, ...: any): string
	local lang = I18n.lang()
	local table_ = TABLES[lang] or TABLES.en
	local text = table_[key]
	if type(text) ~= "string" then
		text = TABLES.en[key]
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

function I18n.keys(code: string?): { string }
	local table_ = TABLES[if known(code) then code :: string else "en"]
	local out = {}
	for key in table_ do
		table.insert(out, key)
	end
	table.sort(out)
	return out
end

function I18n.table(code: string?): { [string]: string }
	return TABLES[if known(code) then code :: string else "en"]
end

return I18n
