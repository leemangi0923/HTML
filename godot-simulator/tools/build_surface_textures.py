"""Bake the small, tileable material maps used by the Godot workshop."""
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1] / "assets" / "surfaces"
SIZE = 512
Y, X = np.mgrid[:SIZE, :SIZE].astype(np.float32) / SIZE
RNG = np.random.default_rng(3048)


def noise(columns, rows):
    cells = RNG.random((rows, columns), dtype=np.float32)
    x = X * columns
    y = Y * rows
    ix, iy = x.astype(int), y.astype(int)
    fx, fy = x - ix, y - iy
    sx, sy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    right, below = (ix + 1) % columns, (iy + 1) % rows
    top = cells[iy, ix] * (1 - sx) + cells[iy, right] * sx
    bottom = cells[below, ix] * (1 - sx) + cells[below, right] * sx
    return top * (1 - sy) + bottom * sy - .5


def save(name, values):
    image = np.round(np.clip(values, 0, 1) * 255).astype(np.uint8)
    Image.fromarray(image).save(ROOT / f"{name}.png", optimize=True)


def zinc():
    # Tileable spangle, with smooth brightness changes within each facet.
    grid = 24
    x, y = X * grid, Y * grid
    ix, iy = x.astype(int), y.astype(int)
    offset = RNG.uniform(.16, .84, (grid, grid, 2))
    shades = RNG.uniform(-1, 1, (grid, grid))
    closest = np.full_like(X, 12.0)
    selected = np.zeros_like(X)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            cx, cy = ix + dx, iy + dy
            sx, sy = cx % grid, cy % grid
            delta_x = x - cx - offset[sy, sx, 0]
            delta_y = y - cy - offset[sy, sx, 1]
            distance = delta_x ** 2 + delta_y ** 2
            update = distance < closest
            closest[update] = distance[update]
            shade = shades[sy, sx] * .18 + delta_x * .06 + delta_y * .045
            selected[update] = shade[update]
    return .52 + selected + .09 * noise(137, 131)


def wood():
    sweep = (Y + .022 * np.sin(2 * np.pi * X) + noise(4, 9) * .035) % 1.0
    ring = np.sin(2 * np.pi * (sweep * 31 + noise(9, 15) * .22))
    thread = np.sin(2 * np.pi * (sweep * 97 + noise(19, 29) * .32))
    knots = np.zeros_like(X)
    for center_x, center_y in ((.29, .24), (.78, .69), (.58, .85)):
        dx = ((X - center_x + .5) % 1 - .5) * 3.2
        dy = (Y - center_y + .5) % 1 - .5
        r = np.sqrt(dx * dx + dy * dy)
        knots += np.exp(-27 * r) * (.35 + .15 * np.cos(r * 220))
    return .54 + .18 * noise(6, 15) + .19 * noise(13, 79) + .09 * ring + .044 * thread - knots


def lights():
    # A reflected studio ceiling made of wide fluorescent strips.
    u = X[::2, :]
    v = Y[::2, :]
    base = .24 + .20 * np.clip((.67 - v) * 1.7, 0, 1)
    light = np.stack([base * .95, base, base * 1.04], axis=-1)
    for center, height, width in ((.15, .22, .15), (.43, .30, .18), (.66, .19, .16), (.90, .32, .1)):
        dx = np.abs((u - center + .5) % 1 - .5)
        strip = np.clip((width / 2 - dx) * 270, 0, 1) * np.clip((.018 - abs(v - height)) * 240, 0, 1)
        light += strip[..., None] * np.array([.64, .60, .51])
    return light


def main():
    ROOT.mkdir(parents=True, exist_ok=True)
    save("concrete", .51 + .26 * noise(5, 7) + .20 * noise(28, 24) +
         .16 * noise(143, 137) - .09 * np.maximum(noise(249, 241) - .15, 0))
    save("brushed", .54 + .15 * noise(93, 8) + .13 * noise(203, 40) + .06 * noise(51, 3))
    save("polymer", .51 + .31 * noise(161, 157) + .13 * noise(229, 231) + .07 * noise(18, 22))
    save("zinc", zinc())
    save("timber", wood())
    save("workshop_reflection", lights())


if __name__ == "__main__":
    main()
