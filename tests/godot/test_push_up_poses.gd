extends "res://tests/godot/godot_test.gd"
## Check the solved push-up poses of the instruction (DESIGN.md, 7, "The
## instruction"; see PushUpPoses): however deep the worker goes, leans, sags or
## sticks the bottom up, on the knees or on the toes, the hands stay on the
## floor where they were put, a bit wider than the shoulders, the toes (or the
## knees) stay where they rest, and nothing sinks into the floor; at the top
## the arms are straight, at the bottom the chest is near the floor.

## How far a hand or a toe may stray, in metres.
const TOLERANCE := 0.01

var _worker: Worker3D


func _run() -> void:
    _worker = Worker3D.new()
    root.add_child(_worker)
    await process_frame
    _test_planted(false)
    _test_planted(true)
    _test_depth()
    _test_lean()
    _test_standing_and_kneeling()
    _worker.queue_free()


func _test_planted(on_knees: bool) -> void:
    var where := "on the knees" if on_knees else "on the toes"
    _worker.set_pose(PushUpPoses.push_up(0.0, 0.0, on_knees))
    var hands := {"l": _worker.hand_position("l"), "r": _worker.hand_position("r")}
    var pivots := {"l": _pivot("l", on_knees), "r": _pivot("r", on_knees)}
    for side in ["l", "r"]:
        check(
            absf(hands[side].y - PushUpPoses.HAND_Y) < TOLERANCE,
            "the %s hand rests on the floor %s (%.3f)" % [side, where, hands[side].y]
        )
        check(
            (
                absf(absf(hands[side].x) - Worker3D.SHOULDER_HALF_WIDTH - PushUpPoses.HAND_OUT)
                < TOLERANCE
            ),
            "the %s hand is a bit wider than the shoulder %s" % [side, where]
        )
    for depth in [0.0, 0.25, 0.5, 0.75, 1.0]:
        for sag in [-15.0, 0.0, 15.0]:
            _check_planted(on_knees, depth, 0.0, sag, hands, pivots)
        for lean in [-1.0, -0.5, 0.5, 1.0]:
            _check_planted(on_knees, depth, lean, 0.0, hands, pivots)


## Check that in this pose the hands are where they were put, and that the
## toes (or the knees) stay where they rest; a lean moves the whole body, the
## legs too, sideways, so the pivots stay only in height and along the body.
func _check_planted(
    on_knees: bool, depth: float, lean: float, sag: float, hands: Dictionary, pivots: Dictionary
) -> void:
    _worker.set_pose(PushUpPoses.push_up(depth, lean, on_knees, sag))
    var label := (
        "%s at the depth %.2f with the lean %.1f and the sag %.0f"
        % ["on the knees" if on_knees else "on the toes", depth, lean, sag]
    )
    check(
        absf(_worker.position.y) < 0.002,
        "nothing sinks into the floor %s (%.3f)" % [label, _worker.position.y]
    )
    for side in ["l", "r"]:
        var hand := _worker.hand_position(side)
        check(
            hand.distance_to(hands[side]) < TOLERANCE,
            "the %s hand stays put %s (%s)" % [side, label, hand - hands[side]]
        )
        var pivot := _pivot(side, on_knees) * Vector3(0, 1, 1)
        var rest: Vector3 = pivots[side] * Vector3(0, 1, 1)
        check(
            pivot.distance_to(rest) < TOLERANCE,
            "the %s pivot stays put %s (%s)" % [side, label, pivot - rest]
        )


## The middle of the knee, or of the toes, of the side.
func _pivot(side: String, on_knees: bool) -> Vector3:
    if on_knees:
        var knee: Node3D = _worker.joints["knee_" + side]
        return (
            _worker.transform * (_worker.global_transform.affine_inverse() * knee.global_position)
        )
    return _worker.toe_position(side)


func _test_depth() -> void:
    _worker.set_pose(PushUpPoses.push_up(0.0))
    var top := _worker.shoulders_middle().y
    var elbow: Node3D = _worker.joints["elbow_r"]
    check(absf(elbow.rotation_degrees.x) < 15.0, "the arms are straight at the top")
    _worker.set_pose(PushUpPoses.push_up(1.0))
    var bottom := _worker.shoulders_middle().y
    check(
        absf(bottom - PushUpPoses.BOTTOM_SHOULDER_Y) < TOLERANCE,
        "the shoulders come down to the bottom (%.3f)" % bottom
    )
    check(top - bottom > 0.2, "the push-up goes down a good way (%.3f)" % (top - bottom))
    check(absf(elbow.rotation_degrees.x) > 45.0, "the elbows bend at the bottom")


func _test_lean() -> void:
    _worker.set_pose(PushUpPoses.push_up(0.0, 0.0))
    var middle := _worker.shoulders_middle().x
    _worker.set_pose(PushUpPoses.push_up(0.0, 1.0))
    check(_worker.shoulders_middle().x - middle > 0.08, "a lean of 1 moves the shoulders to +X")
    _worker.set_pose(PushUpPoses.push_up(0.0, -1.0))
    check(middle - _worker.shoulders_middle().x > 0.08, "a lean of -1 moves them to -X")


func _test_standing_and_kneeling() -> void:
    for entry in [["standing", PushUpPoses.standing()], ["kneeling", PushUpPoses.kneeling()]]:
        _worker.set_pose(entry[1])
        check(absf(_worker.position.y) < 0.01, "%s rests on the floor" % entry[0])
