class_name Keepsakes
extends RefCounted
## Make what the residents give the player (DESIGN.md, 4.1): the thank-you note
## of a solved project, written in the hand of the first resident who asked for
## it and signed by everyone who did, and the gifts with their pictures and the
## signature of who gave them. The office pins and shelves them; the solved
## level hands them over as they are given.

const NOTE_PAPER := Color("fffbef")

var _content: ContentDb
var _high_contrast := false


## The picture of a gift: its sprite, kept in proportion, or a present with a
## ribbon if it has none.
class GiftPicture:
    extends Control

    var texture: Texture2D

    func _init(picture: Texture2D, side := 64.0) -> void:
        texture = picture
        custom_minimum_size = Vector2(side, side)
        mouse_filter = Control.MOUSE_FILTER_IGNORE

    func _draw() -> void:
        if texture != null:
            var fit := minf(size.x / texture.get_width(), size.y / texture.get_height())
            var drawn := texture.get_size() * fit
            draw_texture_rect(texture, Rect2((size - drawn) / 2.0, drawn), false)
            return
        var box := Rect2(size * Vector2(0.15, 0.35), size * Vector2(0.7, 0.55))
        draw_rect(box, Color("c7682b"))
        draw_rect(Rect2(box.position.x, box.position.y - 6, box.size.x, 10), Color("a8521f"))
        var ribbon := Color("f2c14e")
        var middle := box.get_center().x
        draw_rect(Rect2(middle - 4, box.position.y - 6, 8, box.size.y + 6), ribbon)
        var top := Vector2(middle, box.position.y - 6)
        draw_circle(top + Vector2(-8, -5), 7.0, ribbon)
        draw_circle(top + Vector2(8, -5), 7.0, ribbon)


func _init(content: ContentDb, high_contrast := false) -> void:
    _content = content
    _high_contrast = high_contrast


## The thanks of a solved [param mission] on a note, in the hand of the first
## resident who asked for it, signed by everyone who did, each in their own
## hand, at about [param size].
func note(mission: Dictionary, width := 200.0, size := 20) -> PanelContainer:
    var requesters: Array = mission["requester_ids"]
    var box := Ui.vbox(2)
    box.custom_minimum_size.x = width
    var writer: Dictionary = _content.residents[str(requesters[0])]
    box.add_child(
        HandwrittenLabel.make(tr(mission["thanks"]), str(writer["hand"]), size, _high_contrast)
    )
    for resident_id in requesters:
        var signed := signature(_content.residents[str(resident_id)], size)
        signed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
        box.add_child(signed)
    return _on_paper(box)


## A gift as it is given: its picture beside the sentence of who gave it and
## how, signed by the giver, on a note.
func gift_card(gift: Dictionary, width := 250.0) -> PanelContainer:
    var line := Ui.hbox(8)
    line.add_child(GiftPicture.new(gift_texture(gift)))
    var words := Ui.vbox(2)
    words.custom_minimum_size.x = width
    words.add_child(Ui.label(tr(gift["given"]), 16, true))
    var signed := signature(_content.residents[str(gift["resident_id"])], 18)
    signed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    words.add_child(signed)
    line.add_child(words)
    return _on_paper(line)


## A gift on the shelf: its picture, its name and who gave it, in their hand.
func gift_tag(gift: Dictionary) -> Control:
    var line := Ui.hbox(8)
    line.add_child(GiftPicture.new(gift_texture(gift)))
    var words := Ui.vbox(0)
    words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    words.custom_minimum_size.x = 170
    words.add_child(Ui.label(tr(gift["name"]), 16, true))
    words.add_child(signature(_content.residents[str(gift["resident_id"])], 18))
    line.add_child(words)
    return line


## The resident's name, signed in their hand.
func signature(resident: Dictionary, size: int) -> HandwrittenLabel:
    # TRANSLATORS: the signature of a resident under their thank-you note or on their gift
    var text := Grammar.format(tr("— {name}"), {"name": tr(resident["name"])})
    return HandwrittenLabel.make(text, str(resident["hand"]), size, _high_contrast)


## The sprite of the gift: of its first part, or of its look if painted (the
## sticker on the clothes, or the sprite on the crane; null draws a present).
func gift_texture(gift: Dictionary) -> Texture2D:
    if gift.has("parts"):
        for part_id in gift["parts"]:
            return Sprites.part(_content.part(str(part_id)).visual_id)
    var look := str(gift.get("look", ""))
    var sticker := Sprites.sprite("worker/look_" + look)
    return sticker if sticker != null else Sprites.sprite(look)


## A plain sheet: a [param fill] with a thin [param border] and a shadow.
static func paper(fill: Color, border: Color, shadow: int) -> StyleBoxFlat:
    var style := StyleBoxFlat.new()
    style.bg_color = fill
    style.border_color = border
    style.set_border_width_all(1)
    style.set_corner_radius_all(3)
    style.shadow_color = Color(0, 0, 0, 0.25)
    style.shadow_size = shadow
    style.shadow_offset = Vector2(1, 2)
    for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
        style.set_content_margin(side, 12)
    return style


## The [param box] on the painted paper of the notes (a plain sheet in high
## contrast, or if not painted).
func _on_paper(box: Control) -> PanelContainer:
    var panel := Ui.panel(box)
    panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    var sheet: StyleBox = Sprites.box("office_note", 40.0, Vector2(16, 26))
    if sheet == null or _high_contrast:
        sheet = paper(NOTE_PAPER, Color(Ui.INK, 0.3), 4)
    else:
        # NOTE (mristin):
        # The writing keeps below the pin and off the curled corner.
        sheet.content_margin_top = 36
        sheet.content_margin_right = 34
        sheet.content_margin_bottom = 34
    panel.add_theme_stylebox_override("panel", sheet)
    return panel
