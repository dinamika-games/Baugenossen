class_name ScriptFonts
extends RefCounted
## Give the font of the script of the language when neither the default font
## nor the residents' hands write it: Arabic, Devanagari, Chinese, Japanese and
## Korean (Noto Sans, for Arabic Noto Naskh, fetched and cut down by dev/fonts/fetch_fonts.py).
##
## Without it, Godot searches the fonts of the system for every text it lays
## out in such a script, which takes about 65 ms a text (a stutter whenever a
## message changes), and a system without such a font shows no text at all.
##
## Only the font of the current language joins the fallbacks of the default
## font and of the hands: Godot makes every line as tall as the tallest font
## of the fallbacks, so the fonts of all scripts at once would make the lines
## of every language taller (the screens would no longer fit).

## The language -> its font.
const FILES := {
    "ar": "res://assets/fonts/NotoNaskhArabic.ttf",
    "hi": "res://assets/fonts/NotoSansDevanagari.ttf",
    "zh": "res://assets/fonts/NotoSansSC.ttf",
    "ja": "res://assets/fonts/NotoSansJP.ttf",
    "ko": "res://assets/fonts/NotoSansKR.ttf",
}

static var _loaded := {}
## The fallbacks of each font before we added one (font -> Array[Font]).
static var _own := {}


## The font of the script of the [param locale], or null if the default font
## writes it.
static func font_for(locale: String) -> Font:
    var language := locale.left(2)
    if not FILES.has(language):
        return null
    if not _loaded.has(language):
        var font := load(FILES[language]) as FontFile
        if font == null:
            push_warning("The font %s is missing; run dev/fonts/fetch_fonts.py." % FILES[language])
        _loaded[language] = font
    return _loaded[language]


## Let the [param fonts] fall back on the font of the [param locale] (instead
## of the font of the language before).
static func install(locale: String, fonts: Array[Font]) -> void:
    var script_font := font_for(locale)
    for font in fonts:
        if font == null:
            continue
        if not _own.has(font):
            _own[font] = font.fallbacks.duplicate()
        var chain: Array[Font] = []
        chain.assign(_own[font])
        if script_font != null:
            chain.append(script_font)
        font.fallbacks = chain
