extends "res://tests/godot/godot_test.gd"
## Check the languages (DESIGN.md, 8): the plural rules of each language
## (one and other; one, few and many for the Slavic languages; French counts
## zero as one), the forms for the builder's gender, the named placeholders
## (lists, numbers, translated names, missing ones left as they are), the
## translation which picks the gender in every text, the table of the messages
## by ID (every ID the code uses has an English text), and choosing a language.

var languages: Node


func _run() -> void:
    languages = root.get_node("Languages")
    _test_plural_english_and_german()
    _test_plural_slavic()
    _test_plural_french()
    _test_plural_others()
    _test_format()
    _test_forms_and_lists()
    _test_gender()
    _test_addressed_translation()
    _test_texts()
    _test_languages()
    Grammar.gender = ""
    TranslationServer.set_locale("en")


func _plurals(locale: String, counts: Array) -> Array:
    TranslationServer.set_locale(locale)
    var result: Array = []
    for count in counts:
        result.append(Grammar.plural_index(int(count)))
    return result


func _test_plural_english_and_german() -> void:
    var counts := [0, 1, 2, 5, 11, 21, 101, -1]
    check_equal(_plurals("en", counts), [1, 0, 1, 1, 1, 1, 1, 1], "one and other in English")
    check_equal(_plurals("de", counts), [1, 0, 1, 1, 1, 1, 1, 1], "and in German")
    check_equal(_plurals("de_AT", counts), [1, 0, 1, 1, 1, 1, 1, 1], "also in a region")
    check_equal(_plurals("nl", counts), [1, 0, 1, 1, 1, 1, 1, 1], "and an unlisted language")


func _test_plural_slavic() -> void:
    var counts := [0, 1, 2, 3, 4, 5, 11, 12, 14, 21, 22, 25, 101, 111, 112, 122, -1, -3]
    var expected := [2, 0, 1, 1, 1, 2, 2, 2, 2, 0, 1, 2, 0, 2, 2, 1, 0, 1]
    for locale in ["ru", "hr", "sr", "bs", "uk"]:
        check_equal(_plurals(locale, counts), expected, "one, few and many in %s" % locale)
    # NOTE (mristin):
    # Polish: one is only 1 (21 is many); Czech: one is 1, few 2 to 4, the
    # rest other (CLDR).
    check_equal(
        _plurals("pl", counts),
        [2, 0, 1, 1, 1, 2, 2, 2, 2, 2, 1, 2, 2, 2, 2, 1, 0, 1],
        "one, few and many in Polish"
    )
    check_equal(
        _plurals("cs", counts),
        [2, 0, 1, 1, 1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 0, 1],
        "one, few and other in Czech"
    )
    TranslationServer.set_locale("ru")
    check_equal(
        Grammar.format("{count} {count|стул|стула|стульев}", {"count": 3}), "3 стула", "3 chairs"
    )
    check_equal(
        Grammar.format("{count} {count|стул|стула|стульев}", {"count": 11}),
        "11 стульев",
        "11 chairs"
    )
    check_equal(
        Grammar.format("{count} {count|стул|стула|стульев}", {"count": 21}), "21 стул", "21 chairs"
    )
    check_equal(
        Grammar.format("{count} {count|стул|стулья}", {"count": 5}),
        "5 стулья",
        "missing forms fall back to the last one"
    )
    TranslationServer.set_locale("en")


## Arabic has six forms, Hindi counts zero as one, Chinese, Japanese and
## Korean have one form, and the Bosnian, Croatian and Serbian translation
## counts as Croatian.
func _test_plural_others() -> void:
    var counts := [0, 1, 2, 3, 10, 11, 99, 100, 102, 111]
    check_equal(
        _plurals("ar", counts), [0, 1, 2, 3, 3, 4, 4, 5, 5, 4], "Arabic: zero, one, two, few, many"
    )
    check_equal(_plurals("hi", counts), [0, 0, 1, 1, 1, 1, 1, 1, 1, 1], "Hindi counts zero as one")
    for language in ["zh", "ja", "ko"]:
        check_equal(_plurals(language, counts), [0, 0, 0, 0, 0, 0, 0, 0, 0, 0], language)
    check_equal(_plurals("sh", counts), _plurals("hr", counts), "Serbo-Croatian as Croatian")
    TranslationServer.set_locale("en")


## A sentence picks a form of a part's name ({part@acc}), which the
## translation of the name gives in the context "grammatical forms"; without
## that form, the name shows as it is. Lists are joined by the translated
## separator.
func _test_forms_and_lists() -> void:
    var translation := Translation.new()
    translation.locale = "eo"
    translation.add_message("Bed", "lito")
    translation.add_message("Bed", "nom=la lito|acc=la liton", Grammar.FORMS_CONTEXT)
    translation.add_message(", ", " kaj ")
    TranslationServer.add_translation(translation)
    TranslationServer.set_locale("eo")
    check_equal(
        Grammar.format("Prenu {part@acc}.", {"part": "Bed"}), "Prenu la liton.", "the accusative"
    )
    check_equal(
        Grammar.format("{part@nom} falas.", {"part": "Bed"}), "la lito falas.", "nominative"
    )
    check_equal(Grammar.format("{part}", {"part": "Bed"}), "lito", "the name as it is")
    check_equal(Grammar.format("{part@dat}", {"part": "Bed"}), "lito", "an unknown form: the name")
    check_equal(Grammar.format("{part@acc}", {"part": "Chair"}), "Chair", "a name without forms")
    check_equal(Grammar.forms_of("Bed"), {"nom": "la lito", "acc": "la liton"}, "the forms")
    check_equal(Grammar.forms_of("Chair"), {}, "none")
    check_equal(Grammar.format("{names}", {"names": ["Bed", "Chair"]}), "lito kaj Chair", "a list")
    TranslationServer.remove_translation(translation)
    TranslationServer.set_locale("en")
    check_equal(Grammar.format("{names}", {"names": ["Bed", "Chair"]}), "Bed, Chair", "in English")
    check_equal(Grammar.format("{part@acc}", {"part": "Bed"}), "Bed", "English has no forms")


func _test_plural_french() -> void:
    var counts := [0, 1, 2, -1, 100]
    check_equal(_plurals("fr", counts), [0, 0, 1, 0, 1], "French counts zero as one")
    check_equal(_plurals("fr_CA", counts), [0, 0, 1, 0, 1], "also in Canada")
    TranslationServer.set_locale("fr")
    check_equal(
        Grammar.format("{count} {count|siège|sièges}", {"count": 0}), "0 siège", "zero seat"
    )
    TranslationServer.set_locale("en")


func _test_format() -> void:
    TranslationServer.set_locale("en")
    check_equal(Grammar.format("No placeholders.", {"part": "x"}), "No placeholders.", "plain")
    check_equal(
        Grammar.format("{part} weighs {mass}.", {"part": "Bed", "mass": 3}),
        "Bed weighs 3.",
        "named placeholders"
    )
    check_equal(
        Grammar.format("{mass} and {mass}", {"mass": 2.5}), "2.5 and 2.5", "a placeholder twice"
    )
    check_equal(
        Grammar.format("{part} weighs {mass}.", {"part": "Bed"}),
        "Bed weighs {mass}.",
        "a missing placeholder stays as it is"
    )
    check_equal(
        Grammar.format("{count|seat|seats}", {}), "{count|seat|seats}", "also a missing number"
    )
    check_equal(
        Grammar.format("{Part} {part-name} {}", {"Part": "x", "part-name": "y"}),
        "{Part} {part-name} {}",
        "only lower-case names are placeholders"
    )
    check_equal(
        Grammar.format("Asked by {names}.", {"names": ["Vera", "Tomás", "Amina"]}),
        "Asked by Vera, Tomás, Amina.",
        "a list is joined with commas"
    )
    check_equal(Grammar.format("Asked by {names}.", {"names": []}), "Asked by .", "an empty list")
    check_equal(
        Grammar.format("Hello, {name}!", {"name": "Žofie 🚧 Ōtsuka"}),
        "Hello, Žofie 🚧 Ōtsuka!",
        "Unicode names pass"
    )
    check_equal(Grammar.format("{count} {count|seat|seats}", {"count": 0}), "0 seats", "zero seats")
    check_equal(Grammar.format("{count} {count|seat}", {"count": 2}), "2 seat", "a single form")
    check_equal(
        Grammar.format("{a}{b}", {"a": "{b}", "b": "x"}), "{b}x", "a value is never filled again"
    )
    var content := ContentDb.get_default()
    TranslationServer.set_locale("de")
    check_equal(
        Grammar.format("Lift {part} up.", {"part": content.part("bed_single").name}),
        "Lift Bett up.",
        "a name is translated"
    )
    check_equal(
        Grammar.format(
            "{parts}", {"parts": [content.part("bed_single").name, content.part("bed_single").name]}
        ),
        "Bett, Bett",
        "each name of a list"
    )
    check_equal(
        Grammar.format("{count} {count|Sitz|Sitze}", {"count": 2}), "2 Sitze", "German plural"
    )
    TranslationServer.set_locale("en")


func _test_gender() -> void:
    Grammar.gender = ""
    check_equal(Grammar.builder_gender(), "male", "without a gender, the first form")
    check_equal(
        Grammar.address("Hello, {builder|constructor|constructrice}!"),
        "Hello, constructor!",
        "the first form by default"
    )
    Grammar.gender = "female"
    check_equal(Grammar.builder_gender(), "female", "the gender as set")
    check_equal(
        Grammar.address("{builder|Baumeister|Baumeisterin} und {builder|er|sie}"),
        "Baumeisterin und sie",
        "every choice of a text"
    )
    check_equal(Grammar.address("{builder|Team}"), "Team", "a single form fits both")
    check_equal(
        Grammar.format("{builder|er|sie} baut {count} {count|Bett|Betten}", {"count": 1}),
        "sie baut 1 Bett",
        "the gender and a number together"
    )
    check_equal(Grammar.address("No choice here."), "No choice here.", "a text without a choice")
    Grammar.gender = "male"
    check_equal(Grammar.address("{builder|Baumeister|Baumeisterin}"), "Baumeister", "the male form")
    Grammar.gender = ""


func _test_addressed_translation() -> void:
    var inner := Translation.new()
    inner.locale = "de"
    inner.add_message("The builder", "{builder|Der Baumeister|Die Baumeisterin}")
    inner.add_message("Plain", "Schlicht")
    var addressed := AddressedTranslation.new(inner)
    check_equal(addressed.locale, "de", "the translation keeps the language")
    Grammar.gender = ""
    check_equal(
        String(addressed.get_message("The builder")), "Der Baumeister", "the first form by default"
    )
    Grammar.gender = "female"
    check_equal(
        String(addressed.get_message("The builder")),
        "Die Baumeisterin",
        "the gender is picked when the text is translated"
    )
    check_equal(String(addressed.get_message("Plain")), "Schlicht", "other texts pass")
    check_equal(String(addressed.get_message("Unknown")), "", "an unknown text is not translated")
    Grammar.gender = ""

    var plural := Translation.new()
    plural.locale = "de"
    plural.plural_rules_override = "nplurals=2; plural=(n != 1);"
    plural.add_plural_message(
        "{count} builder",
        PackedStringArray(
            [
                "{count} {builder|Baumeister|Baumeisterin}",
                "{count} {builder|Baumeister|Baumeisterinnen}"
            ]
        )
    )
    var addressed_plural := AddressedTranslation.new(plural)
    Grammar.gender = "female"
    check_equal(
        String(addressed_plural.get_plural_message("{count} builder", "{count} builders", 3)),
        "{count} Baumeisterinnen",
        "also in the plural forms"
    )
    Grammar.gender = ""


func _test_texts() -> void:
    TranslationServer.set_locale("en")
    var ids := RegEx.create_from_string("^[A-Z][A-Z_]*$")
    for id in Texts.MESSAGES:
        check(ids.search(str(id)) != null, "%s is an upper-case ID" % id)
        var english: String = Texts.MESSAGES[id]
        check(english.strip_edges() != "", "%s has an English text" % id)
        check_equal(Texts.of(str(id)), english, "%s shows its English text" % id)
    check_equal(Texts.of("NO_SUCH_MESSAGE"), "NO_SUCH_MESSAGE", "an unknown ID shows itself")
    var used := _ids_used_in_code()
    check(used.size() > 40, "the code uses many messages by ID (%d)" % used.size())
    for id in used:
        check(Texts.MESSAGES.has(id), "%s, used in the code, has a text" % id)
    for state in [
        InputDispatcher.CALIBRATION,
        InputDispatcher.BUILD,
        InputDispatcher.CATALOGUE,
        InputDispatcher.GESTURE_PENDING,
        InputDispatcher.PAUSED,
        InputDispatcher.REVIEW,
        InputDispatcher.COMPLETE,
    ]:
        check(Texts.MESSAGES.has("STATE_" + state), "the input state %s has a text" % state)
    for tracking in ["OK", "FROZEN", "LOST"]:
        check(Texts.MESSAGES.has("TRACKING_" + tracking), "the tracking %s has a text" % tracking)
    for status in ["LOCKED", "AVAILABLE", "IN_PROGRESS", "COMPLETED"]:
        check(Texts.MESSAGES.has("STATUS_" + status), "the status %s has a text" % status)
    var overweight: String = Texts.MESSAGES["ERROR_OVERWEIGHT"]
    check_equal(
        Grammar.format(overweight, {"part": "Bed", "mass": 3, "capacity": 2}),
        "Bed weighs 3; your crane lifts 2.",
        "a message by ID takes its placeholders"
    )
    TranslationServer.set_locale("de")
    for id in Texts.MESSAGES:
        check(Texts.of(str(id)).strip_edges() != "", "%s has a German text" % id)
    TranslationServer.set_locale("en")


## The IDs of the messages which the code of the game names as literals.
func _ids_used_in_code() -> Array[String]:
    var pattern := RegEx.create_from_string(
        '"((?:ERROR|HINT|SAVE|STATE|STATUS|TRACKING|NEEDS|AUTO|PAUSE|CITY|REVIEW)_[A-Z_]+)"'
    )
    var found: Array[String] = []
    for file_path in _scripts("res://scenes"):
        for found_id in pattern.search_all(FileAccess.get_file_as_string(file_path)):
            var id := found_id.get_string(1)
            if id not in found:
                found.append(id)
    return found


func _scripts(directory: String) -> Array[String]:
    var result: Array[String] = []
    for file_name in DirAccess.get_files_at(directory):
        if file_name.ends_with(".gd"):
            result.append(directory.path_join(file_name))
    for sub in DirAccess.get_directories_at(directory):
        result.append_array(_scripts(directory.path_join(sub)))
    return result


func _test_languages() -> void:
    var directory := "user://tests/grammar_%d" % Time.get_ticks_usec()
    DirAccess.make_dir_recursive_absolute(directory)
    var before: String = languages.settings_path
    languages.settings_path = directory.path_join("language.cfg")
    check_equal(
        languages.codes().slice(0, 2), ["en", "de"] as Array[String], "the codes of the list"
    )
    check_equal(
        languages.names().slice(0, 2),
        ["English", "Deutsch"] as Array[String],
        "named in themselves"
    )
    check_equal(languages.names()[languages.codes().find("zh")], "中文", "also in their script")
    check(not languages.has_choice(), "at the first start, the player has not chosen yet")
    TranslationServer.set_locale("de_CH")
    check_equal(languages.current(), "de", "a region of a language is that language")
    TranslationServer.set_locale("nl")
    check_equal(languages.current(), "en", "an unknown language falls back to English")
    languages.choose("de")
    check_equal(TranslationServer.get_locale(), "de", "choosing switches the language")
    var saved := ConfigFile.new()
    check_equal(saved.load(languages.settings_path), OK, "and remembers it")
    check(languages.has_choice(), "the player has chosen, and is not asked again")
    check_equal(saved.get_value("general", "language", ""), "de", "as German")
    languages.choose("xx")
    check_equal(languages.current(), "de", "an unknown code changes nothing")
    saved.load(languages.settings_path)
    check_equal(saved.get_value("general", "language", ""), "de", "nor the remembered one")
    languages.choose("en")
    check_equal(languages.current(), "en", "back to English")
    languages.settings_path = before
