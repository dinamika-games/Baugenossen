class_name LanguageChoice
extends Control
## Let the player choose the language of the game: one signboard per language,
## each written in itself, so that everybody finds their own. It comes first
## at the very first start (see Game), and the main menu opens it again.

## The globe of the language, as on a television (drawn in white).
const GLOBE := preload("res://assets/icons/globe.svg")
const COLUMNS := 3
const BOARD_WIDTH := 380

@onready var _game: Node = get_node("/root/Game")
@onready var _languages: Node = get_node("/root/Languages")


func _ready() -> void:
    var column := Ui.screen(self, get_node("/root/Settings").get_value("high_contrast"))
    column.alignment = BoxContainer.ALIGNMENT_CENTER
    column.add_theme_constant_override("separation", Ui.BUTTON_GAP / 2)
    var heading := Ui.hbox(16)
    heading.alignment = BoxContainer.ALIGNMENT_CENTER
    var globe := TextureRect.new()
    globe.texture = GLOBE
    globe.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    globe.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    globe.custom_minimum_size = Vector2(48, 48)
    globe.modulate = Ui.INK
    heading.add_child(globe)
    var title := Ui.label(tr("Choose your language"), Ui.TITLE_SIZE)
    heading.add_child(title)
    column.add_child(heading)
    var grid := GridContainer.new()
    grid.columns = COLUMNS
    grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    grid.add_theme_constant_override("h_separation", Ui.BUTTON_GAP / 2)
    grid.add_theme_constant_override("v_separation", Ui.BUTTON_GAP / 2)
    column.add_child(grid)
    var codes: Array[String] = _languages.codes()
    var names: Array[String] = _languages.names()
    var current: String = _languages.current()
    var focused: Control = null
    for i in codes.size():
        var label: String = names[i]
        var board := BoardButton.create(label, _on_choose.bind(codes[i]), codes[i] == current)
        board.custom_minimum_size.x = BOARD_WIDTH
        # NOTE (mristin):
        # Each name in the font of its own script (see ScriptFonts), whatever
        # the language of the game is now.
        var font := ScriptFonts.font_for(codes[i])
        if font != null:
            board.add_theme_font_override("font", font)
        # NOTE (mristin):
        # A long name (Bosanski/Hrvatski/Srpski) in a smaller hand, so that
        # it stays on its board.
        board.add_theme_font_size_override("font_size", 22 if label.length() > 16 else 28)
        grid.add_child(board)
        if codes[i] == current:
            focused = board
    # NOTE (mristin):
    # Only a player who has chosen before may go back without choosing.
    if _languages.has_choice():
        var back := Ui.button(tr("Back"), _on_back)
        back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
        column.add_child(back)
    if focused != null:
        focused.grab_focus.call_deferred()


func _on_choose(code: String) -> void:
    _languages.choose(code)
    _game.go("main_menu")


func _on_back() -> void:
    _game.go("main_menu")


func _unhandled_input(event: InputEvent) -> void:
    if event.is_action_pressed("cancel") and _languages.has_choice():
        _game.go("main_menu")
