extends "res://tests/godot/godot_test.gd"
## Check the atomic edits and their history: an edit applies wholly or not at
## all, a removal must match the part on the site, an edit is undone by its
## inverse, and the history undoes, redoes and branches, keeps a failed undo or
## redo where it was, and forgets the oldest edits beyond its limit (DESIGN.md,
## 2.4 and 12).

var content: ContentDb
var context := Placement.Context.new()


func _run() -> void:
    content = ContentDb.get_default()
    check(content.errors.is_empty(), "the content loads without errors: %s" % [content.errors])
    _test_apply_and_revert()
    _test_apply_rejects()
    _test_atomic_move()
    _test_inverse()
    _test_history_basics()
    _test_branching()
    _test_failed_execute_keeps_redo()
    _test_failed_undo_and_redo()
    _test_limit()
    _test_clear()


func _grid() -> WorldGrid:
    return WorldGrid.new(content, 40, 24)


func _parts(grid: WorldGrid) -> String:
    return JSON.stringify(grid.to_dict()["instances"])


func _place_command(grid: WorldGrid, part_id: String, x: int, y: int) -> EditCommand:
    return Placement.place_command(grid, content.part(part_id), Vector2i(x, y), false, 0, context)


func _test_apply_and_revert() -> void:
    var grid := _grid()
    var emitted := [0]
    grid.changed.connect(_count_signal.bind(emitted))
    var command := _place_command(grid, "table_basic", 3, 0)
    check(command.apply(grid), "a placement applies")
    check_equal(emitted[0], 1, "and tells the grid changed")
    var id: int = command.additions[0].id
    check(grid.instances[id] != command.additions[0], "the grid holds a copy of the part")
    command.additions[0].anchor = Vector2i(30, 0)
    check_equal(grid.instances[id].anchor, Vector2i(3, 0), "changing the command changes nothing")
    command.additions[0].anchor = Vector2i(3, 0)
    check(command.revert(grid), "the placement reverts")
    check(grid.instances.is_empty(), "and the site is empty again")
    check_equal(emitted[0], 2, "which the grid tells, too")
    check(not command.revert(grid), "a second revert has nothing to remove")
    check(command.apply(grid), "the placement applies again")
    check_equal(grid.sorted_ids(), [id] as Array[int], "with the same ID")


func _count_signal(counter: Array) -> void:
    counter[0] = int(counter[0]) + 1


func _test_apply_rejects() -> void:
    var grid := _grid()
    var first := _place_command(grid, "bed_single", 5, 0)
    first.apply(grid)
    var bed: int = first.additions[0].id
    var before := _parts(grid)
    var next_id := grid.next_id
    var emitted := [0]
    grid.changed.connect(_count_signal.bind(emitted))

    var twice := EditCommand.new(
        "place", [], [PartInstance.create(bed, "lamp_basic", Vector2i(20, 0))]
    )
    check(not twice.apply(grid), "an addition with an ID in use does not apply")
    var unknown := EditCommand.new(
        "place", [], [PartInstance.create(50, "nothing", Vector2i(20, 0))]
    )
    check(not unknown.apply(grid), "an addition of an unknown part does not apply")
    var outside := EditCommand.new(
        "place", [], [PartInstance.create(50, "lamp_basic", Vector2i(40, 0))]
    )
    check(not outside.apply(grid), "an addition outside the site does not apply")
    var crossing := EditCommand.new(
        "place", [], [PartInstance.create(50, "wall_wood", Vector2i(6, 0))]
    )
    check(not crossing.apply(grid), "an addition through a bed does not apply")
    var missing := EditCommand.new(
        "remove", [PartInstance.create(77, "lamp_basic", Vector2i(20, 0))], []
    )
    check(not missing.apply(grid), "removing a missing part does not apply")
    var moved: PartInstance = grid.instances[bed].duplicate_instance()
    moved.anchor = Vector2i(9, 0)
    var stale := EditCommand.new("remove", [moved], [])
    check(not stale.apply(grid), "removing a part which is elsewhere does not apply")
    var flipped: PartInstance = grid.instances[bed].duplicate_instance()
    flipped.mirrored = true
    check(
        not EditCommand.new("remove", [flipped], []).apply(grid),
        "nor one which is mirrored differently"
    )
    var renamed: PartInstance = grid.instances[bed].duplicate_instance()
    renamed.definition_id = "bench_basic"
    check(not EditCommand.new("remove", [renamed], []).apply(grid), "nor one of another kind")
    var recoloured: PartInstance = grid.instances[bed].duplicate_instance()
    recoloured.colour_variant = 2
    var removal_then_clash := (
        EditCommand
        . new(
            "remove",
            [recoloured],
            [
                PartInstance.create(60, "lamp_basic", Vector2i(20, 0)),
                PartInstance.create(61, "lamp_basic", Vector2i(20, 0)),
            ]
        )
    )
    check(
        not removal_then_clash.apply(grid),
        "an edit whose last addition clashes with its first does not apply"
    )
    check_equal(_parts(grid), before, "and every rejected edit leaves the site as it was")
    check_equal(grid.next_id, next_id, "with the same next ID")
    check_equal(emitted[0], 0, "and does not tell about a change")
    check(
        EditCommand.new("remove", [recoloured], []).apply(grid),
        "the colour does not matter for a removal"
    )
    check(grid.instances.is_empty(), "the bed is removed")
    check_equal(emitted[0], 1, "which the grid tells")


func _test_atomic_move() -> void:
    var grid := _grid()
    var command := _place_command(grid, "bed_single", 5, 0)
    command.apply(grid)
    var bed: int = command.additions[0].id
    var table_command := _place_command(grid, "table_basic", 20, 0)
    table_command.apply(grid)
    var before := _parts(grid)
    var target: PartInstance = grid.instances[bed].duplicate_instance()
    target.anchor = Vector2i(19, 0)
    var into_table := EditCommand.new("move", [grid.instances[bed].duplicate_instance()], [target])
    check(not into_table.apply(grid), "a move into a table does not apply")
    check_equal(_parts(grid), before, "and the bed stays where it was")
    check_equal(grid.at(WorldGrid.SLOT_CELLS, Vector2i(5, 0)), bed, "with its cells")
    var onto_itself: PartInstance = grid.instances[bed].duplicate_instance()
    onto_itself.anchor = Vector2i(6, 0)
    var shift := EditCommand.new("move", [grid.instances[bed].duplicate_instance()], [onto_itself])
    check(shift.apply(grid), "a move overlapping its old place applies")
    check_equal(grid.instances[bed].anchor, Vector2i(6, 0), "the bed moved by one")
    check_equal(grid.at(WorldGrid.SLOT_CELLS, Vector2i(5, 0)), 0, "its old cell is free")
    check_equal(grid.at(WorldGrid.SLOT_CELLS, Vector2i(8, 1)), bed, "its new cell is taken")
    check(shift.revert(grid), "the move reverts")
    check_equal(grid.instances[bed].anchor, Vector2i(5, 0), "back to where it was")
    check_equal(grid.at(WorldGrid.SLOT_CELLS, Vector2i(8, 1)), 0, "freeing the new cell")


func _test_inverse() -> void:
    var a := PartInstance.create(1, "lamp_basic", Vector2i(1, 0))
    var b := PartInstance.create(1, "lamp_basic", Vector2i(2, 0))
    var command := EditCommand.new("move", [a], [b])
    var inverse := command.inverse()
    check_equal(inverse.kind, "move", "the inverse keeps the kind")
    check(inverse.removals[0] == b and inverse.additions[0] == a, "and swaps the parts")
    var twice := inverse.inverse()
    check(twice.removals[0] == a and twice.additions[0] == b, "inverting twice is the original")


func _test_history_basics() -> void:
    var grid := _grid()
    var history := CommandHistory.new()
    check(not history.can_undo() and not history.can_redo(), "a new history is empty")
    check_equal(history.size(), 0, "of size 0")
    check(not history.undo(grid), "there is nothing to undo")
    check(not history.redo(grid), "nor to redo")
    check(not history.execute(null, grid), "no command is no edit")
    check_equal(history.size(), 0, "and is not remembered")
    var empty := _parts(grid)
    check(history.execute(_place_command(grid, "table_basic", 1, 0), grid), "a placement")
    var one := _parts(grid)
    check(history.can_undo() and not history.can_redo(), "can be undone")
    check_equal(history.size(), 1, "the history has one edit")
    check(history.undo(grid), "undo")
    check_equal(_parts(grid), empty, "undo restores the empty site")
    check(not history.can_undo() and history.can_redo(), "which can be redone")
    check_equal(history.size(), 0, "the undone edit does not count")
    check(history.redo(grid), "redo")
    check_equal(_parts(grid), one, "redo restores the table")
    check(not history.redo(grid), "and there is nothing more to redo")


func _test_branching() -> void:
    var grid := _grid()
    var history := CommandHistory.new()
    history.execute(_place_command(grid, "table_basic", 1, 0), grid)
    var a := _parts(grid)
    history.execute(_place_command(grid, "table_basic", 5, 0), grid)
    var ab := _parts(grid)
    history.execute(_place_command(grid, "table_basic", 9, 0), grid)
    history.undo(grid)
    history.undo(grid)
    check_equal(_parts(grid), a, "two undos go back to the first table")
    check(history.redo(grid), "one redo")
    check_equal(_parts(grid), ab, "brings back the second table")
    check(history.can_redo(), "and the third can still be redone")
    check(history.execute(_place_command(grid, "bed_single", 20, 0), grid), "a new branch")
    check(not history.can_redo(), "forgets the third table")
    check(not history.redo(grid), "which can not be redone")
    check_equal(grid.at(WorldGrid.SLOT_CELLS, Vector2i(9, 0)), 0, "and is not on the site")
    check_equal(history.size(), 3, "the history has the two tables and the bed")
    history.undo(grid)
    history.undo(grid)
    history.undo(grid)
    check(grid.instances.is_empty(), "three undos empty the site")
    check(not history.can_undo(), "and there is nothing more to undo")
    for i in range(3):
        check(history.redo(grid), "redo %d of the new branch" % (i + 1))
    check_equal(grid.instances.size(), 3, "the new branch is back")
    check(grid.at(WorldGrid.SLOT_CELLS, Vector2i(20, 0)) != 0, "with the bed")


func _test_failed_execute_keeps_redo() -> void:
    var grid := _grid()
    var history := CommandHistory.new()
    history.execute(_place_command(grid, "table_basic", 1, 0), grid)
    history.undo(grid)
    var clash := EditCommand.new(
        "place", [], [PartInstance.create(90, "lamp_basic", Vector2i(45, 0))]
    )
    check(not history.execute(clash, grid), "an edit which does not apply")
    check(history.can_redo(), "does not clear the redo")
    check(not history.execute(null, grid), "nor does no edit")
    check(history.can_redo(), "the redo is still there")
    check(history.redo(grid), "and works")


func _test_failed_undo_and_redo() -> void:
    var grid := _grid()
    var history := CommandHistory.new()
    history.execute(_place_command(grid, "table_basic", 1, 0), grid)
    var table: int = grid.sorted_ids()[0]
    # NOTE: the table is moved behind the history's back.
    var moved := grid.remove_instance(table)
    moved.anchor = Vector2i(10, 0)
    grid.add_instance(moved)
    check(not history.undo(grid), "an undo whose part was changed elsewhere fails")
    check(history.can_undo(), "and stays in the history")
    check(grid.instances.has(table), "the table is not removed")
    grid.remove_instance(table)
    moved.anchor = Vector2i(1, 0)
    grid.add_instance(moved)
    check(history.undo(grid), "once the table is back, the undo works")
    check(grid.instances.is_empty(), "and removes it")
    grid.add_instance(PartInstance.create(70, "bed_single", Vector2i(0, 0)))
    check(not history.redo(grid), "a redo whose place is taken fails")
    check(history.can_redo(), "and stays redoable")
    check_equal(grid.sorted_ids(), [70] as Array[int], "the site keeps only the bed")
    grid.remove_instance(70)
    check(history.redo(grid), "once the place is free, the redo works")
    check_equal(grid.instances[table].anchor, Vector2i(1, 0), "and the table is back")


func _test_limit() -> void:
    var grid := WorldGrid.new(content, 200, 24)
    var history := CommandHistory.new()
    var edits := CommandHistory.LIMIT + 5
    for x in range(edits):
        history.execute(_place_command(grid, "lamp_basic", x, 0), grid)
    check_equal(grid.instances.size(), edits, "more edits than the limit")
    check_equal(history.size(), CommandHistory.LIMIT, "the history keeps exactly the limit")
    var undone := 0
    while history.undo(grid):
        undone += 1
    check_equal(undone, CommandHistory.LIMIT, "so only the limit can be undone")
    check_equal(grid.instances.size(), 5, "the oldest edits stay")
    for x in range(5):
        check(grid.at(WorldGrid.SLOT_CELLS, Vector2i(x, 0)) != 0, "the lamp at %d stays" % x)
    check_equal(grid.at(WorldGrid.SLOT_CELLS, Vector2i(5, 0)), 0, "the sixth lamp is undone")
    var redone := 0
    while history.redo(grid):
        redone += 1
    check_equal(redone, CommandHistory.LIMIT, "and redone")
    check_equal(grid.instances.size(), edits, "every lamp is back")


func _test_clear() -> void:
    var grid := _grid()
    var history := CommandHistory.new()
    history.execute(_place_command(grid, "table_basic", 1, 0), grid)
    history.execute(_place_command(grid, "table_basic", 5, 0), grid)
    history.undo(grid)
    history.clear()
    check(not history.can_undo() and not history.can_redo(), "a cleared history is empty")
    check_equal(history.size(), 0, "of size 0")
    check_equal(grid.instances.size(), 1, "clearing does not change the site")
