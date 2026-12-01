extends "res://tests/godot/godot_test.gd"
## Check the calibrations of the body controls (DESIGN.md, 3.3): the automatic
## one takes the median posture after holding still for 2 s as neutral, with a
## lean of ±0.25 shoulder widths and a dip of 70 degrees of the elbows, and
## remembers where the elbows were; the stepwise one asks for each posture,
## refuses a too small range, copies a skipped side, and maps the signals to
## [-1, 1].

const STEP := 1.0 / 30.0
const EPSILON := 0.0001


func _run() -> void:
    _test_auto_neutral()
    _test_auto_median()
    _test_auto_hold_still()
    _test_auto_lost()
    _test_steps()
    _test_skips()
    _test_normalize()
    _test_recentre()


func _near(actual: float, expected: float, message: String) -> void:
    check(
        absf(actual - expected) < EPSILON, "%s: expected %f, got %f" % [message, expected, actual]
    )


## The measures with the lean [param h] and the angle at the elbows
## [param angle] in degrees.
static func _measures(h: float, angle: float) -> Dictionary:
    return {
        "h": h,
        "angle": angle,
        "lift_left": -0.7,
        "lift_right": -0.9,
        "unit": 100.0,
        "elbows_x": 320.0 + h,
        "lower_elbow_y": 400.0,
    }


## Feed the same posture until the calibration comes; return it with the time.
func _hold(
    auto: AutoCalibration, h: float, angle: float, start: float, seconds: float
) -> Dictionary:
    var t := start
    while t < start + seconds:
        var result := auto.feed(_measures(h, angle), t)
        if not result.is_empty():
            result["at"] = t
            return result
        t += STEP
    return {}


func _test_auto_neutral() -> void:
    var auto := AutoCalibration.new()
    var result := _hold(auto, 0.1, 165.0, 0.0, 3.0)
    check(not result.is_empty(), "holding still calibrates")
    if result.is_empty():
        return
    var at := float(result["at"])
    check(at >= 1.75 and at <= 1.85, "after about 2 s (%f)" % at)
    _near(float(result["h"]), 0.1, "the posture is the neutral lean")
    _near(float(result["angle"]), 165.0, "and the neutral angle at the elbows")
    _near(float(result["left"]), 0.1 - 0.25, "the lean goes 0.25 to the left")
    _near(float(result["right"]), 0.1 + 0.25, "and 0.25 to the right")
    _near(float(result["down"]), 165.0 - 70.0, "the dip has a range of 70 degrees")
    _near(float(result["lift_left"]), -0.7, "the resting lift of the left elbow")
    _near(float(result["lift_right"]), -0.9, "and of the right one")
    check(bool(result["auto"]), "it is marked automatic")
    check_equal(result["elbows"], Vector2(320.1, 400.0), "it remembers where the elbows were")
    _near(float(result["unit"]), 100.0, "and the shoulder width")
    check_equal(auto.feedback, "", "without any feedback")

    var bare := AutoCalibration.new()
    var t := 0.0
    var without := {}
    while without.is_empty() and t < 3.0:
        without = bare.feed({"h": 0.0, "angle": 165.0, "lift_left": 0.0, "lift_right": 0.0}, t)
        t += STEP
    check(not without.is_empty(), "measures without the elbows calibrate, too")
    check(not without.has("elbows"), "but do not remember the elbows")

    var no_angle := AutoCalibration.new()
    t = 0.0
    without = {}
    while without.is_empty() and t < 3.0:
        without = no_angle.feed(_measures(0.0, NAN), t)
        t += STEP
    check(without.is_empty(), "without the angle at the elbows (no wrist), nothing calibrates")


func _test_auto_median() -> void:
    var auto := AutoCalibration.new()
    var result := {}
    var t := 0.0
    var i := 0
    while result.is_empty() and t < 3.0:
        # NOTE (mristin):
        # One frame in twelve is a little straighter: the median ignores it,
        # the mean would not.
        var angle := 175.0 if i % 12 == 0 else 165.0
        result = auto.feed(_measures(0.0, angle), t)
        t += STEP
        i += 1
    check(not result.is_empty(), "a little wobble still calibrates")
    if not result.is_empty():
        _near(float(result["angle"]), 165.0, "the median posture becomes neutral")


func _test_auto_hold_still() -> void:
    var auto := AutoCalibration.new()
    var t := 0.0
    var result := {}
    for i in range(120):
        result = auto.feed(_measures(0.0, 140.0 if i % 2 == 0 else 175.0), t)
        t += STEP
    check(result.is_empty(), "moving does not calibrate")
    check_equal(auto.feedback, "hold_still", "and asks to hold still")
    var settled := _hold(auto, 0.0, 160.0, t, 3.0)
    check(not settled.is_empty(), "holding still afterwards calibrates")
    if not settled.is_empty():
        _near(float(settled["angle"]), 160.0, "with the posture held")
        check(float(settled["at"]) - t >= 1.0, "only once the wobbling left the window")
    auto.reset()
    check_equal(auto.feedback, "", "a reset clears the feedback")
    check(auto.feed(_measures(0.0, 160.0), 100.0).is_empty(), "and starts over")


func _test_auto_lost() -> void:
    var auto := AutoCalibration.new()
    var t := 0.0
    for i in range(45):
        auto.feed(_measures(0.0, 165.0), t)
        t += STEP
    check(auto.feed({}, t).is_empty(), "a frame without the player gives nothing")
    var result := _hold(auto, 0.0, 165.0, t + STEP, 3.0)
    check(
        not result.is_empty() and float(result["at"]) - t >= 1.75,
        "and the player holds still anew for the whole time"
    )


func _feed_step(calibration: PoseCalibration, h: float, angle: float, start: float) -> float:
    var t := start
    for i in range(60):
        if calibration.feed(_measures(h, angle), t):
            return t + STEP
        t += STEP
    return t


func _test_steps() -> void:
    var calibration := PoseCalibration.new()
    check_equal(calibration.current_step(), "neutral", "the calibration starts with neutral")
    check(not calibration.usable(), "and is not usable yet")
    check(not calibration.feed({}, 0.0), "a frame without the player does nothing")
    var t := _feed_step(calibration, 0.05, 165.0, 0.0)
    check_equal(calibration.current_step(), "left", "then the left")
    check(calibration.usable(), "the neutral posture makes it usable")
    _near(float(calibration.values["h"]), 0.05, "the neutral lean")
    _near(float(calibration.values["lift_left"]), -0.7, "the neutral lift")
    t = _feed_step(calibration, 0.0, 165.0, t)
    check_equal(calibration.current_step(), "left", "a too small lean does not count")
    check_equal(calibration.feedback, "move_further", "and asks to move further")
    t = _feed_step(calibration, -0.2, 165.0, t)
    check_equal(calibration.current_step(), "right", "a clear lean to the left counts")
    check(
        absf(float(calibration.values["left"]) + 0.2) < 0.02,
        "where it was (the mean of the last second)"
    )
    t = _feed_step(calibration, 0.3, 165.0, t)
    check_equal(calibration.current_step(), "down", "then down (straight arms are the top)")
    t = _feed_step(calibration, 0.05, 150.0, t)
    check_equal(calibration.current_step(), "down", "a too small dip does not count")
    t = _feed_step(calibration, 0.05, 175.0, t)
    check_equal(calibration.current_step(), "down", "nor straighter arms")
    t = _feed_step(calibration, 0.05, 105.0, t)
    check(calibration.done(), "every step is done")
    check_equal(calibration.current_step(), "", "with no step left")
    check(not calibration.feed(_measures(0.0, 165.0), t), "and nothing more is fed")
    _near(float(calibration.values["right"]), 0.3, "the right lean")
    check(absf(float(calibration.values["down"]) - 105.0) < 1.0, "the dip")


func _test_skips() -> void:
    var calibration := PoseCalibration.new()
    calibration.skip()
    check(calibration.done(), "skipping the neutral posture ends the calibration")
    check(not calibration.usable(), "without body controls")
    check(calibration.skipped.has("neutral"), "and records the skip")
    calibration.skip()
    check(calibration.done(), "skipping when done changes nothing")

    var one_sided := PoseCalibration.new()
    var t := _feed_step(one_sided, 0.1, 165.0, 0.0)
    t = _feed_step(one_sided, -0.15, 165.0, t)
    one_sided.skip()
    t = _feed_step(one_sided, 0.1, 110.0, t)
    check(one_sided.done(), "the skipped steps are passed")
    _near(float(one_sided.values["right"]), 0.35, "a skipped side copies the other one")
    check(one_sided.skipped.has("right"), "the skips are kept")
    var no_dip := PoseCalibration.new()
    t = _feed_step(no_dip, 0.1, 165.0, 0.0)
    no_dip.skip()
    no_dip.skip()
    no_dip.skip()
    check(no_dip.done() and no_dip.usable(), "the dip may be skipped, too")
    check(not no_dip.values.has("down"), "and stays off")


func _test_normalize() -> void:
    _near(PoseCalibration.normalize(0.1, 0.1, -0.15, 0.35), 0.0, "neutral is zero")
    _near(PoseCalibration.normalize(0.35, 0.1, -0.15, 0.35), 1.0, "the right extreme is one")
    _near(PoseCalibration.normalize(-0.15, 0.1, -0.15, 0.35), -1.0, "the left extreme minus one")
    _near(PoseCalibration.normalize(0.225, 0.1, -0.15, 0.35), 0.5, "half way is a half")
    _near(PoseCalibration.normalize(0.0, 0.1, -0.3, 0.35), -0.25, "each side has its own range")
    _near(PoseCalibration.normalize(2.0, 0.1, -0.15, 0.35), 1.0, "beyond is clamped to one")
    _near(PoseCalibration.normalize(-2.0, 0.1, -0.15, 0.35), -1.0, "and to minus one")
    _near(PoseCalibration.normalize(0.3, 0.1, null, 0.35), 0.0, "an axis without extremes is 0")
    _near(PoseCalibration.normalize(0.3, 0.1, 0.1, 0.35), 0.0, "and an empty range is 0")
    _near(PoseCalibration.normalize(0.5, 0.8, 0.5, 0.95), -1.0, "down is minus one")


func _test_recentre() -> void:
    var calibration := {"h": 0.0, "left": -0.25, "right": 0.25, "angle": 165.0, "down": 95.0}
    var recentred := PoseCalibration.recentre(calibration, {"h": 0.1, "angle": 155.0})
    _near(float(recentred["h"]), 0.1, "the neutral lean moves to the posture")
    _near(float(recentred["left"]), -0.15, "the left extreme moves along")
    _near(float(recentred["right"]), 0.35, "and the right one")
    _near(float(recentred["angle"]), 155.0, "the neutral angle at the elbows moves, too")
    _near(float(recentred["down"]), 85.0, "with its dip")
    var without_angle := PoseCalibration.recentre(calibration, {"h": 0.1, "angle": NAN})
    _near(float(without_angle["angle"]), 165.0, "without a seen wrist, the angle stays")
    _near(float(calibration["h"]), 0.0, "the original stays as it was")
    check_equal(
        PoseCalibration.recentre(calibration, {}), calibration, "nothing to recentre on: unchanged"
    )
    check_equal(
        PoseCalibration.recentre({}, {"h": 0.3, "angle": 150.0}), {}, "no calibration: unchanged"
    )
