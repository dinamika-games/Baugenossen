"""
Compose the icon of the game from its own painted sprites, so that it looks
like the game: a small house whose last piece of roof the crane lowers, under
the sky, over the hills and the soil of the build site.

Writes icon.png (1024 x 1024, the window and the Linux icon), icon.ico (the
Windows executable) and icon.icns (the macOS app) at the root of the project:

    venv/bin/python -I dev/sprites/make_icon.py
"""

import pathlib

from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parents[2]
SPRITES = ROOT / "assets" / "sprites"
PARTS = ROOT / "assets" / "parts"

SIZE = 1024
# The pixels of a cell of the site in the icon (the parts are 64 per cell).
CELL = 80
SCALE = CELL / 64
GROUND = 864
# The plain soil below the tiles of the ground (SOIL in site_view.gd).
SOIL = (135, 85, 49, 255)
# The corner radius of the rounded square, as on the app icons.
CORNER = 180


def _load(path: pathlib.Path) -> Image.Image:
    return Image.open(path).convert("RGBA")


def _scaled(image: Image.Image, width: int, height: int) -> Image.Image:
    return image.resize((max(1, round(width)), max(1, round(height))), Image.LANCZOS)


def _part(name: str, cells_x: float, cells_y: float) -> Image.Image:
    return _scaled(_load(PARTS / f"{name}.png"), cells_x * CELL, cells_y * CELL)


def _paste(canvas: Image.Image, image: Image.Image, x: float, y: float) -> None:
    canvas.alpha_composite(image, (round(x), round(y)))


def _repeat(canvas: Image.Image, tile: Image.Image, x0: int, y0: int, x1: int, y1: int) -> None:
    """Fill the box with the tile, repeated (and cut at the far edges)."""
    y = y0
    while y < y1:
        x = x0
        while x < x1:
            piece = tile.crop((0, 0, min(tile.width, x1 - x), min(tile.height, y1 - y)))
            canvas.alpha_composite(piece, (x, y))
            x += tile.width
        y += tile.height


def _background(canvas: Image.Image) -> None:
    sky = _load(SPRITES / "backdrop_sky.png")
    side = min(sky.size)
    left = (sky.width - side) // 2
    canvas.alpha_composite(_scaled(sky.crop((left, 0, left + side, side)), SIZE, SIZE))
    hills = _load(SPRITES / "backdrop_hills.png")
    height = round(hills.height * SIZE * 1.6 / hills.width)
    hills = _scaled(hills, SIZE * 1.6, height)
    hills = hills.crop(((hills.width - SIZE) // 2, 0, (hills.width + SIZE) // 2, height))
    _paste(canvas, hills, 0, GROUND - height + 40)
    ImageDraw.Draw(canvas).rectangle((0, GROUND, SIZE, SIZE), fill=SOIL)
    tile = _load(SPRITES / "ground_tile.png")
    tile = _scaled(tile, 320, 160)
    _repeat(canvas, tile, 0, GROUND - 30, SIZE, GROUND - 30 + tile.height)


def _house(canvas: Image.Image, x0: int) -> int:
    """Build a house of 6 x 6 cells from x0 on the ground; return the x of
    the missing piece of the roof."""
    top = GROUND - 6 * CELL
    for i in range(3):
        _paste(canvas, _part("back_wall", 2, 6), x0 + 2 * i * CELL, top)
    _paste(canvas, _part("window_basic", 2, 2), x0 + 3.5 * CELL, top + 2 * CELL)
    wall = _scaled(_load(PARTS / "wall_wood.png"), 16 * SCALE, 6 * CELL)
    door = _scaled(_load(PARTS / "door_wood.png"), 32 * SCALE, 4 * CELL)
    short = _scaled(_load(PARTS / "wall_short.png"), 16 * SCALE, 2 * CELL)
    _paste(canvas, door, x0 - door.width / 2, GROUND - 4 * CELL)
    _paste(canvas, short, x0 - short.width / 2, top)
    _paste(canvas, wall, x0 + 6 * CELL - wall.width / 2, top)
    roof = _part("roof_flat", 2, 16 / 64)
    for i in range(2):
        _paste(canvas, roof, x0 + 2 * i * CELL, top - roof.height / 2)
    return x0 + 4 * CELL


def _crane(canvas: Image.Image, mast_x: int, load_x: int) -> None:
    jib_y = 104
    mast = _scaled(_load(SPRITES / "crane_mast_segment.png"), 32 * 1.6, 48 * 1.6)
    _repeat(canvas, mast, mast_x - mast.width // 2, jib_y, mast_x + mast.width // 2, GROUND)
    jib = _scaled(_load(SPRITES / "crane_jib_segment.png"), 64 * 1.6, 28 * 1.6)
    _repeat(canvas, jib, 40, jib_y, SIZE - 40, jib_y + jib.height)
    cab = _scaled(_load(SPRITES / "crane_cab.png"), 96 * 1.6, 68 * 1.6)
    _paste(canvas, cab, mast_x - cab.width / 2, jib_y + jib.height)
    trolley = _scaled(_load(SPRITES / "crane_trolley.png"), 56 * 1.6, 24 * 1.6)
    centre = load_x + CELL
    trolley_y = jib_y + jib.height
    _paste(canvas, trolley, centre - trolley.width / 2, trolley_y)
    hook = _scaled(_load(SPRITES / "crane_hook.png"), 32 * 1.6, 56 * 1.6)
    hook_y = 216
    draw = ImageDraw.Draw(canvas)
    draw.line(
        [(centre, trolley_y + trolley.height - 4), (centre, hook_y + 4)],
        fill=(60, 52, 44, 255),
        width=5,
    )
    _paste(canvas, hook, centre - hook.width / 2, hook_y)
    roof = _part("roof_flat", 2, 16 / 64)
    _paste(canvas, roof, load_x, hook_y + hook.height - 6)


def _rounded(canvas: Image.Image) -> Image.Image:
    mask = Image.new("L", canvas.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, SIZE - 1, SIZE - 1), CORNER, fill=255)
    result = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    result.paste(canvas, (0, 0), mask)
    return result


def compose() -> Image.Image:
    canvas = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    _background(canvas)
    gap = _house(canvas, 160)
    _crane(canvas, 840, gap)
    return _rounded(canvas)


def main() -> None:
    icon = compose()
    icon.save(ROOT / "icon.png")
    icon.save(
        ROOT / "icon.ico",
        sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)],
    )
    icon.save(ROOT / "icon.icns")
    print("Wrote icon.png, icon.ico and icon.icns")


if __name__ == "__main__":
    main()
