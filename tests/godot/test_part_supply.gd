extends "res://tests/godot/godot_test.gd"
## Check the yard of a puzzle level: it keeps the order of the level, counts
## the parts already on the site (but not the protected ones), never goes below
## zero, gives nothing from an empty or unknown place, takes back every part
## (also one which the level did not give) and never loses one (DESIGN.md, 2.4).

var content: ContentDb


func _run() -> void:
    content = ContentDb.get_default()
    check(content.errors.is_empty(), "the content loads without errors: %s" % [content.errors])
    _test_fresh_supply()
    _test_site_parts_are_taken()
    _test_take_and_give_back()
    _test_unknown_places_and_parts()
    _test_conservation()


func _total(supply: PartSupply) -> int:
    var total := 0
    for id in supply.counts:
        total += int(supply.counts[id])
    return total


func _test_fresh_supply() -> void:
    var supply := PartSupply.for_level({"wall_wood": 2, "floor_wood": 3.0, "lamp_basic": 1}, null)
    check_equal(
        supply.kinds,
        ["wall_wood", "floor_wood", "lamp_basic"] as Array[String],
        "the kinds keep the order of the level"
    )
    check_equal(supply.count(0), 2, "two walls")
    check_equal(supply.count(1), 3, "three floors (a JSON number)")
    check(supply.counts["floor_wood"] is int, "counted as an integer")
    check_equal(supply.count(2), 1, "one lamp")
    check_equal(_total(supply), 6, "six parts in all")
    var empty := PartSupply.for_level({}, null)
    check(empty.kinds.is_empty(), "a level without parts has an empty yard")
    check_equal(empty.take(0), "", "which gives nothing")


func _test_site_parts_are_taken() -> void:
    var grid := WorldGrid.new(content, 40, 24)
    var tree := PartInstance.create(grid.allocate_id(), "tree_small", Vector2i(30, 0))
    tree.protected = true
    grid.add_instance(tree)
    grid.add_instance(PartInstance.create(grid.allocate_id(), "lamp_basic", Vector2i(1, 0)))
    grid.add_instance(PartInstance.create(grid.allocate_id(), "lamp_basic", Vector2i(2, 0)))
    grid.add_instance(PartInstance.create(grid.allocate_id(), "lamp_basic", Vector2i(3, 0)))
    grid.add_instance(PartInstance.create(grid.allocate_id(), "table_basic", Vector2i(5, 0)))
    grid.add_instance(PartInstance.create(grid.allocate_id(), "stove_basic", Vector2i(8, 0)))
    var parts := {"tree_small": 1, "lamp_basic": 2, "table_basic": 2, "bed_single": 1}
    var supply := PartSupply.for_level(parts, grid)
    check_equal(supply.counts["tree_small"], 1, "the protected tree is not from the yard")
    check_equal(supply.counts["lamp_basic"], 0, "more lamps on the site than given: none left")
    check_equal(supply.counts["table_basic"], 1, "one table is on the site")
    check_equal(supply.counts["bed_single"], 1, "the bed is still in the yard")
    check(not supply.counts.has("stove_basic"), "a part of an older game gets no place yet")
    check_equal(supply.kinds.size(), 4, "only the level's kinds are in the yard")
    for id in supply.counts:
        check(int(supply.counts[id]) >= 0, "the count of %s is not negative" % id)


func _test_take_and_give_back() -> void:
    var supply := PartSupply.for_level({"chair_basic": 2, "bench_basic": 1}, null)
    check_equal(supply.take(0), "chair_basic", "take a chair")
    check_equal(supply.count(0), 1, "one chair left")
    check_equal(supply.take(0), "chair_basic", "take the other chair")
    check_equal(supply.count(0), 0, "no chair left")
    check_equal(supply.take(0), "", "an empty place gives nothing")
    check_equal(supply.count(0), 0, "and stays at zero")
    check_equal(supply.take(1), "bench_basic", "the bench is at its own place")
    supply.give_back("chair_basic")
    check_equal(supply.count(0), 1, "a chair given back is there again")
    check_equal(supply.kinds.size(), 2, "at its old place")
    supply.give_back("bench_basic")
    supply.give_back("bench_basic")
    check_equal(supply.count(1), 2, "the yard takes back more than it gave")


func _test_unknown_places_and_parts() -> void:
    var supply := PartSupply.for_level({"lamp_basic": 1}, null)
    check_equal(supply.count(-1), 0, "a place left of the yard has nothing")
    check_equal(supply.count(1), 0, "a place right of the yard has nothing")
    check_equal(supply.take(-1), "", "and gives nothing")
    check_equal(supply.take(5), "", "nor does a place far right")
    check_equal(supply.count(0), 1, "the lamp is untouched")
    supply.give_back("stove_basic")
    check_equal(supply.kinds, ["lamp_basic", "stove_basic"] as Array[String], "a new place")
    check_equal(supply.count(1), 1, "with the stove")
    supply.give_back("stove_basic")
    check_equal(supply.kinds.size(), 2, "a second stove takes no new place")
    check_equal(supply.count(1), 2, "but is counted")
    check_equal(supply.take(1), "stove_basic", "and the stove can be taken again")


func _test_conservation() -> void:
    var parts: Dictionary = content.mission("first_home")["parts"]
    var supply := PartSupply.for_level(parts, null)
    var total := _total(supply)
    var carried: Array[String] = []
    for _round in range(3):
        for index in range(supply.kinds.size()):
            var id := supply.take(index)
            if id != "":
                carried.append(id)
    check_equal(_total(supply) + carried.size(), total, "taking keeps every part")
    for id in supply.counts:
        check(int(supply.counts[id]) >= 0, "the count of %s is not negative" % id)
    while not carried.is_empty():
        supply.give_back(carried.pop_back())
    check_equal(_total(supply), total, "giving back brings every part back")
    for id in parts:
        check_equal(supply.counts[id], int(parts[id]), "%s is complete again" % id)
