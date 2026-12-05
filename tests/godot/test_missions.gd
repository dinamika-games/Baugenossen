extends "res://tests/godot/godot_test.gd"
## Check the rooms, the navigation and the objectives, and that the initial
## missions are solvable in different ways and fail with specific feedback
## (DESIGN.md, 5 and 11, M2).

const SampleBuilds := preload("res://tests/godot/sample_builds.gd")
const FirstStepBuilds := preload("res://tests/godot/first_step_builds.gd")

var content: ContentDb
var builds: SampleBuilds
var steps: FirstStepBuilds


func _run() -> void:
    content = ContentDb.get_default()
    builds = SampleBuilds.new(content)
    steps = FirstStepBuilds.new(content)
    _test_rooms_and_doors()
    _test_roof_gap_and_regions()
    _test_stairs_link()
    _test_green_area_unique()
    _test_distinct_room_matching()
    _test_unknown_objective_type()
    _test_place_to_sit()
    _test_first_steps()
    _test_first_steps_failures()
    _test_next_steps_failures()
    _test_first_home_layouts()
    _test_first_home_failures()
    _test_garden_and_workshop()


func _result(report: MissionEvaluator.Report, id: String) -> Dictionary:
    for result in report.mandatory + report.optional:
        if result["id"] == id:
            return result
    return {}


func _failed_ids(report: MissionEvaluator.Report) -> Array[String]:
    var ids: Array[String] = []
    for result in report.mandatory:
        if not result["satisfied"]:
            ids.append(str(result["id"]))
    return ids


## A closed box from x0 to x1 on the ground with a door on the left.
func _box(grid: WorldGrid, x0: int, x1: int, door := true) -> void:
    if door:
        builds.wall_with_door(grid, x0, 0)
    else:
        builds.place(grid, "wall_wood", x0, 0)
    builds.place(grid, "wall_wood", x1, 0)
    builds.place_row(grid, "roof_flat", x0, x1, 6)


func _test_rooms_and_doors() -> void:
    var grid := builds.new_site("flat_40_24")
    _box(grid, 4, 10)
    var rooms := RoomDetector.detect(grid)
    check_equal(rooms.rooms.size(), 1, "a closed box with a door is one room")
    check_equal(rooms.rooms[0].area(), 36, "of 6 x 6 cells")
    var navigation := NavigationGraph.build(grid)
    var reachable := navigation.reachable_from(grid.entry)
    check(reachable.has(Vector2i(6, 0)), "the door lets people in")
    var sealed := builds.new_site("flat_40_24")
    _box(sealed, 4, 10, false)
    check_equal(RoomDetector.detect(sealed).rooms.size(), 1, "a box without a door is a room too")
    var inside := NavigationGraph.build(sealed).reachable_from(sealed.entry)
    check(not inside.has(Vector2i(6, 0)), "but nobody gets in")
    check(inside.has(Vector2i(3, 0)), "the ground outside is walkable")


func _test_roof_gap_and_regions() -> void:
    var grid := builds.new_site("flat_40_24")
    _box(grid, 4, 10)
    var roof: int = grid.at(WorldGrid.SLOT_EDGE_H, Vector2i(6, 6))
    grid.remove_instance(roof)
    check(RoomDetector.detect(grid).rooms.is_empty(), "a gap in the roof lets the weather in")
    var two := builds.new_site("flat_40_24")
    _box(two, 4, 10)
    _box(two, 20, 26)
    var rooms := RoomDetector.detect(two)
    check_equal(rooms.rooms.size(), 2, "two separate houses are two rooms")
    check(rooms.room_at(Vector2i(5, 1)) != rooms.room_at(Vector2i(21, 1)), "with distinct IDs")
    builds.place(two, "wall_wood", 7, 0)
    check_equal(RoomDetector.detect(two).rooms.size(), 3, "an inner wall splits a room")


func _test_stairs_link() -> void:
    var grid := builds.new_site("flat_40_24")
    builds.first_home_two_storeys(grid)
    var navigation := NavigationGraph.build(grid)
    var reachable := navigation.reachable_from(grid.entry)
    check(reachable.has(Vector2i(6, 6)), "the stairs lead upstairs")
    var path := navigation.path(grid.entry, Vector2i(6, 6))
    check(path.size() > 5 and path[0] == grid.entry, "there is a path upstairs")
    var wheelchair := NavigationGraph.build(grid, "wheelchair")
    check(
        not wheelchair.reachable_from(grid.entry).has(Vector2i(6, 6)),
        "the stairs do not count for a wheelchair"
    )
    var stairs: int = grid.at(WorldGrid.SLOT_CELLS, Vector2i(9, 0))
    grid.remove_instance(grid.at(WorldGrid.SLOT_EDGE_H, Vector2i(14, 6)))
    var report := SupportEvaluator.evaluate(grid)
    check_equal(
        str(report.problems.get(stairs, "")), "ERROR_TOP_LANDING", "stairs need both landings"
    )


func _test_green_area_unique() -> void:
    var grid := builds.new_site("meadow_20_12")
    builds.place(grid, "grass_patch", 2, 0)
    builds.place(grid, "flower_bed", 2, 0)
    builds.place(grid, "flower_bed", 4, 0)
    var cells := SiteAnalysis.analyse(grid).green_cells()
    check_equal(cells.size(), 4, "stacked grass and flowers count once per cell")


func _test_distinct_room_matching() -> void:
    var mission := content.mission("first_home")
    var grid := builds.new_site("flat_40_24")
    builds.first_home_single(grid)
    var report := MissionEvaluator.evaluate(mission, grid)
    var bedrooms := _result(report, "two_bedrooms")
    check(not bedrooms["satisfied"], "two beds in one room are not two bedrooms")
    check_equal(bedrooms["current"], 1, "one room can only count once")
    builds.place(grid, "wall_wood", 8, 0)
    report = MissionEvaluator.evaluate(mission, grid)
    check_equal(_failed_ids(report).size(), 6, "a closed inner wall cuts off the rest of the home")
    grid.remove_instance(grid.at(WorldGrid.SLOT_EDGE_V, Vector2i(8, 0)))
    builds.place(grid, "door_wood", 8, 0)
    builds.place(grid, "wall_short", 8, 4)
    report = MissionEvaluator.evaluate(mission, grid)
    check(_result(report, "two_bedrooms")["satisfied"], "a door between the beds: two bedrooms")
    check(report.can_submit(), "and still a valid home: %s" % [_failed_ids(report)])


func _test_unknown_objective_type() -> void:
    var mission := {"zones": {}}
    var problems := Objectives.validate(
        {"id": "x", "type": "teleport", "text": "X"}, mission, content
    )
    check(problems.size() == 1 and "unknown" in problems[0], "an unknown type is rejected")
    problems = Objectives.validate({"id": "x", "type": "daylight", "text": "X"}, mission, content)
    check(problems.size() == 1 and "not implemented" in problems[0], "a future type is rejected")
    problems = Objectives.validate({"id": "x", "type": "green_area", "text": "X"}, mission, content)
    check(
        problems.size() == 1 and "minimum_cells" in problems[0], "a missing parameter is rejected"
    )
    problems = Objectives.validate(
        {"id": "x", "type": "reachable_zone", "zone_id": "nowhere", "text": "X"}, mission, content
    )
    check(problems.size() == 1 and "zone" in problems[0], "an unknown zone is rejected")
    var broken := ContentDb.new()
    var directory := "user://tests/content_%d" % Time.get_ticks_usec()
    DirAccess.make_dir_recursive_absolute(directory)
    for file in DirAccess.get_files_at("res://data"):
        var text := FileAccess.get_file_as_string("res://data/" + file)
        if file == "missions.json":
            text = text.replace('"type": "green_area"', '"type": "greenish_area"')
        var out := FileAccess.open(directory + "/" + file, FileAccess.WRITE)
        out.store_string(text)
        out.close()
    check(not broken.load_from(directory), "the content with an unknown objective type fails")
    check(str(broken.errors).contains("greenish_area"), "with a diagnostic: %s" % [broken.errors])


func _test_place_to_sit() -> void:
    var mission := content.mission("place_to_sit")
    var grid := builds.place_to_sit()
    var report := MissionEvaluator.evaluate(mission, grid)
    check(report.can_submit(), "the tutorial is solved: %s" % [_failed_ids(report)])
    check(not _result(report, "flower_beds")["satisfied"], "without the optional flower beds")
    builds.place(grid, "flower_bed", 14, 0)
    builds.place(grid, "flower_bed", 16, 0)
    report = MissionEvaluator.evaluate(mission, grid)
    check(_result(report, "flower_beds")["satisfied"], "with two flower beds the wish is fulfilled")
    var chairs := builds.new_site("meadow_20_12")
    builds.place(chairs, "chair_basic", 3, 0)
    builds.place(chairs, "chair_basic", 6, 0, true)
    builds.place(chairs, "tree_small", 10, 0)
    builds.place(chairs, "grass_patch", 2, 0)
    check(
        MissionEvaluator.evaluate(mission, chairs).can_submit(),
        "two chairs under a tree are another valid design"
    )
    var empty := MissionEvaluator.evaluate(mission, builds.new_site("meadow_20_12"))
    check_equal(
        _failed_ids(empty), ["seats", "tree", "green"] as Array[String], "an empty site fails"
    )


## Every first step after the tutorial has two valid designs; the second one
## also fulfils the wishes, and an empty site fails all but the support.
func _test_first_steps() -> void:
    var previous := "place_to_sit"
    for id in FirstStepBuilds.FIRST_STEPS:
        var mission := content.mission(id)
        check_equal(mission["prerequisite_ids"], [previous], "%s comes after %s" % [id, previous])
        previous = id
        var solutions := steps.solutions(id)
        check_equal(solutions.size(), 2, "%s has two sample solutions" % id)
        for grid in solutions:
            var report := MissionEvaluator.evaluate(mission, grid)
            check(report.can_submit(), "%s is solved: %s" % [id, _failed_ids(report)])
        var wishes := MissionEvaluator.evaluate(mission, solutions[1])
        for result in wishes.optional:
            check(result["satisfied"], "%s: the second design fulfils %s" % [id, result["id"]])
        var empty := MissionEvaluator.evaluate(mission, builds.new_site(str(mission["site_id"])))
        check_equal(
            _failed_ids(empty).size(),
            mission["mandatory_objectives"].size() - 1,
            "%s: an empty site fails all but the support" % id
        )
    check_equal(
        content.mission("first_home")["prerequisite_ids"], [previous], "then comes the home"
    )


func _test_first_steps_failures() -> void:
    var lunch := builds.new_site("meadow_20_12")
    steps.lunch_with_bench(lunch)
    lunch.remove_instance(lunch.at(WorldGrid.SLOT_CELLS, Vector2i(7, 0)))
    var report := MissionEvaluator.evaluate(content.mission("lunch_outside"), lunch)
    check_equal(_failed_ids(report), ["table"] as Array[String], "lunch without a table fails")

    var open_shed := builds.new_site("meadow_20_12")
    steps.narrow_shed(open_shed)
    open_shed.remove_instance(open_shed.at(WorldGrid.SLOT_EDGE_H, Vector2i(6, 6)))
    report = MissionEvaluator.evaluate(content.mission("tool_shed"), open_shed)
    check_equal(_result(report, "room")["hint_key"], "HINT_NO_ROOM", "a shed without a roof")

    var hut := content.mission("painting_hut")
    var shut := builds.new_site("meadow_20_12")
    builds.place(shut, "wall_wood", 4, 0)
    builds.place(shut, "chair_basic", 5, 0)
    builds.place(shut, "lamp_basic", 6, 0)
    builds.place(shut, "wall_wood", 8, 0)
    builds.place_row(shut, "roof_flat", 4, 8, 6)
    report = MissionEvaluator.evaluate(hut, shut)
    check_equal(_result(report, "room")["hint_key"], "HINT_ROOM_NO_ENTRANCE", "a hut needs a door")
    check_equal(_result(report, "seat")["hint_key"], "HINT_WALL_IN_THE_WAY", "to reach the chair")

    var lamp_outside := builds.new_site("meadow_20_12")
    steps.hut(lamp_outside)
    lamp_outside.remove_instance(lamp_outside.at(WorldGrid.SLOT_CELLS, Vector2i(6, 0)))
    builds.place(lamp_outside, "lamp_basic", 2, 0)
    report = MissionEvaluator.evaluate(hut, lamp_outside)
    check_equal(_failed_ids(report), ["lamp"] as Array[String], "a lamp outside the hut fails")
    check_equal(_result(report, "lamp")["hint_key"], "HINT_NOT_INDOORS", "as it is outdoors")

    # NOTE (mristin):
    # A player put the wind wall between the entry and the bench.
    var walled_off := builds.new_site("meadow_20_12")
    builds.place(walled_off, "wall_wood", 3, 0)
    builds.place(walled_off, "bench_basic", 8, 0)
    var wind := content.mission("wind_wall")
    report = MissionEvaluator.evaluate(wind, walled_off)
    check_equal(_failed_ids(report), ["seats"] as Array[String], "a bench behind the wall fails")
    check_equal(
        _result(report, "seats")["hint_key"], "HINT_WALL_IN_THE_WAY", "and the wall is named"
    )
    var high := builds.new_site("meadow_20_12")
    builds.place(high, "wall_short", 2, 0)
    builds.place(high, "wall_short", 6, 0)
    builds.place(high, "floor_wood", 2, 2)
    builds.place(high, "floor_wood", 4, 2)
    builds.place(high, "bench_basic", 3, 2)
    report = MissionEvaluator.evaluate(wind, high)
    check_equal(
        _result(report, "seats")["hint_key"], "HINT_UNREACHABLE", "a bench up high needs a way"
    )


## The levels between the small home and the first home fail for what they
## teach: the inner wall, the ladder up and the bed upstairs.
func _test_next_steps_failures() -> void:
    var one_room := builds.new_site("meadow_20_12")
    steps.next.washroom(one_room)
    one_room.remove_instance(one_room.at(WorldGrid.SLOT_EDGE_V, Vector2i(10, 0)))
    one_room.remove_instance(one_room.at(WorldGrid.SLOT_EDGE_V, Vector2i(10, 4)))
    var report := MissionEvaluator.evaluate(content.mission("washroom"), one_room)
    check_equal(_failed_ids(report), ["rooms"] as Array[String], "one room is not two")
    check_equal(_result(report, "rooms")["current"], 1, "it counts as one of them")

    var lookout := content.mission("bird_lookout")
    var no_ladder := builds.new_site("meadow_20_12")
    steps.next.lookout(no_ladder)
    no_ladder.remove_instance(no_ladder.at(WorldGrid.SLOT_CELLS, Vector2i(4, 0)))
    report = MissionEvaluator.evaluate(lookout, no_ladder)
    check_equal(_failed_ids(report), ["seats"] as Array[String], "a lookout without a ladder")
    check_equal(_result(report, "seats")["hint_key"], "HINT_UNREACHABLE", "can not be climbed")
    var on_the_ground := builds.new_site("meadow_20_12")
    builds.place(on_the_ground, "bench_basic", 4, 0)
    report = MissionEvaluator.evaluate(lookout, on_the_ground)
    check_equal(_failed_ids(report), ["seats"] as Array[String], "a bench on the ground fails")

    var downstairs := builds.new_site("meadow_20_12")
    steps.next.room_upstairs(downstairs)
    downstairs.remove_instance(downstairs.at(WorldGrid.SLOT_CELLS, Vector2i(5, 6)))
    downstairs.remove_instance(downstairs.at(WorldGrid.SLOT_CELLS, Vector2i(6, 0)))
    builds.place(downstairs, "bed_single", 6, 0)
    report = MissionEvaluator.evaluate(content.mission("room_upstairs"), downstairs)
    check_equal(_failed_ids(report), ["bed"] as Array[String], "a bed downstairs fails")

    var shared := builds.new_site("flat_40_24")
    steps.next.bedrooms_side_by_side(shared)
    shared.remove_instance(shared.at(WorldGrid.SLOT_EDGE_V, Vector2i(12, 0)))
    shared.remove_instance(shared.at(WorldGrid.SLOT_EDGE_V, Vector2i(12, 4)))
    report = MissionEvaluator.evaluate(content.mission("summer_bedrooms"), shared)
    check_equal(_failed_ids(report), ["bedrooms"] as Array[String], "two beds in one room fail")
    check_equal(_result(report, "bedrooms")["hint_key"], "HINT_DISTINCT_ROOMS", "as one room")


func _test_first_home_layouts() -> void:
    var mission := content.mission("first_home")
    var single := builds.new_site("flat_40_24")
    builds.first_home_single(single)
    var report := MissionEvaluator.evaluate(mission, single)
    check(report.can_submit(), "the single-storey home is valid: %s" % [_failed_ids(report)])
    var double := builds.new_site("flat_40_24")
    builds.first_home_two_storeys(double)
    report = MissionEvaluator.evaluate(mission, double)
    check(report.can_submit(), "the two-storey home is valid: %s" % [_failed_ids(report)])
    check(_result(report, "two_bedrooms")["satisfied"] == false, "both beds share a bedroom")
    builds.place(double, "window_basic", 6, 8)
    builds.place(double, "window_basic", 10, 2)
    builds.place(double, "bench_basic", 0, 0)
    builds.place(double, "grass_patch", 0, 0)
    builds.place(double, "grass_patch", 2, 0)
    report = MissionEvaluator.evaluate(mission, double)
    check(_result(report, "windows")["satisfied"], "two windows of the rooms")
    check(_result(report, "garden")["satisfied"], "a bench and grass outside")


func _test_first_home_failures() -> void:
    var mission := content.mission("first_home")

    var open_roof := builds.new_site("flat_40_24")
    var ids := builds.first_home_single(open_roof)
    open_roof.remove_instance(ids["roof"][3])
    var report := MissionEvaluator.evaluate(mission, open_roof)
    check(not report.can_submit(), "an open roof fails")
    check_equal(_result(report, "room")["hint_key"], "HINT_NO_ROOM", "because there is no room")
    check_equal(_result(report, "beds")["hint_key"], "HINT_NOT_INDOORS", "the beds are outdoors")

    var hidden := builds.new_site("flat_40_24")
    ids = builds.first_home_single(hidden)
    hidden.remove_instance(ids["bed_2"])
    builds.place(hidden, "wall_wood", 24, 0)
    builds.place_row(hidden, "roof_flat", 20, 24, 6)
    var bed := builds.place(hidden, "bed_single", 21, 0)
    report = MissionEvaluator.evaluate(mission, hidden)
    var beds := _result(report, "beds")
    check(not report.can_submit(), "a bed in a room without a door fails")
    check_equal(_failed_ids(report), ["beds"] as Array[String], "only the beds fail")
    check_equal(beds["hint_key"], "HINT_WALL_IN_THE_WAY", "because a wall shuts the bed in")
    check_equal(beds["instances"], [bed], "and the bed is highlighted")

    var unsupported := builds.new_site("flat_40_24")
    ids = builds.first_home_single(unsupported)
    unsupported.remove_instance(ids["right_wall"])
    report = MissionEvaluator.evaluate(mission, unsupported)
    var support := _result(report, "supported")
    check(not support["satisfied"], "a roof without its wall fails")
    check_equal(support["hint_key"], "ERROR_OVERHANG", "because the roof overhangs")
    check(support["instances"].has(ids["roof"][7]), "and the far roof is highlighted")


func _test_garden_and_workshop() -> void:
    var garden := content.mission("garden_for_everyone")
    var grid := builds.new_site("flat_40_24")
    builds.garden(grid)
    var report := MissionEvaluator.evaluate(garden, grid)
    check(report.can_submit(), "the garden is valid: %s" % [_failed_ids(report)])
    check(_result(report, "flower_beds")["satisfied"], "with four flower beds")
    check(_result(report, "two_seating_areas")["satisfied"], "and seats in the west and east")

    var workshop := content.mission("neighbourhood_workshop")
    var rooms := builds.new_site("flat_40_24")
    builds.workshop(rooms)
    report = MissionEvaluator.evaluate(workshop, rooms)
    check(report.can_submit(), "the workshop is valid: %s" % [_failed_ids(report)])
    var one_room := builds.new_site("flat_40_24")
    builds.first_home_single(one_room)
    report = MissionEvaluator.evaluate(workshop, one_room)
    check_equal(_result(report, "rooms")["current"], 0, "a home without lamps is no workshop")
    var lamp_room := builds.new_site("flat_40_24")
    builds.workshop(lamp_room)
    lamp_room.remove_instance(lamp_room.at(WorldGrid.SLOT_EDGE_V, Vector2i(12, 0)))
    lamp_room.remove_instance(lamp_room.at(WorldGrid.SLOT_EDGE_V, Vector2i(12, 4)))
    report = MissionEvaluator.evaluate(workshop, lamp_room)
    check_equal(_result(report, "rooms")["current"], 1, "one big room can not count twice")
