extends "res://tests/godot/godot_test.gd"
## Check the validation of the placements and the moves: every reason why a
## placement is rejected, the warnings of a valid placement, that validating
## never changes the site, and the commands which the placements, removals and
## moves make (DESIGN.md, 2.4, 2.5 and 12).

var content: ContentDb
var context := Placement.Context.new()


func _run() -> void:
    content = ContentDb.get_default()
    check(content.errors.is_empty(), "the content loads without errors: %s" % [content.errors])
    _test_offer()
    _test_rejections()
    _test_rejection_order()
    _test_moves()
    _test_warnings()
    _test_validation_leaves_grid_unchanged()
    _test_doorway()
    _test_commands()


func _grid() -> WorldGrid:
    return WorldGrid.new(content, 40, 24)


func _validate(
    grid: WorldGrid, part_id: String, x: int, y: int, mirrored := false, moving := 0
) -> PlacementResult:
    return Placement.validate(
        grid, content.part(part_id), Vector2i(x, y), mirrored, context, moving
    )


func _place(grid: WorldGrid, part_id: String, x: int, y: int, mirrored := false) -> int:
    var command := Placement.place_command(
        grid, content.part(part_id), Vector2i(x, y), mirrored, 0, context
    )
    if command == null or not command.apply(grid):
        return 0
    return command.additions[0].id


func _test_offer() -> void:
    var open := Placement.Context.new()
    check(Placement.check_offer(content.part("wall_stone"), open).ok, "an empty offer has all")
    var limited := Placement.Context.new()
    limited.offered = ["bed_single", "wall_wood"]
    limited.capacity = 3
    check(Placement.check_offer(content.part("bed_single"), limited).ok, "an offered bed")
    check(
        Placement.check_offer(content.part("wall_wood"), limited).ok,
        "a wall as heavy as the capacity"
    )
    var refused := Placement.check_offer(content.part("table_basic"), limited)
    check_equal(refused.reason_key, "ERROR_NOT_OFFERED", "a table which is not offered")
    var heavy := Placement.Context.new()
    heavy.capacity = 3
    var overweight := Placement.check_offer(content.part("wall_stone"), heavy)
    check_equal(overweight.reason_key, "ERROR_OVERWEIGHT", "a stone wall is too heavy")
    check_equal(overweight.params, {"mass": 4, "capacity": 3}, "with the mass and the capacity")
    var both := Placement.Context.new()
    both.offered = ["bed_single"]
    both.capacity = 1
    check_equal(
        Placement.check_offer(content.part("wall_stone"), both).reason_key,
        "ERROR_NOT_OFFERED",
        "the offer is checked before the mass"
    )


func _test_rejections() -> void:
    var grid := _grid()
    var unknown := Placement.validate(grid, null, Vector2i(1, 0), false, context)
    check(not unknown.ok, "an unknown part is invalid")
    check_equal(unknown.reason_key, "ERROR_UNKNOWN_PART", "an unknown part")

    check_equal(
        _validate(grid, "table_basic", 1, 0, true).reason_key,
        "ERROR_CANNOT_MIRROR",
        "a table can not be mirrored"
    )
    check(_validate(grid, "bed_single", 1, 0, true).ok, "a bed can")

    check_equal(
        _validate(grid, "bed_single", 1, 0, false, 99).reason_key,
        "ERROR_NOTHING_THERE",
        "moving a part which is not there"
    )

    var tree := PartInstance.create(grid.allocate_id(), "tree_small", Vector2i(30, 0))
    tree.protected = true
    grid.add_instance(tree)
    var protected := _validate(grid, "tree_small", 20, 0, false, tree.id)
    check_equal(protected.reason_key, "ERROR_PROTECTED", "a protected part can not be moved")
    check_equal(protected.instance_ids, [tree.id] as Array[int], "and is highlighted")

    var out := _validate(grid, "bed_single", 38, 0)
    check_equal(out.reason_key, "ERROR_OUT_OF_BOUNDS", "a bed sticking out of the site")
    check(_validate(grid, "floor_wood", 3, 0).ok, "a floor may lie on the ground")
    check(_validate(grid, "roof_flat", 3, 0).ok, "and so may a roof, put aside")

    var bed := _place(grid, "bed_single", 5, 0)
    var overlap := _validate(grid, "table_basic", 6, 0)
    check_equal(overlap.reason_key, "ERROR_OVERLAP", "a table into a bed")
    check_equal(overlap.instance_ids, [bed] as Array[int], "names the bed")

    var crosses := _validate(grid, "wall_wood", 6, 0)
    check_equal(crosses.reason_key, "ERROR_CROSSES_PART", "a wall through a bed")
    check_equal(crosses.instance_ids, [bed] as Array[int], "names the bed")

    var floating := _validate(grid, "table_basic", 15, 3)
    check_equal(floating.reason_key, "ERROR_UNSUPPORTED", "a floating table")
    check(floating.instance_ids.is_empty(), "highlights nothing")
    check_equal(
        _validate(grid, "wall_wood", 15, 3).reason_key, "ERROR_UNSUPPORTED", "a floating wall"
    )
    check_equal(
        _validate(grid, "floor_wood", 15, 6).reason_key, "ERROR_UNSUPPORTED", "a floating floor"
    )
    check_equal(
        _validate(grid, "beam_wood", 15, 3).reason_key, "ERROR_UNSUPPORTED", "a floating beam"
    )
    check_equal(
        _validate(grid, "lamp_basic", 5, 2).reason_key,
        "ERROR_UNSUPPORTED",
        "a lamp does not stand on a bed"
    )
    check(_validate(grid, "back_wall", 15, 3).ok, "a back wall needs no support")
    check(_validate(grid, "window_basic", 15, 3).ok, "nor does a window")

    var accepted := _validate(grid, "table_basic", 15, 0)
    check(accepted.ok, "a table on the ground")
    check_equal(accepted.reason_key, "", "has no reason")
    check_equal(accepted.warning_key, "", "nor a warning")


func _test_rejection_order() -> void:
    var grid := _grid()
    var heavy := Placement.Context.new()
    heavy.capacity = 1
    check_equal(
        (
            Placement
            . validate(grid, content.part("table_basic"), Vector2i(1, 0), true, heavy)
            . reason_key
        ),
        "ERROR_CANNOT_MIRROR",
        "a light table which can not mirror"
    )
    check_equal(
        (
            Placement
            . validate(grid, content.part("wall_stone"), Vector2i(1, 0), true, heavy)
            . reason_key
        ),
        "ERROR_OVERWEIGHT",
        "the mass is checked before the mirroring"
    )
    check_equal(
        _validate(grid, "table_basic", 39, 5).reason_key,
        "ERROR_OUT_OF_BOUNDS",
        "the bounds are checked before the support"
    )


func _test_moves() -> void:
    var grid := _grid()
    var bed := _place(grid, "bed_single", 5, 0)
    check(_validate(grid, "bed_single", 6, 0, false, bed).ok, "a bed moves over itself")
    check(_validate(grid, "bed_single", 5, 0, true, bed).ok, "and mirrors in place")
    check_equal(
        _validate(grid, "bed_single", 6, 0).reason_key,
        "ERROR_OVERLAP",
        "but a new bed may not overlap it"
    )
    var wall := _place(grid, "wall_wood", 10, 0)
    _place(grid, "floor_wood", 10, 6)
    check(
        _validate(grid, "wall_wood", 12, 0, false, wall).ok,
        "a wall under a floor may move away (the floor is then warned)"
    )
    check_equal(
        _validate(grid, "wall_wood", 12, 3, false, wall).reason_key,
        "ERROR_UNSUPPORTED",
        "a wall may not move into the air"
    )
    check(
        Placement.move_command(grid, 999, Vector2i(1, 0), false, context) == null,
        "moving a missing part makes no command"
    )
    check(
        Placement.move_command(grid, bed, Vector2i(9, 0), false, context) == null,
        "moving into a wall makes no command"
    )
    var command := Placement.move_command(grid, bed, Vector2i(1, 0), true, context)
    check(command != null, "a valid move makes a command")
    check_equal(command.kind, "move", "of the kind move")
    check_equal(command.removals.size(), 1, "removing one part")
    check_equal(command.additions.size(), 1, "adding one part")
    check_equal(command.additions[0].id, bed, "with the same ID")
    check_equal(command.additions[0].anchor, Vector2i(1, 0), "at the new anchor")
    check(command.additions[0].mirrored, "mirrored")
    check_equal(grid.instances[bed].anchor, Vector2i(5, 0), "the command does not move yet")
    check(command.apply(grid), "it applies")
    check_equal(grid.instances[bed].anchor, Vector2i(1, 0), "and the bed moved")
    check_equal(grid.at(WorldGrid.SLOT_CELLS, Vector2i(7, 0)), 0, "its old cells are free")
    check_equal(grid.at(WorldGrid.SLOT_CELLS, Vector2i(3, 1)), bed, "its new cells are taken")


func _test_warnings() -> void:
    var grid := _grid()
    _place(grid, "wall_wood", 4, 0)
    _place(grid, "floor_wood", 4, 6)
    var supported := _validate(grid, "floor_wood", 2, 6)
    check(supported.ok and supported.warning_key == "", "a floor within the overhang")
    _place(grid, "floor_wood", 2, 6)
    var overhang := _validate(grid, "floor_wood", 0, 6)
    check(overhang.ok, "a floor beyond the overhang is allowed")
    check_equal(overhang.warning_key, "ERROR_OVERHANG", "with a warning")
    check_equal(
        _validate(grid, "floor_wood", 8, 6).reason_key,
        "ERROR_UNSUPPORTED",
        "a floor which does not join the run is not"
    )

    var stairs := _validate(grid, "stairs_basic", 20, 0)
    check(stairs.ok, "stairs without a top landing may be placed")
    check_equal(stairs.warning_key, "ERROR_TOP_LANDING", "with a warning")
    var ladder := _validate(grid, "ladder_basic", 30, 0)
    check(ladder.ok, "and so may a ladder")
    check_equal(ladder.warning_key, "ERROR_TOP_LANDING", "with a warning")
    var landed := _validate(grid, "ladder_basic", 5, 0)
    check(landed.ok and landed.warning_key == "", "a ladder up to the floor has no warning")


func _test_validation_leaves_grid_unchanged() -> void:
    var grid := _grid()
    _place(grid, "wall_wood", 4, 0)
    _place(grid, "floor_wood", 4, 6)
    var bed := _place(grid, "bed_single", 10, 0)
    var before := JSON.stringify(grid.to_dict())
    var next_id := grid.next_id
    _validate(grid, "table_basic", 15, 0)
    _validate(grid, "table_basic", 15, 3)
    _validate(grid, "floor_wood", 6, 6)
    _validate(grid, "bed_single", 20, 0, false, bed)
    _validate(grid, "bed_single", 20, 4, true, bed)
    _validate(grid, "bed_single", 11, 0)
    check_equal(JSON.stringify(grid.to_dict()), before, "validating changes nothing")
    check_equal(grid.next_id, next_id, "not even the next ID")
    check_equal(grid.at(WorldGrid.SLOT_CELLS, Vector2i(10, 0)), bed, "the bed is still there")
    check_equal(grid.at(WorldGrid.SLOT_CELLS, Vector2i(20, 0)), 0, "and nowhere else")


func _test_commands() -> void:
    var grid := _grid()
    check(
        (
            Placement.place_command(
                grid, content.part("table_basic"), Vector2i(5, 4), false, 0, context
            )
            == null
        ),
        "an invalid placement makes no command"
    )
    var command := Placement.place_command(
        grid, content.part("bed_single"), Vector2i(5, 0), true, 2, context
    )
    check(command != null, "a valid placement makes a command")
    check_equal(command.kind, "place", "of the kind place")
    check(command.removals.is_empty(), "which removes nothing")
    check_equal(command.additions.size(), 1, "and adds one part")
    var added := command.additions[0]
    check_equal(added.id, grid.next_id, "with the next ID")
    check_equal(added.definition_id, "bed_single", "of the kind")
    check(added.mirrored, "mirrored")
    check_equal(added.colour_variant, 2, "in its colour")
    check(grid.instances.is_empty(), "the command does not place yet")
    check(command.apply(grid), "it applies")
    check_equal(grid.sorted_ids(), [added.id] as Array[int], "and the bed is there")
    check(not grid.instances[added.id].protected, "a placed part is not protected")

    check(Placement.remove_command(grid, 99) == null, "removing a missing part makes no command")
    var remove := Placement.remove_command(grid, added.id)
    check(remove != null, "removing a part makes a command")
    check_equal(remove.kind, "remove", "of the kind remove")
    check(remove.additions.is_empty(), "which adds nothing")
    check(remove.removals[0].same_as(grid.instances[added.id]), "and removes the bed")
    check(remove.removals[0] != grid.instances[added.id], "as a copy")
    check(grid.instances.has(added.id), "the command does not remove yet")
    check(remove.apply(grid), "it applies")
    check(grid.instances.is_empty(), "and the bed is gone")


## A door keeps the cell on each side free along its height (a player put a
## chair right next to the door).
func _test_doorway() -> void:
    var grid := _grid()
    var door := _place(grid, "door_wood", 10, 0)
    for x in [9, 10]:
        var result := _validate(grid, "chair_basic", x, 0)
        check_equal(result.reason_key, "ERROR_DOORWAY", "no chair in the doorway at %d" % x)
        check_equal(result.instance_ids, [door] as Array[int], "and the door is highlighted")
    check(_validate(grid, "chair_basic", 8, 0).ok, "a cell away is fine")
    check(_validate(grid, "chair_basic", 11, 0).ok, "on both sides")
    check(_validate(grid, "chair_basic", 10, 4).reason_key != "ERROR_DOORWAY", "above the door")
    check(_validate(grid, "grass_patch", 9, 0).ok, "grass on the ground is no obstacle")
    check(_validate(grid, "bed_single", 7, 0).reason_key == "ERROR_DOORWAY", "a bed up to it")
    var chair := _place(grid, "chair_basic", 12, 0)
    var blocked := _validate(grid, "door_wood", 12, 0)
    check_equal(blocked.reason_key, "ERROR_DOORWAY", "a door is not put next to a chair")
    check_equal(blocked.instance_ids, [chair] as Array[int], "which is highlighted")
    check(_validate(grid, "door_wood", 10, 0, false, door).ok, "the door may stay where it is")
