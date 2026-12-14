extends "res://tests/godot/godot_test.gd"
## Check the rooms, the navigation and the analysis of a site: which boundaries
## seal against the weather (walls, doors, floors, roofs and the ground, but not
## back walls and windows), separate and stacked rooms, rooms at the border of
## the site, where people can stand (the ground, walkable floors, a clearance of
## three cells, only beams block), the walls and the doors between them, the
## stairs and the ladders, the wheelchair, the paths, and which parts are
## usable and indoors (DESIGN.md, 5.1 and 12).

var content: ContentDb


func _run() -> void:
    content = ContentDb.get_default()
    check(content.errors.is_empty(), "the content loads without errors: %s" % [content.errors])
    _test_room_boundaries()
    _test_rooms_separate_and_stacked()
    _test_rooms_at_the_border()
    _test_standing()
    _test_clearance()
    _test_walls_and_doors()
    _test_ladder()
    _test_stairs()
    _test_paths()
    _test_analysis()


func _grid(width := 40, height := 24) -> WorldGrid:
    return WorldGrid.new(content, width, height)


func _add(grid: WorldGrid, part_id: String, x: int, y: int, mirrored := false) -> int:
    var instance := PartInstance.create(grid.allocate_id(), part_id, Vector2i(x, y), mirrored)
    grid.add_instance(instance)
    return instance.id


## A box from x0 to x1 on the ground, 6 high, with a roof; the left side is a
## wall or (with [param door]) a door with a short wall above it.
func _box(grid: WorldGrid, x0: int, x1: int, door: bool, y := 0) -> void:
    if door:
        _add(grid, "door_wood", x0, y)
        _add(grid, "wall_short", x0, y + 4)
    else:
        _add(grid, "wall_wood", x0, y)
    _add(grid, "wall_wood", x1, y)
    var x := x0
    while x < x1:
        _add(grid, "roof_flat", x, y + 6)
        x += 2


func _test_room_boundaries() -> void:
    var grid := _grid()
    _box(grid, 4, 8, true)
    var rooms := RoomDetector.detect(grid)
    check_equal(rooms.rooms.size(), 1, "a box closed by a door is a room")
    check_equal(rooms.rooms[0].area(), 24, "of 4 x 6 cells")
    check_equal(rooms.rooms[0].width(), 4, "4 cells wide")
    check_equal(rooms.rooms[0].cells[0], Vector2i(4, 0), "the cells are sorted")
    check(rooms.is_indoor(Vector2i(7, 5)), "the top right cell is indoors")
    check(not rooms.is_indoor(Vector2i(8, 0)), "the cell right of the box is not")
    check(not rooms.is_indoor(Vector2i(4, 6)), "nor the cell above the roof")
    check_equal(rooms.room_at(Vector2i(3, 0)), -1, "outdoors has no room")
    check_equal(rooms.room_at(Vector2i(5, 3)), 0, "indoors has the room's ID")

    var windowed := _grid()
    _box(windowed, 4, 8, false)
    _add(windowed, "back_wall", 4, 0)
    _add(windowed, "window_basic", 5, 2)
    check_equal(RoomDetector.detect(windowed).rooms.size(), 1, "a window does not open a room")

    var back_only := _grid()
    _add(back_only, "wall_wood", 8, 0)
    _add(back_only, "back_wall", 4, 0)
    _add(back_only, "back_wall", 6, 0)
    for x in [4, 6]:
        _add(back_only, "roof_flat", x, 6)
    check(RoomDetector.detect(back_only).rooms.is_empty(), "a back wall does not close a side")

    var low_door := _grid()
    _add(low_door, "door_wood", 4, 0)
    _add(low_door, "wall_wood", 8, 0)
    for x in [4, 6]:
        _add(low_door, "roof_flat", x, 6)
    check(RoomDetector.detect(low_door).rooms.is_empty(), "a gap above a door lets the weather in")

    var shut := _grid()
    _box(shut, 4, 8, false)
    _add(shut, "floor_wood", 4, 3)
    _add(shut, "floor_wood", 6, 3)
    var split := RoomDetector.detect(shut)
    check_equal(split.rooms.size(), 2, "a floor in a box makes two rooms")
    check_equal(split.rooms[0].area(), 12, "the lower one of 4 x 3")
    check_equal(split.rooms[1].area(), 12, "and the upper one")
    check_equal(split.rooms[1].width(), 4, "both 4 cells wide")
    check(split.room_at(Vector2i(5, 2)) != split.room_at(Vector2i(5, 3)), "they differ")


func _test_rooms_separate_and_stacked() -> void:
    var grid := _grid()
    _box(grid, 2, 6, true)
    _box(grid, 6, 10, false)
    var rooms := RoomDetector.detect(grid)
    check_equal(rooms.rooms.size(), 2, "two boxes sharing a wall are two rooms")
    check(rooms.room_at(Vector2i(3, 0)) != rooms.room_at(Vector2i(7, 0)), "with distinct IDs")
    check_equal(rooms.room_at(Vector2i(3, 0)), 0, "numbered from the left")

    var stacked := _grid()
    _box(stacked, 4, 10, true)
    _box(stacked, 4, 10, false, 6)
    var floors := RoomDetector.detect(stacked)
    check_equal(floors.rooms.size(), 2, "a roof between two storeys seals them apart")
    check_equal(floors.room_at(Vector2i(5, 0)), 0, "the ground floor is found first")
    check_equal(floors.room_at(Vector2i(5, 11)), 1, "the upper storey second")
    check_equal(floors.rooms[1].area(), 36, "of 6 x 6 cells")

    var inner := _grid()
    _box(inner, 2, 12, true)
    _add(inner, "door_wood", 7, 0)
    _add(inner, "wall_short", 7, 4)
    check_equal(RoomDetector.detect(inner).rooms.size(), 2, "an inner door separates two rooms")


func _test_rooms_at_the_border() -> void:
    var left := _grid(20, 12)
    _add(left, "wall_wood", 4, 0)
    for x in [0, 2]:
        _add(left, "roof_flat", x, 6)
    check(RoomDetector.detect(left).rooms.is_empty(), "the edge of the site is open")
    _add(left, "wall_wood", 0, 0)
    var rooms := RoomDetector.detect(left)
    check_equal(rooms.rooms.size(), 1, "a wall on the edge of the site closes it")
    check_equal(rooms.rooms[0].area(), 24, "a room of 4 x 6")

    var top := _grid(20, 6)
    _add(top, "wall_wood", 4, 0)
    _add(top, "wall_wood", 8, 0)
    check(RoomDetector.detect(top).rooms.is_empty(), "the top of the site is open")
    _add(top, "roof_flat", 4, 6)
    _add(top, "roof_flat", 6, 6)
    check_equal(RoomDetector.detect(top).rooms.size(), 1, "a roof at the top of the site closes")

    var right := _grid(20, 12)
    _add(right, "wall_wood", 16, 0)
    _add(right, "wall_wood", 20, 0)
    for x in [16, 18]:
        _add(right, "roof_flat", x, 6)
    check_equal(RoomDetector.detect(right).rooms.size(), 1, "a wall on the right edge closes")


func _test_standing() -> void:
    var grid := _grid()
    _add(grid, "wall_wood", 36, 0)
    _add(grid, "floor_wood", 36, 6)
    _add(grid, "roof_flat", 6, 6)
    _add(grid, "bed_single", 20, 0)
    _add(grid, "beam_wood", 30, 0)
    var graph := NavigationGraph.build(grid)
    check(graph.is_standing(Vector2i(0, 0)), "on the ground")
    check(graph.is_standing(Vector2i(36, 6)), "on a floor")
    check(not graph.is_standing(Vector2i(6, 6)), "not on a roof")
    check(not graph.is_standing(Vector2i(38, 6)), "not in the air")
    check(not graph.is_standing(Vector2i(36, 7)), "not above a floor")
    check(graph.is_standing(Vector2i(20, 0)), "in front of a bed (furniture does not block)")
    check(not graph.is_standing(Vector2i(30, 0)), "not in a beam")
    check(not graph.is_standing(Vector2i(33, 0)), "anywhere in the beam")
    check(graph.is_standing(Vector2i(34, 0)), "right of the beam")
    check(not graph.is_standing(Vector2i(-1, 0)), "not outside the site")
    check(not graph.is_standing(Vector2i(40, 0)), "not right of the site")
    check(graph.is_standing(Vector2i(39, 0)), "the last ground cell")
    check_equal(NavigationGraph.CLEARANCE, 3, "people are three cells tall")
    var reachable := graph.reachable_from(Vector2i(0, 0))
    check(reachable.has(Vector2i(29, 0)), "people walk up to the beam")
    check(not reachable.has(Vector2i(34, 0)), "but not past a beam on the ground")
    check_equal(int(reachable[Vector2i(5, 0)]), 5, "the distance is the number of steps")
    check(graph.reachable_from(Vector2i(30, 0)).is_empty(), "nothing is reachable from a beam")


func _test_clearance() -> void:
    var grid := _grid()
    _add(grid, "floor_wood", 4, 2)
    _add(grid, "floor_wood", 8, 3)
    _add(grid, "beam_wood", 12, 1)
    _add(grid, "beam_wood", 18, 2)
    _add(grid, "beam_wood", 24, 3)
    var graph := NavigationGraph.build(grid)
    check(not graph.is_standing(Vector2i(4, 0)), "a floor two cells up leaves no room")
    check(graph.is_standing(Vector2i(4, 2)), "but people stand on it")
    check(graph.is_standing(Vector2i(8, 0)), "a floor three cells up leaves room")
    check(not graph.is_standing(Vector2i(12, 0)), "a beam one cell up blocks")
    check(not graph.is_standing(Vector2i(18, 0)), "a beam two cells up blocks")
    check(graph.is_standing(Vector2i(24, 0)), "a beam three cells up does not")
    var top := _grid(10, 2)
    var low := NavigationGraph.build(top)
    check(low.is_standing(Vector2i(1, 0)), "the top of the site does not block")
    var reachable := graph.reachable_from(Vector2i(0, 0))
    check(not reachable.has(Vector2i(6, 0)), "the low floor blocks the way")
    check(reachable.has(Vector2i(3, 0)), "people get up to it")


func _test_walls_and_doors() -> void:
    var grid := _grid()
    _add(grid, "wall_wood", 5, 0)
    var graph := NavigationGraph.build(grid)
    check(graph.wall_between(Vector2i(4, 0), true), "a wall right of (4, 0)")
    check(graph.wall_between(Vector2i(5, 0), false), "and left of (5, 0)")
    check(not graph.wall_between(Vector2i(5, 0), true), "not right of (5, 0)")
    check(not graph.neighbours(Vector2i(4, 0)).has(Vector2i(5, 0)), "a wall blocks the way")
    check(not graph.reachable_from(Vector2i(0, 0)).has(Vector2i(6, 0)), "to the other side")

    var door := _grid()
    _add(door, "door_wood", 5, 0)
    _add(door, "wall_short", 5, 4)
    graph = NavigationGraph.build(door)
    check(not graph.wall_between(Vector2i(4, 0), true), "a door is no wall")
    check_equal(
        graph.neighbours(Vector2i(4, 0)),
        [Vector2i(5, 0), Vector2i(3, 0)] as Array[Vector2i],
        "people step through a door"
    )
    check(graph.reachable_from(Vector2i(0, 0)).has(Vector2i(10, 0)), "to the other side")
    var rooms := _grid()
    _box(rooms, 5, 9, true)
    check_equal(RoomDetector.detect(rooms).rooms.size(), 1, "but the door seals the room")
    var inside := NavigationGraph.build(rooms).reachable_from(Vector2i(0, 0))
    check(inside.has(Vector2i(7, 0)), "which people walk into")
    check(not inside.has(Vector2i(12, 0)), "but not through its other wall")

    var low := _grid()
    _add(low, "wall_short", 5, 2)
    check(NavigationGraph.build(low).wall_between(Vector2i(4, 0), true), "a wall at head height")
    var high := _grid()
    _add(high, "wall_short", 5, 3)
    graph = NavigationGraph.build(high)
    check(not graph.wall_between(Vector2i(4, 0), true), "a wall above the head does not block")
    var window := _grid()
    _add(window, "back_wall", 4, 0)
    _add(window, "window_basic", 4, 0)
    graph = NavigationGraph.build(window)
    check(graph.reachable_from(Vector2i(0, 0)).has(Vector2i(8, 0)), "back walls do not block")


func _test_ladder() -> void:
    var grid := _grid()
    _add(grid, "wall_wood", 22, 0)
    _add(grid, "floor_wood", 20, 6)
    _add(grid, "ladder_basic", 20, 0)
    var graph := NavigationGraph.build(grid)
    check(graph.neighbours(Vector2i(20, 0)).has(Vector2i(20, 6)), "a ladder links up")
    check(graph.neighbours(Vector2i(20, 6)).has(Vector2i(20, 0)), "and down")
    var reachable := graph.reachable_from(Vector2i(0, 0))
    check(reachable.has(Vector2i(21, 6)), "people climb onto the floor")
    check_equal(int(reachable[Vector2i(20, 6)]), 21, "one step up the ladder")
    var wheelchair := NavigationGraph.build(grid, "wheelchair")
    check_equal(wheelchair.mobility, "wheelchair", "the mobility is kept")
    check(not wheelchair.reachable_from(Vector2i(0, 0)).has(Vector2i(21, 6)), "not by wheelchair")
    var no_floor := _grid()
    _add(no_floor, "ladder_basic", 20, 0)
    var nowhere := NavigationGraph.build(no_floor)
    check(not nowhere.neighbours(Vector2i(20, 0)).has(Vector2i(20, 6)), "a ladder to nowhere")


func _test_stairs() -> void:
    var grid := _grid()
    _add(grid, "stairs_basic", 10, 0, true)
    _add(grid, "wall_wood", 10, 0)
    _add(grid, "floor_wood", 8, 6)
    _add(grid, "floor_wood", 10, 6)
    var graph := NavigationGraph.build(grid)
    check(graph.neighbours(Vector2i(15, 0)).has(Vector2i(10, 6)), "mirrored stairs link their foot")
    check(graph.neighbours(Vector2i(10, 6)).has(Vector2i(15, 0)), "both ways")
    check(not graph.neighbours(Vector2i(10, 0)).has(Vector2i(10, 6)), "not from the other side")
    var reachable := graph.reachable_from(Vector2i(39, 0))
    check(reachable.has(Vector2i(8, 6)), "people walk up from the right")
    check(not graph.reachable_from(Vector2i(0, 0)).has(Vector2i(8, 6)), "but not from the left")


func _test_paths() -> void:
    var grid := _grid()
    _box(grid, 4, 8, true)
    _add(grid, "wall_wood", 12, 0)
    var graph := NavigationGraph.build(grid)
    var path := graph.path(Vector2i(0, 0), Vector2i(6, 0))
    check_equal(path.size(), 7, "a path of seven cells into the house")
    check_equal(path[0], Vector2i(0, 0), "from the start")
    check_equal(path[6], Vector2i(6, 0), "to the goal")
    for i in range(1, path.size()):
        check_equal((path[i] - path[i - 1]).length_squared(), 1, "step %d is one cell" % i)
    check_equal(
        graph.path(Vector2i(0, 0), Vector2i(0, 0)),
        [Vector2i(0, 0)] as Array[Vector2i],
        "a path to the start"
    )
    check(graph.path(Vector2i(0, 0), Vector2i(14, 0)).is_empty(), "no path through a wall")
    check(graph.path(Vector2i(0, 5), Vector2i(1, 0)).is_empty(), "no path from the air")
    check(graph.path(Vector2i(0, 0), Vector2i(1, 5)).is_empty(), "no path into the air")
    var starts: Array[Vector2i] = [Vector2i(0, 0), Vector2i(20, 0), Vector2i(3, 9)]
    var many := graph.reachable_from_many(starts)
    check_equal(int(many[Vector2i(20, 0)]), 0, "each start has the distance 0")
    check_equal(int(many[Vector2i(14, 0)]), 6, "the nearest start counts")
    check(not many.has(Vector2i(3, 9)), "a start in the air is no start")


func _test_analysis() -> void:
    var grid := _grid()
    _box(grid, 10, 16, true)
    _box(grid, 20, 26, false)
    var bed := _add(grid, "bed_single", 11, 0)
    var hidden_bed := _add(grid, "bed_single", 21, 0)
    var bench := _add(grid, "bench_basic", 1, 0)
    var walled := _add(grid, "bench_basic", 28, 0)
    var lamp := _add(grid, "lamp_basic", 14, 3)
    var grass := _add(grid, "grass_patch", 4, 0)
    _add(grid, "flower_bed", 4, 0)
    _add(grid, "flower_bed", 6, 0)
    var analysis := SiteAnalysis.analyse(grid)
    check(analysis.is_usable(bed), "a bed in a room with a door is usable")
    check(analysis.is_indoors(bed), "and indoors")
    check_equal(analysis.room_of(bed), 0, "in the first room")
    check(not analysis.is_usable(hidden_bed), "a bed in a sealed room is not usable")
    check(analysis.is_indoors(hidden_bed), "but indoors")
    check_equal(analysis.room_of(hidden_bed), 1, "in the second room")
    check(analysis.is_usable(bench), "a bench outside is usable")
    check(not analysis.is_indoors(bench), "and outdoors")
    check_equal(analysis.room_of(bench), -1, "in no room")
    check(not analysis.is_usable(walled), "a bench behind a wall is not usable")
    check(not analysis.is_usable(lamp), "a lamp high up is not usable from its own cell")
    check(analysis.is_indoors(lamp), "but indoors")
    check(analysis.is_usable(grass), "grass near the entry is usable")
    var walls := grid.at(WorldGrid.SLOT_EDGE_V, Vector2i(16, 0))
    check(not analysis.is_indoors(walls), "a wall is never indoors")
    check(not analysis.is_usable(walls), "nor usable")
    check(analysis.room_accessible(analysis.rooms.rooms[0]), "the room with a door is accessible")
    check(not analysis.room_accessible(analysis.rooms.rooms[1]), "the sealed room is not")
    check_equal(analysis.reachable[grid.entry], 0, "the entry is reachable")
    check_equal(
        analysis.support_problems(), {lamp: "ERROR_UNSUPPORTED"}, "only the lamp in the air falls"
    )
    check_equal(
        analysis.green_cells(),
        [Vector2i(4, 0), Vector2i(5, 0), Vector2i(6, 0), Vector2i(7, 0)] as Array[Vector2i],
        "the green cells, each once"
    )
    var mirrored := _grid()
    _add(mirrored, "wall_wood", 3, 0)
    var chair := _add(mirrored, "chair_basic", 4, 0, true)
    check(not SiteAnalysis.analyse(mirrored).is_usable(chair), "a chair behind a wall")
    var outside := _grid(10, 12)
    outside.entry = Vector2i(9, 0)
    var far := _add(outside, "chair_basic", 1, 0)
    _add(outside, "wall_wood", 5, 0)
    check(not SiteAnalysis.analyse(outside).is_usable(far), "the entry of the site counts")
    outside.entry = Vector2i(0, 0)
    check(SiteAnalysis.analyse(outside).is_usable(far), "from the entry on the other side")
