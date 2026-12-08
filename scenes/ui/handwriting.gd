class_name Handwriting
extends RefCounted
## The hands of the residents (DESIGN.md, 7): every resident writes their
## notes in their own hand ("hand" in data/residents.json), a handwriting font
## with its own ink. No text is baked into a picture: the notes are written
## when shown, in the language of the game, so that they are translated like
## every other text.
##
## Every hand writes Latin (with the umlauts and the accents) and Cyrillic
## (Russian and Serbian). The upright and the cursive Serbian letters differ
## from the Russian ones (б, г, д, п, т); only Shantell Sans knows them (its
## "locl" forms), so in Serbian the other hands write with it.
##
## A font writes every letter the same; a hand never does. [method wobble]
## turns, lifts and presses every letter a little, the same way every time
## the same note is written (see [HandwrittenLabel]).

## hand ID -> its font file, its scale (the hands are written at different
## sizes for the same size of the text), its ink, its variable axes, and
## whether it writes the Serbian forms.
const HANDS := {
    "caveat":
    {
        "file": "res://assets/fonts/Caveat-Variable.ttf",
        "scale": 1.3,
        "ink": Color("2b3f7a"),
        "axes": {"wght": 500},
        "serbian": false,
    },
    "bad_script":
    {
        "file": "res://assets/fonts/BadScript-Regular.ttf",
        "scale": 1.1,
        "ink": Color("3d2b5e"),
        "axes": {},
        "serbian": false,
    },
    "shantell":
    {
        "file": "res://assets/fonts/ShantellSans-Variable.ttf",
        "scale": 1.0,
        "ink": Color("1f4d3a"),
        "axes": {"INFM": 1, "BNCE": 0.5, "wght": 400},
        "serbian": true,
    },
    "pangolin":
    {
        "file": "res://assets/fonts/Pangolin-Regular.ttf",
        "scale": 1.0,
        "ink": Color("6b2f2a"),
        "axes": {},
        "serbian": false,
    },
}
## The hand which writes every letter the others do not have, and Serbian.
const FALLBACK := "shantell"

static var _fonts := {}


## The hand which writes in the language (a hand without the Serbian forms
## writes Serbian with [constant FALLBACK]).
static func hand_for(hand: String, language: String) -> String:
    if not HANDS.has(hand):
        return FALLBACK
    if language.begins_with("sr") and not bool(HANDS[hand]["serbian"]):
        return FALLBACK
    return hand


## The font of the hand (cached), falling back on [constant FALLBACK] for the
## letters it does not have.
static func font(hand: String) -> Font:
    if not HANDS.has(hand):
        hand = FALLBACK
    if _fonts.has(hand):
        return _fonts[hand]
    var spec: Dictionary = HANDS[hand]
    var variation := FontVariation.new()
    variation.base_font = load(spec["file"]) as FontFile
    var axes := {}
    for tag in spec["axes"]:
        axes[TextServerManager.get_primary_interface().name_to_tag(tag)] = spec["axes"][tag]
    variation.variation_opentype = axes
    # NOTE (mristin):
    # The hands write neither Arabic, Devanagari, Chinese, Japanese nor
    # Korean: the fallback hand falls back on the font of the script of the
    # language (see ScriptFonts; Languages installs it).
    if hand != FALLBACK:
        variation.fallbacks = [font(FALLBACK)]
    _fonts[hand] = variation
    return variation


static func ink(hand: String, high_contrast := false) -> Color:
    if high_contrast:
        return Color.BLACK
    return HANDS.get(hand, HANDS[FALLBACK])["ink"]


static func scale(hand: String) -> float:
    return float(HANDS.get(hand, HANDS[FALLBACK])["scale"])


## How the [param index]-th letter of a note is written: "offset" (pixels,
## from where the font puts it), "rotation" (radians), "scale" and "pressure"
## (the opacity of the ink). The same note gives the same wobble every time.
static func wobble(note_seed: int, index: int) -> Dictionary:
    var random := RandomNumberGenerator.new()
    random.seed = hash([note_seed, index])
    return {
        "offset": Vector2(random.randf_range(-0.4, 0.4), random.randf_range(-1.0, 1.0)),
        "rotation": random.randf_range(-0.06, 0.06),
        "scale": random.randf_range(0.95, 1.05),
        "pressure": random.randf_range(0.8, 1.0),
    }


## How a line of a note runs: "slope" (radians; nobody writes quite level),
## and the "wave" of its baseline, (amplitude, wavelength, phase) in pixels.
static func line_run(note_seed: int, line: int) -> Dictionary:
    var random := RandomNumberGenerator.new()
    random.seed = hash([note_seed, "line", line])
    return {
        "slope": random.randf_range(-0.012, 0.012),
        "wave":
        Vector3(random.randf_range(0.6, 1.6), random.randf_range(90, 180), random.randf() * TAU),
    }
