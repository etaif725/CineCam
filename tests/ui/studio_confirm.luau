-- Confirmation cards hug the question and the Yes/No row.
start_driving("auto")
local I18n = require("cinecam_i18n")
local Actions = require("cinecam_preset_actions")

local function state()
	local _, m = Menu.view()
	return m
end

local function current()
	local m = state()
	return m.rows[m.sel].id
end

local function choose(id)
	for _ = 1, #state().rows do
		if current() == id then return end
		press(0x28)
	end
	error("cannot reach " .. id .. " in " .. state().page)
end

local function askLoad()
	Menu.open("saved")
	choose("profile_load")
	press(0x0D)
	local v, m = Menu.view()
	assert(m.confirm and m.confirm.sel == 2, "load still waits on Confirm, defaulting to No")
	return v, m
end

local function inside(outer, inner)
	return inner.x >= outer.x - .01 and inner.y >= outer.y - .01
		and inner.x + inner.w <= outer.x + outer.w + .01
		and inner.y + inner.h <= outer.y + outer.h + .01
end

local function checkCard(v, name, vw, vh, maxH)
	local yes, no
	for _, b in v.targets do
		if b.kind == "confirm" and b.id == "yes" then yes = b end
		if b.kind == "confirm" and b.id == "no" then no = b end
	end
	assert(v.modal and yes and no, name .. " has a card and both answers")
	assert(v.confirmTitle and v.confirmBody and v.confirmLines and #v.confirmLines > 0, name .. " keeps title and message")
	assert(v.modal.w < 700 * (vw / 1920) and v.modal.h < maxH * (vh / 1080), name .. " stays compact")
	assert(math.abs(v.modal.x + v.modal.w / 2 - vw / 2) < 2 and math.abs(v.modal.y + v.modal.h / 2 - vh / 2) < 2,
		name .. " stays centered")
	assert(inside(v.modal, v.confirmTitle) and inside(v.modal, v.confirmBody), name .. " keeps the copy inside the card")
	assert(inside(v.modal, yes) and inside(v.modal, no), name .. " keeps Yes and No inside the card")
	assert(yes.y >= v.confirmBody.y + v.confirmBody.h - .01, name .. " puts the answers under the message")
	assert(v.modal.y + v.modal.h - (yes.y + yes.h) < 40 * (vh / 1080), name .. " leaves no empty band under the answers")
	local hitYes = v.hit(yes.x + yes.w / 2, yes.y + yes.h / 2)
	local hitNo = v.hit(no.x + no.w / 2, no.y + no.h / 2)
	assert(hitYes and hitYes.id == "yes" and hitNo and hitNo.id == "no", name .. " answers stay clickable")
	assert(v.modal.x >= 0 and v.modal.y >= 0 and v.modal.x + v.modal.w <= vw + .01 and v.modal.y + v.modal.h <= vh + .01,
		name .. " stays on screen")
end

Config.set("ui_layout", "sidepanel")
Config.set("ui_text_size", "normal")
Config.set("ui_lang", "en")
local short = askLoad()
checkCard(short, "English load", 1920, 1080, 260)
local shortH = short.modal.h
press(0x1B)
check(not state().confirm, "Back dismisses the compact card")

Menu.close()
local ok, _, key = Actions.run("camera", "new", nil, { name = "Night drive" })
assert(ok and require("cinecam_presets").apply(key), "custom preset ready to delete")
Menu.open("presets")
Menu.preset_command("camera", "delete")
local longView, longModel = Menu.view()
assert(longModel.confirm and longModel.confirm.text:find("Night drive", 1, true), "delete asks about the named preset")
checkCard(longView, "English delete", 1920, 1080, 360)
press(0x1B)

Config.set("ui_layout", "compact")
local compact = askLoad()
checkCard(compact, "Compact load", 1920, 1080, 280)
press(0x1B)
Menu.close()

Config.set("ui_layout", "sidepanel")
Config.set("ui_text_size", "large")
Config.set("ui_lang", "de")
local german = askLoad()
checkCard(german, "German large", 1920, 1080, 340)
press(0x1B)

Config.set("ui_text_size", "normal")
Config.set("ui_lang", "he")
local hebrew = askLoad()
checkCard(hebrew, "Hebrew load", 1920, 1080, 280)
assert(hebrew.rtl, "Hebrew confirm uses the mirrored boxes")
press(0x1B)

Config.set("ui_lang", "ja")
local japanese = askLoad()
checkCard(japanese, "Japanese load", 1920, 1080, 300)
press(0x1B)

Config.set("ui_lang", "en")
Menu.open("saved")
choose("profile_load")
press(0x0D)
local _, smallModel = Menu.view()
local Layout = require("cinecam_menu_layout")
checkCard(Layout.resolve(smallModel, 1280, 720), "720p load", 1280, 720, 260)
press(0x1B)

check(shortH < 260, "a short English confirm is well under the old 430px card")
check(I18n.t("studio.yes") == "Yes" and I18n.t("studio.no") == "No", "answers stay Yes and No")
