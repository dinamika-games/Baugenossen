extends Control
## Show the journeyman's book (DESIGN.md, 4): the motto, the player's title
## and stamps (one for every solved project and one for every fulfilled
## wish), and the gratitude of every resident they met, with the gifts the
## resident gave. Nothing is bought here, and nothing is promised: it only
## shows what the residents gave (see [Recognition]).

@onready var _game: Node = get_node("/root/Game")
@onready var _settings: Node = get_node("/root/Settings")


## A stamp of the book: a round seal in red ink with a little house.
class Seal:
    extends Control

    func _init() -> void:
        custom_minimum_size = Vector2(20, 20)
        mouse_filter = Control.MOUSE_FILTER_IGNORE

    func _draw() -> void:
        var ink := Color("b0242a")
        var middle := size / 2.0
        var radius := minf(size.x, size.y) / 2.0 - 2.0
        draw_arc(middle, radius, 0.0, TAU, 32, ink, 2.5)
        draw_arc(middle, radius - 3.0, 0.0, TAU, 32, ink, 1.0)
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
    var box := Ui.vbox(4)
    box.custom_minimum_size.x = 430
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
    # NOTE (mristin):
    # The book tells what is in it, never what it would take to get more: no
    # countdown to the next title or gift (DESIGN.md, 4.1).
    if Recognition.next_title(progress, content).is_empty():
        box.add_child(Ui.label(tr("You hold the highest title of the cooperative."), 16, true))
    box.add_child(
        Ui.label(
            tr(
                "Your book keeps a stamp for every project you built and every wish that came true."
            ),
            16,
            true
        )
    )
    if progress.completed_missions.is_empty():
        box.add_child(Ui.label(tr("There are no stamps in your book yet."), 16, true))
    # NOTE (mristin):
    # The stamps stand close, so that the stamps of every project fit on the
    # screen.
    var stamps := Ui.vbox(0)
    box.add_child(stamps)
    for mission_id in content.mission_order:
        if progress.has_completed(mission_id):
            stamps.add_child(_stamp_line(content, progress, mission_id))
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
        14,
        true
    )
    text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    line.add_child(text)
    return line


## A card for every resident the player met.
func _residents_grid(content: ContentDb, progress: Progress) -> Control:
    var grid := GridContainer.new()
    grid.columns = 3
    grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    grid.add_theme_constant_override("h_separation", 12)
    grid.add_theme_constant_override("v_separation", 4)
    var thanks := Recognition.gratitude(progress, content)
    var given := Recognition.received_gifts(progress, content)
    for resident_id in Recognition.met_residents(progress, content):
        grid.add_child(_resident_card(content, resident_id, thanks, given))
    return grid


func _resident_card(
    content: ContentDb, resident_id: String, thanks: Dictionary, given: Array[Dictionary]
) -> Control:
    var box := Ui.vbox(0)
    box.custom_minimum_size.x = 200
    var amount := int(thanks.get(resident_id, 0))
    box.add_child(
        Ui.label(
            Grammar.format(
                tr("{name}: {amount} {amount|thank you|thank-yous}"),
                {"name": tr(content.residents[resident_id]["name"]), "amount": amount}
            ),
            18,
            true
        )
    )
    # NOTE (mristin):
    # The gifts of a resident share a line (wrapped), and the cards stand
    # close, three in a row, so that the cards of everyone met fit on the
    # screen.
    var names: Array[String] = []
    for gift in given:
        if str(gift["resident_id"]) == resident_id:
            names.append("♥ " + tr(gift["name"]))
    if not names.is_empty():
        box.add_child(Ui.label("   ".join(names), 15, true))
    var panel := Ui.panel(box)
    panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    return panel


func _on_back() -> void:
    _game.go("office")


func _unhandled_input(event: InputEvent) -> void:
    if event.is_action_pressed("cancel"):
        _on_back()
