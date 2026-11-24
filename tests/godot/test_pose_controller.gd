extends "res://tests/godot/godot_test.gd"
## Check the numbers of the body controls (DESIGN.md, 3.3) with made-up frames:
## the hook's velocity sign(s) * max(0, (|s| - 0.15) / 0.85)^1.5 * max_speed
## with the clamp, the sensitivity and the neutral posture first; the height
## of the hook over a bend of the arms of 30 degrees beyond a slack of 6, with
## the ground at 0.7 of it; the baseline of the straight arms (straighter over
## 1.5 s, more bent over 8 s and only near the top); the neutral lean following
## the resting posture but never a clear lean; no calibration, however far the
## hands move; the freeze and the loss of the tracking; the dips; and the
## hook's limits of the build site (at most 30 cells a second, a dead band of
## 0.8).

const STEP := 1.0 / 30.0
## The bend of straight arms, where the baseline starts.
const STRAIGHT := PoseController.STRAIGHT_BEND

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


## The bend of the arms for the share [param share] of the dip's range,
## beyond the slack of straight arms.
static func _bent(share: float) -> float:
    return STRAIGHT + PoseController.BEND_SLACK + PoseController.BEND_RANGE * share


## A frame of 1000 by 1000 pixels with the shoulders 100 pixels apart and the
## elbows 0.75 shoulder widths below them: the lean [param h] in shoulder
## widths, the bend of the arms [param bend] in degrees (the elbows splayed
## out), the left elbow lifted by [param lift] (shoulder widths) and both
## elbows moved by [param elbows] (pixels). The wrists are not seen.
func _frame(h: float, bend: float, lift := 0.0, elbows := Vector2.ZERO) -> Dictionary:
    var points: Array = []
    points.resize(PoseProvider.KEYPOINT_COUNT)
    points.fill(Vector2(0.5, 0.9))
    var scores: Array = []
    scores.resize(PoseProvider.KEYPOINT_COUNT)
    scores.fill(0.9)
    scores[PoseProvider.LEFT_WRIST] = 0.0
    scores[PoseProvider.RIGHT_WRIST] = 0.0
    points[PoseProvider.LEFT_SHOULDER] = Vector2(0.55, 0.4)
    points[PoseProvider.RIGHT_SHOULDER] = Vector2(0.45, 0.4)
    var x := 0.5 - h * 0.1 + elbows.x / 1000.0
    var y := 0.475 + elbows.y / 1000.0
    var out := tan(deg_to_rad(bend)) * (y - 0.4)
    points[PoseProvider.LEFT_ELBOW] = Vector2(x + 0.05 + out, y - lift * 0.1)
    points[PoseProvider.RIGHT_ELBOW] = Vector2(x - 0.05 - out, y)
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
    controller.height_control = height_control
    return controller


## Feed the same posture for the seconds; return the last output.
func _hold(
    controller: PoseController,
    h: float,
    bend: float,
    seconds: float,
    state := InputDispatcher.BUILD,
    lift := 0.0,
    elbows := Vector2.ZERO
) -> Dictionary:
    var output := {}
    for i in range(maxi(1, int(round(seconds / STEP)))):
        time += STEP
        output = controller.update(_frame(h, bend, lift, elbows), time, state)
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
    check_equal(controller.min_confidence, 0.3, "a key point counts from 0.3")
    check_equal(controller.lean_filter.min_cutoff, 0.8, "the lean is smoothed at 0.8 Hz")
    check_equal(controller.lean_filter.beta, 1.5, "with a beta of 1.5")
    check_equal(controller.height_filter.min_cutoff, 0.4, "the height at 0.4 Hz")
    check_equal(controller.height_filter.beta, 0.8, "with a beta of 0.8")
    check_equal(PoseController.GROUND_DIP, 0.7, "the hook reaches the ground at 0.7 of the dip")
    check_equal(PoseController.DIP_FULL, 0.75, "a full dip is 0.75 of the range")
    check_equal(PoseController.STRAIGHT_BEND, 15.0, "straight arms bend 15 degrees")
    check_equal(PoseController.BEND_SLACK, 6.0, "with a slack of 6")
    check_equal(PoseController.BEND_RANGE, 30.0, "the dip has a range of 30 degrees")
    check_equal(PoseController.LEAN_RANGE, 0.25, "the lean a range of 0.25")
    var site: Dictionary = load("res://scenes/build_site/build_site.gd").get_script_constant_map()
    check_equal(site.get("HOOK_SPEED_Y"), 30.0, "the hook follows the body at 30 cells a second")
    check_equal(site.get("HOOK_DEAD_BAND"), 0.8, "with a dead band of 0.8 cells")
    check_equal(site.get("ABOVE_SITE"), 1.0, "and reaches one cell above the site")


func _test_velocity_curve() -> void:
    var controller := _controller()
    _hold(controller, 0.0, STRAIGHT, 1.0)
    check(not controller.needs_neutral, "the neutral posture arms the hook")
    for s in [0.0, 0.1, 0.15, 0.3, 0.5, 0.8, 1.0, -0.5, -1.0]:
        var output := _hold(controller, s * 0.25, STRAIGHT, 6.0)
        var velocity := _velocity(output)
        check(
            absf(velocity.x - _expected(s)) < 0.01,
            "the velocity at s = %s is %f (got %f)" % [s, _expected(s), velocity.x]
        )
        check_equal(velocity.y, 0.0, "the lean never moves the hook up or down (s = %s)" % s)
    var beyond := _hold(controller, 0.6, STRAIGHT, 6.0)
    check(absf(controller.smoothed.x - 1.0) < 0.001, "the signal is clamped to one")
    check(absf(_velocity(beyond).x - 10.0) < 0.01, "so the hook moves at most at full speed")
    var left := _hold(controller, -0.6, STRAIGHT, 6.0)
    check(absf(_velocity(left).x + 10.0) < 0.01, "and to the left alike")

    controller.sensitivity = 2.0
    check(absf(_velocity(_hold(controller, 0.25, STRAIGHT, 6.0)).x - 20.0) < 0.01, "sensitivity")
    controller.sensitivity = 1.0
    controller.max_speed = 4.0
    var slow := _hold(controller, 0.125, STRAIGHT, 6.0)
    check(absf(_velocity(slow).x - _expected(0.5, 0.15, 4.0)) < 0.01, "a slower crane")
    controller.max_speed = 10.0
    controller.dead_zone = 0.3
    var wide := _hold(controller, 0.125, STRAIGHT, 6.0)
    check(absf(_velocity(wide).x - _expected(0.5, 0.3)) < 0.01, "a wider dead zone")
    check_equal(_velocity(_hold(controller, 0.07, STRAIGHT, 6.0)).x, 0.0, "inside it, nothing")


func _test_neutral_first() -> void:
    var controller := _controller()
    check(controller.needs_neutral, "a new controller waits for the neutral posture")
    var output := _hold(controller, 0.2, STRAIGHT, 1.0)
    check_equal(_velocity(output), Vector2.ZERO, "leaning at once does not move the hook")
    _hold(controller, 0.0, STRAIGHT, 0.4)
    check(controller.needs_neutral, "the neutral posture is held for 0.5 s")
    check(not controller.neutral_held(time, 0.5), "not yet")
    _hold(controller, 0.0, STRAIGHT, 0.2)
    check(not controller.needs_neutral, "then the hook is armed")
    check(controller.neutral_held(time, 0.5), "after holding the neutral posture")
    check(_velocity(_hold(controller, 0.2, STRAIGHT, 1.0)).x > 0.0, "and the lean moves it")
    controller.rearm()
    check(controller.needs_neutral, "rearming asks for the neutral posture again")
    check_equal(_velocity(_hold(controller, 0.2, STRAIGHT, 0.2)), Vector2.ZERO, "and stops it")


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
        _hold(controller, 0.0, STRAIGHT, 1.0, state)
        var output := _hold(controller, 0.2, STRAIGHT, 1.0, state)
        check_equal(_velocity(output), Vector2.ZERO, "the hook stands still in %s" % state)


func _test_height() -> void:
    var controller := _controller(true)
    _hold(controller, 0.0, STRAIGHT, 2.0)
    check(absf(controller.height - 1.0) < 0.001, "straight arms put the hook at the top")
    check(absf(controller.dip) < 0.001, "without a dip")
    _hold(controller, 0.0, _bent(0.6), 6.0)
    check(absf(controller.dip - 0.6) < 0.001, "the dip is measured over 30 degrees")
    check(
        absf(controller.height - (1.0 - 0.6 / 0.7)) < 0.002,
        "the height is one minus the dip over 0.7 of the range: %f" % controller.height
    )
    _hold(controller, 0.0, _bent(0.7), 6.0)
    check(controller.height < 0.002, "0.7 of the range reaches the ground: %f" % controller.height)
    _hold(controller, 0.0, _bent(1.2), 6.0)
    check_equal(controller.dip, 1.0, "the dip is clamped to one")
    check(controller.height < 0.001, "and the hook stays on the ground")
    # NOTE (mristin):
    # The player leans to both sides first, so that the neutral lean is the
    # middle of the reach.
    _hold(controller, -0.25, _bent(0.8), 3.0)
    var low := _hold(controller, 0.25, _bent(0.8), 6.0)
    check(_velocity(low).x > 9.0, "the hook keeps moving sideways while the player is low")
    _hold(controller, 0.0, STRAIGHT, 6.0)
    check(absf(controller.height - 1.0) < 0.002, "back up, the hook is at the top again")

    var plain := _controller(false)
    _hold(plain, 0.0, STRAIGHT, 1.0)
    var dipping := _hold(plain, 0.25, _bent(0.6), 1.0)
    check_equal(_velocity(dipping), Vector2.ZERO, "without the height control, a dip stops it")


func _test_baseline_height_control() -> void:
    # NOTE (mristin):
    # The baseline follows more bent arms near the top over 8 s: after 2 s,
    # 15 + 15 * (1 - e^-0.25) = 18.3, a dip of (30 - 18.3 - 6) / 30 = 0.19.
    var near_top := _controller(true)
    _hold(near_top, 0.0, STRAIGHT, 1.0)
    _hold(near_top, 0.0, _bent(0.3), 2.0)
    check(
        near_top.dip > 0.15 and near_top.dip < 0.25,
        "near the top, the baseline follows more bent arms over 8 s: %f" % near_top.dip
    )
    _hold(near_top, 0.0, _bent(0.3), 8.0)
    check(near_top.dip < 0.05, "until they count as straight: %f" % near_top.dip)
    var low := _controller(true)
    _hold(low, 0.0, STRAIGHT, 1.0)
    _hold(low, 0.0, _bent(0.6), 8.0)
    check(absf(low.dip - 0.6) < 0.001, "held low on purpose, it stays: %f" % low.dip)

    var straighter := _controller(true)
    _hold(straighter, 0.0, STRAIGHT, 1.0)
    _hold(straighter, 0.0, STRAIGHT - 10.0, 0.5)
    _hold(straighter, 0.0, STRAIGHT, STEP)
    check_equal(straighter.dip, 0.0, "a brief peak of straighter arms lowers nothing (the slack)")
    _hold(straighter, 0.0, STRAIGHT - 10.0, 6.0)
    _hold(straighter, 0.0, _bent(0.6) - 10.0, 1.0)
    check(
        absf(straighter.dip - 0.6) < 0.02,
        "lastingly straighter arms become the new top: %f" % straighter.dip
    )


func _test_baseline_without_height_control() -> void:
    # NOTE (mristin):
    # Over 4 s: after 1 s, the baseline is 15 + 15 * (1 - e^-0.25) = 18.3.
    var sinking := _controller(false)
    _hold(sinking, 0.0, STRAIGHT, 1.0)
    _hold(sinking, 0.0, _bent(0.3), 1.0)
    check(
        sinking.dip > 0.15 and sinking.dip < 0.25,
        "the baseline follows more bent arms over 4 s: %f" % sinking.dip
    )
    _hold(sinking, 0.0, _bent(0.3), 4.0)
    check(sinking.dip < 0.05, "until they count as straight: %f" % sinking.dip)
    # NOTE (mristin):
    # Over 0.5 s: after 0.5 s, the baseline is 15 - 20 * (1 - e^-1) = 2.4, a
    # dip of (15 - 2.4 - 6) / 30 = 0.22.
    var straighter := _controller(false)
    _hold(straighter, 0.0, STRAIGHT, 1.0)
    _hold(straighter, 0.0, STRAIGHT - 20.0, 0.5)
    _hold(straighter, 0.0, STRAIGHT, STEP)
    check(
        straighter.dip > 0.18 and straighter.dip < 0.26,
        "and straighter arms over 0.5 s: %f" % straighter.dip
    )


func _test_lean_follows_rest() -> void:
    var resting := _controller(true)
    _hold(resting, 0.0, STRAIGHT, 1.0)
    _hold(resting, 0.03, STRAIGHT, 30.0)
    var h := resting.neutral_lean
    check(
        absf(h - 0.03) < 0.005,
        "upright (within the dead zone), the neutral lean follows the posture: %f" % h
    )
    var leaning := _controller(true)
    _hold(leaning, 0.0, STRAIGHT, 1.0)
    _hold(leaning, 0.2, STRAIGHT, 3.0)
    _hold(leaning, -0.2, STRAIGHT, 3.0)
    check(
        absf(leaning.neutral_lean) < 0.01,
        "the neutral lean is the middle of the reach: %f" % leaning.neutral_lean
    )
    _hold(leaning, 0.2, STRAIGHT, 8.0)
    check(
        absf(leaning.neutral_lean) < 0.01,
        "a clear lean is not recentred: %f" % leaning.neutral_lean
    )
    # NOTE (mristin):
    # The pose log of 2026-12-05 (night_room): a gentle lean to the left and
    # push-ups done while leaning were taken for the rest, until the hook
    # barely moved to the left.
    var gentle := _controller(true)
    _hold(gentle, 0.0, STRAIGHT, 1.0)
    var first := _velocity(_hold(gentle, -0.08, STRAIGHT, 2.0)).x
    _hold(gentle, -0.08, STRAIGHT, 20.0)
    check(first < -0.5, "a gentle lean moves the hook (%.2f)" % first)
    check(
        absf(gentle.neutral_lean) < 0.01,
        "and is hardly recentred while it is held for 20 s: %f" % gentle.neutral_lean
    )
    var dipping := _controller(true)
    _hold(dipping, 0.0, STRAIGHT, 1.0)
    _hold(dipping, -0.08, _bent(0.8), 3.0)
    check(
        absf(dipping.neutral_lean) < 0.01,
        "a push-up done while leaning is not taken for the rest: %f" % dipping.neutral_lean
    )
    var plain := _controller(false)
    _hold(plain, 0.05, STRAIGHT, 8.0)
    check_equal(plain.neutral_lean, 0.0, "without the height control, the neutral lean stays")


func _test_elbows_moved() -> void:
    var controller := _controller(true)
    events.clear()
    _hold(controller, 0.0, STRAIGHT, 1.0)
    _hold(controller, 0.0, STRAIGHT, 3.0, InputDispatcher.BUILD, 0.0, Vector2(150, 50))
    check(events.is_empty(), "moved hands ask for nothing: %s" % [events])
    check_equal(controller.tracking, "ok", "and are tracked on")
    check(absf(controller.dip) < 0.001, "straight arms stay up there")
    _hold(controller, 0.0, _bent(0.8), 3.0, InputDispatcher.BUILD, 0.0, Vector2(150, 50))
    check(absf(controller.dip - 0.8) < 0.001, "and a dip counts as anywhere")
    events.clear()


func _test_tracking() -> void:
    var controller := _controller(true)
    _hold(controller, 0.0, STRAIGHT, 1.0)
    check_equal(controller.tracking, "ok", "the tracking is ok")
    _hold(controller, 0.2, STRAIGHT, 1.0)
    time += STEP
    var stale := _frame(0.2, STRAIGHT)
    stale["timestamp"] = time - 0.3
    var output := controller.update(stale, time, InputDispatcher.BUILD)
    check_equal(controller.tracking, "frozen", "a frame older than 0.25 s freezes at once")
    check_equal(_velocity(output), Vector2.ZERO, "and stops the hook")
    check(not controller.needs_neutral, "with the height control, a freeze does not rearm")
    check(controller.last_measures.is_empty(), "nothing is measured")
    var back := _hold(controller, 0.2, STRAIGHT, 1.0)
    check(_velocity(back).x > 0.0, "the hook goes on after the freeze")

    var lost := 0.0
    for i in range(30):
        time += STEP
        controller.update({}, time, InputDispatcher.BUILD)
        if controller.tracking == "lost" and lost == 0.0:
            lost = (i + 1) * STEP
    check(lost > 0.45 and lost < 0.6, "after 0.5 s the tracking is lost (%f)" % lost)
    check(
        not controller.needs_neutral,
        "with the height control, the neutral posture is not asked for again"
    )
    # NOTE (mristin):
    # The pose log of 2026-12-05: the neutral lean had drifted, so that the
    # upright posture read as a lean, and the hook never moved again.
    controller.neutral_lean = -0.1
    controller.rearm()
    check(not controller.needs_neutral, "nor when the game resumes")
    var leaning := _hold(controller, 0.2, STRAIGHT, 1.0)
    check(_velocity(leaning).x > 0.0, "the hook follows the lean of the player who came back")

    var plain := _controller(false)
    _hold(plain, 0.0, STRAIGHT, 1.0)
    var unsure := _frame(0.0, STRAIGHT)
    unsure["scores"][PoseProvider.LEFT_SHOULDER] = 0.29
    time += STEP
    plain.update(unsure, time, InputDispatcher.BUILD)
    check_equal(plain.tracking, "frozen", "an unsure shoulder freezes, too")
    check(plain.needs_neutral, "and without the height control, rearms at once")
    var one_elbow := _frame(0.0, STRAIGHT)
    one_elbow["scores"][PoseProvider.RIGHT_ELBOW] = 0.1
    time += STEP
    plain.update(one_elbow, time, InputDispatcher.BUILD)
    check_equal(plain.tracking, "ok", "one unsure elbow is mirrored and still tracked")

    var keeping := _controller(true)
    _hold(keeping, 0.0, _bent(0.6), 6.0)
    var one_seen := _frame(0.0, STRAIGHT)
    one_seen["scores"][PoseProvider.RIGHT_ELBOW] = 0.1
    for i in range(30):
        time += STEP
        one_seen["timestamp"] = time
        keeping.update(one_seen, time, InputDispatcher.BUILD)
    check_equal(keeping.tracking, "ok", "an elbow seen unsure keeps the tracking")
    check(absf(keeping.dip - 0.6) < 0.001, "and the dip as it was: %f" % keeping.dip)

    var fresh := PoseController.new()
    time += STEP
    fresh.update(_frame(0.0, STRAIGHT), time, InputDispatcher.BUILD)
    check_equal(fresh.tracking, "ok", "without any calibration, the body is tracked at once")


func _dip(controller: PoseController, depth: float, state := InputDispatcher.BUILD) -> void:
    _hold(controller, 0.0, _bent(depth), 0.5, state)
    _hold(controller, 0.0, STRAIGHT, 0.5, state)


func _test_dips() -> void:
    var controller := _controller()
    _hold(controller, 0.0, STRAIGHT, 1.0)
    events.clear()
    _dip(controller, 0.4)
    check(events.is_empty(), "a dip of 0.4 does nothing: %s" % [events])
    _dip(controller, 0.55)
    check_equal(events, ["level"] as Array[String], "a short dip lowers one level")
    events.clear()
    _hold(controller, 0.0, _bent(0.85), 2.0)
    check_equal(events, ["confirm"] as Array[String], "a full dip confirms once, also held")
    _hold(controller, 0.0, STRAIGHT, 0.5)
    check_equal(events, ["confirm"] as Array[String], "and coming up adds nothing")

    var paused := _controller()
    events.clear()
    _dip(paused, 0.9, InputDispatcher.PAUSED)
    check(events.is_empty(), "a full dip before the neutral posture does not resume")
    _hold(paused, 0.0, STRAIGHT, 1.0, InputDispatcher.PAUSED)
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
    _hold(review, 0.0, STRAIGHT, 1.0, InputDispatcher.REVIEW)
    _dip(review, 0.9, InputDispatcher.REVIEW)
    check(events.is_empty(), "nothing in the review")
    events.clear()


func _test_lifts() -> void:
    var controller := _controller()
    _hold(controller, 0.0, STRAIGHT, 1.0)
    events.clear()
    var lifted := _hold(controller, 0.25, STRAIGHT, 0.5, InputDispatcher.BUILD, 0.7)
    check_equal(_velocity(lifted), Vector2.ZERO, "the hook stands still during a lift")
    check_equal(controller.hand_phases()["left"], "qualified", "the lift is recognized")
    _hold(controller, 0.0, STRAIGHT, 0.5)
    check_equal(
        events, ["gesture_started", "open_catalogue"] as Array[String], "one lift is one gesture"
    )

    var site := _controller(true)
    site.hand_gestures = false
    _hold(site, 0.0, STRAIGHT, 1.0)
    events.clear()
    var still := _hold(site, 0.25, STRAIGHT, 0.5, InputDispatcher.BUILD, 0.7)
    _hold(site, 0.0, STRAIGHT, 0.5)
    check(events.is_empty(), "without hand gestures, a lift gives no events: %s" % [events])
    check(_velocity(still).x > 0.0, "and the hook moves on with the lean")

    var dipping := _controller()
    _hold(dipping, 0.0, STRAIGHT, 1.0)
    events.clear()
    _hold(dipping, 0.0, STRAIGHT, 0.3, InputDispatcher.BUILD, 0.7)
    _hold(dipping, 0.0, _bent(0.9), 0.5, InputDispatcher.BUILD, 0.7)
    check(not "confirm" in events, "no dip counts while a hand is lifted")
    events.clear()


func _test_guides() -> void:
    var controller := _controller(true)
    check(controller.guides().is_empty(), "no guides before a frame")
    _hold(controller, 0.0, STRAIGHT, 0.5)
    var guides := controller.guides()
    check_equal(
        guides.keys(), ["shoulders", "left", "right", "top", "bottom"], "the shoulders are guided"
    )
    check(
        (guides["shoulders"] as Vector2).is_equal_approx(Vector2(0.5, 0.4)),
        "the shoulders' middle in the picture"
    )
    # NOTE (mristin):
    # The shoulders are 100 pixels wide, the elbows right under them: the hook
    # goes at full speed at a lean of 0.25 shoulder widths to each side.
    check(
        (
            absf(float(guides["left"]) - 0.475) < 0.0005
            and absf(float(guides["right"]) - 0.525) < 0.0005
        ),
        "the full lean to the left and to the right: %s" % guides
    )
    # NOTE (mristin):
    # The shoulders are 100 pixels wide in a picture 1000 pixels high: with
    # straight arms, the hook is at the top here and on the ground 0.42
    # shoulder widths further down.
    check(
        (
            absf(float(guides["top"]) - 0.4) < 0.0005
            and absf(float(guides["bottom"]) - 0.442) < 0.0005
        ),
        "the top and the bottom of the push-up: %s" % guides
    )
    _hold(controller, 0.0, _bent(0.4), 0.5)
    guides = controller.guides()
    var drop := PoseController.SHOULDER_DROP * 0.1
    check(
        (
            controller.dip > 0.3
            and absf(float(guides["top"]) - (0.4 - controller.dip * drop)) < 0.0005
            and (
                absf(
                    (
                        float(guides["bottom"])
                        - (0.4 + (PoseController.GROUND_DIP - controller.dip) * drop)
                    )
                )
                < 0.0005
            )
        ),
        "down in the push-up, how much further up and down: %s" % guides
    )
    _hold(controller, 0.0, _bent(1.0), 1.0)
    check(
        absf(float(controller.guides()["bottom"]) - 0.4) < 0.0005,
        "beyond the ground, the bottom is where the shoulders are"
    )
