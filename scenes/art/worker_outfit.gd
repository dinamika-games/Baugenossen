class_name WorkerOutfit
extends RefCounted
## Dress the player in the camera picture as a construction worker (DESIGN.md,
## 7): a hard hat on the head and a hi-vis vest on the shoulders, following
## the key points of the pose model.
##
## The player plays in the push-up position, so the clothes are painted in four
## views of it (dev/sprites/worker_templates.py): front_low (the camera on the
## floor in front, straight arms), front_high (the camera looks down at the
## back), three_quarter (the camera at the side; mirrored for the other side)
## and bottom (the bottom of a push-up, the elbows out). Each sprite comes with
## the key points of its view in its pixels (assets/sprites/worker/anchors.json,
## written by dev/sprites/cut_worker.py); [method place] picks the view from
## the key points and maps the sprite's key points onto the player's with a
## similarity: the shoulders carry the vest, smoothed (the key points jitter,
## and the vest shook with them). The helmet follows the player's
## head as the head detector finds it (a box, steadier than the key points of
## the face), smoothed; without a head, the ears or the eyes carry it.
##
## The helmet and the vest are always the upright ones ([constant WORN]),
## straight as worn: the push-up clothes of the other views jumped (the vest
## from the chest to the back) as the view changed. Only until the upright view
## is painted, the clothes follow the view. Upright (in the menus), the
## player wears the upright view, if it is painted; else the helmet of the
## front view, and no vest (the push-up vest does not fit an upright body).
##
## No nodes: [CameraView] draws what this computes.

const ANCHORS := "res://assets/sprites/worker/anchors.json"

## The view whose clothes are always drawn, if it is painted.
const WORN := "upright"

## A key point counts from this confidence (as in the controls; DESIGN.md, 3.3).
const SURE := 0.4

## The COCO indices of RTMPose and the names in the anchors.
const NAMES := {
    0: "nose",
    1: "left_eye",
    2: "right_eye",
    3: "left_ear",
    4: "right_ear",
    5: "left_shoulder",
    6: "right_shoulder",
    7: "left_elbow",
    8: "right_elbow",
    11: "left_hip",
    12: "right_hip",
}

## The pairs of key points which carry the helmet and the vest, the first one
## which the camera sees (and which the view shows) is taken.
const HELMET_PAIRS := [
    ["left_ear", "right_ear"],
    ["left_eye", "right_eye"],
    ["left_ear", "nose"],
    ["right_ear", "nose"],
    ["left_eye", "nose"],
    ["right_eye", "nose"],
]
const VEST_PAIRS := [["left_shoulder", "right_shoulder"]]

## The views: three_quarter when the shoulders look narrow against the head
## (below this share of the distance between the ears), bottom when the elbows
## are wider than the shoulders by this share, front_high when the nose hangs
## below the shoulders by this share of their width.
const NARROW_SHOULDERS := 1.2
const WIDE_ELBOWS := 1.25
const NOSE_BELOW := 0.15

## A new view is taken only after it was seen in this many frames in a row, so
## that the clothes do not flicker between two views.
const VIEW_FRAMES := 6

## Upright: the hips hang below the shoulders by this share of their width, or
## the nose is above them by this share.
const HIPS_BELOW := 0.5
const NOSE_ABOVE := 0.4

## The player's head is the detected head nearest their nose (or ears, eyes),
## at most this many shoulder widths away.
const HEAD_REACH := 1.2
## A head which the detector lost is held this long, in seconds.
const HEAD_HOLD := 0.5
## The smoothing of the head's box (1€ filter, on pixels of the picture): calm
## at rest, quick when the head moves.
const HEAD_CUTOFF := 1.0
const HEAD_BETA := 0.007

## The smoothing of the shoulders which carry the vest (1€ filter, on pixels of
## the picture), as for the head; after a loss of this many seconds, the
## smoothing starts anew.
const SHOULDER_CUTOFF := 1.0
const SHOULDER_BETA := 0.007
const SHOULDER_HOLD := 0.5

## The views: name -> {"points": {name -> Vector2}, "hidden": Array}.
var views := {}
## The size of the (square) sprites, in pixels.
var size := 512.0

var _view := ""
var _candidate := ""
var _candidate_frames := 0
var _head_x := OneEuroFilter.new(HEAD_CUTOFF, HEAD_BETA)
var _head_y := OneEuroFilter.new(HEAD_CUTOFF, HEAD_BETA)
var _head_size := OneEuroFilter.new(HEAD_CUTOFF, HEAD_BETA)
## The smoothed head: its middle and its size (the square root of its area).
var _head := Vector3.ZERO
var _head_at := -INF
## The smoothing of the left and the right shoulder, x and y each.
var _shoulder_filters: Array[OneEuroFilter] = []
var _shoulders_at := -INF


## The outfit with the painted anchors, or null without them.
static func load_default() -> WorkerOutfit:
    if not FileAccess.file_exists(ANCHORS):
        return null
    var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(ANCHORS))
    if not data is Dictionary:
        push_error("Invalid %s" % ANCHORS)
        return null
    return from_anchors(data)


static func from_anchors(data: Dictionary) -> WorkerOutfit:
    var outfit := WorkerOutfit.new()
    outfit.size = float(data["size"])
    for view in data["views"]:
        var points := {}
        for name in data["views"][view]["points"]:
            var xy: Array = data["views"][view]["points"][name]
            points[name] = Vector2(float(xy[0]), float(xy[1]))
        var head: Array = data["views"][view].get("head", [])
        outfit.views[view] = {
            "points": points,
            "hidden": data["views"][view]["hidden"],
            "head":
            (
                Rect2(
                    float(head[0]),
                    float(head[1]),
                    float(head[2]) - float(head[0]),
                    float(head[3]) - float(head[1])
                )
                if head.size() == 4
                else Rect2()
            ),
        }
    return outfit


## Where to draw the clothes over the player, from the key points in the
## picture as it is drawn (mirrored or not), their confidences, the boxes of
## the heads which the detector found (in the same picture) and the time (in
## seconds, for the smoothing): {} if the shoulders are not seen; else {"view",
## "flip" (draw the sprites mirrored), "helmet_view", "vest_view" (the views
## whose sprites to draw, "" for none), "helmet" and "vest" (Transform2D from
## the sprite's pixels to the picture, or null when not seen)}.
func place(points: Array, scores: Array, heads: Array = [], now := 0.0) -> Dictionary:
    var seen := {}
    for index in NAMES:
        if index < points.size() and index < scores.size() and float(scores[index]) >= SURE:
            seen[NAMES[index]] = points[index]
    if not (seen.has("left_shoulder") and seen.has("right_shoulder")):
        return {}
    var smoothed := _smooth_shoulders(seen, now)
    var view := _settle(_pick_view(seen))
    var helmet_view := view
    var vest_view := view
    var flip := _flipped(view, seen)
    if views.has(WORN):
        helmet_view = WORN
        vest_view = WORN
        flip = _flipped(WORN, seen)
    elif not views.has(view):
        if view != "upright" or not views.has("front_low"):
            return {}
        helmet_view = "front_low"
        vest_view = ""
    var fitted := _template(helmet_view, flip, seen)
    var helmet: Variant = _fit_head(helmet_view, flip, seen, heads, now)
    if helmet == null:
        helmet = _fit(HELMET_PAIRS, fitted["points"], fitted["hidden"], seen)
    var vest: Variant = null
    if vest_view != "":
        var body := _template(vest_view, flip, smoothed)
        vest = _fit(VEST_PAIRS, body["points"], body["hidden"], smoothed)
    return {
        "view": view,
        "flip": flip,
        "helmet_view": helmet_view,
        "vest_view": vest_view,
        "helmet": helmet,
        "vest": vest,
    }


## The key points which are seen, with the shoulders smoothed (only the vest
## takes them: the choice of the view needs no lag).
func _smooth_shoulders(seen: Dictionary, now: float) -> Dictionary:
    if _shoulder_filters.is_empty():
        for i in 4:
            _shoulder_filters.append(OneEuroFilter.new(SHOULDER_CUTOFF, SHOULDER_BETA))
    if now - _shoulders_at > SHOULDER_HOLD:
        for filter in _shoulder_filters:
            filter.reset()
    _shoulders_at = now
    var smoothed := seen.duplicate()
    var i := 0
    for name in ["left_shoulder", "right_shoulder"]:
        var point: Vector2 = seen[name]
        smoothed[name] = Vector2(
            _shoulder_filters[i].filter(point.x, now), _shoulder_filters[i + 1].filter(point.y, now)
        )
        i += 2
    return smoothed


## The key points of the view's sprites (mirrored if [param flip]), named after
## the player's sides, and the hidden ones: {"points", "hidden"}.
func _template(view: String, flip: bool, seen: Dictionary) -> Dictionary:
    var template: Dictionary = views[view]["points"]
    var hidden: Array = views[view]["hidden"]
    if flip:
        var mirrored := {}
        for name in template:
            mirrored[name] = Vector2(size - template[name].x, template[name].y)
        template = mirrored
    # NOTE (mristin):
    # A picture which is not mirrored shows the player's left on the right:
    # the mirrored sprite fits with the same names. From the side, though, the
    # camera may be on the other side of the player, which brings the other
    # shoulder near: then the names swap sides.
    var seen_order: float = seen["left_shoulder"].x - seen["right_shoulder"].x
    var template_order: float = template["left_shoulder"].x - template["right_shoulder"].x
    if signf(seen_order) != signf(template_order):
        var swapped := {}
        for name in template:
            swapped[_other_side(name)] = template[name]
        template = swapped
        hidden = hidden.map(_other_side)
    return {"points": template, "hidden": hidden}


## The helmet on the player's head as the detector found it: the sprite's head
## box onto the smoothed head (no turning: the box does not tell it); null
## without a head (seen in the last [constant HEAD_HOLD] seconds).
func _fit_head(view: String, flip: bool, seen: Dictionary, heads: Array, now: float) -> Variant:
    var template: Rect2 = views[view]["head"]
    if template.has_area() and not heads.is_empty():
        var head := _player_head(seen, heads)
        if head.has_area():
            var middle := head.get_center()
            _head = Vector3(
                _head_x.filter(middle.x, now),
                _head_y.filter(middle.y, now),
                _head_size.filter(sqrt(head.get_area()), now)
            )
            _head_at = now
    if not template.has_area() or now - _head_at > HEAD_HOLD:
        return null
    if flip:
        template.position.x = size - template.end.x
    var scale := _head.z / sqrt(template.get_area())
    var origin := Vector2(_head.x, _head.y) - template.get_center() * scale
    return Transform2D(0.0, Vector2(scale, scale), 0.0, origin)


## The detected head of the player: the one nearest their nose (else ears,
## eyes), within reach of the shoulders; an empty box if none.
func _player_head(seen: Dictionary, heads: Array) -> Rect2:
    var left: Vector2 = seen["left_shoulder"]
    var right: Vector2 = seen["right_shoulder"]
    var width := left.distance_to(right)
    var reference := (left + right) / 2.0 - Vector2(0, width / 2.0)
    for names in [["nose"], ["left_ear", "right_ear"], ["left_eye", "right_eye"]]:
        var found: Array = []
        for name in names:
            if seen.has(name):
                found.append(name)
        if not found.is_empty():
            reference = Vector2.ZERO
            for name in found:
                var point: Vector2 = seen[name]
                reference += point
            reference /= float(found.size())
            break
    var best := Rect2()
    var best_distance := HEAD_REACH * width
    for box in heads:
        var head: Rect2 = box
        var distance := head.get_center().distance_to(reference)
        if distance <= best_distance:
            best = head
            best_distance = distance
    return best


## The view which the key points look like.
func _pick_view(seen: Dictionary) -> String:
    var left: Vector2 = seen["left_shoulder"]
    var right: Vector2 = seen["right_shoulder"]
    var width := left.distance_to(right)
    var middle := (left + right) / 2.0
    var one_ear := seen.has("left_ear") != seen.has("right_ear")
    var hips_below := false
    for hip in ["left_hip", "right_hip"]:
        if seen.has(hip) and seen[hip].y - middle.y > HIPS_BELOW * width:
            hips_below = true
    if hips_below or (seen.has("nose") and middle.y - seen["nose"].y > NOSE_ABOVE * width):
        return "upright"
    if seen.has("left_ear") and seen.has("right_ear"):
        var ears: float = seen["left_ear"].distance_to(seen["right_ear"])
        if width < NARROW_SHOULDERS * ears:
            return "three_quarter"
    elif one_ear and seen.has("nose"):
        return "three_quarter"
    if seen.has("left_elbow") and seen.has("right_elbow"):
        var elbows := absf(seen["left_elbow"].x - seen["right_elbow"].x)
        if elbows > WIDE_ELBOWS * absf(left.x - right.x):
            return "bottom"
    if seen.has("nose") and seen["nose"].y - middle.y > NOSE_BELOW * width:
        return "front_high"
    return "front_low"


## Take a new view only after it held for a few frames.
func _settle(view: String) -> String:
    if _view == "" or view == _view:
        _view = view
        _candidate_frames = 0
        return _view
    if view == _candidate:
        _candidate_frames += 1
    else:
        _candidate = view
        _candidate_frames = 1
    if _candidate_frames >= VIEW_FRAMES:
        _view = view
        _candidate_frames = 0
    return _view


## Whether the player shows the other side than the view's sprites: their left
## shoulder on the right (the picture not mirrored), or, from the side, the head
## on the right.
func _flipped(view: String, seen: Dictionary) -> bool:
    var left: Vector2 = seen["left_shoulder"]
    var right: Vector2 = seen["right_shoulder"]
    if view == "three_quarter":
        var head: Vector2 = seen.get("nose", seen.get("left_ear", seen.get("right_ear", left)))
        return head.x > (left.x + right.x) / 2.0
    return left.x > right.x


static func _other_side(name: String) -> String:
    if name.begins_with("left_"):
        return "right_" + name.substr(5)
    if name.begins_with("right_"):
        return "left_" + name.substr(6)
    return name


## The similarity which maps the first pair of key points that is seen (and
## shown in the view) from the sprite onto the picture; null for none.
func _fit(pairs: Array, template: Dictionary, hidden: Array, seen: Dictionary) -> Variant:
    for pair in pairs:
        var a: String = pair[0]
        var b: String = pair[1]
        if hidden.has(a) or hidden.has(b) or not (seen.has(a) and seen.has(b)):
            continue
        var transform: Variant = similarity(template[a], template[b], seen[a], seen[b])
        if transform != null:
            return transform
    return null


## The rotation, uniform scale and shift which maps [param from_a] to
## [param to_a] and [param from_b] to [param to_b]; null if a pair collapses.
static func similarity(from_a: Vector2, from_b: Vector2, to_a: Vector2, to_b: Vector2) -> Variant:
    var from := from_b - from_a
    var to := to_b - to_a
    if from.length() < 1e-3 or to.length() < 1e-3:
        return null
    var scale := to.length() / from.length()
    var angle := to.angle() - from.angle()
    var basis := Transform2D(angle, Vector2(scale, scale), 0.0, Vector2.ZERO)
    return Transform2D(angle, Vector2(scale, scale), 0.0, to_a - basis.basis_xform(from_a))
