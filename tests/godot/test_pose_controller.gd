extends "res://tests/godot/godot_test.gd"
## Check the numbers of the body controls (DESIGN.md, 3.3) with made-up frames:
## the hook's velocity sign(s) * max(0, (|s| - 0.15) / 0.85)^1.5 * max_speed
## with the clamp, the sensitivity and the neutral posture first; the height
## of the hook over a dip range of 70 degrees of the elbows with the ground at
## 0.7 of it; the
## baseline of the straight arms (up over 1.5 s, down over 8 s and only near
## the top); the neutral lean following the resting posture but never a clear
## lean; the new calibration when the elbows stay 0.6 shoulder widths off for
## 1.5 s; the freeze and the loss of the tracking; the dips; and the hook's
## limits of the build site (at most 30 cells a second, a dead band of 0.8).

const STEP := 1.0 / 30.0
## The angle at the elbows in the neutral posture, in degrees, and the range of
## the dip.
const NEUTRAL_ANGLE := 150.0
const RANGE := 70.0

var time := 0.0
var events: Array[String] = []


func _run() -> void:
    _test_design_numbers()
    _test_velocity_curve()
    _test_neutral_first()
    _test_only_build_moves()
    _test_height()
    _test_baseline_height_control()
    _test_baseline_without_height_control()
    _test_lean_follows_rest()
    _test_elbows_moved()
    _test_tracking()
    _test_dips()
    _test_lifts()
    _test_guides()


## A calibration as AutoCalibration makes it, with the elbows at (500, 475)
## pixels and the shoulders 100 pixels wide.
static func _calibration() -> Dictionary:
    return {
        "h": 0.0,
        "angle": NEUTRAL_ANGLE,
        "left": -0.25,
        "right": 0.25,
        "down": NEUTRAL_ANGLE - RANGE,
        "lift_left": -0.75,
        "lift_right": -0.75,
        "elbows": Vector2(500, 475),
        "unit": 100.0,
        "auto": true,
    }


## A frame of 1000 by 1000 pixels with the shoulders 100 pixels apart and the
## elbows 0.75 shoulder widths below them: the lean [param h] in shoulder
## widths, the angle at the elbows [param angle] in degrees, the left elbow
## lifted by [param lift] (shoulder widths) and both elbows moved by
## [param elbows] (pixels).
func _frame(h: float, angle: float, lift := 0.0, elbows := Vector2.ZERO) -> Dictionary:
    var points: Array = []
    points.resize(PoseProvider.KEYPOINT_COUNT)
    points.fill(Vector2(0.5, 0.9))
    var scores: Array = []
    scores.resize(PoseProvider.KEYPOINT_COUNT)
    scores.fill(0.9)
    points[PoseProvider.LEFT_SHOULDER] = Vector2(0.55, 0.4)
    points[PoseProvider.RIGHT_SHOULDER] = Vector2(0.45, 0.4)
    var x := 0.5 - h * 0.1 + elbows.x / 1000.0
    var y := 0.4 + 0.075 + elbows.y / 1000.0
    points[PoseProvider.LEFT_ELBOW] = Vector2(x + 0.05, y - lift * 0.1)
    points[PoseProvider.RIGHT_ELBOW] = Vector2(x - 0.05, y)
    # NOTE (mristin):
    # The forearms go on from the elbows like the upper arms, turned inwards by
    # the bend.
    var bend := deg_to_rad(180.0 - angle)
    for arm in [
        [PoseProvider.LEFT_SHOULDER, PoseProvider.LEFT_ELBOW, PoseProvider.LEFT_WRIST, 1.0],
        [PoseProvider.RIGHT_SHOULDER, PoseProvider.RIGHT_ELBOW, PoseProvider.RIGHT_WRIST, -1.0]
    ]:
        var upper: Vector2 = points[arm[1]] - points[arm[0]]
        points[arm[2]] = points[arm[1]] + upper.rotated(bend * float(arm[3]))
    return {
        "timestamp": time,
        "width": 1000,
        "height": 1000,
        "keypoints": points,
        "scores": scores,
        "mirrored": false,
    }


func _controller(height_control := false) -> PoseController:
    var controller := PoseController.new()
    controller.calibration = _calibration()
    controller.height_control = height_control
    return controller


## Feed the same posture for the seconds; return the last output.
func _hold(
    controller: PoseController,
    h: float,
    angle: float,
    seconds: float,
    state := InputDispatcher.BUILD,
    lift := 0.0,
    elbows := Vector2.ZERO
) -> Dictionary:
    var output := {}
    for i in range(maxi(1, int(round(seconds / STEP)))):
        time += STEP
        output = controller.update(_frame(h, angle, lift, elbows), time, state)
        events.append_array(output["events"])
    return output


## The expected velocity of the design for the signal s.
static func _expected(s: float, dead_zone := 0.15, max_speed := 10.0) -> float:
    var magnitude := maxf(0.0, (absf(s) - dead_zone) / (1.0 - dead_zone))
    return signf(s) * pow(magnitude, 1.5) * max_speed


static func _velocity(output: Dictionary) -> Vector2:
    return output["velocity"]


func _test_design_numbers() -> void:
    var controller := PoseController.new()
    check_equal(controller.dead_zone, 0.15, "the dead zone is 0.15")
    check_equal(controller.max_speed, 10.0, "the hook moves at most 10 cells a second sideways")
    check_equal(controller.min_confidence, 0.4, "a key point counts from 0.4")
    check_equal(controller.lean_filter.min_cutoff, 0.8, "the lean is smoothed at 0.8 Hz")
    check_equal(controller.lean_filter.beta, 1.5, "with a beta of 1.5")
    check_equal(controller.height_filter.min_cutoff, 0.4, "the height at 0.4 Hz")
    check_equal(controller.height_filter.beta, 0.8, "with a beta of 0.8")
    check_equal(PoseController.GROUND_DIP, 0.7, "the hook reaches the ground at 0.7 of the dip")
    check_equal(PoseController.DIP_FULL, 0.75, "a full dip is 0.75 of the range")
    check_equal(PoseController.ELBOWS_OFF, 0.6, "the elbows may stray 0.6 shoulder widths")
    check_equal(PoseController.ELBOWS_OFF_SECONDS, 1.5, "for less than 1.5 s")
    check_equal(AutoCalibration.HOLD_SECONDS, 2.0, "the player holds still for 2 s")
    check_equal(AutoCalibration.ANGLE_RANGE, 70.0, "the dip has a range of 70 degrees")
    check_equal(AutoCalibration.LEAN_RANGE, 0.25, "the lean a range of 0.25")
    var site: Dictionary = load("res://scenes/build_site/build_site.gd").get_script_constant_map()
    check_equal(site.get("HOOK_SPEED_Y"), 30.0, "the hook follows the body at 30 cells a second")
    check_equal(site.get("HOOK_DEAD_BAND"), 0.8, "with a dead band of 0.8 cells")
    check_equal(site.get("ABOVE_SITE"), 1.0, "and reaches one cell above the site")


func _test_velocity_curve() -> void:
    var controller := _controller()
    _hold(controller, 0.0, NEUTRAL_ANGLE, 1.0)
    check(not controller.needs_neutral, "the neutral posture arms the hook")
    for s in [0.0, 0.1, 0.15, 0.3, 0.5, 0.8, 1.0, -0.5, -1.0]:
        var output := _hold(controller, s * 0.25, NEUTRAL_ANGLE, 6.0)
        var velocity := _velocity(output)
        check(
            absf(velocity.x - _expected(s)) < 0.01,
            "the velocity at s = %s is %f (got %f)" % [s, _expected(s), velocity.x]
        )
        check_equal(velocity.y, 0.0, "the lean never moves the hook up or down (s = %s)" % s)
    var beyond := _hold(controller, 0.6, NEUTRAL_ANGLE, 6.0)
    check(absf(controller.smoothed.x - 1.0) < 0.001, "the signal is clamped to one")
    check(absf(_velocity(beyond).x - 10.0) < 0.01, "so the hook moves at most at full speed")
    var left := _hold(controller, -0.6, NEUTRAL_ANGLE, 6.0)
    check(absf(_velocity(left).x + 10.0) < 0.01, "and to the left alike")

    controller.sensitivity = 2.0
    check(
        absf(_velocity(_hold(controller, 0.25, NEUTRAL_ANGLE, 6.0)).x - 20.0) < 0.01, "sensitivity"
    )
    controller.sensitivity = 1.0
    controller.max_speed = 4.0
    var slow := _hold(controller, 0.125, NEUTRAL_ANGLE, 6.0)
    check(absf(_velocity(slow).x - _expected(0.5, 0.15, 4.0)) < 0.01, "a slower crane")
    controller.max_speed = 10.0
    controller.dead_zone = 0.3
    var wide := _hold(controller, 0.125, NEUTRAL_ANGLE, 6.0)
    check(absf(_velocity(wide).x - _expected(0.5, 0.3)) < 0.01, "a wider dead zone")
    check_equal(_velocity(_hold(controller, 0.07, NEUTRAL_ANGLE, 6.0)).x, 0.0, "inside it, nothing")


func _test_neutral_first() -> void:
    var controller := _controller()
    check(controller.needs_neutral, "a new controller waits for the neutral posture")
    var output := _hold(controller, 0.2, NEUTRAL_ANGLE, 1.0)
    check_equal(_velocity(output), Vector2.ZERO, "leaning at once does not move the hook")
    _hold(controller, 0.0, NEUTRAL_ANGLE, 0.4)
    check(controller.needs_neutral, "the neutral posture is held for 0.5 s")
    check(not controller.neutral_held(time, 0.5), "not yet")
    _hold(controller, 0.0, NEUTRAL_ANGLE, 0.2)
    check(not controller.needs_neutral, "then the hook is armed")
    check(controller.neutral_held(time, 0.5), "after holding the neutral posture")
    check(_velocity(_hold(controller, 0.2, NEUTRAL_ANGLE, 1.0)).x > 0.0, "and the lean moves it")
    controller.rearm()
    check(controller.needs_neutral, "rearming asks for the neutral posture again")
    check_equal(_velocity(_hold(controller, 0.2, NEUTRAL_ANGLE, 0.2)), Vector2.ZERO, "and stops it")


func _test_only_build_moves() -> void:
    for state in [
        InputDispatcher.PAUSED,
        InputDispatcher.CATALOGUE,
        InputDispatcher.GESTURE_PENDING,
        InputDispatcher.REVIEW,
        InputDispatcher.COMPLETE,
        InputDispatcher.CALIBRATION,
    ]:
        var controller := _controller()
        _hold(controller, 0.0, NEUTRAL_ANGLE, 1.0, state)
        var output := _hold(controller, 0.2, NEUTRAL_ANGLE, 1.0, state)
        check_equal(_velocity(output), Vector2.ZERO, "the hook stands still in %s" % state)


func _test_height() -> void:
    var controller := _controller(true)
    _hold(controller, 0.0, NEUTRAL_ANGLE, 2.0)
    check(absf(controller.height - 1.0) < 0.001, "straight arms put the hook at the top")
    check(absf(controller.dip) < 0.001, "without a dip")
    _hold(controller, 0.0, NEUTRAL_ANGLE - RANGE * 0.6, 6.0)
    check(absf(controller.dip - 0.6) < 0.001, "the dip is measured over 0.3 shoulder widths")
    check(
        absf(controller.height - (1.0 - 0.6 / 0.7)) < 0.002,
        "the height is one minus the dip over 0.7 of the range: %f" % controller.height
    )
    _hold(controller, 0.0, NEUTRAL_ANGLE - RANGE * 0.7, 6.0)
    check(controller.height < 0.002, "0.7 of the range reaches the ground: %f" % controller.height)
    _hold(controller, 0.0, NEUTRAL_ANGLE - RANGE * 1.2, 6.0)
    check_equal(controller.dip, 1.0, "the dip is clamped to one")
    check(controller.height < 0.001, "and the hook stays on the ground")
    var low := _hold(controller, 0.25, NEUTRAL_ANGLE - RANGE * 0.8, 6.0)
    check(_velocity(low).x > 9.0, "the hook keeps moving sideways while the player is low")
    _hold(controller, 0.0, NEUTRAL_ANGLE, 6.0)
    check(absf(controller.height - 1.0) < 0.002, "back up, the hook is at the top again")

    var plain := _controller(false)
    _hold(plain, 0.0, NEUTRAL_ANGLE, 1.0)
    var dipping := _hold(plain, 0.25, NEUTRAL_ANGLE - RANGE * 0.6, 1.0)
    check_equal(_velocity(dipping), Vector2.ZERO, "without the height control, a dip stops it")


func _test_baseline_height_control() -> void:
    var near_top := _controller(true)
    _hold(near_top, 0.0, NEUTRAL_ANGLE, 1.0)
    _hold(near_top, 0.0, NEUTRAL_ANGLE - RANGE * 0.3, 8.0)
    check(
        near_top.dip > 0.08 and near_top.dip < 0.15,
        "near the top, the baseline sinks with the posture over 8 s: %f" % near_top.dip
    )
    var low := _controller(true)
    _hold(low, 0.0, NEUTRAL_ANGLE, 1.0)
    _hold(low, 0.0, NEUTRAL_ANGLE - RANGE * 0.6, 8.0)
    check(absf(low.dip - 0.6) < 0.001, "held low on purpose, it stays: %f" % low.dip)

    var rising := _controller(true)
    _hold(rising, 0.0, NEUTRAL_ANGLE, 1.0)
    _hold(rising, 0.0, NEUTRAL_ANGLE + RANGE / 3.0, 0.5)
    _hold(rising, 0.0, NEUTRAL_ANGLE, STEP)
    check(
        rising.dip > 0.07 and rising.dip < 0.12,
        "the baseline rises over 1.5 s, so a brief peak lowers little: %f" % rising.dip
    )
    _hold(rising, 0.0, NEUTRAL_ANGLE + RANGE / 3.0, 6.0)
    _hold(rising, 0.0, NEUTRAL_ANGLE + RANGE / 3.0 - RANGE * 0.6, 1.0)
    check(absf(rising.dip - 0.6) < 0.01, "a lasting rise becomes the new top: %f" % rising.dip)


func _test_baseline_without_height_control() -> void:
    var sinking := _controller(false)
    _hold(sinking, 0.0, NEUTRAL_ANGLE, 1.0)
    _hold(sinking, 0.0, NEUTRAL_ANGLE - RANGE * 0.3, 4.0)
    check(
        sinking.dip > 0.08 and sinking.dip < 0.15,
        "the baseline follows a sinking posture over 4 s: %f" % sinking.dip
    )
    var rising := _controller(false)
    _hold(rising, 0.0, NEUTRAL_ANGLE, 1.0)
    _hold(rising, 0.0, NEUTRAL_ANGLE + RANGE / 3.0, 0.5)
    _hold(rising, 0.0, NEUTRAL_ANGLE, STEP)
    check(rising.dip > 0.18 and rising.dip < 0.25, "and rises over 0.5 s: %f" % rising.dip)


func _test_lean_follows_rest() -> void:
    var resting := _controller(true)
    _hold(resting, 0.0, NEUTRAL_ANGLE, 1.0)
    _hold(resting, 0.05, NEUTRAL_ANGLE, 8.0)
    var h := float(resting.calibration["h"])
    check(h > 0.025 and h < 0.04, "the neutral lean follows the resting posture over 8 s: %f" % h)
    check(
        absf(float(resting.calibration["right"]) - h - 0.25) < 0.0001,
        "and keeps the range to the right"
    )
    check(absf(h - float(resting.calibration["left"]) - 0.25) < 0.0001, "and to the left")
    var leaning := _controller(true)
    _hold(leaning, 0.0, NEUTRAL_ANGLE, 1.0)
    _hold(leaning, 0.2, NEUTRAL_ANGLE, 8.0)
    check(
        absf(float(leaning.calibration["h"])) < 0.01,
        "a clear lean is never recentred: %f" % float(leaning.calibration["h"])
    )
    var plain := _controller(false)
    _hold(plain, 0.05, NEUTRAL_ANGLE, 8.0)
    check_equal(
        float(plain.calibration["h"]), 0.0, "without the height control, the neutral lean stays"
    )


func _test_elbows_moved() -> void:
    var controller := _controller(true)
    events.clear()
    _hold(controller, 0.0, NEUTRAL_ANGLE, 1.0)
    _hold(controller, 0.0, NEUTRAL_ANGLE, 3.0, InputDispatcher.BUILD, 0.0, Vector2(50, 0))
    check(not "recalibrate" in events, "elbows 0.5 shoulder widths off keep the calibration")
    _hold(controller, 0.0, NEUTRAL_ANGLE, 1.0)
    _hold(controller, 0.0, NEUTRAL_ANGLE, 1.4, InputDispatcher.BUILD, 0.0, Vector2(70, 0))
    check(not "recalibrate" in events, "0.7 off waits for 1.5 s")
    _hold(controller, 0.0, NEUTRAL_ANGLE, 0.2, InputDispatcher.BUILD, 0.0, Vector2(70, 0))
    check_equal(events.count("recalibrate"), 1, "then asks once for a new calibration")
    events.clear()
    _hold(controller, 0.0, NEUTRAL_ANGLE, 0.5)
    _hold(controller, 0.0, NEUTRAL_ANGLE, 1.4, InputDispatcher.BUILD, 0.0, Vector2(0, 70))
    _hold(controller, 0.0, NEUTRAL_ANGLE, 0.5)
    check(not "recalibrate" in events, "coming back in time keeps it")

    var plain := _controller(false)
    events.clear()
    _hold(plain, 0.0, NEUTRAL_ANGLE, 3.0, InputDispatcher.BUILD, 0.0, Vector2(100, 0))
    check(not "recalibrate" in events, "without the height control, never")
    events.clear()


func _test_tracking() -> void:
    var controller := _controller(true)
    _hold(controller, 0.0, NEUTRAL_ANGLE, 1.0)
    check_equal(controller.tracking, "ok", "the tracking is ok")
    _hold(controller, 0.2, NEUTRAL_ANGLE, 1.0)
    time += STEP
    var stale := _frame(0.2, NEUTRAL_ANGLE)
    stale["timestamp"] = time - 0.3
    var output := controller.update(stale, time, InputDispatcher.BUILD)
    check_equal(controller.tracking, "frozen", "a frame older than 0.25 s freezes at once")
    check_equal(_velocity(output), Vector2.ZERO, "and stops the hook")
    check(not controller.needs_neutral, "with the height control, a freeze does not rearm")
    check(controller.last_measures.is_empty(), "nothing is measured")
    var back := _hold(controller, 0.2, NEUTRAL_ANGLE, 1.0)
    check(_velocity(back).x > 0.0, "the hook goes on after the freeze")

    var lost := 0.0
    for i in range(30):
        time += STEP
        controller.update({}, time, InputDispatcher.BUILD)
        if controller.tracking == "lost" and lost == 0.0:
            lost = (i + 1) * STEP
    check(lost > 0.45 and lost < 0.6, "after 0.5 s the tracking is lost (%f)" % lost)
    check(controller.needs_neutral, "and the neutral posture is asked for again")

    var plain := _controller(false)
    _hold(plain, 0.0, NEUTRAL_ANGLE, 1.0)
    var unsure := _frame(0.0, NEUTRAL_ANGLE)
    unsure["scores"][PoseProvider.LEFT_SHOULDER] = 0.39
    time += STEP
    plain.update(unsure, time, InputDispatcher.BUILD)
    check_equal(plain.tracking, "frozen", "an unsure shoulder freezes, too")
    check(plain.needs_neutral, "and without the height control, rearms at once")
    var one_elbow := _frame(0.0, NEUTRAL_ANGLE)
    one_elbow["scores"][PoseProvider.RIGHT_ELBOW] = 0.1
    time += STEP
    plain.update(one_elbow, time, InputDispatcher.BUILD)
    check_equal(plain.tracking, "ok", "one unsure elbow is mirrored and still tracked")
    var no_wrist := _frame(0.0, NEUTRAL_ANGLE)
    no_wrist["scores"][PoseProvider.LEFT_WRIST] = 0.1
    no_wrist["scores"][PoseProvider.RIGHT_WRIST] = 0.1
    time += STEP
    plain.update(no_wrist, time, InputDispatcher.BUILD)
    check_equal(plain.tracking, "frozen", "without a seen wrist, the elbows' angle freezes it")

    var uncalibrated := PoseController.new()
    time += STEP
    uncalibrated.update(_frame(0.0, NEUTRAL_ANGLE), time, InputDispatcher.BUILD)
    check(uncalibrated.tracking != "ok", "without a calibration, nothing is tracked")


func _dip(controller: PoseController, depth: float, state := InputDispatcher.BUILD) -> void:
    _hold(controller, 0.0, NEUTRAL_ANGLE - RANGE * depth, 0.5, state)
    _hold(controller, 0.0, NEUTRAL_ANGLE, 0.5, state)


func _test_dips() -> void:
    var controller := _controller()
    _hold(controller, 0.0, NEUTRAL_ANGLE, 1.0)
    events.clear()
    _dip(controller, 0.4)
    check(events.is_empty(), "a dip of 0.4 does nothing: %s" % [events])
    _dip(controller, 0.55)
    check_equal(events, ["level"] as Array[String], "a short dip lowers one level")
    events.clear()
    _hold(controller, 0.0, NEUTRAL_ANGLE - RANGE * 0.85, 2.0)
    check_equal(events, ["confirm"] as Array[String], "a full dip confirms once, also held")
    _hold(controller, 0.0, NEUTRAL_ANGLE, 0.5)
    check_equal(events, ["confirm"] as Array[String], "and coming up adds nothing")

    var paused := _controller()
    events.clear()
    _dip(paused, 0.9, InputDispatcher.PAUSED)
    check(events.is_empty(), "a full dip before the neutral posture does not resume")
    _hold(paused, 0.0, NEUTRAL_ANGLE, 1.0, InputDispatcher.PAUSED)
    _dip(paused, 0.9, InputDispatcher.PAUSED)
    check_equal(events, ["resume"] as Array[String], "after the neutral posture, it resumes")
    events.clear()
    _dip(paused, 0.55, InputDispatcher.PAUSED)
    check(events.is_empty(), "a short dip in the pause does nothing")

    var complete := _controller()
    events.clear()
    _dip(complete, 0.9, InputDispatcher.COMPLETE)
    check_equal(events, ["resume"] as Array[String], "a full dip goes on after a solved level")
    var review := _controller()
    events.clear()
    _hold(review, 0.0, NEUTRAL_ANGLE, 1.0, InputDispatcher.REVIEW)
    _dip(review, 0.9, InputDispatcher.REVIEW)
    check(events.is_empty(), "nothing in the review")
    events.clear()


func _test_lifts() -> void:
    var controller := _controller()
    _hold(controller, 0.0, NEUTRAL_ANGLE, 1.0)
    events.clear()
    var lifted := _hold(controller, 0.25, NEUTRAL_ANGLE, 0.5, InputDispatcher.BUILD, 0.7)
    check_equal(_velocity(lifted), Vector2.ZERO, "the hook stands still during a lift")
    check_equal(controller.hand_phases()["left"], "qualified", "the lift is recognized")
    _hold(controller, 0.0, NEUTRAL_ANGLE, 0.5)
    check_equal(
        events, ["gesture_started", "open_catalogue"] as Array[String], "one lift is one gesture"
    )

    var site := _controller(true)
    site.hand_gestures = false
    _hold(site, 0.0, NEUTRAL_ANGLE, 1.0)
    events.clear()
    var still := _hold(site, 0.25, NEUTRAL_ANGLE, 0.5, InputDispatcher.BUILD, 0.7)
    _hold(site, 0.0, NEUTRAL_ANGLE, 0.5)
    check(events.is_empty(), "without hand gestures, a lift gives no events: %s" % [events])
    check_equal(_velocity(still), Vector2.ZERO, "but the hook still stands still")

    var dipping := _controller()
    _hold(dipping, 0.0, NEUTRAL_ANGLE, 1.0)
    events.clear()
    _hold(dipping, 0.0, NEUTRAL_ANGLE, 0.3, InputDispatcher.BUILD, 0.7)
    _hold(dipping, 0.0, NEUTRAL_ANGLE - RANGE * 0.9, 0.5, InputDispatcher.BUILD, 0.7)
    check(not "confirm" in events, "no dip counts while a hand is lifted")
    events.clear()


func _test_guides() -> void:
    var controller := _controller(true)
    check(controller.guides().is_empty(), "no guides before a frame")
    _hold(controller, 0.0, NEUTRAL_ANGLE, 0.5)
    var guides := controller.guides()
    check_equal(guides.keys(), ["shoulders"], "only the shoulders are guided")
    check(
        (guides["shoulders"] as Vector2).is_equal_approx(Vector2(0.5, 0.4)),
        "the shoulders' middle in the picture"
    )
