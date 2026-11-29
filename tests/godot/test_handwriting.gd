extends "res://tests/godot/godot_test.gd"
## Check the hands of the residents (DESIGN.md, 7): every hand writes every
## letter of Latin with its umlauts and accents and of Cyrillic (Russian and
## Serbian) by itself, without falling back; Serbian is written in a hand which
## knows the Serbian forms, and gets them; every letter wobbles, the same way
## every time; and a handwritten label keeps its text for the checks of the
## screens.

const LATIN := "AaÄäÖöÜüßÉéÈèÊêÀàÇçÑñČčĆćŠšŽžĐđ„“”‘’«»–—…!?.,:;"
const RUSSIAN := "АаБбВвГгДдЕеЁёЖжЗзИиЙйКкЛлМмНнОоПпРрСсТтУуФфХхЦцЧчШшЩщЪъЫыЬьЭэЮюЯя"
const SERBIAN := "ЂђЈјЉљЊњЋћЏџ"


func _run() -> void:
    _test_letters()
    _test_serbian()
    _test_wobble()
    await _test_label()
    TranslationServer.set_locale("en")


func _test_letters() -> void:
    for hand in Handwriting.HANDS:
        var file := load(Handwriting.HANDS[hand]["file"]) as FontFile
        var missing := ""
        for letter in LATIN + RUSSIAN + SERBIAN:
            if not file.has_char(letter.unicode_at(0)):
                missing += letter
        check_equal(missing, "", "the hand %s writes every letter by itself" % hand)
        check(Handwriting.font(hand) != null, "the font of %s loads" % hand)


func _test_serbian() -> void:
    check(bool(Handwriting.HANDS[Handwriting.FALLBACK]["serbian"]), "the fallback writes Serbian")
    for hand in Handwriting.HANDS:
        var serbian := Handwriting.hand_for(hand, "sr")
        check(
            bool(Handwriting.HANDS[serbian]["serbian"]),
            "%s writes Serbian in a hand which can" % hand
        )
        check_equal(Handwriting.hand_for(hand, "ru"), hand, "%s writes Russian itself" % hand)
        check_equal(Handwriting.hand_for(hand, "sr_Latn"), serbian, "and Serbian in any script")
    check_equal(Handwriting.hand_for("typewriter", "en"), Handwriting.FALLBACK, "an unknown hand")
    # NOTE (mristin):
    # The Serbian б differs from the Russian one: the same letter shapes into
    # another glyph by the language.
    var font := Handwriting.font(Handwriting.FALLBACK)
    check(_glyph("б", font, "sr") != _glyph("б", font, "ru"), "Serbian gets its own б")


## The glyph which the letter shapes into in the language.
func _glyph(letter: String, font: Font, language: String) -> int:
    var line := TextLine.new()
    line.add_string(letter, font, 20, language)
    var server := TextServerManager.get_primary_interface()
    var glyphs := server.shaped_text_get_glyphs(line.get_rid())
    return int(glyphs[0]["index"])


func _test_wobble() -> void:
    check_equal(
        Handwriting.wobble(7, 3), Handwriting.wobble(7, 3), "the same letter, the same wobble"
    )
    check(Handwriting.wobble(7, 3) != Handwriting.wobble(7, 4), "the next letter wobbles anew")
    check_equal(
        Handwriting.line_run(7, 1), Handwriting.line_run(7, 1), "the same line runs the same"
    )
    for i in range(200):
        var letter := Handwriting.wobble(11, i)
        var offset: Vector2 = letter["offset"]
        check(
            absf(offset.x) <= 0.4 and absf(offset.y) <= 1.0 and absf(letter["rotation"]) <= 0.06,
            "a letter wobbles only a little"
        )
        check(float(letter["pressure"]) >= 0.8, "and its ink stays dark")


func _test_label() -> void:
    for locale in ["de", "sr", "ru"]:
        TranslationServer.set_locale(locale)
        var label := HandwrittenLabel.make("Хвала! Спасибо! Schön!", "caveat", 20)
        label.size = Vector2(300, 0)
        root.add_child(label)
        await process_frame
        check_equal(label.text, "Хвала! Спасибо! Schön!", "the label keeps its text (%s)" % locale)
        check(label.get_minimum_size().y > 0.0, "and has a height (%s)" % locale)
        label.queue_free()
    await process_frame
