extends "res://tests/godot/godot_test.gd"
## Check the residents moving in when a level is solved (DESIGN.md, 6 and 7):
## everyone the mission brings comes in at the entry with their painted
## sprite, walks to a fixture, faces the way they walk, and once all arrived,
## the first one thanks the builders in a painted speech bubble, which the
## camera shows.

const ContractBook := preload("res://tests/godot/contracts/contract_book.gd")
const GameFixture := preload("res://tests/godot/game_fixture.gd")
const SampleBuilds := preload("res://tests/godot/sample_builds.gd")


func _run() -> void:
    GameFixture.new(self, "residents")
    var game: Node = root.get_node("Game")
    # NOTE (mristin):
    # The synthetic body's clock stands still, so the countdown to the next
    # level does not run out while the residents walk.
    game.pose_provider = SyntheticPoseProvider.new()
    game.session.new_game()
    game.session.progress.completed_missions.append("place_to_sit")
    var home := SampleBuilds.new(game.content).new_site("flat_40_24")
    SampleBuilds.new(game.content).first_home_single(home)
    game.session.store_site("first_home", home)
    game.mission_id = "first_home"
    var site: Node = load(game.SCREENS["build_site"]).instantiate()
    root.add_child(site)
    await _frames(5)
    check(site.report.can_submit(), "the sample home solves the level")
    site._submit()
    check(site._walk != null, "the residents move in")
    if site._walk == null:
        return

    for id in game.content.residents:
        check(Sprites.sprite("resident_" + str(id)) != null, "the resident %s is painted" % id)
    for mission_id in game.content.mission_order:
        for spawn in game.content.mission(mission_id)["npc_spawn_defs"]:
            check(
                game.content.residents.has(spawn["resident_id"]),
                "%s brings a known resident" % mission_id
            )

    var mission: Dictionary = game.content.mission("first_home")
    var expected: Array = mission["npc_spawn_defs"].map(_resident_id)
    var walkers: Array = site._walk.walkers
    check_equal(walkers.size(), expected.size(), "everyone the mission brings comes")
    for walker in walkers:
        var id := str(walker["look"].get("id", ""))
        check(expected.has(id), "%s is one of the mission's residents" % id)
        check(Sprites.sprite("resident_" + id) != null, "%s has a painted sprite" % id)
        check(walker["path"].size() > 1, "%s has somewhere to walk" % id)

    var previous: Array = walkers.map(_x_of)
    var turned_to := {}
    var wrong_way := 0
    var book := ContractBook.new()
    for frame in range(1800):
        await process_frame
        book.check_site(site, "moving in")
        for i in range(walkers.size()):
            var x: float = walkers[i]["position"].x
            var moved: float = x - float(previous[i])
            if absf(moved) > 0.001:
                var facing := float(walkers[i]["look"]["facing"])
                turned_to[facing] = true
                if signf(moved) != facing:
                    wrong_way += 1
            previous[i] = x
        if not site.view.bubble.is_empty():
            break
    check_equal(wrong_way, 0, "the residents face the way they walk")
    check(turned_to.has(1.0), "they walk to the right, too")
    check_equal(
        site.view.residents.size(), walkers.size(), "the site draws every resident walking in"
    )
    check(not site.view.bubble.is_empty(), "once all arrived, the bubble comes")
    if not site.view.bubble.is_empty():
        check_equal(
            str(site.view.bubble["text"]), tr(mission["thanks"]), "with the residents' thanks"
        )
        check(
            site.view.bubble["position"].distance_to(walkers[0]["position"]) < 0.01,
            "over the first resident"
        )
        await _frames(2)
        var on_screen: Vector2 = (
            site.get_viewport().get_canvas_transform()
            * site.view.to_screen(site.view.bubble["position"])
        )
        check(
            on_screen.x - 190.0 >= 0.0 and on_screen.x + 190.0 <= site.get_viewport_rect().size.x,
            "the camera shows the whole bubble (its middle at %s)" % on_screen
        )
    check(Sprites.box("speech_bubble", 36.0) != null, "the bubble is painted")
    check(book.checks() > 0, "the contracts were checked (%d times)" % book.checks())
    for violation in book.violations():
        check(false, "the contract is broken: %s" % violation)
    site.queue_free()
    await _frames(2)


static func _resident_id(spawn: Dictionary) -> String:
    return str(spawn["resident_id"])


static func _x_of(walker: Dictionary) -> float:
    return walker["position"].x


func _frames(count: int) -> void:
    for i in range(count):
        await process_frame
