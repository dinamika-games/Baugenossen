"""Cut the worker's helmet and vest out of the paintings which ChatGPT made over the templates of
worker_templates.py (see write_worker_prompt.py).

A painting is a grid of 2x2 magenta panels, one per view in the order of VIEWS (front_low,
front_high, three_quarter, bottom), each the grey template with the helmet and the vest painted
over it. For each panel:

1. Align it to its template: map the template into the panel, find the black dots (and the dark
   eyes) near where the template puts its key points, and fit a similarity to them (RANSAC), since
   ChatGPT moves the figure a little.
2. Warp the panel into the canvas of the template, so that the key points of the template hold.
3. Key out the magenta, the grey placeholder and the dots (inpainted under the clothes); keep the
   saturated paint (yellow, orange), what it encloses (the reflective bands, the highlights) and
   its dark outline.
4. Split the helmet (yellow) from the vest (orange) by the nearest paint.

The results go to assets/sprites/worker/{helmet,vest}_<view>.png at half the template's size,
with assets/sprites/worker/anchors.json: the key points of each view in their pixels, which the
game warps onto the player's key points.

Run (numpy, opencv-python-headless and pillow):

    venv/bin/python -I dev/sprites/cut_worker.py [<folder of the paintings>] [--preview <png>]

--preview cuts every painting of PAINTINGS (not only the chosen ones) into a contact sheet, to
pick the best panel per view in CHOSEN.

--looks cuts the looks which the player earns (DESIGN.md, 4.1; the prompts of
write_look_prompts.py) instead: the master builder's helmet of each view (all the paint: its
golden band splits the yellow, helmet_master_<view>.png), the journeyman's neckerchief (the red
pieces of the paint, neckerchief_<view>.png), both in the canvas of the template like the helmet
and the vest, and
the stickers from their sheets (Vera's flower and Amina's patch, look_helmet_flower.png and
look_vest_patch.png; Maya's brushes and Fatima's headlamp, look_vest_brushes.png and
look_helmet_lamp.png; each cropped to the sticker).
"""

import argparse
import json
import pathlib
import sys
from typing import Dict, List, Optional, Tuple

import cv2
import numpy as np
from PIL import Image

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

from worker_templates import ALL_VIEWS, HEADS, HIDDEN, NAMES, SIZE, VIEWS  # noqa: E402

REPO = pathlib.Path(__file__).resolve().parents[2]
OUT = REPO / "assets" / "sprites" / "worker"
SCALE = 0.5

# The paintings, in ~/Downloads by default: a grid of 2x2 panels of the push-up views (in the
# order of VIEWS), or one view (the upright one, see UPRIGHT_PAINTINGS).
PAINTINGS = [
    "Construction Mannequin Push-Up Poses-1.png",
    "Construction Worker Pose Study Grid-2.png",
    "Four-View Construction Robot Push-Ups-3.png",
    "Hard Hat Push-Up Grid-4.png",
]

# The paintings of one view each: view -> the file. Add the painting of the upright view here
# (see the prompt in 12_webcam_upright).
UPRIGHT_PAINTINGS: Dict[str, str] = {"upright": "Construction Worker Safety Illustration.png"}

# Which painting of PAINTINGS gives each push-up view (an index), chosen with --preview.
CHOSEN = {"front_low": 2, "front_high": 1, "three_quarter": 2, "bottom": 2}

# The paintings of the looks (see write_look_prompts.py): (what to keep: "all" the paint or the
# "red" pieces, name, view) -> the file, written to <name>_<view>.png.
LOOK_PAINTINGS: Dict[Tuple[str, str, str], str] = {
    ("all", "helmet_master", "upright"): "Construction Helmet Mannequin-1.png",
    ("all", "helmet_master", "three_quarter"): "Crawling Mannequin in Builder’s Hard Hat-2.png",
    ("all", "helmet_master", "front_low"): "Hard Hat Push-Up Mannequin-3.png",
    ("all", "helmet_master", "front_high"): "Construction Helmet Push-Up Mannequin-4.png",
    ("all", "helmet_master", "bottom"): "Helmeted Push-Up Mannequin-5.png",
    ("red", "neckerchief", "upright"): "Grey Mannequin with Red Neckerchief.png",
    ("red", "neckerchief", "bottom"): "Helmeted Push-Up Man with Red Neckerchief.png",
}
# The sheets of the stickers, each from left to right.
STICKERS = [
    ("Pink Cosmos and Embroidered House Patch.png", ["look_helmet_flower", "look_vest_patch"]),
    ("Paintbrush Pocket and Glowing Headlamp.png", ["look_vest_brushes", "look_helmet_lamp"]),
]
STICKER_SIZE = 160

VIEW_NAMES = [view[0] for view in VIEWS]
KEYPOINTS = {view[0]: view[2] for view in ALL_VIEWS}


def magenta_mask(rgb: np.ndarray) -> np.ndarray:
    """Where the picture is magenta (also blended into the edges)."""
    hsv = cv2.cvtColor(rgb, cv2.COLOR_RGB2HSV)
    h, s, v = hsv[..., 0].astype(int), hsv[..., 1].astype(int), hsv[..., 2].astype(int)
    return (np.abs(h - 150) < 14) & (s > 70) & (v > 90)


def panels(rgb: np.ndarray) -> List[Tuple[int, int, int, int]]:
    """The four magenta panels (left, top, width, height), in the order of VIEWS."""
    mask = magenta_mask(rgb)
    # NOTE (mristin):
    # The figure cuts the magenta into pieces; the panel is the box of all magenta in its quarter.
    h, w = mask.shape
    boxes = []
    for row in range(2):
        for column in range(2):
            quarter = np.zeros_like(mask)
            quarter[row * h // 2 : (row + 1) * h // 2, column * w // 2 : (column + 1) * w // 2] = 1
            ys, xs = np.nonzero(mask & quarter)
            boxes.append((xs.min(), ys.min(), xs.max() + 1 - xs.min(), ys.max() + 1 - ys.min()))
    return boxes


def dark_blobs(rgb: np.ndarray, radius: int) -> np.ndarray:
    """The mask of the thick dark blobs (the dots, the eyes), not the thin outlines."""
    dark = (rgb.max(axis=2) < 80).astype(np.uint8)
    disk = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * radius + 1, 2 * radius + 1))
    return cv2.morphologyEx(dark, cv2.MORPH_OPEN, disk)


def match(
    found: np.ndarray, view: str, matrix: np.ndarray, radius: float
) -> Tuple[List[Tuple[float, float]], List[np.ndarray]]:
    """Pair the visible key points of the template with the blobs within the radius, one to one,
    the nearest pairs first."""
    pairs = []
    for name in NAMES:
        if name in HIDDEN.get(view, set()):
            continue
        x, y = KEYPOINTS[view][name]
        predicted = matrix @ np.array([x, y, 1.0])
        for index, blob in enumerate(found):
            distance = float(np.linalg.norm(blob - predicted))
            if distance < radius:
                pairs.append((distance, name, index))
    source, target = [], []
    names_done, blobs_done = set(), set()
    for _, name, index in sorted(pairs):
        if name in names_done or index in blobs_done:
            continue
        names_done.add(name)
        blobs_done.add(index)
        source.append(KEYPOINTS[view][name])
        target.append(found[index])
    return source, target


def align(panel: np.ndarray, view: str) -> Tuple[np.ndarray, int]:
    """The similarity from the template's pixels to the panel's, and how many dots agreed.

    The first pass searches widely around where the template puts the key points, the second
    closely around where the first fit puts them.
    """
    factor = panel.shape[1] / SIZE
    matrix = np.array([[factor, 0, 0], [0, factor, 0]], np.float64)
    blobs = dark_blobs(panel, max(2, round(4 * factor)))
    count, _, _, centroids = cv2.connectedComponentsWithStats(blobs, 8)
    found = centroids[1:count]
    agreed = 0
    for radius in (110 * factor, 35 * factor):
        source, target = match(found, view, matrix, radius)
        if len(source) < 3:
            break
        fitted, inliers = cv2.estimateAffinePartial2D(
            np.array(source, np.float32),
            np.array(target, np.float32),
            method=cv2.RANSAC,
            ransacReprojThreshold=20 * factor,
        )
        if fitted is None:
            break
        scale = float(np.hypot(fitted[0, 0], fitted[1, 0]))
        if not 0.75 * factor < scale < 1.33 * factor:
            break
        matrix, agreed = fitted, int(inliers.sum())
    return matrix, agreed


def key_out(rgb: np.ndarray) -> np.ndarray:
    """The alpha of the clothes in the warped panel (template canvas)."""
    hsv = cv2.cvtColor(rgb, cv2.COLOR_RGB2HSV)
    sat, val = hsv[..., 1].astype(int), hsv[..., 2].astype(int)
    magenta = magenta_mask(rgb)
    paint = (sat > 110) & (val > 120) & ~magenta
    paint = cv2.morphologyEx(paint.astype(np.uint8), cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
    # What the paint encloses: the reflective bands, the highlights, the outlines inside.
    region = cv2.morphologyEx(paint, cv2.MORPH_CLOSE, np.ones((25, 25), np.uint8))
    filled = region.copy()
    contours, _ = cv2.findContours(region, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    cv2.drawContours(filled, contours, -1, 1, cv2.FILLED)
    spread = rgb.max(axis=2).astype(int) - rgb.min(axis=2).astype(int)
    grey = (spread < 22) & (val > 110) & (val < 222)
    # The reflective bands may cross the whole vest, so that the paint does not enclose them:
    # near-white pieces touching the paint belong to the clothes, too.
    white = (val > 225) & (spread < 35) & ~magenta
    candidate = ((filled > 0) | white).astype(np.uint8)
    count, labels = cv2.connectedComponents(candidate, connectivity=8)
    touching = np.zeros(count, bool)
    touching[np.unique(labels[paint > 0])] = True
    touching[0] = False
    inside = touching[labels] & ~grey & ~magenta
    # The outline around the paint: dark pixels in a ring around it.
    ring = cv2.dilate(filled, np.ones((9, 9), np.uint8)) > 0
    outline = ring & (rgb.max(axis=2) < 110) & ~magenta
    alpha = (inside | outline).astype(np.uint8)
    # Drop specks.
    count, labels, stats, _ = cv2.connectedComponentsWithStats(alpha, 8)
    for k in range(1, count):
        if stats[k, cv2.CC_STAT_AREA] < 400:
            alpha[labels == k] = 0
    return alpha


def split(rgb: np.ndarray, alpha: np.ndarray) -> Dict[str, np.ndarray]:
    """The masks of the helmet and the vest: the helmet is the yellow paint, what it encloses
    and its outline; the vest is the rest (the game draws the helmet over the vest)."""
    hsv = cv2.cvtColor(rgb, cv2.COLOR_RGB2HSV)
    hue, sat = hsv[..., 0].astype(int), hsv[..., 1].astype(int)
    yellow = ((alpha > 0) & (sat > 140) & (hue >= 18) & (hue <= 35)).astype(np.uint8)
    yellow = cv2.morphologyEx(yellow, cv2.MORPH_OPEN, np.ones((5, 5), np.uint8))
    count, labels, stats, _ = cv2.connectedComponentsWithStats(yellow, 8)
    if count > 1:
        biggest = 1 + int(np.argmax(stats[1:, cv2.CC_STAT_AREA]))
        yellow = (labels == biggest).astype(np.uint8)
    closed = cv2.morphologyEx(yellow, cv2.MORPH_CLOSE, np.ones((21, 21), np.uint8))
    contours, _ = cv2.findContours(closed, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    cv2.drawContours(closed, contours, -1, 1, cv2.FILLED)
    helmet = (cv2.dilate(closed, np.ones((9, 9), np.uint8)) > 0) & (alpha > 0)
    vest = (alpha > 0) & ~helmet
    result = {}
    for name, mask in (("helmet", helmet), ("vest", vest)):
        mask = mask.astype(np.uint8)
        count, labels, stats, _ = cv2.connectedComponentsWithStats(mask, 8)
        if count > 1:
            biggest = 1 + int(np.argmax(stats[1:, cv2.CC_STAT_AREA]))
            keep = stats[:, cv2.CC_STAT_AREA] >= 0.08 * stats[biggest, cv2.CC_STAT_AREA]
            keep[0] = False
            mask = keep[labels].astype(np.uint8)
        result[name] = mask
    return result


# Holes enclosed by a piece up to this many pixels (of the template) are filled: shading of the
# reflective bands which looked like the grey of the template.
SMALL_HOLE = 1200


def fill_small_holes(mask: np.ndarray) -> np.ndarray:
    """The mask with its small enclosed holes filled."""
    holes = (mask == 0).astype(np.uint8)
    count, labels, stats, _ = cv2.connectedComponentsWithStats(holes, 4)
    filled = mask.copy()
    h, w = mask.shape
    for k in range(1, count):
        left, top, width, height, area = stats[k]
        touches = left == 0 or top == 0 or left + width == w or top + height == h
        if not touches and area <= SMALL_HOLE:
            filled[labels == k] = 1
    return filled


def cut_panel(panel: np.ndarray, view: str) -> Tuple[Dict[str, np.ndarray], int]:
    """The helmet and the vest (RGBA in the template canvas), and the dots which agreed."""
    matrix, agreed = align(panel, view)
    inverse = cv2.invertAffineTransform(matrix)
    warped = cv2.warpAffine(
        panel,
        inverse,
        (SIZE, SIZE),
        flags=cv2.INTER_CUBIC,
        borderMode=cv2.BORDER_CONSTANT,
        borderValue=(255, 0, 255),
    )
    # Paint over the dots (and the eyes) from their surroundings, so that the clothes have no
    # holes where a dot was.
    dots = cv2.dilate(dark_blobs(warped, 4), np.ones((7, 7), np.uint8))
    clean = cv2.inpaint(warped, dots, 7, cv2.INPAINT_TELEA)
    alpha = key_out(clean)
    pieces = {}
    for name, mask in split(clean, alpha).items():
        mask = fill_small_holes(mask)
        soft = cv2.GaussianBlur(mask.astype(np.float32) * 255.0, (0, 0), 0.9)
        rgba = np.dstack([clean, np.clip(soft, 0, 255).astype(np.uint8)])
        pieces[name] = rgba
    return pieces, agreed


def halve(rgba: np.ndarray) -> np.ndarray:
    size = round(SIZE * SCALE)
    alpha = rgba[..., 3:4].astype(np.float32) / 255.0
    pre = np.concatenate([rgba[..., :3] * alpha, rgba[..., 3:4]], axis=2).astype(np.float32)
    small = cv2.resize(pre, (size, size), interpolation=cv2.INTER_AREA)
    a = small[..., 3:4] / 255.0
    rgb = np.where(a > 0, small[..., :3] / np.maximum(a, 1e-6), 0)
    return np.clip(np.concatenate([rgb, small[..., 3:4]], axis=2), 0, 255).astype(np.uint8)


def over_checker(rgba: np.ndarray) -> np.ndarray:
    h, w = rgba.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w]
    board = np.where(((yy // 16 + xx // 16) % 2 == 0)[..., None], 205.0, 160.0)
    a = rgba[..., 3:4] / 255.0
    return (rgba[..., :3] * a + board * (1 - a)).astype(np.uint8)


def cut_painting(path: pathlib.Path) -> Dict[str, Tuple[Dict[str, np.ndarray], int]]:
    """Cut the four push-up views out of a 2x2 painting."""
    rgb = np.array(Image.open(path).convert("RGB"))
    result = {}
    for view, (x, y, w, h) in zip(VIEW_NAMES, panels(rgb)):
        result[view] = cut_panel(np.ascontiguousarray(rgb[y : y + h, x : x + w]), view)
    return result


def cut_single(path: pathlib.Path, view: str) -> Tuple[Dict[str, np.ndarray], int]:
    """Cut one view out of a painting of it alone (its magenta panel)."""
    rgb = np.array(Image.open(path).convert("RGB"))
    ys, xs = np.nonzero(magenta_mask(rgb))
    panel = rgb[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1]
    return cut_panel(np.ascontiguousarray(panel), view)


def preview(folder: pathlib.Path, path: pathlib.Path) -> None:
    """A sheet: one row per painting, one column per view, helmet and vest together."""
    rows = []
    for name in PAINTINGS:
        cells = []
        for view, (pieces, agreed) in cut_painting(folder / name).items():
            both = pieces["vest"].copy()
            a = pieces["helmet"][..., 3:4] / 255.0
            both[..., :3] = (pieces["helmet"][..., :3] * a + both[..., :3] * (1 - a)).astype(
                np.uint8
            )
            both[..., 3] = np.maximum(both[..., 3], pieces["helmet"][..., 3])
            cell = cv2.resize(over_checker(both), (384, 384), interpolation=cv2.INTER_AREA)
            cv2.putText(cell, f"{view} {agreed}", (8, 24), 0, 0.7, (0, 0, 0), 2)
            cells.append(cell)
        rows.append(np.hstack(cells))
        print(name, "done")
    Image.fromarray(np.vstack(rows)).save(path)


def cut_stickers(path: pathlib.Path, names: List[str]) -> Dict[str, np.ndarray]:
    """The stickers of a magenta sheet, from left to right, each cropped and scaled to fit a
    square of STICKER_SIZE (RGBA)."""
    rgb = np.array(Image.open(path).convert("RGB"))
    paint = (~magenta_mask(rgb)).astype(np.uint8)
    paint = cv2.morphologyEx(paint, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
    count, labels, stats, _ = cv2.connectedComponentsWithStats(
        cv2.dilate(paint, np.ones((15, 15), np.uint8)), 8
    )
    biggest = sorted(range(1, count), key=lambda k: -stats[k, cv2.CC_STAT_AREA])[: len(names)]
    result = {}
    for name, k in zip(names, sorted(biggest, key=lambda k: stats[k, cv2.CC_STAT_LEFT])):
        left, top, width, height = stats[k, :4]
        side = max(width, height)
        alpha = np.where((labels == k) & (paint > 0), 255, 0).astype(np.uint8)
        soft = cv2.GaussianBlur(alpha.astype(np.float32), (0, 0), 0.9).astype(np.uint8)
        rgba = np.zeros((side, side, 4), np.uint8)
        x, y = (side - width) // 2, (side - height) // 2
        rgba[y : y + height, x : x + width, :3] = rgb[top : top + height, left : left + width]
        rgba[y : y + height, x : x + width, 3] = soft[top : top + height, left : left + width]
        pre = rgba.astype(np.float32)
        pre[..., :3] *= pre[..., 3:4] / 255.0
        small = cv2.resize(pre, (STICKER_SIZE, STICKER_SIZE), interpolation=cv2.INTER_AREA)
        a = small[..., 3:4] / 255.0
        colour = np.where(a > 0, small[..., :3] / np.maximum(a, 1e-6), 0)
        result[name] = np.clip(np.concatenate([colour, small[..., 3:4]], 2), 0, 255).astype(
            np.uint8
        )
    return result


def keep_look(pieces: Dict[str, np.ndarray], keep: str) -> np.ndarray:
    """All the paint of the pieces of a panel, or only its pieces which are mostly red."""
    rgba = pieces["helmet"].copy()
    rgba[..., 3] = np.maximum(pieces["helmet"][..., 3], pieces["vest"][..., 3])
    if keep == "all":
        return rgba
    hsv = cv2.cvtColor(np.ascontiguousarray(rgba[..., :3]), cv2.COLOR_RGB2HSV)
    hue, sat = hsv[..., 0].astype(int), hsv[..., 1].astype(int)
    red = ((hue <= 8) | (hue >= 170)) & (sat > 120)
    solid = (rgba[..., 3] > 128).astype(np.uint8)
    count, labels = cv2.connectedComponents(solid, connectivity=8)
    mask = np.zeros(solid.shape, bool)
    for k in range(1, count):
        component = labels == k
        if red[component].mean() > 0.3:
            mask |= component
    mask = cv2.dilate(mask.astype(np.uint8), np.ones((3, 3), np.uint8)) > 0
    rgba[..., 3] = np.where(mask, rgba[..., 3], 0)
    return rgba


def fit_to(rgba: np.ndarray, model: np.ndarray) -> np.ndarray:
    """The piece scaled and moved so that its opaque box is as wide as the model's, its bottom
    in the middle of the model's bottom (ChatGPT paints the master's helmet smaller than the
    worker's, which the game fits to the same head)."""
    ys, xs = np.nonzero(rgba[..., 3] > 32)
    my, mx = np.nonzero(model[..., 3] > 32)
    scale = (mx.max() - mx.min()) / max(1, xs.max() - xs.min())
    tx = (mx.min() + mx.max()) / 2 - scale * (xs.min() + xs.max()) / 2
    ty = my.max() - scale * ys.max()
    matrix = np.array([[scale, 0, tx], [0, scale, ty]], np.float32)
    size = (rgba.shape[1], rgba.shape[0])
    alpha = rgba[..., 3:4].astype(np.float32) / 255.0
    pre = np.concatenate([rgba[..., :3] * alpha, rgba[..., 3:4]], 2).astype(np.float32)
    warped = cv2.warpAffine(pre, matrix, size, flags=cv2.INTER_CUBIC, borderValue=(0, 0, 0, 0))
    a = np.clip(warped[..., 3:4], 0, 255) / 255.0
    colour = np.where(a > 0, warped[..., :3] / np.maximum(a, 1e-6), 0)
    return np.clip(np.concatenate([colour, a * 255.0], 2), 0, 255).astype(np.uint8)


def cut_looks(folder: pathlib.Path) -> None:
    """Cut the looks (see LOOK_PAINTINGS and STICKERS) into OUT."""
    for (keep, name, view), source in LOOK_PAINTINGS.items():
        pieces, agreed = cut_single(folder / source, view)
        rgba = halve(keep_look(pieces, keep))
        if name == "helmet_master":
            rgba = fit_to(rgba, np.array(Image.open(OUT / f"helmet_{view}.png").convert("RGBA")))
        Image.fromarray(rgba).save(OUT / f"{name}_{view}.png", optimize=True)
        print(f"{name}_{view}: {source}, {agreed} dots agreed")
    for sheet, names in STICKERS:
        for name, rgba in cut_stickers(folder / sheet, names).items():
            Image.fromarray(rgba).save(OUT / f"{name}.png", optimize=True)
            print(f"{name}: {sheet}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("folder", nargs="?", default="~/Downloads", help="the paintings")
    parser.add_argument("--preview", default=None, help="write a contact sheet of all panels")
    parser.add_argument("--looks", action="store_true", help="cut the looks the player earns")
    args = parser.parse_args()
    folder = pathlib.Path(args.folder).expanduser()
    if args.looks:
        OUT.mkdir(parents=True, exist_ok=True)
        cut_looks(folder)
        return 0
    if args.preview:
        preview(folder, pathlib.Path(args.preview).expanduser())
        return 0
    OUT.mkdir(parents=True, exist_ok=True)
    cache: Dict[int, Dict[str, Tuple[Dict[str, np.ndarray], int]]] = {}
    anchors: Dict[str, object] = {
        "_comment": (
            "Written by dev/sprites/cut_worker.py. The key points (COCO names of RTMPose) of each "
            "view in the pixels of its helmet_<view>.png and vest_<view>.png, in the mirrored "
            "picture as the player sees themselves (the player's left on the left); hidden: not "
            "seen by the camera in that view (estimated); head: the box around the head with the "
            "ears (left, top, right, bottom), which the helmet fits to the detected head."
        ),
        "size": round(SIZE * SCALE),
        "views": {},
    }
    for view in VIEW_NAMES + sorted(UPRIGHT_PAINTINGS):
        if view in UPRIGHT_PAINTINGS:
            source = UPRIGHT_PAINTINGS[view]
            pieces, agreed = cut_single(folder / source, view)
        else:
            index = CHOSEN[view]
            source = PAINTINGS[index]
            if index not in cache:
                cache[index] = cut_painting(folder / source)
            pieces, agreed = cache[index][view]
        for name, rgba in pieces.items():
            Image.fromarray(halve(rgba)).save(OUT / f"{name}_{view}.png", optimize=True)
        points = {n: [round(c * SCALE, 1) for c in KEYPOINTS[view][n]] for n in NAMES}
        anchors["views"][view] = {
            "points": points,
            "hidden": sorted(HIDDEN.get(view, set())),
            "head": [round(c * SCALE, 1) for c in HEADS[view]],
        }
        print(f"{view}: {source}, {agreed} dots agreed")
    (OUT / "anchors.json").write_text(json.dumps(anchors, indent=2) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
