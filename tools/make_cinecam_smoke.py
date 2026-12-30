"""Bake the tire-smoke sprites: four shapes, each as a young billow and an old wisp.

The overlay cannot rotate an image, so the variety is in the files. Shading is baked
into the color channels (lit from above) and the script tints it for the time of day.
"""
from pathlib import Path

import numpy as np
from PIL import Image

SIZE = 192
SHAPES = 4
OUT = Path(__file__).resolve().parents[1] / "src/scripts/cinecam_ui"


def noise(rng, cells):
    grid = Image.fromarray(rng.random((cells + 3, cells + 3)).astype(np.float32))
    return np.asarray(grid.resize((SIZE, SIZE), Image.Resampling.BICUBIC))


def fractal(rng, cells, octaves):
    total, weight = np.zeros((SIZE, SIZE)), 0.0
    for i in range(octaves):
        k = 0.55**i
        total += noise(rng, cells * 2**i) * k
        weight += k
    return total / weight


def smooth(edge0, edge1, x):
    t = np.clip((x - edge0) / (edge1 - edge0), 0, 1)
    return t * t * (3 - 2 * t)


def sample(field, x, y):
    ix = np.clip(((x + 1) * 0.5 * SIZE).astype(int), 0, SIZE - 1)
    iy = np.clip(((y + 1) * 0.5 * SIZE).astype(int), 0, SIZE - 1)
    return field[iy, ix]


def sprite(rng, old):
    axis = (np.arange(SIZE) + 0.5) / SIZE * 2 - 1
    x, y = np.meshgrid(axis, axis)
    # Bend the coordinates so the edge curls instead of forming a noisy disc.
    bend = 0.42 if old else 0.26
    wx = x + (fractal(rng, 3, 4) - 0.5) * bend * 2
    wy = y + (fractal(rng, 3, 4) - 0.5) * bend * 2

    height = np.zeros((SIZE, SIZE))
    for _ in range(9 if old else 13):
        angle, reach = rng.uniform(0, 2 * np.pi), rng.uniform(0.08, 0.46)
        radius = rng.uniform(0.34, 0.56)
        d2 = ((wx - np.cos(angle) * reach) ** 2 + (wy - np.sin(angle) * reach) ** 2) / radius**2
        height = np.maximum(height, np.sqrt(np.clip(1 - d2, 0, 1)) * radius * 2) * 0.72 + height * 0.28
    height /= height.max()

    detail = fractal(rng, 5, 5)
    curl = sample(detail, wx, wy)
    density = height * (0.62 + 0.76 * curl)
    if old:
        density *= smooth(0.30, 0.68, fractal(rng, 4, 5)) * 0.72 + 0.28
    border = 1 - smooth(0.62, 0.97, np.hypot(x, y))
    alpha = smooth(0.0, 0.92 if old else 1.0, density) * border * (0.86 if old else 0.94)

    surface = np.asarray(Image.fromarray((height + 0.16 * curl).astype(np.float32)).resize((SIZE // 8,) * 2,
        Image.Resampling.BOX).resize((SIZE, SIZE), Image.Resampling.BICUBIC))
    gy, gx = np.gradient(surface, 2 / SIZE)
    light = (gy * 0.8 + gx * 0.3) / np.sqrt(1 + gx**2 + gy**2)
    shade = np.clip(0.82 + (0.10 if old else 0.17) * light - 0.10 * y, 0.45, 1)

    rgba = np.empty((SIZE, SIZE, 4), np.uint8)
    rgba[..., :3] = np.round(shade * 255)[..., None]
    rgba[..., 3] = np.round(np.clip(alpha, 0, 1) * 255)
    return Image.fromarray(rgba, "RGBA")


def main():
    rng = np.random.default_rng(725)
    for shape in range(1, SHAPES + 1):
        for suffix, old in (("a", False), ("b", True)):
            sprite(rng, old).save(OUT / f"cinecam_smoke_{shape}{suffix}.png", optimize=True)


if __name__ == "__main__":
    main()
