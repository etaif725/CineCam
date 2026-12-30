--!nonstrict
local Base = require("cinecam_hud")
local Hud = Base
local Layout = require("cinecam_menu_layout")
local Prompts = require("cinecam_menu_prompts")
local Studio = require("cinecam_studio")
local Diagram = require("cinecam_diagram")
local RealisticArt = require("cinecam_realistic_art")
local OutlineArt = require("cinecam_vehicle_art")
local Config = require("cinecam_config")
local Utf8 = require("cinecam_utf8")
local I18n = require("cinecam_i18n")
local t = I18n.t
local Render = {}

-- Only the panel uses this layer. The gameplay HUD and cached hit boxes
-- keep their screen coordinates throughout the transition.
local layer = setmetatable({}, { __index = Base })
local dx, dy, opacity = 0, 0, 1
function layer.rect(x,y,w,h,c,a,r)
	Base.rect(x+dx,y+dy,w,h,c,(a or c[4] or 1)*opacity,r)
end
function layer.outline(x,y,w,h,c,a,r)
	Base.outline(x+dx,y+dy,w,h,c,(a or c[4] or 1)*opacity,r)
end
function layer.text(x,y,str,c,font,a)
	Base.text(x+dx,y+dy,str,c,font,(a or c[4] or 1)*opacity)
end
function layer.clip(x,y,w,h)
	if x == nil then Base.clip() else Base.clip(x+dx,y+dy,w,h) end
end
function layer.image(path,x,y,w,h,c,a)
	return Base.image(path,x+dx,y+dy,w,h,c,(a or 1)*opacity)
end
function layer.line(x,y,u,v,c,width)
	Base.line(x+dx,y+dy,u+dx,v+dy,{c[1],c[2],c[3],(c[4] or 1)*opacity},width)
end

-- Use height rather than list index so cards on one shelf arrive together.
local function shelf(v,age,y,x,alpha)
	local top = if v.rows[1] then v.rows[1].y else v.y
	local delay = math.clamp((y-top)/v.scale*.00022,0,.105)
	local t = math.clamp((age-delay)/.19,0,1)
	dx = x + 42*v.scale*(1-t)^3
	opacity = alpha*t*(2-t)
end

local ink, paper = { .055, .062, .073, 1 }, { .966, .969, .973, 1 }
local white, black = { 1, 1, 1, 1 }, { 0, 0, 0, 1 }
local function rgb(hex)
	local r, g, b = Config.parse_hex(hex)
	return { r / 255, g / 255, b / 255, 1 }
end
local function fill(b, color, a, radius)
	Hud.rect(b.x, b.y, b.w, b.h, color, a, radius)
end
local function sprite(id, b)
	return Hud.image(Studio.path(id), b.x, b.y, b.w, b.h)
end
local function label(v, b, str, size, color, align, face)
	if not str or str == "" or b.w < 2 then return end
	face = face or "bold"
	local text = Layout.fit(v, str, face, size, b.w)
	local w, h, font = Layout.measure(v, text, face, size)
	if v.kit and Hud.sprite_count() + Hud.text_cost(text, font) > 356 then return end
	if not align and v.rtl then align = "right" end
	local x = if align == "right" then b.x + b.w - w elseif align == "center" then b.x + (b.w - w) / 2 else b.x
	Hud.text(x, b.y + (b.h - h) / 2, text, color, font)
end
local titleKey, titleSince = "", 0
local function title(v, b, str, size, color, align, face)
	if not str or str == "" or b.w < 2 then return end
	face = face or "bold"
	local full, h, font = Layout.measure(v, str, face, size)
	local scroll = v.scrollTitles == true and full > b.w + 1 and Config.get("ui_reduce_motion") ~= true and Hud.clip ~= nil
	if not scroll then
		label(v, b, str, size, color, align, face)
		return
	end
	if v.kit and Hud.sprite_count() + Hud.text_cost(str, font) > 356 then return end
	local extra = full - b.w
	local speed = 42 * v.scale
	local travel = extra / speed
	local hold, fade = 0.9, 0.28
	local period = hold + travel + fade + fade
	local age = math.max(0, (v.clock or 0) - titleSince)
	local t = age % period
	local shift, alpha = 0, 1
	if t < hold then
		shift = 0
	elseif t < hold + travel then
		shift = (t - hold) * speed
	elseif t < hold + travel + fade then
		shift = extra
		alpha = 1 - (t - hold - travel) / fade
	else
		shift = 0
		alpha = (t - hold - travel - fade) / fade
	end
	-- LTR starts on the left and slides left. RTL starts on the right and slides right.
	local x = if v.rtl then b.x + b.w - full + shift else b.x - shift
	Hud.clip(b.x, b.y, b.w, b.h)
	Hud.text(x, b.y + (b.h - h) / 2, str, color, font, alpha * (color[4] or 1))
	Hud.clip()
end
local function area(x, y, w, h)
	return { x = x, y = y, w = w, h = h }
end
local function icon(name, b, color)
	return sprite("icons/" .. (if color == white then "white/" else "black/") .. name, b)
end
local function chevron(v, b, dir, color)
	local s = v.scale * v.text
	local x, y = b.x+b.w/2, b.y+b.h/2
	if v.rtl then dir = -dir end
	local path = if dir < 0 then "cinecam_ui/cinecam_chevron_left.png" else "cinecam_ui/cinecam_chevron_right.png"
	if Hud.image(path,x-11*s,y-11*s,22*s,22*s,color) then return end
	local dx = 3.3*s*dir
	for _, sign in {-1,1} do
		Hud.line(x-dx,y+sign*6.6*s,x+dx,y,color,math.max(1.5,2.86*s))
	end
end

-- The icon set has no gauge, so HUD Studio draws one: an open dial, a needle
-- and a hub, in the same stroke weight as the rest.
local function gaugeIcon(b, color)
	local x, y, r = b.x+b.w/2, b.y+b.h*.55, b.w*.42
	local weight = math.max(1.5,b.w*.085)
	local px, py
	for i = 0, 12 do
		local a = math.rad(-215+i*250/12)
		local nx, ny = x+r*math.cos(a), y+r*math.sin(a)
		if px then Hud.line(px,py,nx,ny,color,weight) end
		px, py = nx, ny
	end
	Hud.line(x,y,x+r*.56,y-r*.5,color,weight)
	local hub = weight*1.7
	Hud.rect(x-hub/2,y-hub/2,hub,hub,color,1,hub/2)
	return true
end
local function tabIcon(id, b, color)
	if id == "hud" then return gaugeIcon(b,color) end
	if id == "drive" then return icon("navigation",b,color) end
	return icon(id,b,color)
end

-- A turn marker is two nested chevrons. The road band points ahead.
-- Draw both as one sprite so the game and overlay agree on orientation.
local function routePair(b, color, road)
	local path = if road then "cinecam_ui/cinecam_road_pair.png" else "cinecam_ui/cinecam_turn_pair.png"
	if Hud.image(path,b.x,b.y,b.w,b.h,color) then return end
	local s = b.w/24
	for _, start in {4,13} do
		for _, edge in {4,20} do
			if road then
				Hud.line(b.x+edge*s,b.y+(24-start)*s,b.x+12*s,b.y+(17-start)*s,color,3.5*s)
			else
				Hud.line(b.x+start*s,b.y+edge*s,b.x+(start+7)*s,b.y+12*s,color,3.5*s)
			end
		end
	end
end
local function paragraph(v, b, text, size, color)
	local line, y = "", b.y
	local step = size * 1.32 * v.scale
	local tokens = {}
	for word in (text or ""):gmatch("%S+") do
		if Layout.measure(v, word, "regular", size) > b.w then
			local at = 1
			while at <= #word do
				local stop = Utf8.next_at(word, at) or (#word + 1)
				-- Grow a CJK run until the next character would overflow.
				local piece = word:sub(at, stop - 1)
				local look = stop
				while look <= #word do
					local nextStop = Utf8.next_at(word, look) or (#word + 1)
					local grown = word:sub(at, nextStop - 1)
					if Layout.measure(v, grown, "regular", size) > b.w then break end
					piece, look = grown, nextStop
				end
				table.insert(tokens, piece)
				at = look
			end
		else
			table.insert(tokens, word)
		end
	end
	for _, word in tokens do
		local glue = " "
		if I18n.cjk() and not word:match("^[%z\1-\127]") and not line:match("[%z\1-\127]$") then
			glue = ""
		end
		local nextLine = if line == "" then word else line .. glue .. word
		if line ~= "" and Layout.measure(v, nextLine, "regular", size) > b.w then
			label(v, area(b.x, y, b.w, step), line, size, color, nil, "regular")
			y += step
			if y + step > b.y + b.h then return end
			line = word
		else line = nextLine end
	end
	label(v, area(b.x, y, b.w, step), line, size, color, nil, "regular")
end

local function drawVehicle(box, category, dark, prefix, w)
	local art = RealisticArt[category]
	if art then
		local fit = w / art.w
		local b = box(296 - w/2, 124 - art.bottom*fit, w, art.h*fit)
		if Hud.image(art.path, b.x, b.y, b.w, b.h) then return end
	end
	local outline = OutlineArt[category]
	local fit = w/154
	if outline then
		local b = box(296-w/2, 124-88*fit, w, 92*fit)
		if Hud.image(if dark then outline.white else outline.black, b.x, b.y, b.w, b.h) then return end
	end
	sprite(prefix .. "car", box(296-w/2, 124-50*fit, w, 52*fit))
end

-- HUD images are axis-aligned. Stretch the two halves of the original fade
-- around the lens, or use a sheared copy when both edges point the same way.
local function beam(v, box, x, y, length, slope, spread)
	local function mask(path, top, w, h)
		local b = box(x,top,w,h)
		if b.h < .5 then return true end
		return Hud.image(path,b.x,b.y,b.w,b.h,v.accent)
	end
	if math.abs(slope) >= spread then
		local down = slope > 0
		local h = math.min(if down then 147-y else y-4, 1.5*math.abs(slope)*length)
		local w = h/(1.5*math.abs(slope))
		local path = if down then "cinecam_ui/studio/common/beam_steep_down.png" else "cinecam_ui/studio/common/beam_steep_up.png"
		if mask(path, if down then y else y-h, w, h) then return end
	elseif math.abs(slope) > .001 then
		local up = math.min(y-4, length*(spread-slope))
		local down = math.min(147-y, length*(spread+slope))
		if mask("cinecam_ui/studio/common/beam_half_up.png", y-up, length, up)
			and mask("cinecam_ui/studio/common/beam_half_down.png", y, length, down) then return end
	end
	local half = math.min(y-4,147-y,length*spread)
	sprite("themes/" .. v.theme .. "/beam", box(x,y-half,length,2*half))
end

local function diagram(v, b, values, dark, m, key)
	if not values or not values.cam_distance then return end
	local prefix = if dark then "diagram/white_" else "diagram/black_"
	local k = math.min(b.w / 390, b.h / 150)
	local function box(x, y, w, h) return area(b.x + x*k, b.y + y*k, w*k, h*k) end
	local pose = Diagram.project(m.diagramClass, key, values, m.diagramFit)
	local x, y = pose.x, pose.y
	sprite(prefix .. "grid", box(0, 0, 390, 150))
	local shade = if dark then white else ink
	local line = if dark then v.accent else { .025,.39,.37,1 }
	local function stroke(x1,y1,x2,y2,color,weight)
		Hud.line(b.x+x1*k,b.y+y1*k,b.x+x2*k,b.y+y2*k,color,math.max(1,weight*k))
	end
	local slope = -math.tan(math.rad(math.clamp(pose.pitch,-89.9,89.9)))
	local length = 376-x
	if slope > 0 then length = math.min(length,(144-y)/slope)
	elseif slope < 0 then length = math.min(length,(28-y)/slope) end
	beam(v,box,x,y,length,slope,math.tan(math.rad(pose.fov/2))*v.vh/v.vw)
	local rise = slope*length
	stroke(10,124,378,124,shade,1)
	stroke(x-40,y,x-40,124,line,2)
	for _, h in {y,124} do stroke(x-45,h,x-35,h,line,2) end
	for i=0,7 do
		local a, z = i/8, (i+.55)/8
		stroke(x+a*length,y+a*rise,x+z*length,y+z*rise,line,1.7)
	end
	drawVehicle(box, m.diagramClass, dark, prefix, pose.width)
	sprite(prefix .. "camera", box(x-30, y-12, 32, 24))
	local size = 16*k/v.scale
	label(v,box(12,0,366,26),Config.format("cam_distance",values.cam_distance) .. "   /   " ..
		Config.format("cam_height",values.cam_height) .. "   /   " .. string.format("%.0f°",values.cam_fov or 50),size,shade)
end

-- Schematic values only. The comparison strip owns actual timecycle changes.
local function pictureDiagram(v, values, color, side)
	local box = Layout.box
	local x,top = if side then 1076 else 40, if side then 442 else 264
	label(v,box(v,x,top,if side then 409 else 700,44),t("studio.compare") .. " / " .. t("preset.picture_original"),20*v.text,color)
	for i, key in {"picture_temp","picture_sat","picture_exposure","picture_contrast"} do
		local schema = Config.schema(key)
		local value = values[key] or schema.default
		local y = top + 44 + (i-1)*(if side then 64 else 50)
		local left,span = if side then x else 338, if side then 409 else 230
		local function position(n) return left + span*(n-schema.min)/(schema.max-schema.min) end
		local a, b = position(schema.default), position(value)
		label(v,box(v,x,y,if side then 210 else 280,40),t("row." .. key),19*v.text,color)
		label(v,box(v,if side then x+215 else 580,y,if side then 194 else 174,40),Config.format(key,value),20*v.text,color,"right")
		if side then y += 25 end
		fill(box(v,left,y+22,span,4),color,.32)
		fill(box(v,math.min(a,b),y+20,math.abs(a-b)+1,8),color)
		fill(box(v,a-1,y+10,2,28),color)
		fill(box(v,b-6,y+18,12,12),v.accent,1,6*v.scale)
	end
end

local function routeDiagram(v, values, color, side, road)
	local box = Layout.box
	local sheet = v.style == "contact_sheet"
	for i, key in {"mission_color","waypoint_color"} do
		local x = if side then 1076 else 40 + (i-1)*(if sheet then 738 else 362)
		local y = if side then 484 + (i-1)*139 elseif sheet then 222 else 282
		local w = if side then 409 elseif sheet then 702 else 344
		local line = rgb(values[key])
		local dim = .213*line[1]+.715*line[2]+.072*line[3] < .44
		local count = math.clamp(values.arrow_count or 2,1,4)
		label(v,box(v,x,y,w,46),t("row." .. key),20*v.text,color)
		fill(box(v,x,y+48,w,if side then 78 else 150),if dim then paper else ink,1,8*v.scale)
		local left = if side then x+20 else x+(w-count*56)/2
		for n = 0,count-1 do
			routePair(box(v,left+n*56,y+63,48,48),line,road)
		end
		label(v,box(v,x+w-158,if side then y+65 else y+132,138,44),values[key],20*v.text,if dim then ink else white,"right")
	end
end

local BACKDROP = {
	cinecam = "cinecam_ui/studio/welcome/cinecam.png",
	xmas = "cinecam_ui/studio/welcome/xmas.png",
	newyear = "cinecam_ui/studio/welcome/newyear.png",
}
local SIDEPANEL_BACKDROP = {
	cinecam = "cinecam_ui/studio/welcome/sidepanel_cinecam.png",
	xmas = "cinecam_ui/studio/welcome/sidepanel_xmas.png",
	newyear = "cinecam_ui/studio/welcome/sidepanel_newyear.png",
}
local BACKDROP_SIZE = { 1672, 941 }
-- The theme picture sits under the light panel at half visibility.
-- The white panel stays at 85% so the menu keeps its brightness.
local BACKDROP_ALPHA = 0.5
local PANEL_VEIL = 0.85

local function draw_backdrop(v, rect)
	if BACKDROP[v.theme] == nil or Config.get("ui_welcome") ~= true then
		return false
	end
	local box = Layout.box(v, rect[1], rect[2], rect[3], rect[4])
	-- Sidepanel art is already cut to the light panel, with the outer right
	-- corners left clear so the plate keeps its round edge.
	if v.style == "sidepanel" then
		local path = SIDEPANEL_BACKDROP[v.theme]
		Base.flip_images = v.rtl == true
		local drawn = Hud.image(path, box.x, box.y, box.w, box.h, nil, BACKDROP_ALPHA)
		Base.flip_images = false
		return drawn
	end
	local path = BACKDROP[v.theme]
	local scale = math.max(box.w / BACKDROP_SIZE[1], box.h / BACKDROP_SIZE[2])
	local dw, dh = BACKDROP_SIZE[1] * scale, BACKDROP_SIZE[2] * scale
	Hud.clip(box.x, box.y, box.w, box.h)
	local drawn = Hud.image(path, box.x + (box.w - dw) / 2, box.y + (box.h - dh) / 2, dw, dh, nil, BACKDROP_ALPHA)
	Hud.clip()
	return drawn
end

local function veil_panel(v, plated, rect, color)
	if plated then
		-- Redraw the plate so the white panel, footer tone and rounded corners
		-- stay the ones the layout already uses, now translucent over the picture.
		Base.flip_images = v.rtl == true
		Hud.image(v.plate, v.x, v.y, v.w, v.h, nil, PANEL_VEIL)
		Base.flip_images = false
		return
	end
	local box = Layout.box(v, rect[1], rect[2], rect[3], rect[4])
	Hud.rect(box.x, box.y, box.w, box.h, color, PANEL_VEIL)
end

local function background(v)
	local box = Layout.box
	local side, blue = v.style == "sidepanel", v.style == "blueprint"
	local dark = not side and not blue
	local base, fg = if dark then ink else paper, if dark then white else ink
	-- Compact grows with the row count. Use the separate skyline so the
	-- fixed-height artwork and footer never stretch with the list.
	-- The page animation swaps Hud for a layer table. The kit reads the flip
	-- flag on the real draw module, so set it there or the plate stays LTR
	-- until the entrance finishes and then snaps to RTL.
	Base.flip_images = v.rtl == true
	local plated = not v.compactList and Hud.image(v.plate, v.x, v.y, v.w, v.h)
	Base.flip_images = false
	if not plated then
		fill(v, base, .985, 10*v.scale)
		if side or blue then fill(box(v, 0, 0, if side then 300 else 800, 860), ink) end
		if blue then
			fill(box(v,800,0,720,93),ink)
			fill(box(v,0,775,800,85),base)
		end
		if v.compactList then
			fill(box(v,0,0,750,v.compactList.banner),ink)
			local f = v.spec.footer
			fill(box(v,table.unpack(f)),black,.23)
			fill(box(v,24,f[2],702,1),fg,.14)
		end
		if v.style == "apex" then fill(box(v,0,98,1520,195),ink) end
		local art = ({
			sidepanel = { 0, 0, 300, 161 }, blueprint = { 0, 650, 800, 125 },
			apex = { 456, 98, 1064, 195 }, compact = { 307, 0, 443, 104 }, contact_sheet = { 0, 0, 238, 104 },
		})[v.style]
		Base.flip_images = v.rtl == true
		sprite("art/" .. v.style .. "_" .. v.theme, box(v, table.unpack(art)))
		Base.flip_images = false
		if blue then fill(box(v,0,650,800,125),ink,.7) end
	end
	local light = if side then { 300, 0, 1220, 860 } elseif blue then { 800, 93, 720, 682 } else nil
	if light and draw_backdrop(v, light) then
		veil_panel(v, plated, light, base)
	end
	local logo = box(v, table.unpack(v.logoRect))
	if not Hud.image(v.logo, logo.x, logo.y, logo.w, logo.h) then label(v, logo, "CineCam", 32, white, "center", "display") end
	return dark, fg, fg
end

local function drawTool(v,b,row,selected,hover,dark)
	local s, dock = v.scale, v.compactList ~= nil
	local fg = if dark then white else ink
	local color = fg
	if selected then
		if dock and sprite("themes/" .. v.theme .. "/focus",b) then color = ink
		else
			fill(b,if dark then paper else ink,1,10*s)
			color = if dark then ink else white
		end
	elseif dock then
		if hover then fill(b,fg,.1,6*s) end
	else
		fill(b,fg,if hover then .13 elseif dark then .075 else .055,10*s)
	end
	local mid = b.y+b.h/2
	local single = row.summary == ""
	-- Preset actions and Camera tools use the same sizing at the same card height.
	local compact = dock or b.h < (if v.text > 1 then 156 else 128)*s
	local pad = (if dock then 20 elseif compact then 17 else 23)*s
	local d = (if compact then 27 else 34)*s
	local glyphX = if v.rtl then b.x+b.w-pad-d else b.x+pad
	local glyph = area(glyphX,if compact then mid-d/2 else b.y+16*s,d,d)
	icon(b.tool,glyph,color)
	local edge = b.x+b.w-pad
	local arrowY = if compact then mid else glyph.y+d/2
	local arrowX = if v.rtl then b.x+pad else edge-22*s
	chevron(v,area(arrowX,arrowY-11*s,22*s,22*s),1,color)
	local gap = (if dock then 18 else 14)*s
	local x = if v.rtl then arrowX+22*s+8*s elseif compact then glyph.x+d+gap else b.x+pad
	local right = if v.rtl then glyph.x-gap elseif compact then edge-34*s else edge
	local size = (if dock then 26 elseif compact then 21 else 23)*v.text
	local sub = (if dock then 21 else 18)*v.text
	local line = math.min(b.h*.46,size*1.35*s)
	local y = if dock then b.y elseif compact then mid-line else b.y+b.h-15*s-2*line
	local title,summary = row.label,row.summary
	if dock and not (selected or hover or row.swatches) then
		label(v,area(x,b.y,right-x,b.h),title,size,color,nil,"regular")
		return
	end
	if single and row.short and b.h >= 62*s and Layout.measure(v,title,"bold",size) > right-x then
		title,summary = row.short,row.target
	elseif single and compact then
		label(v,area(x,b.y,right-x,b.h),row.label,size,color)
		return
	end
	-- Use the open space in the Picture tools to show the actual white
	-- balance and occupied slots. The live picture stays in the game.
	if b.h > 205*s and (row.id == "grading" or row.used ~= nil) then
		local w = right-x
		if row.id == "grading" then
			local schema = Config.schema("picture_temp")
			local f = math.clamp((Config.get("picture_temp")-schema.min)/(schema.max-schema.min),0,1)
			for i=0,15 do
				local u = i/15
				fill(area(x+i*w/16,mid-10*s,w/16+1,20*s),{1-.56*u,.68+.14*u,.38+.62*u,1})
			end
			fill(area(x+w*f-2*s,mid-17*s,4*s,34*s),color)
		else
			local used = row.used
			for i=0,9 do
				fill(area(x+i*w/10,mid-12*s,w/10-5*s,24*s),if i<used then v.accent else color,if i<used then 1 else .18,3*s)
			end
			summary = t("studio.custom") .. "  " .. t("studio.slots",used)
		end
	end
	local split = if dock then x+(right-x)*.57 else right
	label(v,area(x,y,split-x,if dock then b.h else line),title,size,color)
	local valueX = if dock then split+8*s else x
	local valueY = if dock then b.y else y+line
	local height = if dock then b.h else line
	if row.swatches then
		local left = if dock then right-89*s else valueX
		for i,hex in row.swatches do
			fill(area(left+(i-1)*47*s,valueY+height/2-8*s,42*s,16*s),rgb(hex),1,5*s)
		end
	else
		local muted = if selected or hover then color elseif dark then {.76,.79,.83,1} else {.28,.31,.34,1}
		label(v,area(valueX,valueY,right-valueX,height),summary,sub,muted,if dock then "right" else nil,"regular")
	end
end

local function drawRow(v, b, row, selected, hover, dark)
	if b.tool then drawTool(v,b,row,selected,hover,dark) return end
	local s = v.scale
	if b.variant == "hero" then dark = true end
	local color = if dark then white else ink
	local accent = v.accent
	local gauge = b.variant == "gauge"
	if b.variant == "drive" then
		local banner = v.style == "apex" and v.gauges
		if selected then
			if not (v.compactList and sprite("themes/"..v.theme.."/focus",b)) then fill(b,accent,1,9*s) end
			color = ink
		elseif banner then
			fill(b,ink,.94,9*s)
			color = white
		else
			fill(b,color,if hover then .16 else .08,9*s)
		end
		if hover and not selected then Hud.outline(b.x,b.y,b.w,b.h,color,.55,9*s) end
		local d = 28*s
		-- LTR keeps the pin in the left pad. RTL puts it on the right, beside
		-- the label, so it does not cover the start value on the left.
		local glyphX = if v.rtl then b.x+b.w-b.pad+16*s else b.x+b.pad-44*s
		local glyph = area(glyphX,b.y+(b.h-d)/2,d,d)
		if row.driving then fill(glyph,color,1,4*s) else icon("navigation",glyph,color) end
	elseif gauge then
		if not sprite(if selected then "themes/" .. v.theme .. "/gauge_focus" else "common/gauge", b) then
			fill(b, if selected then accent else ink)
		end
		color = if selected then ink else white
	elseif selected then
		if v.style == "compact" and sprite("themes/" .. v.theme .. "/focus", b) then
			color = ink
		else
			fill(b, if dark then paper else ink, 1, 8*s)
			color = if dark then ink else white
		end
	elseif b.variant == "framing" then fill(b,color,if hover then .14 else .065,8*s)
	elseif hover and not dark and v.support and v.support.debugReadings then
		fill(b,ink,.78,8*s)
		color = white
	elseif hover then fill(b, color, .11, 8*s)
	elseif not v.compactList then Hud.rect(b.x, b.y+b.h-s, b.w, s, color, .18) end
	local glyphColor = color
	if row.disabled then color = if color == white then { .78,.79,.8,1 } else { .31,.32,.33,1 } end
	if b.icon then
		if b.icon.id == "turn_pair" or b.icon.id == "road_pair" then
			routePair(b.icon,glyphColor,b.icon.id == "road_pair")
		elseif b.icon.id == "record" or b.icon.id == "stop" then
			local d = b.icon.w*.74
			local mark = area(b.icon.x+(b.icon.w-d)/2,b.icon.y+(b.icon.h-d)/2,d,d)
			local record = b.icon.id == "record"
			fill(mark,if record and not row.disabled then {.94,.17,.23,1} else color,1,if record then d/2 else 2*s)
		elseif b.icon.id == "send" then
			local g = b.icon
			local function stroke(x,y,x2,y2)
				Hud.line(g.x+x*g.w,g.y+y*g.h,g.x+x2*g.w,g.y+y2*g.h,color,math.max(1.5,2.6*s))
			end
			stroke(.5,.68,.5,.1)
			stroke(.2,.4,.5,.1)
			stroke(.8,.4,.5,.1)
			stroke(.1,.66,.1,.9)
			stroke(.1,.9,.9,.9)
			stroke(.9,.9,.9,.66)
		else icon(b.icon.id,b.icon,glyphColor) end
	end
	if b.variant == "hero" then
		label(v, area(b.valueX,b.y,b.right-b.valueX,b.h), row.value:upper(), b.size, color, nil, "condensed")
	elseif b.variant == "framing" then
		local title = if row.id == "cam_fov" then t("row.fov") else row.label
		local d = 24*s
		local top = b.y+b.h*.22
		local font = 21*v.text
		local span = Layout.measure(v,title,"regular",font)
		local x = b.x+(b.w-span-d-10*s)/2
		if x >= b.x+8*s then
			icon(({cam_distance="distance",cam_height="height",cam_fov="fov"})[row.id],area(x,top-d/2,d,d),color)
			label(v,area(x+d+10*s,top-b.h*.18,span+2*s,b.h*.36),title,font,color,nil,"regular")
		else
			label(v,area(b.x+6*s,top-b.h*.18,b.w-12*s,b.h*.36),title,font,color,"center","regular")
		end
		label(v,area(b.x+8*s,b.y+b.h*.34,b.w-16*s,b.h*.36),row.value .. (if row.modified then " *" else ""),29*v.text,color,"center")
	elseif gauge then
		label(v, area(b.x+30*s,b.y+18*s,b.w-60*s,50*s), row.label:upper(), 32*v.text, color, nil, "condensed")
		label(v, area(b.x+30*s,b.y+64*s,b.w-60*s,102*s), row.value, 72, color, nil, "condensed")
	else
		local name = row.label
		if row.modified then name ..= " *" end
		local left = if v.rtl then (b.right or b.x) + 12*s else b.x+b.pad
		local right = if v.rtl then b.x+b.w-b.pad else (b.labelEnd or b.valueX-12*s)
		if v.rtl and b.icon then right = math.min(right, b.icon.x - 8*s) end
		local nameArea = area(left,b.y,math.max(0,right-left),b.h)
		if selected then title(v, nameArea, name, b.size, color, nil, "bold")
		else label(v, nameArea, name, b.size, color, nil, "regular") end
		if row.swatch then
			local d = 26*s
			local chip = area(b.valueX+4*s,b.y+(b.h-d)/2,d,d)
			fill(chip,rgb(row.swatch),1,5*s)
			Hud.outline(chip.x,chip.y,d,d,color,.5,5*s)
			label(v,area(chip.x+d+6*s,b.y,b.right-chip.x-d-6*s,b.h),row.value,b.size,color,"center")
		elseif not v.compactList or row.on == nil or row.overrideChoice then
			-- Mirrored value boxes sit on the left. Left-align keeps the
			-- reading on that outer edge, beside the switch or track.
			local valueAlign = if b.prev then "center" elseif v.rtl then "left" else "right"
			label(v, area(b.valueX,b.y,b.right-b.valueX,b.h), b.reading or row.value, b.size, color, valueAlign)
		end
		if b.summary then
			local muted = if selected or hover then color elseif dark then {.76,.79,.83,1} else {.28,.31,.34,1}
			label(v,area(b.summary.x,b.y,b.summary.w,b.h),row.summary,b.size*.8,muted,"right","regular")
		end
		if b.arrowX then
			chevron(v,area(b.arrowX,b.y,24*s,b.h),1,color)
		elseif v.support and (row.id == "credits" or row.id == "notes") then
			icon(if selected then "up" else "down",area(b.right,b.y+b.h/2-13*s,26*s,26*s),glyphColor)
		elseif v.support and row.kind == "action" then
			if row.disabled then icon("lock",area(b.right-25*s,b.y+b.h/2-12*s,24*s,24*s),glyphColor) end
		elseif row.value == "" and row.kind ~= "info" and row.kind ~= "action" then
			chevron(v,area(b.right-24*s,b.y,24*s,b.h),1,color)
		end
	end
	if b.prev then
		chevron(v,b.prev,-1,color)
		chevron(v,b.next,1,color)
	end
	if row.on ~= nil then
		local switch = area(b.switchX or b.right+18*s,b.y+b.h/2-15*s,55*s,30*s)
		local id = if row.on and glyphColor == white and v.style ~= "sidepanel" and v.style ~= "blueprint" then "themes/" .. v.theme .. "/switch_on"
			else "common/" .. (if glyphColor == white then "white" else "black") .. (if row.on then "_switch_on" else "_switch_off")
		if not sprite(id, switch) then
			fill(switch, color, .35, 15*s)
			Hud.rect(switch.x+(if row.on then 28 else 3)*s,switch.y+3*s,24*s,24*s,color,1,12*s)
		end
	elseif b.bar_x0 and row.fraction then
		local x, y, w = b.bar_x0, b.bar_y or b.y + b.h*(if gauge then .79 else .5), b.bar_w
		local dx = w * row.fraction
		local prefix = if glyphColor == white then "common/white_" else "common/black_"
		if gauge then
			sprite(prefix .. "ticks",area(x,y-12*s,w,24*s))
			Hud.rect(x+dx-6*s,y-12*s,12*s,24*s,color)
		else
			local quiet = v.compactList and not selected and not hover
			local r = (if quiet then 2 else 3)*s
			Hud.rect(x,y-r,w,2*r,color,.24,r)
			Hud.rect(x,y-r,dx,2*r,color,if quiet then .6 else 1,r)
			local radius = (if quiet then 8 else 11)*s
			local thumb = area(x+dx-radius,y-radius,2*radius,2*radius)
			if not sprite(prefix .. "thumb",thumb) then fill(thumb,color,1,11*s) end
		end
	end
end

local function footer(v, fg, buttons)
	local s = v.scale
	for _, b in buttons or v.footer do
		local p = b.item
		if b.area == "arrow" then
			chevron(v,b,if b.id == "previousTab" then -1 else 1,if v.style == "blueprint" then white else fg)
			continue
		end
		local color = fg
		if b.area == "close" and (v.style == "sidepanel" or v.style == "blueprint") then color = white end
		local factor = math.min(s, b.w*(if b.area == "bumper" then 1 else .64)/math.max(p.w,1), (b.h-4*s)/math.max(p.h,1))
		local w, h = p.w*factor, p.h*factor
		local x = b.x
		if b.area == "manage" or b.area == "close" and v.style ~= "sidepanel" then
			x = math.max(x,b.x+b.w-w-16*s-Layout.measure(v,p.label,"bold",b.fontSize))
		end
		local cap = area(x,b.y+(b.h-h)/2,w,h)
		if w > 0 and (not p.path or not Hud.image(p.path,cap.x,cap.y,w,h)) then
			fill(cap,{.61,.64,.68,1},1,5*s)
			fill(area(cap.x+s,cap.y+s,w-2*s,h-4*s),paper,1,4*s)
			label(v,cap,p.caption,17,ink,"center")
		end
		if p.icon and icon(p.icon,area(x+w+10*s,b.y+b.h/2-12*s,24*s,24*s),color) then continue end
		label(v,area(x+w+10*s,b.y,b.x+b.w-x-w-12*s,b.h),p.label,b.fontSize,color)
	end
end

local function driveOffer(v, fraction)
	local s, safe = v.scale, v.safe
	local question = t("drive.offer")
	local size, caption = 24*v.text, 21*v.text
	local yes = Prompts.resolve(v.device,{id="select",label=t("studio.yes")})
	local no = Prompts.resolve(v.device,{id="back",label=t("studio.no")})
	local function span(p)
		return (p.w+16)*s + Layout.measure(v,p.label,"bold",caption)
	end
	local yw, nw = span(yes), span(no)
	local width = math.min(safe.w-32*s, Layout.measure(v,question,"bold",size)+yw+nw+164*s)
	local x, y = safe.x+(safe.w-width)/2, safe.y+78*s
	local h, inset = 82*s, 22*s
	local nx = x+width-inset-nw
	local yx = nx-24*s-yw
	fill(area(x,y,width,h),ink,.96,10*s)
	Hud.image(Studio.path("icons/white/navigation"),x+inset,y+19*s,30*s,30*s,v.accent)
	label(v,area(x+66*s,y,yx-x-110*s,68*s),question,size,white)
	Hud.rect(yx-22*s,y+18*s,s,32*s,white,.24)
	footer(v,white,{
		{x=yx,y=y,w=yw,h=68*s,item=yes,fontSize=caption},
		{x=nx,y=y,w=nw,h=68*s,item=no,fontSize=caption},
	})
	local track = width-2*inset
	Hud.rect(x+inset,y+66*s,track,5*s,white,.18,2*s)
	Hud.rect(x+inset,y+66*s,track*fraction,5*s,v.accent,1,2*s)
end

local function fields(v,details,x,y,w,fg)
	local box = Layout.box
	for i,field in details do
		local top = y+(i-1)*65
		local span = if field.value == "" then 0 else math.min(w*.49,Layout.measure(v,field.value,"bold",20*v.text)/v.scale+6)
		label(v,box(v,x,top,w-span-12,54),field.label,20*v.text,fg,nil,"regular")
		label(v,box(v,x+w-span,top,span,54),field.value,20*v.text,fg,"right")
		fill(box(v,x,top+56,w,1),fg,.22)
	end
end

local function content(v, m, age)
	local key = tostring(m.tab) .. ":" .. tostring(m.page) .. ":" .. tostring(m.sel) .. ":" .. tostring(m.on_tabs)
	if key ~= titleKey then
		titleKey, titleSince = key, m.clock or 0
	end
	v.clock = m.clock or 0
	v.scrollTitles = true
	local dark, fg, foot = background(v)
	foot = foot or fg
	local box, s = Layout.box, v.scale
	local side, blue, compact = v.style == "sidepanel", v.style == "blueprint", v.style == "compact"
	local hover = if m.mouse.visible then v.hit(m.mouse.x,m.mouse.y) else nil
	for _, b in v.tabs do
		local active = m.tab == b.id
		local color = if side or blue then white else fg
		if active and side then
			if not sprite("themes/" .. v.theme .. "/tab", b) then fill(b,v.accent) end
			color = ink
		elseif active then
			local inset = if compact then 9*s else 14*s
			Hud.rect(b.x+inset,b.y+b.h-(if compact then 11 else 22)*s,b.w-inset*2,4*s,v.accent)
		end
		if active and m.on_tabs then
			Hud.outline(b.x+3*s,b.y+3*s,b.w-6*s,b.h-6*s,color,1,6*s)
			if side then
				-- The tab icon sits on the outer edge. RTL puts that icon on the
				-- right, so the enter chevron has to stay on the left.
				local chevronX = if v.rtl then b.x+11*s else b.x+b.w-35*s
				chevron(v,area(chevronX,b.y,24*s,b.h),1,color)
			end
		elseif hover == b and not active then
			fill(b,color,.13,6*s)
		end
		if side then
			local iconX = if v.rtl then b.x+b.w-45*s else b.x+18*s
			tabIcon(b.id,area(iconX,b.y+20*s,27*s,27*s),color)
		end
		local text = m.tabs[b.index].label
		if compact then
			local d = 29*s
			local span = if active then math.min(b.w-d-18*s,(Layout.measure(v,text,"bold",v.tabSize))) else 0
			local x = b.x+(b.w-d-span-(if active then 10*s else 0))/2
			local drawn = tabIcon(b.id,area(x,b.y+(b.h-d)/2,d,d),color)
			if drawn then
				if active then title(v,area(x+d+10*s,b.y,span+2*s,b.h),text,v.tabSize,color) end
				continue
			end
		end
		if not active then color = if color == white then {.74,.75,.76,1} else {.28,.30,.32,1} end
		local textArea = if side then area(if v.rtl then b.x+(if active and m.on_tabs then 40 else 8)*s else b.x+62*s,b.y,b.w-(if active and m.on_tabs then 102 else 70)*s,b.h) else b
		title(v,textArea,if v.style == "apex" then text:upper() else text,v.tabSize,color,if side then nil else "center",v.tabFace)
	end
	footer(v, foot)
	local leftColor = if blue then white else fg
	if side then
		title(v,box(v,340,20,700,70),m.title,46,fg,nil,"display")
		label(v,box(v,340,90,1115,36),m.context,22*v.text,fg,nil,"regular")
	elseif blue then
		label(v,box(v,40,116,720,44),m.context,20*v.text,if leftColor == white then rgb(v.colors.secondary) else leftColor)
		title(v,box(v,40,158,720,76),m.title,45,leftColor,nil,"display")
	elseif compact then
		local heading = if m.page == "home" then m.classLabel
			elseif m.page ~= m.tab or m.page == "presets" then m.title else nil
		if heading then
			local span = math.min(455*s,(Layout.measure(v,heading,"bold",26)))
			if span > 210*s then
				local fillW = span+36*s
				local fillX = if v.rtl then v.x+v.w-234*s-fillW else v.x+234*s
				fill(area(fillX,v.y+22*s,fillW,60*s),ink,.8,6*s)
			end
			fill(box(v,234,33,2,38),white,.35)
			title(v,box(v,255,0,455,v.compactList.banner),heading,26,white)
		end
	elseif v.style == "apex" then
		if not v.gauges then title(v,box(v,42,100,1250,175),m.title:upper(),76,white,nil,"condensed") end
		if v.support then label(v,box(v,42,224,1060,48),m.context,21*v.text,white) end
	else
		title(v,box(v,40,113,690,80),m.title,38,fg,nil,"display")
		label(v,box(v,740,113,735,80),m.context,22*v.text,fg,"right")
	end
	if v.dockDivider then fill(v.dockDivider,fg,.2) end
	if v.driveTitle then label(v,v.driveTitle,t("row.auto_drive"),21*v.text,fg) end
	if v.parkTitle then label(v,v.parkTitle,t("row.parking"),21*v.text,fg) end
	local panelX, panelAlpha = dx, opacity
	for _, b in v.rows do
		if age then shelf(v,age,b.y,panelX,panelAlpha) end
		local selected = not m.on_tabs and b.index == m.sel
		drawRow(v, b, m.rows[b.index], selected, hover and hover.kind == "row" and hover.index == b.index, dark)
		if selected and v.motion and not v.kit and (m.focusAge or 1) < .12 then
			Hud.outline(b.x,b.y,b.w,b.h,v.accent,1-m.focusAge/.12,8*s)
		end
	end
	-- Keep the inspector together, including its diagram or portrait.
	if age then shelf(v,age,v.y+.48*v.h,panelX,panelAlpha) end
	if v.scrollbar then fill(v.scrollbar,fg,.65) end
	if v.support then
		if v.support.divider then fill(v.support.divider,fg,.18) end
		local avatar = v.support.avatar
		if avatar and not Hud.image("cinecam_ui/studio/author.png",avatar.x,avatar.y,avatar.w,avatar.h) then
			fill(avatar,v.accent,1,avatar.w/2)
			label(v,avatar,"HB",34,ink,"center")
		end
		for _, line in v.support.lines do
			label(v,line,line.text,line.size,if line.left then leftColor else fg,nil,line.face)
		end
		if not compact and m.page ~= "about" then
			label(v,box(v,v.spec.footer[1]+22,v.spec.footer[2],v.crumbWidth or 0,85),m.version,18,foot)
		end
		return
	end
	local row = m.rows[m.sel]
	if not row then return end
	local help = row.disabled or row.desc
	local detail = row.label .. (if row.value ~= "" then ": " .. row.value else "")
	if row.active then detail ..= "  /  " .. t("studio.active") end
	if row.modified then detail ..= "  /  " .. t("studio.modified") end
	local showRoute,showCamera = m.inspector == "route",m.inspector == "camera"
	local road = row.id == "road_enabled" or row.id == "road_opacity"
	local hasFields = m.details and #m.details > 0
	if side then
		local x,w = 1076,409
		local function pair(y,title,value)
			label(v,box(v,x,y,204,52),title,19*v.text,fg,nil,"regular")
			label(v,box(v,x+212,y,197,52),value,19*v.text,fg,"right")
			fill(box(v,x,y+53,w,1),fg,.22)
		end
		label(v,box(v,x,179,w,49),row.label,28*v.text,fg)
		if hasFields then
			paragraph(v,box(v,x,238,w,197),help,21*v.text,fg)
			fields(v,m.details,x,451,w,fg)
		elseif showCamera then
			-- Long localized descriptions need the full lower pane. Never cut
			-- a sentence in half just to fit above the camera schematic.
			local longHelp = Layout.measure(v,help,"regular",20*v.text) > w*s*(if v.text>1 then 1.65 else 2.45)
			local global = row.id == "override_cycle" or row.id == "override_enabled"
			local summary = if row.saved and m.page ~= "presets" then t("studio.tuning")
				elseif global then t("desc.force")
				elseif row.kind == "command" then m.title else detail
			paragraph(v,box(v,x,232,w,86),if longHelp then summary else help,20*v.text,fg)
			diagram(v,box(v,table.unpack(v.spec.diagram[1])),m.values,dark,m,m.diagramKey)
			if row.saved then
				pair(497,t("studio.saved"),row.saved)
			elseif row.id == "preset" then
				pair(497,t("studio.active"),m.cameraName)
			else
				local candidate = m.page == "presets" and m.slots[m.slot]
				pair(497,t("studio.selected"),if row.value ~= "" then row.value elseif candidate then candidate.name else m.cameraName)
			end
			if m.page == "presets" and not row.saved then
				pair(554,t("studio.custom"),t("studio.slots",m.used))
			elseif global then
				pair(554,t("studio.active"),m.cameraName)
			elseif m.classLabel then
				pair(554,t("studio.applies"),m.classLabel)
			end
			local note = if longHelp then help
				elseif row.saved and m.page ~= "presets" then t("studio.tuning")
				elseif row.modified then t("studio.modified") .. ": " .. row.value
				elseif row.id == "preset" then t("desc.group") else ""
			paragraph(v,box(v,x,618,w,153),note,19*v.text,fg)
		elseif m.library == "picture" and m.values then
			label(v,box(v,x,235,w,54),row.value,25*v.text,fg)
			paragraph(v,box(v,x,304,w,132),help,20*v.text,fg)
			pictureDiagram(v,m.values,fg,true)
		else
			label(v,box(v,x,235,w,54),row.value,25*v.text,fg)
			paragraph(v,box(v,x,304,w,if showRoute then 174 else 314),help,21*v.text,fg)
			if showRoute then routeDiagram(v,m.values,fg,true,road)
			elseif row.saved then pair(648,t("studio.saved"),row.saved) end
		end
	elseif blue then
		local color = leftColor
		if not v.parkTitle then label(v,box(v,830,98,300,68),t("tab." .. m.tab),23,fg) end
		local showPicture = m.inspector == "picture"
		if showCamera then diagram(v,box(v,table.unpack(v.spec.diagram[1])),m.values,color==white,m,m.diagramKey)
		elseif showPicture then pictureDiagram(v,m.values,color)
		elseif showRoute then routeDiagram(v,m.values,color,false,road)
		elseif hasFields then fields(v,m.details,40,252,720,color) end
		local y = if showCamera or showPicture or showRoute then 535 elseif hasFields then 272+#m.details*65 else 260
		label(v,box(v,40,y,720,49),detail,26*v.text,color)
		paragraph(v,box(v,40,y+56,720,730-y-56),help,21*v.text,color)
	elseif compact then
		local hint = if hover and hover.kind == "tab" then m.tabs[hover.index].label
			elseif hover and hover.item and hover.item.icon then hover.item.label
			elseif m.on_tabs then m.context
			elseif row.disabled then row.disabled
			elseif row.driving ~= nil then (if row.driving then t("row.drive_profile") else help:match("^.-%.") or help)
				.. "  /  " .. m.details[1].value
			elseif row.id == "preset" or row.id == "picture_preset" then m.context
			elseif row.modified and row.saved then t("studio.saved") .. ": " .. row.saved
			else (help or ""):match("^.-%.%s") or help
		local y = v.compactList.y + v.compactList.h
		local muted = {.76,.79,.83,1}
		label(v,box(v,32,y,686,68*v.text),hint,21*v.text,muted,nil,"regular")
		return
	elseif v.style == "apex" then
		local summary = if row.kind == "page" then row.label .. (if row.summary then "  /  "..row.summary else "")
			elseif row.id == "preset" or row.id == "picture_preset" then m.context
			elseif m.page == "drive" then detail else m.context .. "   " .. detail
		label(v,box(v,42,662,1430,44),summary,23*v.text,fg)
		paragraph(v,box(v,42,707,1430,64),help,20*v.text,fg)
	else
		if m.page == "home" and hasFields then
			label(v,box(v,40,248,632,62),row.value,28*v.text,fg)
			paragraph(v,box(v,40,330,632,130),help,22*v.text,fg)
			fields(v,m.details,778,250,702,fg)
		elseif m.page == "home" and showRoute then
			routeDiagram(v,m.values,fg,false,road)
		end
		for _, b in v.slots do
			if age then shelf(v,age,b.y,panelX,panelAlpha) end
			local p = m.slots[b.index]
			fill(b, if dark then (if b.index == m.slot then {.14,.21,.27,1} else {.13,.14,.16,1}) else white,.99,6*s)
			if b.index == m.slot then
				if not sprite("themes/" .. v.theme .. "/frame", b) then Hud.outline(b.x,b.y,b.w,b.h,v.accent) end
			end
			label(v,area(b.x+18*s,b.y+183*s,b.w-36*s,53*s),p.name:upper(),27*v.text,fg,nil,"condensed")
			if m.library == "camera" then
				diagram(v,area(b.x+18*s,b.y+60*s,b.w-36*s,124*s),p.values,dark,m,p.key)
			else
				label(v,area(b.x+14*s,b.y+60*s,b.w-28*s,112*s),Config.format("picture_temp",p.values.picture_temp),22,fg)
			end
			if p.active then
				icon("check",area(b.x+16*s,b.y+17*s,22*s,22*s),fg)
				label(v,area(b.x+44*s,b.y+6*s,b.w-56*s,44*s),t("studio.active"),17*v.text,if dark then rgb(v.colors.secondary) else fg)
			elseif b.index == m.slot then
				label(v,area(b.x+18*s,b.y+6*s,b.w-36*s,44*s),t("studio.selected"),17*v.text,if dark then v.accent else fg)
			else
				label(v,area(b.x+18*s,b.y+6*s,b.w-36*s,44*s),string.format("%02d",b.index),17*v.text,fg)
			end
		end
		if not (m.page == "home" and hasFields) then paragraph(v,box(v,40,712,1430,60),help,19*v.text,fg) end
	end
	label(v,box(v,v.spec.footer[1]+22,v.spec.footer[2],v.crumbWidth or 0,85),m.version,18,fg)
	if showCamera and m.classLabel and (v.crumbWidth or 0) > 370 then
		label(v,box(v,v.spec.footer[1]+135,v.spec.footer[2],v.crumbWidth-120,85),
			m.classLabel .. "   /   " .. m.cameraName,20,fg)
	end
end

local function modal(v,m)
	local b, s = v.modal, v.scale
	fill(b,ink,1,14*s)
	if m.confirm and v.confirmTitle then
		label(v,v.confirmTitle,t("studio.confirm"),22*v.text,white)
		Hud.rect(v.confirmRule.x,v.confirmRule.y,v.confirmRule.w,math.max(1,v.confirmRule.h),white,.2)
		local y, step = v.confirmBody.y, v.confirmLine * s
		for _, line in v.confirmLines do
			label(v,area(v.confirmBody.x,y,v.confirmBody.w,step),line,v.confirmSize,white,nil,"regular")
			y += step
		end
		for _, target in v.targets do
			if target.kind ~= "confirm" then continue end
			local focus = m.confirm.sel == target.index
			fill(target,if focus then v.accent else white,if focus then 1 else .11,8*s)
			label(v,target,t("studio." .. target.id),20*v.text,if focus then ink else white,"center")
		end
		return
	end
	local title = if m.typing then m.typing.title else m.capture
	label(v,area(b.x+30*s,b.y+12*s,b.w-60*s,76*s),title,30,white,"center")
	if m.typing then
		label(v,area(b.x+30*s,b.y+86*s,b.w-60*s,68*s),m.typing.text .. "_",30,v.accent,"center")
	end
	for _, target in v.targets do
		if target.kind ~= "grid" then continue end
		local focus = m.typing.sel == target.index
		fill(target,if focus then v.accent else white,if focus then 1 else .11,5*s)
		label(v,target,target.id,20*v.text,if focus then ink else white,"center")
	end
end

function Render.draw(v,m,progress,pageAge)
	Hud = Base
	local ready, changed = Layout.prepareFonts(v)
	if not ready then return end
	-- The new face can change both line breaks and the Compact footer.
	if changed and (v.support or m.confirm or m.typing) then v = Layout.resolve(m,v.vw,v.vh) end
	Hud.set_language(require("cinecam_i18n").lang())
	Hud.long_text(true)
	v.accent = rgb(v.colors.accent)
	local s = v.scale
	if m.open and v.strip then
		local b = v.strip
		fill(b, ink, .97, 12*s)
		local function line(y, text, size, color)
			label(v,area(b.x+18*s,b.y+y*s,b.w-36*s,38*s),text,size*v.text,color)
		end
		if v.previewTitle then
			label(v,v.previewTitle,m.strip.label,20*v.text,white,"center")
			Hud.rect(b.x+18*s,b.y+60*s,b.w-36*s,s,white,.22)
			line(68*v.text,m.strip.value,28,v.accent)
			line(104*v.text,m.strip.desc,18,white)
		else
			line(6,m.strip.label,22,white)
			line(44,m.strip.value,26,v.accent)
			line(82,m.strip.desc,18,white)
		end
		footer(v,white)
	elseif m.open then
		local p = if v.motion and progress then progress else 1
		local age = if v.motion and pageAge and pageAge < .30 then pageAge else nil
		opacity = p*p*(3-2*p)
		if not v.compactList then Hud.rect(0,0,v.vw,v.vh,black,.32*opacity) end
		if p < 1 or age then
			local shift = (1-p)^3*s
			dx = if v.compactList then -112*shift else 0
			dy = if v.compactList then 0 else 76*shift
			Hud = layer
		end
		if v.modal then modal(v,m) else content(v,m,age) end
		Hud = Base
	end
	if m.driveOffer and not m.open then driveOffer(v,m.driveOffer) end
	if m.toast then
		local width = math.min(v.vw-20*s,Layout.measure(v,m.toast,"bold",20)+46*s)
		local b = area((v.vw-width)/2,15*s,width,48*s)
		fill(b,ink,.97,6*s)
		label(v,b,m.toast,20,white,"center")
	end
	if m.open and m.mouse.visible then
		local x, y = m.mouse.x, m.mouse.y
		Hud.line(x,y,x+6*s,y+24*s,white,3*s)
		Hud.line(x,y,x+19*s,y+15*s,white,3*s)
		Hud.line(x+6*s,y+24*s,x+19*s,y+15*s,white,3*s)
	end
	Hud.long_text(false)
end
return Render
