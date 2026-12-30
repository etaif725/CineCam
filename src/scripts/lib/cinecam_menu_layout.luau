--!nonstrict
-- All positions in the layout strategies are local Studio pixels. Only box()
-- projects them into HUD pixels. Targets and rendered controls share those boxes.
local Studio = require("cinecam_studio")
local Hud = require("cinecam_hud")
local Config = require("cinecam_config")
local I18n = require("cinecam_i18n")
local Prompts = require("cinecam_menu_prompts")
local Layout = {}

-- VISE 1.2 shares 32 custom font slots across the whole overlay. Request
-- the important sizes first, and only from a HUD callback, never from a
-- pointer hit test on the game tick. Both paths use the same ready faces.
local fonts, ready, choices = {}, {}, {}
local fontRevision, emptyFrames = 0, 0
local function pixels(size, scale)
	return math.clamp(math.floor(size * scale + .5), 6, 128)
end

function Layout.prepareFonts(v)
	if v.kit then return true end
	local changed = false
	local function request(face, size)
		local px = pixels(size, v.scale)
		local key = face .. px
		local f = fonts[key]
		if not f then
			f = { face = face, px = px, tries = 0 }
			fonts[key] = f
		end
		if f.ready or f.tries >= 12 then return end
		f.tries += 1
		f.id = f.id or Hud.load_font(Studio.fonts[face], px)
		if not f.id or not Hud.font_ready(f.id) then return end
		f.ready = true
		table.insert(ready,f)
		changed = true
	end
	local body = (if v.compactList then 26 else 24) * v.text
	request("bold",body)
	request("regular",body)
	if v.compactList then
		-- Only request faces used by the dock. Leave room for full-size
		-- dialogs and the other layouts in the shared VISE font pool.
		request("regular",21*v.text)
		request("bold",21*v.text)
		request("bold",18)
	else
		request("display",46)
		request("regular",21)
		request("bold",21)
		request("bold",28)
		request("bold",18)
		request("regular",19)
		request("bold",16)
		request("regular",22)
		request("bold",22)
		if v.text > 1 then
			request("regular",25)
			request("bold",25)
			request("bold",34)
		end
	end
	if v.style == "compact" or v.style == "contact_sheet" then
		request("display",if v.style == "compact" then 31 else 38)
	elseif v.style == "blueprint" then request("display",24) end
	if v.style == "apex" or v.style == "contact_sheet" then
		request("condensed",28)
		request("condensed",34)
		if v.style == "apex" then
			request("condensed",72)
			request("condensed",104)
		end
	end
	if changed then
		table.clear(choices)
		table.clear(v.metrics)
		v.metricCount = 0
		fontRevision += 1
	end
	if #ready == 0 then
		emptyFrames += 1
		if emptyFrames >= 12 then Hud.use_sheet_menu() end
		return false
	end
	return true, changed
end

local function fontFor(v, face, size, text)
	local px = pixels(size,v.scale)
	if v.kit then return px, px, face end
	-- The supplied Latin display cuts don't cover every translated heading.
	if (face == "condensed" or face == "display") and text:find("[\208-\211]") then face = "bold" end
	local key = face .. px
	local best = choices[key]
	if not best then
		local score = math.huge
		for _, f in ready do
			local penalty = if f.face == face then 0 elseif f.face == "bold" or f.face == "regular" then .15 else .5
			local delta = math.abs(math.log(f.px / px)) + penalty
			if delta < score then best, score = f, delta end
		end
		choices[key] = best
	end
	if best then return best.id, best.px, best.face end
	return nil, px, face
end

-- Measurements are physical pixels, like the VISE APIs. Cache only the current
-- view's working set (in particular, never retain every typed name or toast).
function Layout.measure(v, text, face, size)
	local font, px, actualFace = fontFor(v, face, size, text)
	local key = actualFace .. px .. ":" .. text
	local m = v.metrics[key]
	if not m then
		local w, h = Hud.measure(text, font, px, actualFace)
		m = { w, h }
		if v.metricCount >= 512 then table.clear(v.metrics) v.metricCount = 0 end
		v.metrics[key] = m
		v.metricCount += 1
	end
	return m[1], m[2], font
end

local function width(v, text, face, size)
	return Layout.measure(v, text or "", face, size) / v.scale
end

-- Only cut between UTF-8 code points. The fallback glyph sheet covers dots.
function Layout.fit(v, text, face, size, maxWidth)
	if maxWidth <= 0 or text == "" then return "" end
	if Layout.measure(v, text, face, size) <= maxWidth then return text end
	local suffix = "..."
	if Layout.measure(v, suffix, face, size) > maxWidth then return "" end
	local ends = { 0 }
	for last in text:gmatch("[%z\1-\127\194-\244][\128-\191]*()") do
		ends[#ends + 1] = last - 1
	end
	local lo, hi = 1, #ends
	while lo < hi do
		local mid = math.ceil((lo + hi) / 2)
		if Layout.measure(v, text:sub(1, ends[mid]) .. suffix, face, size) <= maxWidth then
			lo = mid
		else
			hi = mid - 1
		end
	end
	return text:sub(1, ends[lo]) .. suffix
end

local function box(v, x, y, w, h)
	local l, t, rw, rh = v.rect({ x, y, w, h })
	return { x = l, y = t, w = rw, h = rh }
end
Layout.box = box

local function target(v, b, kind, id, index)
	b.kind, b.id, b.index = kind, id, index
	table.insert(v.targets, b)
	return b
end

local function footer(v, item, x, y, w, h, size, area)
	local b = target(v, box(v, x, y, w, h), "footer", item.id)
	b.item, b.fontSize, b.area = item, size, area
	table.insert(v.footer, b)
end

-- Keep every section directly clickable. Only the current section needs
-- its name beside the icon. Shoulder hints live beside the tabs they move.
local function dockTabs(v,m)
	local y, h = v.compactList.banner, 74
	local prev = Prompts.resolve(v.device,{id="previousTab"})
	local nextItem = Prompts.resolve(v.device,{id="nextTab"})
	local left, right = 22 + prev.w, 728 - nextItem.w
	footer(v,prev,16,y,prev.w+6,h,21,"bumper")
	footer(v,nextItem,right,y,nextItem.w+6,h,21,"bumper")
	local size = 21*v.text
	local extra = 0
	for _, tab in m.tabs do
		if tab.id == m.tab then extra = width(v,tab.label,"bold",size) + 12 end
	end
	local space = right - left - 12
	extra = math.min(extra,space-54*#m.tabs)
	local cell = (space-extra)/#m.tabs
	local x = left + 6
	for i,tab in m.tabs do
		local w = cell + (if tab.id == m.tab then extra else 0)
		local b = box(v,x,y,w,h)
		table.insert(v.tabs,target(v,b,"tab",tab.id,i))
		x += w
	end
	v.tabFace, v.tabSize = "bold", size
end

local function tabs(v, m)
	if v.compactList then return dockTabs(v,m) end
	if v.style == "sidepanel" then
		for i, tab in m.tabs do
			local b = box(v, 18, 189 + (i - 1) * 75, 264, 67)
			table.insert(v.tabs, target(v, b, "tab", tab.id, i))
		end
		v.tabFace, v.tabSize = "bold", 24 * v.text
		return
	end
	local apex = v.style == "apex"
	local contact = v.style == "contact_sheet"
	local face = if apex then "condensed" elseif v.style == "blueprint" then "display" else "bold"
	local size = (if apex then 29 elseif contact then 22 else 24) * v.text
	local x = if contact then 255 else 276
	local y, h = 0, if contact then 104 else 93
	local space = 1280 - x
	local widths, selected, total = {}, 1, 0
	for i, tab in m.tabs do
		if tab.id == m.tab then selected = i end
		local label = if apex then string.upper(tab.label) else tab.label
		widths[i] = math.min(space - 100, width(v, label, face, size) + (if apex then 40 else 29))
		total += widths[i]
	end
	local first, last = 1, #m.tabs
	if total > space then
		local available = space - 96
		first, last, total = selected, selected, widths[selected]
		while first > 1 and total + widths[first - 1] <= available do
			first -= 1
			total += widths[first]
		end
		while last < #m.tabs and total + widths[last + 1] <= available do
			last += 1
			total += widths[last]
		end
		for _, id in { "previousTab", "nextTab" } do
			local dx = if id == "previousTab" then x else x + space - 48
			footer(v, { id = id }, dx, y, 48, h, size, "arrow")
		end
		x += 48
		space = available
	end
	for i = first, last do
		local b = box(v, x, y, widths[i], h)
		table.insert(v.tabs, target(v, b, "tab", m.tabs[i].id, i))
		x += widths[i]
	end
	v.tabFace, v.tabSize = face, size
end

local function prompts(v, m, region)
	local compact, side = v.style == "compact", v.style == "sidepanel"
	local size = (if m.strip then 19 else 21) * v.text
	local items, total = {}, 0
	local hasBack = false
	for _, p in m.prompts or {} do
		if v.compactList then
			if p.id == "back" then hasBack = true end
			if p.id == "nextTab" or p.id == "adjust" or (p.id == "close" and hasBack) then continue end
		end
		local item = Prompts.resolve(v.device, p)
		if not m.strip and not v.modal and p.id == "close" and not compact then
			footer(v, item, if side then 36 else 1290, if side then 775 else 10, 200, if side then 85 else 74, size, "close")
		elseif not m.strip and not v.modal and p.id == "manage" and (side or v.style == "blueprint") then
			item.label = if side then I18n.t("row.manage") else I18n.t("tab.presets")
			footer(v, item, if side then 1076 else 1140, if side then 40 else 98, if side then 409 else 350, 69, size, "manage")
		else
			item.natural = item.w + width(v, item.label, "bold", size) + 32
			total += item.natural
			table.insert(items, item)
		end
	end
	if #items == 0 then return end
	local x, y, w, h = table.unpack(region)
	if v.compactList and total > w then
		-- Preserve one row and every click target. Replace secondary labels
		-- with their Studio icons only when the localized text won't fit.
		local shortcuts = {back="back",close="close",manage="presets",reset="reset",preview="eye",select="check",tabs="next"}
		for i = #items, 1, -1 do
			local item = items[i]
			if not shortcuts[item.id] or item.natural <= item.w+56 then continue end
			total -= item.natural - item.w - 56
			item.icon, item.natural = shortcuts[item.id], item.w+56
			if total <= w then break end
		end
	end
	local lines = if total > w and h >= 78 and #items > 1 then 2 else 1
	local perLine = math.ceil(#items / lines)
	for i = 1, #items, perLine do
		local last = math.min(i + perLine - 1, #items)
		local natural, glyphs = 0, 0
		for j = i, last do
			natural += items[j].natural
			glyphs += items[j].w
		end
		local left = x + math.max(0, w - natural) * (if v.compactList or (m.strip and m.strip.scope) then .5 else 1)
		v.crumbWidth = math.min(v.crumbWidth or w, math.max(0, left - x - 18))
		local factor = math.clamp((w - glyphs) / math.max(1, natural - glyphs), 0, 1)
		for j = i, last do
			local item = items[j]
			local span = if glyphs >= w then w / (last - i + 1) else item.w + (item.natural - item.w) * factor
			footer(v, item, left, y, span, h / lines, size, "footer")
			left += span
		end
		y += h / lines
	end
end

local function previewHeader(v, strip, x, y, w)
	local size = 20 * v.text
	local prev = Prompts.resolve(v.device,{id="previousTab"})
	local nextItem = Prompts.resolve(v.device,{id="nextTab"})
	local group = Prompts.resolve(v.device,{id="down",key="vertical",label=I18n.t("studio." .. strip.group)})
	local space = w - prev.w - nextItem.w - group.w - 56
	local groupText = math.min(space*.55, width(v,group.label,"bold",size))
	local title = math.min(space-groupText, width(v,strip.label,"bold",size))
	footer(v,prev,x,y,prev.w+6,48,size,"bumper")
	v.previewTitle = box(v,x+prev.w+10,y,title+4,48)
	footer(v,nextItem,x+prev.w+title+18,y,nextItem.w+6,48,size,"bumper")
	local span = group.w + groupText + 14
	footer(v,group,x+w-span,y,span,48,size,"group")
end

local icons = {
	preset = "camera", cam_enabled = "power", cam_distance = "distance", cam_height = "height",
	cam_fov = "fov", picture_preset = "picture", hud_preset = "eye", arrows_enabled = "turn_pair", library = "presets",
	group = "presets", new = "create", edit = "edit", save = "save", rename = "edit", delete = "delete",
	restore = "reset", discard = "close", assign = "pin", clear = "minus", force = "lock",
	override_enabled = "lock", override_cycle = "lock", hud_override = "lock",
	hud_override_enabled = "lock", hud_override_cycle = "lock", cam_side = "distance", cam_pitch = "camera",
	vehicles = "pin", camera_extras = "camera", effects = "eye", combat = "fov", view = "eye",
	picture_enabled = "power", picture_compare = "eye", picture_reset = "reset", picture_temp = "sun",
	picture_exposure = "sun", picture_contrast = "moon", picture_sat = "picture", picture_filmmaker = "camera",
	picture_tint = "picture", picture_shadows = "moon", picture_highlights = "sun", picture_hdr = "eye",
	input = "gamepad", cam_input = "gamepad", ui_button_style = "gamepad", display = "sun", ui_layout = "presets",
	ui_theme = "picture", ui_welcome = "picture", ui_lang = "info", units = "distance", saved = "save",
	profile_save = "save", profile_load = "reset", profile_clear = "delete", help = "info", about = "info",
	debug = "warning", reset = "reset", reset_all = "reset", close = "close", pin = "pin",
	navigation = "navigation", drive_toggle = "navigation", drive_profile = "distance", drive_arrival = "pin",
	park_scan = "eye", park_forward = "up", park_reverse = "down", park_exit = "back",
	road_enabled = "road_pair", hazards_enabled = "warning", drive_hud_enabled = "power",
	drive_hud_size = "distance",
	drive_hud_height = "height",
	hud_dials = "settings", hud_rpm = "power", hud_fuel = "distance", hud_nos = "power",
	signals_enabled = "distance", custom_colors = "picture", colors = "picture", presets = "presets",
	arrow_count = "turn_pair", arrow_opacity = "sun", glow = "sun", road_opacity = "road_pair",
	show_distance = "distance", fade_distance = "distance", hide_distance = "distance",
	hotkeys = "gamepad", drone = "camera", burnout = "camera", drunk = "eye",
	framing = "fov", override = "lock", grading = "sun", route_style = "sun", visibility = "distance",
	signals = "power", regional = "navigation", reports = "warning", camera_debug = "camera", route_debug = "navigation",
	camera_live = "fov", navigation_live = "navigation", drive_live = "distance", effects_live = "sun", settings_live = "settings",
	nitro = "power", drift = "camera", look = "eye", mission = "pin", waypoint = "navigation", section = "edit", actions = "settings",
	fx_strength = "eye", speed_fov = "fov", brake_fov = "fov", speed_rumble = "gamepad",
	speed_effects = "eye", crash_slowmo = "power", crash_strength = "settings", crash_seconds = "distance",
	nos_enabled = "power", nos_fov = "fov", nos_rumble = "gamepad", nos_kick = "camera",
	nos_wind_style = "eye", nos_streak_style = "sun", drift_trails = "distance", tire_smoke = "eye",
	smoke_colors = "picture", smoke_mix = "picture", smoke_left = "back", smoke_right = "next",
	cam_mode = "camera", cam_look = "eye", cam_collision = "warning", cam_autocenter = "reset", cam_smoothing = "camera",
	drone_fov_min = "fov", drone_fov_max = "fov", drone_autozoom = "camera", passenger_cam = "camera",
	aim_key = "gamepad", combat_handoff = "camera", combat_hide_arrows = "turn_pair", aim_key_enabled = "gamepad",
}
local kindIcons = { bind = "gamepad", toggle = "power", color = "picture", hex = "edit", channel = "picture", info = "info" }
local supportIcons = {
	debug = "settings", bug_record = "record", bug_stop = "stop", bug_send = "send",
	camera = "camera", collision = "warning", cam_probe_foliage = "eye", motion = "distance",
	fx = "sun", picture = "picture", route = "navigation", turn = "turn_pair", road = "road_pair",
	objects = "presets", projection = "fov", raster = "eye", credits = "info", notes = "warning",
}
-- HUD rows are named after the value they edit, like speed.needle.color.
local hudIcons = { kit = "presets", gauge = "eye", layer = "presets", on = "power", part = "presets",
	x = "distance", y = "height", size = "fov", opacity = "sun", color = "picture" }
local function row(v, m, i, r, variant)
	local data = m.rows[i]
	local b = target(v, box(v, table.unpack(r)), "row", data.id, i)
	b.variant = variant
	table.insert(v.rows, b)
	local s = v.scale
	local blueprint = v.style == "blueprint"
	local pad = if variant == "quick" then 8 elseif blueprint then 12 else 20
	b.size = (if v.compactList then 26 elseif blueprint or v.style == "contact_sheet" then 22 else 24) * v.text
	b.pad = pad * s
	b.right = b.x + b.w - b.pad
	local function mirror()
		if not v.rtl then return end
		local function flip(x, width)
			return b.x + b.w - (x - b.x) - (width or 0)
		end
		if b.icon then b.icon.x = flip(b.icon.x, b.icon.w) end
		if b.valueX and b.right then
			local valueX, right = b.valueX, b.right
			b.valueX = flip(right)
			b.right = flip(valueX)
		end
		if b.labelEnd then b.labelEnd = flip(b.labelEnd) end
		if b.bar_x0 and b.bar_w then b.bar_x0 = flip(b.bar_x0, b.bar_w) end
		if b.switchX then b.switchX = flip(b.switchX, 55 * s) end
		if b.arrowX then b.arrowX = flip(b.arrowX, 24 * s) end
		if b.summary then b.summary.x = flip(b.summary.x, b.summary.w) end
		if b.prev then
			b.prev.x = flip(b.prev.x, b.prev.w)
			b.next.x = flip(b.next.x, b.next.w)
		end
	end
	if variant == "framing" then
		b.bar_x0, b.bar_w = b.x + 18*s, b.w - 36*s
		b.bar_y = b.y+b.h-23*s
		mirror()
		return
	end
	if data.driving ~= nil then
		b.variant = "drive"
		local span = r[3]-pad*2-48
		while b.size > 18*v.text and width(v,data.label,"bold",b.size)+width(v,data.value,"bold",b.size)+24 > span do
			b.size -= 1
		end
		b.valueX = b.right-(width(v,data.value,"bold",b.size)+4)*s
		b.labelEnd = b.valueX-14*s
		b.pad += 44*s
		mirror()
		return
	end
	-- HUD Studio keeps its links in the same list as its controls.
	local link = data.summary ~= nil and m.library == "hud"
	if data.summary and not link then
		b.tool = icons[data.id] or "settings"
		mirror()
		return
	end
	local routeIcon = icons[data.id] == "turn_pair" or icons[data.id] == "road_pair"
	if m.support or routeIcon or (not variant and (not blueprint or m.page == "drive") and data.kind ~= "info") then
		local name = (m.support and supportIcons[data.id]) or icons[data.id]
			or (m.library == "hud" and hudIcons[(data.id:match("(%w+)$"))]) or kindIcons[data.kind] or (if m.inspector == "route" then "navigation" else "settings")
		local d = math.min(27 * v.text, r[4] * .5) * s
		b.icon = { id = name, x = b.x+b.pad, y = b.y+(b.h-d)/2, w = d, h = d }
		b.pad += d + (if variant == "quick" then 10 else 18)*s
	end
	if variant == "gauge" then
		b.bar_x0, b.bar_w = b.x + 36 * s, b.w - 72 * s
		mirror()
		return
	end
	if link then
		-- The arrow shares a column with the ones on the rows above.
		b.arrowX = b.right - 32*s
		local stop = b.arrowX - 16*s
		local name = math.max(width(v,data.label,"bold",b.size),width(v,data.label,"regular",b.size)) + 4
		local span = width(v,data.summary,"regular",b.size*.8) + 4
		local free = (stop-b.x-b.pad)/s - name - 24
		b.valueX = stop
		if data.summary ~= "" and span <= free then
			b.valueX = stop - span*s
			b.summary = { x = b.valueX, w = span*s }
		end
		b.labelEnd = b.valueX - (if b.summary then 20 else 0)*s
		mirror()
		return
	end
	local value = data.value or ""
	if m.support and data.kind == "info" then
		-- Long telemetry belongs in the reader. Only show complete short
		-- readings alongside the other channels, never a clipped prefix.
		local room = math.min(r[3]*.45,(b.right-b.x-b.pad)/s-width(v,data.label,"bold",b.size)-32)
		if width(v,value,"bold",b.size) > room then value = value:match("^(.-)[,|:]") or "" end
		if (i == m.sel and not v.support.debugReadings) or width(v,value,"bold",b.size) > room then value = "" end
		b.reading = value
		if m.page == "about" then b.right -= 32*s end
	end
	local valueWidth = width(v, value, "bold", b.size) + (if data.swatch then 40 else 0)
	local right = b.right
	local room = math.min(r[3] * .59, r[3] - b.pad/s - pad - 134)
	if data.id == "units" then
		-- Fit both labels between the icon and the two selector hit zones.
		local available = (right-b.x-b.pad)/s-112
		local function span()
			return available-math.max(width(v,data.label,"bold",b.size),width(v,data.label,"regular",b.size))
		end
		while b.size > 18 and valueWidth+8 > span() do
			b.size -= 1
			valueWidth = width(v,value,"bold",b.size)
		end
		if valueWidth+8 > span() and Config.get("units") == "auto" then
			b.reading = I18n.t("enum.auto") .. (if Config.measurement_system()=="metric" then " (m / km)" else " (ft / mi)")
			valueWidth = width(v,b.reading,"bold",b.size)
		end
		room = math.max(85,span())+96
	end
	if variant == "hero" then
		b.size = 104
		b.valueX = b.x + 64 * s
		b.right = b.valueX + math.min(r[3] - 150, width(v, string.upper(value), "condensed", b.size) + 10) * s
	elseif type(data.fraction) == "number" then
		local track = if blueprint then 145 elseif v.style == "contact_sheet" then 192 else 215
		local label = data.label .. (if data.modified then " *" else "")
		local available = r[3] - b.pad/s - pad - 22
		local labelWidth = width(v,label,"bold",b.size)
		local span = math.clamp(valueWidth + 22, if blueprint then 108 else 118, room - 85)
		b.valueX = right - (span - 14) * s
		-- A long unit or label (e.g. Color temperature / 6500 K Natural)
		-- takes space from the track before either text cell is truncated.
		b.bar_w = math.clamp(math.min(room, available-labelWidth) - span, 85, track) * s
		b.bar_x0 = right - span * s - b.bar_w
		b.labelEnd = b.bar_x0 - 20 * s
	elseif data.overrideChoice then
		-- The arrows only change the target. Leave the switch in the same
		-- column as Camera, outside both arrow hit zones.
		b.switchX = right - 56*s
		local available = (right - b.x - b.pad)/s - 74 - 108
		local function span()
			return available - math.max(width(v,data.label,"bold",b.size),width(v,data.label,"regular",b.size))
		end
		while b.size > 18 and valueWidth + 18 > span() do
			b.size -= 1
			valueWidth = width(v,value,"bold",b.size)
		end
		b.right = right - (74+48)*s
		b.valueX = b.right - math.clamp(valueWidth+18,85,math.max(85,span()))*s
	elseif data.on ~= nil then
		b.valueX = right - (if v.compactList then 74 else math.min(room, valueWidth + 92)) * s
		b.right -= 74 * s
		-- The switch sits in the gutter past b.right. Store that x so the RTL
		-- mirror can move it to the left edge with the rest of the row.
		b.switchX = b.right + 18 * s
	elseif value ~= "" and not data.disabled and (data.kind == "enum" or data.kind == "choice"
		or data.kind == "pin" or data.kind == "color" or data.kind == "channel" or data.kind == "override_cycle"
		or data.id == "preset" or data.id == "picture_preset" or data.id == "hud_preset") then
		-- Reserve two distinct hit zones and gutters, including when the
		-- overlay returns a stale width for the first frame of a new font.
		local span = math.clamp(valueWidth + 18, 85, room - 96)
		b.right = right - 48*s
		b.valueX = b.right - span*s
	else
		b.valueX = right - math.min(room, valueWidth + 14) * s
		if value == "" and data.kind ~= "info" then b.valueX -= 24 * s end
		b.labelEnd = b.valueX - 14 * s
		mirror()
		return
	end
	if (variant == "hero" or data.overrideChoice or (data.fraction == nil and data.on == nil)) and not data.disabled then
		for _, dir in { -1, 1 } do
			local x = if dir == -1 then b.valueX - 48 * s else b.right + 8 * s
			local zone = target(v, { x = x, y = b.y, w = 40 * s, h = b.h }, "row", data.id, i)
			zone.dir = dir
			if dir == -1 then b.prev = zone else b.next = zone end
		end
	end
	b.labelEnd = b.labelEnd or b.valueX - (if b.prev then 60 else 14) * s
	mirror()
end

local function list(v, m, x, y, w, h, rowHeight, columns)
	v.columns = columns
	local count = #m.rows
	local lines = math.max(1, math.floor(h / (rowHeight * v.text) + 1e-6))
	local capacity = lines * columns
	local first = math.clamp(math.floor((m.scroll or 0) / columns), 0, math.max(0, math.ceil(count / columns) - lines))
	local selected = math.floor((math.clamp(m.sel or 1, 1, math.max(1, count)) - 1) / columns)
	v.scroll = math.clamp(first, math.max(0, selected - lines + 1), selected) * columns
	local rh, cw = h / lines, (w - (columns - 1) * 36) / columns
	local gap = 0
	for n = 0, math.min(capacity, count - v.scroll) - 1 do
		local i = n+1+v.scroll
		local top = y+math.floor(n/columns)*rh
		-- Split live controls from links and library actions without
		-- adding a focus stop or moving targets after measurement.
		local kind = m.rows[i].kind
		if (v.compactList or v.linkGap) and n > 0 and gap == 0 and (kind == "page" or kind == "command") and m.rows[i-1].kind ~= kind then
			if v.compactList then v.dockDivider = box(v,32,top+9,686,1) end
			gap = v.linkGap or 20
		end
		row(v,m,i,{x+n%columns*(cw+36),top+gap,cw,rh})
	end
	if count > capacity then
		v.scrollbar = box(v, x + w + 6, y + h * v.scroll / count, 5, h * capacity / count)
	end
end

-- A workspace starts with full-width live controls. The remaining area is
-- a two-column tool picker. Compact keeps its single-column dock.
local function workspace(v,m)
	local x,y,w,h = 335,187,675,532
	if v.style == "blueprint" then x,y,w,h = 830,172,660,567
	elseif v.style == "apex" then x,y,w,h = 42,284,1436,368
	elseif v.style == "contact_sheet" then x,y,w,h = 40,211,1440,485 end
	local first = 1
	while m.rows[first] and not m.rows[first].summary do first += 1 end
	local gap = if v.style == "apex" then 10 else 14
	local rh = math.min(78*v.text,h/5)
	for i=1,first-1 do row(v,m,i,{x,y+(i-1)*rh,w,rh}) end
	local offset = if first == 1 then 0 else (first-1)*rh+gap
	local count = #m.rows-first+1
	local lines = math.ceil(count/2)
	local cw,ch = (w-gap)/2,(h-offset-(lines-1)*gap)/lines
	-- An empty preset library has one command, not a grid to fill the pane.
	if count == 1 and m.rows[first].kind == "command" then ch = math.min(ch,rh) end
	v.toolOrder = {}
	for i=1,first-1 do table.insert(v.toolOrder,i) end
	for col=0,1 do
		for i=first+col,#m.rows,2 do table.insert(v.toolOrder,i) end
	end
	for i=first,#m.rows do
		local n = i-first
		local span = if n%2 == 0 and i == #m.rows then w else cw
		row(v,m,i,{x+n%2*(cw+gap),y+offset+math.floor(n/2)*(ch+gap),span,ch},"tool")
	end
end

-- Keep the reading column on the correct half of each plate. Coordinates
-- are local until the final line and target boxes are projected.
local supportPanes = {
	sidepanel = { list = {335,187,675,556}, reader = {1076,187,409,556} },
	blueprint = { list = {830,136,660,606}, reader = {40,262,720,384} },
	apex = { list = {42,318,620,434}, reader = {726,318,750,434} },
	contact_sheet = { list = {40,212,660,532}, reader = {764,212,716,532} },
}

local function wrap(v, text, face, size, span)
	local lines, line = {}, ""
	for word in text:gmatch("%S+") do
		local nextLine = if line == "" then word else line .. " " .. word
		if width(v,nextLine,face,size) <= span then
			line = nextLine
		else
			if line ~= "" then table.insert(lines,line) end
			line = word
			if width(v,word,face,size) > span then
				line = ""
				for char in word:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
					if width(v,line..char,face,size) > span then
						table.insert(lines,line)
						line = ""
					end
					line ..= char
				end
			end
		end
	end
	if line ~= "" then table.insert(lines,line) end
	return lines
end

local function support(v,m)
	local dock, t = v.compactList, I18n.t
	local about, reports = m.page == "about", m.page == "reports"
	local panes = supportPanes[v.style]
	local x,y,w,h = table.unpack(if dock then {18,dock.y,714,dock.h} else panes.list)
	local doc = { lines = {}, debugReadings = not about and m.rows[1].kind == "info" }
	v.support = doc
	local selected = m.rows[m.sel]
	local body = (if dock then 22 else 21)*v.text
	local title = (if dock then 26 else 28)*v.text
	local function reader(rect, blocks, left)
		local l,top,span,limit = table.unpack(rect)
		local lines, height
		-- Prefer full text size. Tighten paragraph gaps before reducing
		-- type on the shortest plates with longer translations.
		for _, factor in {1,.94,.87,.80,.74} do
			lines, height = {}, 0
			for _, block in blocks do
				local text, size, face, gap = table.unpack(block)
				size = (size or body)*factor
				face = face or "regular"
				height += (gap or 0)*(if factor == 1 then 1 else .5)
				local _,px = Layout.measure(v,"M",face,size)
				local step = math.max(size*1.34,px/v.scale*1.15)
				for _, line in wrap(v,text,face,size,span-2) do
					local b = box(v,l,top+height,span,step)
					b.text,b.face,b.size,b.left = line,face,size,left
					table.insert(lines,b)
					height += step
				end
			end
			if not limit or height <= limit then break end
		end
		for _, b in lines do table.insert(doc.lines,b) end
		return top+height
	end
	local function finish(bottom)
		v.spec.footer[2] = math.ceil(bottom+24)
		v.spec.size[2] = v.spec.footer[2]+v.spec.footer[4]
		v.h = v.spec.size[2]*v.scale
	end
	if not dock and (v.style == "apex" or v.style == "contact_sheet") then
		doc.divider = box(v,x+w+31,y,2,h)
	end
	if about then
		local function author(rect)
			local l,top,span,limit = table.unpack(rect)
			local d = if span < 500 then 108 else 132
			doc.avatar = box(v,l,top,d,d)
			local inset = d+22
			local baseline = reader({l+inset,top+4,span-inset},{
				{t("about.made_by"),18*v.text,"bold"},
				{"HungryBamba",title,"bold",4},
				{"@etaif725 on GitHub",20*v.text,"regular",3},
			})
			local start = math.max(top+d,baseline)+16
			return reader({l,start,span,if limit then top+limit-start else nil},{
				{t("about.bio"),body,"regular"},
				{t("about.note"),body,"regular",14},
				{t("about.feedback"),body,"regular",14},
				{t("about.share"),body,"regular",14},
			})
		end
		local project = {
			{m.version,body,"bold",if dock then 0 else 2},
			{t("about.tagline"),body,"regular",if dock then 4 else 6},
		}
		local heading = 19*v.text
		local notes = {
			{t("about.mkb"),body,"regular",if dock then 0 else 16},
			{t("about.thanks"),heading,"bold",24},
			{t("about.vise"),body,"regular",5},
			{t("about.vicecam"),body,"regular",6},
			{t("about.disclaimer"),heading,"bold",24},
			{t("about.fan"),body,"regular",5},
		}
		if dock then
			local rh = 66*v.text
			for i,item in m.rows do
				row(v,m,i,{x,y,w,rh})
				y += rh
				if i == m.sel then
					if item.id == "credits" then
						y = reader({32,y+12,686},project)
						y = author({32,y+20,686})+18
					else
						y = reader({32,y+14,686},notes)+18
					end
				end
			end
			finish(y-12)
		else
			-- Blueprint reverses the normal list and inspector columns.
			local blue = v.style == "blueprint"
			table.insert(project,1,{"CineCam",34*v.text,"bold"})
			for _,block in notes do table.insert(project,block) end
			reader(if blue then panes.reader else panes.list,project,blue)
			-- Use the full height between the header and footer on the narrowest pane.
			author(if v.style == "sidepanel" then {1076,166,409,594} elseif blue then panes.list else panes.reader)
		end
		return
	end
	if reports and dock then
		y = reader({32,y+6,686},{{m.readouts[1].value,title,"bold"}})+16
	end
	local gap = if not dock and m.page == "debug" then 6 else 0
	local rh = if dock then 70*v.text else math.min(102*v.text,(h-gap*(#m.rows-1))/#m.rows)
	for i=1,#m.rows do row(v,m,i,{x,y+(i-1)*(rh+gap),w,rh}) end
	local blocks = {}
	if m.page == "debug" then
		for i, field in m.readouts do
			table.insert(blocks,{field.label,body,"bold",if i == 1 then 0 else 22})
			table.insert(blocks,{field.value,body,"regular",5})
		end
	elseif not dock and selected.kind == "info" then
		-- The first reading is the headline. Break related measurements
		-- at the separators supplied by the diagnostic provider.
		local first,rest = selected.value:match("^(.-)[,|]%s+(.*)$")
		table.insert(blocks,{first or selected.value,title,"bold"})
		if rest then
			local group = ""
			for part in (rest..", "):gmatch("(.-), ") do
				local combined = if group == "" then part else group..", "..part
				if group ~= "" and width(v,combined,"regular",body) > panes.reader[3]-4 then
					table.insert(blocks,{group,body,"regular",14})
					group = part
				else group = combined end
			end
			table.insert(blocks,{group,body,"regular",14})
		end
	else
		if not dock then
			table.insert(blocks,{if reports then m.readouts[1].value else selected.label,title,"bold"})
		end
		local text = selected.disabled or selected.desc
		if not (reports and text == m.readouts[1].value) then
			table.insert(blocks,{text,body,"regular",if dock then 0 else 18})
		end
	end
	if dock then
		local endRows = y+#m.rows*rh
		doc.divider = box(v,32,endRows+8,686,1)
		finish(reader({32,endRows+22,686},blocks))
	else
		reader(panes.reader,blocks,true)
	end
end

local function dockBottom(v,bottom)
	v.compactList.h = bottom-v.compactList.y
	v.spec.footer[2] = bottom+68*v.text
	v.spec.size[2] = v.spec.footer[2]+v.spec.footer[4]
	v.h = v.spec.size[2]*v.scale
end

-- Keep the preset and its override together, even without Auto Drive.
local function home(v,m)
	local drive = m.rows[3].id == "drive_toggle"
	local offset = if drive then 1 else 0
	if v.compactList then
		local y, rh = 188,70*v.text
		local function line(i)
			row(v,m,i,{18,y,714,rh})
			y += rh
		end
		line(1)
		line(2)
		if drive then line(3) end
		y += 8
		line(3+offset)
		local h = 134*v.text
		for j=0,2 do
			row(v,m,4+offset+j,{18+j*242,y,230,h},"framing")
		end
		y += h+8
		line(7+offset)
		dockBottom(v,y)
	elseif v.style == "apex" then
		v.gauges = true
		v.toolOrder = if drive then {1,2,3,5,6,7,4,8} else {1,2,4,5,6,3,7}
		local width = if drive then 920 else 1100
		row(v,m,1,{16,105,width,108},"hero")
		row(v,m,2,{16,217,width,64})
		if drive then row(v,m,3,{955,144,516,96}) end
		row(v,m,3+offset,{46,558,560,72},"quick")
		for i,key in {"distance","height","fov"} do
			row(v,m,i+3+offset,v.spec.controls[key],"gauge")
		end
		row(v,m,7+offset,{634,558,840,72},"quick")
	elseif v.style == "contact_sheet" then
		-- Keep controls fixed when trip details replace the filmstrip.
		local lines = math.ceil(#m.rows/2)
		for i=1,#m.rows do
			local x = if i <= lines then 40 else 778
			row(v,m,i,{x,486+(i-1)%lines*56,702,56})
		end
	else
		local side = v.style == "sidepanel"
		local x,y,w,h = if side then 335 else 830,if side then 187 else 172,if side then 675 else 660,if side then 556 else 567
		local rh = h/#m.rows
		for i=1,#m.rows do row(v,m,i,{x,y+(i-1)*rh,w,rh}) end
	end
end

local function drivePage(v,m)
	local dock = v.compactList
	local wide = v.style == "apex" or v.style == "contact_sheet"
	local x,y,w,h = table.unpack(if dock then {18,dock.y,714,0} else supportPanes[v.style].list)
	if wide then h = (if v.style == "apex" then 650 else 700)-y end
	local heading = 48*v.text
	local rh = if dock then 70*v.text elseif wide then math.min(92*v.text,(h-heading-16)/4) else (h-heading-10)/7
	if wide then
		w = 692
		v.driveTitle = box(v,x+12,y,w-24,heading)
		v.parkTitle = box(v,788,y,w-24,heading)
		y += heading
	end
	for i=1,3 do row(v,m,i,{x,y+(i-1)*rh,w,rh}) end
	if wide then
		x = 776
	else
		y += 3*rh+10
		v.parkTitle = box(v,x+16,y,w-32,heading)
		y += heading
	end
	for i=4,7 do row(v,m,i,{x,y+(i-4)*rh,w,rh}) end
	if dock then dockBottom(v,y+4*rh) end
end

local function content(v, m)
	if m.support then return support(v,m) end
	if m.page == "drive" then return drivePage(v,m) end
	if m.page == "home" and v.style ~= "contact_sheet" then return home(v,m) end
	if m.tools and m.library ~= "hud" and not v.compactList and not (v.style == "contact_sheet" and m.page == "presets") then
		workspace(v,m)
		return
	end
	if v.style == "sidepanel" then
		list(v, m, 335, 187, 675, 532, 76, 1)
	elseif v.style == "blueprint" then
		list(v, m, 830, 172, 660, 567, 81, 1)
	elseif v.compactList then
		local r = v.compactList
		list(v, m, 18, r.y, 714, r.h, r.rowHeight, 1)
		if v.dockDivider then dockBottom(v,r.y+r.h+20) end
	elseif v.style == "apex" then
		list(v, m, 42, 307, 1436, 350, 68, 2)
	else
		local showStrip = (m.page == "home" or m.page == "presets" or m.page == "camera" or m.page == "picture")
			and m.library ~= "hud" and m.slots and #m.slots > 0
		if showStrip then
			local slot = math.clamp(m.slot or 1, 1, #m.slots)
			local start = math.clamp(slot - 1, 1, math.max(1, #m.slots - 3))
			for i = start, math.min(start + 3, #m.slots) do
				local r = v.spec.controls["slot" .. (i - start + 1)]
				local b = box(v, table.unpack(r))
				table.insert(v.slots, target(v, b, "slot", m.slots[i].key, i))
			end
		end
		if m.page == "home" then home(v,m)
		elseif showStrip then list(v, m, 40, 504, 1440, 204, 51, 2)
		else
			list(v, m, 40, 210, 1440, 490, 70, 2)
		end
	end
end

local function confirmDialog(v, m)
	local t = I18n.t
	local text = m.confirm.text or ""
	local pad, btnGap = 28, 10
	local titleSize, bodySize, buttonSize = 22 * v.text, 21 * v.text, 20 * v.text
	local titleH = 30 * v.text
	local lineH = bodySize * 1.36
	local btnH = math.max(48, 50 * v.text)
	local gap = 18 * v.text
	local maxW = math.min(640, v.spec.size[1] - 40)
	local yesW = width(v, t("studio.yes"), "bold", buttonSize)
	local noW = width(v, t("studio.no"), "bold", buttonSize)
	local minInner = math.max(yesW, noW) * 2 + 48
	local minW = math.min(math.max(460, minInner + pad * 2), maxW)
	local natural = math.max(width(v, t("studio.confirm"), "bold", titleSize), width(v, text, "regular", bodySize), minInner) + pad * 2
	local function linesFor(cardW)
		local wrapped = wrap(v, text, "regular", bodySize, cardW - pad * 2)
		if #wrapped == 0 then wrapped[1] = "" end
		return wrapped
	end
	local w = math.clamp(natural, minW, maxW)
	local lines = linesFor(w)
	local function heightFor(count)
		return pad + titleH + 10 + 1 + 14 + count * lineH + gap + btnH + pad
	end
	local maxH = v.spec.size[2] - 36
	if heightFor(#lines) > maxH and w < maxW then
		w = maxW
		lines = linesFor(w)
	end
	if heightFor(#lines) > maxH then
		local room = math.max(1, math.floor((maxH - heightFor(0)) / lineH))
		while #lines > room do table.remove(lines) end
	end
	local h = math.min(maxH, heightFor(#lines))
	local x, y = (v.spec.size[1] - w) / 2, (v.spec.size[2] - h) / 2
	local inner = w - pad * 2
	v.modal = box(v, x, y, w, h)
	v.confirmTitle = box(v, x + pad, y + pad, inner, titleH)
	local ruleY = y + pad + titleH + 8
	v.confirmRule = box(v, x + pad, ruleY, inner, 1)
	v.confirmBody = box(v, x + pad, ruleY + 14, inner, #lines * lineH)
	v.confirmLines = lines
	v.confirmLine = lineH
	v.confirmSize = bodySize
	local top = y + h - pad - btnH
	local cw = (inner - btnGap) / 2
	for i, id in { "yes", "no" } do
		target(v, box(v, x + pad + (i - 1) * (cw + btnGap), top, cw, btnH), "confirm", id, i)
	end
end

local function dialog(v, m)
	if m.confirm then
		confirmDialog(v, m)
		return
	end
	local typing = m.typing
	local cols = if typing then math.max(1, typing.cols) else 2
	local lines = if typing then math.max(1, math.ceil(#typing.keys / cols)) else 1
	local w = if typing then math.clamp(cols * 104, 720, 1360) else 800
	local h = if typing then math.min(920, 224 + lines * 72 * v.text) else 430
	local x, y = (v.spec.size[1] - w) / 2, (v.spec.size[2] - h) / 2
	v.modal = box(v, x, y, w, h)
	if typing then
		local cw, ch = (w - 64) / cols, (h - 214) / lines
		local top = y + 178
		for i, label in typing.keys do
			local b = box(v, x + 36 + (i - 1) % cols * cw, top + math.floor((i - 1) / cols) * ch, cw - 8, ch - 6)
			target(v, b, "grid", label, i)
		end
	elseif m.capture then
		prompts(v, m, { x + 32, y + h - 110, w - 64, 84 })
	end
end

local function cacheKey(m, style, theme, size, device, kit, vw, vh, x, y, w, h)
	local key = { style, theme, size, device, I18n.lang(), tostring(kit), fontRevision, vw, vh, x, y, w, h,
		tostring(m.open), tostring(m.tools), m.library or "", m.page or "", m.tab or "", m.sel or 0, m.scroll or 0, m.slot or 0,
		tostring(m.strip ~= nil), m.strip and m.strip.scope or "", m.strip and m.strip.group or "",
		tostring(m.confirm ~= nil), m.confirm and m.confirm.text or "", tostring(m.capture ~= nil),
		tostring(Config.get("ui_reduce_motion")), tostring(Config.get("ui_welcome")), Config.bind_label(Config.get("menu_key")) }
	for _, tab in m.tabs or {} do table.insert(key, tab.id .. ":" .. tab.label) end
	for _, field in m.readouts or {} do table.insert(key,field.value) end
	if m.support then
		local selected = m.rows[m.sel]
		table.insert(key,selected.disabled or selected.desc)
		table.insert(key,m.version)
	end
	for _, r in m.rows or {} do
		if m.support and r.summary then table.insert(key,r.summary) end
		table.insert(key, table.concat({ r.id, r.kind or "", r.label or "", r.value or "", r.swatch or "", tostring(r.modified), tostring(r.disabled ~= nil),
			tostring(r.on ~= nil), tostring(r.fraction ~= nil) }, "\1"))
	end
	for _, slot in m.slots or {} do table.insert(key, slot.key) end
	for _, p in m.prompts or {} do
		table.insert(key, p.id .. ":" .. p.label .. ":" .. (p.key or Config.bind_label(p.bind)))
	end
	if m.typing then table.insert(key, m.typing.cols .. ":" .. table.concat(m.typing.keys, "\1")) end
	return table.concat(key, "\2")
end

-- 2.1.2 used a 460px sidebar at (32, 3.6% of height) at 1080p.
-- Keep Studio's local art coordinates, but fit the body to the current page.
local function dockCompact(v, m, w, h, text)
	local unit = math.min(h / 1080, w / 524)
	local width = v.spec.size[1]
	local lines = math.min(#m.rows, if text > 1 then 6 else 7)
	local rows = { banner = 104, y = 188, rowHeight = 70, h = lines * 70 * text }
	v.compactList = rows
	v.scale = 460 * unit / width
	v.w, v.h = width * v.scale, 0
	v.x = math.floor(if I18n.rtl() then w - v.w - 32 * unit else 32 * unit)
	v.y = math.floor(.036 * h)
	v.spec = table.clone(v.spec)
	v.logoRect = { 32, 22, 180, 60 }
	v.spec.footer = { 0, rows.y + rows.h + 68 * text, width, 72 }
	v.spec.size = { width, v.spec.footer[2] + v.spec.footer[4] }
	v.h = v.spec.size[2] * v.scale
end

local lastKey, lastView
function Layout.resolve(m, vw, vh)
	local style, theme = Config.get("ui_layout"), Config.get("ui_theme")
	if not Studio.layouts[style] then style = "sidepanel" end
	if not Studio.themes[theme] then theme = "cinecam" end
	local text = Config.get("ui_text_size")
	local size = if text == "small" then .85 elseif text == "large" then 1.2 else 1
	local device, kit = Prompts.device(m.device), Hud.sprites()
	local safe = m.safe or {}
	local x, y = math.clamp(safe.x or 0, 0, vw - 1), math.clamp(safe.y or 0, 0, vh - 1)
	local w, h = math.clamp(safe.w or vw, 1, vw - x), math.clamp(safe.h or vh, 1, vh - y)
	local key = cacheKey(m, style, theme, size, device, kit, vw, vh, x, y, w, h)
	if key == lastKey then return lastView end
	local v = Studio.resolve(style, theme, w, h)
	if style == "compact" and m.open and not (m.strip or m.typing or m.confirm or m.capture) then
		dockCompact(v,m,w,h,size)
	end
	v.x += x
	v.y += y
	v.rtl = I18n.rtl()
	-- The plate, text and hit targets all use the final safe-area origin.
	v.rect = function(r)
		local lx = if v.rtl then v.spec.size[1] - r[1] - r[3] else r[1]
		return v.x + lx*v.scale, v.y + r[2]*v.scale, r[3]*v.scale, r[4]*v.scale
	end
	v.vw, v.vh, v.safe = vw, vh, { x = x, y = y, w = w, h = h }
	v.style, v.theme, v.text, v.device, v.kit = style, theme, size, device, kit
	v.motion = Config.get("ui_reduce_motion") ~= true
	v.targets, v.rows, v.slots, v.tabs, v.footer, v.metrics = {}, {}, {}, {}, {}, {}
	v.scroll, v.metricCount = 0, 0
	v.hit = function(px, py) return Layout.hit(v, px, py) end
	Hud.set_language(I18n.lang())
	Hud.long_text(true)
	if m.open then
		if m.typing or m.confirm or m.capture then
			dialog(v, m)
		elseif m.strip then
			local height = if (m.rows or {})[m.sel] and m.rows[m.sel].fraction then 229 else 196
			local width = 550
			if m.strip.scope then width, height = 590, 224 end
			if size > 1 then width, height = 660, height + 38 end
			local left = (x + w - v.x) / v.scale - width - 58
			local top = (y + h - v.y) / v.scale - height - 54
			v.strip = box(v, left, top, width, height)
			if m.strip.scope then previewHeader(v,m.strip,left+18,top+8,width-36) end
			prompts(v, m, { left + 12, top + height - 82, width - 24, 80 })
		else
			tabs(v, m)
			content(v, m)
			local f = v.spec.footer
			local pad = if style == "compact" then 16 else 28
			prompts(v, m, { f[1] + pad, f[2], f[3] - 2 * pad, f[4] })
		end
	end
	Hud.long_text(false)
	lastKey, lastView = key, v
	return v
end

function Layout.hit(view, x, y)
	-- Chevron zones sit above the parent row. Modals replace all lower targets.
	for i = #view.targets, 1, -1 do
		local b = view.targets[i]
		if x >= b.x and y >= b.y and x < b.x + b.w and y < b.y + b.h then return b end
	end
	return nil
end

-- Rows are stored in reading order. Down follows the visible column first,
-- then continues down the other column so adjustable fields stay reachable
-- without using Left/Right. A wheel never wraps or enters the tab bar.
function Layout.move(view, index, count, dir, scrolling)
	if not view then return index end
	if view.toolOrder and (not scrolling or view.gauges) then
		local at = (table.find(view.toolOrder,index) or 1) + dir
		if scrolling then return view.toolOrder[math.clamp(at,1,count)] end
		if at < 1 then return nil end
		return view.toolOrder[at] or 1
	end
	local step = view.columns or 1
	local nextIndex = index + dir*step
	if scrolling then return math.clamp(nextIndex,1,count) end
	if nextIndex < 1 then return nil end
	if nextIndex <= count then return nextIndex end
	if step == 2 and index%2 == 1 and count > 1 then return 2 end
	return 1
end

-- Spatial movement between adjacent non-adjustable controls.
function Layout.neighbor(view, from, direction)
	local horizontal = direction == "left" or direction == "right"
	local sign = if direction == "left" or direction == "up" then -1 else 1
	local best, score = nil, math.huge
	for _, b in view.targets do
		if b == from or b.dir then continue end
		local dx, dy = b.x + b.w / 2 - from.x - from.w / 2, b.y + b.h / 2 - from.y - from.h / 2
		local along, across = if horizontal then dx else dy, if horizontal then dy else dx
		local crossSize = if horizontal then b.h + from.h else b.w + from.w
		-- At fractional dock scales two flush edges can differ by a few
		-- ulps. A neighbor needs real overlap, not a shared boundary.
		if along * sign <= .01 or math.abs(across) >= crossSize / 2 - .01 then continue end
		local distance = math.abs(along) + math.abs(across) * 0.5
		if distance < score then best, score = b, distance end
	end
	return best
end

return Layout
