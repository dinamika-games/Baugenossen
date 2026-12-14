extends "res://tests/godot/godot_test.gd"
## Check that the content is validated at load: a copy of the game's data loads
## without errors, and each kind of invalid content (a missing file or field, an
## unknown layer, support rule, category, part, resident, site, zone, mission or
## objective type, a bad footprint, stairs without two landings, a site too
## small, a level without parts, an objective twice, a gift or a title which
## is not valid) fails the load with a
## diagnostic which names the record (DESIGN.md, 5.2 and 12). The copies are
## written into user://tests/ and removed afterwards.

const FILES := ["parts.json", "sites.json", "residents.json", "missions.json", "gifts.json"]

var _serial := 0


func _run() -> void:
    _test_valid_copy()
    _test_default_content()
    _test_files()
    _test_parts()
    _test_sites_and_residents()
    _test_missions()
    _test_objectives()
    _test_gifts()


## The parsed data file of the game, fresh for each change.
func _data(file: String) -> Dictionary:
    var parsed: Variant = Json.parse(FileAccess.get_file_as_string("res://data/" + file))
    return parsed


## Write the data with the overrides (a file name -> a Dictionary or a raw
## text; null leaves the file out), load it and remove it again.
func _load(overrides: Dictionary) -> ContentDb:
    _serial += 1
    var directory := "user://tests/content_db_%d_%d" % [Time.get_ticks_usec(), _serial]
    DirAccess.make_dir_recursive_absolute(directory)
    for file in FILES:
        var text := FileAccess.get_file_as_string("res://data/" + file)
        if overrides.has(file):
            var value: Variant = overrides[file]
            if value == null:
                continue
            text = value if value is String else JSON.stringify(value)
        var out := FileAccess.open(directory + "/" + file, FileAccess.WRITE)
        out.store_string(text)
        out.close()
    var db := ContentDb.new()
    db.load_from(directory)
    for file in DirAccess.get_files_at(directory):
        DirAccess.remove_absolute(directory + "/" + file)
    DirAccess.remove_absolute(directory)
    return db


## Check that the content fails to load with a diagnostic containing every
## fragment.
func _expect_failure(overrides: Dictionary, fragments: Array, message: String) -> void:
    var db := _load(overrides)
    var text := "\n".join(db.errors)
    var found := not db.errors.is_empty()
    for fragment in fragments:
        if not text.contains(str(fragment)):
            found = false
    check(found, "%s: %s" % [message, db.errors])


func _part(data: Dictionary, id: String) -> Dictionary:
    for record in data["parts"]:
        if record["id"] == id:
            return record
    return {}


func _mission(data: Dictionary, id: String) -> Dictionary:
    for record in data["missions"]:
        if record["id"] == id:
            return record
    return {}


func _test_valid_copy() -> void:
    var db := _load({})
    check(db.errors.is_empty(), "a copy of the content loads: %s" % [db.errors])
    check_equal(db.part_order.size(), _data("parts.json")["parts"].size(), "with every part")
    check_equal(db.mission_order.size(), _data("missions.json")["missions"].size(), "and mission")
    var parsed := _load(
        {
            "parts.json": _data("parts.json"),
            "sites.json": _data("sites.json"),
            "residents.json": _data("residents.json"),
            "missions.json": _data("missions.json"),
            "gifts.json": _data("gifts.json"),
        }
    )
    check(parsed.errors.is_empty(), "the content written back loads: %s" % [parsed.errors])


func _test_default_content() -> void:
    var content := ContentDb.get_default()
    check(content.errors.is_empty(), "the game's content is valid: %s" % [content.errors])
    check(ContentDb.get_default() == content, "it is loaded once")
    check_equal(content.part_order[0], "floor_wood", "the parts keep the order of the file")
    check_equal(content.mission_order[0], "place_to_sit", "the tutorial comes first")
    for id in content.mission_order:
        var record := content.mission(id)
        var catalogue: Array = record["available_catalogue_ids"]
        var given: Array = record["parts"].keys()
        check_equal(catalogue, given, "%s offers exactly the parts it gives" % id)
        check(record["zones"] is Dictionary, "%s has zones" % id)
    check(content.mission("nothing").is_empty(), "an unknown mission is empty")
    check(content.site("nowhere").is_empty(), "an unknown site is empty")
    var twice := ContentDb.new()
    twice.load_from(ContentDb.DATA_DIR)
    check(twice.load_from(ContentDb.DATA_DIR), "loading twice is fine: %s" % [twice.errors])
    check_equal(twice.part_order, content.part_order, "and keeps every part once")
    check_equal(twice.mission_order, content.mission_order, "and every mission once")
    var keys := content.translation_keys()
    check("A bench outside ({current} of {required})" in keys, "nested objective texts are keys")
    check(content.part("bench_basic").name in keys, "part names are keys")
    check(str(content.gifts[0]["given"]) in keys, "what the residents give is a key")
    check(str(content.titles[0]["name"]) in keys, "the titles are keys")

    var missions := _data("missions.json")
    _mission(missions, "first_home").erase("zones")
    var zoneless := _load({"missions.json": missions})
    check(zoneless.errors.is_empty(), "a mission may leave out its zones: %s" % [zoneless.errors])
    check_equal(zoneless.mission("first_home")["zones"], {}, "which are then empty")


func _test_files() -> void:
    _expect_failure({"residents.json": null}, ["missing file", "residents.json"], "no residents")
    _expect_failure({"parts.json": null}, ["missing file", "parts.json"], "no parts")
    _expect_failure({"missions.json": "[]"}, ["missions.json is not a JSON object"], "a list")
    _expect_failure({"sites.json": '{"sites": ['}, ["sites.json is not a JSON object"], "broken")


func _test_parts() -> void:
    var data := _data("parts.json")
    _part(data, "bed_single").erase("mass")
    _expect_failure({"parts.json": data}, ["part bed_single lacks the field mass"], "no mass")

    data = _data("parts.json")
    _part(data, "bed_single").erase("visual_id")
    _expect_failure({"parts.json": data}, ["bed_single lacks the field visual_id"], "no visual")

    data = _data("parts.json")
    var copy: Dictionary = _part(data, "table_basic").duplicate(true)
    data["parts"].append(copy)
    _expect_failure({"parts.json": data}, ["part table_basic is defined twice"], "a duplicate")

    data = _data("parts.json")
    _part(data, "table_basic")["layer"] = "ceiling"
    _expect_failure({"parts.json": data}, ["table_basic has the unknown layer ceiling"], "layer")

    data = _data("parts.json")
    _part(data, "table_basic")["support_rule"] = "magic"
    _expect_failure(
        {"parts.json": data}, ["table_basic has the unknown support rule magic"], "support rule"
    )

    data = _data("parts.json")
    _part(data, "table_basic")["category_id"] = "kitchen"
    _expect_failure(
        {"parts.json": data}, ["table_basic has the unknown category kitchen"], "category"
    )

    var footprints := [
        ["table_basic", [2, 0]],
        ["table_basic", [0, 2]],
        ["floor_wood", [2, 1]],
        ["floor_wood", [0, 0]],
        ["wall_wood", [1, 6]],
        ["wall_wood", [0, 0]],
        ["grass_patch", [-2, 1]],
    ]
    for item in footprints:
        data = _data("parts.json")
        _part(data, str(item[0]))["footprint"] = item[1]
        _expect_failure(
            {"parts.json": data},
            ["part %s has an invalid footprint" % item[0]],
            "the footprint %s of %s" % [item[1], item[0]]
        )

    data = _data("parts.json")
    _part(data, "stairs_basic")["landings"] = [[0, 0]]
    _expect_failure({"parts.json": data}, ["stairs_basic needs exactly two landings"], "stairs")
    data = _data("parts.json")
    _part(data, "ladder_basic").erase("landings")
    _expect_failure({"parts.json": data}, ["ladder_basic needs exactly two landings"], "ladder")


func _test_sites_and_residents() -> void:
    var data := _data("sites.json")
    data["sites"][0]["width"] = 3
    _expect_failure({"sites.json": data}, ["site meadow_20_12 is too small"], "a narrow site")
    data = _data("sites.json")
    data["sites"][0]["height"] = 2
    _expect_failure({"sites.json": data}, ["site meadow_20_12 is too small"], "a low site")
    data = _data("sites.json")
    data["sites"][0].erase("entry")
    _expect_failure({"sites.json": data}, ["site lacks the field entry"], "a site without entry")
    data = _data("sites.json")
    data["sites"][0]["initial_instances"] = [{"id": 1, "definition_id": "castle", "anchor": [1, 0]}]
    _expect_failure(
        {"sites.json": data}, ["site meadow_20_12 places an unknown part", "castle"], "a castle"
    )
    data = _data("sites.json")
    data["sites"].remove_at(0)
    _expect_failure({"sites.json": data}, ["uses the unknown site meadow_20_12"], "a lost site")

    data = _data("residents.json")
    data["residents"][0].erase("name")
    _expect_failure({"residents.json": data}, ["resident lacks the field name"], "a nameless one")
    data = _data("residents.json")
    data["residents"][0]["hand"] = "typewriter"
    _expect_failure(
        {"residents.json": data},
        ["resident vera writes in the unknown hand typewriter"],
        "an unknown hand"
    )
    data = _data("residents.json")
    var vera := -1
    for i in range(data["residents"].size()):
        if data["residents"][i]["id"] == "vera":
            vera = i
    data["residents"].remove_at(vera)
    _expect_failure(
        {"residents.json": data},
        ["mission place_to_sit refers to the unknown resident vera"],
        "a lost requester"
    )


func _test_missions() -> void:
    var data := _data("missions.json")
    _mission(data, "first_home").erase("parts")
    _expect_failure({"missions.json": data}, ["mission first_home lacks the field parts"], "parts")

    data = _data("missions.json")
    _mission(data, "first_home").erase("optional_objectives")
    _expect_failure(
        {"missions.json": data}, ["first_home lacks the field optional_objectives"], "wishes"
    )

    data = _data("missions.json")
    _mission(data, "first_home")["site_id"] = "moon_base"
    _expect_failure(
        {"missions.json": data}, ["first_home uses the unknown site moon_base"], "a site"
    )

    data = _data("missions.json")
    _mission(data, "first_home")["requester_ids"].append("ghost")
    _expect_failure(
        {"missions.json": data}, ["first_home refers to the unknown resident ghost"], "requester"
    )

    data = _data("missions.json")
    _mission(data, "first_home")["npc_spawn_defs"].append({"resident_id": "ghost"})
    _expect_failure(
        {"missions.json": data}, ["first_home spawns the unknown resident", "ghost"], "a spawn"
    )

    data = _data("missions.json")
    _mission(data, "first_home")["npc_spawn_defs"].append({})
    _expect_failure({"missions.json": data}, ["first_home spawns the unknown resident"], "nobody")

    data = _data("missions.json")
    _mission(data, "first_home")["parts"] = {}
    _expect_failure({"missions.json": data}, ["mission first_home gives no parts"], "no parts")

    data = _data("missions.json")
    _mission(data, "first_home")["parts"] = ["bed_single"]
    _expect_failure({"missions.json": data}, ["mission first_home gives no parts"], "a list")

    data = _data("missions.json")
    _mission(data, "first_home")["parts"]["rocket"] = 1
    _expect_failure(
        {"missions.json": data}, ["first_home gives the unknown part rocket"], "a rocket"
    )

    data = _data("missions.json")
    _mission(data, "first_home")["parts"]["bed_single"] = 0
    _expect_failure(
        {"missions.json": data}, ["mission first_home gives", "of bed_single"], "no beds"
    )

    data = _data("missions.json")
    _mission(data, "first_home")["prerequisite_ids"].append("moon_landing")
    _expect_failure(
        {"missions.json": data},
        ["mission first_home requires the unknown mission moon_landing"],
        "a prerequisite"
    )


func _first_objective(data: Dictionary, mission_id: String) -> Dictionary:
    return _mission(data, mission_id)["mandatory_objectives"][0]


func _test_objectives() -> void:
    var data := _data("missions.json")
    _first_objective(data, "first_home")["type"] = "teleport"
    _expect_failure(
        {"missions.json": data},
        ["mission first_home, objective room", "unknown objective type 'teleport'"],
        "an unknown objective type"
    )

    data = _data("missions.json")
    _first_objective(data, "first_home")["type"] = "daylight"
    _expect_failure(
        {"missions.json": data}, ["first_home, objective room", "not implemented"], "a future type"
    )

    data = _data("missions.json")
    _first_objective(data, "first_home").erase("minimum_width")
    _expect_failure(
        {"missions.json": data},
        ["first_home, objective room: lacks the parameter minimum_width"],
        "a missing parameter"
    )

    data = _data("missions.json")
    _first_objective(data, "first_home")["colour"] = "red"
    _expect_failure(
        {"missions.json": data}, ["objective room: unknown parameter colour"], "an extra parameter"
    )

    data = _data("missions.json")
    _first_objective(data, "garden_for_everyone")["minimum"] = -4
    _expect_failure(
        {"missions.json": data},
        ["garden_for_everyone, objective seats: parameter minimum must be a non-negative number"],
        "a negative minimum"
    )

    data = _data("missions.json")
    for objective in _mission(data, "garden_for_everyone")["mandatory_objectives"]:
        if objective["type"] == "reachable_zone":
            objective["zone_id"] = "atlantis"
    _expect_failure(
        {"missions.json": data}, ["refers to the unknown zone atlantis"], "an unknown zone"
    )

    data = _data("missions.json")
    var garden := _mission(data, "garden_for_everyone")
    garden["zones"].erase("east")
    _expect_failure(
        {"missions.json": data}, ["refers to the unknown zone east"], "a nested zone is checked"
    )

    data = _data("missions.json")
    var workshop := _mission(data, "neighbourhood_workshop")
    var composite: Dictionary = workshop["optional_objectives"][0]
    composite["objectives"][1]["type"] = "lawn_area"
    _expect_failure(
        {"missions.json": data},
        ["objective garden_green", "unknown objective type 'lawn_area'"],
        "an unknown type inside all_of"
    )

    data = _data("missions.json")
    var home := _mission(data, "first_home")
    var twin: Dictionary = home["mandatory_objectives"][1].duplicate(true)
    home["optional_objectives"].append(twin)
    _expect_failure(
        {"missions.json": data}, ["mission first_home has the objective beds twice"], "a twin"
    )

    data = _data("missions.json")
    _first_objective(data, "place_to_sit").erase("text")
    _expect_failure(
        {"missions.json": data}, ["objective seats: lacks the field text"], "an objective's text"
    )


func _gift(data: Dictionary, id: String) -> Dictionary:
    for record in data["gifts"]:
        if record["id"] == id:
            return record
    return {}


func _test_gifts() -> void:
    _expect_failure({"gifts.json": null}, ["missing file", "gifts.json"], "no gifts")

    var data := _data("gifts.json")
    _gift(data, "knitted_hook")["resident_id"] = "ghost"
    _expect_failure({"gifts.json": data}, ["knitted_hook comes from the unknown resident"], "giver")

    data = _data("gifts.json")
    _gift(data, "knitted_hook")["gratitude"] = 99
    _expect_failure(
        {"gifts.json": data}, ["knitted_hook needs more gratitude than vera"], "out of reach"
    )

    data = _data("gifts.json")
    _gift(data, "knitted_hook")["gratitude"] = 0
    _expect_failure({"gifts.json": data}, ["knitted_hook needs the gratitude 0"], "for nothing")

    data = _data("gifts.json")
    _gift(data, "knitted_hook")["look"] = "golden_crane"
    _expect_failure({"gifts.json": data}, ["unknown look golden_crane"], "a look")

    data = _data("gifts.json")
    _gift(data, "knitted_hook")["parts"] = {"bench_basic": 1}
    _expect_failure({"gifts.json": data}, ["either a look or parts"], "both")

    data = _data("gifts.json")
    _gift(data, "sofa")["parts"] = {"throne": 1}
    _expect_failure({"gifts.json": data}, ["sofa gives the unknown part throne"], "a part")

    data = _data("gifts.json")
    _gift(data, "sofa")["joins"] = "throne"
    _expect_failure({"gifts.json": data}, ["sofa joins the unknown part throne"], "joins")

    data = _data("gifts.json")
    data["gifts"].append(_gift(data, "sofa").duplicate())
    _expect_failure({"gifts.json": data}, ["gift sofa is defined twice"], "twice")

    data = _data("gifts.json")
    data["titles"][0]["stamps"] = 1
    _expect_failure({"gifts.json": data}, ["the first title (apprentice) must need no"], "first")

    data = _data("gifts.json")
    data["titles"][2]["stamps"] = 2
    _expect_failure({"gifts.json": data}, ["title master must need more stamps"], "the order")

    data = _data("missions.json")
    _mission(data, "first_home").erase("gratitude")
    _expect_failure(
        {"missions.json": data}, ["mission first_home lacks the field gratitude"], "thankless"
    )

    data = _data("missions.json")
    _mission(data, "first_home")["optional_objectives"][0].erase("gratitude")
    _expect_failure(
        {"missions.json": data}, ["first_home: the wish two_bedrooms needs a gratitude"], "wish"
    )
