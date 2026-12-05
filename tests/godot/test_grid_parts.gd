extends "res://tests/godot/godot_test.gd"
## Check the part definitions, the part instances and the grid of a site: the
## tags and their capacities, the footprints of each layer, the mirroring, the
## serialization of the instances, the canonical edges, the bounds of every
## layer, the conflicts of the slots, the crossings of edges and volumes, the
## sorted IDs, the picking order and loading a saved site (DESIGN.md, 2.1, 2.2
## and 12).

var content: ContentDb


func _run() -> void:
    content = ContentDb.get_default()
    check(content.errors.is_empty(), "the content loads without errors: %s" % [content.errors])
    _test_part_def_from_dict()
    _test_part_def_footprints()
    _test_part_def_mirror()
    _test_part_def_content()
    _test_part_instance()
    _test_part_instance_malformed()
    _test_canonical_edges()
    _test_bounds()
    _test_slot_conflicts()
    _test_crossings()
    _test_ids()
    _test_add_and_remove()
    _test_pick_at()
    _test_top_of()
    _test_from_site()
    _test_load_dict()


func _record(layer: String, footprint: Array, extra := {}) -> Dictionary:
    var record := {
        "id": "thing",
        "name": "Thing",
        "description": "A thing.",
        "category_id": "furniture",
        "layer": layer,
        "footprint": footprint,
        "mass": 2,
        "tags": ["seat_capacity:3", "bench"],
        "support_rule": "base",
        "visual_id": "thing",
    }
    record.merge(extra, true)
    return record


func _test_part_def_from_dict() -> void:
    var definition := PartDef.from_dict(_record("volume", [3, 2]))
    check_equal(definition.id, "thing", "the ID is read")
    check_equal(definition.footprint, Vector2i(3, 2), "the footprint is read")
    check_equal(definition.mass, 2, "the mass is read")
    check(definition.has_tag("bench"), "a plain tag is present")
    check_equal(definition.tag_value("bench"), 1, "a plain tag has the value 1")
    check(definition.has_tag("seat_capacity"), "a capacity tag is present by its name")
    check_equal(definition.tag_value("seat_capacity"), 3, "a capacity tag has its value")
    check(not definition.has_tag("seat_capacity:3"), "the tag is stored without its value")
    check_equal(definition.tag_value("table"), 0, "a missing tag has the value 0")
    check_equal(
        definition.interaction_offsets,
        [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)] as Array[Vector2i],
        "by default, people use a part from its bottom row"
    )
    check_equal(definition.colour_variants, 1, "one colour by default")
    check(not definition.can_mirror(), "no mirroring by default")
    check_equal(definition.craft_skill, "", "no craft skill by default")
    check(definition.blocked_cells.is_empty(), "nothing blocks by default")
    check(definition.landings.is_empty(), "no landings by default")

    var explicit := (
        PartDef
        . from_dict(
            _record(
                "volume",
                [6, 6],
                {
                    "interaction_offsets": [],
                    "landings": [[0, 0], [5, 6]],
                    "blocked_cells": [[1, 0]],
                    "allowed_transforms": ["mirror"],
                    "colour_variants": 0,
                }
            )
        )
    )
    check(explicit.interaction_offsets.is_empty(), "explicit empty interaction offsets stay empty")
    check_equal(
        explicit.landings, [Vector2i(0, 0), Vector2i(5, 6)] as Array[Vector2i], "the landings"
    )
    check_equal(explicit.blocked_cells, [Vector2i(1, 0)] as Array[Vector2i], "the blocked cells")
    check(explicit.can_mirror(), "mirroring is allowed")
    check_equal(explicit.colour_variants, 1, "at least one colour variant")

    var edge := PartDef.from_dict(_record("edge_h", [2, 0]))
    check(edge.interaction_offsets.is_empty(), "an edge part has no interaction offsets")
    check(not edge.is_cell_layer(), "edge_h is not a cell layer")
    check(not PartDef.from_dict(_record("edge_v", [0, 2])).is_cell_layer(), "nor is edge_v")
    for layer in ["volume", "decor", "surface", "background", "window"]:
        check(
            PartDef.from_dict(_record(layer, [1, 1])).is_cell_layer(), "%s is a cell layer" % layer
        )


func _test_part_def_footprints() -> void:
    var cases := [
        ["edge_h", [2, 0], true],
        ["edge_h", [1, 0], true],
        ["edge_h", [0, 0], false],
        ["edge_h", [2, 1], false],
        ["edge_v", [0, 6], true],
        ["edge_v", [0, 0], false],
        ["edge_v", [1, 6], false],
        ["volume", [1, 1], true],
        ["volume", [3, 0], false],
        ["volume", [0, 2], false],
        ["decor", [2, 1], true],
        ["surface", [0, 1], false],
        ["background", [2, 6], true],
        ["window", [2, -1], false],
    ]
    for item in cases:
        var definition := PartDef.from_dict(_record(str(item[0]), item[1]))
        check_equal(
            definition.has_valid_footprint(),
            bool(item[2]),
            "the footprint %s of %s is valid" % [item[1], item[0]]
        )


func _test_part_def_mirror() -> void:
    var definition := PartDef.from_dict(_record("volume", [3, 2]))
    check_equal(definition.mirror_offset(Vector2i(0, 1), false), Vector2i(0, 1), "unmirrored stays")
    check_equal(definition.mirror_offset(Vector2i(0, 1), true), Vector2i(2, 1), "left goes right")
    check_equal(definition.mirror_offset(Vector2i(2, 0), true), Vector2i(0, 0), "right goes left")
    check_equal(definition.mirror_offset(Vector2i(1, 0), true), Vector2i(1, 0), "the middle stays")
    for x in range(3):
        var offset := Vector2i(x, 1)
        check_equal(
            definition.mirror_offset(definition.mirror_offset(offset, true), true),
            offset,
            "mirroring twice is the identity for %s" % [offset]
        )
    var stairs := content.part("stairs_basic")
    check_equal(stairs.mirror_offset(stairs.landings[1], true), Vector2i(0, 6), "the stairs mirror")
    check_equal(
        stairs.mirror_offset(stairs.landings[0], true),
        Vector2i(5, 0),
        "and their foot goes to the other side"
    )


func _test_part_def_content() -> void:
    check_equal(content.part("bench_basic").tag_value("seat_capacity"), 2, "a bench seats two")
    check_equal(content.part("sofa_basic").tag_value("seat_capacity"), 3, "a sofa seats three")
    check_equal(content.part("bed_single").tag_value("sleep_capacity"), 1, "a bed sleeps one")
    check_equal(content.part("bed_double").tag_value("sleep_capacity"), 2, "a double bed two")
    check(content.part("workbench").has_tag("table"), "a workbench is a table")
    check(content.part("kitchenette").has_tag("cooking"), "a little kitchen cooks")
    check(content.part("kitchenette").has_tag("hygiene"), "and washes")
    check(content.part("bathtub").has_tag("hygiene"), "a bathtub washes")
    check_equal(content.part("bunk_bed").tag_value("sleep_capacity"), 2, "a bunk bed sleeps two")
    check(content.part("door_wood").has_tag("traversable"), "a door is traversable")
    check(not content.part("wall_wood").has_tag("traversable"), "a wall is not")
    check(content.part("floor_wood").has_tag("walkable"), "a floor is walkable")
    check(not content.part("roof_flat").has_tag("walkable"), "a roof is not")
    check(content.part("door_wood").has_tag("weather_seal"), "a door seals the weather")
    check(not content.part("window_basic").has_tag("weather_seal"), "a window is no boundary")
    check_equal(content.part("door_wood").footprint, Vector2i(0, 4), "a door is 4 high")
    check_equal(content.part("stairs_basic").footprint, Vector2i(6, 6), "stairs are 6 x 6")
    check(content.part("part_that_does_not_exist") == null, "an unknown part is null")
    for id in content.part_order:
        check(content.part(id).has_valid_footprint(), "%s has a valid footprint" % id)


func _test_part_instance() -> void:
    var instance := PartInstance.create(7, "bed_single", Vector2i(3, 4), true, 2)
    check_equal(instance.id, 7, "the ID")
    check_equal(instance.anchor, Vector2i(3, 4), "the anchor")
    check(instance.mirrored, "mirrored")
    check_equal(instance.colour_variant, 2, "the colour variant")
    check(not instance.protected, "not protected by default")
    var record := instance.to_dict()
    check(not record.has("protected"), "an unprotected instance does not save the flag")
    check_equal(record["anchor"], [3, 4], "the anchor is saved as a list")
    var restored := PartInstance.from_dict(JSON.parse_string(JSON.stringify(record)))
    check(restored != null and restored.same_as(instance), "the instance roundtrips through JSON")
    check_equal(restored.colour_variant, 2, "with its colour")

    instance.protected = true
    check_equal(instance.to_dict()["protected"], true, "a protected instance saves the flag")
    var copy := instance.duplicate_instance()
    check(copy.protected and copy.same_as(instance), "a copy keeps everything")
    copy.anchor = Vector2i(9, 9)
    check_equal(instance.anchor, Vector2i(3, 4), "a copy is independent")
    check(not copy.same_as(instance), "a moved copy is not the same")

    var recoloured := instance.duplicate_instance()
    recoloured.colour_variant = 0
    check(recoloured.same_as(instance), "the colour does not change the identity")
    var flipped := instance.duplicate_instance()
    flipped.mirrored = false
    check(not flipped.same_as(instance), "mirroring does")
    var other_id := instance.duplicate_instance()
    other_id.id = 8
    check(not other_id.same_as(instance), "and so does the ID")
    var other_kind := instance.duplicate_instance()
    other_kind.definition_id = "bench_basic"
    check(not other_kind.same_as(instance), "and the kind")
    check(not instance.same_as(null), "nothing is not the same")

    var minimal := PartInstance.from_dict(
        {"id": 3, "definition_id": "lamp_basic", "anchor": [1, 2]}
    )
    check(minimal != null, "the optional fields may be missing")
    check(not minimal.mirrored and minimal.colour_variant == 0, "with their defaults")


func _test_part_instance_malformed() -> void:
    var malformed := [
        null,
        "bed",
        [1, 2],
        {"definition_id": "bed_single", "anchor": [1, 2]},
        {"id": 1, "anchor": [1, 2]},
        {"id": 1, "definition_id": "bed_single"},
        {"id": 1, "definition_id": "bed_single", "anchor": [1]},
        {"id": 1, "definition_id": "bed_single", "anchor": [1, 2, 3]},
        {"id": 1, "definition_id": "bed_single", "anchor": ["1", "2"]},
        {"id": 1, "definition_id": "bed_single", "anchor": "1,2"},
    ]
    for record in malformed:
        check(PartInstance.from_dict(record) == null, "%s is malformed" % [record])


func _grid() -> WorldGrid:
    return WorldGrid.new(content, 40, 24)


func _test_canonical_edges() -> void:
    var grid := _grid()
    grid.add_instance(PartInstance.create(1, "floor_wood", Vector2i(3, 6)))
    grid.add_instance(PartInstance.create(2, "wall_wood", Vector2i(10, 0)))
    check_equal(grid.at(WorldGrid.SLOT_EDGE_H, Vector2i(3, 6)), 1, "H(3,6) is the floor")
    check_equal(grid.at(WorldGrid.SLOT_EDGE_H, Vector2i(4, 6)), 1, "and H(4,6)")
    check_equal(grid.at(WorldGrid.SLOT_EDGE_H, Vector2i(5, 6)), 0, "but not H(5,6)")
    check_equal(grid.at(WorldGrid.SLOT_EDGE_V, Vector2i(3, 6)), 0, "nor V(3,6)")
    check(RoomDetector.sealed(grid, Vector2i(3, 5), Vector2i(0, 1)), "H(3,6) is above (3,5)")
    check(RoomDetector.sealed(grid, Vector2i(3, 6), Vector2i(0, -1)), "and below (3,6)")
    check(not RoomDetector.sealed(grid, Vector2i(3, 6), Vector2i(0, 1)), "not above (3,6)")
    check(RoomDetector.sealed(grid, Vector2i(9, 0), Vector2i(1, 0)), "V(10,0) is right of (9,0)")
    check(RoomDetector.sealed(grid, Vector2i(10, 0), Vector2i(-1, 0)), "and left of (10,0)")
    check(not RoomDetector.sealed(grid, Vector2i(10, 0), Vector2i(1, 0)), "not right of (10,0)")
    check(RoomDetector.sealed(grid, Vector2i(10, 5), Vector2i(-1, 0)), "the wall is 6 high")
    check(not RoomDetector.sealed(grid, Vector2i(10, 6), Vector2i(-1, 0)), "and not 7")
    check(RoomDetector.sealed(grid, Vector2i(20, 0), Vector2i(0, -1)), "the ground seals")
    check_equal(
        WorldGrid.slot_keys(content.part("wall_short"), Vector2i(4, 4)),
        [Vector2i(4, 4), Vector2i(4, 5)] as Array[Vector2i],
        "a short wall covers V(4,4) and V(4,5)"
    )
    check_equal(
        WorldGrid.slot_keys(content.part("table_basic"), Vector2i(1, 2)),
        [Vector2i(1, 2), Vector2i(2, 2)] as Array[Vector2i],
        "a table covers its 2 x 1 cells"
    )
    check_equal(
        WorldGrid.slot_map_name(content.part("floor_wood")), WorldGrid.SLOT_EDGE_H, "floors"
    )
    check_equal(WorldGrid.slot_map_name(content.part("door_wood")), WorldGrid.SLOT_EDGE_V, "doors")
    check_equal(WorldGrid.slot_map_name(content.part("bed_single")), WorldGrid.SLOT_CELLS, "beds")
    check_equal(WorldGrid.slot_map_name(content.part("lamp_basic")), WorldGrid.SLOT_CELLS, "decor")
    check_equal(
        WorldGrid.slot_map_name(content.part("grass_patch")), WorldGrid.SLOT_SURFACE, "grass"
    )
    check_equal(
        WorldGrid.slot_map_name(content.part("back_wall")), WorldGrid.SLOT_BACKGROUND, "back walls"
    )
    check_equal(
        WorldGrid.slot_map_name(content.part("window_basic")), WorldGrid.SLOT_WINDOW, "windows"
    )
    check(grid.cells_of(grid.instances[1]).is_empty(), "a floor has no cells")
    check_equal(grid.slots_of(grid.instances[2]).size(), 6, "a wall has 6 edges")


func _fits(grid: WorldGrid, part_id: String, x: int, y: int) -> bool:
    return grid.slots_in_bounds(content.part(part_id), Vector2i(x, y))


func _test_bounds() -> void:
    var grid := _grid()
    check(_fits(grid, "floor_wood", 0, 1), "a floor at the lowest row above the ground")
    check(_fits(grid, "floor_wood", 0, 0), "and on the ground, put aside")
    check(not _fits(grid, "floor_wood", 0, -1), "but not below it")
    check(_fits(grid, "floor_wood", 38, 24), "a floor at the top right corner")
    check(not _fits(grid, "floor_wood", 39, 24), "but not sticking out right")
    check(not _fits(grid, "floor_wood", 38, 25), "nor above the top")
    check(not _fits(grid, "floor_wood", -1, 5), "nor left of the site")
    check(_fits(grid, "wall_wood", 0, 0), "a wall on the left border")
    check(_fits(grid, "wall_wood", 40, 18), "a wall on the right border reaching the top")
    check(not _fits(grid, "wall_wood", 40, 19), "but not above the top")
    check(not _fits(grid, "wall_wood", -1, 0), "nor left of the site")
    check(not _fits(grid, "wall_wood", 5, -1), "nor below the ground")
    check(_fits(grid, "bed_single", 37, 22), "a bed in the top right corner")
    check(not _fits(grid, "bed_single", 38, 22), "not sticking out right")
    check(not _fits(grid, "bed_single", 37, 23), "nor at the top")
    check(not _fits(grid, "bed_single", 0, -1), "nor below the ground")
    check(not _fits(grid, "bed_single", -1, 0), "nor left of the site")
    check(_fits(grid, "back_wall", 38, 18), "a back wall in the top right corner")
    check(not _fits(grid, "back_wall", 38, 19), "but not higher")
    check(grid.cell_in_bounds(Vector2i(39, 23)), "the last cell is in the site")
    check(not grid.cell_in_bounds(Vector2i(40, 23)), "x = width is not")
    check(not grid.cell_in_bounds(Vector2i(39, 24)), "y = height is not")
    var result := grid.check_geometry(content.part("bed_single"), Vector2i(38, 0))
    check(not result.ok, "out of bounds is invalid")
    check_equal(result.reason_key, "ERROR_OUT_OF_BOUNDS", "with its reason")
    var small := WorldGrid.new(content, 8, 6)
    check(not small.slots_in_bounds(content.part("tree_small"), Vector2i(6, 0)), "a small site")
    check(small.slots_in_bounds(content.part("tree_small"), Vector2i(5, 1)), "its own size")


func _geometry(grid: WorldGrid, part_id: String, x: int, y: int) -> PlacementResult:
    return grid.check_geometry(content.part(part_id), Vector2i(x, y))


func _test_slot_conflicts() -> void:
    var grid := _grid()
    grid.add_instance(PartInstance.create(1, "table_basic", Vector2i(5, 0)))
    var lamp := _geometry(grid, "lamp_basic", 6, 0)
    check_equal(lamp.reason_key, "ERROR_OVERLAP", "decor and volume share the cells")
    check_equal(lamp.instance_ids, [1] as Array[int], "the table is in the way")
    check(_geometry(grid, "grass_patch", 5, 0).ok, "grass goes under a table")
    check(_geometry(grid, "back_wall", 5, 0).ok, "a back wall goes behind it")
    check(_geometry(grid, "window_basic", 5, 0).ok, "and a window")
    check(_geometry(grid, "lamp_basic", 7, 0).ok, "a lamp right of the table")
    grid.add_instance(PartInstance.create(2, "floor_wood", Vector2i(10, 6)))
    check(_geometry(grid, "wall_wood", 10, 6).ok, "a wall and a floor at the same point")
    check(_geometry(grid, "wall_wood", 10, 0).ok, "a wall right under a floor")
    check_equal(
        _geometry(grid, "roof_flat", 11, 6).reason_key, "ERROR_OVERLAP", "a roof onto a floor"
    )
    check(_geometry(grid, "roof_flat", 12, 6).ok, "a roof next to the floor")
    grid.add_instance(PartInstance.create(3, "wall_wood", Vector2i(20, 0)))
    check_equal(
        _geometry(grid, "door_wood", 20, 2).reason_key, "ERROR_OVERLAP", "a door into a wall"
    )
    check(_geometry(grid, "wall_short", 20, 6).ok, "a short wall on top of the wall")
    check(_geometry(grid, "wall_short", 21, 0).ok, "or next to it")
    var ignored := grid.check_geometry(content.part("wall_wood"), Vector2i(20, 2), [3])
    check(ignored.ok, "the ignored part is not in the way")
    grid.add_instance(PartInstance.create(4, "window_basic", Vector2i(30, 2)))
    check_equal(
        _geometry(grid, "window_large", 28, 3).reason_key, "ERROR_OVERLAP", "windows conflict"
    )
    check(_geometry(grid, "back_wall", 30, 0).ok, "a back wall behind a window")


func _test_crossings() -> void:
    var grid := _grid()
    grid.add_instance(PartInstance.create(1, "bed_single", Vector2i(10, 0)))
    check_equal(
        _geometry(grid, "wall_wood", 11, 0).reason_key, "ERROR_CROSSES_PART", "a wall in a bed"
    )
    check_equal(
        _geometry(grid, "wall_wood", 12, 0).instance_ids,
        [1] as Array[int],
        "the crossed bed is named"
    )
    check(_geometry(grid, "wall_wood", 10, 0).ok, "a wall left of the bed")
    check(_geometry(grid, "wall_wood", 13, 0).ok, "a wall right of the bed")
    check_equal(
        _geometry(grid, "floor_wood", 10, 1).reason_key, "ERROR_CROSSES_PART", "a floor in a bed"
    )
    check(_geometry(grid, "floor_wood", 10, 2).ok, "a floor on top of the bed")
    check(_geometry(grid, "wall_wood", 11, 2).ok, "a wall above the bed")

    var walls := _grid()
    walls.add_instance(PartInstance.create(1, "wall_wood", Vector2i(11, 0)))
    var bed := _geometry(walls, "bed_single", 10, 0)
    check_equal(bed.reason_key, "ERROR_CROSSES_PART", "a bed around a wall")
    check_equal(bed.instance_ids, [1] as Array[int], "names the wall")
    check(_geometry(walls, "bed_single", 11, 0).ok, "a bed right of the wall")
    check(_geometry(walls, "bed_single", 8, 0).ok, "a bed left of the wall")
    check(_geometry(walls, "grass_patch", 10, 0).ok, "grass is no volume")
    check(_geometry(walls, "back_wall", 10, 0).ok, "nor is a back wall")
    walls.add_instance(PartInstance.create(2, "floor_wood", Vector2i(20, 3)))
    check_equal(
        _geometry(walls, "ladder_basic", 20, 0).reason_key,
        "ERROR_CROSSES_PART",
        "a ladder through a floor"
    )
    check(_geometry(walls, "ladder_basic", 22, 0).ok, "a ladder beside the floor")
    check(_geometry(walls, "table_basic", 20, 1).ok, "a table on the floor")
    check(_geometry(walls, "chair_basic", 20, 1).ok, "a chair on the floor")
    check_equal(
        _geometry(walls, "chair_basic", 20, 2).reason_key,
        "ERROR_CROSSES_PART",
        "a chair around the floor"
    )


func _test_ids() -> void:
    var grid := _grid()
    check_equal(grid.allocate_id(), 1, "the first ID is 1")
    check_equal(grid.allocate_id(), 2, "then 2")
    grid.add_instance(PartInstance.create(9, "lamp_basic", Vector2i(1, 0)))
    grid.add_instance(PartInstance.create(5, "lamp_basic", Vector2i(3, 0)))
    grid.add_instance(PartInstance.create(12, "lamp_basic", Vector2i(5, 0)))
    check_equal(grid.sorted_ids(), [5, 9, 12] as Array[int], "the IDs are sorted")
    check_equal(grid.next_id, 13, "the next ID is past the largest")
    check_equal(grid.allocate_id(), 13, "and is allocated")
    grid.remove_instance(12)
    check_equal(grid.next_id, 14, "removing does not reuse IDs")
    check_equal(grid.sorted_ids(), [5, 9] as Array[int], "the removed ID is gone")


func _test_add_and_remove() -> void:
    var grid := _grid()
    grid.add_instance(PartInstance.create(1, "bed_single", Vector2i(2, 0)))
    check_equal(grid.at(WorldGrid.SLOT_CELLS, Vector2i(4, 1)), 1, "the bed fills its cells")
    check(grid.instance_in(WorldGrid.SLOT_CELLS, Vector2i(2, 0)) == grid.instances[1], "found")
    check(grid.instance_in(WorldGrid.SLOT_CELLS, Vector2i(5, 0)) == null, "nothing next to it")
    check(grid.remove_instance(77) == null, "removing an unknown part gives nothing")
    var removed := grid.remove_instance(1)
    check(removed != null and removed.id == 1, "removing gives the part")
    check_equal(grid.at(WorldGrid.SLOT_CELLS, Vector2i(4, 1)), 0, "and frees its cells")
    check(grid.instances.is_empty(), "the site is empty")
    var emitted := [0]
    grid.changed.connect(_count_signal.bind(emitted))
    grid.notify_changed()
    check_equal(emitted[0], 1, "the grid tells about changes")


func _count_signal(counter: Array) -> void:
    counter[0] = int(counter[0]) + 1


func _test_pick_at() -> void:
    var grid := _grid()
    check_equal(grid.pick_at(Vector2i(5, 1)), 0, "nothing to pick on an empty site")
    grid.add_instance(PartInstance.create(1, "back_wall", Vector2i(4, 0)))
    check_equal(grid.pick_at(Vector2i(5, 1)), 1, "the back wall")
    grid.add_instance(PartInstance.create(2, "grass_patch", Vector2i(4, 0)))
    check_equal(grid.pick_at(Vector2i(5, 0)), 2, "the grass before the back wall")
    check_equal(grid.pick_at(Vector2i(5, 1)), 1, "the back wall above the grass")
    grid.add_instance(PartInstance.create(3, "floor_wood", Vector2i(5, 2)))
    check_equal(grid.pick_at(Vector2i(5, 1)), 3, "the floor above before the background")
    check_equal(grid.pick_at(Vector2i(5, 2)), 3, "the floor below too")
    grid.add_instance(PartInstance.create(4, "wall_wood", Vector2i(6, 0)))
    check_equal(grid.pick_at(Vector2i(6, 0)), 4, "the wall on the left of the cell")
    check_equal(grid.pick_at(Vector2i(5, 0)), 4, "the wall on the right of the cell")
    check_equal(grid.pick_at(Vector2i(6, 2)), 4, "the left wall before the floor below")
    grid.add_instance(PartInstance.create(5, "window_basic", Vector2i(4, 3)))
    check_equal(grid.pick_at(Vector2i(5, 3)), 5, "the window before the walls and floors")
    grid.add_instance(PartInstance.create(6, "lamp_basic", Vector2i(5, 3)))
    check_equal(grid.pick_at(Vector2i(5, 3)), 6, "the furniture first")


func _test_top_of() -> void:
    var grid := _grid()
    grid.add_instance(PartInstance.create(1, "floor_wood", Vector2i(3, 6)))
    grid.add_instance(PartInstance.create(2, "wall_wood", Vector2i(3, 6)))
    grid.add_instance(PartInstance.create(3, "tree_small", Vector2i(10, 0)))
    grid.add_instance(PartInstance.create(4, "lamp_basic", Vector2i(20, 4)))
    check_equal(grid.top_of(grid.instances[1]), 6, "a floor reaches its height")
    check_equal(grid.top_of(grid.instances[2]), 12, "a wall from 6 reaches 12")
    check_equal(grid.top_of(grid.instances[3]), 5, "a small tree reaches 5")
    check_equal(grid.top_of(grid.instances[4]), 5, "a lamp at 4 reaches 5")


func _test_from_site() -> void:
    var site := {
        "id": "test",
        "width": 12,
        "height": 10,
        "entry": [1, 0],
        "initial_instances":
        [
            {"id": 40, "definition_id": "tree_small", "anchor": [5, 0]},
            {"id": 41, "definition_id": "wall_wood", "anchor": [10, 0]},
        ],
    }
    var grid := WorldGrid.from_site(content, site)
    check_equal(grid.width, 12, "the width of the site")
    check_equal(grid.height, 10, "the height of the site")
    check_equal(grid.entry, Vector2i(1, 0), "the entry of the site")
    check_equal(grid.sorted_ids(), [1, 2] as Array[int], "the initial parts are numbered 1, 2")
    check_equal(grid.instances[1].definition_id, "tree_small", "in their order")
    check(grid.instances[1].protected and grid.instances[2].protected, "and protected")
    check_equal(grid.next_id, 3, "the player's parts come after them")
    var flat := WorldGrid.from_site(content, content.site("flat_40_24"))
    check_equal(Vector2i(flat.width, flat.height), Vector2i(40, 24), "the flat site is 40 x 24")
    check(flat.instances.is_empty(), "and empty")


func _test_load_dict() -> void:
    var site := {
        "id": "test",
        "width": 40,
        "height": 24,
        "entry": [0, 0],
        "initial_instances": [{"id": 1, "definition_id": "tree_small", "anchor": [30, 0]}],
    }
    var grid := WorldGrid.from_site(content, site)
    grid.add_instance(PartInstance.create(2, "lamp_basic", Vector2i(1, 0)))
    var data := {
        "next_id": 50,
        "instances":
        [
            {"id": 1, "definition_id": "bed_single", "anchor": [1, 0], "protected": true},
            {"id": 3, "definition_id": "table_basic", "anchor": [4, 0], "mirrored": true},
            {"id": 4, "definition_id": "bench_basic", "anchor": [8, 0], "colour_variant": 99},
            {"id": 5, "definition_id": "chair_basic", "anchor": [12, 0], "colour_variant": -3},
            {"id": 0, "definition_id": "lamp_basic", "anchor": [14, 0]},
            {"id": 6, "definition_id": "lamp_basic", "anchor": [30, 1]},
            {"id": 3, "definition_id": "lamp_basic", "anchor": [20, 0]},
        ],
    }
    var problems := grid.load_dict(data)
    check_equal(grid.sorted_ids(), [1, 3, 4, 5] as Array[int], "the valid parts are loaded")
    check_equal(grid.instances[1].definition_id, "tree_small", "the protected tree stays")
    check(not grid.instances.has(2), "the old unprotected parts are gone")
    check(not grid.instances[3].mirrored, "a table which can not mirror is unmirrored")
    check_equal(grid.instances[4].colour_variant, 2, "a colour is clamped to the variants")
    check_equal(grid.instances[5].colour_variant, 0, "and not below zero")
    check_equal(
        problems.size(),
        3,
        "the invalid ID, the overlap and the duplicate ID are reported: %s" % [problems]
    )
    check(problems.has("duplicate instance ID 3"), "the duplicate ID is named")
    check_equal(grid.next_id, 50, "the next ID is restored")
    var saved := grid.to_dict()
    check_equal(saved["next_id"], 50, "the next ID is saved")
    check_equal(saved["instances"].size(), 4, "every instance is saved")
    check_equal(saved["instances"][0]["id"], 1, "in the order of the IDs")
