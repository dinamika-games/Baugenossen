class_name HandwrittenLabel
extends Label
## A text written by hand (see [Handwriting]): a label which lays out its text
## as any other (its size, its wrapping, and its text for the checks of the
## screens), but leaves the printed letters invisible and writes every letter
## itself, a little turned, lifted and pressed.

## The ID of the hand (see [constant Handwriting.HANDS]).
var hand := Handwriting.FALLBACK
## The size of the text; each hand writes at its own scale of it.
var size_of_text := 22
var high_contrast := false

var _hand := ""


## A label of the [param text] in the [param hand], at about [param size]
## (each hand at its own scale), wrapped to its width.
static func make(
    text: String, hand: String, size := 22, high_contrast := false
) -> HandwrittenLabel:
    var result := HandwrittenLabel.new()
    result.hand = hand
    result.high_contrast = high_contrast
    result.text = text
    result.size_of_text = size
    result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    return result


func _ready() -> void:
    language = TranslationServer.get_locale()
    _hand = Handwriting.hand_for(hand, language)
    add_theme_font_override("font", Handwriting.font(_hand))
    add_theme_font_size_override("font_size", roundi(size_of_text * Handwriting.scale(_hand)))
    # NOTE (mristin):
    # The label lays the text out; its own letters stay invisible, and _draw
    # writes them by hand over the same place.
    add_theme_color_override("font_color", Color(0, 0, 0, 0))
    add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))


func _draw() -> void:
    if _hand == "" or text == "":
        return
    var font := get_theme_font("font")
    var font_size := get_theme_font_size("font_size")
    var paragraph := TextParagraph.new()
    paragraph.add_string(text, font, font_size, language)
    paragraph.width = size.x
    paragraph.break_flags = (
        TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
    )
    var server := TextServerManager.get_primary_interface()
    var canvas := get_canvas_item()
    var ink := Handwriting.ink(_hand, high_contrast)
    var note_seed := hash([text, _hand])
    var spacing := get_theme_constant("line_spacing")
    var y := 0.0
    var index := 0
    for line in range(paragraph.get_line_count()):
        var run := Handwriting.line_run(note_seed, line)
        var wave: Vector3 = run["wave"]
        var x := 0.0
        var line_width := paragraph.get_line_width(line)
        if horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
            x = size.x - line_width
        elif horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
            x = (size.x - line_width) / 2.0
        var start := x
        var baseline := y + paragraph.get_line_ascent(line)
        for glyph in server.shaped_text_get_glyphs(paragraph.get_line_rid(line)):
            var advance := float(glyph["advance"])
            var letter := Handwriting.wobble(note_seed, index)
            index += 1
            var along := x - start
            var lift := wave.x * sin(along / wave.y * TAU + wave.z) + along * float(run["slope"])
            var at: Vector2 = Vector2(x, baseline + lift) + glyph["offset"] + letter["offset"]
            var grow := float(letter["scale"])
            draw_set_transform(at, float(letter["rotation"]), Vector2(grow, grow))
            for i in range(maxi(1, int(glyph["repeat"]))):
                server.font_draw_glyph(
                    glyph["font_rid"],
                    canvas,
                    int(glyph["font_size"]),
                    Vector2(advance * i, 0),
                    int(glyph["index"]),
                    Color(ink, ink.a * float(letter["pressure"]))
                )
            x += advance * maxi(1, int(glyph["repeat"]))
        y += (paragraph.get_line_ascent(line) + paragraph.get_line_descent(line) + spacing)
    draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
