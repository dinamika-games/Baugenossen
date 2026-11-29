extends Control
## Show the builder's office (DESIGN.md, 4.1): the thank-you notes of the
## residents pinned to the board, one for every solved project, each written in
## the hand of the resident who asked for it and signed by everyone who did;
## and the shelf with every gift the residents gave, with who gave it. Nothing
## is bought here either: it only shows what the residents gave (see
## [Recognition]). The journeyman's book lies on the desk: one button away.

const CORK := Color("c9a06f")
const NOTE_PAPER := Color("fffbef")

var _high_contrast := false

@onready var _game: Node = get_node("/root/Game")
@onready var _settings: Node = get_node("/root/Settings")


## The picture of a gift: its sprite, kept in proportion, or a present with a
## ribbon if it has none.
class GiftPicture:
    extends Control

    var texture: Texture2D

    func _init(picture: Texture2D) -> void:
        texture = picture
        custom_minimum_size = Vector2(64, 64)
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


func _ready() -> void:
    if _game.session.progress == null:
        _game.go("main_menu")
        return
    var content: ContentDb = _game.content
    var progress: Progress = _game.session.progress
    _high_contrast = bool(_settings.get_value("high_contrast"))
    var column := Ui.screen(self, _high_contrast)
    _hang_backdrop()
    var header := Ui.hbox(Ui.BUTTON_GAP)
    var title := Ui.label(tr("Your office"), Ui.TITLE_SIZE)
    title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    header.add_child(title)
    header.add_child(Ui.button(tr("Your book"), _game.go.bind("book")))
    var back := Ui.button(tr("Back"), _on_back)
    header.add_child(back)
    column.add_child(header)
    var row := Ui.hbox(Ui.BUTTON_GAP / 2)
    row.size_flags_vertical = Control.SIZE_EXPAND_FILL
    column.add_child(row)
    row.add_child(_pinboard(content, progress))
    row.add_child(_shelf(content, progress))
    back.grab_focus.call_deferred()


## The board with a thank-you note for every solved project.
func _pinboard(content: ContentDb, progress: Progress) -> Control:
    var box := Ui.vbox(10)
    box.add_child(Ui.label(tr("The thank-you notes on your board"), 22))
    var grid := GridContainer.new()
    grid.columns = 2
    grid.add_theme_constant_override("h_separation", 12)
    grid.add_theme_constant_override("v_separation", 12)
    box.add_child(grid)
    for mission_id in content.mission_order:
        if progress.has_completed(mission_id):
            grid.add_child(_note(content, content.mission(mission_id)))
    if grid.get_child_count() == 0:
        box.add_child(Ui.label(tr("Your board is still empty: there are no cards yet."), 18, true))
    var panel := Ui.panel(box)
    panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    panel.size_flags_stretch_ratio = 1.1
    if not _high_contrast:
        var board: StyleBox = Sprites.box("office_corkboard", 60.0, Vector2(50, 50))
        if board == null:
            board = _paper(CORK, Ui.INK.lightened(0.2), 0)
        panel.add_theme_stylebox_override("panel", board)
    return panel


## The painted office behind everything, if painted (else the paper of every
## screen); the camera picture stays over it.
func _hang_backdrop() -> void:
    var picture := Sprites.sprite("office_backdrop")
    if picture == null or _high_contrast:
        return
    var backdrop := TextureRect.new()
    backdrop.texture = picture
    backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
    backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
    backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_child(backdrop)
    move_child(backdrop, 1)


## The thanks of a solved project, in the hand of the first resident who asked
## for it, signed by everyone who did, each in their own hand.
func _note(content: ContentDb, mission: Dictionary) -> Control:
    var requesters: Array = mission["requester_ids"]
    var box := Ui.vbox(2)
    box.custom_minimum_size.x = 200
    var writer: Dictionary = content.residents[str(requesters[0])]
    box.add_child(
        HandwrittenLabel.make(tr(mission["thanks"]), str(writer["hand"]), 20, _high_contrast)
    )
    for resident_id in requesters:
        var signature := _signature(content.residents[str(resident_id)], 20)
        signature.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
        box.add_child(signature)
    var panel := Ui.panel(box)
    panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    var paper: StyleBox = Sprites.box("office_note", 40.0, Vector2(16, 26))
    if paper == null or _high_contrast:
        paper = _paper(NOTE_PAPER, Color(Ui.INK, 0.3), 4)
    else:
        # NOTE (mristin):
        # The writing keeps below the pin and off the curled corner.
        paper.content_margin_top = 36
        paper.content_margin_right = 34
        paper.content_margin_bottom = 34
    panel.add_theme_stylebox_override("panel", paper)
    return panel


## The resident's name, signed in their hand.
func _signature(resident: Dictionary, size: int) -> HandwrittenLabel:
    # TRANSLATORS: the signature of a resident under their thank-you note or on their gift
    var text := Grammar.format(tr("— {name}"), {"name": tr(resident["name"])})
    return HandwrittenLabel.make(text, str(resident["hand"]), size, _high_contrast)


## The shelf with every gift the residents gave.
func _shelf(content: ContentDb, progress: Progress) -> Control:
    var box := Ui.vbox(10)
    box.add_child(Ui.label(tr("The gifts on your shelf"), 22))
    var grid := GridContainer.new()
    grid.columns = 2
    grid.add_theme_constant_override("h_separation", 12)
    grid.add_theme_constant_override("v_separation", 8)
    box.add_child(grid)
    for gift in Recognition.received_gifts(progress, content):
        grid.add_child(_gift_tag(content, gift))
    if grid.get_child_count() == 0:
        box.add_child(Ui.label(tr("Your shelf is still empty."), 18, true))
    var panel := Ui.panel(box)
    panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    var card := Sprites.box("card_paper", 60.0, Vector2(18, 40))
    if card != null and not _high_contrast:
        panel.add_theme_stylebox_override("panel", card)
    return panel


## A gift: its picture, its name and who gave it, in their hand.
func _gift_tag(content: ContentDb, gift: Dictionary) -> Control:
    var line := Ui.hbox(8)
    line.add_child(GiftPicture.new(_gift_texture(content, gift)))
    var words := Ui.vbox(0)
    words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    words.custom_minimum_size.x = 170
    words.add_child(Ui.label(tr(gift["name"]), 16, true))
    words.add_child(_signature(content.residents[str(gift["resident_id"])], 18))
    line.add_child(words)
    return line


## The sprite of the gift: of its first part, or of its look if painted (null
## draws a present).
func _gift_texture(content: ContentDb, gift: Dictionary) -> Texture2D:
    if gift.has("parts"):
        for part_id in gift["parts"]:
            return Sprites.part(content.part(str(part_id)).visual_id)
    return Sprites.sprite("worker/look_" + str(gift.get("look", "")))


func _paper(fill: Color, border: Color, shadow: int) -> StyleBoxFlat:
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


func _on_back() -> void:
    _game.go("city_map")


func _unhandled_input(event: InputEvent) -> void:
    if event.is_action_pressed("cancel"):
        _on_back()
