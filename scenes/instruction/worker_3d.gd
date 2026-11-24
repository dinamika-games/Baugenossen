class_name Worker3D
extends Node3D
## A toy-like 3D construction worker for the instruction (DESIGN.md, 7, "The
## instruction"), built from simple shapes: a yellow hard hat, an orange
## hi-vis vest with silver stripes over a grey T-shirt, blue work trousers and
## brown boots.
##
## The joints are plain Node3D pivots; the poses (see [PushUpPoses]) set their
## rotations around X in degrees, the turns of the arms out around Z, and the
## position and the roll of the hips. The worker faces -Z, and its right side
## is +X.

const THIGH := 0.36
const SHIN := 0.34
const UPPER_ARM := 0.2
const FOREARM := 0.19
## From the elbow to the middle of the hand.
const HAND_REACH := FOREARM + 0.035
const TORSO := 0.46
const LOWER_BACK := 0.2
const UPPER_TORSO := TORSO - LOWER_BACK
## The shoulders sit this much below the top of the chest.
const SHOULDER_DROP := 0.03
const SHOULDER_HALF_WIDTH := 0.2
const HIP_HALF_WIDTH := 0.09

## The radii of the knees and the hands, and the box of the boot around its
## ankle, for keeping them above the floor.
const _KNEE_RADIUS := 0.066
const _HAND_RADIUS := 0.062
const _FOOT_CENTER := Vector3(0, -0.03, -0.05)
const _FOOT_HALF := Vector3(0.05, 0.0325, 0.11)

const SKIN := Color(0.84, 0.64, 0.48)
const HAIR := Color(0.2, 0.13, 0.08)
const SHIRT := Color(0.55, 0.57, 0.6)
const VEST := Color(1.0, 0.45, 0.08)
const STRIPE := Color(0.86, 0.88, 0.9)
const TROUSERS := Color(0.16, 0.25, 0.45)
const BOOTS := Color(0.38, 0.24, 0.12)
const HAT := Color(1.0, 0.8, 0.1)

## The keys of a pose which move the hips, and the property each sets.
const _HIPS_KEYS := {
    "hips_x": "position:x",
    "hips_y": "position:y",
    "hips_z": "position:z",
    "hips_roll": "rotation_degrees:z",
}

## The joints by name, e.g., "hips", "spine", "shoulder_r".
var joints := {}

var _materials := {}

# NOTE (mristin):
# We animate the poses ourselves instead of with a Tween, so that we can keep
# the worker above the floor in the very same step. A Tween runs after our
# _process, so the lift would always lag a frame behind, and the feet would
# dip into the floor while kneeling down.
var _from := {}
var _to := {}
var _duration := 0.0
var _elapsed := 0.0
var _transition := Tween.TRANS_SINE
var _easing := Tween.EASE_IN_OUT


func _ready() -> void:
    _build()


func _process(delta: float) -> void:
    if not _to.is_empty():
        _elapsed += delta
        var t := clampf(_elapsed / _duration, 0.0, 1.0)
        var k: float = Tween.interpolate_value(0.0, 1.0, t, 1.0, _transition, _easing)
        var pose := {}
        for key in _to:
            pose[key] = lerpf(_from[key], _to[key], k)
        _apply(pose)
        if t >= 1.0:
            _to = {}

    _keep_above_floor()


## Whether the worker is still moving to the pose of [method pose_to].
func is_moving() -> bool:
    return not _to.is_empty()


## Move all the joints smoothly to the pose (see [PushUpPoses]) in the given
## time.
func pose_to(
    pose: Dictionary, duration: float, transition := Tween.TRANS_SINE, easing := Tween.EASE_IN_OUT
) -> void:
    if duration <= 0.0:
        set_pose(pose)
        return

    _from = {}
    for key in pose:
        var target: Variant = _target_of(key)
        if target != null:
            _from[key] = float(target[0].get_indexed(target[1]))
    _to = {}
    for key in _from:
        _to[key] = float(pose[key])
    _duration = duration
    _elapsed = 0.0
    _transition = transition
    _easing = easing


## Set the pose at once.
func set_pose(pose: Dictionary) -> void:
    _to = {}
    _apply(pose)
    _keep_above_floor()


## The middle of a hand ("l" or "r") in the frame of the worker's parent.
func hand_position(side: String) -> Vector3:
    var elbow: Node3D = joints["elbow_" + side]
    return _in_parent(elbow, Vector3(0, -HAND_REACH, 0))


## The middle of the toes of a boot ("l" or "r") in the frame of the worker's
## parent.
func toe_position(side: String) -> Vector3:
    return _in_parent(joints["ankle_" + side], PushUpPoses.TOE_CENTER)


## The middle between the shoulders in the frame of the worker's parent.
func shoulders_middle() -> Vector3:
    var left: Node3D = joints["shoulder_l"]
    var right: Node3D = joints["shoulder_r"]
    return (_in_parent(left, Vector3.ZERO) + _in_parent(right, Vector3.ZERO)) / 2.0


func _in_parent(joint: Node3D, point: Vector3) -> Vector3:
    return transform * (global_transform.affine_inverse() * (joint.global_transform * point))


## Lift the whole worker just enough that no boot, knee or hand sinks into the
## floor (at y = 0 of the parent).
##
## The poses only set the joints, and in between two poses (e.g., while
## kneeling down) the feet would dip below the floor. We never lower the
## worker, so that the poses which already rest on the floor stay as they are.
func _keep_above_floor() -> void:
    var lowest := INF
    for side in ["l", "r"]:
        lowest = minf(lowest, _height_of(joints["knee_" + side], Vector3.ZERO) - _KNEE_RADIUS)
        var hand := Vector3(0, -HAND_REACH, 0)
        lowest = minf(lowest, _height_of(joints["elbow_" + side], hand) - _HAND_RADIUS)

        var ankle: Node3D = joints["ankle_" + side]
        lowest = minf(lowest, _height_of(ankle, PushUpPoses.TOE_CENTER) - PushUpPoses.TOE_RADIUS)
        for x in [-1.0, 1.0]:
            for y in [-1.0, 1.0]:
                for z in [-1.0, 1.0]:
                    var corner := _FOOT_CENTER + _FOOT_HALF * Vector3(x, y, z)
                    lowest = minf(lowest, _height_of(ankle, corner))

    # NOTE (mristin):
    # A millimetre of slack, so that the solved poses which touch the floor
    # exactly are not lifted by the rounding.
    position.y = maxf(0.0, -lowest - 0.001)


## Get the height of a point given in the frame of a joint, as if the worker
## stood at y = 0, i.e., without our own lift.
func _height_of(joint: Node3D, point: Vector3) -> float:
    return (global_transform.affine_inverse() * (joint.global_transform * point)).y


func _apply(pose: Dictionary) -> void:
    for key in pose:
        var target: Variant = _target_of(key)
        if target != null:
            target[0].set_indexed(target[1], float(pose[key]))


## Map a key of a pose to the node and the property which it animates.
func _target_of(key: String) -> Variant:
    if _HIPS_KEYS.has(key):
        return [joints["hips"], _HIPS_KEYS[key]]
    if key.ends_with("_out") and joints.has(key.trim_suffix("_out")):
        return [joints[key.trim_suffix("_out")], "rotation_degrees:z"]
    if joints.has(key):
        return [joints[key], "rotation_degrees:x"]
    push_warning("Worker3D: unknown pose key %s" % key)
    return null


func _material(color: Color) -> StandardMaterial3D:
    if not _materials.has(color):
        var material := StandardMaterial3D.new()
        material.albedo_color = color
        material.roughness = 0.75
        _materials[color] = material
    return _materials[color]


func _joint(joint_name: String, parent: Node3D, offset: Vector3) -> Node3D:
    var joint := Node3D.new()
    joint.name = joint_name
    joint.position = offset
    parent.add_child(joint)
    joints[joint_name] = joint
    return joint


func _part(
    parent: Node3D,
    mesh: Mesh,
    color: Color,
    offset: Vector3,
    stretch := Vector3.ONE,
    tilt := Vector3.ZERO
) -> MeshInstance3D:
    var part := MeshInstance3D.new()
    part.mesh = mesh
    part.material_override = _material(color)
    part.position = offset
    part.scale = stretch
    part.rotation_degrees = tilt
    parent.add_child(part)
    return part


static func _capsule(radius: float, height: float) -> CapsuleMesh:
    var mesh := CapsuleMesh.new()
    mesh.radius = radius
    mesh.height = maxf(height, radius * 2.0)
    return mesh


static func _sphere(radius: float, hemisphere := false) -> SphereMesh:
    var mesh := SphereMesh.new()
    mesh.radius = radius
    # NOTE (mristin):
    # A hemisphere is as high as its radius, its flat side at its position.
    mesh.height = radius * (1.0 if hemisphere else 2.0)
    mesh.is_hemisphere = hemisphere
    return mesh


static func _box(size: Vector3) -> BoxMesh:
    var mesh := BoxMesh.new()
    mesh.size = size
    return mesh


static func _cylinder(radius: float, height: float) -> CylinderMesh:
    var mesh := CylinderMesh.new()
    mesh.top_radius = radius
    mesh.bottom_radius = radius
    mesh.height = height
    return mesh


func _build() -> void:
    var hips := _joint("hips", self, Vector3(0, THIGH + SHIN + 0.06, 0))

    # The seat of the trousers.
    _part(hips, _sphere(0.13), TROUSERS, Vector3(0, 0.0, 0.01), Vector3(1.25, 0.8, 0.9))

    var spine := _joint("spine", hips, Vector3.ZERO)
    _build_torso(spine)

    for side in ["l", "r"]:
        var side_sign := 1.0 if side == "r" else -1.0
        _build_leg(hips, side, side_sign)


func _build_torso(spine: Node3D) -> void:
    # NOTE (mristin):
    # The lower back and the chest are separate joints, as in the captain of
    # Bird Dog, though the push-ups keep the chest in line with the spine.
    _part(
        spine,
        _capsule(0.14, LOWER_BACK + 0.12),
        VEST,
        Vector3(0, LOWER_BACK * 0.5, 0),
        Vector3(1.25, 1, 0.85)
    )
    # The belt.
    _part(
        spine,
        _cylinder(0.165, 0.05),
        Color(0.25, 0.17, 0.1),
        Vector3(0, 0.0, 0),
        Vector3(1.22, 1, 0.88)
    )

    var chest := _joint("chest", spine, Vector3(0, LOWER_BACK, 0))
    _part(
        chest,
        _capsule(0.16, UPPER_TORSO + 0.14),
        VEST,
        Vector3(0, UPPER_TORSO * 0.5, 0),
        Vector3(1.3, 1, 0.85)
    )
    # The silver stripes around the vest, one on the belly and one on the chest.
    _part(spine, _cylinder(0.168, 0.035), STRIPE, Vector3(0, 0.1, 0), Vector3(1.24, 1, 0.88))
    _part(
        chest,
        _cylinder(0.172, 0.035),
        STRIPE,
        Vector3(0, UPPER_TORSO * 0.45, 0),
        Vector3(1.3, 1, 0.86)
    )
    # The grey T-shirt shows at the neck.
    _part(chest, _cylinder(0.07, 0.03), SHIRT, Vector3(0, UPPER_TORSO + 0.05, 0))

    var neck := _joint("neck", chest, Vector3(0, UPPER_TORSO + 0.02, 0))
    _part(neck, _capsule(0.055, 0.12), SKIN, Vector3(0, 0.03, 0))
    _build_head(_joint("head", neck, Vector3(0, 0.06, 0)))

    for side in ["l", "r"]:
        var side_sign := 1.0 if side == "r" else -1.0
        _build_arm(chest, side, side_sign)


func _build_head(head: Node3D) -> void:
    var center := Vector3(0, 0.13, 0)
    _part(head, _sphere(0.15), SKIN, center)

    # The short hair covers the back and the sides; the face looks to -Z.
    _part(head, _sphere(0.152), HAIR, center + Vector3(0, 0.0, 0.035), Vector3(1.0, 0.9, 0.92))

    _part(head, _sphere(0.03), SKIN.darkened(0.08), center + Vector3(0, -0.01, -0.15))
    # NOTE (mristin):
    # The eyes are painted on, like those of a toy figure: flat black ovals
    # which lie on the face, each with a tiny flat highlight. Round eyes which
    # stick out look spooky.
    for x in [-0.052, 0.052]:
        var on_face := Vector3(x, 0.03, -sqrt(0.15 * 0.15 - x * x - 0.03 * 0.03))
        var tilt := Vector3(rad_to_deg(asin(0.03 / 0.15)), rad_to_deg(-asin(x / 0.15)), 0)
        _part(
            head,
            _sphere(0.02),
            Color(0.08, 0.06, 0.05),
            center + on_face * 0.995,
            Vector3(0.8, 1.15, 0.12),
            tilt
        )
        _part(
            head,
            _sphere(0.0055),
            Color.WHITE,
            center + on_face * 1.003 + Vector3(0.005, 0.009, 0),
            Vector3(1.0, 1.0, 0.2),
            tilt
        )

    # The hard hat: a dome with a brim, wider at the front.
    _part(head, _sphere(0.158, true), HAT, center + Vector3(0, 0.035, 0.0))
    _part(head, _cylinder(0.172, 0.016), HAT, center + Vector3(0, 0.04, -0.015), Vector3(1, 1, 1.1))


func _build_arm(chest: Node3D, side: String, side_sign: float) -> void:
    var shoulder := _joint(
        "shoulder_" + side,
        chest,
        Vector3(side_sign * SHOULDER_HALF_WIDTH, UPPER_TORSO - SHOULDER_DROP, 0)
    )
    # The vest covers the shoulder; the sleeve of the T-shirt the upper arm.
    _part(shoulder, _sphere(0.078), VEST, Vector3.ZERO)
    _part(shoulder, _capsule(0.068, UPPER_ARM + 0.1), SHIRT, Vector3(0, -UPPER_ARM * 0.5, 0))

    var elbow := _joint("elbow_" + side, shoulder, Vector3(0, -UPPER_ARM, 0))
    _part(elbow, _capsule(0.056, FOREARM + 0.06), SKIN, Vector3(0, -FOREARM * 0.5, 0))
    # A work glove.
    _part(
        elbow,
        _sphere(0.058),
        Color(0.86, 0.72, 0.42),
        Vector3(0, -HAND_REACH, 0),
        Vector3(0.9, 1.1, 0.7)
    )


func _build_leg(hips: Node3D, side: String, side_sign: float) -> void:
    var hip := _joint("hip_" + side, hips, Vector3(side_sign * HIP_HALF_WIDTH, 0, 0))
    _part(hip, _capsule(0.082, THIGH + 0.12), TROUSERS, Vector3(0, -THIGH * 0.5, 0))

    var knee := _joint("knee_" + side, hip, Vector3(0, -THIGH, 0))
    _part(knee, _capsule(0.066, SHIN + 0.08), TROUSERS, Vector3(0, -SHIN * 0.5, 0))

    # The boot, with its round toe cap.
    var ankle := _joint("ankle_" + side, knee, Vector3(0, -SHIN, 0))
    _part(ankle, _box(_FOOT_HALF * 2.0), BOOTS, _FOOT_CENTER)
    _part(ankle, _sphere(PushUpPoses.TOE_RADIUS), BOOTS, PushUpPoses.TOE_CENTER)
