"""Draw HUD Studio pages to images, from the overlay calls the F2 menu makes.

python tools/render_menu.py OUT_FOLDER [layout] [lang]

Runs the real menu in the test world, records every vise.ui call and rebuilds
the frame with the shipped fonts, plates and atlases. Use it to look at a page
before the game does: text over text and art in the wrong place show up here.
"""
from __future__ import annotations

import sys
from functools import lru_cache
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

from render_hud import SCRIPTS, road, run_scenes

SCENES = r'''
start_driving("auto")
local Session = require("cinecam_menu_session")
local HudPresets = require("cinecam_hud_presets")
local Hud = require("cinecam_hud")
local ui, fonts = vise.ui, {}
local recording = false
local function out(...)
	if not recording then return end
	local parts = { ... }
	for i, v in parts do parts[i] = if type(v) == "number" then string.format("%.4f", v) else tostring(v) end
	print(table.concat(parts, "\t"))
end
for key, handle in world.fonts or {} do
	local path, px = string.match(key, "^(.*):(%d+)$")
	fonts[handle] = { path, tonumber(px) }
end
ui.load_font = function(path, px)
	-- Stay clear of the handles the world gave out while the mod loaded.
	local handle = 1000
	while fonts[handle] do handle += 1 end
	fonts[handle] = { path, px }
	return handle
end
ui.draw_rect = function(x, y, w, h, r, g, b, a, round) out("RECT", x, y, w, h, r, g, b, a, round or 0) end
ui.draw_rect_outline = function(x, y, w, h, r, g, b, a, round) out("BORDER", x, y, w, h, r, g, b, a, round or 0) end
ui.draw_line = function(x, y, u, v, r, g, b, a, t) out("LINE", x, y, u, v, r, g, b, a, t) end
ui.draw_text = function(x, y, s, r, g, b, a, font)
	local f = fonts[font] or { "cinecam_fonts/studio/Inter-Regular.ttf", 20 }
	out("TEXT", x, y, s, r, g, b, a, f[1], f[2])
end
ui.draw_image = function(path, x, y, w, h, r, g, b, a) out("IMAGE", path, x, y, w, h, r, g, b, a) return true end
ui.push_clip_rect = function(x, y, w, h) out("CLIP", x, y, w, h) end
ui.pop_clip_rect = function() out("POP") end
Config.set("ui_reduce_motion", true)
Config.set("ui_lang", LANG)
if LANG == "ru" or LANG == "uk" then Hud.overlay = function() return true end end

local function shot(name)
	tick(3)
	print("SCENE", name)
	recording = true
	tick(1)
	recording = false
end
local function choose(id)
	for _ = 1, 24 do
		local _, m = Menu.view()
		if m.rows[m.sel].id == id then return true end
		press(0x28)
	end
	error("no row " .. id)
end
for _, layout in Config.schema("ui_layout").options do
	if ONLY ~= "" and layout ~= ONLY then continue end
	Config.set("ui_layout", layout)
	Menu.open("hud")
	choose("hud_preset")
	shot(layout .. "-1-studio")
	choose("presets")
	press(0x0D)
	press(0x27)
	press(0x27)
	shot(layout .. "-2-library")
	Session.command("hud", "edit", Session.candidate("hud", true), function() end, function() end)
	shot(layout .. "-3-kit")
	Session.draft.gauge, Session.draft.section, Session.draft.sections = "speed", 2, nil
	choose("speed.size")
	shot(layout .. "-4-gauge")
	Session.draft.gauge, Session.draft.section, Session.draft.sections = "rpm", 3, nil
	Session.draft.values["rpm.needle.color"] = "#3DDC97"
	choose("rpm.needle.color")
	shot(layout .. "-5-layer")
	Session.draft = nil
	Menu.close()
	Menu.open("signals")
	shot(layout .. "-6-navigation")
	Menu.close()
end
'''


@lru_cache(maxsize=None)
def image(path: str) -> Image.Image:
    return Image.open(SCRIPTS / path).convert("RGBA").convert("RGBa")


@lru_cache(maxsize=None)
def font(path: str, px: float):
    probe = ImageFont.truetype(str(SCRIPTS / path), 1000)
    ascent, descent = probe.getmetrics()
    # The overlay sizes a face by its full line height.
    return ImageFont.truetype(str(SCRIPTS / path), px * 1000 / (ascent + descent))


def ink(values, alpha) -> tuple[int, ...]:
    return tuple(round(max(0, min(1, float(v))) * 255) for v in (*values, alpha))


def shape(frame: Image.Image, box, draw) -> None:
    """Draw at four times the size on a cut-out, then blend it in."""
    x0, y0 = max(0, int(box[0]) - 2), max(0, int(box[1]) - 2)
    x1, y1 = min(frame.width, int(box[2]) + 3), min(frame.height, int(box[3]) + 3)
    if x1 <= x0 or y1 <= y0:
        return
    k = 4 if (x1 - x0) * (y1 - y0) < 700_000 else 1
    layer = Image.new("RGBA", ((x1 - x0) * k, (y1 - y0) * k))
    draw(ImageDraw.Draw(layer), lambda x, y: ((x - x0) * k, (y - y0) * k), k)
    if k > 1:
        layer = layer.convert("RGBa").resize((x1 - x0, y1 - y0), Image.Resampling.BOX).convert("RGBA")
    frame.alpha_composite(layer, (x0, y0))


def paint(frame: Image.Image, op: str, args: list[str], clip) -> None:
    if op in ("RECT", "BORDER"):
        x, y, w, h, r, g, b, a, radius = map(float, args)
        color = ink((r, g, b), a)

        def draw(d, at, k):
            box = (*at(x, y), *at(x + w, y + h))
            corner = min(radius, w / 2, h / 2) * k
            if op == "RECT":
                d.rounded_rectangle(box, corner, fill=color)
            else:
                d.rounded_rectangle(box, corner, outline=color, width=k)
        if w > 0 and h > 0:
            shape(frame, (x, y, x + w, y + h), draw)
    elif op == "LINE":
        x, y, u, v, r, g, b, a, t = map(float, args)
        box = (min(x, u) - t, min(y, v) - t, max(x, u) + t, max(y, v) + t)
        shape(frame, box, lambda d, at, k: d.line((at(x, y), at(u, v)), fill=ink((r, g, b), a), width=max(1, round(t * k))))
    elif op == "TEXT":
        x, y, text, r, g, b, a, path, px = args
        face = font(path, float(px))
        layer = Image.new("RGBA", frame.size)
        ImageDraw.Draw(layer).text((float(x), float(y)), text, font=face, fill=ink((r, g, b), a), anchor="la")
        frame.alpha_composite(layer)
    elif op == "IMAGE":
        path, *nums = args
        x, y, w, h, r, g, b, a = map(float, nums)
        art = image(path)
        left, top, right, bottom = clip or (round(x), round(y), round(x + w), round(y + h))
        if right <= left or bottom <= top:
            return
        kx, ky = art.width / w, art.height / h
        piece = art.transform((right - left, bottom - top), Image.Transform.AFFINE,
            (kx, 0, (left - x) * kx, 0, ky, (top - y) * ky), Image.Resampling.BILINEAR).convert("RGBA")
        bands = [band.point(lambda p, k=k: int(p * k + 0.5)) for band, k in zip(piece.split(), (r, g, b, a))]
        frame.alpha_composite(Image.merge("RGBA", bands), (max(0, left), max(0, top)), (max(0, -left), max(0, -top)))


def main() -> None:
    out = Path(sys.argv[1])
    only = sys.argv[2] if len(sys.argv) > 2 else ""
    lang = sys.argv[3] if len(sys.argv) > 3 else "en"
    out.mkdir(parents=True, exist_ok=True)
    frame, name, clip = None, None, None
    street = road((1920, 1080))

    def save():
        if frame is not None:
            frame.convert("RGB").save(out / f"{name}{'' if lang == 'en' else '-' + lang}.png")
            print(name)

    for line in run_scenes(SCENES.replace("ONLY", repr(only)).replace("LANG", repr(lang))):
        op, *args = line.split("\t")
        if op == "SCENE":
            save()
            frame, name, clip = street.copy(), args[0], None
        elif op == "CLIP":
            x, y, w, h = map(float, args)
            clip = tuple(map(round, (x, y, x + w, y + h)))
        elif op == "POP":
            clip = None
        elif frame is not None:
            paint(frame, op, args, clip)
    save()


if __name__ == "__main__":
    main()
