-- RTL menus mirror the three production layouts and dock Compact on the right.
start_driving("auto")
local I18n = require("cinecam_i18n")
local Layout = require("cinecam_menu_layout")
local Rtl = require("cinecam_rtl")
local Menu = require("cinecam_menu")

check(Rtl.order("מצלמה נוספת") == "נוספת מצלמה", "Hebrew words draw in visual order")
check(Rtl.order("F2 מצלמה") == "מצלמה F2", "an LTR token stays left to right inside RTL text")
check(Rtl.visual("אב") ~= "אב", "Hebrew letter fallback reverses the run")
check(Rtl.visual("עברית") == "תירבע", "a missing Hebrew word reverses as one run")

local function sheet_has(code: string, word: string): boolean
	local pack = require("cinecam_words_" .. code)
	for _, cut in pack do
		local blobs = {}
		if type(cut.words) == "string" then
			table.insert(blobs, cut.words)
		end
		if type(cut.parts) == "table" then
			for _, name in cut.parts do
				table.insert(blobs, require(name))
			end
		end
		for _, blob in blobs do
			if string.find("\n" .. blob, "\n" .. word .. " ", 1, true) then
				return true
			end
		end
	end
	return false
end

check(sheet_has("he", "עברית"), "Hebrew word sheets include the native language name")
check(sheet_has("ar", "العربية"), "Arabic word sheets include the native language name")
check(sheet_has("fa", "فارسی"), "Persian word sheets include the native language name")
check(sheet_has("ur", "اردو"), "Urdu word sheets include the native language name")

Config.set("ui_lang", "en")
Config.set("ui_layout", "compact")
Menu.open("camera")
tick(2)
local ltr = Layout.resolve(select(2, Menu.view()), 1920, 1080)
check(ltr.x < 80 and not ltr.rtl, "English Compact docks on the left")

Config.set("ui_lang", "he")
tick(2)
local rtl = Layout.resolve(select(2, Menu.view()), 1920, 1080)
check(rtl.rtl and rtl.x > 1920 - rtl.w - 80, "Hebrew Compact docks on the right")

-- Page entrance swaps the renderer onto an animation layer. The plate still
-- has to mirror on that first frame, or the page loads LTR and then snaps.
world.ui_overlay = false
Config.set("ui_layout", "sidepanel")
Config.set("ui_reduce_motion", false)
local Hud = require("cinecam_hud")
local image = Hud.image
local plateFlip = nil
Hud.image = function(path, x, y, w, h, c, a)
	if type(path) == "string" and string.find(path, "plates/", 1, true) then
		plateFlip = Hud.flip_images == true
	end
	return image(path, x, y, w, h, c, a)
end
Menu.open("camera")
tick(1)
check(plateFlip == true, "Hebrew Sidepanel mirrors the plate during the page entrance")
Menu.open("regional")
tick(1)
check(plateFlip == true, "a Hebrew page change keeps the plate mirrored while it loads")
Hud.image = image
tick(20)

for _, style in Config.schema("ui_layout").options do
	Config.set("ui_layout", style)
	Menu.open("camera")
	tick(2)
	local view, model = Menu.view()
	local v = Layout.resolve(model, 1920, 1080)
	check(v.rtl and v.style == style, style .. " mirrors for Hebrew")
	local tab = v.tabs[1]
	check(tab ~= nil, style .. " still has tabs after mirroring")
	if style == "sidepanel" then
		check(tab.x > 960, "Hebrew Sidepanel puts the tab rail on the right")
	end
	for _, b in v.targets do
		assert(b.x >= 0 and b.y >= 0 and b.x + b.w <= 1920.01 and b.y + b.h <= 1080.01, style .. "/" .. b.id)
	end
end

Config.set("ui_lang", "he")
Config.set("ui_layout", "sidepanel")
Menu.open("home")
tick(2)
local home = Layout.resolve(select(2, Menu.view()), 1920, 1080)
local cameraRow, driveRow
for _, b in home.rows do
	if b.id == "cam_enabled" then cameraRow = b end
	if b.id == "drive_toggle" then driveRow = b end
end
check(cameraRow ~= nil and cameraRow.switchX ~= nil and cameraRow.switchX < cameraRow.valueX
	and cameraRow.switchX < home.x + home.w * 0.55, "Hebrew Home puts the Camera switch on the left")
check(driveRow ~= nil and driveRow.valueX < driveRow.x + driveRow.w * 0.4
	and driveRow.x + driveRow.w - driveRow.pad > driveRow.x + driveRow.w * 0.7,
	"Hebrew Auto Drive keeps the start value on the left and room for the pin on the right")
world.ui_overlay = false
local Hud = require("cinecam_hud")
local image = Hud.image
local pinX = nil
Hud.image = function(path, x, y, w, h, c, a)
	if type(path) == "string" and string.find(path, "navigation", 1, true) and driveRow
		and y >= driveRow.y and y <= driveRow.y + driveRow.h then
		pinX = x
	end
	return image(path, x, y, w, h, c, a)
end
Menu.open("home")
tick(2)
Hud.image = image
check(pinX ~= nil and pinX > driveRow.x + driveRow.w * 0.7, "Hebrew Auto Drive draws the pin on the right, clear of the start value")

Config.set("ui_lang", "he")
Config.set("ui_layout", "sidepanel")
Config.set("ui_text_size", "normal")
Config.set("ui_reduce_motion", false)
Menu.open("hud")
tick(4)
if not select(2, Menu.view()).on_tabs then
	world.keys[0x26] = true
	tick()
	world.keys[0x26] = nil
	tick()
end
local Render = require("cinecam_menu_render")
local tabs = Layout.resolve(select(2, Menu.view()), 1920, 1080)
local hudTab
for _, b in tabs.tabs do
	if b.id == "hud" then hudTab = b end
end
local text = Hud.text
local chevronX, titleX, titleAlpha, sawFull = nil, nil, nil, false
Hud.image = function(path, x, y, w, h, c, a)
	if type(path) == "string" and string.find(path, "chevron_left", 1, true) and hudTab
		and y >= hudTab.y and y <= hudTab.y + hudTab.h then
		chevronX = x
	end
	return image(path, x, y, w, h, c, a)
end
Hud.text = function(x, y, s, c, font, a)
	if s == "סטודיו לוח מחוונים" and hudTab and y >= hudTab.y and y <= hudTab.y + hudTab.h then
		sawFull = true
		titleX, titleAlpha = x, a or 1
	end
	return text(x, y, s, c, font, a)
end
local view, model = Menu.view()
Render.draw(view, model)
local heldX = titleX
tick(90)
view, model = Menu.view()
Render.draw(view, model)
local movedX = titleX
Hud.image = image
Hud.text = text
check(hudTab ~= nil and chevronX ~= nil and chevronX < hudTab.x + hudTab.w * 0.35
	and chevronX + 22 < hudTab.x + hudTab.w - 45, "Hebrew HUD tab keeps the left chevron off the icon")
check(sawFull and heldX ~= nil and movedX ~= nil and movedX > heldX + 8,
	"a long Hebrew tab title scrolls toward the right")
check(titleAlpha ~= nil, "the scrolling title stays drawable through the loop")

Config.set("ui_lang", "ar")
Config.set("ui_layout", "blueprint")
Menu.open("more")
tick(2)
local ar = Layout.resolve(select(2, Menu.view()), 1920, 1080)
check(ar.rtl and I18n.t("tab.camera") ~= "Camera", "Arabic uses the mirrored Blueprint layout")

Config.set("ui_lang", "en")
Config.set("ui_layout", "sidepanel")
Menu.close()
