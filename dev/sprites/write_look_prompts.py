"""Write the ChatGPT prompts for the looks which the residents give and which the journeyman's book
gives (DESIGN.md, 4.1), so that they are painted instead of drawn in code (scenes/art/outfit_looks.gd):

* 13_webcam_master_helmet: the master builder's hard hat with a golden band, on the five views of the
  worker templates (the same templates as the helmet and the vest, so that cut_worker.py aligns the
  paintings by their dots);
* 14_webcam_neckerchief: the journeyman's red neckerchief, upright (in the push-up position, the head
  hides the neck);
* 15_outfit_badges: Vera's flower for the helmet and Amina's patch of the cooperative for the vest,
  as small stickers which the game places on the helmet and the vest;
* 20_gift_outfit_badges: the same for the first steps: Maya's paintbrushes in the pocket of the vest
  and Fatima's headlamp on the helmet.

Run: venv/bin/python dev/sprites/write_look_prompts.py [<output directory> [<prompt directory>...]]
(default ~/Downloads/baugenossen; needs inkscape to render the SVGs, and Pillow). With prompt
directories, only those are written.
"""

import pathlib
import subprocess
import sys
from typing import List, Tuple

from PIL import Image

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

from worker_templates import ALL_VIEWS, MAGENTA, SIZE, UPRIGHT_VIEWS  # noqa: E402
from write_worker_prompt import dots, render, svg  # noqa: E402

OUT = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "~/Downloads/baugenossen").expanduser()

GOLD = "#b8860b"
GOLD_DARK = "#7a5a00"
KERCHIEF = "#b0242a"
FAINT = 'opacity="0.35"'

STYLE = """\
- Style: warm, hand-drawn, friendly picture-book cartoon with clean dark brown outlines (#3B2A1C) and \
soft shading, matching a cosy construction game and the helmet and the vest which are already painted \
for it. No text, letters, numbers, logos or watermarks."""

KEEP_TEMPLATE = """\
- Keep the canvas, the figure, its pose and the camera angle EXACTLY as in the template: the same \
pixels, the same size, nothing moved, cropped or redrawn. Only add what is asked on top.
- Keep the magenta background flat pure magenta #FF00FF everywhere outside the figure, with no \
shadow, glow, floor or scenery. Keep the uncovered grey parts flat neutral grey. Do not paint a face, \
skin, hair, hands or any other clothes.
- Keep every black dot visible: where your painting covers a dot, paint the dot again on top, the \
same size, in the same place.
- Use no grey, no magenta, no pink and no black in what you paint, except thin dark brown outlines \
(#3B2A1C)."""

MASTER_PROMPT = """\
# Baugenossen — the master builder's hard hat (golden band)

The journeyman's book of the game (DESIGN.md, 4.1) gives the player a title: with 9 stamps they are a \
**master builder** and wear **a golden band around their hard hat** in the webcam picture. The game \
draws the band in code for now (`scenes/art/outfit_looks.gd`: a flat gold stripe over the painted \
helmet, which does not follow the shell's curve); this prompt paints the whole master's helmet instead, \
one per view, over the same templates as the worker's helmet and vest (`11_webcam_helmet_and_vest`, \
`12_webcam_upright`).

## Files

| View | Template (attach this) | Placement reference (attach this) | Camera and pose |
|---|---|---|---|
{rows}

* `template_<view>.png`: the grey placeholder player on flat magenta, with a black dot on every key \
point (the same templates as for the helmet and the vest).
* `reference_<view>.png`: where the helmet goes (yellow) and where its golden band runs (gold), \
for the placement only.

## How to use

One chat per view (five images): attach `template_<view>.png` and `reference_<view>.png`, paste the \
prompt with the view's line filled in. Paint **only the helmet**, no vest: the game draws the vest of \
the worker below it. Cut each painting with `dev/sprites/cut_worker.py` (aligned by the dots; it finds \
the helmet as the yellow piece) into `assets/sprites/worker/helmet_master_<view>.png`; the game then \
draws it instead of `helmet_<view>.png` for a master builder (to wire in `WorkerOutfit` and \
`OutfitLooks`, and `cut_worker.py` needs an option for the output name).

## Prompt

```text
Paint a construction worker's hard hat over the attached template: a placeholder person, in grey, as a webcam sees them, on a flat magenta background, with small black dots on the joints.

The view: <paste the view's line from below>

Paint exactly one thing over the grey figure, where the second attached picture (the placement reference) puts it: a classic yellow construction hard hat (safety helmet) on the head, the helmet of a MASTER builder: a smooth rounded yellow shell with a raised ridge from front to back, a short peak/brim at the front, a dark headband edge, a little specular highlight, and a GOLDEN BAND running all around the shell just above the brim: a band of polished gold (#D4A017, with a warm light highlight and a darker #7A5A00 edge), about a fifth as tall as the shell, which follows the curve of the shell and is foreshortened with it. It sits on the head as a real helmet does, low on the forehead just above the eyebrows, and turns exactly with the head of the template (same angle, same foreshortening, same size: as wide as the head and its ears plus a little brim). No chin strap, no logo, no star, no vest.

Rules (they matter, the picture is cut out by its colours afterwards):
{keep}
- The shell stays clearly yellow (#F2C230) above and below the band: the band must not cover the whole helmet.
{style}
- Output a square 1024×1024 image.
```

The view lines:

{view_lines}

## If it goes wrong

* **It paints the vest, too**: "Only the helmet: leave the torso grey."
* **The band is flat or straight across**: "The band wraps around the rounded shell: it curves with \
the shell, and we see it foreshortened at the sides."
* **The whole helmet turns gold**: "The shell stays yellow; only a band just above the brim is gold."
"""

KERCHIEF_PROMPT = """\
# Baugenossen — the journeyman's red neckerchief (upright)

The journeyman's book of the game (DESIGN.md, 4.1) gives the player a title: with 3 stamps they are a \
**journeyman** and wear **a red neckerchief**, after the journeymen on their Wanderschaft (the songs of \
the game's music), who wear a narrow tie or a kerchief at the neck. The game draws it in code for now \
(`scenes/art/outfit_looks.gd`: a red triangle); this prompt paints it, upright only (in the menus; in \
the push-up position the head hides the neck, so the game does not show it there).

## Files

| View | Template (attach this) | Placement reference (attach this) | Camera and pose |
|---|---|---|---|
{rows}

* `template_upright.png`: the grey placeholder player on flat magenta, with a black dot on every key \
point (the same template as for the upright helmet and vest).
* `reference_upright.png`: where the neckerchief goes (red), over the faint outline of the vest which \
the game draws below it.

## How to use

Attach `template_upright.png` and `reference_upright.png`, paste the prompt and ask for one image. \
Paint **only the neckerchief**: the game draws it over the worker's vest. Cut it with \
`dev/sprites/cut_worker.py` (aligned by the dots; without yellow, the whole paint is one piece) into \
`assets/sprites/worker/neckerchief_upright.png`; the game then draws it instead of the red triangle \
(to wire in `OutfitLooks`, and `cut_worker.py` needs an option for the output name).

## Prompt

```text
Paint a journeyman carpenter's neckerchief over the attached template: a placeholder person, in grey, standing upright and facing the camera as a webcam sees them, on a flat magenta background, with small black dots on the joints.

The view: <paste the view's line from below>

Paint exactly one thing over the grey figure, where the second attached picture (the placement reference) puts it: a deep red neckerchief (#B0242A, with soft darker folds) as the travelling journeymen of the old craft guilds wear it: a cotton kerchief folded into a narrow band, tied around the neck under the chin with a small knot in the front, its two short ends hanging down onto the chest in a V. It sits on the neck and the top of the chest only, between the shoulders, not on the shoulders. Nothing else: no vest, no shirt, no helmet.

Rules (they matter, the picture is cut out by its colours afterwards):
{keep}
{style}
- Output a square 1024×1024 image.
```

The view line:

{view_lines}

## If it goes wrong

* **A business tie**: "Not a necktie: a soft cotton kerchief, folded and knotted at the neck, the old \
craft guilds' way."
* **It paints a shirt or the vest**: "Only the neckerchief: the rest of the torso stays grey."
"""

BADGES_PROMPT = """\
# Baugenossen — Vera's flower and Amina's patch (stickers on the clothes)

Two residents of the game give the player something to wear in the webcam picture (DESIGN.md, 4.1): \
**Vera pins a flower from her flower bed onto the helmet**, and **Amina sews the patch of the \
cooperative onto the vest**. The game draws both in code for now (`scenes/art/outfit_looks.gd`: \
five pink circles, and a blue circle with a little house); this prompt paints them as two small \
stickers, which the game places on the painted helmet and vest (and mirrors for the other side).

| # | ID | Final size (px) | What |
|---|---|---|---|
| 1 | `look_helmet_flower` | 160×160 | A small bunch of two or three pink garden flowers (cosmos), with a few green leaves and short stems gathered at the bottom left, as if tucked into the side of a hard hat. Seen from the front. |
| 2 | `look_vest_patch` | 160×160 | A round embroidered patch of the housing cooperative: a dark blue (#2E5E8C) fabric disc with a cream stitched border, and in the middle, embroidered in cream and orange, a little house with a pitched roof and a heart in its door. Seen straight from the front. |

## How to use

Attach `sheet_layout.png` and the two references, paste the prompt and ask for one image. Crop each \
sticker out, key out the background and scale it to the final size; save them as \
`assets/sprites/worker/look_helmet_flower.png` and `look_vest_patch.png`. The game then draws them \
instead of the code drawings (to wire in `OutfitLooks`: the flower on the side of the helmet's \
painted shell, the patch on the vest at the left shoulder, both with the transforms of the helmet and \
the vest).

## Prompt

```text
Create two small stickers for "Baugenossen", a cosy, nonviolent construction game, which are drawn over a player's hard hat and hi-vis vest in a webcam picture. They are seen at a small size, so they must read clearly: bold simple shapes, clean outlines.

Follow the attached sheet_layout.png exactly: one sticker in each dashed box, in the same position and size, nothing outside the boxes, and no dashed boxes or numbers in the result. The other attached pictures are crude placeholder drawings of each sticker: keep their content and proportions, but paint them properly.

1. look_helmet_flower (square): A small bunch of two or three pink garden flowers (cosmos, #E05A8A with yellow middles), with a few green leaves and short stems gathered at the bottom left, as if tucked into the side of a hard hat. Seen from the front.
2. look_vest_patch (square): A round embroidered patch of the housing cooperative: a dark blue (#2E5E8C) fabric disc with a cream stitched border, and in the middle, embroidered in cream and orange, a little house with a pitched roof and a heart in its door. Seen straight from the front, flat, with a little stitch texture.

Rules:
- Flat pure magenta #FF00FF background around the stickers, no anti-aliased magenta fringe, no shadow, no glow.
- No magenta, no pink close to magenta in the stickers other than the flowers' warm pink (#E05A8A); no grey.
{style}
- Output a square 1024×1024 image.
```

## If it goes wrong

* **Letters on the patch**: "No text on the patch: only the embroidered house with the heart."
* **The flowers are too detailed to read small**: "Fewer, bigger petals, bold outlines: it is seen \
at 40 pixels."
"""

GIFT_BADGES_PROMPT = """\
# Baugenossen — Maya's paintbrushes and Fatima's headlamp (stickers on the clothes)

Two residents of the first steps (DESIGN.md, 5.3) give the player something to wear in the webcam \
picture (DESIGN.md, 4.1): **Maya tucks two of her paintbrushes into the pocket of the vest** (she asked \
for the hut with a door, to paint in), and **Fatima gives her headlamp for the helmet** (she asked for \
the room for the night). Like Vera's flower and Amina's patch (`15_outfit_badges`), they are two small \
stickers, which the game places on the painted helmet and vest (and mirrors for the other side).

| # | ID | Final size (px) | What |
|---|---|---|---|
| 1 | `look_vest_brushes` | 160×160 | Two paintbrushes standing in a small breast pocket of the hi-vis vest: an orange-yellow fabric pocket with a stitched edge across the bottom half, and two wooden brushes sticking out of it at slightly different angles, their bristles up, dipped in paint (one sky blue, one leafy green), a few little paint dots on the pocket. Seen straight from the front. |
| 2 | `look_helmet_lamp` | 160×160 | A small headlamp seen from the front: a round lamp housing in dark green with a bright warm glass lens in the middle and a short beam of soft yellow light fanning out a little, on a piece of black elastic strap running left to right behind it, as it sits on the front of a hard hat. |

## How to use

Attach `sheet_layout.png` and the two references, paste the prompt and ask for one image. Crop each \
sticker out, key out the background and scale it to the final size; save them as \
`assets/sprites/worker/look_vest_brushes.png` and `look_helmet_lamp.png`. The game then draws them \
like the flower and the patch (to wire in `Recognition.OUTFIT_LOOKS` and `OutfitLooks`: the brushes on \
the vest at the right chest, opposite the patch; the lamp on the front of the helmet's shell, above the \
brim, both with the transforms of the helmet and the vest).

## Prompt

```text
Create two small stickers for "Baugenossen", a cosy, nonviolent construction game, which are drawn over a player's hard hat and hi-vis vest in a webcam picture. They are seen at a small size, so they must read clearly: bold simple shapes, clean outlines.

Follow the attached sheet_layout.png exactly: one sticker in each dashed box, in the same position and size, nothing outside the boxes, and no dashed boxes or numbers in the result. The other attached pictures are crude placeholder drawings of each sticker: keep their content and proportions, but paint them properly.

1. look_vest_brushes (square): Two paintbrushes standing in a small breast pocket of a hi-vis vest: an orange-yellow (#F2A51A) fabric pocket with a stitched edge across the bottom half of the square, and two wooden brushes sticking out of it at slightly different angles, bristles up, dipped in paint (one sky blue #3F88C5, one leafy green #5AA469), with silver ferrules, a few small paint dots on the pocket. Seen straight from the front.
2. look_helmet_lamp (square): A small headlamp seen from the front: a round lamp housing in dark green (#2F5D3A) with a bright warm glass lens in the middle and a short, soft beam of pale yellow light (#FFE9A0) fanning out downwards a little, on a piece of dark elastic strap running left to right behind it, as it sits on the front of a hard hat.

Rules:
- Flat pure magenta #FF00FF background around the stickers, no anti-aliased magenta fringe, no shadow, no glow outside the beam.
- No magenta, no pink, no grey in the stickers.
{style}
- Output a square 1024×1024 image.
```

## If it goes wrong

* **The brushes are too thin to read small**: "Fewer details, thicker handles and bristles, bold \
outlines: it is seen at 40 pixels."
* **The headlamp looks like a torch or a camera**: "A headlamp: a round lamp on an elastic head strap, \
the strap running out to both sides."
* **The beam floods the square**: "Only a short, soft beam just below the lens; the rest is flat magenta."
"""


def bounds(svg_text: str, path: pathlib.Path) -> Tuple[int, int, int, int]:
    """The box of what the SVG paints on magenta (left, top, right, bottom)."""
    path.write_text(svg_text)
    render(path)
    image = Image.open(path.with_suffix(".png")).convert("RGB")
    background = Image.new("RGB", image.size, MAGENTA)
    from PIL import ImageChops

    box = ImageChops.difference(image, background).getbbox()
    path.unlink()
    path.with_suffix(".png").unlink()
    return box


def band(view, folder: pathlib.Path) -> List[str]:
    """The golden band over the view's helmet: a stripe just above its brim, clipped to it."""
    name, _, _, _, helmet, _ = view
    left, top, right, bottom = bounds(svg(helmet()), folder / f"_helmet_{name}.svg")
    height = bottom - top
    y = bottom - 0.55 * height
    return [
        f'<clipPath id="shell">{"".join(helmet())}</clipPath>',
        f'<rect x="{left}" y="{y:.0f}" width="{right - left}" height="{0.2 * height:.0f}" '
        f'fill="{GOLD}" stroke="{GOLD_DARK}" stroke-width="6" clip-path="url(#shell)"/>',
    ]


def kerchief(view) -> List[str]:
    """The neckerchief under the chin: a knot and two short ends in a V."""
    _, _, k, _, _, _ = view
    left, right = k["left_shoulder"], k["right_shoulder"]
    middle = (left[0] + right[0]) / 2
    width = right[0] - left[0]
    top = left[1] - 0.2 * width
    w = 0.13 * width
    return [
        f'<path d="M{middle - w:.0f},{top:.0f} L{middle + w:.0f},{top:.0f} '
        f'L{middle + 0.3 * w:.0f},{top + 0.55 * w:.0f} L{middle - 0.3 * w:.0f},{top + 0.55 * w:.0f} Z" '
        f'fill="{KERCHIEF}"/>',
        f'<path d="M{middle - 0.3 * w:.0f},{top + 0.5 * w:.0f} L{middle - 1.1 * w:.0f},{top + 2.2 * w:.0f} '
        f"L{middle - 0.3 * w:.0f},{top + 2.0 * w:.0f} L{middle:.0f},{top + 0.7 * w:.0f} "
        f"L{middle + 0.3 * w:.0f},{top + 2.0 * w:.0f} L{middle + 1.1 * w:.0f},{top + 2.2 * w:.0f} "
        f'L{middle + 0.3 * w:.0f},{top + 0.5 * w:.0f} Z" fill="{KERCHIEF}"/>',
        f'<circle cx="{middle:.0f}" cy="{top + 0.5 * w:.0f}" r="{0.35 * w:.0f}" fill="#7a1418"/>',
    ]


def fill(prompt: str, rows: List[str], lines: List[str]) -> str:
    return (
        prompt.replace("{rows}", "\n".join(rows))
        .replace("{view_lines}", "\n".join(lines))
        .replace("{keep}", KEEP_TEMPLATE)
        .replace("{style}", STYLE)
    )


def write_on_templates(name: str, views, extra, faint_vest: bool, prompt: str) -> None:
    """The templates and the references as PNG only (the SVGs are removed after rendering, so
    that five views stay within the 20 files which ChatGPT takes)."""
    folder = OUT / name
    folder.mkdir(parents=True, exist_ok=True)
    rows, lines = [], []
    for view in views:
        view_name, desc, k, body, helmet, vest = view
        template = folder / f"template_{view_name}.svg"
        template.write_text(svg(body() + dots(k, view_name)))
        render(template)
        template.unlink()
        shown = []
        if faint_vest:
            shown.append(f'<g {FAINT}>{"".join(vest())}</g>')
        else:
            shown.extend(helmet())
        reference = folder / f"reference_{view_name}.svg"
        reference.write_text(svg(body() + shown + extra(view, folder) + dots(k, view_name)))
        render(reference)
        reference.unlink()
        rows.append(
            f"| `{view_name}` | `template_{view_name}.png` | `reference_{view_name}.png` | {desc} |"
        )
        lines.append(f"* **{view_name}**: {desc}")
    (folder / "prompt.md").write_text(fill(prompt, rows, lines))
    files = list(folder.iterdir())
    assert len(files) <= 20, len(files)
    print(folder, len(files))


def flower_reference() -> str:
    petals = "".join(
        f'<circle cx="{cx}" cy="{cy}" r="16" fill="#e05a8a" stroke="#3b2a1c" stroke-width="3"/>'
        for cx, cy in [(104, 52), (132, 76), (120, 108), (86, 104), (76, 72)]
    )
    return (
        '<path d="M40,150 Q70,120 100,82" stroke="#3d7a35" stroke-width="6" fill="none"/>'
        '<ellipse cx="62" cy="118" rx="18" ry="8" fill="#5aa469" transform="rotate(-40 62 118)"/>'
        + petals
        + '<circle cx="104" cy="82" r="12" fill="#f2c14e"/>'
    )


def patch_reference() -> str:
    return (
        '<circle cx="80" cy="80" r="70" fill="#2e5e8c" stroke="#3b2a1c" stroke-width="4"/>'
        '<circle cx="80" cy="80" r="58" fill="none" stroke="#f4ead6" stroke-width="4" stroke-dasharray="8 6"/>'
        '<path d="M48,112 L48,74 L80,46 L112,74 L112,112 Z" fill="#f4ead6"/>'
        '<path d="M80,108 l-10,-10 a6,6 0 0 1 10,-8 a6,6 0 0 1 10,8 Z" fill="#ff7a1a"/>'
    )


def write_sheet_layout(folder: pathlib.Path) -> None:
    """Two square boxes side by side on a square sheet."""
    boxes = []
    for i, x in enumerate([160, 584]):
        boxes.append(
            f'<rect x="{x}" y="352" width="280" height="280" fill="none" stroke="#000" '
            f'stroke-width="4" stroke-dasharray="16 10"/>'
            f'<text x="{x + 10}" y="390" font-family="sans-serif" font-size="36">{i + 1}</text>'
        )
    layout = folder / "sheet_layout.svg"
    layout.write_text(svg(boxes, "#ffffff"))
    render(layout)
    layout.unlink()


def write_badges() -> None:
    folder = OUT / "15_outfit_badges"
    folder.mkdir(parents=True, exist_ok=True)
    for name, body in [
        ("look_helmet_flower", flower_reference()),
        ("look_vest_patch", patch_reference()),
    ]:
        reference = folder / f"{name}.svg"
        reference.write_text(svg([body], "#ffffff", 160, 160))
        render(reference)
        reference.unlink()
    write_sheet_layout(folder)
    (folder / "prompt.md").write_text(BADGES_PROMPT.replace("{style}", STYLE))
    print(folder, len(list(folder.iterdir())))


def brushes_reference() -> str:
    return (
        '<rect x="52" y="34" width="12" height="70" fill="#b07a45" stroke="#3b2a1c" stroke-width="3" '
        'transform="rotate(-12 58 104)"/>'
        '<path d="M44,40 Q50,14 62,36 Z" fill="#3f88c5" stroke="#3b2a1c" stroke-width="3" transform="rotate(-12 58 104)"/>'
        '<rect x="94" y="28" width="12" height="76" fill="#b07a45" stroke="#3b2a1c" stroke-width="3" '
        'transform="rotate(10 100 104)"/>'
        '<path d="M92,32 Q100,6 108,32 Z" fill="#5aa469" stroke="#3b2a1c" stroke-width="3" transform="rotate(10 100 104)"/>'
        '<rect x="24" y="84" width="112" height="64" rx="8" fill="#f2a51a" stroke="#3b2a1c" stroke-width="4"/>'
        '<line x1="32" y1="94" x2="128" y2="94" stroke="#3b2a1c" stroke-width="2" stroke-dasharray="6 5"/>'
        '<circle cx="54" cy="122" r="4" fill="#3f88c5"/><circle cx="104" cy="130" r="3" fill="#5aa469"/>'
    )


def lamp_reference() -> str:
    return (
        '<rect x="4" y="58" width="152" height="22" rx="8" fill="#2b2b2b"/>'
        '<path d="M60,96 L22,150 L138,150 L100,96 Z" fill="#ffe9a0" opacity="0.7"/>'
        '<circle cx="80" cy="70" r="36" fill="#2f5d3a" stroke="#3b2a1c" stroke-width="4"/>'
        '<circle cx="80" cy="70" r="20" fill="#fff4c0" stroke="#3b2a1c" stroke-width="3"/>'
    )


def write_gift_badges() -> None:
    folder = OUT / "20_gift_outfit_badges"
    folder.mkdir(parents=True, exist_ok=True)
    for name, body in [
        ("look_vest_brushes", brushes_reference()),
        ("look_helmet_lamp", lamp_reference()),
    ]:
        reference = folder / f"{name}.svg"
        reference.write_text(svg([body], "#ffffff", 160, 160))
        render(reference)
        reference.unlink()
    write_sheet_layout(folder)
    (folder / "prompt.md").write_text(GIFT_BADGES_PROMPT.replace("{style}", STYLE))
    print(folder, len(list(folder.iterdir())))


def main() -> None:
    only = sys.argv[2:]
    if not only or "13_webcam_master_helmet" in only:
        write_on_templates("13_webcam_master_helmet", list(ALL_VIEWS), band, False, MASTER_PROMPT)
    if not only or "14_webcam_neckerchief" in only:
        write_on_templates(
            "14_webcam_neckerchief",
            list(UPRIGHT_VIEWS),
            lambda v, f: kerchief(v),
            True,
            KERCHIEF_PROMPT,
        )
    if not only or "15_outfit_badges" in only:
        write_badges()
    if not only or "20_gift_outfit_badges" in only:
        write_gift_badges()


if __name__ == "__main__":
    main()
