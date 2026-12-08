"""
Fetch the fonts for the scripts which the residents' hands do not write
(Arabic, Devanagari, Chinese, Japanese and Korean) into assets/fonts/, with
their licenses into licenses/fonts/.

The game falls back on these fonts by name (see scenes/ui/script_fonts.gd):
without them, Godot searches the fonts of the system for every text it lays
out in such a script, which takes about 65 ms a text (a stutter whenever a
message changes), and a system without such a font shows no text at all.

The fonts are Noto Sans (Arabic: Noto Naskh, whose lines are not so tall
that the screens would no longer fit) from the Google Fonts repository (SIL
Open Font License 1.1), pinned to one weight. The Chinese, Japanese and Korean fonts
are cut down to the characters which their translations use (and the names
of all the languages, shown in every language): about 17 MB each in full.
After changing those translations, run this again; check_characters (run by
dev/translations/check.py) fails while a character is missing.

The downloads are kept in .cache/fonts/.

    venv/bin/python dev/fonts/fetch_fonts.py
"""

import json
import pathlib
import shutil
import sys
import urllib.parse
import urllib.request
from typing import Dict, Final, List, Optional, Set

import polib
from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

REPO: Final[pathlib.Path] = pathlib.Path(__file__).resolve().parents[2]
CACHE: Final[pathlib.Path] = REPO / ".cache" / "fonts"
FONTS: Final[pathlib.Path] = REPO / "assets" / "fonts"
LICENSES: Final[pathlib.Path] = REPO / "licenses" / "fonts"
TRANSLATIONS: Final[pathlib.Path] = REPO / "translations"

BASE_URL: Final[str] = "https://raw.githubusercontent.com/google/fonts/main/ofl"

#: The weight of the fonts, as the semi-bold default font of Godot reads.
WEIGHT: Final[int] = 500


class Spec:
    """A font to fetch: where it is, and for which language it is cut down."""

    def __init__(self, name: str, directory: str, file: str, language: Optional[str]) -> None:
        self.name = name
        self.directory = directory
        self.file = file
        #: The language whose characters the font is cut down to (None: whole).
        self.language = language

    @property
    def target(self) -> pathlib.Path:
        """The font in the game."""
        return FONTS / f"{self.name}.ttf"


SPECS: Final[List[Spec]] = [
    Spec("NotoNaskhArabic", "notonaskharabic", "NotoNaskhArabic[wght].ttf", None),
    Spec("NotoSansDevanagari", "notosansdevanagari", "NotoSansDevanagari[wdth,wght].ttf", None),
    Spec("NotoSansSC", "notosanssc", "NotoSansSC[wght].ttf", "zh"),
    Spec("NotoSansJP", "notosansjp", "NotoSansJP[wght].ttf", "ja"),
    Spec("NotoSansKR", "notosanskr", "NotoSansKR[wght].ttf", "ko"),
]


def _download(spec: Spec, file: str) -> pathlib.Path:
    path = CACHE / spec.directory / file
    if path.exists():
        return path
    path.parent.mkdir(parents=True, exist_ok=True)
    url = f"{BASE_URL}/{spec.directory}/{urllib.parse.quote(file)}"
    print(f"Downloading {url}")
    request = urllib.request.Request(url, headers={"User-Agent": "Baugenossen-dev/0.1"})
    with urllib.request.urlopen(request, timeout=120) as response:
        path.write_bytes(response.read())
    return path


def characters(language: str) -> Set[str]:
    """The characters which the font of the language must have."""
    result: Set[str] = set(chr(code) for code in range(0x20, 0x7F))
    result.update("…、。「」『』！？（）：；，．・〜～ー—–“”‘’«»·✓✗○♥⚠")
    for entry in polib.pofile(str(TRANSLATIONS / f"{language}.po")):
        if not entry.obsolete:
            result.update(entry.msgstr)
    for record in json.loads((TRANSLATIONS / "languages.json").read_text(encoding="utf-8")):
        result.update(record["name"])
    result.discard("\n")
    return result


def is_cjk(char: str) -> bool:
    """Whether the character belongs to the scripts of the CJK fonts."""
    code = ord(char)
    return (
        0x1100 <= code <= 0x11FF
        or 0x2E80 <= code <= 0x9FFF
        or 0xAC00 <= code <= 0xD7AF
        or 0xF900 <= code <= 0xFAFF
        or 0xFF00 <= code <= 0xFFEF
    )


def check_characters() -> List[str]:
    """Name the CJK characters which their fonts lack: those of a translation in
    the font of its language, and those of the names of the languages (shown in
    every language) in at least one of the fonts."""
    errors: List[str] = []
    cmaps: Dict[str, Dict[int, str]] = {}
    for spec in SPECS:
        if spec.language is None:
            continue
        if not spec.target.exists():
            errors.append(
                f"{spec.target.relative_to(REPO)} is missing; run dev/fonts/fetch_fonts.py"
            )
            continue
        cmap: Dict[int, str] = TTFont(str(spec.target)).getBestCmap()
        cmaps[spec.language] = cmap
        if not (TRANSLATIONS / f"{spec.language}.po").exists():
            continue
        used: Set[str] = set()
        for entry in polib.pofile(str(TRANSLATIONS / f"{spec.language}.po")):
            if not entry.obsolete:
                used.update(entry.msgstr)
        missing = sorted(char for char in used if is_cjk(char) and ord(char) not in cmap)
        if missing:
            errors.append(
                f"{spec.target.relative_to(REPO)} lacks {''.join(missing)!r} of the "
                f"{spec.language} translation; run dev/fonts/fetch_fonts.py"
            )
    names = json.loads((TRANSLATIONS / "languages.json").read_text(encoding="utf-8"))
    for record in names:
        for char in record["name"]:
            if is_cjk(char) and not any(ord(char) in cmap for cmap in cmaps.values()):
                errors.append(f"no CJK font has {char!r} of the language name {record['name']!r}")
    return errors


def _make(spec: Spec) -> None:
    font = TTFont(str(_download(spec, spec.file)))
    axes = {axis.axisTag: axis for axis in font["fvar"].axes} if "fvar" in font else {}
    pinned = {}
    if "wght" in axes:
        pinned["wght"] = WEIGHT
    if "wdth" in axes:
        pinned["wdth"] = 100
    if pinned:
        font = instancer.instantiateVariableFont(font, pinned)
    if spec.language is not None:
        options = subset.Options()
        options.layout_features = ["*"]
        options.name_IDs = ["*"]
        options.notdef_outline = True
        subsetter = subset.Subsetter(options)
        wanted = characters(spec.language)
        # NOTE (mristin):
        # The full-width forms of the ASCII characters, which the translations
        # may use, too.
        wanted.update(chr(code + 0xFEE0) for code in range(0x21, 0x7F))
        subsetter.populate(unicodes=[ord(char) for char in wanted])
        subsetter.subset(font)
    FONTS.mkdir(parents=True, exist_ok=True)
    font.save(str(spec.target))
    LICENSES.mkdir(parents=True, exist_ok=True)
    shutil.copy(_download(spec, "OFL.txt"), LICENSES / f"{spec.directory}-OFL.txt")
    print(f"Wrote {spec.target.relative_to(REPO)} ({spec.target.stat().st_size // 1024} KiB)")


def main() -> int:
    """Fetch, pin and cut down every font."""
    for spec in SPECS:
        _make(spec)
    errors = check_characters()
    for error in errors:
        print(error, file=sys.stderr)
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
