"""Shrink every shipped picture and Studio font without a visible change.

python -m pip install pyoxipng imagequant fonttools scikit-image
python tools/shrink_assets.py

Run it after adding or regenerating art. A picture becomes a 256-color PNG only
when libimagequant rates it 92 or better, it still looks the same over black
and white, and the file gets at least a tenth smaller. Anything else is packed
losslessly. Sizes in pixels never change, because atlas coordinates are baked
into Luau. VISE reads PNG, JPEG, BMP and GIF, so WebP and DDS are not options.
"""
from __future__ import annotations

import io
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

try:
    import imagequant
    import numpy as np
    import oxipng
    from fontTools import subset
    from fontTools.ttLib import TTFont
    from PIL import Image
    from skimage.metrics import structural_similarity
except ImportError as missing:
    raise SystemExit(f"{missing}. Run: python -m pip install pyoxipng imagequant fonttools scikit-image")

ROOT = Path(__file__).resolve().parents[1]
UI = ROOT / "src/scripts/cinecam_ui"
FONTS = ROOT / "src/scripts/cinecam_fonts/studio"
QUALITY = 92
SIMILAR = 0.97
# Latin, Cyrillic, punctuation, currency, arrows, math and shapes.
LETTERS = [(0x20, 0x24F), (0x2B0, 0x36F), (0x400, 0x52F), (0x1E00, 0x1EFF), (0x2000, 0x206F), (0x20A0, 0x20CF),
    (0x2100, 0x214F), (0x2190, 0x21FF), (0x2200, 0x22FF), (0x25A0, 0x25FF), (0xFB00, 0xFB06), (0xFFFD, 0xFFFD)]


def pack(png: bytes) -> bytes:
    """Lossless. Color under clear pixels stays, because the overlay blends neighbors."""
    small = oxipng.optimize_from_memory(png, level=5, strip=oxipng.StripChunks.all(), optimize_alpha=False)
    return min(png, small, key=len)


def similarity(old: Image.Image, new: Image.Image) -> float:
    """The worse of two backgrounds, counted only where there is art."""
    a, b = (np.asarray(im, dtype=np.float32) for im in (old, new))
    art = a[..., 3] > 0
    if min(old.size) < 7 or not art.any():
        return 0.0
    worst = 1.0
    for ground in (0, 255):
        flat = [im[..., :3] * (im[..., 3:] / 255) + ground * (1 - im[..., 3:] / 255) for im in (a, b)]
        _, full = structural_similarity(*flat, channel_axis=2, data_range=255, full=True)
        worst = min(worst, float(full.mean(axis=2)[art].mean()))
    return worst


def shrink(png: bytes, lossless: bool = False) -> bytes:
    best = pack(png)
    with Image.open(io.BytesIO(png)) as source:
        # A second pass over a 256-color picture would lose a little more each time.
        if lossless or source.mode == "P":
            return best
        full = source.convert("RGBA")
    try:
        reduced = imagequant.quantize_pil_image(full, min_quality=QUALITY, max_quality=100)
    except RuntimeError:
        return best
    out = io.BytesIO()
    reduced.save(out, "PNG")
    small = pack(out.getvalue())
    if len(small) > 0.9 * len(best):
        return best
    with Image.open(io.BytesIO(small)) as result:
        return small if similarity(full, result.convert("RGBA")) >= SIMILAR else best


def shrink_font(raw: bytes) -> bytes:
    font = TTFont(io.BytesIO(raw))
    options = subset.Options(name_IDs=["*"], name_languages=["*"], notdef_outline=True, recalc_bounds=False)
    cut = subset.Subsetter(options)
    cut.populate(unicodes=[code for first, last in LETTERS for code in range(first, last + 1)])
    cut.subset(font)
    out = io.BytesIO()
    font.save(out)
    return min(raw, out.getvalue(), key=len)


def update(path: Path) -> tuple[int, int]:
    raw = path.read_bytes()
    if path.suffix == ".ttf":
        small = shrink_font(raw)
    else:
        # HUD atlases are named after their bytes, so only import_hud_parts.py may reduce them.
        if path.parent.name == "hud_parts":
            return len(raw), len(raw)
        # The installer reads its art as a mask.
        small = shrink(raw, lossless=path.parent.name == "installer_media")
    if len(small) < len(raw):
        path.write_bytes(small)
    return len(raw), min(len(raw), len(small))


def main() -> None:
    files = [*UI.rglob("*.png"), *FONTS.glob("*.ttf"), *(ROOT / "installer_media").glob("*.png")]
    with ProcessPoolExecutor() as pool:
        sizes = list(pool.map(update, files))
    before, after = (sum(column) / 1e6 for column in zip(*sizes))
    print(f"{len(files)} files, {before:.2f} MB to {after:.2f} MB")


if __name__ == "__main__":
    sys.exit(main())
