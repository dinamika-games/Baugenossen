extends Control
## Show the main menu: the title, continue, new game, how to play, credits,
## the language and quit.

var _message: Label
@onready var _game: Node = get_node("/root/Game")
@onready var _settings: Node = get_node("/root/Settings")


func _ready() -> void:
    var column := Ui.screen(self, _settings.get_value("high_contrast"))
    column.alignment = BoxContainer.ALIGNMENT_CENTER
    column.add_theme_constant_override("separation", Ui.BUTTON_GAP / 2)
    # NOTE (mristin):
    # The title and the message stand close together, so that the
    # menu fits on the screen with the buttons far enough apart.
    var heading := Ui.vbox(4)
    column.add_child(heading)
    for title in [Ui.label("Baugenossen", 60), Ui.label(tr("A City Built Together"), 26)]:
        title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        heading.add_child(title)
    _message = Ui.label("", Ui.FONT_SIZE, true)
    _message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _message.visible = false
    heading.add_child(_message)
    var has_save: bool = _game.session.has_save()
    var continue_button := BoardButton.create(tr("Continue"), _on_continue, has_save)
    continue_button.disabled = not has_save
    column.add_child(continue_button)
    var new_game := BoardButton.create(tr("New game"), _on_new_game, not has_save)
    column.add_child(new_game)
    # NOTE (mristin):
    # How to play and the credits share a row, so that the menu fits on the
    # screen.
    var row := Ui.hbox(Ui.BUTTON_GAP)
    row.alignment = BoxContainer.ALIGNMENT_CENTER
    row.add_child(BoardButton.create(tr("How to play"), _game.show_instruction.bind("main_menu")))
    row.add_child(BoardButton.create(tr("Credits"), _on_credits))
    column.add_child(row)
    # NOTE (mristin):
    # The language and quit share a row, too. In another language, the
    # language board also says "Language" in English, so that a player who
    # chose a language they can not read still finds the way back.
    var last_row := Ui.hbox(Ui.BUTTON_GAP)
    last_row.alignment = BoxContainer.ALIGNMENT_CENTER
    var languages := get_node_or_null("/root/Languages")
    if languages != null and languages.codes().size() > 1:
        var label := tr("Language")
        if languages.current() != languages.SOURCE_LANGUAGE:
            label += " · Language"
        last_row.add_child(BoardButton.create(label, _on_language))
    last_row.add_child(BoardButton.create(tr("Quit"), _on_quit))
    column.add_child(last_row)
    (continue_button if has_save else new_game).grab_focus.call_deferred()


func _on_continue() -> void:
    if _game.session.continue_game():
        if _game.session.load_message != "":
            _show_message(Texts.of(_game.session.load_message))
        _game.go("city_map")
    else:
        _show_message(
            Texts.of(
                (
                    _game.session.load_message
                    if _game.session.load_message != ""
                    else "SAVE_ERROR_CORRUPT"
                )
            )
        )


func _show_message(text: String) -> void:
    _message.text = text
    _message.visible = text != ""


func _on_language() -> void:
    _game.go("language_choice")


func _on_credits() -> void:
    _game.go("credits")


func _on_quit() -> void:
    _game.quit()


func _on_new_game() -> void:
    _game.session.new_game()
    _game.session.save()
    # NOTE (mristin):
    # A new game first shows how to do a push-up and how it moves the crane.
    _game.show_instruction("city_map")
