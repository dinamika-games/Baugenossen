class_name OutfitLooks
extends RefCounted
## Draw the looks the player earned (see [Recognition]) over the worker's
## clothes in the camera picture, with the transforms which [WorkerOutfit]
## placed the clothes with, so they follow the helmet and the vest:
## * the master builder wears the master's helmet with its golden band
##   (assets/sprites/worker/helmet_master_<view>.png, see [method helmet_sprite]),
## * the journeyman wears the red neckerchief in the views it is painted for
##   (neckerchief_<view>.png: upright, and at the bottom of a push-up, where
##   the chin is seen),
## * Vera's flower sits on the side of the helmet and Amina's patch on the vest
##   at the left shoulder (the stickers look_helmet_flower.png and
##   look_vest_patch.png),
## * Fatima's headlamp sits on the front of the helmet and Maya's paintbrushes
##   in a pocket on the vest at the other shoulder (look_helmet_lamp.png and
##   look_vest_brushes.png).
## Without a painted sprite, a look is drawn as a simple vector shape (the
## neckerchief only upright).

## The bounds of the painted helmets (their opaque pixels), by sprite ID.
static var _bounds := {}


## The sprite of the helmet to wear in the view: the master's, if the player
## earned it and it is painted for the view, else the worker's.
static func helmet_sprite(view: String, looks: Dictionary) -> String:
    var master := "worker/helmet_master_" + view
    if looks.has("golden_band") and Sprites.sprite(master) != null:
        return master
    return "worker/helmet_" + view


## Draw the looks; [param placed] comes from [method WorkerOutfit.place]. The
## caller draws the helmet of [method helmet_sprite] itself.
static func draw(
    canvas: CanvasItem, outfit: WorkerOutfit, placed: Dictionary, looks: Dictionary, tint: Color
) -> void:
    var flip := bool(placed["flip"])
    var helmet_id := helmet_sprite(str(placed["helmet_view"]), looks)
    var painted_band := helmet_id.contains("master")
    if (
        placed["helmet"] != null
        and (
            looks.has("helmet_flower")
            or looks.has("helmet_lamp")
            or (looks.has("golden_band") and not painted_band)
        )
    ):
        var helmet := _helmet_bounds(helmet_id)
        if helmet.has_area():
            if flip:
                helmet.position.x = outfit.size - helmet.end.x
            canvas.draw_set_transform_matrix(placed["helmet"])
            if looks.has("golden_band") and not painted_band:
                _draw_band(canvas, helmet, tint)
            if looks.has("helmet_lamp"):
                _draw_lamp(canvas, helmet, tint)
            if looks.has("helmet_flower"):
                _draw_flower(canvas, helmet, flip, tint)
    var vest_view := str(placed["vest_view"])
    if placed["vest"] != null and vest_view != "" and outfit.views.has(vest_view):
        var points: Dictionary = outfit.views[vest_view]["points"]
        var a: Vector2 = points["left_shoulder"]
        var b: Vector2 = points["right_shoulder"]
        if flip:
            a.x = outfit.size - a.x
            b.x = outfit.size - b.x
        canvas.draw_set_transform_matrix(placed["vest"])
        if looks.has("neckerchief"):
            var kerchief := Sprites.sprite("worker/neckerchief_" + vest_view)
            if kerchief != null:
                var whole := Rect2(Vector2.ZERO, Vector2.ONE * outfit.size)
                canvas.draw_texture_rect(kerchief, PartArt.flipped(whole, flip), false, tint)
            elif vest_view == "upright":
                _draw_neckerchief(canvas, a, b, tint)
        # NOTE (mristin):
        # The vest drawn, not the view of the body: the vest is the upright one
        # in every view, and the patch jumped from the chest to the shoulder
        # whenever the view changed.
        var upright := vest_view == "upright"
        if looks.has("vest_patch"):
            _draw_patch(canvas, a if a.x < b.x else b, a.distance_to(b), upright, tint)
        if looks.has("vest_brushes"):
            _draw_brushes(canvas, b if a.x < b.x else a, a.distance_to(b), upright, tint)
    canvas.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


## The opaque bounds of the sprite, in its pixels; empty without it.
static func _helmet_bounds(id: String) -> Rect2:
    if _bounds.has(id):
        return _bounds[id]
    var result := Rect2()
    var texture := Sprites.sprite(id)
    if texture != null:
        var image := texture.get_image()
        if image != null:
            if image.is_compressed():
                image.decompress()
            result = Rect2(image.get_used_rect())
    _bounds[id] = result
    return result


## A golden band around the helmet, just above the brim.
static func _draw_band(canvas: CanvasItem, helmet: Rect2, tint: Color) -> void:
    var band := Rect2(
        helmet.position + Vector2(helmet.size.x * 0.1, helmet.size.y * 0.55),
        Vector2(helmet.size.x * 0.8, helmet.size.y * 0.12)
    )
    canvas.draw_rect(band, Color("d4a017") * tint)
    canvas.draw_rect(band, Color("7a5a00") * tint, false, 2.0)


## A flower stuck in the helmet's side, the way the helmet faces.
static func _draw_flower(canvas: CanvasItem, helmet: Rect2, flip: bool, tint: Color) -> void:
    var side := 0.2 if flip else 0.8
    var middle := helmet.position + Vector2(helmet.size.x * side, helmet.size.y * 0.3)
    var sticker := Sprites.sprite("worker/look_helmet_flower")
    if sticker != null:
        # NOTE (mristin):
        # The bunch is painted leaning right, its stems at the bottom left:
        # mirrored on the left side of the helmet.
        var size := Vector2.ONE * helmet.size.x * 0.4
        var rect := Rect2(middle - size / 2.0, size)
        canvas.draw_texture_rect(sticker, PartArt.flipped(rect, flip), false, tint)
        return
    var radius := helmet.size.x * 0.06
    for i in range(5):
        var angle := TAU * i / 5.0
        canvas.draw_circle(
            middle + Vector2(cos(angle), sin(angle)) * radius, radius * 0.8, Color("e05a8a") * tint
        )
    canvas.draw_circle(middle, radius * 0.6, Color("f2c14e") * tint)


## Fatima's headlamp on the front of the helmet, just above the brim.
static func _draw_lamp(canvas: CanvasItem, helmet: Rect2, tint: Color) -> void:
    var middle := helmet.position + Vector2(helmet.size.x * 0.5, helmet.size.y * 0.55)
    var sticker := Sprites.sprite("worker/look_helmet_lamp")
    if sticker != null:
        var size := Vector2.ONE * helmet.size.x * 0.4
        canvas.draw_texture_rect(sticker, Rect2(middle - size / 2.0, size), false, tint)
        return
    var radius := helmet.size.x * 0.08
    canvas.draw_circle(middle, radius, Color("2f5d3a") * tint)
    canvas.draw_circle(middle, radius * 0.55, Color("fff4c0") * tint)


## Maya's paintbrushes in a pocket, at the other shoulder than the patch (on
## the chest of the upright vest, else on the top of the shoulder).
static func _draw_brushes(
    canvas: CanvasItem, shoulder: Vector2, width: float, upright: bool, tint: Color
) -> void:
    var middle := shoulder + (Vector2(-0.24, 0.24) if upright else Vector2(-0.08, -0.06)) * width
    var side := width * (0.22 if upright else 0.16)
    var sticker := Sprites.sprite("worker/look_vest_brushes")
    if sticker != null:
        var size := Vector2.ONE * side
        canvas.draw_texture_rect(sticker, Rect2(middle - size / 2.0, size), false, tint)
        return
    var pocket := Rect2(middle + Vector2(-0.4, 0.0) * side, Vector2(0.8, 0.45) * side)
    canvas.draw_line(
        middle + Vector2(-0.15, 0.1) * side,
        middle + Vector2(-0.25, -0.4) * side,
        Color("3f88c5") * tint,
        side * 0.1
    )
    canvas.draw_line(
        middle + Vector2(0.15, 0.1) * side,
        middle + Vector2(0.2, -0.45) * side,
        Color("5aa469") * tint,
        side * 0.1
    )
    canvas.draw_rect(pocket, Color("f2a51a") * tint)


## The cooperative's patch: a round badge with a little house, on the chest
## of the upright vest, else on the top of the shoulder (the vests of the
## push-up views, of which the camera sees little more).
static func _draw_patch(
    canvas: CanvasItem, shoulder: Vector2, width: float, upright: bool, tint: Color
) -> void:
    var middle := shoulder + (Vector2(0.24, 0.24) if upright else Vector2(0.08, -0.06)) * width
    var radius := width * (0.1 if upright else 0.075)
    var sticker := Sprites.sprite("worker/look_vest_patch")
    if sticker != null:
        var size := Vector2.ONE * radius * 2.0
        canvas.draw_texture_rect(sticker, Rect2(middle - size / 2.0, size), false, tint)
        return
    canvas.draw_circle(middle, radius, Color("2e5e8c") * tint)
    canvas.draw_arc(middle, radius, 0.0, TAU, 24, Color("f4ead6") * tint, radius * 0.15)
    var house := PackedVector2Array(
        [
            middle + Vector2(-0.45, 0.45) * radius,
            middle + Vector2(-0.45, -0.05) * radius,
            middle + Vector2(0.0, -0.5) * radius,
            middle + Vector2(0.45, -0.05) * radius,
            middle + Vector2(0.45, 0.45) * radius,
        ]
    )
    canvas.draw_colored_polygon(house, Color("f4ead6") * tint)


## The journeyman's red neckerchief, under the chin between the shoulders.
static func _draw_neckerchief(canvas: CanvasItem, a: Vector2, b: Vector2, tint: Color) -> void:
    var middle := (a + b) / 2.0
    var width := a.distance_to(b)
    var top := middle.y - width * 0.12
    var knot := PackedVector2Array(
        [
            Vector2(middle.x - width * 0.16, top),
            Vector2(middle.x + width * 0.16, top),
            Vector2(middle.x, top + width * 0.3),
        ]
    )
    canvas.draw_colored_polygon(knot, Color("b0242a") * tint)
    canvas.draw_circle(Vector2(middle.x, top + width * 0.04), width * 0.04, Color("7a1418") * tint)
