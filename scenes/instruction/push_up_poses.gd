class_name PushUpPoses
extends RefCounted
## The poses of the [Worker3D] for the instruction (DESIGN.md, 7, "The
## instruction"), as dictionaries of the joint rotations around X in degrees,
## plus "hips_x", "hips_y" and "hips_z" (the position of the hips), "hips_roll",
## and "shoulder_l_out", "elbow_l_out" (and "_r"), the rotations of the arms
## around Z.
##
## The push-up poses are solved rather than keyed by hand: the hands stay on
## the floor where they were put, a bit wider than the shoulders, and the toes
## (or the knees) stay where they rest, while the body goes down, leans to the
## side, sags or sticks the bottom up; the arms reach the hands with a
## two-bone inverse kinematics, the elbows bending back and a little out.
##
## The worker faces -Z, its right side is +X, and the floor is at y = 0.

## The hands are this much wider than the shoulders, on each side.
const HAND_OUT := 0.07

## The middle of a hand above the floor (its radius).
const HAND_Y := 0.062

## The shoulders above the floor at the bottom of a push-up (the chest is a
## hand above the floor then).
const BOTTOM_SHOULDER_Y := 0.21

## A body bent at the hips (see [method push_up]) goes at least this deep.
const BENT_DEPTH := 0.12

## How far the shoulders move sideways at a full lean.
const LEAN_SHIFT := 0.11

## The head looks at the floor a little ahead of the hands (-90 looks
## straight down, 0 straight ahead).
const GOOD_HEAD := -65.0

## The head hangs down, the chin to the chest.
const DROPPED_HEAD := -135.0

## The kneeling foot slopes from the end of the shin down to the floor, its
## top resting on the floor.
const KNEEL_ANKLE := -75.0

const KNEE_RADIUS := 0.066
const TOE_RADIUS := 0.035
const TOE_CENTER := Vector3(0, -0.01, -0.165)

## The arms reach a little less than straight, so that the elbows know which
## way to bend.
const _REACH := 0.997


static func standing() -> Dictionary:
    return {
        "hips_x": 0.0,
        "hips_y": Worker3D.THIGH + Worker3D.SHIN + 0.0625,
        "hips_z": 0.0,
        "hips_roll": 0.0,
        "spine": 0.0,
        "chest": 0.0,
        "neck": 0.0,
        "head": 0.0,
        "shoulder_l": 4.0,
        "shoulder_r": 4.0,
        "shoulder_l_out": -4.0,
        "shoulder_r_out": 4.0,
        "elbow_l": 8.0,
        "elbow_r": 8.0,
        "elbow_l_out": 0.0,
        "elbow_r_out": 0.0,
        "hip_l": 0.0,
        "hip_r": 0.0,
        "knee_l": 0.0,
        "knee_r": 0.0,
        "ankle_l": 0.0,
        "ankle_r": 0.0,
    }


## Kneeling upright, the knees where they stay for the push-up on the knees.
static func kneeling() -> Dictionary:
    var pose := standing()
    pose["hips_y"] = Worker3D.THIGH + KNEE_RADIUS
    for side in ["l", "r"]:
        pose["knee_" + side] = -90.0
        pose["ankle_" + side] = KNEEL_ANKLE
    return pose


## Make a push-up pose.
##
## [param depth] goes from 0 (the arms straight) to 1 (the bottom of the
## push-up), [param lean] from -1 (the shoulders to the worker's left, -X) to
## 1 (to its right, +X); [param on_knees] rests on the knees instead of the
## toes; [param sag] bends the body at the hips, in degrees: positive lets the
## hips sag, negative sticks the bottom up; [param head] is the pitch of the
## face in the world (see [constant GOOD_HEAD]).
static func push_up(
    depth := 0.0, lean := 0.0, on_knees := false, sag := 0.0, head := GOOD_HEAD
) -> Dictionary:
    # NOTE (mristin):
    # The hands stay on the floor where the push-up on the knees put them, with
    # the knees where the worker knelt; on the toes, the body is moved so that
    # its hands come to the very same place.
    var hands_z := _hands_z(true)
    var shift := hands_z - _hands_z(on_knees)
    # NOTE (mristin):
    # A body bent at the hips moves its shoulders along, away from above the
    # hands, so the arms bend a little to reach them.
    if sag != 0.0:
        depth = maxf(depth, BENT_DEPTH)
    # NOTE (mristin):
    # The shoulders leaning over one hand are farther from the other, so a
    # lean lowers the top of the push-up a little.
    var top := _top_shoulder_y(absf(lean) * LEAN_SHIFT)
    var shoulder_y := lerpf(top, BOTTOM_SHOULDER_Y, clampf(depth, 0.0, 1.0))
    var straight := _straight_angle(on_knees, shoulder_y)

    var leg_angle := straight - sag
    var hips := _hips(on_knees, leg_angle) + Vector3(0, 0, shift)
    var rise := clampf((shoulder_y - hips.y) / _torso_reach(), -0.95, 0.95)
    var torso_angle := rad_to_deg(asin(rise))
    var spine := torso_angle - 90.0
    hips.x = lean * LEAN_SHIFT

    var pose := {
        "hips_x": hips.x,
        "hips_y": hips.y,
        "hips_z": hips.z,
        "hips_roll": 0.0,
        "spine": spine,
        "chest": 0.0,
        "neck": 0.0,
        "head": head - spine,
    }
    for side in ["l", "r"]:
        var sign := 1.0 if side == "r" else -1.0
        var shoulder := hips + _shoulder_offset(sign, spine)
        var hand := Vector3(sign * (Worker3D.SHOULDER_HALF_WIDTH + HAND_OUT), HAND_Y, hands_z)
        _reach(pose, side, sign, shoulder, hand, spine)

        pose["hip_" + side] = leg_angle - 90.0
        if on_knees:
            # The shin lies on the floor, back from the knee.
            pose["knee_" + side] = -leg_angle
            pose["ankle_" + side] = KNEEL_ANKLE
        else:
            pose["knee_" + side] = 0.0
            pose["ankle_" + side] = 0.0
    return pose


## Where the middle of the hands is along Z in the push-up with straight arms,
## with the knees (or the toes) at Z = 0.
static func _hands_z(on_knees: bool) -> float:
    var shoulder_y := _top_shoulder_y()
    var straight := _straight_angle(on_knees, shoulder_y)
    var hips := _hips(on_knees, straight)
    var rise := clampf((shoulder_y - hips.y) / _torso_reach(), -0.95, 0.95)
    var spine := rad_to_deg(asin(rise)) - 90.0
    return (hips + _shoulder_offset(1.0, spine)).z


## The height of the shoulders with straight arms over the hands, the
## shoulders moved this far sideways (with a little room to bend then).
static func _top_shoulder_y(sideways := 0.0) -> float:
    var reach := (Worker3D.UPPER_ARM + Worker3D.HAND_REACH) * _REACH
    if sideways > 0.0:
        reach *= 0.99
    var out := HAND_OUT + sideways
    return HAND_Y + sqrt(reach * reach - out * out)


## The distance from the hips to the shoulders along the spine.
static func _torso_reach() -> float:
    return Worker3D.LOWER_BACK + Worker3D.UPPER_TORSO - Worker3D.SHOULDER_DROP


## The offset of a shoulder from the hips with the spine (and the chest) at
## this pitch.
static func _shoulder_offset(sign: float, spine: float) -> Vector3:
    var a := deg_to_rad(spine)
    var length := _torso_reach()
    return Vector3(sign * Worker3D.SHOULDER_HALF_WIDTH, length * cos(a), length * sin(a))


## The hips of a straight leg (or thigh) at this angle above the floor, the
## toes (or the knees) resting at Z = 0.
static func _hips(on_knees: bool, angle: float) -> Vector3:
    var b := deg_to_rad(angle)
    var along := Vector3(0, sin(b), -cos(b))
    if on_knees:
        return Vector3(0, KNEE_RADIUS, 0) + along * Worker3D.THIGH
    # NOTE (mristin):
    # The foot stands at a right angle to the shin, so the toes rest on the
    # floor at this offset from the ankle.
    var t := deg_to_rad(angle - 90.0)
    var toe := Vector3(
        0,
        TOE_CENTER.y * cos(t) - TOE_CENTER.z * sin(t),
        TOE_CENTER.y * sin(t) + TOE_CENTER.z * cos(t)
    )
    var ankle := Vector3(0, TOE_RADIUS, 0) - toe
    return ankle + along * (Worker3D.THIGH + Worker3D.SHIN)


## The angle of the straight body above the floor (in degrees) which puts the
## shoulders at this height.
static func _straight_angle(on_knees: bool, shoulder_y: float) -> float:
    var low := -20.0
    var high := 70.0
    for i in range(40):
        var middle := (low + high) / 2.0
        var y := _hips(on_knees, middle).y + _shoulder_offset(1.0, middle - 90.0).y
        if y < shoulder_y:
            low = middle
        else:
            high = middle
    return (low + high) / 2.0


## Set the joints of the arm so that the hand reaches the target, the elbow
## bending back, a little out and up.
static func _reach(
    pose: Dictionary, side: String, sign: float, shoulder: Vector3, hand: Vector3, chest: float
) -> void:
    var upper := Worker3D.UPPER_ARM
    var lower := Worker3D.HAND_REACH
    var to_hand := hand - shoulder
    var distance := clampf(to_hand.length(), absf(upper - lower) + 0.001, (upper + lower) * _REACH)
    var along := to_hand.normalized()
    var hint := Vector3(sign * 0.7, 0.4, 1.0)
    var bend := (hint - along * hint.dot(along)).normalized()
    var a := (upper * upper - lower * lower + distance * distance) / (2.0 * distance)
    var h := sqrt(maxf(0.0, upper * upper - a * a))
    var elbow := shoulder + along * a + bend * h
    var target := shoulder + along * distance

    var arm := (elbow - shoulder) / upper
    var out := asin(clampf(arm.x, -1.0, 1.0))
    var pitch := atan2(-arm.z, -arm.y)
    pose["shoulder_" + side] = rad_to_deg(pitch) - chest
    pose["shoulder_%s_out" % side] = rad_to_deg(out)

    # NOTE (mristin):
    # The forearm in the frame of the upper arm: undo the pitch around X, then
    # the turn out around Z (Godot turns around Z first, then around X).
    var forearm := (target - elbow).normalized()
    var unpitched := forearm.rotated(Vector3.RIGHT, -pitch)
    var local := unpitched.rotated(Vector3.BACK, -out)
    pose["elbow_" + side] = rad_to_deg(atan2(-local.z, -local.y))
    pose["elbow_%s_out" % side] = rad_to_deg(asin(clampf(local.x, -1.0, 1.0)))
