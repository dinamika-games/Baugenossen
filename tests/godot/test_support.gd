extends "res://tests/godot/godot_test.gd"
## Check the simplified structural rules: what furniture, walls, beams, floors
## and roofs stand on, the overhang of a run of floor edges from its anchors,
## the stairs and the ladders with both landings, the table lamp on a table,
## chains of support, and that
## removing a support reports every part it carried (DESIGN.md, 2.5 and 12).
##
## The parts are put into the grid without validation, so that the evaluator
## sees exactly the layouts under test.

var content: ContentDb


func _run() -> void:
    content = ContentDb.get_default()
    check(content.errors.is_empty(), "the content loads without errors: %s" % [content.errors])
    _test_base()
    _test_walls()
    _test_beams()
    _test_spans()
    _test_overhang_limit()
    _test_span_on_beam()
    _test_stairs_and_ladders()
    _test_chains()
    _test_on_table()
    _test_report()


func _grid() -> WorldGrid:
    return WorldGrid.new(content, 40, 24)


func _add(grid: WorldGrid, part_id: String, x: int, y: int, mirrored := false) -> int:
    var instance := PartInstance.create(grid.allocate_id(), part_id, Vector2i(x, y), mirrored)
    grid.add_instance(instance)
    return instance.id


## A table carries the table lamp on its top, and nothing else; a floating
## table carries nothing. Standing on a usable table, the lamp is usable.
func _test_on_table() -> void:
    var grid := _grid()
    var table := _add(grid, "table_basic", 4, 0)
    var lamp := _add(grid, "lamp_basic", 5, 2)
    var street := _add(grid, "lamp_street", 4, 2)
    var floating := _add(grid, "table_basic", 20, 3)
    var lamp_up := _add(grid, "lamp_basic", 20, 5)
    var report := SupportEvaluator.evaluate(grid)
    check(report.is_supported(table), "a table on the ground")
    check(report.is_supported(lamp), "carries a table lamp on its top")
    check(not report.is_supported(street), "but not a street lamp")
    check(not report.is_supported(lamp_up), "a floating table carries no lamp")
    check(not report.is_supported(floating), "and stands on nothing")
    var analysis := SiteAnalysis.analyse(grid)
    check(analysis.is_usable(table), "the table can be used")
    check(analysis.is_usable(lamp), "and so can the lamp on it")
    check(not analysis.is_usable(lamp_up), "not the lamp on the floating table")

    var beside := _grid()
    _add(beside, "table_basic", 4, 0)
    _add(beside, "table_basic", 6, 0)
    var across := _add(beside, "lamp_basic", 5, 2)
    report = SupportEvaluator.evaluate(beside)
    check(report.is_supported(across), "a lamp on one table of two side by side")
    var valid := Placement.validate(
        beside, content.part("lamp_basic"), Vector2i(6, 2), false, Placement.Context.new()
    )
    check(valid.ok, "the crane can put a lamp on a table")


func _test_base() -> void:
    var grid := _grid()
    var ground := _add(grid, "bed_single", 1, 0)
    _add(grid, "wall_wood", 10, 0)
    _add(grid, "wall_wood", 16, 0)
    for x in [10, 12, 14]:
        _add(grid, "floor_wood", x, 6)
    var upstairs := _add(grid, "bed_single", 11, 6)
    var floating := _add(grid, "table_basic", 20, 3)
    var on_bed := _add(grid, "lamp_basic", 1, 2)
    var back := _add(grid, "back_wall", 25, 5)
    var window := _add(grid, "window_basic", 30, 10)
    var grass := _add(grid, "grass_patch", 4, 0)
    var report := SupportEvaluator.evaluate(grid)
    check(report.is_supported(ground), "a bed on the ground")
    check(report.is_supported(upstairs), "a bed on a supported floor")
    check(report.is_supported(grass), "grass on the ground")
    check(not report.is_supported(floating), "a floating table")
    check_equal(str(report.problems.get(floating, "")), "ERROR_UNSUPPORTED", "is reported")
    check(not report.is_supported(on_bed), "a lamp on a bed (furniture carries nothing)")
    check(report.is_supported(back), "a back wall in the air needs nothing")
    check(report.is_supported(window), "nor does a window")
    check(not report.problems.has(back) and not report.problems.has(window), "no problems")

    var partly := _grid()
    _add(partly, "wall_wood", 4, 0)
    _add(partly, "floor_wood", 2, 6)
    _add(partly, "floor_wood", 4, 6)
    var hanging := _add(partly, "bed_single", 4, 6)
    var fitting := _add(partly, "chair_basic", 2, 6)
    report = SupportEvaluator.evaluate(partly)
    check(not report.is_supported(hanging), "a bed needs every cell of its bottom row on support")
    check(report.is_supported(fitting), "a chair on the floor")

    var roof := _grid()
    _add(roof, "wall_wood", 4, 0)
    _add(roof, "wall_wood", 8, 0)
    _add(roof, "roof_flat", 4, 6)
    _add(roof, "roof_flat", 6, 6)
    var on_roof := _add(roof, "table_basic", 5, 6)
    report = SupportEvaluator.evaluate(roof)
    check(report.is_supported(on_roof), "a table stands on a supported roof")


func _test_walls() -> void:
    var grid := _grid()
    var ground := _add(grid, "wall_wood", 4, 0)
    var stacked := _add(grid, "wall_short", 4, 6)
    var on_top := _add(grid, "wall_wood", 4, 8)
    var floating := _add(grid, "wall_wood", 20, 3)
    var on_floating := _add(grid, "wall_short", 20, 9)
    _add(grid, "floor_wood", 2, 6)
    _add(grid, "floor_wood", 4, 6)
    var at_floor_left := _add(grid, "wall_wood", 5, 6)
    var at_floor_end := _add(grid, "wall_wood", 6, 6)
    var beyond := _add(grid, "wall_wood", 7, 6)
    var report := SupportEvaluator.evaluate(grid)
    check(report.is_supported(ground), "a wall on the ground")
    check(report.is_supported(stacked), "a short wall on a wall")
    check(report.is_supported(on_top), "a wall on the short wall")
    check(not report.is_supported(floating), "a floating wall")
    check(not report.is_supported(on_floating), "a wall on a floating wall")
    check(report.is_supported(at_floor_left), "a wall standing on a floor")
    check(report.is_supported(at_floor_end), "a wall at the end of a floor")
    check(not report.is_supported(beyond), "a wall one cell beyond the floor")

    var door := _grid()
    var door_id := _add(door, "door_wood", 4, 0)
    var lintel := _add(door, "wall_short", 4, 4)
    report = SupportEvaluator.evaluate(door)
    check(report.is_supported(door_id), "a door on the ground")
    check(report.is_supported(lintel), "a short wall on the door")


func _test_beams() -> void:
    var grid := _grid()
    _add(grid, "wall_wood", 10, 0)
    var left_end := _add(grid, "beam_wood", 10, 2)
    var right_end := _add(grid, "beam_wood", 6, 3)
    var loose := _add(grid, "beam_wood", 11, 5)
    var ground := _add(grid, "beam_wood", 20, 0)
    var on_beam := _add(grid, "beam_wood", 21, 1)
    var lamp := _add(grid, "lamp_basic", 12, 3)
    var wall_on_beam := _add(grid, "wall_short", 22, 2)
    var wall_at_beam_end := _add(grid, "wall_short", 25, 2)
    var wall_beyond_beam := _add(grid, "wall_short", 26, 2)
    var report := SupportEvaluator.evaluate(grid)
    check(report.is_supported(left_end), "a beam fixed to a wall at its left end")
    check(report.is_supported(right_end), "a beam fixed to a wall at its right end")
    check(not report.is_supported(loose), "a beam whose end misses the wall")
    check(report.is_supported(ground), "a beam on the ground")
    check(report.is_supported(on_beam), "a beam on a beam")
    check(report.is_supported(lamp), "a lamp on a beam")
    check(report.is_supported(wall_on_beam), "a wall on a beam")
    check(report.is_supported(wall_at_beam_end), "a wall at the right end of a beam")
    check(not report.is_supported(wall_beyond_beam), "a wall beyond the beam")
    check(
        SupportEvaluator.surface_supported(grid, report, Vector2i(13, 3)), "the beam is a surface"
    )
    check(not SupportEvaluator.surface_supported(grid, report, Vector2i(14, 3)), "beyond it not")
    check(SupportEvaluator.surface_supported(grid, report, Vector2i(30, 0)), "the ground is")


func _test_spans() -> void:
    var grid := _grid()
    _add(grid, "wall_wood", 2, 0)
    _add(grid, "wall_wood", 30, 0)
    var roofs: Array[int] = []
    for x in range(2, 30, 2):
        roofs.append(_add(grid, "roof_flat", x, 6))
    var report := SupportEvaluator.evaluate(grid)
    for id in roofs:
        check(report.is_supported(id), "a long span between two walls has no limit (%d)" % id)
    check(report.supported_edges.has(Vector2i(15, 6)), "its edges carry")
    check(report.problems.is_empty(), "and there are no problems: %s" % [report.problems])

    var floating := _grid()
    _add(floating, "wall_wood", 10, 3)
    var on_floating := _add(floating, "floor_wood", 10, 9)
    report = SupportEvaluator.evaluate(floating)
    check(not report.is_supported(on_floating), "a floor on a floating wall")
    check(not report.overhang.has(on_floating), "is not even an overhang")
    check(not report.supported_edges.has(Vector2i(10, 9)), "and does not carry")

    var gap := _grid()
    _add(gap, "wall_wood", 4, 0)
    var near := _add(gap, "floor_wood", 4, 6)
    var apart := _add(gap, "floor_wood", 7, 6)
    report = SupportEvaluator.evaluate(gap)
    check(report.is_supported(near), "a floor on the wall")
    check(not report.is_supported(apart), "a floor across a gap is a separate run")
    check_equal(str(report.problems.get(apart, "")), "ERROR_UNSUPPORTED", "and unsupported")

    var levels := _grid()
    _add(levels, "wall_wood", 4, 0)
    var lower := _add(levels, "floor_wood", 4, 6)
    var higher := _add(levels, "floor_wood", 6, 7)
    report = SupportEvaluator.evaluate(levels)
    check(report.is_supported(lower), "the floor at the top of the wall")
    check(not report.is_supported(higher), "a floor one row higher does not join it")


func _test_overhang_limit() -> void:
    check_equal(SupportEvaluator.MAX_OVERHANG, 2, "the overhang is 2 cells")
    var grid := _grid()
    _add(grid, "wall_wood", 10, 0)
    var far_left := _add(grid, "floor_wood", 4, 6)
    var left := _add(grid, "floor_wood", 6, 6)
    var near_left := _add(grid, "floor_wood", 8, 6)
    var near_right := _add(grid, "floor_wood", 10, 6)
    var right := _add(grid, "floor_wood", 12, 6)
    var report := SupportEvaluator.evaluate(grid)
    check(report.is_supported(near_left), "a floor reaching 2 cells left of the wall")
    check(report.is_supported(near_right), "a floor reaching 2 cells right of the wall")
    check(not report.is_supported(left), "a floor reaching 4 cells left")
    check(report.overhang.has(left), "overhangs")
    check_equal(str(report.problems.get(left, "")), "ERROR_OVERHANG", "and is reported so")
    check(not report.is_supported(right), "a floor reaching 4 cells right")
    check_equal(str(report.problems.get(right, "")), "ERROR_OVERHANG", "overhangs too")
    check(not report.is_supported(far_left), "the farthest floor")
    check_equal(str(report.problems.get(far_left, "")), "ERROR_OVERHANG", "overhangs too")
    check(not report.supported_edges.has(Vector2i(12, 6)), "an overhanging floor does not carry")
    var on_overhang := _add(grid, "lamp_basic", 13, 6)
    report = SupportEvaluator.evaluate(grid)
    check(not report.is_supported(on_overhang), "nothing stands on an overhang")

    _add(grid, "wall_wood", 16, 0)
    var closing := _add(grid, "floor_wood", 14, 6)
    report = SupportEvaluator.evaluate(grid)
    check(report.is_supported(right), "a wall at the far end closes the span")
    check(report.is_supported(closing), "and the closing floor is supported")
    check(not report.overhang.has(right), "the span no longer overhangs")
    check(report.is_supported(on_overhang), "and the lamp stands")
    check(not report.is_supported(left), "the other side still overhangs")

    # NOTE (mristin):
    # The overhang counts from the wall, not from the floor which rests on its
    # top: with a floor across the wall's top (9 to 11), the floors next to it
    # reach 3 cells past the wall on both sides (7 and 13), which is too far.
    var across := _grid()
    _add(across, "wall_wood", 10, 0)
    var resting := _add(across, "floor_wood", 9, 6)
    var three_right := _add(across, "floor_wood", 11, 6)
    var three_left := _add(across, "floor_wood", 7, 6)
    report = SupportEvaluator.evaluate(across)
    check(report.is_supported(resting), "a floor across the wall's top")
    check(not report.is_supported(three_right), "a floor reaching 3 cells right of the wall")
    check_equal(str(report.problems.get(three_right, "")), "ERROR_OVERHANG", "overhangs (right)")
    check(not report.is_supported(three_left), "a floor reaching 3 cells left of the wall")
    check_equal(str(report.problems.get(three_left, "")), "ERROR_OVERHANG", "overhangs (left)")


func _test_span_on_beam() -> void:
    var grid := _grid()
    _add(grid, "wall_wood", 10, 0)
    var beam := _add(grid, "beam_wood", 10, 5)
    var floors: Array[int] = []
    for x in [10, 12, 14, 16]:
        floors.append(_add(grid, "floor_wood", x, 6))
    var report := SupportEvaluator.evaluate(grid)
    check(report.is_supported(beam), "a beam under the floor, fixed to the wall")
    check(report.is_supported(floors[0]), "a floor on the beam")
    check(report.is_supported(floors[1]), "the whole beam anchors the floor")
    check(report.is_supported(floors[2]), "the overhang counts from the end of the beam")
    check(not report.is_supported(floors[3]), "but not farther")
    check_equal(str(report.problems.get(floors[3], "")), "ERROR_OVERHANG", "which overhangs")


func _test_stairs_and_ladders() -> void:
    var grid := _grid()
    var stairs := _add(grid, "stairs_basic", 20, 0)
    var report := SupportEvaluator.evaluate(grid)
    check(report.is_supported(stairs), "stairs on the ground are supported")
    check_equal(
        str(report.problems.get(stairs, "")), "ERROR_TOP_LANDING", "but lack their top landing"
    )
    _add(grid, "wall_wood", 26, 0)
    _add(grid, "floor_wood", 24, 6)
    report = SupportEvaluator.evaluate(grid)
    check(not report.problems.has(stairs), "a floor at (25, 6) is their top landing")

    var mirrored := _grid()
    var flipped := _add(mirrored, "stairs_basic", 20, 0, true)
    _add(mirrored, "wall_wood", 26, 0)
    _add(mirrored, "floor_wood", 24, 6)
    report = SupportEvaluator.evaluate(mirrored)
    check_equal(
        str(report.problems.get(flipped, "")),
        "ERROR_TOP_LANDING",
        "mirrored stairs land on the left"
    )
    _add(mirrored, "wall_wood", 20, 0)
    _add(mirrored, "floor_wood", 20, 6)
    report = SupportEvaluator.evaluate(mirrored)
    check(not report.problems.has(flipped), "a floor at (20, 6) is their top landing")

    var raised := _grid()
    _add(raised, "wall_wood", 4, 0)
    _add(raised, "floor_wood", 4, 6)
    var upper := _add(raised, "stairs_basic", 4, 6)
    report = SupportEvaluator.evaluate(raised)
    check(not report.is_supported(upper), "stairs need every cell of the bottom row on support")
    check_equal(str(report.problems.get(upper, "")), "ERROR_UNSUPPORTED", "which is reported")

    var ladders := _grid()
    var ladder := _add(ladders, "ladder_basic", 5, 0)
    report = SupportEvaluator.evaluate(ladders)
    check_equal(str(report.problems.get(ladder, "")), "ERROR_TOP_LANDING", "a ladder to nowhere")
    _add(ladders, "wall_wood", 4, 0)
    _add(ladders, "floor_wood", 4, 6)
    report = SupportEvaluator.evaluate(ladders)
    check(not report.problems.has(ladder), "a ladder up to a floor")


func _test_chains() -> void:
    var grid := _grid()
    var left_wall := _add(grid, "wall_wood", 4, 0)
    var right_wall := _add(grid, "wall_wood", 8, 0)
    var left_floor := _add(grid, "floor_wood", 4, 6)
    var right_floor := _add(grid, "floor_wood", 6, 6)
    var upper_wall := _add(grid, "wall_wood", 6, 6)
    var roof := _add(grid, "roof_flat", 6, 12)
    var lamp := _add(grid, "lamp_basic", 6, 12)
    var report := SupportEvaluator.evaluate(grid)
    check(report.problems.is_empty(), "a chain of floor, wall and roof: %s" % [report.problems])
    check(report.is_supported(lamp), "carries a lamp on the roof")
    grid.remove_instance(left_wall)
    report = SupportEvaluator.evaluate(grid)
    check_equal(
        str(report.problems.get(left_floor, "")),
        "ERROR_OVERHANG",
        "without the left wall, the left floor overhangs"
    )
    check(report.is_supported(right_floor), "the right floor still rests on the right wall")
    check(report.is_supported(lamp), "and so does the chain on it")
    grid.remove_instance(right_wall)
    report = SupportEvaluator.evaluate(grid)
    check(not report.is_supported(right_floor), "without both walls, the floor")
    check(not report.is_supported(upper_wall), "the wall on it")
    check(not report.is_supported(roof), "the roof on the wall")
    check(not report.is_supported(lamp), "and the lamp on the roof fall out of the chain")
    check(grid.instances.has(lamp), "but nothing collapses")
    check_equal(
        report.problem_ids(),
        [left_floor, right_floor, upper_wall, roof, lamp] as Array[int],
        "every part of the chain is reported"
    )
    check_equal(
        str(report.problems.get(left_floor, "")),
        "ERROR_UNSUPPORTED",
        "a run without any anchor is unsupported, not an overhang"
    )


func _test_report() -> void:
    var grid := _grid()
    var c := _add(grid, "table_basic", 10, 5)
    var a := _add(grid, "table_basic", 1, 5)
    var report := SupportEvaluator.evaluate(grid)
    check_equal(report.problem_ids(), [c, a] as Array[int], "the problem IDs are sorted")
    check(report.problem_ids()[0] < report.problem_ids()[1], "in ascending order")
    var empty := SupportEvaluator.evaluate(_grid())
    check(empty.problems.is_empty() and empty.supported.is_empty(), "an empty site is fine")
