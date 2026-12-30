--!nonstrict
-- Device presentation only. Input ownership and action availability live in Menu.
local Studio = require("cinecam_studio")
local Config = require("cinecam_config")
local Prompts = {}

local padNames = {
	ps5 = { a = "cross", b = "circle", x = "square", y = "triangle", lb = "l1", rb = "r1",
		lt = "l2", rt = "r2", ls = "l3", rs = "r3" },
	xbox = { cross = "a", circle = "b", square = "x", triangle = "y", l1 = "lb", r1 = "rb",
		l2 = "lt", r2 = "rt", l3 = "ls", r3 = "rs" },
}
local captions = { shift_tab = "Shift+Tab", left_click = "LMB", right_click = "RMB" }

function Prompts.device(device)
	local style = Config.get("ui_button_style")
	if Studio.prompts[style] then return style end
	return if Studio.prompts[device] then device else "xbox"
end

-- Optional key/bind overrides support remapped actions without substituting an
-- unrelated default glyph when a key is absent from the kit.
function Prompts.resolve(device, action)
	local id = action.id
	local index = table.find(Studio.actionOrder, id)
	local bind = action.bind
	local key = action.key
	if id == "close" and not key and not bind then
		local menu = Config.get("menu_key")
		if menu and ((device == "pc" and menu.kind == "key" and menu.code ~= 0x71)
			or (device ~= "pc" and menu.kind == "pad")) then
			bind = menu
		else
			key = if device == "pc" then "esc" else Studio.prompts[device][2]
		end
	end
	if bind then
		key = if bind.kind == "pad" then bind.name else Config.bind_label(bind)
	end
	local default = not key and index
	if default then key = Studio.prompts[device][index] end
	if not key then return { id = id, label = action.label, w = 0, h = 0 } end
	local name = string.gsub(string.lower(tostring(key)), "[ +]", "_")
	if padNames[device] then name = padNames[device][name] or name end
	local asset = Studio.assets["prompts/" .. device .. "/" .. name]
	local caption = captions[name] or (if asset then string.upper(name) else tostring(key))
	return {
		id = id, label = action.label or "", caption = caption,
		path = if default then Studio.prompt(device, id) elseif asset then asset.path else nil,
		w = if asset then asset.w else math.clamp(#caption * 12 + 20, 38, 150),
		h = if asset then asset.h else 36,
	}
end

return Prompts
