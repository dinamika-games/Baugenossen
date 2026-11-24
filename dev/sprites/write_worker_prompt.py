"""Write the ChatGPT prompt for the construction helmet and the hi-vis vest which the game draws
over the player in the webcam picture (see worker_templates.py).

Run: venv/bin/python dev/sprites/write_worker_prompt.py [<output directory>]
(default ~/Downloads/baugenossen; needs inkscape to render the SVGs).
"""

import json
import pathlib
import subprocess
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

from worker_templates import (  # noqa: E402
    DOT,
    HIDDEN,
    MAGENTA,
    NAMES,
    SIZE,
    UPRIGHT_VIEWS,
    VIEWS,
)

OUT = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "~/Downloads/baugenossen").expanduser()


def svg(body, background=MAGENTA, w=SIZE, h=SIZE):
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">'
        f'<rect width="{w}" height="{h}" fill="{background}"/>{"".join(body)}</svg>\n'
    )


def dots(k, view):
    return [
        f'<circle cx="{k[n][0]}" cy="{k[n][1]}" r="9" fill="{DOT}"/>'
        for n in NAMES
        if n not in HIDDEN.get(view, set())
    ]


def render(p):
    subprocess.run(
        ["inkscape", str(p), "--export-type=png", f"--export-filename={p.with_suffix('.png')}"],
        check=True,
        capture_output=True,
    )


PROMPT = """\
# Baugenossen — construction helmet and hi-vis vest over the webcam picture

The game shows the player in the mirrored webcam picture (behind the menus, and as an inset on the \
build site). We want to dress them as a construction worker there: **a hard hat and a hi-vis vest, \
drawn over their body**, following the key points which the pose model (RTMPose, 17 COCO key points) \
finds, as Steppe Rescue does with the rider's hat and coat (`dev/pictures/cut_overlay.py`, \
`scenes/camera_panel/painted_body.gd` there). The player is **lying in the push-up position** (a plank, \
or on the knees), so the usual front-facing templates do not work: this prompt paints the helmet and the \
vest on four push-up views.

## Files

| View | Template (attach this) | Placement reference | Camera and pose |
|---|---|---|---|
{rows}

* `template_<view>.png`: the grey placeholder player on flat magenta, **with a black dot on every key \
point** (nose, eyes, ears, shoulders, elbows, wrists, hips; see `anchors.json`). The grey shapes \
are only placeholders: they are keyed out after painting, with the magenta.
* `reference_<view>.png`: a flat sketch of where the helmet (yellow) and the vest (orange, silver \
bands) go. Attach it for the placement only.
* `anchors.json`: the pixel coordinates of every key point in each 1024×1024 template (the mirrored \
picture, as the player sees themselves: the player's left shoulder is on the left of the picture), and \
which points carry the helmet and the vest; `hidden` lists the points which the camera does not see in that view (no dot in the template; their coordinates are estimates). The game warps the cut helmet with the ears and the nose \
(a similarity from the ears, tilted by the nose) and the vest with the shoulders and the hips (an \
affine from the three points left shoulder, right shoulder, middle of the hips; the hips are often \
not seen at the bottom of a push-up: then from the shoulders and the view's back direction). It picks \
the view by the camera picture: `three_quarter` when the shoulders look narrow against the head (or \
mirrored for the other side), `front_high` when the hips are far above the shoulders in the picture, \
`bottom` when the elbows are out wider than the shoulders, `front_low` otherwise.
* `views_overview.png`: the four views side by side, labelled (for us; do not attach).

## How to use

Do one chat per view (four images). Attach `template_<view>.png` and `reference_<view>.png`, and paste \
the prompt below with the view's line filled in. Then cut the clothes out (everything that is neither \
the magenta, nor the neutral grey of the template, nor the black dots), split the helmet from the vest \
(two connected pieces), and save them in the canvas of the template, so that `anchors.json` holds: \
`assets/sprites/worker/helmet_<view>.png` and `vest_<view>.png`.

## Prompt

```text
Paint a construction worker's outfit over the attached template: a placeholder person, in grey, \
lying in the push-up position as a webcam sees them, on a flat magenta background, with small black \
dots on the joints.

The view: {{VIEW}}

Paint exactly two things over the grey figure, where the second attached picture (the placement \
reference) puts them:

1. A classic yellow construction hard hat (safety helmet) on the head: a smooth rounded shell with a \
raised ridge from front to back, a short peak/brim at the front, a dark headband edge, a little \
specular highlight. It sits on the head as a real helmet does, low on the forehead just above the \
eyebrows, and turns exactly with the head of the template (same angle, same foreshortening, same \
size: as wide as the head and its ears plus a little brim). No chin strap, no logo.
2. A bright orange high-visibility safety vest worn on the torso: no sleeves (the arms stay bare grey), \
wide straps over both shoulders, two horizontal silver-white reflective bands (very light, almost \
white, #E8EEF2 with a slight cool sheen, never middle grey) around the body, a little fabric texture \
and soft folds. It follows the shoulders and the back of the template, with the same perspective and \
foreshortening; at the shoulders it wraps around the top of the shoulder, so that its edge is seen \
there.

Rules (they matter, the picture is cut out by its colours afterwards):
- Keep the canvas, the figure, its pose and the camera angle EXACTLY as in the template: the same \
pixels, the same size, nothing moved, cropped or redrawn. Only add the helmet and the vest on top.
- Keep the magenta background flat pure magenta #FF00FF everywhere outside the figure, with no \
shadow, glow, floor or scenery. Keep the uncovered grey parts flat neutral grey. Do not paint a \
face, skin, hair, hands or clothes other than the helmet and the vest.
- Keep every black dot visible: where the helmet or the vest covers a dot, paint the dot again on \
top, the same size, in the same place.
- Use no grey, no magenta, no pink and no black in the helmet and the vest, except thin dark brown \
outlines (#3B2A1C) and the dark headband; the reflective bands are near-white, not grey.
- Style: warm, hand-drawn, friendly picture-book cartoon with clean dark brown outlines and soft \
shading, matching a cosy construction game. No text, letters, logos or watermarks.
- Output a square 1024×1024 image.
```

The view lines:

{view_lines}

## If it goes wrong

* **It redraws the person** (a real face, skin, a different pose): repeat "Keep the grey placeholder \
figure exactly as it is; it is a template, not a person. Only add the helmet and the vest." It helps \
to say "the template will be cut out by its colours".
* **The helmet floats or is the wrong size**: "The helmet sits on the head: its brim touches the \
forehead just above the eyes, it is as wide as the head with its ears, and it tilts with the head."
* **Grey reflective stripes**: "Make the reflective bands near-white silver (#E8EEF2), not grey."
* Later variants (the same prompt, another colour): a white or an orange hard hat, a yellow-green \
(#C8F031) vest.
"""


UPRIGHT_PROMPT = """\
# Baugenossen — the worker's helmet and hi-vis vest, standing upright

The game shows the player in the mirrored webcam picture and dresses them as a construction worker: \
a hard hat (it follows the head which the head detector finds) and a hi-vis vest (it follows the \
shoulders which the pose model finds). The push-up views are in `11_webcam_helmet_and_vest`; this \
prompt paints the view **upright**: the player stands or kneels facing the camera, as in the menus, \
where they raise a hand to point. The vest has no sleeves, since the arms move freely (a sleeve fixed \
to the torso would stay behind when the player raises an arm); it is worn like a shirt over the torso.

## Files

| View | Template (attach this) | Placement reference | Camera and pose |
|---|---|---|---|
{rows}

* `template_upright.png`: the grey placeholder player on flat magenta, **with a black dot on every key \
point** (nose, eyes, ears, shoulders, elbows, wrists, hips; see `anchors.json`). The grey shapes are \
only placeholders: they are keyed out after painting, with the magenta.
* `reference_upright.png`: a flat sketch of where the helmet (yellow) and the vest (orange, silver \
bands) go. Attach it for the placement only.
* `anchors.json`: the pixel coordinates of every key point in the 1024×1024 template (the mirrored \
picture: the player's left shoulder on the left).
* `views_overview.png`: the view with the key points labelled (for us; do not attach).

## How to use

Attach `template_upright.png` and `reference_upright.png` to ChatGPT, paste the prompt and ask for \
one image. Then put it into the folder of the paintings and add it to `PAINTINGS` and `CHOSEN` in \
`dev/sprites/cut_worker.py` (a painting of one view is one panel), and run the script: it writes \
`assets/sprites/worker/helmet_upright.png` and `vest_upright.png`, which the game uses at once.

## Prompt

```text
Paint a construction worker's outfit over the attached template: a placeholder person, in grey, \
standing upright and facing the camera as a webcam sees them, on a flat magenta background, with \
small black dots on the joints.

The view: {{VIEW}}

Paint exactly two things over the grey figure, where the second attached picture (the placement \
reference) puts them:

1. A classic yellow construction hard hat (safety helmet) on the head, seen from the front: a smooth \
rounded shell with a raised ridge from front to back, a short peak/brim at the front, a dark \
headband edge, a little specular highlight. It sits low on the forehead just above the eyebrows, as \
wide as the head and its ears plus a little brim. No chin strap, no logo.
2. A bright orange high-visibility safety vest worn on the torso like a sleeveless work shirt, seen \
from the front: no sleeves (the arms stay bare grey), wide straps over both shoulders, a V neck, a \
zip or a seam down the middle, two horizontal silver-white reflective bands (very light, almost \
white, #E8EEF2 with a slight cool sheen, never middle grey) around the body, a little fabric texture \
and soft folds. It covers the torso from the shoulders to the hips, and wraps around the top of the \
shoulders.

Rules (they matter, the picture is cut out by its colours afterwards):
- Keep the canvas, the figure, its pose and the camera angle EXACTLY as in the template: the same \
pixels, the same size, nothing moved, cropped or redrawn. Only add the helmet and the vest on top.
- Keep the magenta background flat pure magenta #FF00FF everywhere outside the figure, with no \
shadow, glow, floor or scenery. Keep the uncovered grey parts flat neutral grey. Do not paint a \
face, skin, hair, hands or clothes other than the helmet and the vest.
- Keep every black dot visible: where the helmet or the vest covers a dot, paint the dot again on \
top, the same size, in the same place.
- Use no grey, no magenta, no pink and no black in the helmet and the vest, except thin dark brown \
outlines (#3B2A1C) and the dark headband; the reflective bands are near-white, not grey.
- Style: warm, hand-drawn, friendly picture-book cartoon with clean dark brown outlines and soft \
shading, matching a cosy construction game. No text, letters, logos or watermarks.
- Output a square 1024×1024 image.
```

The view line:

{view_lines}

## If it goes wrong

* **It redraws the person** (a real face, skin, a different pose): repeat "Keep the grey placeholder \
figure exactly as it is; it is a template, not a person. Only add the helmet and the vest." It helps \
to say "the template will be cut out by its colours".
* **Sleeves**: "No sleeves: the vest ends at the shoulders; the arms stay grey."
* **Grey reflective stripes**: "Make the reflective bands near-white silver (#E8EEF2), not grey."
"""


def write_folder(name, views, prompt):
    d = OUT / name
    d.mkdir(parents=True, exist_ok=True)
    anchors = {
        "canvas": [SIZE, SIZE],
        "picture": "mirrored, as the player sees themselves; x right, y down; the player's left side on the left",
        "keypoints": "COCO order of RTMPose: " + ", ".join(NAMES),
        "helmet_anchors": ["the head box of the head detector"],
        "vest_anchors": ["left_shoulder", "right_shoulder"],
        "views": {},
    }
    rows, lines, overview = [], [], []
    for i, view in enumerate(views):
        name, desc, k, body, helmet, vest = view
        tpl = d / f"template_{name}.svg"
        tpl.write_text(svg(body() + dots(k, name)))
        render(tpl)
        ref = d / f"reference_{name}.svg"
        ref.write_text(svg(body() + vest() + helmet() + dots(k, name)))
        render(ref)
        anchors["views"][name] = {
            "description": desc,
            "points": {n: list(k[n]) for n in NAMES},
            "hidden": sorted(HIDDEN.get(name, set())),
        }
        rows.append(f"| `{name}` | `template_{name}.png` | `reference_{name}.png` | {desc} |")
        lines.append(f"* **{name}**: {desc}")
        x = i * (SIZE + 40)
        overview.append(
            f'<g transform="translate({x},60)"><rect width="{SIZE}" height="{SIZE}" fill="{MAGENTA}"/>'
            + "".join(body() + vest() + helmet() + dots(k, name))
            + "".join(
                f'<text x="{k[n][0] + 12}" y="{k[n][1] - 10}" font-family="sans-serif" font-size="20" fill="#000">{n}</text>'
                for n in NAMES
                if n not in HIDDEN.get(name, set())
            )
            + f'</g><text x="{x}" y="44" font-family="sans-serif" font-size="40" fill="#000">{name}</text>'
        )
    ov = d / "views_overview.svg"
    width = len(views) * (SIZE + 40) - 40
    ov.write_text(
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{SIZE + 60}" viewBox="0 0 {width} {SIZE + 60}">'
        f'<rect width="{width}" height="{SIZE + 60}" fill="#fff"/>{"".join(overview)}</svg>\n'
    )
    render(ov)
    (d / "anchors.json").write_text(json.dumps(anchors, indent=2) + "\n")
    (d / "prompt.md").write_text(
        prompt.replace("{rows}", "\n".join(rows))
        .replace("{view_lines}", "\n".join(lines))
        .replace("{{VIEW}}", "<paste the view's line from below>")
    )
    files = list(d.iterdir())
    assert len(files) <= 20, len(files)
    print(d, len(files))


def main():
    write_folder("11_webcam_helmet_and_vest", list(VIEWS), PROMPT)
    write_folder("12_webcam_upright", list(UPRIGHT_VIEWS), UPRIGHT_PROMPT)


if __name__ == "__main__":
    main()
