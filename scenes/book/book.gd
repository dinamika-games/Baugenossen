extends Control
## Show the journeyman's book (DESIGN.md, 4): the motto, the player's title
## and stamps (one for every solved project and one for every fulfilled
## wish), and the gratitude of every resident they met, with the gifts the
## resident gave and whether another one is on the way. Nothing is bought
## here: it only shows what the residents gave (see [Recognition]).

@onready var _game: Node = get_node("/root/Game")
@onready var _settings: Node = get_node("/root/Settings")


## A stamp of the book: a round seal in red ink with a little house.
class Seal:
    extends Control

    func _init() -> void:
        custom_minimum_size = Vector2(34, 34)
        mouse_filter = Control.MOUSE_FILTER_IGNORE

    func _draw() -> void:
        var ink := Color("b0242a")
        var middle := size / 2.0
        var radius := minf(size.x, size.y) / 2.0 - 2.0
        draw_arc(middle, radius, 0.0, TAU, 32, ink, 2.5)
        draw_arc(middle, radius - 4.0, 0.0, TAU, 32, ink, 1.0)
        var r := radius * 0.5
        var house := PackedVector2Array(
            [
                middle + Vector2(-0.7, 0.6) * r,
                middle + Vector2(-0.7, -0.1) * r,
                middle + Vector2(0.0, -0.8) * r,
                middle + Vector2(0.7, -0.1) * r,
                middle + Vector2(0.7, 0.6) * r,
            ]
        )
        draw_colored_polygon(house, ink)


func _ready() -> void:
    if _game.session.progress == null:
        _game.go("main_menu")
        return
    var content: ContentDb = _game.content
    var progress: Progress = _game.session.progress
    var column := Ui.screen(self, _settings.get_value("high_contrast"))
    var header := Ui.hbox(Ui.BUTTON_GAP)
    var title := Ui.label(tr("Your journeyman's book"), Ui.TITLE_SIZE)
    title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    header.add_child(title)
    var back := Ui.button(tr("Back"), _on_back)
    header.add_child(back)
    column.add_child(header)
    var motto := Ui.label(tr("Money can't buy you love. Your neighbours give it."), 22)
    motto.add_theme_color_override("font_color", Ui.ACCENT.darkened(0.25))
    column.add_child(motto)
    var row := Ui.hbox(Ui.BUTTON_GAP / 2)
    row.size_flags_vertical = Control.SIZE_EXPAND_FILL
    column.add_child(row)
    row.add_child(_stamps_panel(content, progress))
    row.add_child(_residents_grid(content, progress))
    back.grab_focus.call_deferred()


## The title, the stamps and the solved projects.
func _stamps_panel(content: ContentDb, progress: Progress) -> Control:
    var box := Ui.vbox(8)
    box.custom_minimum_size.x = 360
    var current := Recognition.title(progress, content)
    box.add_child(
        Ui.label(Grammar.format(tr("Your title: {title}"), {"title": tr(current["name"])}), 22)
    )
    var count := Recognition.stamps(progress)
    box.add_child(
        Ui.label(
            Grammar.format(tr("{count} {count|stamp|stamps} in your book."), {"count": count}), 18
        )
    )
    var next := Recognition.next_title(progress, content)
    var ahead := tr("You hold the highest title of the cooperative.")
    if not next.is_empty():
        ahead = Grammar.format(
            tr("{missing} more {missing|stamp|stamps}, and your title is {title}."),
            {"missing": int(next["missing"]), "title": tr(next["name"])}
        )
    box.add_child(Ui.label(ahead, 16, true))
    box.add_child(
        Ui.label(tr("Every solved project stamps your book, and so does every wish."), 16, true)
    )
    if progress.completed_missions.is_empty():
        box.add_child(
            Ui.label(tr("No stamps yet: solve a project, and its residents stamp it."), 16, true)
        )
    for mission_id in content.mission_order:
        if progress.has_completed(mission_id):
            box.add_child(_stamp_line(content, progress, mission_id))
    var panel := Ui.panel(box)
    # NOTE (mristin):
    # The paper card has a ribbon at its top right: the text keeps below it.
    var card := Sprites.box("card_paper", 60.0, Vector2(18, 40))
    if card != null:
        panel.add_theme_stylebox_override("panel", card)
    return panel


## A solved project: its seal, its title and how many of its wishes came true.
func _stamp_line(content: ContentDb, progress: Progress, mission_id: String) -> Control:
    var mission := content.mission(mission_id)
    var wishes: Array = mission["optional_objectives"]
    var fulfilled := 0
    for objective in wishes:
        if progress.fulfilled_wishes.has("%s:%s" % [mission_id, objective["id"]]):
            fulfilled += 1
    var line := Ui.hbox(8)
    line.add_child(Seal.new())
    var text := Ui.label(
        Grammar.format(
            tr("{project}: {fulfilled} of {wishes} {wishes|wish|wishes}"),
            {"project": tr(mission["title"]), "fulfilled": fulfilled, "wishes": wishes.size()}
        ),
        16,
        true
    )
    text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    line.add_child(text)
    return line


## A card for every resident the player met.
func _residents_grid(content: ContentDb, progress: Progress) -> Control:
    var grid := GridContainer.new()
    grid.columns = 2
    grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    grid.add_theme_constant_override("h_separation", 12)
    grid.add_theme_constant_override("v_separation", 12)
    var thanks := Recognition.gratitude(progress, content)
    var given := Recognition.received_gifts(progress, content)
    for resident_id in Recognition.met_residents(progress, content):
        grid.add_child(_resident_card(content, progress, resident_id, thanks, given))
    return grid


func _resident_card(
    content: ContentDb,
    progress: Progress,
    resident_id: String,
    thanks: Dictionary,
    given: Array[Dictionary]
) -> Control:
    var box := Ui.vbox(2)
    box.custom_minimum_size.x = 360
    var amount := int(thanks.get(resident_id, 0))
    box.add_child(
        Ui.label(
            Grammar.format(
                tr("{name}: {amount} {amount|thank you|thank-yous}"),
                {"name": tr(content.residents[resident_id]["name"]), "amount": amount}
            ),
            20
        )
    )
    for gift in given:
        if str(gift["resident_id"]) == resident_id:
            box.add_child(Ui.label("♥ " + tr(gift["name"]), 16, true))
    var next := Recognition.next_gift(resident_id, progress, content)
    if not next.is_empty():
        var waiting := Ui.label(
            Grammar.format(
                tr("A gift is on the way: {missing} more {missing|thank you|thank-yous}."),
                {"missing": int(next["missing"])}
            ),
            16,
            true
        )
        waiting.modulate = Color(1, 1, 1, 0.7)
        box.add_child(waiting)
    var panel := Ui.panel(box)
    panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    return panel


func _on_back() -> void:
    _game.go("city_map")


func _unhandled_input(event: InputEvent) -> void:
    if event.is_action_pressed("cancel"):
        _on_back()
