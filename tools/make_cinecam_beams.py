"""Make tintable pitched F2 beams from Studio's original horizontal fade."""
from pathlib import Path

from PIL import Image, ImageOps


studio = Path(__file__).resolve().parents[1] / "src/scripts/cinecam_ui/studio"


def main():
    with Image.open(studio / "themes/cinecam/beam.png") as beam:
        alpha = beam.getchannel("A")
    w, h = alpha.size
    # A half cone can be stretched independently above/below the lens. For
    # steep shots shear the full cone between y=x/3 and y=x in unit space.
    half = alpha.crop((0, h // 2, w, h))
    steep = alpha.transform(half.size, Image.Transform.AFFINE,
                            (1, 0, 0, -h/w, 3, h/2), Image.Resampling.BICUBIC)
    for name, mask in (("half", half), ("steep", steep)):
        for direction, shape in (("down", mask), ("up", ImageOps.flip(mask))):
            sprite = Image.new("RGBA", shape.size, "white")
            sprite.putalpha(shape)
            sprite.save(studio / f"common/beam_{name}_{direction}.png", optimize=True)


if __name__ == "__main__":
    main()
