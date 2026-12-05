extends "res://tests/godot/godot_test.gd"
## Check the hand cursor: holding still over a button clicks it after the
## dwell, once until the hand leaves; a toggle button toggles; a disabled one
## and one scrolled out of view are not clicked; at the bottom of a list, the
## list scrolls; and it does nothing while switched off (the build site).
## Over a button of the main menu, a construction goes up as the dwell fills
## (the shader itself needs a display: dev/screenshots shows it).

const STEP := 1.0 / 60.0
const HandCursorScript := preload("res://scenes/hand_cursor/hand_cursor.gd")
const GameFixture := preload("res://tests/godot/game_fixture.gd")

var cursor: Node
var clicks := 0


func _run() -> void:
    _test_picture_to_screen()
    cursor = root.get_node("HandCursor")
    var screen := Control.new()
    screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    root.add_child(screen)
    var button := Ui.button("Go", func() -> void: clicks += 1, 200)
    button.position = Vector2(100, 100)
    screen.add_child(button)
    var toggle := CheckBox.new()
    toggle.text = "Toggle"
    toggle.position = Vector2(400, 100)
    toggle.size = Vector2(200, 52)
    screen.add_child(toggle)
    var off := Ui.button("Off", func() -> void: clicks += 100, 200)
    off.position = Vector2(700, 100)
    off.disabled = true
    screen.add_child(off)
    await _frames(3)

    var middle := button.get_global_rect().get_center()
    _point(middle)
    await _seconds(1.0)
    check_equal(clicks, 0, "half the dwell does not click")
    await _seconds(1.2)
    check_equal(clicks, 1, "the whole dwell clicks")
    await _seconds(3.0)
    check_equal(clicks, 1, "holding on clicks only once")
    _point(Vector2(5, 5))
    await _seconds(0.2)
    _point(middle)
    await _seconds(2.2)
    check_equal(clicks, 2, "leaving and coming back clicks again")
    check(
        cursor.button_at(middle + Vector2(0, 20)) == button, "the button is found under the point"
    )

    _point(toggle.get_global_rect().get_center())
    await _seconds(2.2)
    check(toggle.button_pressed, "a toggle button toggles")
    _point(off.get_global_rect().get_center())
    await _seconds(2.2)
    check_equal(clicks, 2, "a disabled button is not clicked")

    var scroll := ScrollContainer.new()
    scroll.position = Vector2(100, 300)
    scroll.size = Vector2(300, 200)
    screen.add_child(scroll)
    var column := Ui.vbox()
    scroll.add_child(column)
    var hidden: Button = null
    for i in range(20):
        hidden = Ui.button("Row %d" % i, func() -> void: clicks += 1000, 260)
        column.add_child(hidden)
    await _frames(3)
    check(cursor.button_at(Vector2(150, 600)) == null, "a button scrolled out of view is not found")
    _point(Vector2(250, 490))
    await _seconds(1.0)
    check(scroll.scroll_vertical > 0, "the list scrolls at its bottom")

    cursor.enabled = false
    _point(middle)
    await _seconds(2.5)
    check_equal(clicks % 1000, 2, "nothing clicks while the cursor is off")
    cursor.enabled = true
    cursor.test_points = [] as Array[Vector2]
    screen.queue_free()
    await _test_build_on_main_menu()


## Hold a hand over a button of the main menu: the construction goes up around
## it as far as the dwell came, and comes down when the hand leaves.
func _test_build_on_main_menu() -> void:
    GameFixture.new(self, "hand_cursor")
    # NOTE (mristin):
    # The game speaks the language of the system; the test looks for the
    # English text of the button.
    TranslationServer.set_locale("en")
    var menu: Node = load("res://scenes/main_menu/main_menu.tscn").instantiate()
    root.add_child(menu)
    await _frames(3)
    var credits: Button = null
    for node in menu.find_children("*", "Button", true, false):
        var button := node as Button
        check(
            (
                button.material is ShaderMaterial
                and (button.material as ShaderMaterial).shader == Ui.BUTTON_FACE
            ),
            "the button %s is dressed" % button.text
        )
        if button.text == "Credits":
            credits = button
    check(credits != null, "the main menu has the credits")
    var build: ColorRect = cursor._build
    check(not build.visible, "nothing is built without a hand")
    _point(credits.get_global_rect().get_center())
    await _seconds(1.0)
    check(build.visible, "a hand on the button builds")
    var material := build.material as ShaderMaterial
    check(material.shader == HandCursorScript.DWELL_BUILD, "with the construction shader")
    var progress: float = material.get_shader_parameter("progress")
    check(absf(progress - 0.5) < 0.05, "half built after half the dwell (%.2f)" % progress)
    var around := credits.get_global_rect().grow(HandCursorScript.BUILD_MARGIN)
    check(build.get_global_rect().is_equal_approx(around), "around the button, with room")
    check(
        (material.get_shader_parameter("size") as Vector2).is_equal_approx(around.size),
        "the shader knows its size"
    )
    await _seconds(0.5)
    var later: float = material.get_shader_parameter("progress")
    check(later > progress, "the construction grows (%.2f)" % later)
    _point(Vector2(5, 5))
    await _frames(2)
    check(not build.visible, "it comes down when the hand leaves")
    cursor.test_points = [] as Array[Vector2]
    menu.queue_free()
    await _frames(1)


func _point(at: Vector2) -> void:
    cursor.test_points = [at] as Array[Vector2]


func _seconds(seconds: float) -> void:
    await _frames(int(seconds / STEP))


func _frames(count: int) -> void:
    for i in range(count):
        await process_frame


func _test_picture_to_screen() -> void:
    var screen := Vector2(1280, 720)
    var picture := Vector2(640, 480)
    var middle := HandCursorScript.picture_to_screen(Vector2(0.5, 0.5), picture, screen)
    check(middle.distance_to(screen / 2.0) < 0.01, "the middle of the picture is the middle")
    var corner := HandCursorScript.picture_to_screen(Vector2(0.0, 0.5), picture, screen)
    check(absf(corner.x) < 0.01, "the left edge of the picture is the left edge (it covers)")
    var top := HandCursorScript.picture_to_screen(Vector2(0.5, 0.0), picture, screen)
    check(top.y < 0.0, "the top of a 4:3 picture is above the 16:9 screen (cropped)")
