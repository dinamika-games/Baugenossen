extends "res://tests/godot/godot_test.gd"
## Check the game in progress (DESIGN.md, 4, 6 and 10): the status of a
## mission in every state (locked, available, in progress, completed), keeping
## a site in memory, playing a solved level anew from an empty site, a
## submission which counts once and is saved with its site, a failed save
## which keeps the changes, the next level to play, the values checked on
## load, and the rules of the progress. The test writes only into its own
## temporary directory.

const SampleBuilds := preload("res://tests/godot/sample_builds.gd")

var content: ContentDb
var builds: SampleBuilds
var directory := ""
var failures: Array[String] = []
var saves := 0


func _run() -> void:
    content = ContentDb.get_default()
    builds = SampleBuilds.new(content)
    directory = "user://tests/game_session_%d" % Time.get_ticks_usec()
    _test_status()
    _test_store_and_replay()
    _test_submit()
    _test_failed_save()
    _test_next_mission()
    _test_load_checks()
    _test_progress()
    _test_progression()


func _session(name: String) -> GameSession:
    return GameSession.new(content, SaveRepository.new(directory.path_join(name)))


func _on_save_failed(message_key: String) -> void:
    failures.append(message_key)


func _on_saved() -> void:
    saves += 1


func _test_status() -> void:
    var session := _session("status")
    for id in content.mission_order:
        check_equal(session.mission_status(id), "locked", "%s is locked before a game" % id)
    session.new_game()
    check_equal(session.mission_status("place_to_sit"), "available", "the first level is open")
    for id in content.mission_order.slice(1):
        check_equal(session.mission_status(id), "locked", "%s waits" % id)
    var empty := session.open_site("place_to_sit")
    session.store_site("place_to_sit", empty)
    check_equal(
        session.mission_status("place_to_sit"), "available", "an empty site is not in progress"
    )
    var started := session.open_site("place_to_sit")
    builds.place(started, "bench_basic", 5, 0)
    session.store_site("place_to_sit", started)
    check_equal(session.mission_status("place_to_sit"), "in_progress", "a part starts it")
    session.progress.completed_missions.append("place_to_sit")
    check_equal(session.mission_status("place_to_sit"), "completed", "a solved level")
    check_equal(session.mission_status("lunch_outside"), "available", "opens the next one")
    var lunch := session.open_site("lunch_outside")
    builds.place(lunch, "wall_wood", 4, 0)
    session.store_site("lunch_outside", lunch)
    session.progress.completed_missions.erase("place_to_sit")
    check_equal(
        session.mission_status("lunch_outside"),
        "locked",
        "a level is locked without its prerequisites, even with parts"
    )


func _test_store_and_replay() -> void:
    var session := _session("store")
    session.new_game()
    session.dirty = false
    var grid := builds.place_to_sit()
    session.store_site("place_to_sit", grid)
    check(session.dirty, "a stored site waits to be saved")
    check_equal(session.missions["place_to_sit"]["status"], "in_progress", "in progress")
    check_equal(
        session.open_site("place_to_sit").instances.size(), grid.instances.size(), "it reopens"
    )
    session.missions["place_to_sit"]["status"] = "completed"
    session.store_site("place_to_sit", grid)
    check_equal(
        session.missions["place_to_sit"]["status"], "completed", "storing keeps the completion"
    )
    session.dirty = false
    session.replay("place_to_sit")
    check(session.dirty, "a replay waits to be saved")
    check_equal(session.missions["place_to_sit"]["site"], {}, "a replay starts from an empty site")
    check_equal(session.missions["place_to_sit"]["status"], "completed", "and stays completed")
    check(session.open_site("place_to_sit").instances.is_empty(), "the site opens empty")
    session.replay("first_home")
    check_equal(
        session.missions["first_home"]["status"], "in_progress", "a level never played starts"
    )
    check_equal(session.mission_status("first_home"), "locked", "but stays locked")


func _test_submit() -> void:
    var session := _session("submit")
    session.new_game()
    session.saved.connect(_on_saved)
    saves = 0
    var empty := session.open_site("place_to_sit")
    var refused := session.submit("place_to_sit", empty)
    check_equal(refused, {"submitted": false}, "an unsolved level is not submitted")
    check(session.progress.completed_missions.is_empty(), "and counts nothing")
    check_equal(saves, 0, "and saves nothing")
    check(not session.missions.has("place_to_sit"), "nor keeps the site")

    var solved := builds.place_to_sit()
    var first := session.submit("place_to_sit", solved)
    check(first["submitted"], "a solved level is submitted")
    check(first["first"], "for the first time")
    check(first["saved"], "and saved")
    check_equal(
        first["gifts"].map(func(gift: Dictionary) -> String: return gift["id"]),
        ["knitted_hook"],
        "Vera gives her first gift"
    )
    check_equal(first["stamps"], 1, "and the book gets a stamp")
    check_equal(first["title"], {}, "but no new title yet")
    check_equal(saves, 1, "once")
    check_equal(session.revision, 1, "as the first revision")
    check(not session.dirty, "nothing waits")
    check_equal(session.missions["place_to_sit"]["status"], "completed", "the level is completed")
    var again := session.submit("place_to_sit", solved)
    check(again["submitted"] and not again["first"], "a second submission is not the first")
    check(again["wishes"].is_empty(), "and fulfils no wish again")
    check(again["gifts"].is_empty() and again["stamps"] == 0, "and gives nothing twice")
    check_equal(session.progress.completed_missions, ["place_to_sit"], "it counts once")
    check_equal(session.revision, 2, "but is saved again")

    var restarted := _session("submit")
    check(restarted.has_save(), "the save is there")
    check(restarted.continue_game(), "and continues")
    check_equal(restarted.revision, 2, "with its revision")
    check_equal(restarted.mission_status("place_to_sit"), "completed", "the level stays solved")
    check_equal(
        restarted.open_site("place_to_sit").instances.size(),
        solved.instances.size(),
        "with the site of the snapshot"
    )
    check(not restarted.dirty, "nothing waits after loading")


func _test_failed_save() -> void:
    var session := _session("failing")
    check(not session.save(), "nothing to save before a game")
    session.new_game()
    session.repository.locked = true
    session.save_failed.connect(_on_save_failed)
    failures.clear()
    var summary := session.submit("place_to_sit", builds.place_to_sit())
    check(summary["submitted"], "a solved level is submitted")
    check(not summary["saved"], "even if the save fails")
    check(session.progress.has_completed("place_to_sit"), "the completion stays in memory")
    check(session.dirty, "and waits for the next save")
    check_equal(session.revision, 0, "the revision is not used up")
    check_equal(failures, ["SAVE_ERROR_LOCKED"] as Array[String], "and the player is told")
    session.repository.locked = false
    check(session.save(), "the next save works")
    check_equal(session.revision, 1, "as the first revision")
    check(not session.dirty, "and nothing waits")


func _test_next_mission() -> void:
    var session := _session("next")
    session.new_game()
    var order := content.mission_order
    check_equal(session.next_mission(order[0]), "", "nothing is open after the first level")
    session.progress.completed_missions.append(order[0])
    check_equal(session.next_mission(order[0]), order[1], "the next level opens")
    session.progress.completed_missions.append(order[1])
    check_equal(session.next_mission(order[1]), order[2], "and the one after it")
    check_equal(session.next_mission(order[0]), order[2], "also after an earlier level")
    for id in order:
        if id not in session.progress.completed_missions:
            session.progress.completed_missions.append(id)
    check_equal(session.next_mission(order[order.size() - 1]), "", "all solved: the map")
    session.progress.completed_missions.erase(order[1])
    check_equal(
        session.next_mission(order[order.size() - 1]), order[1], "an unsolved one comes around"
    )


func _write_save(name: String, data: Dictionary) -> void:
    var path := directory.path_join(name)
    DirAccess.make_dir_recursive_absolute(path)
    var file := FileAccess.open(path.path_join(SaveRepository.FILE_NAME), FileAccess.WRITE)
    file.store_string(JSON.stringify(data))
    file.close()


func _test_load_checks() -> void:
    _write_save(
        "checks",
        {
            "schema_version": 2,
            "revision": 4,
            "progress": {"completed_missions": ["place_to_sit", "juggling", "place_to_sit"]},
            "missions":
            {
                "juggling": {"site": {}, "status": "completed"},
                "first_home": "nonsense",
                "garden_for_everyone": {"site": "nonsense"},
                "place_to_sit":
                {
                    "site":
                    {
                        "next_id": 7,
                        "instances":
                        [
                            {"id": 1, "definition_id": "bench_basic", "anchor": [5, 0]},
                            {"id": 2, "definition_id": "unicorn", "anchor": [9, 0]},
                            {"id": 3, "definition_id": "tree_small", "anchor": [500, 0]},
                            {"id": 4, "definition_id": "tree_small", "anchor": "here"},
                            {"id": 1, "definition_id": "grass_patch", "anchor": [14, 0]},
                        ]
                    }
                },
            },
        }
    )
    var session := _session("checks")
    check(session.continue_game(), "a save with damaged values loads")
    check_equal(session.revision, 4, "with its revision")
    check_equal(
        session.progress.completed_missions, ["place_to_sit"], "an unknown mission is dropped"
    )
    check(not session.missions.has("juggling"), "also its site")
    check(not session.missions.has("first_home"), "a record which is no object is dropped")
    check_equal(
        session.missions["garden_for_everyone"],
        {"site": {}, "status": "in_progress"},
        "a site which is no object is empty"
    )
    var grid := session.open_site("place_to_sit")
    check_equal(grid.instances.size(), 1, "only the valid parts of a site load")
    check(grid.instances.has(1), "the bench is there")
    check(grid.next_id >= 7, "the next ID is never below the saved one")
    check_equal(session.mission_status("garden_for_everyone"), "locked", "the garden waits")

    # NOTE (mristin):
    # A damaged list of the parts must not break the city map (DESIGN.md, 10:
    # validate the data types on load).
    _write_save(
        "damaged_parts",
        {
            "schema_version": 2,
            "progress": {"completed_missions": []},
            "missions": {"place_to_sit": {"site": {"instances": 5}}},
        }
    )
    var damaged := _session("damaged_parts")
    check(damaged.continue_game(), "a save with a damaged list of parts loads")
    check(
        damaged.mission_status("place_to_sit") in ["available", "in_progress"],
        "and its level still has a status"
    )


func _test_progress() -> void:
    var progress := Progress.new()
    check(not progress.has_completed("place_to_sit"), "a new progress has nothing completed")
    progress.completed_missions.append("place_to_sit")
    progress.fulfilled_wishes["place_to_sit:flower_beds"] = true
    progress.fulfilled_wishes["first_home:garden"] = true
    var data := progress.to_dict()
    check_equal(
        data,
        {
            "completed_missions": ["place_to_sit"],
            "fulfilled_wishes": ["first_home:garden", "place_to_sit:flower_beds"],
        },
        "the progress as data, the wishes sorted"
    )
    data["completed_missions"].append("first_home")
    check_equal(progress.completed_missions.size(), 1, "the data is a copy")
    var problems: Array[String] = []
    var restored := Progress.from_dict(progress.to_dict(), content, problems)
    check(problems.is_empty(), "a good progress has no problems")
    check_equal(restored.completed_missions, progress.completed_missions, "the missions return")
    check_equal(restored.fulfilled_wishes, progress.fulfilled_wishes, "and the wishes")
    var duplicates := Progress.from_dict(
        {"completed_missions": ["place_to_sit", "place_to_sit"]}, content, problems
    )
    check_equal(duplicates.completed_missions, ["place_to_sit"], "a duplicate counts once")
    problems.clear()
    var missing := Progress.from_dict({}, content, problems)
    check(missing.completed_missions.is_empty() and problems.is_empty(), "an empty record")
    var not_object := Progress.from_dict([1, 2], content, problems)
    check(not_object.completed_missions.is_empty(), "a record which is no object is empty")
    check_equal(problems, ["the progress is not an object"] as Array[String], "and reported")
    problems.clear()
    var text_wishes := Progress.from_dict({"fulfilled_wishes": "xy"}, content, problems)
    check(text_wishes.fulfilled_wishes.is_empty(), "wishes which are no list are dropped")
    check_equal(problems.size(), 1, "and reported")
    problems.clear()
    var odd := Progress.from_dict(
        {"fulfilled_wishes": ["place_to_sit:flower_beds", "juggling:nothing", 5]}, content, problems
    )
    check_equal(
        odd.fulfilled_wishes.keys(), ["place_to_sit:flower_beds"], "only the known wishes stay"
    )
    check_equal(problems.size(), 2, "the unknown wishes are reported: %s" % [problems])


func _test_progression() -> void:
    var progress := Progress.new()
    for id in content.mission_order:
        var mission := content.mission(id)
        var open := Progression.mission_available(progress, mission)
        check_equal(
            open,
            (mission["prerequisite_ids"] as Array).is_empty(),
            "%s opens by itself or not" % id
        )
    var empty := builds.new_site("meadow_20_12")
    var mission := content.mission("place_to_sit")
    var unsolved := Progression.complete_mission(
        progress, mission, MissionEvaluator.evaluate(mission, empty)
    )
    check_equal(unsolved, {"first": false, "wishes": []}, "an unsolved level completes nothing")
    check(progress.completed_missions.is_empty(), "and records nothing")

    var home := builds.new_site("flat_40_24")
    builds.first_home_single(home)
    var first_home := content.mission("first_home")
    var report := MissionEvaluator.evaluate(first_home, home)
    var summary := Progression.complete_mission(progress, first_home, report)
    check(summary["first"], "a solved level is completed")
    check_equal(
        summary["wishes"], report.satisfied_optional_ids(), "with the wishes it fulfils now"
    )
    for wish in report.satisfied_optional_ids():
        check(progress.fulfilled_wishes.has("first_home:" + wish), "%s is kept by mission" % wish)
    for result in report.optional:
        if not result["satisfied"]:
            check(
                not progress.fulfilled_wishes.has("first_home:" + str(result["id"])),
                "%s, not fulfilled, is not recorded" % result["id"]
            )
    var again := Progression.complete_mission(progress, first_home, report)
    check_equal(again, {"first": false, "wishes": []}, "the second time counts nothing")
