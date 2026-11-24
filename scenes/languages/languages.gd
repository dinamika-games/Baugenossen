extends Node

## Know the languages of the game, choose one, and remember it.
##
## The languages are listed in `res://translations/languages.json`, each with
## its code and its name in itself. That list is the only place to add a
## language: the translations (`res://translations/<code>.po`) are registered
## from it here, the main menu offers it, and the tools in dev/translations/
## create and check the .po files from it.
##
## The chosen language is saved in `user://language.cfg` and used from then on;
## until the player has chosen one, the game starts with the choice (see
## Game). Start the game with `-- --lang=<code>` to override it.
##
## The game always shows the whole translation of the chosen language. The
## fuzzy mark of a message in the .po files only tells the translators that a
## native speaker has not reviewed it yet (see CONTRIBUTING.md); since Godot
## would skip the fuzzy messages and show English for them, we load the
## translations with the fuzzy marks removed (see [method _load_translation]).

const SOURCE_LANGUAGE := "en"

const _LIST_PATH := "res://translations/languages.json"
const _TRANSLATIONS_DIR := "user://translations"

## The languages in the order of the list, each a dictionary with "code" and
## "name".
var languages: Array[Dictionary] = []

## Where the chosen language is kept for the next start.
var settings_path := "user://language.cfg"

## Whether the language is given by `--lang=` (no need to ask for it).
var _given := false

## The translations which we registered, to remove them again at the exit.
var _registered: Array[Translation] = []


func _ready() -> void:
    var listing: Variant = Json.parse(FileAccess.get_file_as_string(_LIST_PATH))
    for entry in listing if listing is Array else []:
        languages.append(entry)

    for code in codes():
        if code == SOURCE_LANGUAGE:
            continue
        var translation := _load_translation(code)
        if translation != null:
            # NOTE (mristin):
            # The forms for the builder's gender are picked when a message is
            # translated (see Grammar.address).
            var addressed := AddressedTranslation.new(translation)
            TranslationServer.add_translation(addressed)
            _registered.append(addressed)

    var chosen := SOURCE_LANGUAGE
    var settings := ConfigFile.new()
    if settings.load(settings_path) == OK:
        var saved: String = settings.get_value("general", "language", "")
        if saved in codes():
            chosen = saved
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--lang="):
            var code := arg.get_slice("=", 1)
            if code in codes():
                chosen = code
                _given = true
            else:
                push_warning("Unknown language %s; we know %s." % [code, codes()])
    TranslationServer.set_locale(chosen)
    _install_fonts()


func _notification(what: int) -> void:
    if what == NOTIFICATION_TRANSLATION_CHANGED:
        _install_fonts()


## Let the default font and the hands fall back on the font of the script of
## the language (see [ScriptFonts]).
func _install_fonts() -> void:
    var fonts: Array[Font] = [ThemeDB.fallback_font, Handwriting.font(Handwriting.FALLBACK)]
    ScriptFonts.install(TranslationServer.get_locale(), fonts)


# NOTE (mristin):
# The translations are scripts (AddressedTranslation), which must leave the
# TranslationServer before the scripting ends at the exit; otherwise the engine
# crashes when it frees them.
func _exit_tree() -> void:
    for translation in _registered:
        TranslationServer.remove_translation(translation)
    _registered.clear()


## The codes of all the languages, e.g., ["en", "de"].
func codes() -> Array[String]:
    var result: Array[String] = []
    for language in languages:
        result.append(language["code"])
    return result


## The names of all the languages in themselves, in the order of [method codes].
func names() -> Array[String]:
    var result: Array[String] = []
    for language in languages:
        result.append(language["name"])
    return result


## The code of the language of the game now, e.g., "de".
func current() -> String:
    var locale := TranslationServer.get_locale()
    for code in codes():
        if locale == code or locale.begins_with(code + "_"):
            return code
    return SOURCE_LANGUAGE


## Whether the player has chosen a language (or it is given by `--lang=`).
func has_choice() -> bool:
    if _given:
        return true
    var settings := ConfigFile.new()
    if settings.load(settings_path) != OK:
        return false
    return str(settings.get_value("general", "language", "")) in codes()


## Switch to the language and remember it for the next start.
func choose(code: String) -> void:
    if code not in codes():
        push_warning("Unknown language %s; we know %s." % [code, codes()])
        return
    TranslationServer.set_locale(code)
    var settings := ConfigFile.new()
    settings.load(settings_path)
    settings.set_value("general", "language", code)
    settings.save(settings_path)


## Load the translation of the language with the fuzzy marks removed, so that
## every translated message shows (Godot skips the fuzzy ones); null if there
## is none.
func _load_translation(code: String) -> Translation:
    var source := "res://translations/%s.po" % code
    if not FileAccess.file_exists(source):
        # NOTE (mristin):
        # Without the text of the .po file (e.g., in an export which left it
        # out), the imported translation, without its fuzzy messages.
        if ResourceLoader.exists(source):
            return load(source)
        push_warning("The translation of %s is missing; run dev/translations/extract.py." % code)
        return null
    var kept := PackedStringArray()
    for line in FileAccess.get_file_as_string(source).split("\n"):
        if line.begins_with("#,") and "fuzzy" in line:
            var flags := line.substr(2).replace("fuzzy", "").replace(",", " ").strip_edges()
            if flags != "":
                kept.append("#, " + ", ".join(flags.split(" ", false)))
            continue
        kept.append(line)
    # NOTE (mristin):
    # Every running game writes a file of its own (several may start at once,
    # e.g., in the tests), loads it, and removes it again.
    DirAccess.make_dir_recursive_absolute(_TRANSLATIONS_DIR)
    var target := "%s/%s_%d.po" % [_TRANSLATIONS_DIR, code, OS.get_process_id()]
    var file := FileAccess.open(target, FileAccess.WRITE)
    if file == null:
        return load(source)
    file.store_string("\n".join(kept))
    file.close()
    var translation: Translation = ResourceLoader.load(target, "", ResourceLoader.CACHE_MODE_IGNORE)
    DirAccess.remove_absolute(target)
    return translation
