extends "res://tests/godot/godot_test.gd"
## Check the hard hat and the vest over the player in the camera picture
## (DESIGN.md, 7; [WorkerOutfit]): every view of the painted outfit is
## recognized from its own key points, its sprites land on the player's key
## points, the other side is drawn mirrored, a short glimpse of another view
## does not switch, and without the shoulders nothing is drawn.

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


func _run() -> void:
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
    check(not bool(placed.get("flip", true)), "%s is not flipped" % view)
    for piece in ["helmet", "vest"]:
        var transform: Variant = placed.get(piece)
        check(transform != null, "the %s of %s is placed" % [piece, view])
        if transform == null:
            continue
        var shoulder: Vector2 = outfit.views[view]["points"]["left_shoulder"]
        var expected := Vector2(100, 40) + shoulder * 0.75
        check(
            (transform * shoulder).distance_to(expected) < 1.0,
            "the %s of %s lands on the player (%s)" % [piece, view, transform * shoulder]
        )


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
        var shoulder: Vector2 = outfit.views["front_high"]["points"]["left_shoulder"]
        var mirrored := Vector2(outfit.size - shoulder.x, shoulder.y)
        var expected := Vector2(100, 40) + mirrored * 0.75
        check(
            (vest * mirrored).distance_to(expected) < 1.0, "the mirrored vest lands on the player"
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
