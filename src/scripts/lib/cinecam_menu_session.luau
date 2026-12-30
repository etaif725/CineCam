--!nonstrict
-- Shared browser, confirmation and draft state. No HUD calls or input polling.
local Config = require("cinecam_config")
local Camera = require("cinecam_presets")
local Picture = require("cinecam_picture_presets")
local HudLib = require("cinecam_hud_presets")
local Actions = require("cinecam_preset_actions")
local Preview = require("cinecam_menu_preview")
local Profile = require("cinecam_profile")
local Scenarios = require("cinecam_scenarios")
local I18n = require("cinecam_i18n")
local t = I18n.t
local S = {}
local libs = { camera = Camera, picture = Picture, hud = HudLib }
local memory = {}

function S.endPreview()
	Preview.stop()
	S.strip, S.browser = nil, nil
end

-- The camera and picture libraries share the Presets tab. The HUD library
-- belongs to HUD Studio, so nothing steps into it from there.
local SHARED = { "camera", "picture" }

-- What the vehicle shows now. A HUD is worn per class, so the one last picked
-- is only the answer on foot.
local function liveKey(scope)
	local worn = if scope == "hud" then HudLib.resolve(Preview.context().class) else nil
	return if worn then worn.key else libs[scope].active_key()
end

function S.reset()
	S.endPreview()
	S.actions = false
	S.scope, S.confirm, S.draft, S.typing = "camera", nil, nil, nil
	S.class = Preview.context().class or Scenarios.vehicle_ids()[1]
	memory = {}
	for scope in libs do
		local key = liveKey(scope)
		local group = if key and key:sub(1, 2) == "u:" then "custom" else "builtin"
		memory[scope] = { group = group, [group] = key, selected = key }
	end
end

function S.slots(scope, grouped, cursor)
	local lib, memo = libs[scope], cursor or memory[scope]
	local entries, selected, used = {}, 1, 0
	local live = liveKey(scope)
	local key = if grouped then memo[memo.group] else memo.selected
	for _, p in lib.list() do
		if not p.builtin then used += 1 end
		if not grouped or p.builtin == (memo.group == "builtin") then
			p.active = p.key == live
			table.insert(entries, p)
			if p.key == key then selected = #entries end
		end
	end
	return entries, selected, used
end

function S.select(scope, p)
	if not p then return end
	local memo = memory[scope]
	memo.group = if p.builtin then "builtin" else "custom"
	memo[memo.group], memo.selected = p.key, p.key
end

function S.browse(scope, grouped, dir)
	local list, i = S.slots(scope, grouped)
	if #list > 0 then S.select(scope, list[(i - 1 + dir) % #list + 1]) end
end

function S.candidate(scope, grouped)
	local list, i = S.slots(scope, grouped)
	return list[i]
end

function S.group(scope)
	return memory[scope].group
end

function S.showGroup(scope, group)
	memory[scope].group = group
	local p = S.candidate(scope, true)
	S.select(scope, p)
	return p
end

-- The strip has its own cursor per library and per group. Back leaves the
-- originating selector (or unfinished draft) exactly where the user left it.
local function showPreview(browser, scope, cursor, delta, compare, toast)
	local list, index = S.slots(scope,true,cursor)
	if #list == 0 then
		toast(t("studio.custom") .. "  " .. t("studio.slots",0))
		return
	end
	index = (index-1+delta)%#list+1
	local p = list[index]
	local draft = S.draft and S.scope == scope and p.key == S.draft.key
	local values = if draft then S.draft.values else p.values
	if not Preview.start(if compare then "compare" else scope,if compare then nil else p.key,values) then
		local reason = if scope == "camera" then Preview.context().reason else t("toast.picture_unavailable")
		toast(if reason ~= "" then reason else t("studio.unavailable"))
		return
	end
	cursor[cursor.group] = p.key
	browser[scope], browser.scope, browser.group = cursor, scope, cursor.group
	browser.item, browser.index, browser.count, browser.draft = p,index,#list,draft
	S.browser = browser
	S.strip = if compare then "compare" elseif S.draft then "draft" else "preset"
end

function S.startPreview(scope, p, compare, toast)
	local cursor = table.clone(memory[scope])
	cursor.group = if p.builtin then "builtin" else "custom"
	cursor[cursor.group] = p.key
	showPreview({},scope,cursor,0,compare,toast)
end

function S.movePreview(action,toast)
	local browser = S.browser
	local scope, delta = browser.scope, 0
	local switch = action == "previousTab" or action == "nextTab"
	if switch then
		scope = if scope == "camera" then "picture" else "camera"
	end
	local cursor = table.clone(browser[scope] or memory[scope])
	if switch then
		if not browser[scope] then
			cursor.group = browser.group
			if #S.slots(scope,true,cursor) == 0 then cursor.group = "builtin" end
		end
	elseif action == "up" or action == "down" then
		cursor.group = if cursor.group == "builtin" then "custom" else "builtin"
	elseif action == "right" or action == "left" then
		delta = if action == "right" then 1 else -1
	else return end
	showPreview(browser,scope,cursor,delta,false,toast)
end

-- Only layers the chosen gauge draws. Screens have no pointer hub, and the
-- lamp rail is a single layer.
local function hudLayers(draft)
	if draft.gauge == "lamps" then return { "lamps" } end
	local out = {}
	for _, layer in HudLib.LAYERS do
		if layer == "lamps" and draft.gauge ~= "all" then continue end
		if layer == "hub" and HudLib.shape(draft.values.kit) ~= "round" then continue end
		table.insert(out, layer)
	end
	return out
end

function S.switch(id, dir)
	if id == "library" then
		S.scope = SHARED[(table.find(SHARED, S.scope) or 1) % #SHARED + 1]
	elseif id == "section" and S.draft then
		S.draft.section = (S.draft.section-1+dir)%#S.draft.sections+1
	elseif id == "group" then
		S.showGroup(S.scope, if S.group(S.scope) == "builtin" then "custom" else "builtin")
	elseif id == "gauge" and S.draft then
		local gauges = { "all", "speed", "rpm", "fuel", "nos", "lamps" }
		local at = table.find(gauges, S.draft.gauge or "all") or 1
		S.draft.gauge = gauges[(at - 1 + dir) % #gauges + 1]
		S.draft.sections = nil
	elseif id == "layer" and S.draft then
		local layers = hudLayers(S.draft)
		local at = table.find(layers, S.draft.layer) or 1
		S.draft.layer = layers[(at - 1 + dir) % #layers + 1]
		S.draft.sections = nil
	elseif id == "assign" or id == "clear" then
		local ids = Scenarios.vehicle_ids()
		S.class = ids[((table.find(ids, S.class) or 1) - 1 + dir) % #ids + 1]
	end
end

-- The live editors own the field metadata. A draft only exposes fields
-- actually stored in this record, in small groups that share one save.
local function sections(pages, scope, values)
	local out = {}
	if scope == "hud" then
		S.draft.gauge = S.draft.gauge or "all"
		S.draft.layer = S.draft.layer or "needle"
		if not table.find(hudLayers(S.draft), S.draft.layer) then
			S.draft.layer = if S.draft.gauge == "lamps" then "lamps" else "needle"
		end
		local gauge = S.draft.gauge
		local layer = S.draft.layer
		local prefix = if gauge == "all" or gauge == "lamps" then "" else gauge .. "."
		local scaleLayer = layer == "ticks" or layer == "numbers" or layer == "unit" or layer == "redline"
		local partKey = if scaleLayer then "scale.part"
			elseif layer == "cover" then (if gauge == "all" then "cover.part" else gauge .. ".cover.part")
			else prefix .. layer .. ".part"
		local function row(kind, key, label)
			local help = string.sub(label, 5)
			if help == "x" or help == "y" or help == "size" then help = "place"
			elseif string.sub(help, 1, 6) == "gauge." then help = "gauge_on" end
			return { kind = kind, key = key, id = key, hud = true, label_key = label, desc_key = "desc.hud." .. help }
		end
		local place = { row("choice", "gauge", "hud.gauge") }
		if gauge == "all" then
			for _, name in HudLib.GAUGES do table.insert(place, row("toggle", name .. ".on", "hud.gauge." .. name)) end
		else
			table.insert(place, row("toggle", gauge .. ".on", "hud.gauge_on"))
			table.insert(place, row("number", gauge .. ".x", "hud.x"))
			table.insert(place, row("number", gauge .. ".y", "hud.y"))
			table.insert(place, row("number", gauge .. ".size", "hud.size"))
		end
		return {
			{ label = "hud.section.kit", fields = {
				row("enum", "kit", "hud.kit"),
				row("enum", "scale.part", "hud.scale"),
			} },
			{ label = "hud.section.gauge", fields = place },
			{ label = "hud.section.layer", fields = {
				row("choice", "gauge", "hud.gauge"),
				row("choice", "layer", "hud.layer"),
				row("toggle", prefix .. layer .. ".on", "hud.layer_on"),
				row("enum", partKey, "hud.part"),
				row("color", prefix .. layer .. ".color", "hud.color"),
				row("number", prefix .. layer .. ".opacity", "hud.opacity"),
			} },
		}
	end
	local names = if scope == "picture" then {"grading","picture"}
		else {"framing","look","speed_effects","drift","nitro","burnout","drunk","combat"}
	for _, name in names do
		local group
		for _, item in pages[name].items do
			if not item.key or values[item.key] == nil or not table.find(libs[scope].KEYS,item.key) then continue end
			if not group or #group.fields == 4 then
				group = { label = if group then item.label_key else pages[name].title_key, fields = {} }
				table.insert(out,group)
			end
			table.insert(group.fields,item)
		end
	end
	return out
end

function S.rows(pages)
	local out, scope = {}, S.scope
	local saveHelp = if scope == "camera" then "studio.impact" elseif scope == "hud" then "desc.hud_save" else "desc.picture_save"
	local function add(id, label, value, desc)
		table.insert(out, { id = id, kind = if value then "choice" else "command", label_key = label,
			value = value, desc_key = desc or label })
	end
	local function named(id, label, p, desc)
		table.insert(out, { id = id, kind = "command", label = t(label,p.name), desc_key = desc })
	end
	local newLabel = if scope == "picture" then "row.picture_new" elseif scope == "hud" then "row.hud_new" else "row.save_as_new"
	if S.draft then
		local draft = S.draft
		draft.sections = draft.sections or sections(pages,scope,draft.values)
		local group = draft.sections[draft.section]
		if group then
			if #draft.sections > 1 then
				add("section","row.section",t(group.label) .. "  " .. draft.section .. "/" .. #draft.sections,"desc.section")
			end
			for _,field in group.fields do table.insert(out,field) end
		end
		named("save", "row.save_to", S.draft, saveHelp)
		add("new",newLabel,nil,"desc.create")
		return out
	end
	local slots, index, used = S.slots(scope, true)
	local p = slots[index]
	if S.actions and p then
		if not p.builtin then
			named("rename","row.rename",p,"desc.rename")
			add("new",newLabel,nil,"desc.create")
		elseif libs[scope].builtin_overrides()[p.key] then
			add("restore","row.restore_factory",nil,"desc.restore_factory")
		end
		if scope == "camera" or scope == "hud" then
			add("assign","row.assign_class",Scenarios.label(S.class),"desc.assign_class")
			add("clear","row.clear_class",Scenarios.label(S.class),"desc.clear_class")
			if scope == "camera" and Camera.override_key() then
				add("force","row.force",nil,"desc.force")
			end
		end
		if #out > 0 then return out end
	end
	if p then
		local id = if scope == "camera" then "preset" elseif scope == "hud" then "hud_preset" else "picture_preset"
		table.insert(out, { kind = id .. "_cycle", id = id, label_key = "row." .. id, desc_key = "desc.apply" })
	end
	if scope ~= "hud" then add("library", "row.library", t("tab." .. scope), "desc.library") end
	-- Show the destination by name, even when a built-in is active. The
	-- current group is in the page heading. Delete fits on the first screen.
	local custom = S.group(scope) == "custom"
	table.insert(out, { id = "group", kind = "choice", desc_key = "desc.group",
		label = if custom then t("studio.builtin") else t("studio.custom") .. "  " .. t("studio.slots", used) })
	if p and not p.builtin then
		named("delete", "row.delete", p, if scope == "picture" then "desc.picture_delete" elseif scope == "hud" then "desc.hud_delete" else "desc.delete")
	end
	if not p or p.builtin and scope ~= "hud" then add("new",newLabel,nil,"desc.create") end
	if p then
		add("edit", "row.edit", nil, "desc.edit")
		-- A HUD has no live edits outside the editor, so there is nothing to save here.
		if scope == "hud" then add("new",newLabel,nil,"desc.create")
		else named("save", "row.save_to", p, saveHelp) end
		if scope == "camera" or scope == "hud" or not p.builtin or libs[scope].builtin_overrides()[p.key] then
			add("actions","studio.actions",nil,"desc.actions")
		end
	end
	return out
end

function S.ask(text, accept)
	S.confirm = { text = text, sel = 2, accept = accept }
end

local function same(a, b)
	if not a or not b or a.key ~= b.key or a.name ~= b.name then return false end
	for key, value in a.values do if b.values[key] ~= value then return false end end
	for key, value in b.values do if a.values[key] ~= value then return false end end
	return true
end

function S.leave(fn)
	if S.draft and not same(S.draft, S.draft.source) then
		S.ask(t("studio.discard"), function() S.draft = nil fn() end)
	else
		S.draft = nil
		fn()
	end
end

function S.name(title, text, submit, hex)
	local job = { title = title, text = text, submit = submit, hex = hex, replace = true, cols = 9, sel = 1, keys = {} }
	local chars = if hex then "0123456789ABCDEF" else "abcdefghijklmnopqrstuvwxyz0123456789-_"
	for ch in chars:gmatch(".") do table.insert(job.keys, ch) end
	job.count = #job.keys
	for _, id in (if hex then { "erase", "confirm", "cancel" } else { "space", "case", "erase", "confirm", "cancel" }) do
		table.insert(job.keys, t("studio." .. id))
	end
	S.typing = job
end

function S.type(action, ch)
	local job = S.typing
	if action == "grid" then
		ch = job.keys[job.sel]
		if job.sel > job.count then
			if ch == t("studio.case") then
				job.upper = not job.upper
				for i = 1, 26 do job.keys[i] = if job.upper then job.keys[i]:upper() else job.keys[i]:lower() end
				return
			elseif ch == t("studio.space") then ch = " "
			elseif ch == t("studio.erase") then action = "erase"
			elseif ch == t("studio.confirm") then action = "confirm"
			else action = "cancel" end
		end
	end
	if action == "confirm" then
		if job.submit(job.text) then S.typing = nil end
	elseif action == "cancel" then S.typing = nil
	elseif action == "erase" then
		job.text = if job.replace then "" else job.text:gsub("[^\128-\191][\128-\191]*$", "")
		job.replace = false
	elseif ch then
		local _, n = job.text:gsub("[^\128-\191]", "")
		if job.replace or n < (if job.hex then 6 else 32) then
			job.text = if job.replace then ch else job.text .. ch
			job.replace = false
		end
	end
end

function S.command(scope, op, candidate, done, toast)
	local context = Preview.context()
	local lib = libs[scope]
	local source = if S.draft then S.draft.source elseif candidate then Actions.get(scope, candidate.key) else nil
	local key = source and source.key
	if not source and op ~= "new" then return end
	if source and source.builtin and (op == "delete" or op == "rename") then
		toast(t(if op == "delete" then "toast.no_delete" else "toast.builtin_names"))
		return
	end
	if op == "edit" then
		S.draft = Actions.get(scope, key)
		S.draft.section = 1
		S.draft.source, S.draft.revision = source, Profile.revision()
		done(op)
		return
	end
	local revision = if S.draft then S.draft.revision else Profile.revision()
	local class = if op == "apply" then context.class else S.class
	local active, forced = lib.active_key(), Camera.override_key()
	-- A new HUD starts from the one on show.
	local values = if S.draft then table.clone(S.draft.values)
		elseif scope == "hud" and source then table.clone(source.values) else Actions.live(scope)
	local function commit(name)
		local now = Preview.context()
		local changed = scope == "camera" and (context.vehicle ~= now.vehicle or context.class ~= now.class or forced ~= Camera.override_key())
		if revision ~= Profile.revision() or (source and not same(source, Actions.get(scope, key)))
			or ((op == "apply" or op == "restore" or op == "delete") and (changed or active ~= lib.active_key()))
			or (op == "apply" and ((scope == "camera" and not now.canApply) or (scope == "picture" and not now.picture))) then
			toast(t("studio.stale"))
			return false
		end
		local index
		if op == "delete" then index = select(2,S.slots(scope,true)) end
		local ok, msg, id = Actions.run(scope, op, key, { class = class, values = values, name = name, confirmed = true })
		toast(msg)
		if ok then
			S.draft = nil
			if op == "delete" then
				local memo = memory[scope]
				memo.custom, memo.selected = nil, lib.active_key() or memo.builtin
				local remaining = S.slots(scope,true)
				S.select(scope,remaining[math.min(index,#remaining)])
			else S.select(scope, Actions.get(scope, id)) end
			done(op)
		end
		return ok
	end
	if op == "new" or op == "rename" then
		S.name(t(if op == "new" then "studio.create" else "studio.rename"),
			if op == "new" then lib.next_default_name() else source.name, commit)
		return
	end
	if op == "apply" then
		if scope == "camera" then
			if not context.canApply then toast(context.reason) return end
			if forced then toast(t("studio.forced") .. ": " .. I18n.quoted(Camera.override_label())) return end
		elseif scope == "picture" and not context.picture then toast(t("toast.picture_unavailable")) return end
		return commit()
	end
	local text = I18n.quoted(source.name)
	if op == "delete" then
		local refs = Actions.references(scope, key)
		if #refs > 0 then text ..= ". " .. t("studio.references") .. ": " .. table.concat(refs, ", ") end
	elseif op == "save" or op == "restore" then
		if scope == "camera" then text ..= ". " .. t("studio.impact") end
		if op == "restore" and key == active and lib.modified() then text ..= " " .. t("studio.replace") end
	elseif op == "assign" or op == "clear" then
		text = I18n.quoted(Scenarios.label(class)) .. ": " .. I18n.quoted(if op == "clear" then Scenarios.class_preset_label(class) else source.name)
	end
	local label = ({ assign = "row.assign_class", clear = "row.clear_class", force = "row.force" })[op] or "studio." .. op
	local prefix = if op == "delete" or op == "save" or op == "restore" then t("tab." .. scope) .. " / " else ""
	S.ask(prefix .. t(label) .. ": " .. text, commit)
end

return S
