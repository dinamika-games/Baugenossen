"""Cut the sprites of the game out of the paintings which ChatGPT made from the prompts of
write_sprite_prompts.py.

dev/sprites/sprites.json says where each sprite is in which painting, how large it is and how
it fills its box. The paintings come with alpha, but with a faint glow around the pieces: a
sprite is the opaque piece at its point, its alpha is sharpened (the glow drops out), and it is
scaled into its box in premultiplied alpha (no dark fringes).

Run (numpy, opencv-python-headless and pillow; see dev/requirements.txt):

    venv/bin/python -I dev/sprites/cut_sprites.py [<folder of the paintings>] [--only <id>...]

The folder defaults to ~/Downloads. The sprites go to assets/parts/ and assets/sprites/; a
contact sheet of all of them on a checkerboard goes to the scratch file given with --sheet.
"""

import argparse
import json
import pathlib
import sys
from typing import List, Tuple

import cv2
import numpy as np
from PIL import Image

REPO = pathlib.Path(__file__).resolve().parents[2]
CONFIG = REPO / "dev" / "sprites" / "sprites.json"

# An opaque pixel of a piece; the glow stays below.
OPAQUE = 200
# The alpha ramp: below LOW is transparent, above HIGH opaque.
LOW, HIGH = 110, 190


def load(path: pathlib.Path) -> np.ndarray:
    """The picture as RGBA, uint8."""
    return np.array(Image.open(path).convert("RGBA"))


def piece_at(rgba: np.ndarray, at: Tuple[int, int]) -> np.ndarray:
    """The mask of the opaque piece at the point (or the nearest one)."""
    solid = (rgba[..., 3] > OPAQUE).astype(np.uint8)
    # NOTE (mristin):
    # Close small gaps, so that a sprite with thin openings (a ladder, the lattice of the crane)
    # stays one piece.
    closed = cv2.morphologyEx(solid, cv2.MORPH_CLOSE, np.ones((9, 9), np.uint8))
    count, labels, stats, _ = cv2.connectedComponentsWithStats(closed, 8)
    x, y = at
    label = labels[y, x]
    if label == 0:
        best = None
        for k in range(1, count):
            if stats[k, cv2.CC_STAT_AREA] < 1500:
                continue
            left, top, w, h = stats[k, :4]
            dx = max(left - x, 0, x - (left + w))
            dy = max(top - y, 0, y - (top + h))
            distance = dx * dx + dy * dy
            if best is None or distance < best[0]:
                best = (distance, k)
        if best is None:
            raise ValueError(f"No piece near {at}")
        label = best[1]
    return labels == label


def cut(rgba: np.ndarray, at: Tuple[int, int]) -> np.ndarray:
    """The piece at the point, cropped, with a sharpened alpha."""
    mask = piece_at(rgba, at)
    mask = cv2.dilate(mask.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
    ys, xs = np.nonzero(mask)
    top, bottom, left, right = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    piece = rgba[top:bottom, left:right].astype(np.float32)
    alpha = piece[..., 3] * mask[top:bottom, left:right]
    alpha = np.clip((alpha - LOW) / (HIGH - LOW), 0.0, 1.0) * 255.0
    piece[..., 3] = alpha
    # Crop to what is left.
    ys, xs = np.nonzero(alpha > 0)
    return piece[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1]


def resize(piece: np.ndarray, size: Tuple[int, int]) -> np.ndarray:
    """Resize in premultiplied alpha, so that the edges do not darken."""
    w, h = size
    alpha = piece[..., 3:4] / 255.0
    premultiplied = np.concatenate([piece[..., :3] * alpha, piece[..., 3:4]], axis=2)
    shrinking = w < piece.shape[1] or h < piece.shape[0]
    interpolation = cv2.INTER_AREA if shrinking else cv2.INTER_CUBIC
    resized = cv2.resize(premultiplied, (w, h), interpolation=interpolation)
    resized = np.clip(resized, 0, 255)
    a = resized[..., 3:4] / 255.0
    rgb = np.where(a > 0, resized[..., :3] / np.maximum(a, 1e-6), 0)
    return np.concatenate([np.clip(rgb, 0, 255), resized[..., 3:4]], axis=2)


def place(piece: np.ndarray, sprite: dict, scale: float) -> np.ndarray:
    """The sprite: the piece in its box in a transparent canvas."""
    width = max(1, round(sprite["size"][0] * scale))
    height = max(1, round(sprite["size"][1] * scale))
    into = sprite.get("into", [0, 0, 1, 1])
    box_left, box_top = round(into[0] * width), round(into[1] * height)
    box_w = round(into[2] * width) - box_left
    box_h = round(into[3] * height) - box_top
    canvas = np.zeros((height, width, 4), np.float32)
    fit = sprite["fit"]
    if fit == "stretch":
        w, h, x, y = box_w, box_h, box_left, box_top
    elif fit in ("bottom", "middle"):
        factor = min(box_w / piece.shape[1], box_h / piece.shape[0])
        w = max(1, round(piece.shape[1] * factor))
        h = max(1, round(piece.shape[0] * factor))
        x = box_left + (box_w - w) // 2
        y = box_top + (box_h - h if fit == "bottom" else (box_h - h) // 2)
    else:
        raise ValueError(f"Unknown fit {fit!r} of {sprite['id']}")
    canvas[y : y + h, x : x + w] = resize(piece, (w, h))
    return canvas


def checker_sheet(sprites: List[Tuple[str, np.ndarray]], path: pathlib.Path) -> None:
    """Write a contact sheet of the sprites over a checkerboard, to look at them."""
    tiles = []
    for _, sprite in sprites:
        h, w = sprite.shape[:2]
        factor = min(1.0, 256 / max(h, w))
        small = resize(sprite, (max(1, round(w * factor)), max(1, round(h * factor))))
        tile = np.zeros((264, 264, 3), np.float32)
        yy, xx = np.mgrid[0:264, 0:264]
        tile[:] = np.where(((yy // 12 + xx // 12) % 2 == 0)[..., None], 200.0, 150.0)
        sh, sw = small.shape[:2]
        y, x = (264 - sh) // 2, (264 - sw) // 2
        a = small[..., 3:4] / 255.0
        tile[y : y + sh, x : x + sw] = small[..., :3] * a + tile[y : y + sh, x : x + sw] * (1 - a)
        tiles.append(tile)
    columns = 8
    rows = (len(tiles) + columns - 1) // columns
    sheet = np.full((rows * 264, columns * 264, 3), 255.0, np.float32)
    for i, tile in enumerate(tiles):
        r, c = divmod(i, columns)
        sheet[r * 264 : (r + 1) * 264, c * 264 : (c + 1) * 264] = tile
    Image.fromarray(sheet.astype(np.uint8)).save(path)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("folder", nargs="?", default="~/Downloads", help="the paintings")
    parser.add_argument("--only", nargs="*", default=None, help="cut only these sprites")
    parser.add_argument("--sheet", default=None, help="write a contact sheet to this file")
    args = parser.parse_args()
    folder = pathlib.Path(args.folder).expanduser()
    config = json.loads(CONFIG.read_text())
    done = []
    for sheet in config["sheets"]:
        wanted = [s for s in sheet["sprites"] if args.only is None or s["id"] in args.only]
        if not wanted:
            continue
        rgba = load(folder / sheet["file"])
        for sprite in wanted:
            scale = sheet.get("scale", config["scale"])
            result = place(cut(rgba, tuple(sprite["at"])), sprite, scale)
            out = REPO / "assets" / sprite["dir"] / f"{sprite['id']}.png"
            out.parent.mkdir(parents=True, exist_ok=True)
            Image.fromarray(np.round(result).astype(np.uint8)).save(out, optimize=True)
            done.append((sprite["id"], result))
            print(f"{out.relative_to(REPO)}: {result.shape[1]}x{result.shape[0]}")
    if args.sheet:
        checker_sheet(done, pathlib.Path(args.sheet).expanduser())
    return 0


if __name__ == "__main__":
    sys.exit(main())
