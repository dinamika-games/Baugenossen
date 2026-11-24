"""Write the ChatGPT prompts for the sprites of Baugenossen, with SVG references rendered to PNG.

One flat directory per prompt under the output directory, at most 20 files each (ChatGPT takes
at most 20 attachments). The references are drawn after the placeholder art of the game
(scenes/art/part_art.gd), at the size which the prompts ask for: 128 pixels per grid cell.
cut_sprites.py cuts the paintings into the game's sprites.

Run: venv/bin/python dev/sprites/write_sprite_prompts.py [<output directory> [<prompt directory>...]]
(default ~/Downloads/baugenossen; needs inkscape to render the SVGs). With prompt directories, only
those are written, and the README keeps the index of the others.
"""

import math
import pathlib
import subprocess
import sys

OUT = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "~/Downloads/baugenossen").expanduser()
S = 128  # px per grid cell in the final sprites (the game draws 32 px per cell: 4x).

OUTLINE = "#3b2a1c"
WOOD = "#b07a45"
WOOD_LIGHT = "#c79a5b"
WOOD_DARK = "#6b4a2c"
LEAF = "#4f9a45"
LEAF_DARK = "#367a33"
STEEL = "#707b86"
GLASS = "#b3e0ff"
CRANE = "#e0a030"
DARK = "#3a3a3a"

STYLE = f"""\
**Style (the same for every sprite of the game):**

* Warm, hand-drawn 2D cartoon look, like a friendly picture book: clean confident ink outlines \
(dark brown `{OUTLINE}`, about 3 px at the final size), flat colours with soft hand-painted shading \
and a little texture (wood grain, plaster, leaves). Readable silhouettes from far away (the game is \
played from 2–3 m in front of a TV or laptop).
* **Strict side elevation, orthographic**: we look straight at the side of a dollhouse cutaway. \
No perspective, no isometric view, no visible top or depth faces, no vanishing points.
* Light comes from the top left; shading is subtle and stays inside the object. **No cast shadows, \
no ground under the object, no floor line, no scenery.**
* **Transparent background** (PNG with alpha). If you can not make it transparent, use a flat pure \
magenta `#FF00FF` background with no anti-aliased magenta fringe on the object.
* **No text, letters, numbers, logos or watermarks** in the image. The numbers in the layout \
reference are only for us; do not draw them.
* Palette (keep to it so the sprites belong together): wood `{WOOD}` / light wood `{WOOD_LIGHT}` / \
dark wood `{WOOD_DARK}`, leaves `{LEAF}` / `{LEAF_DARK}`, steel `{STEEL}`, crane yellow `{CRANE}`, \
glass `{GLASS}`, plaster `#efe2c8`, roof red `#9a3b2e`, ceramic `#f2f4f5`, outline `{OUTLINE}`.
* Each object fills its box exactly (edge to edge where it says so); the proportions of the boxes \
are exact, since every sprite is stretched onto a grid footprint in the game.
"""

HOWTO = """\
**How to use this prompt:** attach `sheet_layout.png` and the single reference PNGs of this \
directory to ChatGPT (image generation), paste the prompt below, and ask for one image. The \
reference pictures are flat placeholder drawings from the game: copy their **proportions, \
orientation and content**, not their crude look. If the sheet comes out with wrong proportions, \
use the per-sprite prompts at the bottom, one image per sprite. Crop each sprite out of the sheet \
and scale it to the final size in the table (keep the alpha). The sprites go to \
`assets/parts/<id>.png` (parts) or `assets/sprites/<id>.png` (the rest) in the repository.
"""


def rect(x, y, w, h, fill, stroke=OUTLINE, sw=3, rx=0, extra=""):
    s = f' stroke="{stroke}" stroke-width="{sw}"' if stroke else ""
    return f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" rx="{rx}" fill="{fill}"{s} {extra}/>'


def line(x1, y1, x2, y2, stroke=OUTLINE, sw=3):
    return f'<line x1="{x1:.1f}" y1="{y1:.1f}" x2="{x2:.1f}" y2="{y2:.1f}" stroke="{stroke}" stroke-width="{sw}" stroke-linecap="round"/>'


def circle(cx, cy, r, fill, stroke=OUTLINE, sw=3):
    s = f' stroke="{stroke}" stroke-width="{sw}"' if stroke else ""
    return f'<circle cx="{cx:.1f}" cy="{cy:.1f}" r="{r:.1f}" fill="{fill}"{s}/>'


def poly(points, fill, stroke=OUTLINE, sw=3):
    pts = " ".join(f"{x:.1f},{y:.1f}" for x, y in points)
    s = f' stroke="{stroke}" stroke-width="{sw}"' if stroke else ""
    return f'<polygon points="{pts}" fill="{fill}"{s} stroke-linejoin="round"/>'


def path(d, fill, stroke=OUTLINE, sw=3):
    s = f' stroke="{stroke}" stroke-width="{sw}"' if stroke else ""
    return f'<path d="{d}" fill="{fill}"{s} stroke-linejoin="round" stroke-linecap="round"/>'


# --- drawings (w, h in px of the final sprite) -------------------------------------------------


def planks_h(w, h, colour):
    out = [rect(0, 0, w, h, colour)]
    for x in range(64, int(w), 64):
        out.append(line(x, 2, x, h - 2, OUTLINE, 2))
    out.append(line(4, h * 0.5, w - 4, h * 0.5, "#00000022", 2))
    return out


def d_floor(w, h):
    return planks_h(w, h, WOOD)


def d_roof(w, h):
    out = [rect(0, 0, w, h, "#9a3b2e")]
    for x in range(0, int(w), 32):
        out.append(path(f"M{x},{h * 0.4} q16,{h * 0.5} 32,0", "none", "#6e2a20", 2))
    return out


def d_wall(colour, stone=False):
    def draw(w, h):
        out = [rect(0, 0, w, h, colour)]
        step = 48 if stone else 96
        for i, y in enumerate(range(step, int(h), step)):
            out.append(line(1, y, w - 1, y, OUTLINE if stone else "#00000033", 2))
            if stone:
                x = w * (0.3 if i % 2 else 0.7)
                out.append(line(x, y, x, y + step, OUTLINE, 2))
        if not stone:
            out.append(line(w * 0.5, 6, w * 0.5, h - 6, "#00000022", 2))
        return out

    return draw


def d_door(w, h):
    return [
        rect(0, 0, w, h, "#97683b"),
        rect(w * 0.18, h * 0.06, w * 0.64, h * 0.4, "none", "#00000044", 2),
        rect(w * 0.18, h * 0.54, w * 0.64, h * 0.4, "none", "#00000044", 2),
        circle(w * 0.78, h * 0.55, 6, "#e0c060", OUTLINE, 2),
        rect(-2, h * 0.1, 8, 24, DARK, None),
        rect(-2, h * 0.85, 8, 24, DARK, None),
    ]


def d_beam_wood(w, h):
    top = h * 6 / 32
    out = [rect(0, top, w, h - top, WOOD_DARK)]
    for x in range(48, int(w), 120):
        out.append(path(f"M{x},{top + 30} q40,-12 80,0", "none", "#00000040", 2))
    return out


def d_beam_steel(w, h):
    top = h * 6 / 32
    hh = h - top
    out = [rect(0, top, w, hh, STEEL)]
    out.append(rect(0, top + hh * 0.22, w, hh * 0.56, "#5c6670", None))
    for x in range(24, int(w), 48):
        out.append(circle(x, top + hh * 0.11, 4, "#9aa4ad", OUTLINE, 1.5))
        out.append(circle(x, top + hh * 0.89, 4, "#9aa4ad", OUTLINE, 1.5))
    return out


def d_back_wall(colour):
    def draw(w, h):
        out = [rect(0, 0, w, h, colour, None)]
        for y in range(64, int(h), 64):
            out.append(line(0, y, w, y, "#0000000f", 2))
        out.append(rect(0, h - 24, w, 24, "#00000014", None))
        return out

    return draw


def d_window(w, h):
    inner = 16
    return [
        rect(0, 0, w, h, WOOD_DARK),
        rect(inner, inner, w - 2 * inner, h - 2 * inner, GLASS),
        line(w / 2, inner, w / 2, h - inner, WOOD_DARK, 12),
        line(inner, h / 2, w - inner, h / 2, WOOD_DARK, 12),
        line(inner + 14, inner + 40, inner + 40, inner + 14, "#ffffffaa", 6),
    ]


def d_stairs(w, h):
    out = []
    n = 6
    sw_, sh = w / n, h / n
    for i in range(n):
        out.append(
            rect(i * sw_, h - (i + 1) * sh, sw_, (i + 1) * sh, WOOD if i % 2 else WOOD_LIGHT)
        )
        out.append(line(i * sw_, h - (i + 1) * sh, (i + 1) * sw_, h - (i + 1) * sh, OUTLINE, 6))
    out.append(line(0, h - sh * 0.4 - 40, w, -40 + sh * 0.6, WOOD_DARK, 8))
    return out


def d_ladder(w, h):
    l, r = w * 0.2, w * 0.8
    out = [line(l, 4, l, h - 4, WOOD_DARK, 12), line(r, 4, r, h - 4, WOOD_DARK, 12)]
    rungs = 16
    for i in range(1, rungs):
        y = i * h / rungs
        out.append(line(l, y, r, y, WOOD, 8))
    return out


def d_bed(w, h):
    return [
        rect(0, h * 0.55, w, h * 0.3, WOOD),
        rect(0, h * 0.4, w * 0.92, h * 0.2, "#5b8fc7", rx=8),
        rect(w * 0.04, h * 0.3, w * 0.22, h * 0.14, "#ffffff", rx=10),
        rect(0, h * 0.15, w * 0.06, h * 0.85, WOOD_DARK),
        rect(w * 0.94, h * 0.4, w * 0.06, h * 0.6, WOOD_DARK),
    ]


def d_table(w, h):
    return [
        rect(w * 0.08, h * 0.18, w * 0.08, h * 0.82, WOOD_DARK),
        rect(w * 0.84, h * 0.18, w * 0.08, h * 0.82, WOOD_DARK),
        rect(0, 0, w, h * 0.18, WOOD),
    ]


def d_chair(w, h):
    return [
        rect(w * 0.1, h * 0.1, w * 0.12, h * 0.9, WOOD_DARK),
        rect(w * 0.78, h * 0.65, w * 0.12, h * 0.35, WOOD_DARK),
        rect(w * 0.1, h * 0.55, w * 0.8, h * 0.1, WOOD),
    ]


def d_bench(seat):
    def draw(w, h):
        return [
            rect(w * 0.05, h * 0.27, w * 0.05, h * 0.73, WOOD_DARK),
            rect(w * 0.9, h * 0.27, w * 0.05, h * 0.73, WOOD_DARK),
            rect(0, h * 0.15, w, h * 0.12, seat, rx=4),
            rect(0, h * 0.5, w, h * 0.15, seat, rx=4),
        ]

    return draw


def d_sofa(w, h):
    return [
        rect(0, h * 0.15, w, h * 0.45, "#c75b6b", rx=24),
        rect(0, h * 0.45, w, h * 0.35, "#b04a5a", rx=16),
        rect(-0, h * 0.35, w * 0.08, h * 0.45, "#a33f50", rx=12),
        rect(w * 0.92, h * 0.35, w * 0.08, h * 0.45, "#a33f50", rx=12),
        rect(w * 0.06, h * 0.8, w * 0.05, h * 0.2, WOOD_DARK),
        rect(w * 0.89, h * 0.8, w * 0.05, h * 0.2, WOOD_DARK),
    ]


def d_sink(w, h):
    return [
        rect(w * 0.05, h * 0.5, w * 0.9, h * 0.5, "#dfe6ea"),
        rect(w * 0.2, h * 0.62, w * 0.25, h * 0.32, "none", "#00000044", 2),
        rect(w * 0.55, h * 0.62, w * 0.25, h * 0.32, "none", "#00000044", 2),
        rect(w * 0.15, h * 0.4, w * 0.7, h * 0.12, "#b8c6cf", rx=8),
        path(f"M{w * 0.49},{h * 0.4} V{h * 0.15} H{w * 0.62} V{h * 0.22}", "none", STEEL, 10),
    ]


def d_toilet(w, h):
    return [
        rect(w * 0.55, h * 0.2, w * 0.35, h * 0.45, "#e4e9ec", rx=6),
        path(
            f"M{w * 0.1},{h * 0.6} H{w * 0.9} V{h * 0.7} Q{w * 0.8},{h * 0.88} {w * 0.6},{h * 0.88} "
            f"L{w * 0.65},{h} H{w * 0.3} L{w * 0.35},{h * 0.88} Q{w * 0.12},{h * 0.85} {w * 0.1},{h * 0.6} Z",
            "#f2f4f5",
        ),
    ]


def d_stove(w, h):
    return [
        rect(w * 0.1, h * 0.25, w * 0.3, h * 0.06, "#4a4a4a"),
        rect(w * 0.6, h * 0.25, w * 0.3, h * 0.06, "#4a4a4a"),
        rect(w * 0.05, h * 0.3, w * 0.9, h * 0.7, "#d9d9d9"),
        rect(w * 0.15, h * 0.5, w * 0.7, h * 0.35, "#3a3a3a", rx=6),
        circle(w * 0.25, h * 0.4, 8, "#4a4a4a", OUTLINE, 2),
        circle(w * 0.5, h * 0.4, 8, "#4a4a4a", OUTLINE, 2),
        circle(w * 0.75, h * 0.4, 8, "#4a4a4a", OUTLINE, 2),
    ]


def d_lamp(w, h):
    return [
        rect(w * 0.45, h * 0.35, w * 0.1, h * 0.6, STEEL),
        rect(w * 0.25, h * 0.9, w * 0.5, h * 0.1, STEEL),
        poly(
            [
                (w * 0.325, h * 0.05),
                (w * 0.675, h * 0.05),
                (w * 0.85, h * 0.4),
                (w * 0.15, h * 0.4),
            ],
            "#f2d16b",
        ),
    ]


def d_flower_bed(w, h):
    out = []
    cols = ["#e05a7a", "#f2c14b", "#9b6be0", "#e05a7a", "#f2c14b"]
    for i in range(5):
        cx = (i + 0.5) / 5 * w
        out.append(line(cx, h * 0.4, cx, h * 0.65, LEAF, 5))
        out.append(circle(cx, h * 0.4, h * 0.18, cols[i]))
    out.append(rect(0, h * 0.6, w, h * 0.4, "#7a5232", rx=6))
    return out


def d_grass(w, h):
    out = []
    for i in range(14):
        x = (i + 0.5) * w / 14
        out.append(
            path(
                f"M{x - 6},{h * 0.8} Q{x},{h * 0.45} {x + 8},{h * 0.35} Q{x + 2},{h * 0.55} {x + 6},{h * 0.8} Z",
                LEAF_DARK,
                OUTLINE,
                1.5,
            )
        )
    out.append(rect(0, h * 0.75, w, h * 0.25, LEAF))
    return out


def d_street_lamp(w, h):
    post = "#2f4a3a"
    return [
        rect(w * 0.44, h * 0.2, w * 0.12, h * 0.78, post),
        rect(w * 0.25, h * 0.95, w * 0.5, h * 0.05, post),
        rect(w * 0.2, h * 0.04, w * 0.6, h * 0.13, "#f2d16b"),
        rect(w * 0.15, h * 0.0, w * 0.7, h * 0.04, post),
        rect(w * 0.3, h * 0.17, w * 0.4, h * 0.03, post),
    ]


def d_tree(w, h):
    r = min(w * 0.48, h * 0.33)
    cx, cy = w * 0.5, h * 0.33
    return [
        rect(w * 0.42, h * 0.5, w * 0.16, h * 0.5, WOOD_DARK),
        circle(cx, cy, r, LEAF_DARK),
        circle(cx - r * 0.3, cy - r * 0.2, r * 0.7, LEAF, None),
    ]


SKINS = ["#f5d0b0", "#e0ac83", "#c68863", "#a0663f", "#7a4a2b", "#5a3520"]
HAIRS = ["#2b1d14", "#6b4423", "#c9a050", "#a33b20", "#d8d8d8"]
CLOTHES = ["#3f6fb5", "#b5523f", "#4f9a6b", "#c79a2b", "#7a4fa0", "#3f8f9a"]


def d_person(skin, hair, clothing):
    def draw(w, h):
        feet = h
        height = S * 2.6
        cx = w / 2
        head_y = feet - height * 0.88
        return [
            line(cx - 12, feet - 4, cx - 8, feet - height * 0.4, "#33333a", 18),
            line(cx + 12, feet - 4, cx + 8, feet - height * 0.4, "#33333a", 18),
            rect(
                cx - S * 0.22,
                feet - height * 0.78,
                S * 0.44,
                height * 0.42,
                CLOTHES[clothing],
                rx=10,
            ),
            line(
                cx + S * 0.05,
                feet - height * 0.7,
                cx + S * 0.18,
                feet - height * 0.45,
                CLOTHES[clothing],
                16,
            ),
            circle(cx, head_y, S * 0.24, SKINS[skin]),
            path(
                f"M{cx - S * 0.25},{head_y} A{S * 0.25},{S * 0.25} 0 0 1 {cx + S * 0.25},{head_y} Z",
                HAIRS[hair],
            ),
            circle(cx + S * 0.12, head_y + 2, 3.5, OUTLINE, None),
        ]

    return draw


def d_mast(w, h):
    return [
        rect(0, 0, w, h, CRANE, None),
        line(0, 0, w, h, DARK, 6),
        line(0, 0, w, 0, DARK, 6),
        line(3, 0, 3, h, DARK, 6),
        line(w - 3, 0, w - 3, h, DARK, 6),
    ]


def d_jib(w, h):
    return [
        rect(0, 0, w, h, CRANE, None),
        line(0, 3, w, 3, DARK, 6),
        line(0, h - 3, w, h - 3, DARK, 6),
        line(0, h - 3, w / 2, 3, DARK, 5),
        line(w / 2, 3, w, h - 3, DARK, 5),
    ]


def d_cab(w, h):
    return [
        rect(0, 0, w, h, DARK, rx=8),
        rect(w * 0.12, h * 0.15, w * 0.45, h * 0.45, GLASS),
        rect(w * 0.65, h * 0.15, w * 0.25, h * 0.75, "#2c2c2c", "#555", 2),
    ]


def d_trolley(w, h):
    return [
        rect(0, 0, w, h * 0.75, DARK, rx=6),
        circle(w * 0.25, h * 0.15, h * 0.18, "#888", OUTLINE, 2),
        circle(w * 0.75, h * 0.15, h * 0.18, "#888", OUTLINE, 2),
        circle(w * 0.5, h * 0.8, h * 0.15, "#888", OUTLINE, 2),
    ]


def d_hook(w, h):
    return [
        rect(w * 0.3, 2, w * 0.4, h * 0.28, DARK, rx=6),
        path(
            f"M{w * 0.5},{h * 0.3} V{h * 0.45} A{w * 0.2},{w * 0.2} 0 1 1 {w * 0.18},{h * 0.62}",
            "none",
            DARK,
            8,
        ),
    ]


def d_sky(w, h):
    return [
        '<defs><linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#8fc8ec"/>'
        '<stop offset="1" stop-color="#e8f4fa"/></linearGradient></defs>',
        f'<rect x="0" y="0" width="{w}" height="{h}" fill="url(#sky)"/>',
        circle(w * 0.2, h * 0.25, 60, "#ffffffdd", None),
        circle(w * 0.26, h * 0.22, 80, "#ffffffdd", None),
        circle(w * 0.7, h * 0.15, 50, "#ffffffdd", None),
        circle(w * 0.75, h * 0.13, 70, "#ffffffdd", None),
    ]


def d_hills(w, h):
    return [
        path(
            f"M0,{h} V{h * 0.5} Q{w * 0.25},{h * 0.05} {w * 0.5},{h * 0.45} T{w},{h * 0.5} V{h} Z",
            "#9cc59a",
            None,
        ),
        path(
            f"M0,{h} V{h * 0.75} Q{w * 0.3},{h * 0.5} {w * 0.6},{h * 0.7} T{w},{h * 0.75} V{h} Z",
            "#7fb07c",
            None,
        ),
        rect(w * 0.15, h * 0.6, 60, 70, "#e9d5b5"),
        poly(
            [(w * 0.15 - 8, h * 0.6), (w * 0.15 + 30, h * 0.45), (w * 0.15 + 68, h * 0.6)],
            "#9a3b2e",
        ),
        rect(w * 0.82, h * 0.62, 50, 60, "#e9d5b5"),
        poly(
            [(w * 0.82 - 8, h * 0.62), (w * 0.82 + 25, h * 0.5), (w * 0.82 + 58, h * 0.62)],
            "#9a3b2e",
        ),
    ]


def d_ground(w, h):
    return [
        rect(0, 0, w, h, "#8b6a45", None),
        rect(0, 0, w, 24, "#5f9a3f", None),
        circle(w * 0.3, h * 0.6, 8, "#6f5236", None),
        circle(w * 0.75, h * 0.75, 6, "#6f5236", None),
        circle(w * 0.55, h * 0.45, 5, "#a08060", None),
    ]


def d_flag(w, h):
    return [
        line(w * 0.2, h, w * 0.2, 6, OUTLINE, 8),
        poly([(w * 0.2, 8), (w * 0.9, h * 0.25), (w * 0.2, h * 0.42)], "#2f7a3a"),
    ]


def d_bubble(w, h):
    return [
        path(
            f"M24,4 H{w - 24} Q{w - 4},4 {w - 4},24 V{h - 64} Q{w - 4},{h - 44} {w - 24},{h - 44} "
            f"H{w * 0.55} L{w * 0.45},{h - 4} L{w * 0.42},{h - 44} H24 Q4,{h - 44} 4,{h - 64} V24 Q4,4 24,4 Z",
            "#ffffff",
            OUTLINE,
            5,
        ),
    ]


def d_board(face):
    def draw(w, h):
        out = [
            rect(4, 4, w - 8, h - 8, "#8a5a2b", OUTLINE, 4, rx=10),
            rect(20, 20, w - 40, h - 40, face, OUTLINE, 3, rx=4),
        ]
        for x, y in [(12, 12), (w - 12, 12), (12, h - 12), (w - 12, h - 12)]:
            out.append(circle(x, y, 6, "#4a4a4f", None))
            out.append(circle(x - 1.5, y - 1.5, 2, "#ffffffaa", None))
        return out

    return draw


def d_hand(w, h):
    r = w * 0.36
    cx, cy = w * 0.5, h * 0.55
    fingers = [
        ((-0.45, -0.1), (-0.55, -0.75)),
        ((-0.2, -0.1), (-0.22, -1.0)),
        ((0.05, -0.1), (0.06, -1.05)),
        ((0.3, -0.1), (0.36, -0.9)),
        ((0.55, 0.45), (0.95, 0.05)),
    ]
    out = []
    for a, b in fingers:
        out.append(
            line(cx + a[0] * r, cy + a[1] * r, cx + b[0] * r, cy + b[1] * r, OUTLINE, r * 0.42)
        )
    for a, b in fingers:
        out.append(
            line(cx + a[0] * r, cy + a[1] * r, cx + b[0] * r, cy + b[1] * r, "#f2c79b", r * 0.28)
        )
    out.append(rect(cx - r * 0.55, cy - r * 0.1, r * 1.1, r, "#f2c79b", OUTLINE, 5, rx=12))
    return out


def d_spanner(w, h):
    jaw = f"M{w * 0.43},{h * 0.04} L{w * 0.57},{h * 0.04} L{w * 0.55},{h * 0.3} L{w * 0.45},{h * 0.3} Z"
    return [
        f'<defs><mask id="jaw"><rect width="{w}" height="{h}" fill="#fff"/><path d="{jaw}" fill="#000"/></mask></defs>',
        f'<g transform="rotate(45 {w / 2} {h / 2})" mask="url(#jaw)">',
        rect(w * 0.44, h * 0.35, w * 0.12, h * 0.55, "#6b7480", rx=6),
        circle(w * 0.5, h * 0.25, w * 0.18, "#6b7480"),
        "</g>",
    ]


def d_check(w, h):
    return [
        circle(w / 2, h / 2, w * 0.45, "#2f9a3a"),
        path(
            f"M{w * 0.27},{h * 0.52} L{w * 0.43},{h * 0.68} L{w * 0.74},{h * 0.34}",
            "none",
            "#ffffff",
            12,
        ),
    ]


def d_cross(w, h):
    return [
        circle(w / 2, h / 2, w * 0.45, "#d0342c"),
        line(w * 0.32, h * 0.32, w * 0.68, h * 0.68, "#ffffff", 12),
        line(w * 0.68, h * 0.32, w * 0.32, h * 0.68, "#ffffff", 12),
    ]


def d_pause(w, h):
    return [
        circle(w / 2, h / 2, w * 0.45, "#d9772e"),
        rect(w * 0.33, h * 0.28, w * 0.12, h * 0.44, "#ffffff", None, rx=4),
        rect(w * 0.55, h * 0.28, w * 0.12, h * 0.44, "#ffffff", None, rx=4),
    ]


def d_card(w, h):
    return [
        rect(6, 6, w - 12, h - 12, "#f6e7c8", OUTLINE, 4, rx=14),
        rect(w - 70, -4, 22, 40, "#d9772e", OUTLINE, 3, rx=3),
    ]


def d_office(w, h):
    """The builder's office: a plank wall, a window onto the site, a desk; quiet in the middle."""
    planks = [
        rect(0, y, w, 120, "#c79a5b" if (y // 120) % 2 else "#bd8f52", None)
        for y in range(0, h, 120)
    ]
    return planks + [
        rect(w * 0.42, h * 0.08, w * 0.16, h * 0.3, "#b3e0ff", OUTLINE, 8),
        line(w * 0.5, h * 0.08, w * 0.5, h * 0.38, OUTLINE, 6),
        rect(w * 0.47, h * 0.12, 14, h * 0.24, "#e0a030", OUTLINE, 3),
        rect(0, h * 0.86, w, h * 0.14, "#6b4a2c", OUTLINE, 4),
        rect(w * 0.06, h * 0.8, 90, 70, "#e0a030", OUTLINE, 4, rx=30),
        rect(w * 0.86, h * 0.76, 120, 90, "#9a3b2e", OUTLINE, 4, rx=6),
    ]


def d_corkboard(w, h):
    dots = [
        circle(x, y, 3, "#a77c4c", None)
        for x in range(40, w - 30, 37)
        for y in range(40, h - 30, 29)
    ]
    return [
        rect(4, 4, w - 8, h - 8, "#6b4a2c", OUTLINE, 4, rx=8),
        rect(28, 28, w - 56, h - 56, "#c9a06f", OUTLINE, 3),
    ] + dots


def d_note(w, h):
    return [
        rect(10, 16, w - 20, h - 26, "#fffbef", OUTLINE, 3, rx=3),
        circle(w / 2, 22, 12, "#d9483b", OUTLINE, 3),
    ]


def d_workbench(w, h):
    return [
        rect(w * 0.05, h * 0.3, w * 0.06, h * 0.7, WOOD_DARK),
        rect(w * 0.89, h * 0.3, w * 0.06, h * 0.7, WOOD_DARK),
        rect(w * 0.05, h * 0.85, w * 0.9, h * 0.06, WOOD_DARK),
        rect(0, h * 0.19, w, h * 0.12, WOOD_LIGHT),
        rect(w * 0.88, h * 0.03, w * 0.1, h * 0.16, STEEL),
        rect(w * 0.2, h * 0.06, w * 0.25, h * 0.08, "#d9483b", rx=4),
        rect(w * 0.6, h * 0.12, w * 0.18, h * 0.07, STEEL),
    ]


def d_bed_double(w, h):
    return [
        rect(0, h * 0.55, w, h * 0.3, WOOD),
        rect(0, h * 0.4, w * 0.94, h * 0.2, "#e0a030", rx=8),
        rect(w * 0.04, h * 0.3, w * 0.16, h * 0.14, "#ffffff", rx=10),
        rect(w * 0.14, h * 0.27, w * 0.16, h * 0.14, "#ffffff", rx=10),
        rect(0, h * 0.1, w * 0.05, h * 0.9, WOOD_DARK),
        rect(w * 0.95, h * 0.4, w * 0.05, h * 0.6, WOOD_DARK),
    ]


def d_kitchenette(w, h):
    return [
        rect(w * 0.02, h * 0.45, w * 0.96, h * 0.55, "#efe2c8"),
        rect(w * 0.06, h * 0.55, w * 0.38, h * 0.38, "#3a3a3a", rx=6),
        rect(w * 0.56, h * 0.6, w * 0.18, h * 0.32, "none", "#00000044", 2),
        rect(w * 0.76, h * 0.6, w * 0.18, h * 0.32, "none", "#00000044", 2),
        rect(0, h * 0.4, w, h * 0.07, WOOD_LIGHT),
        rect(w * 0.08, h * 0.35, w * 0.14, h * 0.05, "#4a4a4a"),
        rect(w * 0.26, h * 0.35, w * 0.14, h * 0.05, "#4a4a4a"),
        rect(w * 0.6, h * 0.4, w * 0.3, h * 0.06, "#b8c6cf", rx=6),
        path(f"M{w * 0.72},{h * 0.4} V{h * 0.18} H{w * 0.8} V{h * 0.24}", "none", STEEL, 10),
    ]


def d_lantern(w, h):
    return [
        line(w * 0.5, 0, w * 0.5, h * 0.18, OUTLINE, 4),
        rect(w * 0.3, h * 0.15, w * 0.4, h * 0.07, "#3a3a3a", rx=3),
        f'<ellipse cx="{w * 0.5:.1f}" cy="{h * 0.52:.1f}" rx="{w * 0.46:.1f}" ry="{h * 0.3:.1f}" '
        f'fill="#e8743b" stroke="{OUTLINE}" stroke-width="3"/>',
        line(w * 0.06, h * 0.52, w * 0.94, h * 0.52, "#c45a2a", 3),
        rect(w * 0.3, h * 0.8, w * 0.4, h * 0.07, "#3a3a3a", rx=3),
        line(w * 0.5, h * 0.87, w * 0.5, h, "#d9483b", 4),
    ]


def d_windsock(w, h):
    stripes = []
    for i in range(5):
        x0 = w * (0.12 + 0.17 * i)
        x1 = x0 + w * 0.17
        top0, top1 = h * (0.12 + 0.04 * i), h * (0.12 + 0.04 * (i + 1))
        bot0, bot1 = h * (0.62 - 0.04 * i), h * (0.62 - 0.04 * (i + 1))
        colour = "#e8743b" if i % 2 == 0 else "#ffffff"
        stripes.append(poly([(x0, top0), (x1, top1), (x1, bot1), (x0, bot0)], colour))
    return [rect(w * 0.04, 0, w * 0.05, h, STEEL)] + stripes


def d_bathtub(w, h):
    return [
        rect(w * 0.12, h * 0.85, w * 0.08, h * 0.15, "#c9a050"),
        rect(w * 0.8, h * 0.85, w * 0.08, h * 0.15, "#c9a050"),
        rect(w * 0.04, h * 0.42, w * 0.92, h * 0.45, "#f2f4f5", rx=30),
        rect(w * 0.04, h * 0.42, w * 0.92, h * 0.07, "#ffffff"),
        path(f"M{w * 0.1},{h * 0.42} V{h * 0.12} H{w * 0.2} V{h * 0.2}", "none", STEEL, 10),
    ]


def d_washbasin(w, h):
    return [
        poly(
            [(w * 0.4, h * 0.5), (w * 0.6, h * 0.5), (w * 0.64, h), (w * 0.36, h)],
            "#f2f4f5",
        ),
        path(
            f"M{w * 0.12},{h * 0.36} H{w * 0.88} Q{w * 0.86},{h * 0.56} {w * 0.5},{h * 0.56} "
            f"Q{w * 0.14},{h * 0.56} {w * 0.12},{h * 0.36} Z",
            "#f2f4f5",
        ),
        rect(w * 0.1, h * 0.33, w * 0.8, h * 0.05, "#ffffff", rx=6),
        path(f"M{w * 0.2},{h * 0.33} V{h * 0.14} H{w * 0.34} V{h * 0.22}", "none", STEEL, 10),
        rect(w * 0.66, h * 0.29, w * 0.12, h * 0.04, "#f4c9d6", rx=6),
        rect(w * 0.88, h * 0.4, w * 0.08, h * 0.3, "#3f8f9a", rx=4),
    ]


def d_bunk_bed(w, h):
    return [
        rect(0, 0, w * 0.06, h, WOOD_DARK),
        rect(w * 0.94, 0, w * 0.06, h, WOOD_DARK),
        rect(0, h * 0.4, w, h * 0.08, WOOD),
        rect(w * 0.06, h * 0.3, w * 0.88, h * 0.1, "#3f6fb5", rx=8),
        rect(w * 0.08, h * 0.24, w * 0.2, h * 0.08, "#ffffff", rx=10),
        rect(0, h * 0.88, w, h * 0.08, WOOD),
        rect(w * 0.06, h * 0.78, w * 0.88, h * 0.1, "#b5523f", rx=8),
        rect(w * 0.08, h * 0.72, w * 0.2, h * 0.08, "#ffffff", rx=10),
        rect(0, h * 0.08, w, h * 0.05, WOOD),
    ]


def d_birdhouse(w, h):
    return [
        rect(0, h * 0.3, w * 0.08, h * 0.6, STEEL),
        rect(w * 0.15, h * 0.35, w * 0.75, h * 0.6, WOOD_LIGHT),
        poly([(w * 0.08, h * 0.4), (w * 0.52, 0), (w * 0.98, h * 0.4)], "#9a3b2e"),
        circle(w * 0.52, h * 0.58, w * 0.12, "#3b2a1c"),
        line(w * 0.52, h * 0.75, w * 0.52, h * 0.85, WOOD_DARK, 5),
    ]


def d_bell(w, h):
    return [
        line(w * 0.5, 0, w * 0.5, h * 0.2, OUTLINE, 4),
        path(
            f"M{w * 0.35},{h * 0.2} H{w * 0.65} Q{w * 0.75},{h * 0.3} {w * 0.8},{h * 0.75} "
            f"L{w * 0.95},{h * 0.85} H{w * 0.05} L{w * 0.2},{h * 0.75} Q{w * 0.25},{h * 0.3} {w * 0.35},{h * 0.2} Z",
            "#d4a23a",
        ),
        circle(w * 0.5, h * 0.9, w * 0.1, "#8a6a20"),
    ]


# --- the prompts -----------------------------------------------------------------------------

# (id, final width px, final height px, drawing, description)
PROMPTS = [
    {
        "dir": "01_structure_floors_walls_beams",
        "title": "Floors, roof, walls, door and beams",
        "intro": "Sprites for the structural building parts of a side-view construction game. Floors and roofs are "
        "thin horizontal planks, walls are thin vertical posts: they are seen **edge-on in a dollhouse "
        "cutaway**, so they are long and very thin. Segments are put end to end in the game, so the short ends "
        "must **tile seamlessly** (a floor next to a floor, a wall on top of a wall).",
        "sprites": [
            (
                "floor_wood",
                256,
                32,
                d_floor,
                "A wooden floor slab seen edge-on: two short planks' worth of boards, light wood, thin dark seams, a few nail heads. Tiles left-right.",
            ),
            (
                "roof_flat",
                256,
                32,
                d_roof,
                "A flat roof slab seen edge-on: wood core with red clay shingles/tar paper on top, a hint of a drip edge. Tiles left-right.",
            ),
            (
                "wall_wood",
                32,
                768,
                d_wall(WOOD),
                "A wooden wall seen edge-on (6 cells tall, 1/4 cell thick): a timber stud with vertical grain, a few faint board joints. Tiles top-bottom.",
            ),
            (
                "wall_short",
                32,
                256,
                d_wall(WOOD),
                "The same wooden wall, short (2 cells): sits above a door. Must match wall_wood exactly. Tiles top-bottom.",
            ),
            (
                "wall_stone",
                32,
                768,
                d_wall("#9a9a92", True),
                "A stone wall seen edge-on (6 cells tall): grey-beige stacked stones with mortar joints. Tiles top-bottom.",
            ),
            (
                "door_wood",
                64,
                512,
                d_door,
                "A closed wooden door seen edge-on in the cutaway (4 cells tall, 1/2 cell wide, a bit wider than a wall): darker wood, two panels, a small brass knob on the right, two dark hinges on the left.",
            ),
            (
                "beam_wood",
                512,
                128,
                d_beam_wood,
                "A heavy horizontal timber beam (4 cells long, 1 cell tall). The beam fills the bottom 26/32 of the image; the top 6/32 is empty (transparent). Dark wood, visible grain, bolt heads.",
            ),
            (
                "beam_steel",
                768,
                128,
                d_beam_steel,
                "A horizontal steel I-beam (6 cells long, 1 cell tall) seen from the side: grey-blue steel, flanges top and bottom, a row of rivets. Fills the bottom 26/32 of the image; the top 6/32 is transparent.",
            ),
        ],
    },
    {
        "dir": "02_back_walls_windows_stairs_ladder",
        "title": "Back walls, windows, stairs and ladder",
        "intro": "Sprites for the interior of a side-view dollhouse cutaway. The back wall is the wall at the back of "
        "a room, which we see through the cut; windows hang on it; stairs and a ladder connect storeys.",
        "sprites": [
            (
                "back_wall_cream",
                256,
                768,
                d_back_wall("#efe2c8"),
                "A back wall of a room (2 cells wide, 6 tall): cream plaster with a soft texture and a darker skirting board at the bottom. Fills the image edge to edge, no frame. Tiles left-right and top-bottom.",
            ),
            (
                "back_wall_sage",
                256,
                768,
                d_back_wall("#d8e4d0"),
                "The same back wall in sage green plaster (a colour variant).",
            ),
            (
                "back_wall_rose",
                256,
                768,
                d_back_wall("#e8d4d8"),
                "The same back wall in dusty rose plaster (a colour variant).",
            ),
            (
                "window_basic",
                256,
                256,
                d_window,
                "A square wooden window (2×2 cells) seen from the front: dark wood frame, four light-blue panes with a cross bar, a small glint. Fills the image edge to edge.",
            ),
            (
                "window_large",
                512,
                256,
                d_window,
                "A wide wooden window (4×2 cells), same style as window_basic, with a cross bar and maybe two more mullions.",
            ),
            (
                "stairs_basic",
                768,
                768,
                d_stairs,
                "A wooden staircase seen from the side (6×6 cells): six steps rising from the bottom left to the top right, solid stringer below the steps, a simple handrail. The lowest step starts at the bottom left corner, the highest reaches the top right corner.",
            ),
            (
                "ladder_basic",
                128,
                768,
                d_ladder,
                "A wooden ladder seen from the front (1 cell wide, 6 tall): two rails, evenly spaced rungs, from the very bottom to the very top.",
            ),
        ],
    },
    {
        "dir": "03_furniture",
        "title": "Furniture: bed, table, chair, bench, sofa",
        "intro": "Furniture sprites for a side-view dollhouse cutaway (we look at the side of each piece). Every piece "
        "stands on the **bottom edge** of its image. Asymmetric pieces face as in the reference (the game "
        "mirrors them for the other side).",
        "sprites": [
            (
                "bed_single",
                384,
                256,
                d_bed,
                "A single wooden bed (3×2 cells): tall headboard on the LEFT, low footboard on the right, mattress with a blue blanket and a white pillow at the left.",
            ),
            (
                "table_basic",
                256,
                128,
                d_table,
                "A simple wooden table (2×1 cells): the tabletop at the very top, two legs.",
            ),
            (
                "chair_basic",
                128,
                256,
                d_chair,
                "A wooden chair in profile (1×2 cells): tall backrest on the LEFT, seat at about 0.4 of the height, legs.",
            ),
            (
                "bench_basic",
                384,
                256,
                d_bench(WOOD),
                "A wooden park bench in profile/front (3×2 cells): slatted seat, slatted backrest, two sturdy legs or cast iron ends.",
            ),
            (
                "sofa_basic",
                512,
                256,
                d_sofa,
                "A cosy three-seat sofa (4×2 cells): warm red upholstery, armrests at both ends, three cushions, short wooden feet.",
            ),
        ],
    },
    {
        "dir": "04_kitchen_bathroom_lamp",
        "title": "Kitchen, bathroom and lamp",
        "intro": "Fixture sprites for a side-view dollhouse cutaway. Every piece stands on the **bottom edge** of its "
        "image.",
        "sprites": [
            (
                "sink_basic",
                256,
                256,
                d_sink,
                "A kitchen/bathroom sink (2×2 cells): white cabinet below with two doors, basin on top, a chrome tap rising behind the basin.",
            ),
            (
                "toilet_basic",
                128,
                256,
                d_toilet,
                "A white ceramic toilet in profile (1×2 cells): bowl and seat on the left, water tank on the RIGHT against the wall.",
            ),
            (
                "stove_basic",
                256,
                256,
                d_stove,
                "A small kitchen stove (2×2 cells): light grey enamel body, dark oven door with a window, two pots or burners on top, knobs.",
            ),
            (
                "lamp_basic",
                128,
                128,
                d_lamp,
                "A small table/floor lamp (1×1 cell): a warm yellow fabric shade, thin metal stem, round foot; maybe a soft glow inside the shade (no glow outside the image).",
            ),
        ],
    },
    {
        "dir": "05_nature",
        "title": "Nature: flowers, grass and trees",
        "intro": "Nature sprites for a side-view garden in a construction game. Every piece stands on the **bottom "
        "edge** of its image.",
        "sprites": [
            (
                "flower_bed",
                256,
                128,
                d_flower_bed,
                "A small raised flower bed (2×1 cells): a wooden or brick edge box of dark soil, five flowers in pink, yellow and purple with leaves.",
            ),
            (
                "grass_patch",
                256,
                128,
                d_grass,
                "A patch of lawn (2×1 cells): a band of green turf at the bottom with tufts of grass blades up to about half the height. Tiles left-right.",
            ),
            (
                "tree_small",
                384,
                640,
                d_tree,
                "A young deciduous tree (3×5 cells): a slim trunk from the bottom centre, a round, lush crown in the top two thirds, filling the width.",
            ),
            (
                "tree_large",
                640,
                1024,
                d_tree,
                "A big old deciduous tree (5×8 cells): thick trunk, a few visible branches, a wide layered crown filling the top part.",
            ),
        ],
    },
    {
        "dir": "06_residents",
        "title": "Residents",
        "intro": "Sprites for the friendly residents of a housing cooperative, who walk into the houses the player "
        "builds. **Side view, walking to the RIGHT**, standing pose, full body, feet on the bottom edge of the "
        "image. Each person is about 2.6 cells tall (333 px) in an image of 128×384. Chunky, simple "
        "proportions (a big head, a simple body), readable at 80 px tall. Each person must be clearly "
        "different: their own hairstyle, clothing shape and accessories, and the colours given. Adults of "
        "different ages; diverse, warm, respectful; no caricature.",
        "sprites": [
            (
                "resident_vera",
                128,
                384,
                d_person(2, 1, 3),
                "Vera: medium-warm skin `#c68863`, brown hair `#6b4423`, ochre-yellow clothing `#c79a2b`.",
            ),
            (
                "resident_tomas",
                128,
                384,
                d_person(0, 3, 0),
                "Tomás: light skin `#f5d0b0`, red-auburn hair `#a33b20`, blue clothing `#3f6fb5`.",
            ),
            (
                "resident_amina",
                128,
                384,
                d_person(4, 0, 2),
                "Amina: dark skin `#7a4a2b`, black hair `#2b1d14`, green clothing `#4f9a6b`.",
            ),
            (
                "resident_leo",
                128,
                384,
                d_person(1, 2, 1),
                "Leo: light-tan skin `#e0ac83`, blond hair `#c9a050`, rust-red clothing `#b5523f`.",
            ),
            (
                "resident_ida",
                128,
                384,
                d_person(3, 4, 4),
                "Ida: brown skin `#a0663f`, grey-white hair `#d8d8d8` (an older resident, maybe with glasses), purple clothing `#7a4fa0`.",
            ),
            (
                "resident_karim",
                128,
                384,
                d_person(5, 0, 5),
                "Karim: deep brown skin `#5a3520`, black hair `#2b1d14`, teal clothing `#3f8f9a`.",
            ),
            (
                "resident_noor",
                128,
                384,
                d_person(2, 2, 2),
                "Noor: medium-warm skin `#c68863`, blond hair `#c9a050`, green clothing `#4f9a6b`.",
            ),
        ],
    },
    {
        "dir": "07_tower_crane",
        "title": "Tower crane parts",
        "intro": "Sprites for a yellow tower crane seen from the side, assembled in the game from parts: a vertical "
        "mast (a lattice segment repeated upwards), a horizontal jib (a lattice segment repeated sideways), a "
        "cab, a trolley which runs along under the jib, and the hook hanging from a cable (the cable is a "
        "line drawn by the game). The segments must **tile seamlessly**.",
        "sprites": [
            (
                "crane_mast_segment",
                64,
                96,
                d_mast,
                "One segment of the crane mast: yellow steel lattice, two vertical chords at the edges, one diagonal brace and a horizontal brace at the top. Tiles top-bottom.",
            ),
            (
                "crane_jib_segment",
                128,
                56,
                d_jib,
                "One segment of the horizontal jib: yellow steel lattice, top and bottom chords, a V of diagonals. Tiles left-right.",
            ),
            (
                "crane_cab",
                192,
                136,
                d_cab,
                "The crane operator's cab, seen from the side: dark grey box with a big window on the left, maybe a yellow stripe, a ladder hatch. Hangs at the top of the mast under the jib.",
            ),
            (
                "crane_trolley",
                112,
                48,
                d_trolley,
                "The trolley: a small dark carriage with two wheels on top (running on the jib's bottom chord) and a pulley at the bottom where the cable leaves.",
            ),
            (
                "crane_hook",
                64,
                64,
                d_hook,
                "The crane hook block: a dark grey pulley block on top, a big steel hook below opening to the left, with a yellow-black safety latch. The cable attaches at the top centre.",
            ),
        ],
    },
    {
        "dir": "08_backdrop_sky_hills",
        "title": "Backdrop: sky and distant hills",
        "intro": "The backdrop behind a side-view construction site. These two are wide, full-bleed images (no "
        "transparency needed for the sky). Calm and low in contrast, so the building parts in front stay readable.",
        "sprites": [
            (
                "backdrop_sky",
                1920,
                1080,
                d_sky,
                "A gentle daytime sky: soft blue at the top fading to pale near the horizon, a few fluffy painterly clouds. Full-bleed, no ground, no sun in the middle. Tiles left-right if possible.",
            ),
            (
                "backdrop_hills",
                1920,
                360,
                d_hills,
                "Distant rolling green hills with a few tiny houses with red roofs and small trees of a friendly small town, pale and hazy (aerial perspective). Transparent above the hills. Tiles left-right.",
            ),
        ],
    },
    {
        "dir": "09_site_props",
        "title": "Site props: ground, entry flag, speech bubble",
        "intro": "Small sprites for a side-view construction site.",
        "sprites": [
            (
                "ground_tile",
                256,
                128,
                d_ground,
                "A tile of the ground seen in a side cut: a band of grass on top (about 1/5 of the height), brown soil below with a few pebbles and roots. Tiles left-right and downwards (the bottom continues as soil).",
            ),
            (
                "entry_flag",
                64,
                192,
                d_flag,
                "A little green pennant flag on a thin wooden pole, marking where the residents enter the site. The pole stands on the bottom edge.",
            ),
            (
                "speech_bubble",
                256,
                160,
                d_bubble,
                "An empty white speech bubble with a dark brown outline and a small tail pointing down from the middle of the bottom edge. Plain inside (text is drawn by the game). It is stretched as a 9-slice, so keep the corners round and the edges plain.",
            ),
        ],
    },
    {
        "dir": "10_ui_buttons_icons",
        "title": "UI: signboard buttons, hand cursor, icons",
        "intro": "User interface sprites for the menus of a motion-controlled game. Big, friendly, readable from 3 m. "
        "Buttons are stretched as **9-slice** images: keep the decorations in the corners and the edges plain "
        "enough to stretch. Seen straight from the front.",
        "sprites": [
            (
                "board_button_cream",
                384,
                128,
                d_board("#f6e7c8"),
                "A signboard button: a cream painted board inside a wooden frame, a nail head in each corner, slightly hand-made. Empty middle (the game writes the label).",
            ),
            (
                "board_button_orange",
                384,
                128,
                d_board("#d9772e"),
                "The same signboard, with an orange painted board: the main button.",
            ),
            (
                "hand_cursor",
                128,
                128,
                d_hand,
                "An open hand seen from the palm side, fingers spread a little, thumb to the right: a cursor which the player moves with their raised hand. Warm skin tone `#f2c79b`, thick dark outline.",
            ),
            (
                "icon_spanner",
                128,
                128,
                d_spanner,
                "A grey steel spanner (wrench), diagonal, the open jaw at the top right: shown while the game calibrates itself.",
            ),
            (
                "icon_check",
                96,
                96,
                d_check,
                "A round green badge with a white tick: a condition is met.",
            ),
            (
                "icon_cross",
                96,
                96,
                d_cross,
                "A round red badge with a white cross: a condition is not met yet.",
            ),
            ("icon_pause", 96, 96, d_pause, "A round orange badge with two white pause bars."),
            (
                "card_paper",
                512,
                320,
                d_card,
                "An empty paper card for a project on the city map: cream paper, softly rounded corners, a dark outline, an orange paper clip or pin at the top right. 9-slice: plain middle.",
            ),
        ],
    },
    {
        "dir": "16_office_backdrop",
        "title": "The builder's office: backdrop",
        "intro": "The builder's office in a site hut, where the player looks up what the residents gave "
        "them: the thank-you notes pinned to a cork board and the gifts on a shelf. The game lays the board, "
        "the gifts and the buttons over this picture, so it stays calm and low in contrast. Seen straight "
        "from the front.",
        "sprites": [
            (
                "office_backdrop",
                1920,
                1080,
                d_office,
                "The inside of a cosy wooden site hut, seen straight at its back wall, full-bleed (no "
                "transparency): warm wooden planks; at the top middle a small window with the yellow tower "
                "crane outside; a hard hat on a hook at the bottom left; a rolled-up blueprint and a thermos "
                "on a desk along the bottom; a red toolbox at the bottom right. The left half and the right "
                "half of the wall above the desk stay plain (the game puts the board and the shelf there). "
                "No text, no posters with writing.",
            ),
        ],
    },
    {
        "dir": "17_office_board_note",
        "title": "The builder's office: cork board and note paper",
        "intro": "The cork board of the builder's office and the paper of the thank-you notes which the "
        "residents pin to it. Both are stretched as **9-slice** images: keep the decorations in the corners "
        "and the edges plain enough to stretch. Seen straight from the front.",
        "sprites": [
            (
                "office_corkboard",
                768,
                512,
                d_corkboard,
                "An empty cork pin board in a dark wooden frame: light brown cork with its grain, the frame "
                "with a screw in each corner. Nothing pinned on it (the game pins the notes). 9-slice: plain "
                "cork in the middle, a plain frame along the edges.",
            ),
            (
                "office_note",
                384,
                256,
                d_note,
                "An empty note card pinned to a board: cream paper, a slightly curled corner at the bottom "
                "right, a red round pushpin at the top middle, a soft dark outline. Empty (the game writes the "
                "note by hand). 9-slice: the pin stays in the top middle, the edges are plain.",
            ),
        ],
    },
    {
        "dir": "18_gift_parts",
        "title": "The residents' gifts: workbench, double bed, little kitchen",
        "intro": "Furniture which residents of the first steps give the player (Sam's workbench, Fatima's "
        "double bed, Yuki's little kitchen), for a side-view dollhouse cutaway (we look at the side of each "
        "piece). Every piece stands on the **bottom edge** of its image. They must look as if they belong with "
        "the bed, the table, the stove and the sink which are already painted (the same wood, the same "
        "outlines). Asymmetric pieces face as in the reference (the game mirrors them for the other side).",
        "sprites": [
            (
                "workbench",
                384,
                208,
                d_workbench,
                "Sam's carpenter's workbench (3 cells wide), built from leftover planks: a thick light-wood top "
                "a fifth of the way down, the tools on it above, sturdy dark legs with a cross rail low down, a small steel vice at the "
                "right end, a red-handled hand saw and a steel ruler lying on the top. Homemade, a little "
                "rough, friendly.",
            ),
            (
                "bed_double",
                512,
                256,
                d_bed_double,
                "Fatima's double bed (4×2 cells): the same wooden style as the single bed, but wider: a tall "
                "headboard on the LEFT, a low footboard on the right, a warm yellow patchwork quilt, two white "
                "pillows at the left, one a little behind the other.",
            ),
            (
                "kitchenette",
                512,
                256,
                d_kitchenette,
                "Yuki's little kitchen (4×2 cells): one cream kitchen cabinet with a light-wood counter on "
                "top, a stove on the LEFT half (two dark hot plates on the counter, a dark oven door below) "
                "and a sink on the RIGHT half (a steel basin set into the counter, a curved steel tap, two "
                "cupboard doors below). It reads at a glance as both a stove and a sink.",
            ),
        ],
    },
    {
        "dir": "19_gift_crane_looks",
        "title": "The residents' gifts: lantern and windsock on the crane",
        "intro": "Two decorations which residents hang on the player's yellow tower crane (seen from the "
        "side): Priya's paper lantern, which hangs from the jib on a short cord, and Mei's windsock, which "
        "stands on a short pole at the outer end of the jib and blows to the right. The game draws them "
        "small, over the crane which is already painted, so they must read clearly from far away: bold "
        "simple shapes.",
        "sprites": [
            (
                "crane_lantern",
                64,
                128,
                d_lantern,
                "Priya's round paper lantern: warm orange paper with thin ribs, dark little caps at the top "
                "and the bottom, a short dark cord rising from the top centre to the top edge of the image "
                "(the game hangs it there from the jib), a small red tassel below. It glows softly from "
                "inside.",
            ),
            (
                "crane_windsock",
                192,
                128,
                d_windsock,
                "Mei's windsock: a short steel pole at the very LEFT edge, from the top to the bottom of the "
                "image (the game stands it on the jib), and a cone of fabric in orange and white stripes "
                "hanging from a ring at its top, filled by the wind and blowing to the right, narrowing and "
                "drooping a little towards its open end.",
            ),
        ],
    },
    {
        "dir": "22_gifts_next_steps",
        "title": "The residents' gifts of the next steps: bathtub, bunk bed, birdhouse, bell",
        "intro": "Gifts which residents of the next steps give the player: Olga's bathtub and Nikola's "
        "bunk bed (furniture for a side-view dollhouse cutaway: we look at the side of each piece, and "
        "each stands on the **bottom edge** of its image; they must look as if they belong with the "
        "bed and the sink which are already painted), and two decorations for the player's yellow tower "
        "crane, seen from the side: Kofi's birdhouse, fixed to the side of the mast, and Lucía's little "
        "brass bell, hanging under the cab. The game draws the decorations small, so they need bold "
        "simple shapes. Asymmetric pieces face as in the reference (the game mirrors them).",
        "sprites": [
            (
                "bathtub",
                512,
                256,
                d_bathtub,
                "Olga's old bathtub (4×2 cells): a white enamel clawfoot tub with a rounded rim, "
                "standing on four little brass feet on the bottom edge, a curved steel tap rising at the "
                "LEFT end, a hint of light-blue water and a few soap bubbles just below the rim.",
            ),
            (
                "bunk_bed",
                384,
                512,
                d_bunk_bed,
                "Nikola's homemade bunk bed (3×4 cells): two wooden beds one above the other between "
                "two tall dark-wood posts, the lower bed with a rust-red blanket, the upper one with a "
                "blue blanket and a low guard rail, a white pillow at the LEFT of each, and a short "
                "ladder of three rungs at the right end leading up to the upper bed. Friendly, a "
                "little handmade.",
            ),
            (
                "crane_birdhouse",
                112,
                144,
                d_birdhouse,
                "Kofi's wooden birdhouse: a short steel bracket at the very LEFT edge (the game fixes it "
                "to the mast there), a light-wood box with a red pointed roof, a round dark entrance "
                "hole with a little perch below it, and a small sparrow peeking out of the hole.",
            ),
            (
                "crane_bell",
                72,
                104,
                d_bell,
                "Lucía's little brass bell: a short dark cord from the top centre to the top edge of the "
                "image (the game hangs it there under the cab), a shiny golden-brass bell with a flared "
                "rim, a soft highlight on its left side, and its round clapper just showing below the "
                "rim.",
            ),
        ],
    },
    {
        "dir": "23_street_lamp",
        "title": "The street lamp for the outdoor levels",
        "intro": "An outdoor lamp for a side-view garden in a construction game (we look at its side; it "
        "stands on the **bottom edge** of its image). It must look as if it belongs with the bench, "
        "the table lamp and the trees which are already painted.",
        "sprites": [
            (
                "lamp_street",
                128,
                512,
                d_street_lamp,
                "A modern street lamp (1×4 cells): a slim dark green steel post rising from a small "
                "square foot on the bottom edge, and at the top a short arm reaching to the RIGHT with a "
                "flat rectangular lamp head, a band of soft white light along its underside (no glow "
                "outside the image).",
            ),
        ],
    },
    {
        "dir": "24_washbasin",
        "title": "The washbasin of the washrooms",
        "intro": "A washbasin for a side-view dollhouse cutaway (we look at its side; it stands on the "
        "**bottom edge** of its image). It must look as if it belongs with the toilet, the bathtub and the "
        "kitchen sink which are already painted, and yet read at a glance as a washbasin of a washroom, not "
        "as the kitchen sink (which is a cabinet with two doors and a counter).",
        "sprites": [
            (
                "washbasin",
                256,
                256,
                d_washbasin,
                "A washbasin (2×2 cells): a white ceramic pedestal washbasin, a rounded basin about a "
                "third of the way down with a thin white rim, standing on a slim white pedestal which "
                "widens a little down to the bottom edge; a small chrome tap rising behind the LEFT end "
                "of the basin and bending over it; a pink bar of soap on the rim at the right and a small "
                "teal hand towel hanging from the right side of the basin. No cabinet, no doors, no "
                "mirror.",
            ),
        ],
    },
    {
        "dir": "21_residents_next_steps",
        "title": "Residents of the next steps: Olga, Kofi, Lucía, Nikola",
        "intro": "Four more residents of the housing cooperative, who ask for the levels between the small "
        "home and the first home. They must look as if they belong with the residents already painted: "
        "**side view, walking to the RIGHT**, standing pose, full body, feet on the bottom edge of the "
        "image. Each person is about 2.6 cells tall (333 px) in an image of 128×384. Chunky, simple "
        "proportions (a big head, a simple body), readable at 80 px tall. Each person must be clearly "
        "different: their own hairstyle, clothing shape and accessories, and the colours given. "
        "Diverse, warm, respectful; no caricature.",
        "sprites": [
            (
                "resident_olga",
                128,
                384,
                d_person(0, 2, 5),
                "Olga: a woman in her fifties who swims in the lake every morning; light skin `#f5d0b0`, "
                "blond hair `#c9a050` in a braid wound around her head, a teal knitted cardigan `#3f8f9a` "
                "over a long skirt, a rolled striped towel under her arm.",
            ),
            (
                "resident_kofi",
                128,
                384,
                d_person(5, 0, 3),
                "Kofi: a young man who watches birds; deep brown skin `#5a3520`, short black hair "
                "`#2b1d14`, an ochre-yellow field jacket `#c79a2b` with many pockets, a pair of "
                "binoculars on a strap round his neck, sturdy boots.",
            ),
            (
                "resident_lucia",
                128,
                384,
                d_person(1, 1, 0),
                "Lucía: a cello teacher in her thirties; light-tan skin `#e0ac83`, brown wavy hair "
                "`#6b4423` to her shoulders, a blue dress `#3f6fb5`, a cello case on her back (its neck "
                "rising above her shoulder).",
            ),
            (
                "resident_nikola",
                128,
                384,
                d_person(0, 4, 1),
                "Nikola: a grandfather; light skin `#f5d0b0`, grey-white hair `#d8d8d8` and a short grey "
                "moustache, a rust-red cardigan `#b5523f` over a shirt, a flat cap, a little paper kite "
                "for his grandchildren in one hand.",
            ),
        ],
    },
]


def svg(w, h, body, background=None):
    bg = f'<rect width="{w}" height="{h}" fill="{background}"/>' if background else ""
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">'
        f"{bg}{''.join(body)}</svg>\n"
    )


def layout(sprites, sheet_w=1536, sheet_h=1024, margin=24, pad=40):
    """Shelf-pack the sprites, then scale the packing to fit the sheet."""

    def pack(scale, width):
        x = y = 0.0
        row = 0.0
        places = []
        for _, w, h, _, _ in sprites:
            sw, sh = w * scale, h * scale
            if x > 0 and x + sw > width:
                x, y, row = 0.0, y + row + pad, 0.0
            places.append((x, y, sw, sh))
            x += sw + pad
            row = max(row, sh)
        return places, y + row

    lo, hi = 0.01, 4.0
    for _ in range(60):
        mid = (lo + hi) / 2
        places, total = pack(mid, sheet_w - 2 * margin)
        if total <= sheet_h - 2 * margin - 20 and all(
            px + pw <= sheet_w - 2 * margin for px, _, pw, _ in places
        ):
            lo = mid
        else:
            hi = mid
    places, _ = pack(lo, sheet_w - 2 * margin)
    body = []
    for i, ((sid, w, h, draw, _), (px, py, pw, ph)) in enumerate(zip(sprites, places), 1):
        ox, oy = margin + px, margin + py + 20
        body.append(
            f'<rect x="{ox:.1f}" y="{oy:.1f}" width="{pw:.1f}" height="{ph:.1f}" fill="none" stroke="#999" stroke-width="1.5" stroke-dasharray="6 4"/>'
        )
        body.append(
            f'<g transform="translate({ox:.1f},{oy:.1f}) scale({pw / w:.5f},{ph / h:.5f})">{"".join(draw(w, h))}</g>'
        )
        body.append(
            f'<text x="{ox:.1f}" y="{oy - 5:.1f}" font-family="sans-serif" font-size="16" fill="#888">{i}</text>'
        )
    return svg(sheet_w, sheet_h, body, "#ffffff")


def render(svg_path):
    png = svg_path.with_suffix(".png")
    subprocess.run(
        ["inkscape", str(svg_path), "--export-type=png", f"--export-filename={png}"],
        check=True,
        capture_output=True,
    )


def prompt_text(p):
    rows = "\n".join(
        f"| {i} | `{sid}` | {w}×{h} | {desc} |"
        for i, (sid, w, h, _, desc) in enumerate(p["sprites"], 1)
    )
    sheet = "\n".join(
        f"{i}. **{sid}** ({w}×{h} px, aspect {w / math.gcd(w, h):.0f}:{h / math.gcd(w, h):.0f}): {desc}"
        for i, (sid, w, h, _, desc) in enumerate(p["sprites"], 1)
    )
    singles = "\n\n".join(
        f"**{sid}**\n\n```text\nOne game sprite for the side-view construction game Baugenossen, in the style described "
        f"before (warm hand-drawn picture-book cartoon, dark brown outlines, strict orthographic side view, "
        f"transparent background, no shadow, no text). {desc} The image has the exact aspect ratio {w // math.gcd(w, h)}:{h // math.gcd(w, h)} "
        f"(final size {w}×{h} px) and the object fills it as in the attached reference `{sid}.png`.\n```"
        for sid, w, h, _, desc in p["sprites"]
    )
    return f"""# Baugenossen sprites — {p['title']}

{HOWTO}
| # | ID | Final size (px) | What |
|---|---|---|---|
{rows}

## Prompt (one sprite sheet)

```text
Create a sprite sheet for "Baugenossen", a cosy, nonviolent 2D construction puzzle game: the player \
builds houses and gardens for a housing cooperative with a tower crane, seen from the side like a \
dollhouse cutaway. {p['intro'].replace('**', '')}

Follow the attached sheet_layout.png exactly: one sprite in each dashed box, in the same position, \
with the same proportions, nothing outside the boxes, generous empty space between the sprites, and \
no dashed boxes or numbers in the result. The other attached pictures are flat placeholder drawings \
of each sprite: keep their proportions, orientation and content, but paint them properly.

The sprites:

{sheet}

{STYLE.replace('**', '').replace('`', '')}
```

## Per-sprite prompts (if the sheet goes wrong)

Paste the style block above first in the chat, then one of these per image, with the matching \
reference PNG attached.

{singles}
"""


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    index = []
    only = sys.argv[2:]
    for p in PROMPTS:
        if only and p["dir"] not in only:
            continue
        d = OUT / p["dir"]
        d.mkdir(exist_ok=True)
        for sid, w, h, draw, _ in p["sprites"]:
            path_ = d / f"{sid}.svg"
            path_.write_text(svg(w, h, draw(w, h)))
            render(path_)
        sheet = d / "sheet_layout.svg"
        sheet.write_text(layout(p["sprites"]))
        render(sheet)
        (d / "prompt.md").write_text(prompt_text(p))
        files = list(d.iterdir())
        assert len(files) <= 20, (d, len(files))
        index.append(
            f"* `{p['dir']}/` — {p['title']} ({len(p['sprites'])} sprites, {len(files)} files)"
        )
    readme = OUT / "README.md"
    if only and readme.exists():
        # Only some prompts: keep the index of the others.
        lines = readme.read_text().rstrip("\n").split("\n")
        kept = [
            x for x in lines if not any(f"`{p['dir']}/`" in x for p in PROMPTS if p["dir"] in only)
        ]
        readme.write_text("\n".join(kept + index) + "\n")
        return
    readme.write_text(
        "# Baugenossen sprite prompts for ChatGPT\n\n"
        "One directory per prompt. Each holds `prompt.md` (the sheet prompt, then a prompt per sprite), "
        "`sheet_layout.svg/png` (where each sprite goes, numbered as in the prompt), and a reference "
        "`<id>.svg/png` per sprite drawn after the game's placeholder art (`scenes/art/part_art.gd`) at the "
        "final size: 128 px per grid cell, 4× the game's 32 px.\n\n" + "\n".join(index) + "\n"
    )


if __name__ == "__main__":
    main()
