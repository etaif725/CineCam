"""Draw the vehicle HUD to images, from the calls the mod makes in game.

python tools/render_hud.py OUT_FOLDER [kit]

Runs the real compositor in the test world, records every overlay sprite and
rebuilds the picture from the shipped atlases. Sampling is plain bilinear with
no mipmaps, so thin lines break up here if they would break up on screen.
"""
from __future__ import annotations

import glob
import os
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
SCRIPTS = ROOT / "src/scripts"
sys.path.insert(0, str(ROOT / "tests"))
import run as harness  # noqa: E402

SCENES = r'''
local Hud = require("cinecam_hud")
local Presets = require("cinecam_hud_presets")
local Instruments = require("cinecam_instruments")
local scene
Hud.image_crop = function(path, x, y, w, h, u, v, u2, v2, tint, a)
	print(string.format("DRAW\t%s\t%s\t%.3f\t%.3f\t%.3f\t%.3f\t%.6f\t%.6f\t%.6f\t%.6f\t%.4f\t%.4f\t%.4f\t%.4f",
		scene, path, x, y, w, h, u, v, u2, v2, tint[1], tint[2], tint[3], a))
	return true
end
local widths = { small = 410, normal = 510, large = 620 }
for _, kit in Presets.KITS do
	local values = Presets.factory(kit)
	local unit = if Instruments.has_knots(values) then "kts" else "mph"
	local top = require("cinecam_hud_parts").kits[kit].speed[unit]
	local function road(name, w, h, size, nos, state)
		scene = kit .. "|" .. name .. "|" .. w .. "x" .. h
		state.time, state.unit, state.width = 0, unit, widths[size]
		state.ratios = { rpm = state.rpm, fuel = state.fuel, nos = nos }
		Instruments.draw(values, state, w, h, {})
		print("COUNT", scene, Instruments.sprites)
	end
	road("driving", 1920, 1080, "normal", nil, { speed = top * 0.5, rpm = 0.5, fuel = 0.7, gear = "D", leftOn = true })
	road("everything", 1920, 1080, "large", 0.6, { speed = top, rpm = 1, fuel = 0.1, gear = "R", leftOn = true, rightOn = true,
		hazardOn = true, lowFuel = true, nosOn = true, warning = "red" })
	road("parked", 1920, 1080, "small", nil, { speed = 0, rpm = 0, fuel = 0, gear = "N" })
	road("4k", 3840, 2160, "normal", 1, { speed = top * 0.25, rpm = 0.25, fuel = 1, gear = "D" })
	scene = kit .. "|preview|700x500"
	Instruments.preview(values, { still = true, vw = 700, vh = 500 }, { x = 12, y = 12, w = 676, h = 476 }, {})
end
'''


def record() -> list[str]:
    return run_scenes(SCENES)


def run_scenes(scenes: str) -> list[str]:
    paths = glob.glob(str(SCRIPTS / "lib" / "*.luau")) + [str(SCRIPTS / "cinecam.luau")]
    paths += glob.glob(str(ROOT / "tests/vendor/*.luau"))
    sources = {Path(p).stem: harness.read(p) for p in paths}
    sources["cinecam_main"] = sources.pop("cinecam")
    modules = "\n".join(f"__modules[{n!r}] = function()\n{src}\nend" for n, src in sources.items())
    world = harness.read(str(ROOT / "tests/world.luau"))
    end = "\n\tend)()\nend\n"
    text = harness.LOADER + "local __harness = (function()\n" + world + "\n\t;(function()\n" + scenes + end
    text += "end)()\n" + modules + "\n__harness(require)\n"
    with tempfile.TemporaryDirectory() as folder:
        path = os.path.join(folder, "render.luau")
        Path(path).write_text(text, encoding="utf-8")
        done = subprocess.run([str(ROOT / ".tools/luau.exe"), path], capture_output=True, text=True, encoding="utf-8")
    if done.returncode:
        raise SystemExit(done.stdout[-1500:] + done.stderr)
    return done.stdout.splitlines()


def road(size) -> Image.Image:
    """A stand-in street: bright upper half, grey tarmac and a lane line."""
    w, h = size
    im = Image.new("RGB", size, (116, 118, 120))
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, w, h * 0.45), fill=(176, 190, 204))
    d.polygon([(w * 0.70, h), (w * 0.73, h), (w * 0.52, h * 0.45), (w * 0.515, h * 0.45)], fill=(214, 190, 96))
    d.rectangle((w * 0.86, h * 0.40, w, h * 0.62), fill=(84, 104, 72))
    return im.filter(ImageFilter.GaussianBlur(w / 160)).convert("RGBA")


def main() -> None:
    out = Path(sys.argv[1])
    only = sys.argv[2] if len(sys.argv) > 2 else None
    out.mkdir(parents=True, exist_ok=True)
    atlases, scenes, bounds = {}, {}, {}
    for line in record():
        if line.startswith("COUNT"):
            print(line)
        if not line.startswith("DRAW"):
            continue
        _, scene, path, *nums = line.split("\t")
        if only and not scene.startswith(only + "|"):
            continue
        x, y, w, h, u, v, u2, v2, r, g, b, a = map(float, nums)
        size = tuple(map(int, scene.split("|")[2].split("x")))
        if scene not in scenes:
            scenes[scene] = road(size)
        atlas = atlases.setdefault(path, Image.open(SCRIPTS / path).convert("RGBA").convert("RGBa"))
        # The overlay clips to whole pixels, then samples the atlas at each centre.
        left, top = round(x), round(y)
        cw, ch = max(1, round(x + w) - left), max(1, round(y + h) - top)
        kx, ky = (u2 - u) * atlas.width / w, (v2 - v) * atlas.height / h
        piece = atlas.transform((cw, ch), Image.Transform.AFFINE,
            (kx, 0, u * atlas.width + (left - x) * kx, 0, ky, v * atlas.height + (top - y) * ky), Image.Resampling.BILINEAR)
        piece = piece.convert("RGBA")
        bands = [band.point(lambda p, k=k: int(p * k + 0.5)) for band, k in zip(piece.split(), (r, g, b, a))]
        if left < 0 or top < 0 or left + cw > size[0] or top + ch > size[1]:
            print(f"OFF SCREEN {scene}: {left},{top} {cw}x{ch}")
        scenes[scene].alpha_composite(Image.merge("RGBA", bands), (max(0, left), max(0, top)))
        x0, y0, x1, y1 = bounds.get(scene, (left, top, left + cw, top + ch))
        bounds[scene] = (min(x0, left), min(y0, top), max(x1, left + cw), max(y1, top + ch))
    crops = {}
    for scene, im in scenes.items():
        kit, name, _ = scene.split("|")
        x0, y0, x1, y1 = bounds[scene]
        pad = 30
        crop = im.crop((max(0, x0 - pad), max(0, y0 - pad), min(im.width, x1 + pad), min(im.height, y1 + pad)))
        crop.convert("RGB").save(out / f"{kit}-{name}.png")
        crops.setdefault(name, []).append(crop.convert("RGB"))
        if name == "driving":
            im.convert("RGB").save(out / f"{kit}-screen.png")
    # One sheet per scene, three kits across in KITS order.
    for name, images in crops.items():
        w, h = max(im.width for im in images), max(im.height for im in images)
        sheet = Image.new("RGB", (w * 3, h * -(-len(images) // 3)), (116, 118, 120))
        for i, im in enumerate(images):
            sheet.paste(im, (i % 3 * w, i // 3 * h))
        sheet.save(out / f"sheet-{name}.png")


if __name__ == "__main__":
    main()
