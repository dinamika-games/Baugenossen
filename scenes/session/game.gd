extends Node
## Hold the game for all the screens: the session (the progress and the
## sites), the mission being built, the pose provider, and the change of
## screens.
##
## The camera starts with the game (it takes a few seconds), except headless
## (the tests). Start with `-- --saves=user://other_saves` to keep the saves
## elsewhere (e.g., in the tests), `-- --no-camera` to forbid the camera, and
## `-- --synthetic-pose` to try the plumbing with a made-up body that stands
## still.

## The second press of Esc within this many seconds quits the game.
const QUIT_WINDOW := 2.0

const SCREENS := {
    "main_menu": "res://scenes/main_menu/main_menu.tscn",
    "city_map": "res://scenes/city_map/city_map.tscn",
    "build_site": "res://scenes/build_site/build_site.tscn",
    "credits": "res://scenes/main_menu/credits.tscn",
    "language_choice": "res://scenes/main_menu/language_choice.tscn",
    "book": "res://scenes/book/book.tscn",
    "office": "res://scenes/office/office.tscn",
    "instruction": "res://scenes/instruction/instruction.tscn",
}

var content: ContentDb
var session: GameSession
var mission_id := ""
## The screen the instruction goes on to (see [method show_instruction]).
var after_instruction := "city_map"
var pose_provider: PoseProvider = null

var _quit_left := 0.0
var _quit_dialog: Control


func _ready() -> void:
    InputActions.ensure_registered()
    content = ContentDb.get_default()
    var saves := "user://saves"
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--saves="):
            saves = arg.trim_prefix("--saves=")
    session = GameSession.new(content, SaveRepository.new(saves))
    if "--synthetic-pose" in OS.get_cmdline_user_args():
        pose_provider = SyntheticPoseProvider.new()
    else:
        pose_provider = VisionPoseProvider.new(get_node_or_null("/root/Vision"))
    ensure_pose.call_deferred()
    _build_quit_dialog()
    _ask_language.call_deferred()


## At the very first start, the game begins with the choice of the language.
## Only when the game starts with the main menu: the tests start no scene.
func _ask_language() -> void:
    var scene := get_tree().current_scene
    if scene == null or scene.scene_file_path != SCREENS["main_menu"]:
        return
    var languages := get_node_or_null("/root/Languages")
    if languages != null and not languages.has_choice():
        go("language_choice")


## The dialogue of the first Esc: the screen dims, and a board in the middle
## asks to press Esc again to quit. It does not take the mouse or the hands.
func _build_quit_dialog() -> void:
    var layer := CanvasLayer.new()
    layer.layer = 99
    add_child(layer)
    _quit_dialog = Control.new()
    _quit_dialog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _quit_dialog.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _quit_dialog.theme = Ui.make_theme(bool(get_node("/root/Settings").get_value("high_contrast")))
    _quit_dialog.visible = false
    layer.add_child(_quit_dialog)
    var dim := ColorRect.new()
    dim.color = Color(0, 0, 0, 0.45)
    dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
    dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _quit_dialog.add_child(dim)
    var box := Ui.vbox(Ui.BUTTON_GAP / 2)
    box.alignment = BoxContainer.ALIGNMENT_CENTER
    var title := Ui.label(tr("Quit the game?"), 30)
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    box.add_child(title)
    var hint := Ui.label(tr("Press Esc again to quit."), Ui.FONT_SIZE + 4)
    hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    box.add_child(hint)
    var panel := Ui.panel(box)
    panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    panel.custom_minimum_size = Vector2(560, 180)
    panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
    panel.grow_vertical = Control.GROW_DIRECTION_BOTH
    _quit_dialog.add_child(panel)


func _process(delta: float) -> void:
    if _quit_left > 0.0:
        _quit_left -= delta
        _quit_dialog.visible = _quit_left > 0.0


## Quit on the second press of Esc, so that a stray key does not end the game:
## the first press shows the dialogue (and does what Esc does on the screen),
## which goes away after [constant QUIT_WINDOW] seconds.
func _input(event: InputEvent) -> void:
    if not (event is InputEventKey and event.pressed and not event.echo):
        return
    if event.physical_keycode != KEY_ESCAPE:
        return
    if _quit_left > 0.0:
        get_viewport().set_input_as_handled()
        quit()
        return
    _quit_left = QUIT_WINDOW
    _quit_dialog.visible = true


func _notification(what: int) -> void:
    if what == NOTIFICATION_WM_CLOSE_REQUEST and session != null:
        if session.progress != null and session.dirty:
            session.save()


func go(screen: String) -> void:
    get_tree().change_scene_to_file.call_deferred(SCREENS[screen])


## Show the instruction (how to do a push-up and how it moves the crane),
## then go on to the screen.
func show_instruction(then: String) -> void:
    after_instruction = then
    go("instruction")


## Start the camera, unless it is forbidden or nobody can see the game.
func ensure_pose() -> void:
    var settings: Node = get_node("/root/Settings")
    pose_provider.mirrored = bool(settings.get_value("camera_mirror"))
    if DisplayServer.get_name() == "headless" and pose_provider is VisionPoseProvider:
        return
    if pose_provider.status() == "off":
        pose_provider.start()


## Whether the body can move the hook: the pose comes.
func body_ready() -> bool:
    return pose_provider.status() == "running"


func quit() -> void:
    if session.progress != null and session.dirty:
        session.save()
    var vision := get_node_or_null("/root/Vision")
    if vision != null:
        vision.service.Shutdown()
    get_tree().quit()
