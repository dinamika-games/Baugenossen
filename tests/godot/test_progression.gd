extends "res://tests/godot/godot_test.gd"
## Check the cooperative's progress and the parts of the levels (DESIGN.md, 2.4, 4
## and 12): the missions open in order, a completion and its wishes count once,
## every mission can be completed, every level gives enough parts for its
## sample solutions, the yard gives and takes back the parts, and the
## residents' gratitude, their gifts and the journeyman's book follow the
## progress.

const SampleBuilds := preload("res://tests/godot/sample_builds.gd")
const FirstStepBuilds := preload("res://tests/godot/first_step_builds.gd")

var content: ContentDb


func _run() -> void:
    content = ContentDb.get_default()
    _test_missions_open_in_order()
    _test_missions_solvable()
    _test_completion()
    _test_supply()
    _test_levels_give_enough()
    _test_gratitude()
    _test_gifts()
    _test_first_steps_gifts()
    _test_next_steps_gifts()
    _test_home_with_gifts()
    _test_book()


func _test_missions_open_in_order() -> void:
    var progress := Progress.new()
    var first := content.mission(content.mission_order[0])
    var second := content.mission("garden_for_everyone")
    check(Progression.mission_available(progress, first), "the first mission is open")
    check(not Progression.mission_available(progress, second), "the garden waits")
    for prerequisite in second["prerequisite_ids"]:
        progress.completed_missions.append(str(prerequisite))
    check(Progression.mission_available(progress, second), "and opens after its prerequisites")


func _test_missions_solvable() -> void:
    var solutions := _sample_solutions()
    for id in content.mission_order:
        check(solutions.has(id), "%s has a sample solution" % id)
        for grid in solutions.get(id, []):
            check(
                MissionEvaluator.evaluate(content.mission(id), grid).can_submit(),
                "%s can be completed" % id
            )


## The sample solutions of every mission: mission ID -> the grids.
func _sample_solutions() -> Dictionary:
    var builds := SampleBuilds.new(content)
    var home_single := builds.new_site("flat_40_24")
    builds.first_home_single(home_single)
    var home_two := builds.new_site("flat_40_24")
    builds.first_home_two_storeys(home_two)
    var garden := builds.new_site("flat_40_24")
    builds.garden(garden)
    var workshop := builds.new_site("flat_40_24")
    builds.workshop(workshop)
    var solutions := {
        "place_to_sit": [builds.place_to_sit()],
        "first_home": [home_single, home_two],
        "garden_for_everyone": [garden],
        "neighbourhood_workshop": [workshop],
    }
    var steps := FirstStepBuilds.new(content)
    for id in FirstStepBuilds.FIRST_STEPS:
        solutions[id] = steps.solutions(id)
    return solutions


func _test_completion() -> void:
    var progress := Progress.new()
    var builds := SampleBuilds.new(content)
    var grid := builds.new_site("flat_40_24")
    builds.first_home_single(grid)
    var mission := content.mission("first_home")
    var report := MissionEvaluator.evaluate(mission, grid)
    var summary := Progression.complete_mission(progress, mission, report)
    check(summary["first"], "the first completion")
    check(progress.has_completed("first_home"), "is recorded")
    var again := Progression.complete_mission(progress, mission, report)
    check(not again["first"], "resubmitting is not a first completion")
    check(again["wishes"].is_empty(), "and fulfils no wish twice")
    check_equal(progress.completed_missions.size(), 1, "recorded once")
    var problems: Array[String] = []
    var restored := Progress.from_dict(progress.to_dict(), content, problems)
    check(restored.has_completed("first_home") and problems.is_empty(), "the progress is saved")


func _test_supply() -> void:
    var grid := SampleBuilds.new(content).place_to_sit()
    var supply := PartSupply.for_level(content.mission("place_to_sit")["parts"], grid)
    check_equal(supply.kinds[0], "bench_basic", "the yard keeps the order of the level")
    check_equal(supply.counts["bench_basic"], 0, "the bench on the site is not in the yard")
    check_equal(supply.counts["chair_basic"], 2, "the chairs are")
    check_equal(supply.take(0), "", "an empty place gives nothing")
    check_equal(supply.take(1), "chair_basic", "a chair is taken")
    check_equal(supply.count(1), 1, "one is left")
    supply.give_back("chair_basic")
    check_equal(supply.count(1), 2, "and it comes back")
    supply.give_back("stove_basic")
    check_equal(supply.kinds.back(), "stove_basic", "another kind gets a new place")


## Every level gives the parts of its sample solutions (both designs of the
## home and of every first step), so that many solutions are possible.
func _test_levels_give_enough() -> void:
    var solutions := _sample_solutions()
    for id in solutions:
        var parts: Dictionary = content.mission(id)["parts"]
        for grid in solutions[id]:
            var supply := PartSupply.for_level(parts, grid)
            var used := {}
            for instance_id in grid.instances:
                var instance: PartInstance = grid.instances[instance_id]
                if not instance.protected:
                    used[instance.definition_id] = int(used.get(instance.definition_id, 0)) + 1
            for part_id in used:
                check(
                    int(parts.get(part_id, 0)) >= int(used[part_id]),
                    "%s gives enough of %s" % [id, part_id]
                )
            check(supply.counts.values().max() >= 0, "%s: the supply is consistent" % id)


func _gift_ids(gifts: Array[Dictionary]) -> Array:
    return gifts.map(func(gift: Dictionary) -> String: return gift["id"])


## The gratitude is every resident's own: the thanks of their projects and
## of their wishes, never passed to another resident.
func _test_gratitude() -> void:
    var progress := Progress.new()
    check_equal(Recognition.gratitude(progress, content), {}, "nobody is grateful yet")
    progress.completed_missions.append("place_to_sit")
    check_equal(Recognition.gratitude(progress, content), {"vera": 3}, "Vera thanks for her spot")
    progress.fulfilled_wishes["place_to_sit:flower_beds"] = true
    check_equal(Recognition.gratitude(progress, content)["vera"], 5, "and for her flowers")
    progress.completed_missions.append("first_home")
    var thanks := Recognition.gratitude(progress, content)
    check_equal(thanks["vera"], 5, "the home of others does not add to Vera's")
    check_equal(thanks["tomas"], 3, "Tomás thanks for the home")
    check_equal(thanks["amina"], 3, "and Amina")
    check_equal(Recognition.reachable_gratitude("tomas", content), 9, "the home and its wishes")
    check_equal(Recognition.reachable_gratitude("sam", content), 5, "Sam's shed and its wish")
    check_equal(Recognition.reachable_gratitude("nobody", content), 0, "a stranger asks nothing")


func _test_gifts() -> void:
    var progress := Progress.new()
    check(Recognition.received_gifts(progress, content).is_empty(), "no gift before any work")
    check_equal(Recognition.next_gift("vera", progress, content)["missing"], 3, "Vera's first")
    var tutorial := content.mission("place_to_sit")
    var home := content.mission("first_home")
    check_equal(
        Recognition.yard_parts(home, progress, content), home["parts"], "the yard as the level"
    )
    var before := progress.copy()
    progress.completed_missions.append("place_to_sit")
    var changes := Recognition.changes(before, progress, content)
    check_equal(_gift_ids(changes["gifts"]), ["knitted_hook"], "Vera knits a cover")
    check(before.completed_missions.is_empty(), "the copy stays apart")
    check(Recognition.looks(progress, content).has("hook_knitted"), "which the hook wears")
    check_equal(Recognition.next_gift("vera", progress, content)["id"], "helmet_flower", "next")
    progress.fulfilled_wishes["place_to_sit:flower_beds"] = true
    check(Recognition.next_gift("vera", progress, content).is_empty(), "Vera gave everything")

    for id in ["first_home", "garden_for_everyone", "neighbourhood_workshop"]:
        progress.completed_missions.append(id)
    var yard := Recognition.yard_parts(home, progress, content)
    check_equal(yard["wall_stone"], 3, "Karim's stone walls join the walls")
    check(not yard.has("beam_steel"), "Noor waits for her wish")
    check(not yard.has("sofa_basic"), "and Amina for all of hers")
    check_equal(yard["wall_wood"], home["parts"]["wall_wood"], "the level's own parts stay")
    check_equal(
        Recognition.yard_parts(tutorial, progress, content),
        tutorial["parts"],
        "no walls in the tutorial: nothing joins it"
    )
    check_equal(
        Recognition.yard_parts(content.mission("garden_for_everyone"), progress, content).get(
            "tree_large", 0
        ),
        0,
        "Leo's tree waits for the garden's wishes"
    )
    progress.fulfilled_wishes["neighbourhood_workshop:garden"] = true
    check_equal(Recognition.yard_parts(home, progress, content)["beam_steel"], 2, "Noor's beams")


## The residents of the first steps give too (DESIGN.md, 4.1): a look at a
## solved project, parts with its wishes.
func _test_first_steps_gifts() -> void:
    var progress := Progress.new()
    for id in ["place_to_sit", "lunch_outside", "wind_wall", "tool_shed", "painting_hut"]:
        progress.completed_missions.append(id)
    var looks := Recognition.looks(progress, content)
    for look in ["crane_lantern", "crane_windsock", "vest_brushes"]:
        check(looks.has(look), "%s at the first thanks" % look)
    var tables := content.mission("lunch_outside")
    check(
        not Recognition.yard_parts(tables, progress, content).has("workbench"),
        "Sam's workbench waits for his wish"
    )
    progress.fulfilled_wishes["tool_shed:green"] = true
    check_equal(
        Recognition.yard_parts(tables, progress, content)["workbench"], 1, "and joins the tables"
    )

    progress.completed_missions.append("night_room")
    check(Recognition.looks(progress, content).has("helmet_lamp"), "Fatima's headlamp")
    var home := content.mission("first_home")
    check(not Recognition.yard_parts(home, progress, content).has("bed_double"), "the bed waits")
    progress.fulfilled_wishes["night_room:window"] = true
    progress.fulfilled_wishes["night_room:tree"] = true
    check_equal(Recognition.yard_parts(home, progress, content)["bed_double"], 1, "for both wishes")

    progress.completed_missions.append("little_kitchen")
    check(not Recognition.yard_parts(home, progress, content).has("kitchenette"), "Yuki waits")
    progress.fulfilled_wishes["little_kitchen:garden"] = true
    check_equal(
        Recognition.yard_parts(home, progress, content)["kitchenette"], 1, "the little kitchen"
    )
    check(
        not Recognition.yard_parts(content.mission("place_to_sit"), progress, content).has(
            "kitchenette"
        ),
        "only where stoves are given"
    )


## The residents of the next steps give too (DESIGN.md, 4.1): Kofi and Lucía
## a look at their thanks, Olga and Nikola parts with a wish.
func _test_next_steps_gifts() -> void:
    var progress := Progress.new()
    for id in ["washroom", "bird_lookout", "room_upstairs", "summer_bedrooms"]:
        progress.completed_missions.append(id)
    var looks := Recognition.looks(progress, content)
    for look in ["crane_birdhouse", "crane_bell"]:
        check(looks.has(look), "%s at the first thanks" % look)
    var home := content.mission("first_home")
    for part in ["bathtub", "bunk_bed"]:
        check(not Recognition.yard_parts(home, progress, content).has(part), "%s waits" % part)
    progress.fulfilled_wishes["washroom:tree"] = true
    progress.fulfilled_wishes["summer_bedrooms:garden"] = true
    var yard := Recognition.yard_parts(home, progress, content)
    check_equal(yard["bathtub"], 1, "the bathtub joins the sinks")
    check_equal(yard["bunk_bed"], 1, "the bunk bed joins the beds")
    check(
        not Recognition.yard_parts(content.mission("place_to_sit"), progress, content).has(
            "bunk_bed"
        ),
        "only where beds are given"
    )


## The gifted parts open other solutions: a first home with one bed for two
## and a kitchen in one part.
func _test_home_with_gifts() -> void:
    var builds := SampleBuilds.new(content)
    var grid := builds.new_site("flat_40_24")
    builds.wall_with_door(grid, 4, 0)
    builds.place(grid, "bed_double", 5, 0)
    builds.place(grid, "kitchenette", 9, 0)
    builds.place(grid, "table_basic", 13, 0)
    builds.place(grid, "chair_basic", 15, 0)
    builds.place(grid, "chair_basic", 16, 0, true)
    builds.place(grid, "toilet_basic", 17, 0)
    builds.place(grid, "wall_wood", 20, 0)
    builds.place_row(grid, "roof_flat", 4, 20, 6)
    check(
        MissionEvaluator.evaluate(content.mission("first_home"), grid).can_submit(),
        "a double bed sleeps two and the little kitchen cooks and washes"
    )


func _test_book() -> void:
    var progress := Progress.new()
    check_equal(Recognition.stamps(progress), 0, "an empty book")
    check_equal(Recognition.title(progress, content)["id"], "apprentice", "of an apprentice")
    check_equal(Recognition.next_title(progress, content)["missing"], 3, "three stamps ahead")
    check_equal(Recognition.met_residents(progress, content), ["vera"], "Vera asks first")
    progress.completed_missions.append("place_to_sit")
    check_equal(Recognition.met_residents(progress, content), ["vera", "priya"], "Priya asks next")
    progress.completed_missions.append("first_home")
    var before := progress.copy()
    progress.fulfilled_wishes["first_home:windows"] = true
    check_equal(Recognition.stamps(progress), 3, "a stamp for every project and every wish")
    var changes := Recognition.changes(before, progress, content)
    check_equal(changes["title"]["id"], "journeyman", "the book makes a journeyman")
    check_equal(changes["stamps"], 1, "with one new stamp")
    check(Recognition.looks(progress, content).has("neckerchief"), "who wears the neckerchief")
    for id in content.mission_order:
        if not progress.has_completed(id):
            progress.completed_missions.append(id)
        for objective in content.mission(id)["optional_objectives"]:
            progress.fulfilled_wishes["%s:%s" % [id, objective["id"]]] = true
    check_equal(Recognition.title(progress, content)["id"], "master", "all of it: a master")
    check(Recognition.next_title(progress, content).is_empty(), "the highest title")
    check(Recognition.looks(progress, content).has("golden_band"), "with the golden band")
