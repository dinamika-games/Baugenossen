extends "res://tests/godot/godot_test.gd"
## Start every screen headless and check that it builds without errors and
## fits on one screen of 1280 x 720 (nothing scrolls: no scroll bar, and no
## control reaches beyond the screen), with and without a game in progress,
## in every language of the game (or only those given with
## `-- --locales=de,fr`), also with a long Unicode name (DESIGN.md, 7 and 8),
## and that every screen keeps the contracts of the screens (see
## contracts/contract_book.gd).

const ContractBook := preload("res://tests/godot/contracts/contract_book.gd")
const GameFixture := preload("res://tests/godot/game_fixture.gd")

var book := ContractBook.new()


func _run() -> void:
    var locales: Array = root.get_node("Languages").codes()
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--locales="):
            locales = Array(arg.get_slice("=", 1).split(","))
    for locale in locales:
        TranslationServer.set_locale(locale)
        await _all_screens()
    TranslationServer.set_locale("en")
    check(book.checks() > 0, "the contracts were checked (%d times)" % book.checks())
    for violation in book.violations():
        check(false, "the contract is broken: %s" % violation)


func _all_screens() -> void:
    var fixture := GameFixture.new(self, "screens")
    var game: Node = root.get_node("Game")
    for screen in ["main_menu", "credits", "language_choice"]:
        await _show(game, screen)
    game.session.new_game()
    check(game.session.save(), "the game is saved into the fixture")
    await _show(game, "city_map")
    await _show(game, "book")
    await _show(game, "office")
    await _show(game, "instruction")
    for id in game.content.mission_order:
        game.mission_id = id
        await _show(game, "build_site")
    await _completion(game)
    # NOTE (mristin):
    # The fullest book and map: every project solved with every wish, every
    # gift given and the highest title (the gifted parts in the yards, too).
    _complete_everything(game)
    await _show(game, "city_map")
    await _show(game, "book")
    await _show(game, "office")
    await _office_pages(game)
    for id in game.content.mission_order:
        game.mission_id = id
        await _show(game, "build_site")
    check(fixture.directory != "", "the fixture has its own directory")


## The board shows the newest notes first, four at a time, and turns to the
## older ones and back; the shelf shows the gifts eight at a time.
func _office_pages(game: Node) -> void:
    var solved: Array[String] = game.session.progress.completed_missions
    var scene: Node = load(game.SCREENS["office"]).instantiate()
    root.add_child(scene)
    await process_frame
    var pages := ceili(solved.size() / 4.0)
    check(pages > 1, "the notes of every project need more than one page")
    check_equal(scene._page, pages - 1, "the board opens on the newest notes")
    check(scene._newer.disabled and not scene._older.disabled, "there are only older ones")
    var notes := func() -> int: return scene._notes.get_child_count()
    check_equal(notes.call(), solved.size() - 4 * (pages - 1), "the newest notes are pinned")
    scene._older.pressed.emit()
    check_equal(scene._page, pages - 2, "a button turns to the older notes")
    check_equal(notes.call(), 4, "four at a time")
    check(not scene._newer.disabled, "and back to the newer ones")
    for i in range(pages):
        scene._older.pressed.emit()
    check_equal(scene._page, 0, "the oldest notes are the last page")
    check(scene._older.disabled, "nothing is older")

    var gifts: int = game.content.gifts.size()
    var shelf_pages := ceili(gifts / 8.0)
    check(shelf_pages > 1, "the gifts need more than one page of the shelf")
    var on_shelf := func() -> int: return scene._shelf_grid.get_child_count()
    check_equal(scene._shelf_page, 0, "the shelf opens on the first gifts")
    check_equal(on_shelf.call(), 8, "eight at a time")
    check(scene._previous_gifts.disabled, "none before them")
    for i in range(shelf_pages):
        scene._next_gifts.pressed.emit()
    check_equal(scene._shelf_page, shelf_pages - 1, "a button turns to the next gifts")
    check_equal(on_shelf.call(), gifts - 8 * (shelf_pages - 1), "the last gifts")
    check(scene._next_gifts.disabled, "none after them")
    scene.queue_free()
    await process_frame


## The solved level hands over its thank-you note and the gifts given with it,
## each on a card: the busiest handover (the most gifts at once, and a new
## title) still fits on one screen.
func _completion(game: Node) -> void:
    var content: ContentDb = game.content
    var progress := Progress.new()
    var busiest := {"mission_id": "", "gifts": []}
    for id in content.mission_order:
        var before := progress.copy()
        progress.completed_missions.append(id)
        for objective in content.mission(id)["optional_objectives"]:
            progress.fulfilled_wishes["%s:%s" % [id, objective["id"]]] = true
        var given: Array = Recognition.changes(before, progress, content)["gifts"]
        if given.size() > busiest["gifts"].size():
            busiest = {"mission_id": id, "gifts": given}
    check(busiest["gifts"].size() > 1, "a level gives more than one gift at once")
    game.mission_id = busiest["mission_id"]
    var scene: Node = load(game.SCREENS["build_site"]).instantiate()
    root.add_child(scene)
    await process_frame
    var keepsakes := Keepsakes.new(content)
    var cards: Array[Control] = []
    for gift in busiest["gifts"]:
        cards.append(keepsakes.gift_card(gift))
    var lines: Array[String] = [
        Grammar.format(
            TranslationServer.translate("The cooperative calls you {title} now."),
            {"title": TranslationServer.translate("Master builder")}
        )
    ]
    scene.overlays.show_completion(
        keepsakes.note(content.mission(game.mission_id), 260.0), cards, lines
    )
    for i in range(3):
        await process_frame
    check(
        not scene.overlays.find_children("*", "HandwrittenLabel", true, false).is_empty(),
        "the thank-you note is written by hand"
    )
    book.check_screen(scene.overlays, "the completion of %s" % game.mission_id)
    scene.queue_free()
    await process_frame


func _complete_everything(game: Node) -> void:
    var progress: Progress = game.session.progress
    for id in game.content.mission_order:
        progress.completed_missions.append(id)
        for objective in game.content.mission(id)["optional_objectives"]:
            progress.fulfilled_wishes["%s:%s" % [id, objective["id"]]] = true
    check_equal(
        Recognition.received_gifts(progress, game.content).size(),
        game.content.gifts.size(),
        "every gift is given"
    )


func _show(game: Node, screen: String) -> void:
    var scene: Node = load(game.SCREENS[screen]).instantiate()
    root.add_child(scene)
    for i in range(3):
        await process_frame
    check(scene.is_inside_tree(), "the screen %s runs" % screen)
    book.check_screen(scene, screen, screen != "build_site")
    scene.queue_free()
    await process_frame
