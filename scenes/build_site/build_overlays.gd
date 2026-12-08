class_name BuildOverlays
extends Control
## Show the overlays of the build site: the pause (also when the tracking was
## lost), the review before the submission, and the completion with the
## residents. Each forwards the player's choice as an action. Behind an open
## overlay, the camera picture covers the screen (as in the menus), so that the
## player sees their hand and points with it (the hand cursor).

signal action_requested(action: String)

## The cards of a solved level are handed over one after the other, this many
## seconds apart, each growing in this long.
const POP_DELAY := 0.35
const POP_SECONDS := 0.45

var _panel: PanelContainer
var _camera: CameraView
var _countdown: Label
var _box: VBoxContainer


func build(high_contrast: bool) -> void:
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    theme = Ui.make_theme(high_contrast)
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    _camera = CameraView.new()
    _camera.cover = true
    _camera.picture_alpha = 0.45
    _camera.show_skeleton = false
    _camera.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_child(_camera)
    _box = Ui.vbox(Ui.BUTTON_GAP / 2)
    _panel = Ui.panel(_box)
    _panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    _panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
    _panel.grow_vertical = Control.GROW_DIRECTION_BOTH
    _panel.custom_minimum_size = Vector2(560, 0)
    add_child(_panel)
    hide_all()


func hide_all() -> void:
    _panel.visible = false
    _camera.visible = false
    for child in _box.get_children():
        child.queue_free()


func is_showing() -> bool:
    return _panel.visible


func _open(title: String) -> void:
    for child in _box.get_children():
        _box.remove_child(child)
        child.queue_free()
    _box.add_child(Ui.label(title, 30))
    _panel.visible = true
    _camera.visible = true
    _panel.reset_size()


func _add_button(key: String, action: String) -> Button:
    var button := Ui.button(Texts.of(key), action_requested.emit.bind(action), 420)
    _box.add_child(button)
    return button


## The pause; [param reason_key] explains why (e.g., the tracking was lost).
func show_pause(reason_key: String, body_controls: bool) -> void:
    _open(tr("Paused"))
    if reason_key != "":
        _box.add_child(Ui.label(Texts.of(reason_key), Ui.FONT_SIZE, true))
    # NOTE (mristin):
    # After a lost tracking, the game goes on by itself once the body is back.
    if body_controls and reason_key != "PAUSE_TRACKING_LOST":
        _box.add_child(Ui.label(Texts.of("PAUSE_BODY_RESUME_HINT"), 18, true))
    var resume := _add_button("PAUSE_RESUME", "resume")
    _add_button("PAUSE_SAVE_AND_LEAVE", "leave")
    _add_button("PAUSE_SAVE_AND_QUIT", "quit")
    resume.grab_focus.call_deferred()


## Say that the body controls need a camera.
func show_needs_body(waiting: String, message: String) -> void:
    _open(Texts.of("NEEDS_BODY_TITLE"))
    _box.add_child(Ui.label(Texts.of("NEEDS_" + waiting.to_upper()), Ui.FONT_SIZE, true))
    if message != "":
        _box.add_child(Ui.label(message, 16, true))
    _add_button("PAUSE_SAVE_AND_LEAVE", "leave").grab_focus.call_deferred()


## The review: every objective with its state and hint; complete only if valid.
func show_review(report: MissionEvaluator.Report, revisit: bool) -> void:
    _open(tr("Review"))
    var lines: Array[String] = []
    for result in report.mandatory:
        lines.append(_line(result, false))
    _box.add_child(Ui.label("\n".join(lines), 18, true))
    if not report.optional.is_empty():
        lines.clear()
        for result in report.optional:
            lines.append(_line(result, true))
        _box.add_child(Ui.label(tr("Wishes") + "\n" + "\n".join(lines), 18, true))
    var complete := _add_button("REVIEW_RESUBMIT" if revisit else "REVIEW_COMPLETE", "complete")
    complete.disabled = not report.can_submit()
    if not report.can_submit():
        _box.add_child(
            Ui.label(
                tr("Some needs are still open; you can keep building as long as you like."),
                18,
                true
            )
        )
    var back := _add_button("REVIEW_BACK", "cancel")
    (complete if report.can_submit() else back).grab_focus.call_deferred()


func _line(result: Dictionary, optional: bool) -> String:
    var mark := "✓" if result["satisfied"] else ("○" if optional else "✗")
    var text := "%s %s" % [mark, MissionText.result_line(result)]
    var hint := MissionText.hint(result)
    if hint != "":
        text += " — " + hint
    return text


## The puzzle is solved: the residents hand over their thank-you note and
## every gift they give now, each on its own card, and below them what the book
## says now; then one button to the next level (a push-up goes on, too, and
## after a while the next level starts by itself). With [param reduced_motion],
## the cards are simply there.
func show_completion(
    note: Control,
    gifts: Array[Control] = [],
    recognition: Array[String] = [],
    reduced_motion := false
) -> void:
    _open(tr("Solved!"))
    var cards := Ui.hbox(16)
    cards.alignment = BoxContainer.ALIGNMENT_CENTER
    note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    cards.add_child(note)
    var handed: Array[Control] = [note]
    if not gifts.is_empty():
        # NOTE (mristin):
        # A level may give several gifts at once (the first home gives four):
        # two in a row, beside the note, so that all fit on one screen.
        var shelf := GridContainer.new()
        shelf.columns = mini(gifts.size(), 2)
        shelf.add_theme_constant_override("h_separation", 12)
        shelf.add_theme_constant_override("v_separation", 12)
        shelf.size_flags_vertical = Control.SIZE_SHRINK_CENTER
        for gift in gifts:
            shelf.add_child(gift)
            handed.append(gift)
        cards.add_child(shelf)
    _box.add_child(cards)
    for i in range(handed.size() if not reduced_motion else 0):
        _pop_in(handed[i], POP_DELAY * (i + 1))
    for line in recognition:
        var given := Ui.label("♥ " + line, 18, true)
        given.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        given.add_theme_color_override("font_color", Ui.ACCENT.darkened(0.2))
        _box.add_child(given)
    var button := Ui.button(tr("Hurrah!"), action_requested.emit.bind("next"), 420)
    button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    _box.add_child(button)
    _countdown = Ui.label("", 18)
    _box.add_child(_countdown)
    button.grab_focus.call_deferred()
    _place_at_top()
    # NOTE (mristin):
    # The wrapped texts measure their height only once they know their width:
    # the panel shrinks to them after the first layout.
    _place_at_top.call_deferred()


## Keep the panel at the top (the residents move in below it), as small as
## its content.
func _place_at_top() -> void:
    _panel.reset_size()
    _panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
    _panel.grow_vertical = Control.GROW_DIRECTION_END
    _panel.offset_top = 40


## Hand the [param card] over: it grows from small, a little beyond its size
## and back, after [param delay] seconds.
func _pop_in(card: Control, delay: float) -> void:
    card.resized.connect(_center_pivot.bind(card))
    card.scale = Vector2(0.4, 0.4)
    card.modulate.a = 0.0
    var tween := card.create_tween().set_parallel()
    (
        tween
        . tween_property(card, "scale", Vector2.ONE, POP_SECONDS)
        . set_delay(delay)
        . set_trans(Tween.TRANS_BACK)
        . set_ease(Tween.EASE_OUT)
    )
    tween.tween_property(card, "modulate:a", 1.0, POP_SECONDS / 2.0).set_delay(delay)


func _center_pivot(card: Control) -> void:
    card.pivot_offset = card.size / 2.0


func move_to_centre() -> void:
    _panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)


## Show how many seconds are left before the next level starts by itself.
func set_countdown(seconds: int) -> void:
    if _countdown != null and is_instance_valid(_countdown):
        _countdown.text = Grammar.format(
            tr("The next level starts in {seconds} {seconds|second|seconds}."), {"seconds": seconds}
        )
