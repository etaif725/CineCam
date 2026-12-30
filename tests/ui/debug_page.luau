-- Debug page
start_driving()

require("cinecam_menu").open("debug")
tick(2)
check(draws.texts >= 18, string.format("debug page draws its live rows (%d texts)", draws.texts))
local Report = require("cinecam_report")
check(world.storage.bug_report == nil and world.storage.bug_send == nil, "a ride collects nothing until the player records a session")
Report.error("ignored before record")
check(Report.start() == true and world.storage.bug_report == nil, "Record session starts collecting and does not save yet")
check(Report.send() == false, "Send report waits until recording is stopped")
tick(8)
check(Report.stop() == true and type(world.storage.bug_report) == "table" and world.storage.bug_send == nil, "Stop recording keeps the session ready and does not send it")
check(type(world.storage.bug_report.settings) == "table" and type(world.storage.bug_report.debug) == "table", "the saved report includes settings and debug rows")
check(world.storage.bug_report.errors == nil or #world.storage.bug_report.errors == 0, "errors from before Record session are not kept")
local queued, message = Report.send()
check(queued == true and world.storage.bug_send == true, "Send report queues the stopped recording")
if TEST_V3 then
	check(Report.status() == "Report queued" and message:find(Report.status(), 1, true) == 1,
		"status and toast acknowledge queuing, not delivery")
end
Report.clear_saved()
Config.set("ui_lang", "es")
Report.start()
check(Report.stop() == true and world.storage.bug_report.lang == "es", "a Spanish session still records the player language")
local presetName = if TEST_V3 then "Vanilla close" else "Cinematic chase"
check(world.storage.bug_report.preset_name == presetName, "the saved report keeps the camera name in English: " .. tostring(world.storage.bug_report.preset_name))
check(string.find(tostring(world.storage.bug_report.debug.camera or ""), "Sedan", 1, true) ~= nil, "the saved debug rows stay in English: " .. tostring(world.storage.bug_report.debug.camera))
Config.set("ui_lang", "en")
Report.clear_saved()
check(world.storage.bug_report == nil and world.storage.bug_send == nil, "clearing a saved report removes the queued session")
require("cinecam_menu").close()

if TEST_V3 then
	local Features = require("cinecam_features")
	local original = Features.status
	local state = "blocked"
	Features.status = function(key) return state .. ": " .. key end
	local expected = {
		camera_live = "camera calibration director overrides braking rumble drunk",
		navigation_live = "route arrows road signals hazards hud sensors",
		drive_live = "drive offer traffic parking",
		effects_live = "picture filmmaker smoke drift trails nitro crash",
		settings_live = "studio profile input display preview picture_preset hud_class",
	}
	for page, keys in expected do
		Menu.open(page)
		for _, nextState in {"blocked", "active"} do
			state = nextState
			local _, m = Menu.view()
			local ids = {}
			for _, row in m.rows do
				local key = assert(row.id:match("^live_(.+)$"), row.id)
				assert(row.kind == "info" and row.value == Features.status(key), page .. "/" .. key)
				table.insert(ids, key)
			end
			assert(table.concat(ids, " ") == keys, page)
		end
		check(true, page .. " updates every reading without reopening")
	end
	Menu.close()
	Features.status = original
end

-- Distinguish inline values from the same text in the detail pane.
local Hud = require("cinecam_hud")
local Render = require("cinecam_menu_render")
local original = Hud.text
Config.set("ui_reduce_motion",true)
for _,overlay in {true,false} do
	world.ui_overlay = overlay
	tick(2)
	for _,style in {"sidepanel","blueprint"} do
		Config.set("ui_layout",style)
		for _,page in {"camera_debug","route_debug"} do
			Menu.open(page)
			tick(2)
			local _,m = Menu.view()
			m.rows[1].value = "ready"
			m.rows[2].value = "boom 100%, clear | rise 0.0 m, lift 0.0 m"
			m.sel = 2
			local v = require("cinecam_menu_layout").resolve(m,1920,1080)
			local hovered,focused = v.rows[1],v.rows[2]
			m.mouse = {visible=true,x=hovered.x+10,y=hovered.y+10}
			local seen = {}
			Hud.text = function(x,y,str,c,...)
				local b = if str == "ready" then hovered elseif str == "boom 100%" then focused else nil
				if b and x >= b.valueX-1 and x < b.right and y >= b.y and y < b.y+b.h then
					seen[str] = c[1] == 1 and c[2] == 1 and c[3] == 1
				end
				return original(x,y,str,c,...)
			end
			world.ticks += 1
			Hud.begin(1/60)
			Render.draw(v,m)
			Hud.finish()
			Hud.text = original
			check(v.kit ~= overlay and seen.ready and seen["boom 100%"],
				style.."/"..page.." hover and focus keep white inline readings")
			Menu.close()
		end
	end
end
