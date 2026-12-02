extends Control
## Show the builder's office (DESIGN.md, 4.1): the thank-you notes of the
## residents pinned to the board, one for every solved project, each written in
## the hand of the resident who asked for it and signed by everyone who did
## (four at a time: the newest first, the older ones a button away); and the
## shelf with every gift the residents gave, with who gave it (eight at a
## time, the others a button away). Nothing
## is bought here either: it only shows what the residents gave (see
## [Recognition]). The journeyman's book lies on the desk: one button away.

const CORK := Color("c9a06f")
const NOTE_PAPER := Color("fffbef")
## The notes on the board at a time, so that the board fits on one screen.
const NOTES_PER_PAGE := 4
## The gifts on the shelf at a time, so that the shelf fits on one screen.
const GIFTS_PER_PAGE := 8

var _high_contrast := false
## The solved projects in the order of their completion, and the page of their
## notes on the board (0: the oldest notes).
var _solved: Array[String] = []
var _page := 0
var _notes: GridContainer
var _older: Button
var _newer: Button
var _page_label: Label
## The gifts given, and the page of the shelf (0: the first gifts).
var _gifts: Array[Dictionary] = []
var _shelf_page := 0
var _shelf_grid: GridContainer
var _previous_gifts: Button
var _next_gifts: Button
var _shelf_label: Label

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
    _notes = GridContainer.new()
    _notes.columns = 2
    _notes.add_theme_constant_override("h_separation", 12)
    _notes.add_theme_constant_override("v_separation", 12)
    _notes.size_flags_vertical = Control.SIZE_EXPAND_FILL
    box.add_child(_notes)
    for mission_id in progress.completed_missions:
        if content.missions.has(mission_id):
            _solved.append(mission_id)
    if _solved.is_empty():
        box.add_child(Ui.label(tr("Your board is still empty: there are no cards yet."), 18, true))
    _page = _page_count() - 1
    var page_row := Ui.hbox(12)
    page_row.visible = _page_count() > 1
    _older = Ui.button(tr("Older notes"), _turn.bind(-1), 180)
    page_row.add_child(_older)
    _page_label = Ui.label("", 18)
    _page_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    page_row.add_child(_page_label)
    _newer = Ui.button(tr("Newer notes"), _turn.bind(1), 180)
    page_row.add_child(_newer)
    box.add_child(page_row)
    _show_page(content)
    var panel := Ui.panel(box)
    panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    panel.size_flags_stretch_ratio = 1.1
    if not _high_contrast:
        var board: StyleBox = Sprites.box("office_corkboard", 60.0, Vector2(50, 50))
        if board == null:
            board = _paper(CORK, Ui.INK.lightened(0.2), 0)
        panel.add_theme_stylebox_override("panel", board)
    return panel


func _page_count() -> int:
    return maxi(1, ceili(_solved.size() / float(NOTES_PER_PAGE)))


## Pin the notes of the current page; the buttons lead to the older and the
## newer ones, if any.
func _show_page(content: ContentDb) -> void:
    for child in _notes.get_children():
        _notes.remove_child(child)
        child.queue_free()
    var first := _page * NOTES_PER_PAGE
    for mission_id in _solved.slice(first, first + NOTES_PER_PAGE):
        _notes.add_child(_note(content, content.mission(mission_id)))
    var where := {"page": _page + 1, "pages": _page_count()}
    _page_label.text = Grammar.format(tr("Page {page} of {pages}"), where)
    _older.disabled = _page == 0
    _newer.disabled = _page == _page_count() - 1


func _turn(step: int) -> void:
    _page = clampi(_page + step, 0, _page_count() - 1)
    _show_page(_game.content)
    # NOTE (mristin):
    # The focus stays on the buttons: on the other one at the first or the
    # last page.
    if _older.disabled and _older.has_focus():
        _newer.grab_focus()
    elif _newer.disabled and _newer.has_focus():
        _older.grab_focus()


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
    _shelf_grid = GridContainer.new()
    _shelf_grid.columns = 2
    _shelf_grid.add_theme_constant_override("h_separation", 12)
    _shelf_grid.add_theme_constant_override("v_separation", 8)
    _shelf_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
    box.add_child(_shelf_grid)
    _gifts = Recognition.received_gifts(progress, content)
    if _gifts.is_empty():
        box.add_child(Ui.label(tr("Your shelf is still empty."), 18, true))
    var page_row := Ui.hbox(12)
    page_row.visible = _shelf_page_count() > 1
    _previous_gifts = Ui.button(tr("Previous gifts"), _turn_shelf.bind(-1), 180)
    page_row.add_child(_previous_gifts)
    _shelf_label = Ui.label("", 18)
    _shelf_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _shelf_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    page_row.add_child(_shelf_label)
    _next_gifts = Ui.button(tr("Next gifts"), _turn_shelf.bind(1), 180)
    page_row.add_child(_next_gifts)
    box.add_child(page_row)
    _show_shelf_page(content)
    var panel := Ui.panel(box)
    panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    var card := Sprites.box("card_paper", 60.0, Vector2(18, 40))
    if card != null and not _high_contrast:
        panel.add_theme_stylebox_override("panel", card)
    return panel


func _shelf_page_count() -> int:
    return maxi(1, ceili(_gifts.size() / float(GIFTS_PER_PAGE)))


## Put the gifts of the current page on the shelf.
func _show_shelf_page(content: ContentDb) -> void:
    for child in _shelf_grid.get_children():
        _shelf_grid.remove_child(child)
        child.queue_free()
    var first := _shelf_page * GIFTS_PER_PAGE
    for gift in _gifts.slice(first, first + GIFTS_PER_PAGE):
        _shelf_grid.add_child(_gift_tag(content, gift))
    var where := {"page": _shelf_page + 1, "pages": _shelf_page_count()}
    _shelf_label.text = Grammar.format(tr("Page {page} of {pages}"), where)
    _previous_gifts.disabled = _shelf_page == 0
    _next_gifts.disabled = _shelf_page == _shelf_page_count() - 1


func _turn_shelf(step: int) -> void:
    _shelf_page = clampi(_shelf_page + step, 0, _shelf_page_count() - 1)
    _show_shelf_page(_game.content)
    if _previous_gifts.disabled and _previous_gifts.has_focus():
        _next_gifts.grab_focus()
    elif _next_gifts.disabled and _next_gifts.has_focus():
        _previous_gifts.grab_focus()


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


## The sprite of the gift: of its first part, or of its look if painted (the
## sticker on the clothes, or the sprite on the crane; null draws a present).
func _gift_texture(content: ContentDb, gift: Dictionary) -> Texture2D:
    if gift.has("parts"):
        for part_id in gift["parts"]:
            return Sprites.part(content.part(str(part_id)).visual_id)
    var look := str(gift.get("look", ""))
    var sticker := Sprites.sprite("worker/look_" + look)
    return sticker if sticker != null else Sprites.sprite(look)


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
