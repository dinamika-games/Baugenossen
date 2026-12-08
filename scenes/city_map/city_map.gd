extends Control
## Show the cooperative's projects on one screen (DESIGN.md, 6 and 7): on the
## left, a button with the title of every request (in two columns, the order of
## the campaign running down the first and then the second; a locked one is
## greyed), which opens it; on the right, a card which tells about the project
## under the mouse or a hand (or with the focus): its title, its state (locked,
## available, in progress, completed or needs repair), the residents who ask,
## their problem, and what opens a locked one. The card stays on the last
## project pointed at. The details of the needs and the wishes are on the
## checklist of the build site; the office (the thank-you notes, the gifts, and
## the journeyman's book with the title and the stamps) is one button away.
## Nothing starts on its own: the player picks a project, or saves and stops.

const STATUS_KEYS := {
    "locked": "STATUS_LOCKED",
    "available": "STATUS_AVAILABLE",
    "in_progress": "STATUS_IN_PROGRESS",
    "completed": "STATUS_COMPLETED",
}
const ACTION_KEYS := {
    "available": "CITY_START",
    "in_progress": "CITY_CONTINUE",
    "completed": "CITY_REPLAY",
}
## The width of a title button: two columns of them beside the card.
const TITLE_WIDTH := 340
## The columns of the titles stand this far apart (DESIGN.md, 7: 48 in a row).
const COLUMN_GAP := 48
## The titles in a column stand this far apart (DESIGN.md, 7: 24 in a column).
const ROW_GAP := 24
const PANEL_TITLE_SIZE := 28
const PANEL_TEXT_SIZE := 20

## The project the card tells about ("" before the first is shown).
var _shown := ""
## Mission ID → its title button.
var _buttons := {}
var _panel_title: Label
var _panel_status: Label
var _panel_brief: Label
var _panel_after: Label
var _panel_action: Label

@onready var _game: Node = get_node("/root/Game")
@onready var _settings: Node = get_node("/root/Settings")
@onready var _hand_cursor: Node = get_node_or_null("/root/HandCursor")


func _ready() -> void:
    if _game.session.progress == null:
        _game.go("main_menu")
        return
    var content: ContentDb = _game.content
    var column := Ui.screen(self, _settings.get_value("high_contrast"))
    var header := Ui.hbox(Ui.BUTTON_GAP)
    var title := Ui.label(tr("The cooperative's projects"), Ui.TITLE_SIZE)
    title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    header.add_child(title)
    header.add_child(Ui.button(tr("Your office"), _game.go.bind("office")))
    header.add_child(Ui.button(tr("Save and exit"), _on_save_and_exit))
    column.add_child(header)
    # NOTE (mristin):
    # The column puts less than a row gap below the header, whose buttons may
    # stand above the titles.
    var below_header := MarginContainer.new()
    below_header.add_theme_constant_override("margin_top", ROW_GAP)
    below_header.size_flags_vertical = Control.SIZE_EXPAND_FILL
    column.add_child(below_header)
    var body := Ui.hbox(COLUMN_GAP)
    below_header.add_child(body)
    body.add_child(_title_list(content))
    body.add_child(_details_panel())
    var first := ""
    for id in content.mission_order:
        if _game.session.mission_status(id) in ["available", "in_progress"]:
            first = id
            break
    if first == "" and not content.mission_order.is_empty():
        first = content.mission_order[0]
    if first != "":
        _show(first)
        if not (_buttons[first] as Button).disabled:
            (_buttons[first] as Button).grab_focus.call_deferred()


## The title buttons of the projects in two columns, the order of the campaign
## running down the first column and then the second.
func _title_list(content: ContentDb) -> Control:
    var columns := Ui.hbox(COLUMN_GAP)
    var order: Array = content.mission_order
    var per_column := ceili(order.size() / 2.0)
    var list: VBoxContainer = null
    for i in range(order.size()):
        if i % per_column == 0:
            list = Ui.vbox(ROW_GAP)
            columns.add_child(list)
        list.add_child(_title_button(content, order[i]))
    return columns


func _title_button(content: ContentDb, id: String) -> Button:
    var status: String = _game.session.mission_status(id)
    var button := Ui.button(tr(content.mission(id)["title"]), _open.bind(id), TITLE_WIDTH)
    button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    button.custom_minimum_size.x = TITLE_WIDTH
    button.disabled = status == "locked"
    button.mouse_entered.connect(_show.bind(id))
    button.focus_entered.connect(_show.bind(id))
    _buttons[id] = button
    return button


## The card on the right which tells about the project pointed at.
func _details_panel() -> Control:
    var box := Ui.vbox(12)
    _panel_title = Ui.label("", PANEL_TITLE_SIZE, true)
    _panel_status = Ui.label("", PANEL_TEXT_SIZE, true)
    _panel_brief = Ui.label("", PANEL_TEXT_SIZE, true)
    _panel_after = Ui.label("", PANEL_TEXT_SIZE, true)
    _panel_action = Ui.label("", PANEL_TEXT_SIZE, true)
    _panel_action.add_theme_color_override("font_color", Ui.ACCENT)
    for label in [_panel_title, _panel_status, _panel_brief, _panel_after, _panel_action]:
        box.add_child(label)
    var panel := Ui.panel(box)
    panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
    var card := Sprites.box("card_paper", 60.0, Vector2(24, 20))
    if card != null:
        panel.add_theme_stylebox_override("panel", card)
    return panel


## Tell about the project on the card.
func _show(id: String) -> void:
    if id == _shown:
        return
    _shown = id
    var content: ContentDb = _game.content
    var mission := content.mission(id)
    var status: String = _game.session.mission_status(id)
    _panel_title.text = tr(mission["title"])
    var asked := Grammar.format(
        tr("Asked by {names}"), {"names": MissionText.requesters(mission, content)}
    )
    _panel_status.text = "%s · %s" % [Texts.of(STATUS_KEYS[status]), asked]
    _panel_brief.text = tr(mission["brief"])
    _panel_after.visible = status == "locked"
    _panel_action.visible = status != "locked"
    if status == "locked":
        var titles: Array[String] = []
        for prerequisite in mission["prerequisite_ids"]:
            titles.append(tr(content.mission(prerequisite)["title"]))
        var after := {"missions": Texts.of("LIST_SEPARATOR").join(titles)}
        _panel_after.text = Grammar.format(tr("Opens after: {missions}"), after)
    else:
        _panel_action.text = Texts.of(ACTION_KEYS[status])


## A hand points at a title as the mouse does (the hand cursor moves no
## mouse); a locked title is pointed at too, although it can not be clicked.
func _process(_delta: float) -> void:
    if _hand_cursor == null or not _hand_cursor.enabled:
        return
    for point in _hand_cursor.cursors:
        for id in _buttons:
            if (_buttons[id] as Control).get_global_rect().has_point(point):
                _show(id)
                return


func _open(id: String) -> void:
    # NOTE (mristin):
    # A solved puzzle is not changed again: it is played anew.
    if _game.session.mission_status(id) == "completed":
        _game.session.replay(id)
    _game.mission_id = id
    _game.go("build_site")


func _on_save_and_exit() -> void:
    _game.session.save()
    _game.go("main_menu")


func _unhandled_input(event: InputEvent) -> void:
    if event.is_action_pressed("cancel"):
        _on_save_and_exit()
