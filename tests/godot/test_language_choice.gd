extends "res://tests/godot/godot_test.gd"
## The choice of the language: a board per language, each named in itself;
## choosing one switches the game to it and goes back to the main menu, which
## opens the choice again with its language board.

const GameFixture := preload("res://tests/godot/game_fixture.gd")


func _run() -> void:
    var fixture := GameFixture.new(self, "language_choice")
    var languages: Node = root.get_node("Languages")
    var game: Node = root.get_node("Game")
    var before: String = languages.settings_path
    languages.settings_path = "user://tests/language_choice_%d.cfg" % Time.get_ticks_usec()

    var choice: Node = load(game.SCREENS["language_choice"]).instantiate()
    root.add_child(choice)
    await process_frame
    var boards := _buttons(choice)
    check_equal(boards.size(), languages.codes().size(), "a board per language, no back yet")
    check(_texts(boards).has("Deutsch"), "each named in itself")
    var german: Button = boards[_texts(boards).find("Deutsch")]
    german.pressed.emit()
    check_equal(languages.current(), "de", "choosing a board switches the language")
    check(languages.has_choice(), "and remembers the choice")
    choice.queue_free()
    await process_frame

    var again: Node = load(game.SCREENS["language_choice"]).instantiate()
    root.add_child(again)
    await process_frame
    check_equal(
        _buttons(again).size(), languages.codes().size() + 1, "after a choice, also a way back"
    )
    again.queue_free()

    var menu: Node = load(game.SCREENS["main_menu"]).instantiate()
    root.add_child(menu)
    await process_frame
    var language_board: Button = _buttons(menu)[_texts(_buttons(menu)).find("Sprache")]
    var globes := language_board.find_children("*", "TextureRect", true, false)
    check(
        globes.size() == 1 and globes[0].texture == LanguageChoice.GLOBE,
        "the main menu has a language board, with the globe"
    )
    menu.queue_free()
    await process_frame

    languages.choose("en")
    DirAccess.remove_absolute(languages.settings_path)
    languages.settings_path = before
    check(fixture.directory != "", "the fixture has its own directory")


func _buttons(node: Node) -> Array[Button]:
    var result: Array[Button] = []
    for child in node.find_children("*", "Button", true, false):
        if child is BoardButton or (child as Button).text != "":
            result.append(child)
    return result


func _texts(buttons: Array[Button]) -> Array[String]:
    var result: Array[String] = []
    for button in buttons:
        result.append(button.text)
    return result
