extends "res://tests/godot/godot_test.gd"
## Check the input with synthetic pose sequences, without a camera (DESIGN.md,
## 3 and 11, M4): without any calibration, holding neutral, the lean, one full
## dip is one placement and a short dip one level lower, a hand lift opens the
## catalogue, the loss of the tracking freezes, the reacquisition never places,
## the catalogue never places, and the keyboard and a gesture confirming at
## once place only once.

const STEP := 1.0 / 30.0
## The shift of the synthetic body when the player leans to their right: the
## camera faces them, so their shoulders go to the left of its picture (the
## player sees it mirrored).
const RIGHT := -0.06

var pose: SyntheticPoseProvider
var controller: PoseController
var dispatcher: InputDispatcher
var commands: Array[String] = []


func _run() -> void:
    _test_neutral_and_axes()
    _test_gesture_places_once()
    _test_brief_lift_is_ignored()
    _test_both_hands_do_nothing()
    _test_tracking_loss()
    _test_catalogue_cannot_place()
    _test_concurrent_confirms()
    _test_dispatcher_states()
    _test_dwell()
    _test_hands_moved()
    _test_lean_without_elbow()


func _setup() -> void:
    pose = SyntheticPoseProvider.new()
    controller = PoseController.new()
    dispatcher = InputDispatcher.new()
    commands.clear()
    dispatcher.command.connect(func(action: String, _arg: Variant) -> void: commands.append(action))


## Run the controller for the seconds; return the hook's total movement.
func _play(seconds: float) -> Vector2:
    var moved := Vector2.ZERO
    var frames := int(round(seconds / STEP))
    for i in range(frames):
        pose.advance(STEP)
        dispatcher.tick()
        var output := controller.update(pose.latest_frame(), pose.time, dispatcher.state)
        for event in output["events"]:
            _handle(event)
        if dispatcher.state == InputDispatcher.BUILD:
            dispatcher.dispatch("move_hook", output["velocity"])
            moved += output["velocity"] * STEP
    return moved


## What the build screen does with the controller's events.
func _handle(event: String) -> void:
    match event:
        "gesture_started":
            dispatcher.begin_gesture()
        "gesture_cancelled":
            dispatcher.end_gesture()
        "confirm", "open_catalogue":
            if dispatcher.state == InputDispatcher.GESTURE_PENDING:
                dispatcher.end_gesture(event)
            else:
                dispatcher.dispatch(event)
        "resume":
            dispatcher.dispatch("resume")
        "level":
            dispatcher.dispatch("next_block")


func _count(action: String) -> int:
    return commands.count(action)


func _test_neutral_and_axes() -> void:
    _setup()
    var moved := _play(2.0)
    check(moved.length() < 0.001, "holding neutral moves nothing: %s" % moved)
    pose.shift = RIGHT
    moved = _play(1.0)
    check(moved.x > 2.0 and absf(moved.y) < 0.5, "leaning right moves right: %s" % moved)
    pose.shift = -RIGHT
    moved = _play(1.5)
    check(moved.x < -2.0, "leaning left moves left: %s" % moved)
    pose.shift = 0.0
    _play(1.0)
    pose.rise = -0.12
    moved = _play(1.0)
    check(moved.length() < 0.001, "the hook never moves vertically, and stands during a dip")
    pose.rise = 0.0
    _play(1.0)
    pose.shift = RIGHT * 0.1
    moved = _play(1.0)
    check(moved.length() < 0.001, "a small lean stays in the dead zone")
    pose.shift = 0.0
    var fast := PoseController.new()
    check(fast._curve(1.0) == 1.0 and fast._curve(0.15) == 0.0, "the velocity curve")


func _lift(side: String, height: float) -> void:
    if side == "right":
        pose.lift_right = height
    else:
        pose.lift_left = height


func _dip(depth: float, seconds := 0.5) -> void:
    pose.rise = -depth
    _play(seconds)
    pose.rise = 0.0
    _play(0.6)


func _test_gesture_places_once() -> void:
    _setup()
    _play(1.0)
    pose.rise = -0.12
    _play(0.5)
    check_equal(_count("confirm"), 1, "a full dip places at once")
    _play(2.0)
    check_equal(_count("confirm"), 1, "holding down places nothing more")
    pose.rise = 0.0
    _play(1.0)
    check_equal(_count("confirm"), 1, "and coming up neither")
    _dip(0.06)
    check_equal(_count("next_block"), 1, "a short dip takes the next block")
    check_equal(_count("confirm"), 1, "without placing")
    _dip(0.12)
    check_equal(_count("confirm"), 2, "the next full dip places again")
    _lift("right", 0.25)
    _play(0.4)
    _lift("right", 0.0)
    _play(0.4)
    check_equal(_count("open_catalogue"), 1, "a hand lift opens the catalogue")


func _test_brief_lift_is_ignored() -> void:
    _setup()
    _play(1.0)
    _lift("right", 0.25)
    _play(0.1)
    _lift("right", 0.0)
    _play(0.5)
    check_equal(_count("open_catalogue"), 0, "a twitch of 100 ms opens nothing")
    check_equal(dispatcher.state, InputDispatcher.BUILD, "and the build goes on")


func _test_both_hands_do_nothing() -> void:
    _setup()
    _play(1.0)
    _lift("right", 0.25)
    _lift("left", 0.25)
    _play(1.0)
    _lift("right", 0.0)
    _lift("left", 0.0)
    _play(1.0)
    check_equal(_count("confirm") + _count("open_catalogue"), 0, "both hands at once do nothing")


func _test_tracking_loss() -> void:
    _setup()
    _play(1.0)
    pose.shift = RIGHT
    _play(0.5)
    pose.rise = -0.06
    _play(0.3)
    pose.confidence = 0.2
    var moved := _play(0.1)
    check(moved.length() < 0.001, "a low confidence freezes the hook at once")
    check_equal(controller.tracking, "frozen", "the tracking freezes")
    _play(0.5)
    check_equal(controller.tracking, "lost", "and is lost after 500 ms")
    dispatcher.dispatch("pause")
    pose.confidence = 0.9
    pose.rise = 0.0
    _play(1.0)
    check_equal(_count("confirm"), 0, "the reacquisition never places the pending part")
    check_equal(dispatcher.state, InputDispatcher.PAUSED, "and the game stays paused")
    pose.shift = 0.0
    _play(1.0)
    _dip(0.12, 0.4)
    check_equal(dispatcher.state, InputDispatcher.BUILD, "an explicit full dip resumes")
    check_equal(_count("confirm"), 0, "without placing")
    _setup()
    _play(1.0)
    pose.frozen_at = pose.time
    _play(0.4)
    check(controller.tracking != "ok", "a stale frame freezes, too")


func _test_catalogue_cannot_place() -> void:
    _setup()
    _play(1.0)
    _lift("left", 0.25)
    _play(0.4)
    _lift("left", 0.0)
    _play(0.4)
    check_equal(dispatcher.state, InputDispatcher.CATALOGUE, "the left hand opens the catalogue")
    _dip(0.12)
    check_equal(_count("confirm"), 0, "a dip places nothing in the catalogue")
    _lift("left", 0.25)
    _play(0.3)
    check(controller.cursor.x >= 0.0, "the raised left hand points")
    dispatcher.dispatch("select_part", "bench_basic")
    controller.rearm()
    check_equal(dispatcher.state, InputDispatcher.BUILD, "selecting returns to building")
    pose.shift = RIGHT
    var moved := _play(0.3)
    check(moved.length() < 0.001, "the hook waits for the neutral posture")
    _lift("left", 0.0)
    pose.shift = 0.0
    _play(1.0)
    pose.shift = RIGHT
    moved = _play(0.5)
    check(moved.x > 0.5, "and then moves again")


func _test_concurrent_confirms() -> void:
    _setup()
    dispatcher.tick()
    check(dispatcher.dispatch("confirm"), "the keyboard confirms")
    check(not dispatcher.dispatch("confirm"), "a gesture in the same tick is dropped")
    check_equal(_count("confirm"), 1, "one placement")
    dispatcher.tick()
    check(dispatcher.dispatch("confirm"), "the next tick confirms again")


func _test_dispatcher_states() -> void:
    _setup()
    dispatcher.dispatch("pause")
    check(not dispatcher.dispatch("confirm"), "no placing while paused")
    check(not dispatcher.dispatch("move_hook", Vector2.ONE), "no moving while paused")
    dispatcher.dispatch("resume")
    check_equal(dispatcher.state, InputDispatcher.BUILD, "resumed")
    dispatcher.dispatch("submit_mission")
    check_equal(dispatcher.state, InputDispatcher.REVIEW, "the review")
    check(not dispatcher.dispatch("undo"), "is read-only")
    dispatcher.dispatch("cancel")
    check_equal(dispatcher.state, InputDispatcher.BUILD, "and returns to editing")
    dispatcher.dispatch("open_catalogue")
    check(not dispatcher.dispatch("confirm"), "the catalogue never places")
    check(not dispatcher.dispatch("move_hook", Vector2.ONE), "nor moves the hook")


func _test_dwell() -> void:
    var dwell := DwellSelector.new()
    dwell.point("bed_single", 0.0)
    check_equal(dwell.point("bed_single", 0.3), 0.3 / 0.65, "the dwell fills")
    check_equal(dwell.selected(), "", "not selected yet")
    dwell.point("table_basic", 0.5)
    check_equal(dwell.point("table_basic", 0.9), 0.4 / 0.65, "another entry starts over")
    dwell.point("table_basic", 1.2)
    check_equal(dwell.selected(), "table_basic", "selected after 650 ms")


## The hands may move anywhere on the floor: there is no calibration to lose.
func _test_hands_moved() -> void:
    var body := SyntheticPoseProvider.new()
    body.start()
    var crane := PoseController.new()
    crane.height_control = true
    crane.needs_neutral = false
    _events_while(crane, body, 1.0)
    body.hands_shift = 0.15
    body.shift = 0.15
    var events := _events_while(crane, body, 3.0)
    check_equal(crane.tracking, "ok", "moved hands are tracked on")
    check(events.is_empty(), "and ask for nothing: %s" % [events])
    check(crane.height > 0.99, "the hook stays at the top with straight arms")
    body.rise = -0.12
    _events_while(crane, body, 2.0)
    check(crane.height < 0.01, "and a push-up takes it to the ground there, too")


## Without the hand gestures (the build site), a lean lifts one elbow over the
## other, and the hook still moves.
func _test_lean_without_elbow() -> void:
    var body := SyntheticPoseProvider.new()
    body.start()
    var crane := PoseController.new()
    crane.height_control = true
    crane.hand_gestures = false
    crane.needs_neutral = false
    body.shift = RIGHT
    body.lift_left = 0.05
    var moved := 0.0
    for i in range(30):
        body.advance(STEP)
        var output := crane.update(body.latest_frame(), body.now(), InputDispatcher.BUILD)
        moved += Vector2(output["velocity"]).x * STEP
    check(moved > 2.0, "the hook moves with the lean: %f" % moved)
    var frame := body.latest_frame()
    frame["scores"][PoseProvider.RIGHT_ELBOW] = 0.1
    body.advance(STEP)
    frame["timestamp"] = body.now()
    crane.update(frame, body.now(), InputDispatcher.BUILD)
    check_equal(crane.tracking, "ok", "one unsure elbow keeps the tracking")


func _events_while(crane: PoseController, body: SyntheticPoseProvider, seconds: float) -> Array:
    var events: Array = []
    for i in range(int(seconds * 30)):
        body.advance(1.0 / 30.0)
        var output := crane.update(body.latest_frame(), body.now(), InputDispatcher.BUILD)
        events.append_array(output["events"])
    return events
