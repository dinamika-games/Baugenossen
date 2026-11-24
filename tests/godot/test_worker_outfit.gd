extends "res://tests/godot/godot_test.gd"
## Check the hard hat and the vest over the player in the camera picture
## (DESIGN.md, 7; [WorkerOutfit]): every view of the painted outfit is
## recognized from its own key points, its sprites land on the player's key
## points, the other side is drawn mirrored, a short glimpse of another view
## does not switch, and without the shoulders nothing is drawn. The helmet sits
## on the player's head as the head detector finds it (not another person's),
## calmly, held for a moment when the detector misses it; upright, the player
## wears the upright view, or the front helmet and no vest until it is painted.
## The looks the player earned are painted for it: the master's helmet in
## every view, the neckerchief upright and at the bottom, and the stickers.

const INDEX := {
    "nose": 0,
    "left_eye": 1,
    "right_eye": 2,
    "left_ear": 3,
    "right_ear": 4,
    "left_shoulder": 5,
    "right_shoulder": 6,
    "left_elbow": 7,
    "right_elbow": 8,
    "left_wrist": 9,
    "right_wrist": 10,
    "left_hip": 11,
    "right_hip": 12,
}

## The key points which carry the vest and the helmet.
const SHOULDERS := ["left_shoulder", "right_shoulder"]
const FACE := ["left_ear", "right_ear", "left_eye", "right_eye", "nose"]


func _run() -> void:
    _test_looks()
    var outfit := WorkerOutfit.load_default()
    check(outfit != null, "the anchors of the outfit load")
    if outfit == null:
        return
    for view in ["front_low", "front_high", "three_quarter", "bottom"]:
        check(outfit.views.has(view), "the outfit has the view %s" % view)
        for piece in ["helmet", "vest"]:
            check(
                Sprites.sprite("worker/%s_%s" % [piece, view]) != null,
                "the %s of %s is painted" % [piece, view]
            )
    for view in outfit.views:
        _test_view(view)
    _test_mirrored()
    _test_settles()
    _test_without_shoulders()
    _test_helmet_on_detected_head()
    _test_head_is_smoothed_and_held()
    _test_vest_is_smoothed()
    _test_upright()


## The key points of a view in a picture: its template's points, moved and
## scaled (as a player further away), with the hidden ones unsure.
func _body(outfit: WorkerOutfit, view: String, flip := false) -> Array:
    var points: Array = []
    var scores: Array = []
    points.resize(17)
    scores.resize(17)
    for i in range(17):
        points[i] = Vector2.ZERO
        scores[i] = 0.0
    var template: Dictionary = outfit.views[view]["points"]
    for name in template:
        var at: Vector2 = template[name]
        if flip:
            at.x = outfit.size - at.x
        points[INDEX[name]] = Vector2(100, 40) + at * 0.75
        scores[INDEX[name]] = 0.0 if outfit.views[view]["hidden"].has(name) else 0.9
    return [points, scores]


func _test_view(view: String) -> void:
    var outfit := WorkerOutfit.load_default()
    var body := _body(outfit, view)
    var placed := outfit.place(body[0], body[1])
    check(placed.get("view", "") == view, "the key points of %s look like %s" % [view, view])
    var template: Dictionary = outfit.views[view]["points"]
    # NOTE (mristin):
    # The upright clothes, worn in every view, are mirrored when the shoulders
    # are, as from the side, where the camera sees the near shoulder first.
    var flipped: bool = (
        outfit.views.has("upright") and template["left_shoulder"].x > template["right_shoulder"].x
    )
    check_equal(bool(placed.get("flip", not flipped)), flipped, "the flip of %s" % view)
    for piece in ["helmet", "vest"]:
        var transform: Variant = placed.get(piece)
        check(transform != null, "the %s of %s is placed" % [piece, view])
        if transform == null:
            continue
        var drawn: String = placed["%s_view" % piece]
        var names := SHOULDERS if piece == "vest" else FACE
        check(
            _lands(outfit, drawn, flipped, transform, names, body),
            "the %s of %s (drawn as %s) lands on the player" % [piece, view, drawn]
        )


## Whether one of [param names] of the drawn view's sprite (mirrored if
## [param flip]) lands on one of them in the player's [param body] (the names
## may swap sides when the drawn view faces the other way).
func _lands(
    outfit: WorkerOutfit,
    drawn: String,
    flip: bool,
    transform: Transform2D,
    names: Array,
    body: Array
) -> bool:
    for name in names:
        var at: Vector2 = outfit.views[drawn]["points"][name]
        if flip:
            at.x = outfit.size - at.x
        for other in names:
            if float(body[1][INDEX[other]]) < 0.5:
                continue
            if (transform * at).distance_to(body[0][INDEX[other]]) < 1.0:
                return true
    return false


func _test_mirrored() -> void:
    var outfit := WorkerOutfit.load_default()
    var body := _body(outfit, "front_high", true)
    # NOTE (mristin):
    # In a picture which is not mirrored, the player's left shoulder is on the
    # right: the template flipped, with the same names.
    var points: Array = body[0]
    var scores: Array = body[1]
    var placed := outfit.place(points, scores)
    check(placed.get("view", "") == "front_high", "the other side is still front_high")
    check(bool(placed.get("flip", false)), "and drawn mirrored")
    var vest: Variant = placed.get("vest")
    check(vest != null, "the mirrored vest is placed")
    if vest != null:
        check(
            _lands(outfit, placed["vest_view"], true, vest, SHOULDERS, body),
            "the mirrored vest lands on the player"
        )


func _test_settles() -> void:
    var outfit := WorkerOutfit.load_default()
    var low := _body(outfit, "front_low")
    var high := _body(outfit, "front_high")
    check(outfit.place(low[0], low[1])["view"] == "front_low", "the first view is taken at once")
    check(outfit.place(high[0], high[1])["view"] == "front_low", "a glimpse of another view waits")
    for i in range(WorkerOutfit.VIEW_FRAMES):
        outfit.place(high[0], high[1])
    check(outfit.place(high[0], high[1])["view"] == "front_high", "a view which holds is taken")


func _test_without_shoulders() -> void:
    var outfit := WorkerOutfit.load_default()
    var body := _body(outfit, "front_low")
    var scores: Array = body[1]
    scores[5] = 0.1
    check(outfit.place(body[0], scores).is_empty(), "without the shoulders, no clothes")


## The head box of the view in the picture of [method _body].
func _head_in_picture(outfit: WorkerOutfit, view: String) -> Rect2:
    var head: Rect2 = outfit.views[view]["head"]
    return Rect2(Vector2(100, 40) + head.position * 0.75, head.size * 0.75)


func _test_helmet_on_detected_head() -> void:
    var outfit := WorkerOutfit.load_default()
    for view in ["front_low", "front_high", "three_quarter", "bottom"]:
        check(outfit.views[view]["head"].has_area(), "the head of %s is known" % view)
    var body := _body(outfit, "front_low")
    var head := _head_in_picture(outfit, "front_low")
    # NOTE (mristin):
    # Someone else stands far to the side, and the player's head is found a
    # little lower than the template's.
    var player := Rect2(head.position + Vector2(0, 12), head.size)
    var other := Rect2(Vector2(900, 40), head.size)
    var placed := outfit.place(body[0], body[1], [other, player], 1.0)
    var helmet: Variant = placed.get("helmet")
    check(helmet != null, "the helmet is placed on a detected head")
    if helmet == null:
        return
    var template: Rect2 = outfit.views[_worn(outfit, "front_low")]["head"]
    check(
        (helmet * template.get_center()).distance_to(player.get_center()) < 0.5,
        "on the player's head, not the other one (%s)" % (helmet * template.get_center())
    )
    var scale := sqrt(player.get_area() / template.get_area())
    check(absf(helmet.get_scale().x - scale) < 0.01, "as large as the head")
    check(absf(helmet.get_rotation()) < 1e-4, "upright, without the wobble of the face")


func _test_head_is_smoothed_and_held() -> void:
    var outfit := WorkerOutfit.load_default()
    var body := _body(outfit, "front_low")
    var head := _head_in_picture(outfit, "front_low")
    var template: Rect2 = outfit.views[_worn(outfit, "front_low")]["head"]
    var lowest := INF
    var highest := -INF
    var time := 0.0
    for frame in range(90):
        time = frame / 30.0
        # NOTE (mristin):
        # The detector's box jitters by 6 pixels up and down from frame to
        # frame while the player holds still.
        var shaken := Rect2(head.position + Vector2(0, 6 if frame % 2 == 0 else -6), head.size)
        var placed := outfit.place(body[0], body[1], [shaken], time)
        if frame >= 60:
            var y: float = (placed["helmet"] * template.get_center()).y
            lowest = minf(lowest, y)
            highest = maxf(highest, y)
    check(highest - lowest < 3.0, "the jitter is smoothed (%.1f of 12 pixels)" % (highest - lowest))
    var held := outfit.place(body[0], body[1], [], time + 0.3)
    check(
        (held["helmet"] * template.get_center()).distance_to(head.get_center()) < 4.0,
        "a head missed for a moment is held"
    )
    var lost := outfit.place(body[0], body[1], [], time + 1.0)
    check(
        _lands(outfit, lost["helmet_view"], false, lost["helmet"], FACE, body),
        "a head lost for long falls back to the ears"
    )


func _test_vest_is_smoothed() -> void:
    var outfit := WorkerOutfit.load_default()
    var body := _body(outfit, "front_low")
    var shoulder: Vector2 = outfit.views[_worn(outfit, "front_low")]["points"]["left_shoulder"]
    var lowest := INF
    var highest := -INF
    for frame in range(90):
        # NOTE (mristin):
        # The shoulders jitter by 6 pixels up and down from frame to frame
        # while the player holds still.
        var points: Array = body[0].duplicate()
        var shift := Vector2(0, 6 if frame % 2 == 0 else -6)
        points[5] += shift
        points[6] += shift
        var placed := outfit.place(points, body[1], [], frame / 30.0)
        if frame >= 60:
            var y: float = (placed["vest"] * shoulder).y
            lowest = minf(lowest, y)
            highest = maxf(highest, y)
    check(highest - lowest < 3.0, "the vest is calm (%.1f of 12 pixels)" % (highest - lowest))
    var expected: Vector2 = body[0][5]
    var placed := outfit.place(body[0], body[1], [], 5.0)
    check(
        (placed["vest"] * shoulder).distance_to(expected) < 1.0,
        "after a loss, the vest sits on the shoulders at once"
    )


## The view whose clothes are drawn: the upright one, once it is painted.
func _worn(outfit: WorkerOutfit, view: String) -> String:
    return "upright" if outfit.views.has("upright") else view


func _test_upright() -> void:
    var outfit := WorkerOutfit.load_default()
    var points: Array = []
    var scores: Array = []
    for i in range(17):
        points.append(Vector2.ZERO)
        scores.append(0.0)
    # NOTE (mristin):
    # Standing: the head above the shoulders, the hips below them.
    var standing := {
        0: Vector2(256, 145),
        3: Vector2(210, 131),
        4: Vector2(302, 131),
        5: Vector2(165, 225),
        6: Vector2(347, 225),
        11: Vector2(210, 420),
        12: Vector2(302, 420),
    }
    for index in standing:
        points[index] = standing[index]
        scores[index] = 0.9
    var placed := outfit.place(points, scores, [Rect2(199, 67, 114, 118)], 0.0)
    check_equal(placed.get("view", ""), "upright", "a standing player is upright")
    if outfit.views.has("upright"):
        check_equal(placed["vest_view"], "upright", "and wears the upright vest")
        check(placed["vest"] != null, "which is placed")
    else:
        check_equal(placed["helmet_view"], "front_low", "and wears the front helmet")
        check_equal(placed["vest_view"], "", "but no push-up vest")
        check(placed["vest"] == null, "so none is placed")
    check(placed["helmet"] != null, "the helmet sits on the head")


func _test_looks() -> void:
    var master := {"golden_band": true}
    for view in ["front_low", "front_high", "three_quarter", "bottom", "upright"]:
        check_equal(
            OutfitLooks.helmet_sprite(view, {}), "worker/helmet_" + view, "the worker's helmet"
        )
        var helmet := OutfitLooks.helmet_sprite(view, master)
        check_equal(helmet, "worker/helmet_master_" + view, "a master wears the master's")
        check(Sprites.sprite(helmet) != null, "the master's helmet of %s is painted" % view)
    check_equal(
        OutfitLooks.helmet_sprite("sideways", master),
        "worker/helmet_sideways",
        "without a painted master's helmet, the worker's"
    )
    for id in [
        "neckerchief_upright",
        "neckerchief_bottom",
        "look_helmet_flower",
        "look_vest_patch",
        "look_helmet_lamp",
        "look_vest_brushes",
    ]:
        check(Sprites.sprite("worker/" + id) != null, "%s is painted" % id)
