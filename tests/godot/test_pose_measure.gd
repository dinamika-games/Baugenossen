extends "res://tests/godot/godot_test.gd"
## Check the raw body signals of one frame (DESIGN.md, 3.3): the lean and the
## lifts in shoulder widths, the bend of the arms in degrees, the mirrored
## picture, an unsure elbow (below 0.2) mirrored across the shoulders, the
## confidence threshold, the pointing hand; the 1€ filter which smooths them; and the frames of
## the synthetic body which drives the tests.

const EPSILON := 0.0001


func _run() -> void:
    _test_measures()
    _test_bend()
    _test_mirrored()
    _test_lifted_elbow()
    _test_unsure_elbow()
    _test_confidence()
    _test_pointing_hand()
    _test_one_euro_filter()
    _test_synthetic_body()


## A frame of 200 by 100 pixels with the shoulders and the elbows where given
## (normalized, as the camera sees them), every key point at the confidence.
static func _frame(
    shoulders: Array, elbows: Array, confidence := 0.9, mirrored := false
) -> Dictionary:
    var points: Array = []
    points.resize(PoseProvider.KEYPOINT_COUNT)
    points.fill(Vector2(0.5, 0.9))
    var scores: Array = []
    scores.resize(PoseProvider.KEYPOINT_COUNT)
    scores.fill(confidence)
    points[PoseProvider.LEFT_SHOULDER] = shoulders[0]
    points[PoseProvider.RIGHT_SHOULDER] = shoulders[1]
    points[PoseProvider.LEFT_ELBOW] = elbows[0]
    points[PoseProvider.RIGHT_ELBOW] = elbows[1]
    # NOTE (mristin):
    # The wrists are not seen (below the picture), as in the push-up position.
    scores[PoseProvider.LEFT_WRIST] = 0.0
    scores[PoseProvider.RIGHT_WRIST] = 0.0
    return {
        "timestamp": 0.0,
        "width": 200,
        "height": 100,
        "keypoints": points,
        "scores": scores,
        "mirrored": mirrored,
    }


## Shoulders 40 pixels apart, the elbows 30 pixels below them, 4 pixels to
## the right.
static func _leaning_frame(mirrored := false) -> Dictionary:
    return _frame(
        [Vector2(0.6, 0.4), Vector2(0.4, 0.4)],
        [Vector2(0.62, 0.7), Vector2(0.42, 0.7)],
        0.9,
        mirrored
    )


func _near(actual: float, expected: float, message: String) -> void:
    check(
        absf(actual - expected) < EPSILON, "%s: expected %f, got %f" % [message, expected, actual]
    )


func _test_measures() -> void:
    var measures := PoseMeasure.measure(_leaning_frame())
    _near(float(measures["unit"]), 40.0, "the unit is the shoulder width in pixels")
    _near(float(measures["h"]), -0.1, "the lean is the shoulders over the elbows")
    _near(float(measures["bend"]), 0.0, "elbows right below the shoulders do not bend")
    _near(float(measures["lift_left"]), -0.75, "the left elbow is below its shoulder")
    _near(float(measures["lift_right"]), -0.75, "and the right one alike")
    check_equal(measures["size"], Vector2(200, 100), "the size of the picture")
    check_equal(measures["shoulders"], Vector2(100, 40), "the middle of the shoulders in pixels")

    var far := _frame(
        [Vector2(0.55, 0.4), Vector2(0.45, 0.4)], [Vector2(0.56, 0.55), Vector2(0.46, 0.55)]
    )
    var near := _frame(
        [Vector2(0.7, 0.2), Vector2(0.3, 0.2)], [Vector2(0.74, 0.8), Vector2(0.34, 0.8)]
    )
    _near(
        float(PoseMeasure.measure(far)["h"]),
        float(PoseMeasure.measure(near)["h"]),
        "the lean does not depend on the distance to the camera"
    )
    _near(
        float(PoseMeasure.measure(far)["bend"]),
        float(PoseMeasure.measure(near)["bend"]),
        "nor does the bend"
    )
    var together := _frame(
        [Vector2(0.5, 0.4), Vector2(0.5, 0.4)], [Vector2(0.5, 0.7), Vector2(0.5, 0.7)]
    )
    check(PoseMeasure.measure(together).is_empty(), "shoulders on one point measure nothing")


func _test_bend() -> void:
    # NOTE (mristin):
    # In pixels: the shoulders at (120, 40) and (80, 40), the elbows 30 pixels
    # below them and 30 pixels out: 45 degrees.
    var frame := _frame(
        [Vector2(0.6, 0.4), Vector2(0.4, 0.4)], [Vector2(0.75, 0.7), Vector2(0.25, 0.7)]
    )
    _near(PoseMeasure.bend(frame), 45.0, "the upper arms splay out")
    var leaning := _frame(
        [Vector2(0.6, 0.4), Vector2(0.4, 0.4)], [Vector2(0.8, 0.7), Vector2(0.3, 0.7)]
    )
    _near(PoseMeasure.bend(leaning), 45.0, "a lean does not change it")
    var near := _frame(
        [Vector2(0.7, 0.2), Vector2(0.3, 0.2)], [Vector2(1.0, 0.8), Vector2(0.0, 0.8)]
    )
    _near(PoseMeasure.bend(near), 45.0, "nor the distance to the camera")
    var tucked := _frame(
        [Vector2(0.6, 0.4), Vector2(0.4, 0.4)], [Vector2(0.6, 0.4), Vector2(0.4, 0.4)]
    )
    check(is_nan(PoseMeasure.bend(tucked)), "elbows on the shoulders have no bend")
    var level := _frame(
        [Vector2(0.6, 0.4), Vector2(0.4, 0.4)], [Vector2(0.75, 0.4), Vector2(0.25, 0.4)]
    )
    _near(PoseMeasure.bend(level), 90.0, "elbows level with the shoulders: 90 degrees")
    frame["scores"][PoseProvider.LEFT_ELBOW] = 0.19
    check(is_nan(PoseMeasure.bend(frame)), "an unsure elbow: no bend")
    frame["scores"][PoseProvider.LEFT_ELBOW] = 0.9
    frame["scores"][PoseProvider.RIGHT_SHOULDER] = 0.19
    check(is_nan(PoseMeasure.bend(frame)), "nor with an unsure shoulder")


func _test_mirrored() -> void:
    var plain := PoseMeasure.measure(_leaning_frame(false))
    var mirrored := PoseMeasure.measure(_leaning_frame(true))
    _near(float(mirrored["h"]), -float(plain["h"]), "the mirrored picture turns the lean")
    _near(float(mirrored["bend"]), float(plain["bend"]), "but not the bend")
    _near(float(mirrored["lift_left"]), float(plain["lift_left"]), "nor the lifts")
    var frame := _leaning_frame(true)
    check(
        PoseMeasure.point(frame, PoseProvider.LEFT_SHOULDER).is_equal_approx(Vector2(80, 40)),
        "a mirrored point is flipped across the picture"
    )


func _test_lifted_elbow() -> void:
    # NOTE (mristin):
    # The right elbow is lifted by 20 pixels: half a shoulder width.
    var frame := _frame(
        [Vector2(0.6, 0.4), Vector2(0.4, 0.4)], [Vector2(0.6, 0.7), Vector2(0.4, 0.5)]
    )
    var measures := PoseMeasure.measure(frame)
    _near(float(measures["lift_right"]), -0.25, "the lifted elbow is higher")
    _near(float(measures["lift_left"]), -0.75, "the other one stays")


func _test_unsure_elbow() -> void:
    var frame := _frame(
        [Vector2(0.6, 0.4), Vector2(0.4, 0.4)], [Vector2(0.62, 0.7), Vector2(0.1, 0.2)]
    )
    frame["scores"][PoseProvider.RIGHT_ELBOW] = 0.19
    var measures := PoseMeasure.measure(frame)
    # NOTE (mristin):
    # The left elbow is 4 pixels outside of its shoulder, so the mirrored right
    # one is 4 pixels outside of the right shoulder: the elbows' middle is
    # under the shoulders' middle.
    _near(float(measures["h"]), 0.0, "an unsure elbow is mirrored across the shoulders")
    check(is_nan(float(measures["bend"])), "the bend needs both elbows")
    _near(float(measures["lift_right"]), float(measures["lift_left"]), "with the same lift")
    frame["scores"][PoseProvider.RIGHT_ELBOW] = 0.2
    var sure := PoseMeasure.measure(frame)
    _near(float(sure["lift_right"]), 0.5, "an elbow of confidence 0.2 counts as it is")
    check(not is_nan(float(sure["bend"])), "also for the bend")

    var left_unsure := _frame(
        [Vector2(0.6, 0.4), Vector2(0.4, 0.4)], [Vector2(0.9, 0.1), Vector2(0.36, 0.6)]
    )
    left_unsure["scores"][PoseProvider.LEFT_ELBOW] = 0.1
    var mirrored := PoseMeasure.measure(left_unsure)
    _near(float(mirrored["h"]), 0.0, "the left elbow is mirrored from the right one, too")
    _near(float(mirrored["lift_left"]), float(mirrored["lift_right"]), "at its height")

    var both := _frame(
        [Vector2(0.6, 0.4), Vector2(0.4, 0.4)], [Vector2(0.62, 0.7), Vector2(0.42, 0.7)]
    )
    both["scores"][PoseProvider.LEFT_ELBOW] = 0.1
    both["scores"][PoseProvider.RIGHT_ELBOW] = 0.1
    _near(
        float(PoseMeasure.measure(both)["h"]),
        -0.1,
        "two unsure elbows are taken as they are (the tracking freezes anyway)"
    )


func _test_confidence() -> void:
    var frame := _leaning_frame()
    check(PoseMeasure.confident(frame, 0.4), "a confident frame counts")
    check(PoseMeasure.all_confident(frame, 0.4), "with every required key point")
    check(not PoseMeasure.confident({}, 0.4), "no frame does not count")
    check(not PoseMeasure.all_confident({}, 0.4), "nor for all key points")
    for index in [PoseProvider.LEFT_SHOULDER, PoseProvider.RIGHT_SHOULDER]:
        var unsure := _leaning_frame()
        unsure["scores"][index] = 0.39
        check(not PoseMeasure.confident(unsure, 0.4), "an unsure shoulder %d stops it" % index)
        unsure["scores"][index] = 0.4
        check(PoseMeasure.confident(unsure, 0.4), "a shoulder %d of 0.4 counts" % index)
    var one_elbow := _leaning_frame()
    one_elbow["scores"][PoseProvider.LEFT_ELBOW] = 0.2
    check(PoseMeasure.confident(one_elbow, 0.4), "one sure elbow is enough")
    check(not PoseMeasure.all_confident(one_elbow, 0.4), "but not for all key points")
    one_elbow["scores"][PoseProvider.RIGHT_ELBOW] = 0.39
    check(not PoseMeasure.confident(one_elbow, 0.4), "two unsure elbows are not")
    var wrists_unseen := _leaning_frame()
    check(PoseMeasure.all_confident(wrists_unseen, 0.4), "the unseen wrists are not required")


func _test_pointing_hand() -> void:
    var frame := _leaning_frame()
    frame["keypoints"][PoseProvider.LEFT_WRIST] = Vector2(0.8, 0.2)
    frame["scores"][PoseProvider.LEFT_WRIST] = 0.49
    var measures := PoseMeasure.measure(frame)
    check(
        (measures["left_hand"] as Vector2).is_equal_approx(Vector2(0.1, 0.75)),
        "an unsure wrist points with the elbow: %s" % measures["left_hand"]
    )
    frame["scores"][PoseProvider.LEFT_WRIST] = 0.5
    measures = PoseMeasure.measure(frame)
    check(
        (measures["left_hand"] as Vector2).is_equal_approx(Vector2(1.0, -0.5)),
        "a sure wrist points itself: %s" % measures["left_hand"]
    )
    check(
        (measures["right_hand"] as Vector2).is_equal_approx(Vector2(0.1, 0.75)),
        "the other hand points with its elbow: %s" % measures["right_hand"]
    )


func _test_one_euro_filter() -> void:
    var filter := OneEuroFilter.new(1.0, 0.0)
    _near(filter.filter(5.0, 1.0), 5.0, "the first value passes as it is")
    _near(filter.filter(9.0, 1.0), 5.0, "a value at the same time changes nothing")
    _near(filter.filter(5.0, 1.1), 5.0, "a steady signal stays")
    var tau := 1.0 / (TAU * 1.0)
    var alpha := 1.0 / (1.0 + tau / 0.1)
    _near(filter.filter(6.0, 1.2), 5.0 + alpha, "a step is smoothed by the cutoff")

    var calm := OneEuroFilter.new(1.0, 0.0)
    var quick := OneEuroFilter.new(1.0, 2.0)
    calm.filter(0.0, 0.0)
    quick.filter(0.0, 0.0)
    var calm_value := 0.0
    var quick_value := 0.0
    for i in range(1, 6):
        calm_value = calm.filter(1.0, i * 0.05)
        quick_value = quick.filter(1.0, i * 0.05)
    check(quick_value > calm_value, "the faster the signal, the quicker the filter follows")
    check(calm_value < 1.0 and calm_value > 0.0, "a calm filter lags behind a step")

    var lagging := OneEuroFilter.new(0.4, 0.8)
    lagging.filter(0.0, 0.0)
    var value := 0.0
    for i in range(1, 301):
        value = lagging.filter(1.0, i / 30.0)
    _near(value, 1.0, "held long enough, it reaches the signal")
    lagging.reset()
    _near(lagging.filter(-3.0, 20.0), -3.0, "after a reset the next value passes as it is")

    var default_filter := OneEuroFilter.new()
    check_equal(default_filter.min_cutoff, 1.0, "the default cutoff")
    check_equal(default_filter.beta, 1.0, "the default beta")


func _test_synthetic_body() -> void:
    var body := SyntheticPoseProvider.new()
    check(body.start(), "the synthetic body starts")
    check_equal(body.status(), "running", "and runs")
    check_equal(body.now(), 0.0, "its clock starts at zero")
    body.advance(0.5)
    check_equal(body.now(), 0.5, "and runs as the test advances it")
    var frame := body.latest_frame()
    check_equal(frame["timestamp"], 0.5, "the frame is fresh")
    check_equal((frame["keypoints"] as Array).size(), PoseProvider.KEYPOINT_COUNT, "17 key points")
    check_equal((frame["scores"] as Array).size(), PoseProvider.KEYPOINT_COUNT, "with their scores")
    check(bool(frame["mirrored"]), "the player sees the picture mirrored by default")
    check(PoseMeasure.all_confident(frame, 0.4), "the synthetic body is seen well")
    var neutral := PoseMeasure.measure(frame)
    _near(float(neutral["h"]), 0.0, "it does not lean in neutral")
    _near(float(neutral["bend"]), SyntheticPoseProvider.NEUTRAL_BEND, "its arms hang down")

    body.shift = 0.06
    var shifted := PoseMeasure.measure(body.latest_frame())
    _near(float(shifted["h"]), -0.3, "a shift to the right of the picture is a mirrored lean")
    body.mirrored = false
    _near(
        float(PoseMeasure.measure(body.latest_frame())["h"]),
        0.3,
        "without the mirror, the other way"
    )
    body.mirrored = true
    body.shift = 0.0
    body.rise = -0.05
    _near(
        float(PoseMeasure.measure(body.latest_frame())["bend"]),
        SyntheticPoseProvider.NEUTRAL_BEND + 0.05 * SyntheticPoseProvider.DEGREES_PER_RISE,
        "going down splays the elbows out"
    )
    body.shift = 0.06
    _near(
        float(PoseMeasure.measure(body.latest_frame())["bend"]),
        SyntheticPoseProvider.NEUTRAL_BEND + 0.05 * SyntheticPoseProvider.DEGREES_PER_RISE,
        "also while leaning"
    )
    body.shift = 0.0
    body.rise = 0.0
    body.lift_left = 0.1
    var lifted := PoseMeasure.measure(body.latest_frame())
    check(float(lifted["lift_left"]) > float(lifted["lift_right"]), "a lifted hand lifts its elbow")
    body.lift_left = 0.0

    body.frozen_at = 0.2
    check_equal(body.latest_frame()["timestamp"], 0.2, "a frozen body keeps its old timestamp")
    body.frozen_at = -1.0
    body.confidence = 0.3
    check(not PoseMeasure.confident(body.latest_frame(), 0.4), "a low confidence loses it")
    body.confidence = 0.9
    body.present = false
    check(body.latest_frame().is_empty(), "without anybody, there is no frame")
    check(PoseProvider.new().latest_frame().is_empty(), "the plain provider fabricates nothing")
    check_equal(PoseProvider.new().status(), "off", "and is off")
