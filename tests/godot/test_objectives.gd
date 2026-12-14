extends "res://tests/godot/godot_test.gd"
## Check the objectives and the evaluation of a mission: the validation of
## every parameter, every objective type of [constant Objectives.TYPES] with
## its current and required values, its hint and the parts it highlights (the
## options of usable_tag_count, the rooms, the matching of distinct rooms, the
## zones, the green area, the protected parts, the height, the forbidden zone,
## the support and the composite all_of), and that only the mandatory
## objectives decide the submission (DESIGN.md, 5 and 12).

const ZONES := {
    "yard": {"rect": [0, 0, 4, 4], "name": "the yard"},
    "inside": {"rect": [5, 0, 2, 2], "name": "inside"},
    "behind": {"rect": [20, 0, 4, 4], "name": "behind"},
    "far": {"rect": [30, 0, 4, 4], "name": "far away"},
    "sky": {"rect": [0, 12, 4, 4], "name": "the sky"},
    "west": {"rect": [0, 0, 4, 24], "name": "the west"},
    "east": {"rect": [10, 0, 30, 24], "name": "the east"},
    "lane": {"rect": [20, 0, 2, 6], "name": "the lane"},
}

var content: ContentDb
var mission := {"zones": ZONES, "mandatory_objectives": [], "optional_objectives": []}


func _run() -> void:
    content = ContentDb.get_default()
    check(content.errors.is_empty(), "the content loads without errors: %s" % [content.errors])
    _test_validate_valid()
    _test_validate_problems()
    _test_result_fields()
    _test_usable_tag_count()
    _test_enclosed_room_count()
    _test_room_with_tags()
    _test_distinct_rooms()
    _test_zones()
    _test_green_area()
    _test_preserve_instances()
    _test_max_height()
    _test_forbidden_occupancy()
    _test_no_unsupported_parts()
    _test_all_of()
    _test_mission_evaluator()


func _grid() -> WorldGrid:
    return WorldGrid.new(content, 40, 24)


func _add(grid: WorldGrid, part_id: String, x: int, y: int) -> int:
    var instance := PartInstance.create(grid.allocate_id(), part_id, Vector2i(x, y))
    grid.add_instance(instance)
    return instance.id


func _roof(grid: WorldGrid, x0: int, x1: int, y := 6) -> void:
    var x := x0
    while x < x1:
        _add(grid, "roof_flat", x, y)
        x += 2


func _door(grid: WorldGrid, x: int) -> void:
    _add(grid, "door_wood", x, 0)
    _add(grid, "wall_short", x, 4)


func _objective(type: String, parameters := {}) -> Dictionary:
    var objective := {"id": "o", "type": type, "text": "Text {current} of {required}"}
    objective.merge(parameters)
    return objective


func _evaluate(objective: Dictionary, grid: WorldGrid) -> Dictionary:
    return Objectives.evaluate(objective, SiteAnalysis.analyse(grid), mission)


## One valid example of every implemented objective type.
func _examples() -> Dictionary:
    return {
        "usable_tag_count": _objective("usable_tag_count", {"tag": "table", "minimum": 1}),
        "enclosed_room_count":
        _objective("enclosed_room_count", {"minimum": 1, "minimum_width": 12}),
        "room_with_tags": _objective("room_with_tags", {"tags": ["table"], "minimum_count": 1}),
        "distinct_rooms_with_tags":
        _objective("distinct_rooms_with_tags", {"requirements": [{"tags": ["table"]}]}),
        "reachable_zone": _objective("reachable_zone", {"zone_id": "yard"}),
        "connected_zones": _objective("connected_zones", {"a": "yard", "b": "far"}),
        "green_area": _objective("green_area", {"minimum_cells": 2}),
        "preserve_instances": _objective("preserve_instances", {"ids": [1]}),
        "max_height": _objective("max_height", {"cells": 12}),
        "forbidden_occupancy": _objective("forbidden_occupancy", {"zone_id": "lane"}),
        "no_unsupported_parts": _objective("no_unsupported_parts"),
        "all_of": _objective("all_of", {"objectives": []}),
    }


func _test_validate_valid() -> void:
    var examples := _examples()
    var types: Array = Objectives.TYPES.keys()
    types.sort()
    var covered: Array = examples.keys()
    covered.sort()
    check_equal(covered, types, "every implemented type has an example")
    var grid := _grid()
    for type in examples:
        var objective: Dictionary = examples[type]
        check_equal(Objectives.validate(objective, mission, content), [] as Array[String], type)
        var result := _evaluate(objective, grid)
        check_equal(result["id"], "o", "%s evaluates with its ID" % type)
        check(result["satisfied"] is bool, "%s tells whether it is satisfied" % type)
    var full := _objective(
        "usable_tag_count",
        {
            "tag": "seat_capacity",
            "minimum": 2.0,
            "indoors": false,
            "outdoors": true,
            "zone": "west",
            "reachable": false,
            "count_instances": true,
            "gratitude": 2,
        }
    )
    check(Objectives.validate(full, mission, content).is_empty(), "every option of a tag count")
    var walk := _objective("connected_zones", {"a": "yard", "b": "far", "mode": "walk"})
    check(Objectives.validate(walk, mission, content).is_empty(), "walking between zones")
    var marked := _objective("usable_tag_count", {"tag": "seat_capacity", "minimum": 2.0})
    marked["?indoors"] = true
    check_equal(
        Objectives.validate(marked, mission, content),
        ["unknown parameter ?indoors"] as Array[String],
        "the optional marker in the data is a typo"
    )


func _problems(objective: Dictionary) -> Array[String]:
    return Objectives.validate(objective, mission, content)


func _expect_problem(objective: Dictionary, fragment: String, message: String) -> void:
    var problems := _problems(objective)
    check(problems.size() == 1 and fragment in problems[0], "%s: %s" % [message, problems])


func _test_validate_problems() -> void:
    for type in Objectives.FUTURE_TYPES:
        _expect_problem(_objective(str(type)), "not implemented", "the future type %s" % type)
    _expect_problem({"id": "o", "text": "T"}, "unknown objective type ''", "a missing type")
    _expect_problem(_objective("teleport"), "unknown objective type 'teleport'", "a made-up type")
    var nameless := {"type": "green_area", "minimum_cells": 2}
    var problems := _problems(nameless)
    check_equal(problems.size(), 2, "a missing ID and text: %s" % [problems])
    check("lacks the field id" in problems, "the ID is missing")
    check("lacks the field text" in problems, "the text is missing")
    _expect_problem(_objective("green_area"), "lacks the parameter minimum_cells", "no minimum")
    _expect_problem(
        _objective("green_area", {"minimum_cells": -1}),
        "minimum_cells must be a non-negative number",
        "a negative number"
    )
    _expect_problem(
        _objective("green_area", {"minimum_cells": "3"}),
        "minimum_cells must be a non-negative number",
        "a number as text"
    )
    _expect_problem(
        _objective("usable_tag_count", {"tag": "", "minimum": 1}), "tag must be a text", "no tag"
    )
    _expect_problem(
        _objective("usable_tag_count", {"tag": 5, "minimum": 1}), "tag must be a text", "a number"
    )
    _expect_problem(
        _objective("usable_tag_count", {"tag": "bench", "minimum": 1, "indoors": "yes"}),
        "indoors must be true or false",
        "a text for a flag"
    )
    _expect_problem(
        _objective("usable_tag_count", {"tag": "bench", "minimum": 1, "zone": "moon"}),
        "refers to the unknown zone moon",
        "an unknown zone of a tag count"
    )
    _expect_problem(
        _objective("room_with_tags", {"tags": "table", "minimum_count": 1}),
        "tags must be a list",
        "a text for a list"
    )
    _expect_problem(
        _objective("reachable_zone", {"zone_id": "moon"}), "unknown zone moon", "an unknown zone"
    )
    _expect_problem(
        _objective("forbidden_occupancy", {"zone_id": "moon"}),
        "unknown zone moon",
        "an unknown forbidden zone"
    )
    _expect_problem(
        _objective("connected_zones", {"a": "yard", "b": "moon"}),
        "parameter b refers to the unknown zone moon",
        "an unknown second zone"
    )
    _expect_problem(
        _objective("connected_zones", {"a": "yard", "b": "far", "mode": "wheelchair"}),
        "mode wheelchair is not implemented",
        "wheelchair objectives are not implemented"
    )
    _expect_problem(
        _objective("no_unsupported_parts", {"strict": true}),
        "unknown parameter strict",
        "an unknown parameter"
    )
    _expect_problem(
        _objective("green_area", {"minimum_cells": 2, "?minimum_cells": 3}),
        "unknown parameter ?minimum_cells",
        "the marker of an optional parameter is no name"
    )
    _expect_problem(
        _objective("all_of", {"objectives": {}}), "objectives must be a list", "a composite"
    )
    _expect_problem(_objective("preserve_instances", {"ids": 1}), "ids must be a list", "IDs")
    _expect_problem(_objective("max_height", {"cells": true}), "cells must be", "a flag")
    var zoneless := {"mandatory_objectives": [], "optional_objectives": []}
    problems = Objectives.validate(
        _objective("reachable_zone", {"zone_id": "yard"}), zoneless, content
    )
    check_equal(problems.size(), 1, "a mission without zones has no zone")
    var several := _problems(_objective("enclosed_room_count", {"minimum": -2, "size": 3}))
    check_equal(several.size(), 3, "every problem is reported: %s" % [several])


func _test_result_fields() -> void:
    var objective := _objective("green_area", {"minimum_cells": 3, "gratitude": 2})
    objective["id"] = "lawn"
    var result := _evaluate(objective, _grid())
    check_equal(result["id"], "lawn", "the ID")
    check_equal(result["text"], "Text {current} of {required}", "the text with its placeholders")
    check_equal(result["satisfied"], false, "not satisfied")
    check_equal(result["current"], 0, "the current value")
    check_equal(result["required"], 3, "the required value")
    check(not result.has("gratitude"), "the gratitude is the residents', not the result's")
    check_equal(result["cells"], [], "no cells")
    var plain := _evaluate(_objective("green_area", {"minimum_cells": 0}), _grid())
    check(plain["satisfied"], "zero green cells are enough for zero")


## A bench outside at the entry, a house with a door (a table, a chair and a
## lamp), a sealed house with a chair and a chair behind the walls.
func _seats_site() -> Dictionary:
    var grid := _grid()
    var ids := {}
    ids["bench"] = _add(grid, "bench_basic", 0, 0)
    _door(grid, 4)
    _add(grid, "wall_wood", 10, 0)
    _roof(grid, 4, 10)
    ids["table"] = _add(grid, "table_basic", 5, 0)
    ids["chair"] = _add(grid, "chair_basic", 7, 0)
    ids["lamp"] = _add(grid, "lamp_basic", 8, 0)
    _add(grid, "wall_wood", 12, 0)
    _add(grid, "wall_wood", 16, 0)
    _roof(grid, 12, 16)
    ids["sealed_chair"] = _add(grid, "chair_basic", 13, 0)
    ids["far_chair"] = _add(grid, "chair_basic", 20, 0)
    ids["grid"] = grid
    return ids


func _count(grid: WorldGrid, parameters: Dictionary) -> Dictionary:
    return _evaluate(_objective("usable_tag_count", parameters), grid)


func _test_usable_tag_count() -> void:
    var site := _seats_site()
    var grid: WorldGrid = site["grid"]
    var result := _count(grid, {"tag": "seat_capacity", "minimum": 3})
    check_equal(result["current"], 3, "a bench and a chair within reach seat three")
    check(result["satisfied"], "enough for three")
    check_equal(result["hint_key"], "", "no hint")
    check_equal(result["instances"], [], "nothing to highlight")
    result = _count(grid, {"tag": "seat_capacity", "minimum": 4})
    check(not result["satisfied"], "not enough for four")
    check_equal(result["hint_key"], "HINT_WALL_IN_THE_WAY", "walls shut two chairs off")
    check_equal(
        result["instances"], [site["sealed_chair"], site["far_chair"]], "which are highlighted"
    )
    result = _count(grid, {"tag": "seat_capacity", "minimum": 1, "count_instances": true})
    check_equal(result["current"], 2, "counting parts: a bench and a chair")
    result = _count(grid, {"tag": "seat_capacity", "minimum": 1, "reachable": false})
    check_equal(result["current"], 5, "without reaching, every seat counts")
    result = _count(grid, {"tag": "seat_capacity", "minimum": 2, "indoors": true})
    check_equal(result["current"], 1, "indoors and within reach, one chair")
    check_equal(
        result["instances"],
        [site["bench"], site["sealed_chair"], site["far_chair"]],
        "the bench, the sealed chair and the far chair are highlighted"
    )
    check_equal(result["hint_key"], "HINT_NOT_INDOORS", "the last one is outdoors")
    result = _count(
        grid, {"tag": "seat_capacity", "minimum": 1, "indoors": true, "reachable": false}
    )
    check_equal(result["current"], 2, "indoors without reaching, two chairs")
    result = _count(grid, {"tag": "seat_capacity", "minimum": 1, "outdoors": true})
    check_equal(result["current"], 2, "outdoors and within reach, the bench")
    result = _count(
        grid, {"tag": "seat_capacity", "minimum": 1, "outdoors": true, "reachable": false}
    )
    check_equal(result["current"], 3, "outdoors without reaching, the bench and the far chair")
    result = _count(grid, {"tag": "seat_capacity", "minimum": 1, "zone": "west"})
    check_equal(result["current"], 2, "in the west, the bench")
    result = _count(
        grid, {"tag": "seat_capacity", "minimum": 1, "zone": "east", "reachable": false}
    )
    check_equal(result["current"], 2, "in the east, the sealed and the far chair")
    result = _count(grid, {"tag": "seat_capacity", "minimum": 1, "zone": "east"})
    check_equal(result["current"], 0, "neither of which is within reach")
    check_equal(result["hint_key"], "HINT_WALL_IN_THE_WAY", "since walls are in the way")
    result = _count(grid, {"tag": "sleep_capacity", "minimum": 1})
    check_equal(result["current"], 0, "no beds")
    check_equal(result["hint_key"], "HINT_NONE_PLACED", "and none is placed")
    check_equal(result["instances"], [], "nothing to highlight")
    result = _count(grid, {"tag": "seat_capacity", "minimum": 6, "reachable": false})
    check_equal(result["hint_key"], "HINT_NOT_ENOUGH", "five seats are not enough for six")
    result = _count(grid, {"tag": "bench", "minimum": 1, "indoors": true, "reachable": false})
    check_equal(result["hint_key"], "HINT_NOT_INDOORS", "the bench is outdoors")
    result = _count(grid, {"tag": "lighting", "minimum": 1, "outdoors": true})
    check_equal(result["hint_key"], "HINT_NOT_OUTDOORS", "the lamp is indoors")
    check_equal(result["instances"], [site["lamp"]], "and highlighted")
    result = _count(grid, {"tag": "bench", "minimum": 1, "zone": "east"})
    check_equal(result["hint_key"], "HINT_NOT_IN_ZONE", "the bench is in the west")
    check_equal(result["instances"], [site["bench"]], "and highlighted")
    result = _count(grid, {"tag": "lighting", "minimum": 1, "indoors": true})
    check(result["satisfied"], "a lamp indoors")
    result = _count(grid, {"tag": "bench", "minimum": 1, "count_instances": true})
    check_equal(result["current"], 1, "a plain tag counts one per part")
    var low := _grid()
    _add(low, "bench_basic", 20, 0)
    _add(low, "floor_wood", 20, 1)
    _add(low, "floor_wood", 22, 1)
    result = _count(low, {"tag": "bench", "minimum": 1})
    check_equal(result["hint_key"], "HINT_NO_ROOM_TO_STAND", "a floor just above the bench")


func _room_count(grid: WorldGrid, parameters: Dictionary) -> Dictionary:
    return _evaluate(_objective("enclosed_room_count", parameters), grid)


func _test_enclosed_room_count() -> void:
    var grid: WorldGrid = _seats_site()["grid"]
    var result := _room_count(grid, {"minimum": 1, "minimum_width": 6})
    check(result["satisfied"], "a room 6 cells wide with a door")
    result = _room_count(grid, {"minimum": 2, "minimum_width": 4})
    check_equal(result["current"], 1, "the sealed room does not count")
    check_equal(result["hint_key"], "HINT_ROOM_NO_ENTRANCE", "because it has no way in")
    result = _room_count(grid, {"minimum": 2, "minimum_width": 4, "accessible": false})
    check(result["satisfied"], "unless a way in is not required")
    check_equal(result["current"], 2, "then both count")
    result = _room_count(grid, {"minimum": 2, "minimum_width": 5, "accessible": false})
    check_equal(result["current"], 1, "a room 4 cells wide is narrower than 5")
    check_equal(result["hint_key"], "HINT_ROOM_TOO_NARROW", "which is the hint")
    result = _room_count(grid, {"minimum": 1, "minimum_width": 7})
    check_equal(result["hint_key"], "HINT_ROOM_TOO_NARROW", "6 cells are less than 7")
    result = _room_count(grid, {"minimum": 3, "minimum_width": 1, "accessible": false})
    check_equal(result["hint_key"], "HINT_MORE_ROOMS", "two good rooms, and one more")
    result = _room_count(_grid(), {"minimum": 1, "minimum_width": 1})
    check_equal(result["current"], 0, "an empty site has no room")
    check_equal(result["hint_key"], "HINT_NO_ROOM", "which is the hint")
    result = _room_count(_grid(), {"minimum": 0, "minimum_width": 1})
    check(result["satisfied"], "no room is needed for zero")
    check_equal(result["hint_key"], "", "without a hint")


func _test_room_with_tags() -> void:
    var grid: WorldGrid = _seats_site()["grid"]
    var tags := ["table", "seat_capacity", "lighting"]
    var result := _evaluate(_objective("room_with_tags", {"tags": tags, "minimum_count": 1}), grid)
    check(result["satisfied"], "a room with a table, a seat and a lamp")
    check_equal(result["current"], 1, "one such room")
    result = _evaluate(
        _objective("room_with_tags", {"tags": tags + ["sleep_capacity"], "minimum_count": 1}), grid
    )
    check(not result["satisfied"], "without a bed")
    check_equal(result["hint_key"], "HINT_ROOM_LACKS", "something is missing")
    check_equal(result["hint_values"], {"part": "Bed"}, "the bed, by name")
    result = _evaluate(
        _objective("room_with_tags", {"tags": tags, "minimum_count": 1, "minimum_width": 7}), grid
    )
    check(not result["satisfied"], "the room is too narrow for 7 cells")
    result = _evaluate(
        _objective("room_with_tags", {"tags": ["seat_capacity"], "minimum_count": 2}), grid
    )
    check_equal(result["current"], 1, "the chair in the sealed room is not usable")
    var outdoor := _grid()
    _add(outdoor, "table_basic", 1, 0)
    _add(outdoor, "chair_basic", 3, 0)
    result = _evaluate(
        _objective("room_with_tags", {"tags": ["table"], "minimum_count": 1}), outdoor
    )
    check(not result["satisfied"], "a table outdoors is in no room")
    check_equal(result["hint_key"], "HINT_NO_ROOM", "as there is none")
    var apart := _two_rooms()
    var chair := _add(apart, "chair_basic", 13, 0)
    result = _evaluate(
        _objective("room_with_tags", {"tags": ["lighting", "seat_capacity"], "minimum_count": 1}),
        apart
    )
    check_equal(result["hint_key"], "HINT_SAME_ROOM", "the lamp and the chair are apart")
    check_equal(result["instances"], [chair], "and the chair is highlighted")


## Two rooms side by side with doors: a table and a lamp in the left one, a
## table in the right one.
func _two_rooms() -> WorldGrid:
    var grid := _grid()
    _door(grid, 4)
    _door(grid, 10)
    _add(grid, "wall_wood", 16, 0)
    _roof(grid, 4, 16)
    _add(grid, "table_basic", 5, 0)
    _add(grid, "lamp_basic", 8, 0)
    _add(grid, "table_basic", 11, 0)
    return grid


func _distinct(grid: WorldGrid, requirements: Array) -> Dictionary:
    return _evaluate(_objective("distinct_rooms_with_tags", {"requirements": requirements}), grid)


func _test_distinct_rooms() -> void:
    var grid := _two_rooms()
    check_equal(RoomDetector.detect(grid).rooms.size(), 2, "two rooms")
    var result := _distinct(grid, [{"tags": ["table"]}, {"tags": ["lighting"]}])
    check(result["satisfied"], "the table room gives way to the lamp room")
    check_equal(result["current"], 2, "both requirements are matched")
    check_equal(result["required"], 2, "of two")
    result = _distinct(grid, [{"tags": ["lighting"]}, {"tags": ["lighting"]}])
    check_equal(result["current"], 1, "one lamp room can not count twice")
    check_equal(result["hint_key"], "HINT_ROOM_LACKS", "the other room lacks a lamp")
    check_equal(result["hint_values"], {"part": "Lamp"}, "named")
    result = _distinct(grid, [{"tags": ["table"]}, {"tags": ["table"]}, {"tags": ["table"]}])
    check_equal(result["current"], 2, "three tables need three rooms")
    result = _distinct(grid, [{"tags": ["table"], "minimum_width": 7}])
    check_equal(result["current"], 0, "the rooms are too narrow")
    result = _distinct(grid, [])
    check(result["satisfied"], "no requirements are met")
    check_equal(result["required"], 0, "with nothing required")
    var matching := [[0, 1], [0], [1, 2], [2]]
    check_equal(Objectives._max_matching(matching), 3, "the matching shifts the earlier choices")
    check_equal(Objectives._max_matching([[5], [5], [5]]), 1, "one room for three")
    check_equal(Objectives._max_matching([[], [1]]), 1, "a requirement without a room")


func _test_zones() -> void:
    var grid := _two_rooms()
    var result := _evaluate(_objective("reachable_zone", {"zone_id": "yard"}), grid)
    check(result["satisfied"], "the yard at the entry is reachable")
    check_equal(result["current"], 1, "one of one")
    result = _evaluate(_objective("reachable_zone", {"zone_id": "behind"}), grid)
    check(not result["satisfied"], "behind the house is not")
    check_equal(result["hint_key"], "HINT_WALL_IN_THE_WAY", "the wall is in the way")
    result = _evaluate(_objective("reachable_zone", {"zone_id": "sky"}), grid)
    check(not result["satisfied"], "nobody stands in the sky")
    check_equal(result["hint_key"], "HINT_ZONE_NO_GROUND", "with nothing to stand on")
    result = _evaluate(_objective("connected_zones", {"a": "yard", "b": "inside"}), grid)
    check(result["satisfied"], "the door connects the yard and the room")
    result = _evaluate(_objective("connected_zones", {"a": "yard", "b": "behind"}), grid)
    check(not result["satisfied"], "the wall separates the yard from behind")
    check_equal(result["hint_key"], "HINT_ZONES_NOT_CONNECTED", "which is the hint")
    result = _evaluate(_objective("connected_zones", {"a": "behind", "b": "far"}), grid)
    check(result["satisfied"], "two zones are connected without the entry")
    result = _evaluate(_objective("connected_zones", {"a": "behind", "b": "yard"}), grid)
    check(not result["satisfied"], "and the wall separates both ways")
    var open := _grid()
    result = _evaluate(_objective("connected_zones", {"a": "yard", "b": "far"}), open)
    check(result["satisfied"], "an open site connects everything on the ground")
    result = _evaluate(_objective("connected_zones", {"a": "sky", "b": "yard"}), open)
    check(not result["satisfied"], "but not the sky")


func _test_green_area() -> void:
    var grid := _grid()
    var objective := _objective("green_area", {"minimum_cells": 6})
    _add(grid, "grass_patch", 2, 0)
    _add(grid, "flower_bed", 2, 0)
    _add(grid, "flower_bed", 4, 0)
    _add(grid, "grass_patch", 10, 0)
    var result := _evaluate(objective, grid)
    check_equal(result["current"], 6, "grass and flowers count once per cell")
    check(result["satisfied"], "six of six")
    _add(grid, "tree_small", 20, 0)
    _add(grid, "bench_basic", 30, 0)
    check_equal(_evaluate(objective, grid)["current"], 6, "trees and benches are not green")
    var upstairs := _grid()
    _add(upstairs, "wall_wood", 4, 0)
    _add(upstairs, "floor_wood", 4, 6)
    _add(upstairs, "grass_patch", 4, 6)
    _add(upstairs, "grass_patch", 4, 0)
    check_equal(_evaluate(objective, upstairs)["current"], 4, "green on a floor counts, too")
    check_equal(_evaluate(objective, upstairs)["hint_key"], "HINT_MORE_GREEN", "two more")
    check_equal(_evaluate(objective, _grid())["hint_key"], "HINT_NO_GREEN", "none yet")


func _test_preserve_instances() -> void:
    var site := {
        "id": "test",
        "width": 40,
        "height": 24,
        "entry": [0, 0],
        "initial_instances":
        [
            {"id": 1, "definition_id": "tree_small", "anchor": [20, 0]},
            {"id": 2, "definition_id": "wall_wood", "anchor": [30, 0]},
        ],
    }
    var grid := WorldGrid.from_site(content, site)
    var player := _add(grid, "bench_basic", 1, 0)
    var result := _evaluate(_objective("preserve_instances", {"ids": [1, 2]}), grid)
    check(result["satisfied"], "both protected parts are there")
    check_equal(result["current"], 2, "two of two")
    check_equal(result["instances"], [], "nothing is missing")
    result = _evaluate(_objective("preserve_instances", {"ids": [1, player]}), grid)
    check(not result["satisfied"], "a part of the player is not protected")
    check_equal(result["instances"], [player], "and is highlighted")
    result = _evaluate(_objective("preserve_instances", {"ids": [1.0, 2.0]}), grid)
    check(result["satisfied"], "the IDs may be JSON numbers")
    grid.remove_instance(2)
    result = _evaluate(_objective("preserve_instances", {"ids": [1, 2]}), grid)
    check(not result["satisfied"], "a protected part which is gone")
    check_equal(result["current"], 1, "one of two")
    check_equal(result["required"], 2, "is kept")
    check_equal(result["instances"], [2], "the missing one is named")
    check_equal(result["hint_key"], "HINT_MUST_STAY", "which is the hint")
    result = _evaluate(_objective("preserve_instances", {"ids": []}), grid)
    check(result["satisfied"], "nothing to keep")


func _test_max_height() -> void:
    var grid := _grid()
    var objective := _objective("max_height", {"cells": 6})
    var result := _evaluate(objective, grid)
    check(result["satisfied"], "an empty site is low")
    check_equal(result["current"], 0, "of height 0")
    _add(grid, "wall_wood", 4, 0)
    _add(grid, "wall_wood", 8, 0)
    _roof(grid, 4, 8)
    result = _evaluate(objective, grid)
    check(result["satisfied"], "a house up to the roof at 6")
    check_equal(result["current"], 6, "is 6 high")
    var tall := _add(grid, "wall_short", 4, 6)
    var tree := _add(grid, "tree_small", 20, 2)
    result = _evaluate(objective, grid)
    check(not result["satisfied"], "a wall on the roof is too high")
    check_equal(result["current"], 8, "the highest part reaches 8")
    check_equal(result["required"], 6, "of 6 allowed")
    check_equal(result["hint_key"], "HINT_TOO_HIGH", "which is the hint")
    check_equal(result["instances"], [tall, tree], "both high parts are highlighted")
    result = _evaluate(_objective("max_height", {"cells": 8}), grid)
    check(result["satisfied"], "exactly at the limit is fine")
    check_equal(result["hint_key"], "", "without a hint")
    check_equal(result["instances"], [], "and nothing to highlight")


func _test_forbidden_occupancy() -> void:
    var objective := _objective("forbidden_occupancy", {"zone_id": "lane"})
    var grid := _grid()
    var result := _evaluate(objective, grid)
    check(result["satisfied"], "an empty lane")
    check_equal(result["required"], 0, "nothing may be there")
    _add(grid, "wall_wood", 22, 0)
    _add(grid, "bench_basic", 16, 0)
    _add(grid, "roof_flat", 20, 6)
    result = _evaluate(objective, grid)
    check(result["satisfied"], "a wall on the right line of the lane and a roof above it")
    var bench := _add(grid, "bench_basic", 19, 0)
    var wall := _add(grid, "wall_short", 21, 3)
    var grass := _add(grid, "grass_patch", 24, 0)
    var back := _add(grid, "back_wall", 20, 0)
    result = _evaluate(objective, grid)
    check(not result["satisfied"], "a bench reaching into the lane")
    check_equal(result["current"], 3, "three parts are in the lane")
    check_equal(result["instances"], [bench, wall, back], "the bench, the wall and the back wall")
    check(grass not in result["instances"], "not the grass next to it")
    check_equal(result["hint_key"], "HINT_ZONE_MUST_STAY_FREE", "which is the hint")


func _test_no_unsupported_parts() -> void:
    var objective := _objective("no_unsupported_parts")
    var grid := _grid()
    var result := _evaluate(objective, grid)
    check(result["satisfied"], "an empty site stands")
    check_equal(result["required"], 0, "with no problems allowed")
    var lamp := _add(grid, "lamp_basic", 30, 4)
    var table := _add(grid, "table_basic", 10, 3)
    result = _evaluate(objective, grid)
    check(not result["satisfied"], "a floating lamp and table")
    check_equal(result["current"], 2, "two problems")
    check_equal(result["instances"], [lamp, table], "both highlighted, sorted")
    check_equal(result["hint_key"], "ERROR_UNSUPPORTED", "unsupported")
    var overhang := _grid()
    _add(overhang, "wall_wood", 10, 0)
    for x in [10, 12, 14]:
        _add(overhang, "floor_wood", x, 6)
    result = _evaluate(objective, overhang)
    check_equal(result["hint_key"], "ERROR_OVERHANG", "an overhang is named")
    var stairs := _grid()
    _add(stairs, "stairs_basic", 10, 0)
    result = _evaluate(objective, stairs)
    check_equal(result["hint_key"], "ERROR_TOP_LANDING", "stairs without a landing are named")


func _test_all_of() -> void:
    var grid: WorldGrid = _seats_site()["grid"]
    var seats := _objective(
        "usable_tag_count", {"tag": "seat_capacity", "minimum": 5, "indoors": true}
    )
    var height := _objective("max_height", {"cells": 1})
    var green := _objective("green_area", {"minimum_cells": 0})
    var objective := _objective("all_of", {"objectives": [green, seats, height]})
    var result := _evaluate(objective, grid)
    check(not result["satisfied"], "two of three fail")
    check_equal(result["current"], 1, "one of three is done")
    check_equal(result["required"], 3, "three are required")
    check_equal(result["hint_key"], "HINT_NOT_INDOORS", "the hint of the first failure")
    check_equal(result["instances"].size(), 3, "and its parts")
    objective = _objective("all_of", {"objectives": [height, seats]})
    check_equal(_evaluate(objective, grid)["hint_key"], "HINT_TOO_HIGH", "in their order")
    var nested := _objective(
        "all_of", {"objectives": [green, _objective("all_of", {"objectives": [green, green]})]}
    )
    result = _evaluate(nested, grid)
    check(result["satisfied"], "a nested composite of satisfied objectives")
    check_equal(result["current"], 2, "counts its direct parts")
    check_equal(result["hint_key"], "", "without a hint")
    result = _evaluate(_objective("all_of", {"objectives": []}), grid)
    check(result["satisfied"], "an empty composite is satisfied")
    check_equal(result["required"], 0, "and requires nothing")
    var deep := _objective(
        "all_of", {"objectives": [_objective("all_of", {"objectives": [height]})]}
    )
    result = _evaluate(deep, grid)
    check(not result["satisfied"], "a failure deep inside fails the whole")
    check_equal(result["hint_key"], "HINT_TOO_HIGH", "with the deep hint")


func _test_mission_evaluator() -> void:
    var test_mission := {
        "zones": ZONES,
        "mandatory_objectives":
        [
            _objective("no_unsupported_parts"),
            _objective("green_area", {"minimum_cells": 0}),
        ],
        "optional_objectives":
        [
            _objective("green_area", {"minimum_cells": 100}),
            _objective("usable_tag_count", {"tag": "seat_capacity", "minimum": 1}),
        ],
    }
    test_mission["mandatory_objectives"][1]["id"] = "green"
    test_mission["optional_objectives"][0]["id"] = "meadow"
    test_mission["optional_objectives"][1]["id"] = "seats"
    var grid: WorldGrid = _seats_site()["grid"]
    var report := MissionEvaluator.evaluate(test_mission, grid)
    check(report.analysis != null and report.analysis.grid == grid, "the analysis of the site")
    check_equal(report.mandatory.size(), 2, "two mandatory results")
    check_equal(report.optional.size(), 2, "two optional results")
    check_equal(report.mandatory[1]["id"], "green", "in their order")
    check(report.can_submit(), "a failed optional objective does not block")
    check_equal(report.satisfied_optional_ids(), ["seats"] as Array[String], "the fulfilled wishes")
    _add(grid, "lamp_basic", 30, 5)
    report = MissionEvaluator.evaluate(test_mission, grid)
    check(not report.can_submit(), "a failed mandatory objective blocks")
    check_equal(report.satisfied_optional_ids(), ["seats"] as Array[String], "the wishes stay")
    var free := {"zones": {}, "mandatory_objectives": [], "optional_objectives": []}
    report = MissionEvaluator.evaluate(free, _grid())
    check(report.can_submit(), "a mission without objectives can be submitted")
    check(report.satisfied_optional_ids().is_empty(), "and fulfils no wishes")
    for id in content.mission_order:
        var real := MissionEvaluator.evaluate(content.mission(id), _grid())
        check(not real.can_submit(), "%s is not solved by an empty site" % id)
        check_equal(
            real.mandatory.size(),
            content.mission(id)["mandatory_objectives"].size(),
            "%s evaluates every mandatory objective" % id
        )
