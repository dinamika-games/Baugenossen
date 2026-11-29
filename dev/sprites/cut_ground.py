"""Cut the tiles of the ground out of the paintings: plain soil (``ground_tile``) and soil with a
find in it, a fossil or something lost (``ground_find``).

Each painting is one tile of the ground in a side cut, the turf on top and the soil below, as
ChatGPT paints it: on a transparent background, often with an outline around it, and every one
with its own height of the turf. The cut makes them fit together in any order:

* the outline is cut away, and the rows are mapped so that the top of the turf, the line between
  the turf and the soil, and the bottom are at the same rows in every tile (the tufts above the
  turf stay);
* the left and the right edges fade into one shared strip of plain soil, so that any tile fits
  next to any other;
* the bottom fades into the plain colour of the soil which the game draws below the tiles
  (``SOIL`` here and in ``scenes/build_site/site_view.gd``).

Run (numpy and pillow; see dev/requirements.txt):

    venv/bin/python -I dev/sprites/cut_ground.py [<folder of the paintings>] [--sheet <png>]

The folder defaults to ~/Downloads. The tiles go to assets/sprites/ground_tile.png,
ground_tile_<n>.png, ground_find.png and ground_find_<n>.png (the variants of Sprites.variants).
"""

import argparse
import pathlib
import sys
from typing import List, Tuple

import numpy as np
from PIL import Image

REPO = pathlib.Path(__file__).resolve().parents[2]
OUT = REPO / "assets" / "sprites"

# The size of a tile: 4 × 2 cells at 64 pixels a cell.
WIDTH, HEIGHT = 256, 128
# The rows of the tile: the top of the turf, the line between the turf and the soil.
TURF_TOP, TURF_BOTTOM = 14, 36
# How far the edges fade into the shared strip, and the bottom into the plain soil (pixels).
SEAM, BOTTOM_FADE = 24, 12
# The plain soil below the tiles (the mean of the bottoms of the tiles, rounded).
SOIL = (135, 85, 49)

# The paintings, by their file names, in the order of the variants.
PLAIN = [
    "ChatGPT Image Nov 29, 2026, 05_06_42 PM-1.png",
    "ChatGPT Image Nov 29, 2026, 05_06_42 PM-2.png",
    "ChatGPT Image Nov 29, 2026, 05_06_43 PM-3.png",
    "ChatGPT Image Nov 29, 2026, 05_06_44 PM-4.png",
    "ChatGPT Image Nov 29, 2026, 05_06_44 PM-5.png",
    "ChatGPT Image Nov 29, 2026, 05_06_44 PM-6.png",
]
FINDS = [
    # Fossils.
    "ChatGPT Image Nov 29, 2026, 05_14_23 PM-1.png",
    "ChatGPT Image Nov 29, 2026, 05_14_24 PM-2.png",
    "ChatGPT Image Nov 29, 2026, 05_14_25 PM-3.png",
    "ChatGPT Image Nov 29, 2026, 05_14_26 PM-4.png",
    "ChatGPT Image Nov 29, 2026, 05_14_27 PM-5.png",
    "ChatGPT Image Nov 29, 2026, 05_14_28 PM-6.png",
    "ChatGPT Image Nov 29, 2026, 05_14_28 PM-7.png",
    "ChatGPT Image Nov 29, 2026, 05_14_29 PM-8.png",
    "ChatGPT Image Nov 29, 2026, 05_14_30 PM-9.png",
    "ChatGPT Image Nov 29, 2026, 05_14_31 PM-10.png",
    # Lost things.
    "ChatGPT Image Nov 29, 2026, 05_19_16 PM-1.png",
    "ChatGPT Image Nov 29, 2026, 05_19_17 PM-2.png",
    "ChatGPT Image Nov 29, 2026, 05_19_17 PM-3.png",
    "ChatGPT Image Nov 29, 2026, 05_19_18 PM-4.png",
    "ChatGPT Image Nov 29, 2026, 05_19_19 PM-5.png",
    "ChatGPT Image Nov 29, 2026, 05_19_20 PM-6.png",
    "ChatGPT Image Nov 29, 2026, 05_19_21 PM-7.png",
    "ChatGPT Image Nov 29, 2026, 05_19_21 PM-8.png",
    "ChatGPT Image Nov 29, 2026, 05_19_22 PM-9.png",
    "ChatGPT Image Nov 29, 2026, 05_19_23 PM-10.png",
]

# An opaque pixel.
OPAQUE = 200
# How much of the outline to cut away, in the pixels of the painting.
INSET_SIDE, INSET_BOTTOM = 30, 30


def bands(rgba: np.ndarray) -> Tuple[int, int, int, int, int]:
    """The left and right columns, the top of the turf, the line between the turf and the soil,
    and the bottom row of the painted tile (the outline cut away)."""
    height, width = rgba.shape[:2]
    middle = rgba[:, width // 4 : 3 * width // 4].astype(int)
    opaque = (middle[..., 3] > OPAQUE).mean(axis=1)
    green = ((middle[..., 1] > middle[..., 0] + 10) & (middle[..., 3] > OPAQUE)).mean(axis=1)

    solid = np.where(opaque > 0.97)[0]
    turf_top = int(solid.min())
    bottom = int(solid.max()) - INSET_BOTTOM
    turf_bottom = int(np.where(green > 0.5)[0].max())

    row = rgba[(turf_bottom + bottom) // 2, :, 3] > OPAQUE
    columns = np.where(row)[0]
    left = int(columns.min()) + INSET_SIDE
    right = int(columns.max()) - INSET_SIDE
    return left, right, turf_top, turf_bottom, bottom


def premultiplied(rgba: np.ndarray) -> np.ndarray:
    result = rgba.astype(np.float64) / 255.0
    result[..., :3] *= result[..., 3:4]
    return result


def straight(premultiplied_rgba: np.ndarray) -> np.ndarray:
    result = premultiplied_rgba.copy()
    alpha = result[..., 3:4]
    result[..., :3] = np.where(alpha > 1e-6, result[..., :3] / np.maximum(alpha, 1e-6), 0.0)
    return np.clip(np.round(result * 255.0), 0, 255).astype(np.uint8)


def sample(image: np.ndarray, ys: np.ndarray, xs: np.ndarray) -> np.ndarray:
    """Sample the (premultiplied) image bilinearly at the rows and columns, as a grid."""
    height, width = image.shape[:2]
    ys = np.clip(ys, 0, height - 1)
    xs = np.clip(xs, 0, width - 1)
    y0 = np.floor(ys).astype(int)
    x0 = np.floor(xs).astype(int)
    y1 = np.minimum(y0 + 1, height - 1)
    x1 = np.minimum(x0 + 1, width - 1)
    fy = (ys - y0)[:, None, None]
    fx = (xs - x0)[None, :, None]
    top = image[y0][:, x0] * (1 - fx) + image[y0][:, x1] * fx
    bottom = image[y1][:, x0] * (1 - fx) + image[y1][:, x1] * fx
    return top * (1 - fy) + bottom * fy


def resample(rgba: np.ndarray) -> np.ndarray:
    """The painting as a tile of WIDTH × HEIGHT, premultiplied, its bands at the fixed rows.

    The painting is first shrunk by whole-pixel box averages close to the size of the tile (so
    that the bilinear sampling does not alias), then sampled."""
    left, right, turf_top, turf_bottom, bottom = bands(rgba)
    image = premultiplied(rgba)

    # The rows of the tile, piecewise linear: above the turf with the scale of the turf.
    turf_scale = (turf_bottom - turf_top) / (TURF_BOTTOM - TURF_TOP)
    rows = np.arange(HEIGHT) + 0.5
    ys = np.where(
        rows < TURF_BOTTOM,
        turf_top + (rows - TURF_TOP) * turf_scale,
        turf_bottom + (rows - TURF_BOTTOM) * (bottom - turf_bottom) / (HEIGHT - TURF_BOTTOM),
    )
    xs = left + (np.arange(WIDTH) + 0.5) * (right - left) / WIDTH

    factor = max(
        1,
        int(
            min((right - left) / WIDTH, (bottom - turf_bottom) / (HEIGHT - TURF_BOTTOM), turf_scale)
            // 2
        ),
    )
    if factor > 1:
        h = image.shape[0] // factor * factor
        w = image.shape[1] // factor * factor
        image = image[:h, :w].reshape(h // factor, factor, w // factor, factor, 4).mean(axis=(1, 3))
        ys = ys / factor - 0.5
        xs = xs / factor - 0.5
    else:
        ys = ys - 0.5
        xs = xs - 0.5
    return sample(image, ys, xs)


def quietest_strip(tiles: List[np.ndarray]) -> np.ndarray:
    """The strip of 2 × SEAM columns of the plain tiles with the least detail in the soil, the
    strip into which every tile fades at its edges."""
    best = None
    for tile in tiles:
        soil = tile[TURF_BOTTOM + 4 :, :, :3].mean(axis=2)
        detail = np.abs(np.diff(soil, axis=0)).sum(axis=0) + np.abs(
            np.diff(soil, axis=1, append=soil[:, -1:])
        ).sum(axis=0)
        for x in range(SEAM, WIDTH - 3 * SEAM):
            score = detail[x : x + 2 * SEAM].sum()
            if best is None or score < best[0]:
                best = (score, tile[:, x : x + 2 * SEAM].copy())
    assert best is not None
    return best[1]


def smoothstep(t: np.ndarray) -> np.ndarray:
    t = np.clip(t, 0.0, 1.0)
    return t * t * (3 - 2 * t)


def finish(tile: np.ndarray, strip: np.ndarray) -> np.ndarray:
    """Fade the edges of the tile into the strip and its bottom into the plain soil."""
    result = tile.copy()
    weight = smoothstep(1.0 - (np.arange(SEAM) + 0.5) / SEAM)[None, :, None]
    # The right half of the strip continues at the left edge of a tile, the left half at its
    # right edge: the tiles meet in the middle of the strip.
    result[:, :SEAM] = result[:, :SEAM] * (1 - weight) + strip[:, SEAM:] * weight
    weight = weight[:, ::-1]
    result[:, -SEAM:] = result[:, -SEAM:] * (1 - weight) + strip[:, :SEAM] * weight

    soil = np.array([c / 255.0 for c in SOIL] + [1.0])
    weight = smoothstep((np.arange(BOTTOM_FADE) + 0.5) / BOTTOM_FADE)[:, None, None]
    result[-BOTTOM_FADE:] = result[-BOTTOM_FADE:] * (1 - weight) + soil * weight
    return result


def write_sheet(tiles: List[np.ndarray], path: pathlib.Path) -> None:
    """The tiles side by side in rows of six over the plain soil, as the game draws them."""
    columns = 6
    rows = (len(tiles) + columns - 1) // columns
    sheet = Image.new("RGBA", (columns * WIDTH, rows * (HEIGHT + 32)), (170, 205, 230, 255))
    for i, tile in enumerate(tiles):
        x = (i % columns) * WIDTH
        y = (i // columns) * (HEIGHT + 32)
        sheet.paste(Image.fromarray(tile), (x, y + 8), Image.fromarray(tile))
    sheet.save(path)


def main() -> int:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument("folder", nargs="?", default=str(pathlib.Path.home() / "Downloads"))
    parser.add_argument("--sheet", help="write a contact sheet of the tiles to this PNG")
    args = parser.parse_args()
    folder = pathlib.Path(args.folder)

    missing = [name for name in PLAIN + FINDS if not (folder / name).exists()]
    if missing:
        print(f"Missing paintings in {folder}:\n" + "\n".join(missing), file=sys.stderr)
        return 1

    plain = [resample(np.array(Image.open(folder / name).convert("RGBA"))) for name in PLAIN]
    finds = [resample(np.array(Image.open(folder / name).convert("RGBA"))) for name in FINDS]
    strip = quietest_strip(plain)

    written = []
    for id_, tiles in (("ground_tile", plain), ("ground_find", finds)):
        for i, tile in enumerate(tiles):
            name = id_ + (f"_{i}" if i > 0 else "") + ".png"
            pixels = straight(finish(tile, strip))
            Image.fromarray(pixels).save(OUT / name)
            written.append(pixels)
    print(f"Wrote {len(plain)} plain tiles and {len(finds)} finds to {OUT}.")

    if args.sheet:
        write_sheet(written, pathlib.Path(args.sheet))
        print(f"Wrote the sheet to {args.sheet}.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
