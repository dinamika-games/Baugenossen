extends "res://tests/godot/godot_test.gd"
## Check the residents moving in (DESIGN.md, 6): every resident of the mission
## comes in at the entry with their look, walks only on cells reachable from
## it, goes to a fixture they can use (never one they can not reach), two of
## them never take the same fixture, one without a fixture stays at the entry,
## they set off one after the other, face the way they walk, and with reduced
## motion they are there at once.

const SampleBuilds := preload("res://tests/godot/sample_builds.gd")

var content: ContentDb
var builds: SampleBuilds


func _run() -> void:
    content = ContentDb.get_default()
    builds = SampleBuilds.new(content)
    _test_looks_and_paths()
    _test_distinct_fixtures()
    _test_unreachable_fixtures()
    _test_walking()
    _test_facing()
    _test_reduced_motion()
    _test_stairs_at_walking_speed()


static func _mission(resident_ids: Array) -> Dictionary:
    var spawns: Array = []
    for id in resident_ids:
        spawns.append({"resident_id": id})
    return {"npc_spawn_defs": spawns}


## The usable fixtures whose interaction cells include the cell.
static func _fixtures_at(grid: WorldGrid, analysis: SiteAnalysis, cell: Vector2i) -> Array[int]:
    var ids: Array[int] = []
    for id in grid.sorted_ids():
        var instance: PartInstance = grid.instances[id]
        var definition := grid.definition_of(instance)
        var favourite := false
        for tag in ResidentWalk.FAVOURITES:
            favourite = favourite or definition.has_tag(tag)
        if not favourite or not analysis.is_usable(id):
            continue
        for offset in definition.interaction_offsets:
            if instance.anchor + definition.mirror_offset(offset, instance.mirrored) == cell:
                ids.append(id)
    return ids


static func _goal(walker: Dictionary) -> Vector2i:
    var path: Array[Vector2i] = walker["path"]
    return path[path.size() - 1]


func _check_paths(
    grid: WorldGrid, analysis: SiteAnalysis, walk: ResidentWalk, name: String
) -> void:
    for walker in walk.walkers:
        var id := str(walker["look"]["id"])
        var path: Array[Vector2i] = walker["path"]
        check(
            not path.is_empty() and path[0] == grid.entry, "%s: %s starts at the entry" % [name, id]
        )
        for cell in path:
            if not analysis.reachable.has(cell):
                check(false, "%s: %s walks on %s, which is not reachable" % [name, id, cell])
        for i in range(1, path.size()):
            var step := path[i] - path[i - 1]
            # NOTE (mristin):
            # Stairs and ladders link their foot to their top; on the level,
            # a resident walks from cell to neighbouring cell.
            check(
                step.y != 0 or absi(step.x) == 1,
                "%s: %s walks from cell to neighbouring cell" % [name, id]
            )
        if path.size() > 1:
            check(
                not _fixtures_at(grid, analysis, _goal(walker)).is_empty(),
                "%s: %s goes to a usable fixture" % [name, id]
            )


func _test_looks_and_paths() -> void:
    var grid := builds.new_site("flat_40_24")
    builds.first_home_single(grid)
    var analysis := SiteAnalysis.analyse(grid)
    var mission := content.mission("first_home")
    var walk := ResidentWalk.start(grid, analysis, mission, content)
    check_equal(walk.walkers.size(), mission["npc_spawn_defs"].size(), "everyone of the mission")
    for i in range(walk.walkers.size()):
        var walker: Dictionary = walk.walkers[i]
        var id := str(mission["npc_spawn_defs"][i]["resident_id"])
        var resident: Dictionary = content.residents[id]
        check_equal(walker["look"]["id"], id, "in the order of the mission")
        for key in ["skin", "hair", "clothing"]:
            check_equal(walker["look"][key], resident[key], "%s with the %s" % [id, key])
        check_equal(walker["look"]["facing"], 1.0, "%s faces into the site" % id)
        check_equal(walker["position"], Vector2(grid.entry.x + 0.5, grid.entry.y), "at the entry")
        check_equal(walker["progress"], -0.8 * i, "%s sets off in turn" % id)
        check((walker["path"] as Array).size() > 1, "%s has somewhere to go" % id)
    _check_paths(grid, analysis, walk, "the home")
    var beds := 0
    for walker in walk.walkers:
        for fixture in _fixtures_at(grid, analysis, _goal(walker)):
            if grid.definition_of(grid.instances[fixture]).has_tag("sleep_capacity"):
                beds += 1
    check(beds >= 1, "the first resident goes to bed")


func _test_distinct_fixtures() -> void:
    var grid := builds.new_site("flat_40_24")
    builds.garden(grid)
    var analysis := SiteAnalysis.analyse(grid)
    var mission := content.mission("garden_for_everyone")
    var walk := ResidentWalk.start(grid, analysis, mission, content)
    check_equal(walk.walkers.size(), 6, "six come into the garden")
    _check_paths(grid, analysis, walk, "the garden")
    var goals := {}
    var fixtures := {}
    for walker in walk.walkers:
        if (walker["path"] as Array).size() <= 1:
            continue
        var goal := _goal(walker)
        check(not goals.has(goal), "two residents never go to the same place %s" % goal)
        goals[goal] = true
        for fixture in _fixtures_at(grid, analysis, goal):
            fixtures[fixture] = int(fixtures.get(fixture, 0)) + 1
    check(goals.size() >= 4, "the garden has a fixture for most of them (%d)" % goals.size())
    for fixture in fixtures:
        check_equal(fixtures[fixture], 1, "fixture %d is taken by one resident" % fixture)

    var one_bench := builds.new_site("meadow_20_12")
    builds.place(one_bench, "bench_basic", 5, 0)
    var bench_analysis := SiteAnalysis.analyse(one_bench)
    var crowd := ResidentWalk.start(
        one_bench, bench_analysis, _mission(["vera", "tomas", "amina"]), content
    )
    var going := 0
    for walker in crowd.walkers:
        if (walker["path"] as Array).size() > 1:
            going += 1
        else:
            check_equal(
                walker["path"], [one_bench.entry] as Array[Vector2i], "the others stay at the entry"
            )
    check_equal(going, 1, "one bench takes one resident")


func _test_unreachable_fixtures() -> void:
    var grid := builds.new_site("flat_40_24")
    builds.place(grid, "wall_wood", 4, 0)
    builds.place(grid, "wall_wood", 20, 0)
    builds.place_row(grid, "roof_flat", 4, 20, 6)
    var bed := builds.place(grid, "bed_single", 5, 0)
    var table := builds.place(grid, "table_basic", 11, 0)
    var chair := builds.place(grid, "chair_basic", 13, 0)
    var bench := builds.place(grid, "bench_basic", 1, 0)
    check(bed != 0 and table != 0 and chair != 0 and bench != 0, "the closed house is built")
    var analysis := SiteAnalysis.analyse(grid)
    check(not analysis.is_usable(bed), "the bed in the closed house can not be reached")
    check(analysis.is_usable(bench), "the bench outside can")
    var walk := ResidentWalk.start(grid, analysis, _mission(["tomas", "amina"]), content)
    _check_paths(grid, analysis, walk, "the closed house")
    check_equal(
        _fixtures_at(grid, analysis, _goal(walk.walkers[0])),
        [bench] as Array[int],
        "the first one takes the bench instead of the bed"
    )
    check_equal(
        walk.walkers[1]["path"],
        [grid.entry] as Array[Vector2i],
        "the second one finds nothing usable and stays at the entry"
    )
    for walker in walk.walkers:
        var goal := _goal(walker)
        check(goal.x < 4 or goal.x > 20, "nobody walks into the closed house (%s)" % goal)
    check(walk.update(10.0, false), "they arrive")
    check_equal(
        walk.walkers[1]["position"],
        Vector2(grid.entry.x + 0.5, grid.entry.y),
        "the one without a fixture waits at the entry"
    )


func _test_walking() -> void:
    var grid := builds.new_site("flat_40_24")
    builds.first_home_single(grid)
    var analysis := SiteAnalysis.analyse(grid)
    var walk := ResidentWalk.start(grid, analysis, _mission(["tomas", "amina"]), content)
    var first: Dictionary = walk.walkers[0]
    var second: Dictionary = walk.walkers[1]
    var path: Array[Vector2i] = first["path"]
    check(not walk.update(1.0 / ResidentWalk.SPEED, false), "nobody arrives at once")
    check(
        (first["position"] as Vector2).is_equal_approx(Vector2(path[1].x + 0.5, path[1].y)),
        "one cell a third of a second: %s" % first["position"]
    )
    check(
        absf(float(second["progress"]) - 0.2) < 0.0001,
        "the second one set off 0.8 cells later: %s" % second["progress"]
    )
    check(float(first["step"]) > 0.0, "the walking one steps")
    walk.update(0.5 / ResidentWalk.SPEED, false)
    var half := Vector2(path[1].x + 0.5, path[1].y).lerp(Vector2(path[2].x + 0.5, path[2].y), 0.5)
    check((first["position"] as Vector2).is_equal_approx(half), "between the cells, half way")
    var longest := 0.0
    for i in range(walk.walkers.size()):
        var cells: Array = walk.walkers[i]["path"]
        longest = maxf(longest, (float(cells.size() - 1) + 0.8 * i) / ResidentWalk.SPEED)
    var elapsed := 1.5 / ResidentWalk.SPEED
    var arrived := false
    while not arrived and elapsed < longest + 1.0:
        arrived = walk.update(1.0 / 60.0, false)
        elapsed += 1.0 / 60.0
    check(arrived, "everyone arrives")
    check(absf(elapsed - longest) < 0.05, "at the speed of 3 cells a second (%f)" % elapsed)
    for walker in walk.walkers:
        var goal := _goal(walker)
        check_equal(walker["position"], Vector2(goal.x + 0.5, goal.y), "at the goal")
        check_equal(walker["step"], 0.0, "standing")
    check(walk.update(1.0, false), "and stays there")


func _test_facing() -> void:
    var grid := builds.new_site("flat_40_24")
    builds.first_home_two_storeys(grid)
    var analysis := SiteAnalysis.analyse(grid)
    var walk := ResidentWalk.start(grid, analysis, content.mission("first_home"), content)
    _check_paths(grid, analysis, walk, "the two storeys")
    var previous: Array[float] = []
    var segments: Array[int] = []
    for walker in walk.walkers:
        previous.append(float(walker["position"].x))
        segments.append(0)
    var wrong := 0
    var seen := {}
    for frame in range(1200):
        var arrived := walk.update(1.0 / 60.0, false)
        for i in range(walk.walkers.size()):
            var x := float(walk.walkers[i]["position"].x)
            var moved := x - previous[i]
            var facing := float(walk.walkers[i]["look"]["facing"])
            # NOTE (mristin):
            # Arriving at a corner, a resident already faces the next way.
            var progress := maxf(0.0, float(walk.walkers[i]["progress"]))
            var segment := int(floor(progress))
            var same_segment := segment == segments[i]
            segments[i] = segment
            if absf(moved) > 0.0001 and same_segment:
                seen[facing] = true
                if signf(moved) != facing:
                    wrong += 1
            previous[i] = x
        if arrived:
            break
    check_equal(wrong, 0, "the residents face the way they walk")
    check(seen.has(1.0), "they walk to the right")
    check(seen.has(-1.0), "and, upstairs, to the left")


func _test_reduced_motion() -> void:
    var grid := builds.new_site("flat_40_24")
    builds.first_home_two_storeys(grid)
    var analysis := SiteAnalysis.analyse(grid)
    var walk := ResidentWalk.start(grid, analysis, content.mission("first_home"), content)
    check(walk.update(0.0, true), "with reduced motion, everyone is there at once")
    for walker in walk.walkers:
        var path: Array[Vector2i] = walker["path"]
        var goal := _goal(walker)
        check_equal(walker["position"], Vector2(goal.x + 0.5, goal.y), "at the goal")
        var lengths: Array[float] = walker["lengths"]
        check(path.size() > 0, "with a path")
        check_equal(walker["progress"], lengths[lengths.size() - 1], "at the end of the path")
        check_equal(walker["step"], 0.0, "standing still")
    var empty := ResidentWalk.start(grid, analysis, _mission([]), content)
    check(empty.walkers.is_empty(), "a mission without residents brings nobody")
    check(empty.update(0.1, false), "and nobody needs to arrive")


## Up the stairs, which link cells 5 apart and a storey up, the residents walk
## at the same speed as on the ground, not in one stride.
func _test_stairs_at_walking_speed() -> void:
    var grid := builds.new_site("flat_40_24")
    builds.first_home_two_storeys(grid)
    var analysis := SiteAnalysis.analyse(grid)
    var walk := ResidentWalk.start(grid, analysis, content.mission("first_home"), content)
    var longest_link := 0.0
    for walker in walk.walkers:
        var path: Array[Vector2i] = walker["path"]
        for i in range(1, path.size()):
            longest_link = maxf(longest_link, Vector2(path[i - 1]).distance_to(Vector2(path[i])))
    check(longest_link > 2.0, "a resident climbs the stairs (a link of %.1f cells)" % longest_link)
    var step := 1.0 / 60.0
    var fastest := 0.0
    var before: Array[Vector2] = []
    for walker in walk.walkers:
        before.append(walker["position"])
    for frame in range(60 * 30):
        var all_there := walk.update(step, false)
        for i in range(walk.walkers.size()):
            var at: Vector2 = walk.walkers[i]["position"]
            fastest = maxf(fastest, at.distance_to(before[i]) / step)
            before[i] = at
        if all_there:
            break
    check(
        fastest <= ResidentWalk.SPEED + 0.01,
        "nobody is faster than %.0f cells a second (%.2f)" % [ResidentWalk.SPEED, fastest]
    )
