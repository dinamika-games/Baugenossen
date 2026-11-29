extends "res://tests/godot/godot_test.gd"
## Check the input plumbing (DESIGN.md, 3.1, 3.2 and 3.4): the dispatcher
## accepts in each state exactly the commands of its table, makes every state
## transition (pause and resume back to where the player was, the catalogue,
## the gestures, the review), passes at most one confirm per tick and tells
## the screens about each change once; the dwell selection; the keys of the
## game; and the rate and the fields of the pose log.

const ALL_COMMANDS := [
    "move_hook",
    "select_part",
    "next_block",
    "previous_block",
    "select_slot",
    "confirm",
    "cancel",
    "open_catalogue",
    "toggle_remove",
    "undo",
    "redo",
    "pause",
    "resume",
    "pan_camera",
    "zoom_camera",
    "submit_mission",
    "mirror_part",
    "colour_variant",
    "move_part",
]
const STATES := [
    InputDispatcher.CALIBRATION,
    InputDispatcher.BUILD,
    InputDispatcher.CATALOGUE,
    InputDispatcher.GESTURE_PENDING,
    InputDispatcher.PAUSED,
    InputDispatcher.REVIEW,
    InputDispatcher.COMPLETE,
]

var commands: Array[String] = []
var changes: Array[String] = []


func _run() -> void:
    _test_accepted()
    _test_pause_and_resume()
    _test_catalogue()
    _test_gestures()
    _test_review_and_cancel()
    _test_one_confirm_per_tick()
    _test_signals()
    _test_dwell()
    _test_input_actions()
    _test_pose_log()


func _on_command(action: String, _argument: Variant) -> void:
    commands.append(action)


func _on_state_changed(state: String) -> void:
    changes.append(state)


func _dispatcher(state := InputDispatcher.BUILD) -> InputDispatcher:
    var dispatcher := InputDispatcher.new()
    dispatcher.set_state(state)
    commands.clear()
    changes.clear()
    dispatcher.command.connect(_on_command)
    dispatcher.state_changed.connect(_on_state_changed)
    return dispatcher


func _test_accepted() -> void:
    check_equal(
        InputDispatcher.new().state, InputDispatcher.BUILD, "the dispatcher starts building"
    )
    for state in STATES:
        check(InputDispatcher.ACCEPTED.has(state), "%s has its commands" % state)
        for action in ALL_COMMANDS:
            var dispatcher := _dispatcher(state)
            var expected: bool = action in InputDispatcher.ACCEPTED[state]
            check_equal(dispatcher.accepts(action), expected, "%s accepts %s" % [state, action])
            dispatcher.tick()
            check_equal(
                dispatcher.dispatch(action, null), expected, "%s dispatches %s" % [state, action]
            )
            check_equal(
                commands.size(), 1 if expected else 0, "%s passes %s on or not" % [state, action]
            )
    var moves := 0
    for state in STATES:
        if "move_hook" in InputDispatcher.ACCEPTED[state]:
            moves += 1
        if "confirm" in InputDispatcher.ACCEPTED[state]:
            check_equal(state, InputDispatcher.BUILD, "only building places")
    check_equal(moves, 1, "only one state moves the hook")
    check("move_hook" in InputDispatcher.ACCEPTED[InputDispatcher.BUILD], "building moves it")
    check_equal(InputDispatcher.ACCEPTED[InputDispatcher.COMPLETE], [], "a solved level takes none")
    check_equal(
        InputDispatcher.ACCEPTED[InputDispatcher.PAUSED], ["resume"], "the pause only resumes"
    )
    check(not _dispatcher().dispatch("juggle"), "an unknown command is refused")


func _test_pause_and_resume() -> void:
    for state in [
        InputDispatcher.BUILD,
        InputDispatcher.CATALOGUE,
        InputDispatcher.REVIEW,
        InputDispatcher.CALIBRATION,
    ]:
        var dispatcher := _dispatcher(state)
        check(dispatcher.dispatch("pause"), "%s can pause" % state)
        check_equal(dispatcher.state, InputDispatcher.PAUSED, "%s pauses" % state)
        check(not dispatcher.dispatch("pause"), "pausing twice is refused")
        check(dispatcher.dispatch("resume"), "the pause resumes")
        check_equal(dispatcher.state, state, "back to %s" % state)
        if state != InputDispatcher.REVIEW:
            check(
                not dispatcher.dispatch("resume"),
                "resuming without a pause is refused (%s)" % state
            )
    var pending := _dispatcher()
    pending.begin_gesture()
    pending.dispatch("pause")
    check_equal(pending.state, InputDispatcher.PAUSED, "a pending gesture pauses")
    pending.dispatch("resume")
    check_equal(pending.state, InputDispatcher.BUILD, "and is dropped: the player builds again")
    # NOTE (mristin):
    # An older pause is forgotten: after a pause in the catalogue and a
    # review, resuming the review builds again (it went to the catalogue).
    var older := _dispatcher(InputDispatcher.CATALOGUE)
    older.dispatch("pause")
    older.dispatch("resume")
    older.dispatch("cancel")
    older.set_state(InputDispatcher.REVIEW)
    older.dispatch("resume")
    check_equal(older.state, InputDispatcher.BUILD, "resuming a review builds, after any pause")
    var complete := _dispatcher(InputDispatcher.COMPLETE)
    check(not complete.dispatch("pause"), "a solved level does not pause by a command")
    check_equal(complete.state, InputDispatcher.COMPLETE, "and stays solved")


func _test_catalogue() -> void:
    var dispatcher := _dispatcher()
    dispatcher.dispatch("open_catalogue")
    check_equal(dispatcher.state, InputDispatcher.CATALOGUE, "the catalogue opens")
    dispatcher.dispatch("open_catalogue")
    check_equal(dispatcher.state, InputDispatcher.BUILD, "and closes again")
    dispatcher.dispatch("open_catalogue")
    check(dispatcher.dispatch("select_part", "bed_single"), "a part is selected")
    check_equal(dispatcher.state, InputDispatcher.BUILD, "which closes the catalogue")
    dispatcher.dispatch("select_part", "bed_single")
    check_equal(dispatcher.state, InputDispatcher.BUILD, "selecting while building stays")
    dispatcher.dispatch("open_catalogue")
    dispatcher.dispatch("cancel")
    check_equal(dispatcher.state, InputDispatcher.BUILD, "cancel closes the catalogue")


func _test_gestures() -> void:
    var dispatcher := _dispatcher()
    check(dispatcher.begin_gesture(), "a gesture starts while building")
    check_equal(dispatcher.state, InputDispatcher.GESTURE_PENDING, "and is pending")
    check(not dispatcher.begin_gesture(), "not twice")
    check(not dispatcher.dispatch("move_hook", Vector2.ONE), "the hook stands still meanwhile")
    check(not dispatcher.dispatch("confirm"), "and nothing is placed")
    dispatcher.tick()
    check(dispatcher.end_gesture("confirm"), "a recognized gesture confirms")
    check_equal(dispatcher.state, InputDispatcher.BUILD, "while building")
    check_equal(commands, ["confirm"] as Array[String], "once")
    dispatcher.begin_gesture()
    check(not dispatcher.end_gesture(), "a cancelled gesture dispatches nothing")
    check_equal(dispatcher.state, InputDispatcher.BUILD, "and returns to building")
    check(not dispatcher.end_gesture("confirm"), "ending without a gesture does nothing")
    dispatcher.begin_gesture()
    dispatcher.dispatch("cancel")
    check_equal(dispatcher.state, InputDispatcher.BUILD, "cancel drops a pending gesture")
    for state in [InputDispatcher.CATALOGUE, InputDispatcher.PAUSED, InputDispatcher.REVIEW]:
        var other := _dispatcher(state)
        check(not other.begin_gesture(), "no gesture starts in %s" % state)
        check_equal(other.state, state, "%s stays" % state)


func _test_review_and_cancel() -> void:
    var dispatcher := _dispatcher()
    dispatcher.dispatch("cancel")
    check_equal(dispatcher.state, InputDispatcher.BUILD, "cancel while building stays")
    dispatcher.dispatch("submit_mission")
    check_equal(dispatcher.state, InputDispatcher.REVIEW, "submitting opens the review")
    check(dispatcher.dispatch("submit_mission"), "the review hands over")
    check_equal(dispatcher.state, InputDispatcher.REVIEW, "and stays in the review")
    dispatcher.dispatch("resume")
    check_equal(dispatcher.state, InputDispatcher.BUILD, "resume in the review edits again")
    dispatcher.dispatch("submit_mission")
    dispatcher.dispatch("cancel")
    check_equal(dispatcher.state, InputDispatcher.BUILD, "and so does cancel")
    var calibrating := _dispatcher(InputDispatcher.CALIBRATION)
    check(calibrating.dispatch("cancel"), "the calibration can be cancelled")
    check_equal(
        calibrating.state, InputDispatcher.CALIBRATION, "the screen decides what comes after it"
    )


func _test_one_confirm_per_tick() -> void:
    var dispatcher := _dispatcher()
    dispatcher.tick()
    check(dispatcher.dispatch("confirm"), "the first confirm of a tick passes")
    check(not dispatcher.dispatch("confirm"), "the second is dropped")
    check(dispatcher.dispatch("move_hook", Vector2.LEFT), "other commands still pass")
    check(dispatcher.dispatch("move_hook", Vector2.RIGHT), "even twice")
    dispatcher.begin_gesture()
    check(not dispatcher.end_gesture("confirm"), "a gesture in the same tick does not place")
    check_equal(commands.count("confirm"), 1, "one placement")
    dispatcher.tick()
    check(dispatcher.dispatch("confirm"), "the next tick confirms again")

    var paused := _dispatcher()
    paused.tick()
    paused.dispatch("pause")
    check(not paused.dispatch("confirm"), "a refused confirm in the pause")
    paused.dispatch("resume")
    check(paused.dispatch("confirm"), "does not use up the tick")


func _test_signals() -> void:
    var dispatcher := _dispatcher()
    dispatcher.set_state(InputDispatcher.BUILD)
    check(changes.is_empty(), "setting the same state tells nobody")
    dispatcher.dispatch("pause")
    dispatcher.dispatch("resume")
    check_equal(
        changes,
        [InputDispatcher.PAUSED, InputDispatcher.BUILD] as Array[String],
        "each change once"
    )
    check_equal(commands, ["pause", "resume"] as Array[String], "and each command")
    commands.clear()
    dispatcher.dispatch("pause")
    dispatcher.dispatch("undo")
    check_equal(commands, ["pause"] as Array[String], "a refused command is not passed on")


func _test_dwell() -> void:
    var dwell := DwellSelector.new()
    check_equal(dwell.dwell_seconds, 0.65, "the dwell takes 650 ms")
    check_equal(dwell.point("", 0.0), 0.0, "pointing at nothing")
    check_equal(dwell.selected(), "", "selects nothing")
    dwell.point("chair_basic", 1.0)
    check_equal(dwell.point("chair_basic", 1.0), 0.0, "the dwell starts empty")
    check_equal(dwell.point("chair_basic", 1.66), 1.0, "and fills in 650 ms")
    check_equal(dwell.point("chair_basic", 5.0), 1.0, "never beyond")
    check_equal(dwell.selected(), "chair_basic", "then the entry is selected")
    check_equal(dwell.point("", 5.1), 0.0, "pointing away empties it")
    check_equal(dwell.selected(), "", "and selects nothing")
    dwell.point("lamp_basic", 6.0)
    dwell.point("lamp_basic", 6.5)
    dwell.reset()
    check_equal(dwell.target, "", "a reset forgets the entry")
    check_equal(dwell.progress, 0.0, "and the progress")
    check_equal(dwell.point("lamp_basic", 7.0), 0.0, "and starts over")


func _test_input_actions() -> void:
    InputActions.ensure_registered()
    InputActions.ensure_registered()
    for action in InputActions.KEYS:
        check(InputMap.has_action(action), "%s is registered" % action)
        var keys: Array[int] = []
        for event in InputMap.action_get_events(action):
            if event is InputEventKey:
                var key := event as InputEventKey
                keys.append(key.physical_keycode if key.physical_keycode != 0 else key.keycode)
        for key in InputActions.KEYS[action]:
            check_equal(keys.count(key), 1, "%s has its key once" % action)
    check_equal(InputActions.KEYS["pause"], [KEY_P], "P pauses")
    check_equal(InputActions.KEYS["cancel"], [KEY_ESCAPE], "Escape goes back")
    var escape := InputEventKey.new()
    escape.physical_keycode = KEY_ESCAPE
    escape.pressed = true
    check(escape.is_action("cancel"), "Escape is the cancel action")
    check(not escape.is_action("pause"), "and not the pause")


func _test_pose_log() -> void:
    check_equal(
        PoseLog.from_args(PackedStringArray(["--log-pose=0"])).rate, 0.1, "the rate is at least 0.1"
    )
    check(
        PoseLog.from_args(PackedStringArray(["--log-poses"])) == null,
        "a similar argument is not it"
    )
    check_equal(PoseLog.frame_fields({}, 1.0), {"frame": null}, "no frame is logged as null")
    var body := SyntheticPoseProvider.new()
    body.advance(1.0)
    var frame := body.latest_frame()
    var fields := PoseLog.frame_fields(frame, 1.25)
    check_equal(fields["age"], 0.25, "the age of the frame")
    check_equal(fields["size"], [640, 480], "the size of the picture")
    check(bool(fields["mirrored"]), "whether it is mirrored")
    check_equal((fields["kp"] as Dictionary).size(), PoseLog.KEYPOINTS.size(), "the key points")
    check_equal(fields["kp"]["l_shoulder"], [0.6, 0.45, 0.9], "with their place and confidence")

    var log := PoseLog.new(1.0)
    log.keep_lines = true
    log.sample(0.0, frame, {"tracking": "ok"})
    log.sample(0.5, frame, {"tracking": "ok"})
    check_equal(log.lines.size(), 1, "within a second, one line")
    log.sample(0.6, frame, {"tracking": "frozen"})
    check_equal(log.lines.size(), 2, "a change of the tracking is logged at once")
    log.sample(0.7, frame, {"tracking": "frozen"}, ["confirm"])
    check_equal(log.lines.size(), 3, "and the events")
    log.sample(1.8, frame, {"tracking": "frozen"})
    check_equal(log.lines.size(), 4, "a second later, the next line")
    var record: Variant = Json.parse(log.lines[2].trim_prefix(PoseLog.PREFIX))
    check(record is Dictionary, "a line is one JSON object")
    if record is Dictionary:
        check_equal(record["events"], ["confirm"], "with its events")
        check_equal(record["t"], 0.7, "and its time")
        check_equal(record["kind"], "sample", "as a sample")
    var quiet: Variant = Json.parse(log.lines[0].trim_prefix(PoseLog.PREFIX))
    check(quiet is Dictionary and not quiet.has("events"), "a line without events has none")
    var off := PoseLog.new(1.0)
    off.sample(0.0, frame, {})
    check(off.lines.is_empty(), "the lines are kept only when asked")
