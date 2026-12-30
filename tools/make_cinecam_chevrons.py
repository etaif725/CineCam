"""Generate tintable Studio arrows. Keep these outside the original asset kit."""
from pathlib import Path

from PIL import Image, ImageDraw

UI = Path(__file__).resolve().parents[1] / "src/scripts/cinecam_ui"


def chevrons(size, starts, run, rise, stroke):
    scale = 32
    mask = Image.new("L", (size * scale,) * 2)
    pen = ImageDraw.Draw(mask)
    width = round(stroke * scale)
    radius = width // 2
    mid = mask.height // 2
    for start in starts:
        points = [(start * scale, mid - rise * scale),
                  ((start + run) * scale, mid),
                  (start * scale, mid + rise * scale)]
        pen.line(points, fill=255, width=width)
        for x, y in points:
            pen.ellipse((x-radius, y-radius, x+radius, y+radius), fill=255)
    result = Image.new("RGBA", (size * 4,) * 2, "white")
    result.putalpha(mask.resize(result.size, Image.Resampling.LANCZOS))
    return result


if __name__ == "__main__":
    # Same path geometry as the kit's inline selector SVG.
    right = chevrons(20, [7], 6, 6, 2.6)
    right.save(UI / "cinecam_chevron_right.png")
    right.transpose(Image.Transpose.FLIP_LEFT_RIGHT).save(UI / "cinecam_chevron_left.png")
    pair = chevrons(24, [4, 13], 7, 8, 3.5)
    pair.save(UI / "cinecam_turn_pair.png")
    pair.transpose(Image.Transpose.ROTATE_90).save(UI / "cinecam_road_pair.png")
