-- Resolve actual menu content, not the reference fixture's static hit map.
start_driving("auto")
local Layout = require("cinecam_menu_layout")
local Render = require("cinecam_menu_render")
local Prompts = require("cinecam_menu_prompts")
local Hud = require("cinecam_hud")
local I18n = require("cinecam_i18n")
local count, peak = 0, 0
local sizes = { {1280,720}, {1920,1080}, {3840,2160}, {3440,1440} }
for _, overlay in { true, false } do
	world.ui_overlay = overlay
	tick(2)
	for _, lang in I18n.LANGS do
		Config.set("ui_lang",lang)
		local expectKit = not overlay or I18n.sheet(lang)
		for _, size in { "small", "normal", "large" } do
			Config.set("ui_text_size",size)
			for _, page in { "home","presets","camera","picture","hud","navigation","drive","settings" } do
				Menu.open(page)
				local _, model = Menu.view()
				for _, row in model.rows do
					assert(not row.label:match("^row%.") and not row.desc:match("^desc%."),row.id)
				end
				for _, style in Config.schema("ui_layout").options do
					Config.set("ui_layout",style)
					for _, theme in Config.schema("ui_theme").options do
						Config.set("ui_theme",theme)
						for _, resolution in sizes do
							local w, h = table.unpack(resolution)
							local v = Layout.resolve(model,w,h)
							assert(v.kit == expectKit and v.style == style and v.theme == theme)
							assert(#v.rows > 0 and #v.tabs > 0 and #v.footer > 0)
							for _, b in v.targets do
								assert(b.x >= 0 and b.y >= 0 and b.w > 0 and b.h > 0 and b.x+b.w <= w+.01 and b.y+b.h <= h+.01, style .. "/" .. b.id)
								local hit = v.hit(b.x+b.w/2,b.y+b.h/2)
								assert(hit and hit.kind == b.kind and hit.id == b.id,style .. "/" .. page .. "/" .. b.id)
							end
							count += 1
							if w == 1920 and (lang == "en" or theme == "cinecam") then
								-- The kit deliberately skips a second draw in one game frame.
								world.ticks += 1
								Hud.begin(1/60)
								Render.draw(v,model)
								peak = math.max(peak,Hud.sprite_count())
								Hud.finish()
							end
						end
					end
				end
			end
		end
	end
end
check(count == 24192, "all 24,192 layout, theme, page, language, size, resolution and HUD combinations")
check(peak > 0 and peak < 360, "peak measured kit use below cap: " .. peak)
for _, device in {"pc","xbox","ps5"} do
	Config.set("ui_button_style",device)
	check(Prompts.device("pc") == device and Prompts.resolve(device,{id="preview"}).path ~= nil,device .. " preview glyph")
end
check(Prompts.resolve("pc",{id="close",bind={kind="key",code=0x78}}).caption == "F9","unmapped F9 gets its actual keycap")
