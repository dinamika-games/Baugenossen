extends "res://tests/godot/godot_test.gd"
## Check the painted sprites (DESIGN.md, 7, and CONTRIBUTING.md, "Sprites"):
## every part of data/parts.json has its sprite in assets/parts/, every
## resident of data/residents.json in assets/sprites/, the colour variants are
## counted and picked round, the tiles of the ground are found, a missing
## sprite is null (the placeholder art draws instead), the textures are
## cached, and a sprite box keeps its margins.


func _run() -> void:
    _test_every_part_painted()
    _test_every_resident_painted()
    _test_variants()
    _test_missing()
    _test_cache()
    _test_box()


func _test_every_part_painted() -> void:
    var content := ContentDb.get_default()
    check(content.part_order.size() > 20, "the catalogue has its parts")
    for id in content.part_order:
        var visual_id := content.part(id).visual_id
        var file := "res://assets/parts/%s.png" % visual_id
        check(FileAccess.file_exists(file), "%s has its painting %s" % [id, file])
        check(Sprites.part(visual_id) != null, "and its sprite loads (%s)" % id)
        check(Sprites.variant_count(visual_id) >= 1, "with at least one variant (%s)" % id)


func _test_every_resident_painted() -> void:
    var content := ContentDb.get_default()
    var listed: Variant = Json.parse(FileAccess.get_file_as_string("res://data/residents.json"))
    var residents: Array = listed["residents"] if listed is Dictionary else []
    check(residents.size() >= 10, "the residents are listed")
    check_equal(residents.size(), content.residents.size(), "and every one is loaded")
    for resident in residents:
        var id := str(resident["id"])
        var file := "res://assets/sprites/resident_%s.png" % id
        check(FileAccess.file_exists(file), "%s has the painting %s" % [id, file])
        var texture := Sprites.sprite("resident_" + id)
        check(texture != null, "and the sprite of %s loads" % id)
        if texture != null:
            check(texture.get_height() > 0 and texture.get_width() > 0, "%s is not empty" % id)


func _test_variants() -> void:
    check_equal(Sprites.variant_count("back_wall"), 3, "the back wall is painted in 3 colours")
    check_equal(Sprites.variant_count("tree_small"), 3, "the small tree in 3")
    check_equal(Sprites.variant_count("tree_large"), 3, "the large tree in 3")
    check_equal(Sprites.variant_count("bed_single"), 1, "the bed in one")
    check_equal(
        Sprites.part("back_wall", 0).resource_path, "res://assets/parts/back_wall.png", "variant 0"
    )
    check_equal(
        Sprites.part("back_wall", 1).resource_path,
        "res://assets/parts/back_wall_1.png",
        "variant 1"
    )
    check_equal(
        Sprites.part("back_wall", 2).resource_path,
        "res://assets/parts/back_wall_2.png",
        "variant 2"
    )
    check_equal(Sprites.part("back_wall", 3), Sprites.part("back_wall", 0), "the variants go round")
    check_equal(Sprites.part("back_wall", -1), Sprites.part("back_wall", 2), "also backwards")
    check_equal(
        Sprites.part("bed_single", 4),
        Sprites.part("bed_single", 0),
        "an unpainted variant is the first"
    )
    var plains := Sprites.variants("ground_tile")
    check_equal(plains.size(), 6, "the ground is painted in 6 plain tiles")
    check_equal(Sprites.variants("ground_find").size(), 20, "and 20 with a find")
    check_equal(
        plains[0].resource_path, "res://assets/sprites/ground_tile.png", "the first is the sprite"
    )
    check_equal(
        plains[5].resource_path, "res://assets/sprites/ground_tile_5.png", "then the numbered ones"
    )


func _test_missing() -> void:
    check_equal(Sprites.variant_count("unicorn_stable"), 0, "an unpainted part has no variant")
    check(Sprites.part("unicorn_stable") == null, "and no sprite")
    check(Sprites.part("unicorn_stable", 2) == null, "in no variant")
    check(Sprites.sprite("unicorn") == null, "a missing sprite is null")
    check(Sprites.variants("unicorn").is_empty(), "and has no variants")
    check(Sprites.load_texture("res://assets/sprites/nothing.png") == null, "a missing file, too")
    check(Sprites.box("unicorn", 10.0) == null, "and a box without a sprite")


func _test_cache() -> void:
    var first := Sprites.sprite("crane_hook")
    check(first != null, "the hook is painted")
    check(Sprites.sprite("crane_hook") == first, "and loaded once")
    check(
        Sprites.load_texture("res://assets/sprites/crane_hook.png") == first,
        "by its path, the same texture"
    )


func _test_box() -> void:
    var box := Sprites.box("speech_bubble", 36.0)
    check(box != null, "the speech bubble is a box")
    if box == null:
        return
    check(box.texture == Sprites.sprite("speech_bubble"), "of its sprite")
    for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
        check_equal(box.get_texture_margin(side), 36.0, "which keeps its margin %d" % side)
    check_equal(box.content_margin_left, 28.0, "the default content margin across")
    check_equal(box.content_margin_top, 10.0, "and up and down")
    var card := Sprites.box("card_paper", 60.0, Vector2(12, 8))
    check(card != null, "the card is a box")
    if card != null:
        check_equal(card.content_margin_right, 12.0, "with its own content margin across")
        check_equal(card.content_margin_bottom, 8.0, "and up and down")
