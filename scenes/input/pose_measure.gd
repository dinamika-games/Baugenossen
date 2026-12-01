class_name PoseMeasure
extends RefCounted
## Measure the raw body signals of one pose frame (DESIGN.md, 3.3), in the
## builder's own unit, the width of the shoulders, so that they do not depend
## on the distance to the camera:
## * "h": the shoulder midpoint relative to the elbow midpoint, horizontally
##   (leaning the torso sideways over the arms),
## * "angle": the angle at the elbows, between the shoulder and the wrist, in
##   degrees (about 180 with straight arms, about 90 at the bottom of a
##   push-up; the mean of the arms whose elbow and wrist the camera sees), so
##   the camera must see the hands on the floor; it does not depend on the
##   distance to the camera nor on where the body is in the picture,
## * "lift_left", "lift_right": how high each elbow is above its shoulder (a
##   lifted arm lifts its elbow),
## * "left_hand", "right_hand": where the hand points, from its shoulder: the wrist
##   if the camera sees it (a raised hand comes into the picture), else the
##   elbow.
##
## The picture's vertical never stands for the body's height directly: the
## calibration maps each signal around the player's neutral posture.

## The key points every measure needs: the shoulders and the elbows (and the
## wrist of at least one arm, see [method confident]).
const REQUIRED := [
    PoseProvider.LEFT_SHOULDER,
    PoseProvider.RIGHT_SHOULDER,
    PoseProvider.LEFT_ELBOW,
    PoseProvider.RIGHT_ELBOW,
]

## A wrist counts for pointing when the model is this sure of it.
const WRIST_THRESHOLD := 0.5
## An elbow counts when the model is this sure of it; else it is mirrored.
## A wrist counts for the angle at the elbow from the same confidence.
const ELBOW_THRESHOLD := 0.4
## The shoulder, the elbow and the wrist of each arm.
const ARMS := [
    [PoseProvider.LEFT_SHOULDER, PoseProvider.LEFT_ELBOW, PoseProvider.LEFT_WRIST],
    [PoseProvider.RIGHT_SHOULDER, PoseProvider.RIGHT_ELBOW, PoseProvider.RIGHT_WRIST],
]


## Whether the shoulders and at least one whole arm (its elbow and its wrist)
## are at least as confident as the threshold (a missing elbow is mirrored
## from the other for the lean, see [method measure]; the angle at the elbows
## needs a wrist).
static func confident(frame: Dictionary, threshold: float) -> bool:
    if frame.is_empty():
        return false
    var scores: Array = frame["scores"]
    if float(scores[PoseProvider.LEFT_SHOULDER]) < threshold:
        return false
    if float(scores[PoseProvider.RIGHT_SHOULDER]) < threshold:
        return false
    for arm in ARMS:
        if float(scores[arm[1]]) >= threshold and float(scores[arm[2]]) >= threshold:
            return true
    return false


## Whether every key point of [constant REQUIRED] is confident (both elbows).
static func all_confident(frame: Dictionary, threshold: float) -> bool:
    if frame.is_empty():
        return false
    var scores: Array = frame["scores"]
    for index in REQUIRED:
        if float(scores[index]) < threshold:
            return false
    return true


## The key point in pixels, mirrored if the player sees the picture mirrored.
static func point(frame: Dictionary, index: int) -> Vector2:
    var normalized: Vector2 = frame["keypoints"][index]
    if bool(frame.get("mirrored", false)):
        normalized.x = 1.0 - normalized.x
    return Vector2(normalized.x * float(frame["width"]), normalized.y * float(frame["height"]))


## The raw signals of the frame, or {} if the shoulders can not be measured.
## The angle is NAN if the camera sees no wrist (with its elbow).
static func measure(frame: Dictionary) -> Dictionary:
    var left_shoulder := point(frame, PoseProvider.LEFT_SHOULDER)
    var right_shoulder := point(frame, PoseProvider.RIGHT_SHOULDER)
    var unit := left_shoulder.distance_to(right_shoulder)
    if unit < 1.0:
        return {}
    var left_elbow := point(frame, PoseProvider.LEFT_ELBOW)
    var right_elbow := point(frame, PoseProvider.RIGHT_ELBOW)
    var scores: Array = frame["scores"]
    # NOTE (mristin):
    # An unsure elbow (e.g., at the bottom edge of the picture) is mirrored from
    # the other one, across the middle of the shoulders.
    var left_sure := float(scores[PoseProvider.LEFT_ELBOW]) >= ELBOW_THRESHOLD
    var right_sure := float(scores[PoseProvider.RIGHT_ELBOW]) >= ELBOW_THRESHOLD
    if left_sure and not right_sure:
        right_elbow = right_shoulder + _mirror(left_elbow - left_shoulder)
    elif right_sure and not left_sure:
        left_elbow = left_shoulder + _mirror(right_elbow - right_shoulder)
    var shoulders := (left_shoulder + right_shoulder) / 2.0
    var elbows := (left_elbow + right_elbow) / 2.0
    var left_pointer := left_elbow
    if float(scores[PoseProvider.LEFT_WRIST]) >= WRIST_THRESHOLD:
        left_pointer = point(frame, PoseProvider.LEFT_WRIST)
    var right_pointer := right_elbow
    if float(scores[PoseProvider.RIGHT_WRIST]) >= WRIST_THRESHOLD:
        right_pointer = point(frame, PoseProvider.RIGHT_WRIST)
    return {
        "unit": unit,
        "h": (shoulders.x - elbows.x) / unit,
        "angle": elbow_angle(frame, ELBOW_THRESHOLD),
        "lift_left": (left_shoulder.y - left_elbow.y) / unit,
        "lift_right": (right_shoulder.y - right_elbow.y) / unit,
        "left_hand": (left_pointer - left_shoulder) / unit,
        "right_hand": (right_pointer - right_shoulder) / unit,
        # NOTE (mristin):
        # In pixels, as the player sees the picture, for the guide lines.
        "size": Vector2(float(frame["width"]), float(frame["height"])),
        "elbows_x": elbows.x,
        "lower_elbow_y": maxf(left_elbow.y, right_elbow.y),
        "shoulders": shoulders,
    }


## The angle at the elbows in degrees, between the shoulder and the wrist: the
## mean of the arms whose elbow and wrist are at least as confident as the
## threshold, or NAN without such an arm. 180 is a straight arm.
static func elbow_angle(frame: Dictionary, threshold: float) -> float:
    var scores: Array = frame["scores"]
    var total := 0.0
    var count := 0
    for arm in ARMS:
        if float(scores[arm[1]]) < threshold or float(scores[arm[2]]) < threshold:
            continue
        var elbow := point(frame, arm[1])
        var to_shoulder := point(frame, arm[0]) - elbow
        var to_wrist := point(frame, arm[2]) - elbow
        if to_shoulder.length() < 1.0 or to_wrist.length() < 1.0:
            continue
        total += rad_to_deg(absf(to_shoulder.angle_to(to_wrist)))
        count += 1
    return total / count if count > 0 else NAN


## The offset from a shoulder to its elbow, as on the other side of the body.
static func _mirror(offset: Vector2) -> Vector2:
    return Vector2(-offset.x, offset.y)
