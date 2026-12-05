extends Node3D
## Show the player how to do a push-up properly and how it moves the crane
## (DESIGN.md, 7, "The instruction"), as in Bird Dog.
##
## Part 1 shows the push-up with a 3D worker on the building site, from the
## side, with the common mistakes; part 2 shows the worker from the front, as
## the camera sees the player, beside the crane, whose hook follows the body
## as on the build site: a lean moves it sideways, a push-up lowers it, it
## takes a part and puts it down, and getting up pauses.
##
## A new game plays it once before the city map, and the main menu plays it
## again ("How to play"); it goes on to the screen the game says (see
## Game.show_instruction). The Skip button (the hand cursor, the mouse, Space
## or Enter) and Esc go on at once.

signal finished

const _COLOR_GOOD := Color(0.25, 0.75, 0.35)
const _COLOR_BAD := Color(0.88, 0.22, 0.15)
const _COLOR_DOT := Color(1.0, 0.85, 0.1)

## The hook moves this far across the demo in a second at a full lean, and the
## lean must pass this dead zone first (as on the build site, DESIGN.md, 3.3).
const _HOOK_SPEED := 0.2
const _DEAD_ZONE := 0.15

## The hook reaches the ground at this depth of the push-up (DESIGN.md, 3.3:
## the player need not go all the way down every time).
const _GROUND_DEPTH := 0.8

## Where the bench waits in the yard, across the demo (0 to 1), and where the
## yard ends; the hook takes the bench this close to its middle (half its
## width).
const _BENCH_IN_YARD := 0.14
const _YARD_END := 0.28
const _BENCH_HALF_WIDTH := 0.08

## How far the worker leans in part 2 (the full lean of PushUpPoses is 1).
const _LEAN := 0.7

## Whether to go on to the next screen at the end (not in the tests).
@export var go_on := true

## Start with this part (1 or 2), e.g., to look at the second part alone.
@export_range(1, 2) var first_part := 1

var _skipped := false
var _done := false
var _reduced_motion := false

var _worker: Worker3D
var _camera: Camera3D
var _camera_pivot: Node3D
var _camera_tween: Tween = null
var _board: MeshInstance3D

var _overlay: Control
var _title: Label
var _caption: Label
var _skip: Button

## "good", "bad" or "" for the big tick or cross.
var _mark := ""

## The push-up of part 2, which the worker and the hook follow on every frame
## while [member _follow_body] is set (see [method _body_to]).
var _follow_body := false
var _depth := 0.0
var _lean := 0.0
var _on_knees := false

## The demo of the crane in part 2: the hook (across 0 to 1, and how low, 0 to
## 1), the bench (across, and whether the hook carries it) and the pause.
var _demo_visible := false
var _hook_x := 0.5
var _hook_low := 0.0
var _bench_x := _BENCH_IN_YARD
var _carrying := false
## Whether the hook is down on the ground; it takes or puts down only once
## each time it comes down, as on the build site.
var _hook_down := false
var _paused := false
var _dot_visible := false

@onready var _game: Node = get_node_or_null("/root/Game")
@onready var _settings: Node = get_node_or_null("/root/Settings")


func _ready() -> void:
    if _settings != null:
        _reduced_motion = bool(_settings.get_value("reduced_motion"))
    _build_world()
    _build_ui()
    _run()


func _unhandled_input(event: InputEvent) -> void:
    if event.is_action_pressed("cancel"):
        get_viewport().set_input_as_handled()
        _on_skip()


func _on_skip() -> void:
    _skipped = true
    _finish()


# region The timeline


func _run() -> void:
    if first_part <= 1:
        await _part_1()
    if not _skipped:
        await _part_2()
    _finish()


## Go on to the next screen, once.
func _finish() -> void:
    if _done:
        return
    _done = true
    finished.emit()
    if go_on and _game != null:
        _game.go(_game.after_instruction)


## Wait, but stop waiting as soon as the player skips or the screen goes.
func _wait(seconds: float) -> void:
    var elapsed := 0.0
    while elapsed < seconds and not _skipped and is_inside_tree():
        await get_tree().process_frame
        elapsed += get_process_delta_time()


## Show a caption (already translated) and a mark, and wait long enough to
## read it.
func _say(text: String, seconds: float, mark := "") -> void:
    _caption.text = text
    _mark = mark
    await _wait(seconds)


func _part_1() -> void:
    _title.text = tr("1/2: A push-up, done right")
    _worker.set_pose(PushUpPoses.standing())
    _orbit_to(120.0, 1.2, 3.2, 0.0)

    await _say(tr("Hello, builder! Let's learn the push-up."), 3.0)
    _worker.pose_to(PushUpPoses.kneeling(), 1.4)
    _orbit_to(90.0, 0.8, 2.6, 2.5)
    await _wait(1.5)
    _worker.pose_to(PushUpPoses.push_up(0.0, 0.0, true), 1.4)
    await _say(tr("Kneel and put your hands on the floor, a bit wider than your shoulders."), 4.5)
    await _say(tr("On your knees, it is easier."), 3.0)
    _worker.pose_to(PushUpPoses.push_up(), 1.4)
    await _say(tr("On your toes, it is harder. Both are good."), 3.5)

    _board.visible = true
    await _say(tr("Keep your body straight, like a plank."), 3.5, "good")
    _board.visible = false
    _orbit_to(60.0, 0.7, 2.4, 2.0)
    await _say(tr("Look at the floor, a little ahead of your hands."), 3.5)

    _orbit_to(90.0, 0.6, 2.6, 1.5)
    _worker.pose_to(PushUpPoses.push_up(1.0), 2.2)
    await _say(tr("Bend your elbows slowly, down towards the floor..."), 2.8)
    _worker.pose_to(PushUpPoses.push_up(0.0), 2.0)
    await _say(tr("...and push yourself back up."), 2.8)

    await _mistake(
        PushUpPoses.push_up(0.0, 0.0, false, 14.0),
        tr("Don't let your hips sag..."),
        tr("...keep your body straight."),
        true
    )
    await _mistake(
        PushUpPoses.push_up(0.0, 0.0, false, -22.0),
        tr("Don't stick your bottom up..."),
        tr("...keep it in line with your back."),
        true
    )
    await _mistake(
        PushUpPoses.push_up(0.0, 0.0, false, 0.0, PushUpPoses.DROPPED_HEAD),
        tr("Don't let your head hang..."),
        tr("...look a little ahead of your hands."),
        false
    )
    await _jerky_mistake()
    _mark = ""
    _worker.pose_to(PushUpPoses.kneeling(), 1.4)
    _orbit_to(120.0, 1.0, 3.0, 1.5)
    await _say(tr("Rest whenever you like. Go slowly, and do as many as feel good."), 4.0)


## Show a mistake with a red cross, then the right way with a green tick.
func _mistake(wrong: Dictionary, wrong_text: String, right_text: String, board: bool) -> void:
    if _skipped:
        return
    _orbit_to(90.0, 0.6, 2.6, 1.0)
    _worker.pose_to(wrong, 1.2)
    _board.visible = board
    await _say(wrong_text, 3.0, "bad")
    _worker.pose_to(PushUpPoses.push_up(), 1.2)
    await _say(right_text, 2.6, "good")
    _board.visible = false


func _jerky_mistake() -> void:
    if _skipped:
        return
    _caption.text = tr("Not fast and jerky...")
    _mark = "bad"
    for i in range(4):
        _worker.pose_to(PushUpPoses.push_up(0.85), 0.2, Tween.TRANS_LINEAR)
        await _wait(0.25)
        _worker.pose_to(PushUpPoses.push_up(0.0), 0.2, Tween.TRANS_LINEAR)
        await _wait(0.25)
    _caption.text = tr("...but slowly and calmly.")
    _mark = "good"
    for i in range(2):
        _worker.pose_to(PushUpPoses.push_up(1.0), 2.0)
        await _wait(2.2)
        _worker.pose_to(PushUpPoses.push_up(0.0), 2.0)
        await _wait(2.2)


func _part_2() -> void:
    _title.text = tr("2/2: How you move the crane")
    _mark = ""
    _board.visible = false
    _on_knees = false
    _depth = 0.0
    _lean = 0.0
    _worker.set_pose(PushUpPoses.push_up())
    _follow_body = true
    _demo_visible = true
    _dot_visible = true
    _hook_x = 0.5
    _hook_low = 0.0
    _bench_x = _BENCH_IN_YARD
    _carrying = false
    _hook_down = false
    _paused = false
    # NOTE (mristin):
    # The camera stands in front of the player, a bit to the side (DESIGN.md,
    # 3.3); the worker stands on the left of the screen, the crane on the right.
    _camera_pivot.position = Vector3(0, 0.3, -0.15)
    _orbit_to(205.0, 0.75, 3.1, 0.0)
    _camera.h_offset = 0.75

    await _say(tr("This is you, as the camera sees you."), 3.5)
    await _say(tr("The yellow dot sits between your shoulders."), 3.0)

    _body_to(0.0, _screen_lean(-_LEAN), 1.0)
    await _say(tr("Lean to the left, and the hook goes left."), 2.6)
    _body_to(0.0, 0.0, 0.8)
    await _say(tr("Hold still in the middle, and the hook stops."), 2.6)
    _body_to(0.0, _screen_lean(_LEAN), 1.0)
    await _say(tr("Lean to the right, and the hook goes right."), 2.6)
    _body_to(0.0, 0.0, 0.8)
    await _wait(1.0)

    _caption.text = tr("Lean until the hook is above the bench in the yard.")
    await _lean_until(_BENCH_IN_YARD)
    await _wait(0.6)
    _body_to(1.0, 0.0, 2.4)
    await _say(tr("Go down, and the hook goes down: it takes what it touches."), 3.2)
    _body_to(0.0, 0.0, 2.0)
    await _say(tr("Push up, and the hook lifts it."), 2.6)

    _caption.text = tr("Lean to carry it over the site...")
    await _lean_until(0.68)
    _body_to(1.0, 0.0, 2.4)
    await _say(tr("...and go down to put it where you like."), 3.0)
    _body_to(0.0, 0.0, 2.0)
    await _wait(2.0)

    _follow_body = false
    _dot_visible = false
    _paused = true
    _worker.pose_to(PushUpPoses.kneeling(), 1.4)
    await _wait(1.4)
    _worker.pose_to(PushUpPoses.standing(), 1.4)
    await _say(tr("Need a break? Just get up: the game waits."), 3.5)
    _worker.pose_to(PushUpPoses.kneeling(), 1.4)
    await _wait(1.4)
    _worker.pose_to(PushUpPoses.push_up(), 1.4)
    await _wait(1.5)
    _dot_visible = true
    _depth = 0.0
    _lean = 0.0
    _follow_body = true
    _paused = false
    await _say(tr("Back on your hands, and the game goes on by itself."), 3.0)


## The lean of the worker which moves its shoulders to this side of the
## screen (-1 left, 1 right): the camera looks at the worker from the front,
## so its right side (+X) is on the left of the screen, as in a mirror.
static func _screen_lean(screen_side: float) -> float:
    return -screen_side


## The lean as the player sees it on the screen (-1 left, 1 right).
func _lean_on_screen() -> float:
    return -_lean


## Move the push-up of part 2 smoothly to the depth and the lean.
func _body_to(depth: float, lean: float, seconds: float) -> void:
    var tween := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
    tween.tween_property(self, "_depth", depth, seconds)
    tween.tween_property(self, "_lean", lean, seconds)


## Lean towards the place across the demo until the hook is above it, then
## come back to the middle.
func _lean_until(target: float) -> void:
    var side := signf(target - _hook_x)
    if side == 0.0:
        return
    _body_to(0.0, _screen_lean(side * _LEAN), 0.8)
    var waited := 0.0
    # NOTE (mristin):
    # The hook goes on a little while the worker comes back to the middle, so
    # we come back a bit before the place.
    while (
        signf(target - side * 0.03 - _hook_x) == side
        and waited < 8.0
        and not _skipped
        and is_inside_tree()
    ):
        await get_tree().process_frame
        waited += get_process_delta_time()
    _body_to(0.0, 0.0, 0.3)
    await _wait(0.35)


# endregion

# region The world


func _process(delta: float) -> void:
    _camera.look_at(_camera_pivot.global_position)
    if _follow_body:
        _worker.set_pose(PushUpPoses.push_up(_depth, _lean, _on_knees))
    if _demo_visible:
        _update_demo(delta)
    _overlay.queue_redraw()


func _orbit_to(angle: float, height: float, radius: float, seconds: float) -> void:
    if _camera_tween != null and _camera_tween.is_valid():
        _camera_tween.kill()
    var target := Vector3(0, height, radius)
    if seconds <= 0.0 or _reduced_motion:
        _camera_pivot.rotation_degrees.y = angle
        _camera.position = target
        return
    _camera_tween = create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
    _camera_tween.tween_property(_camera_pivot, "rotation_degrees:y", angle, seconds)
    _camera_tween.tween_property(_camera, "position", target, seconds)


func _build_world() -> void:
    SiteWorld.build(self)

    _camera_pivot = Node3D.new()
    _camera_pivot.position = Vector3(0, 0.35, 0.25)
    add_child(_camera_pivot)
    _camera = Camera3D.new()
    _camera.fov = 50.0
    _camera_pivot.add_child(_camera)
    _camera.make_current()

    _worker = Worker3D.new()
    add_child(_worker)

    # A see-through plank along the back shows how straight the body should
    # be. It hangs on the spine, whose +Y runs along the back towards the head,
    # and whose +Z points up in a push-up; it reaches back over the legs.
    var board_mesh := BoxMesh.new()
    var length := Worker3D.TORSO + Worker3D.THIGH + Worker3D.SHIN + 0.1
    board_mesh.size = Vector3(0.36, length, 0.02)
    var board_material := StandardMaterial3D.new()
    board_material.albedo_color = Color(_COLOR_GOOD, 0.45)
    board_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    _board = MeshInstance3D.new()
    _board.mesh = board_mesh
    _board.material_override = board_material
    _board.position = Vector3(0, Worker3D.TORSO - length / 2.0, 0.2)
    _board.visible = false
    _worker.joints["spine"].add_child(_board)


# endregion

# region The overlay


func _build_ui() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    var high_contrast := _settings != null and bool(_settings.get_value("high_contrast"))

    _overlay = Control.new()
    _overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _overlay.theme = Ui.make_theme(high_contrast)
    _overlay.draw.connect(_draw_overlay)
    layer.add_child(_overlay)

    _title = _label(30)
    _title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
    _title.offset_left = 32
    _title.offset_top = 24
    _title.offset_right = -300
    _overlay.add_child(_title)

    _caption = _label(32)
    _caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
    _caption.offset_left = 40
    _caption.offset_right = -40
    _caption.offset_top = -130
    _caption.offset_bottom = -20
    _caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    _caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _overlay.add_child(_caption)

    # TRANSLATORS: a button, at most 20 characters
    _skip = Ui.button(tr("Skip"), _on_skip, 200)
    _skip.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
    _skip.offset_left = -232
    _skip.offset_right = -32
    _skip.offset_top = 24
    _skip.offset_bottom = 24 + Ui.BUTTON_HEIGHT
    _overlay.add_child(_skip)
    # NOTE (mristin):
    # The shader of the buttons (button_face.gdshader) draws them black over
    # the 3D world, so this one keeps the plain board of the theme.
    _skip.material = null
    _skip.grab_focus.call_deferred()


func _label(size: int) -> Label:
    var label := Label.new()
    label.add_theme_font_size_override("font_size", size)
    label.add_theme_color_override("font_color", Color.WHITE)
    label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
    label.add_theme_constant_override("outline_size", maxi(6, int(size / 4.0)))
    return label


func _draw_overlay() -> void:
    var size := _overlay.size
    if _caption.text != "":
        _overlay.draw_rect(Rect2(0, size.y - 140, size.x, 140), Color(0, 0, 0, 0.35))

    var demo := Rect2(size.x * 0.5, 100, size.x * 0.5 - 40, size.y - 260)
    if _demo_visible:
        _draw_demo(demo)
    if _dot_visible:
        _draw_dot()

    if _mark != "":
        var at := Vector2(size.x - 110, 190)
        if _demo_visible:
            at = Vector2(demo.position.x - 80, 190)
        _draw_mark(at, 56.0, _mark == "good")


## The yellow dot between the shoulders, as on the build site's camera inset,
## with an arrow while the worker leans.
func _draw_dot() -> void:
    var middle := _worker.shoulders_middle()
    if _camera.is_position_behind(middle):
        return
    var at := _camera.unproject_position(middle)
    _overlay.draw_circle(at, 13.0, Color(0, 0, 0, 0.6))
    _overlay.draw_circle(at, 10.0, _COLOR_DOT)
    var lean := _lean_on_screen()
    if absf(lean) > 0.3:
        var direction := Vector2(signf(lean), 0)
        var start := at + direction * 24.0
        var tip := start + direction * 50.0 * absf(lean)
        _overlay.draw_line(start, tip, _COLOR_DOT, 6.0, true)
        _overlay.draw_colored_polygon(
            PackedVector2Array(
                [tip + direction * 14.0, tip + Vector2(0, -10), tip + Vector2(0, 10)]
            ),
            _COLOR_DOT
        )


func _draw_mark(center: Vector2, radius: float, good: bool) -> void:
    var icon := Sprites.sprite("icon_check" if good else "icon_cross")
    _overlay.draw_circle(center, radius, Color.WHITE)
    var color := _COLOR_GOOD if good else _COLOR_BAD
    _overlay.draw_arc(center, radius, 0, TAU, 64, color, 7.0, true)
    if icon != null:
        var extent := Vector2.ONE * radius * 1.3
        _overlay.draw_texture_rect(icon, Rect2(center - extent / 2.0, extent), false)
        return
    var width := radius * 0.2
    if good:
        var tick := PackedVector2Array(
            [
                center + Vector2(-0.45, 0.02) * radius,
                center + Vector2(-0.12, 0.35) * radius,
                center + Vector2(0.48, -0.35) * radius,
            ]
        )
        _overlay.draw_polyline(tick, color, width, true)
    else:
        var d := radius * 0.4
        _overlay.draw_line(center + Vector2(-d, -d), center + Vector2(d, d), color, width, true)
        _overlay.draw_line(center + Vector2(d, -d), center + Vector2(-d, d), color, width, true)


## Move the hook as the body moves it on the build site, and let it take the
## bench and put it down.
func _update_demo(delta: float) -> void:
    if _paused:
        return
    var lean := _lean_on_screen()
    var speed := signf(lean) * maxf(0.0, (absf(lean) - _DEAD_ZONE) / (1.0 - _DEAD_ZONE))
    _hook_x = clampf(_hook_x + speed * _HOOK_SPEED * delta, 0.05, 0.95)
    _hook_low = clampf(_depth / _GROUND_DEPTH, 0.0, 1.0)
    if _hook_low < 0.9:
        _hook_down = false
    if _hook_low < 0.98 or _hook_down:
        return
    _hook_down = true
    if not _carrying and absf(_hook_x - _bench_x) < _BENCH_HALF_WIDTH:
        _carrying = true
    elif _carrying and _hook_x > _YARD_END:
        _carrying = false
        _bench_x = _hook_x


func _draw_demo(rect: Rect2) -> void:
    var frame := Color(0.35, 0.24, 0.14)
    _overlay.draw_rect(rect.grow(8), frame)
    var sky := Sprites.sprite("backdrop_sky")
    if sky != null:
        _overlay.draw_texture_rect(sky, rect, false)
    else:
        _overlay.draw_rect(rect, Color(0.62, 0.8, 0.95))
    var hills := Sprites.sprite("backdrop_hills")
    var ground_y := rect.end.y - rect.size.y * 0.16
    if hills != null:
        var height := rect.size.x * hills.get_height() / float(hills.get_width())
        _overlay.draw_texture_rect(
            hills, Rect2(rect.position.x, ground_y - height, rect.size.x, height), false
        )
    _overlay.draw_rect(
        Rect2(rect.position.x, ground_y, rect.size.x, rect.end.y - ground_y), Color(0.5, 0.36, 0.22)
    )
    _overlay.draw_rect(Rect2(rect.position.x, ground_y, rect.size.x, 8), Color(0.42, 0.6, 0.3))
    # The yard, a little darker, on the left.
    _overlay.draw_rect(
        Rect2(rect.position.x, ground_y, rect.size.x * _YARD_END, rect.end.y - ground_y),
        Color(0, 0, 0, 0.18)
    )

    var bench := Sprites.part("bench_basic")
    var bench_size := Vector2(rect.size.x * 0.16, rect.size.x * 0.16 * 2.0 / 3.0)
    if bench != null:
        bench_size.y = bench_size.x * bench.get_height() / float(bench.get_width())

    var top := rect.position.y + 46.0
    var hook_x := rect.position.x + rect.size.x * _hook_x
    var hook_y := lerpf(top + 50.0, ground_y - bench_size.y - 4.0, _hook_low)

    # The jib across the top, the trolley on it, the rope down to the hook.
    var jib := Sprites.sprite("crane_jib_segment")
    var jib_height := 28.0
    if jib != null:
        var x := rect.position.x
        while x < rect.end.x:
            var width := minf(jib.get_width() * jib_height / jib.get_height(), rect.end.x - x)
            _overlay.draw_texture_rect_region(
                jib,
                Rect2(x, top - jib_height, width, jib_height),
                Rect2(0, 0, width * jib.get_height() / jib_height, jib.get_height())
            )
            x += width
    else:
        _overlay.draw_rect(
            Rect2(rect.position.x, top - jib_height, rect.size.x, jib_height), SiteWorld.CRANE
        )
    _overlay.draw_line(Vector2(hook_x, top), Vector2(hook_x, hook_y), Color(0.15, 0.15, 0.15), 3.0)
    var trolley := Sprites.sprite("crane_trolley")
    if trolley != null:
        var extent := Vector2(trolley.get_width(), trolley.get_height()) * 1.5
        _overlay.draw_texture_rect(
            trolley, Rect2(Vector2(hook_x - extent.x / 2.0, top - 6.0), extent), false
        )
    var hook := Sprites.sprite("crane_hook")
    var hook_extent := Vector2(24, 42)
    if hook != null:
        hook_extent = Vector2(hook.get_width(), hook.get_height()) * 0.75
        _overlay.draw_texture_rect(
            hook,
            Rect2(Vector2(hook_x - hook_extent.x / 2.0, hook_y - hook_extent.y), hook_extent),
            false
        )
    else:
        _overlay.draw_rect(Rect2(hook_x - 8, hook_y - 20, 16, 20), Color(0.3, 0.3, 0.3))

    var bench_at := Vector2(rect.position.x + rect.size.x * _bench_x, ground_y - bench_size.y)
    if _carrying:
        bench_at = Vector2(hook_x, hook_y + 2.0)
    var bench_rect := Rect2(bench_at - Vector2(bench_size.x / 2.0, 0), bench_size)
    if bench != null:
        _overlay.draw_texture_rect(bench, bench_rect, false)
    else:
        _overlay.draw_rect(bench_rect, Color(0.6, 0.4, 0.2))

    if _paused:
        _overlay.draw_rect(rect, Color(0, 0, 0, 0.35))
        var pause := Sprites.sprite("icon_pause")
        var extent := Vector2(96, 96)
        if pause != null:
            _overlay.draw_texture_rect(
                pause, Rect2(rect.get_center() - extent / 2.0, extent), false
            )
        else:
            _overlay.draw_rect(
                Rect2(rect.get_center() - Vector2(30, 40), Vector2(20, 80)), Color.WHITE
            )
            _overlay.draw_rect(
                Rect2(rect.get_center() + Vector2(10, -40), Vector2(20, 80)), Color.WHITE
            )

# endregion
