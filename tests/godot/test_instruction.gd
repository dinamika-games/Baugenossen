extends "res://tests/godot/godot_test.gd"
## Check the instruction (DESIGN.md, 7, "The instruction"): it plays both
## parts to the end and then finishes; in part 2 the hook follows the body as
## on the build site, takes the bench from the yard and puts it on the site,
## and the worker's hands stay where they rest while it leans and goes down;
## the Skip button and Esc finish it at once; a new game goes to it and then
## to the city map, and the main menu shows it again and comes back.

const GameFixture := preload("res://tests/godot/game_fixture.gd")
const INSTRUCTION := preload("res://scenes/instruction/instruction.tscn")

## The instruction runs this many times faster than real time.
const SPEED := 10.0

## How far a hand may stray while the worker follows the body, in metres.
const TOLERANCE := 0.01


func _run() -> void:
    var fixture := GameFixture.new(self, "instruction")
    await _test_plays_to_the_end()
    await _test_skip()
    await _test_cancel()
    _test_screens()
    for i in range(3):
        await process_frame
    check(fixture.directory != "", "the fixture has its own directory")


func _make(first_part := 1) -> Node:
    var scene: Node = INSTRUCTION.instantiate()
    scene.go_on = false
    scene.first_part = first_part
    return scene


func _test_plays_to_the_end() -> void:
    var scene := _make()
    var state := {"finished": false}
    scene.finished.connect(func() -> void: state["finished"] = true)
    root.add_child(scene)
    Engine.time_scale = SPEED
    var hands := {}
    var strays: Array[String] = []
    var saw_part_2 := false
    var took := false
    var frames := 0
    while not state["finished"] and frames < 60 * 200:
        await process_frame
        frames += 1
        if scene._demo_visible:
            saw_part_2 = true
        if scene._carrying:
            took = true
        if not scene._follow_body:
            hands.clear()
            continue
        for side in ["l", "r"]:
            var hand: Vector3 = scene._worker.hand_position(side)
            if not hands.has(side):
                hands[side] = hand
            elif hand.distance_to(hands[side]) > TOLERANCE:
                strays.append(
                    "%s by %.3f at frame %d" % [side, hand.distance_to(hands[side]), frames]
                )
    Engine.time_scale = 1.0
    check(state["finished"], "the instruction plays to the end (%d frames)" % frames)
    check(saw_part_2, "it shows the crane in part 2")
    check(took, "the hook takes the bench from the yard")
    check(not scene._carrying, "and puts it down")
    check(scene._bench_x > scene._YARD_END, "on the site, beyond the yard (%.2f)" % scene._bench_x)
    check(not scene._paused, "the push-up goes on after the pause")
    check(strays.is_empty(), "the hands stay where they rest: %s" % [strays.slice(0, 3)])
    scene.queue_free()
    await process_frame


func _test_skip() -> void:
    var scene := _make()
    var state := {"finished": 0}
    scene.finished.connect(func() -> void: state["finished"] += 1)
    root.add_child(scene)
    await process_frame
    await process_frame
    check(not scene._skip.disabled, "the Skip button can be pressed")
    scene._skip.pressed.emit()
    await process_frame
    check_equal(state["finished"], 1, "Skip finishes the instruction at once")
    scene._skip.pressed.emit()
    for i in range(30):
        await process_frame
    check_equal(state["finished"], 1, "and only once")
    scene.queue_free()
    await process_frame


func _test_cancel() -> void:
    var scene := _make(2)
    var state := {"finished": false}
    scene.finished.connect(func() -> void: state["finished"] = true)
    root.add_child(scene)
    await process_frame
    var event := InputEventAction.new()
    event.action = "cancel"
    event.pressed = true
    scene._unhandled_input(event)
    check(state["finished"], "Esc finishes the instruction")
    scene.queue_free()
    await process_frame


func _test_screens() -> void:
    var game: Node = root.get_node("Game")
    check(game.SCREENS.has("instruction"), "the instruction is a screen of the game")
    var scene: Node = INSTRUCTION.instantiate()
    check(scene.go_on, "the instruction goes on to the next screen")
    scene.free()

    var menu: Node = load(game.SCREENS["main_menu"]).instantiate()
    root.add_child(menu)
    _press(menu, tr("How to play"))
    check_equal(
        game.after_instruction, "main_menu", "the main menu shows it again, then comes back"
    )
    _press(menu, tr("New game"))
    check_equal(game.after_instruction, "city_map", "a new game shows it, then the city map")
    check(game.session.progress != null, "and the new game has begun")
    menu.free()


func _press(scene: Node, text: String) -> void:
    for node in scene.find_children("*", "BaseButton", true, false):
        if (node as Button).text == text:
            (node as Button).pressed.emit()
            return
    check(false, "the button %s is on the screen" % text)
