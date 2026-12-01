extends RefCounted
## Check the contracts of the game while the tests play it (design by
## contract, in the tests only, so that the game never pays for them): the
## invariants which must hold on every frame of the build site, and on every
## screen. A test calls [method check_site] after every frame it plays and
## [method check_screen] on every screen it shows, then fails on the
## [method violations].
##
## The build site (DESIGN.md, 2.4, 3, 5, 6 and 7):
## * no part is ever lost: for every kind of the level, the yard, the site and
##   the hook hold together as many as the level gives, and the yard never
##   holds less than none;
## * the grid is consistent: every part covers exactly its slots, inside the
##   site, and every taken slot belongs to a part;
## * the hook stays between the yard and the right of the site, above what is
##   under it and below the top; it never sinks faster than it may; it moves
##   only while building (it waits while paused or solved);
## * the hook touches only what it may: it gives back only what it carries,
##   and grabs only from a place of the yard which has parts left;
## * the checklist is the evaluation of the site as it is;
## * a solved level is completed in the progress and saved on the disk;
## * the residents walk along their paths, at walking speed (also up the
##   stairs), face the way they walk, and their thanks are on the screen;
## * the pause button is always on the screen, and the camera inset does not
##   stay over the hook.
##
## Every screen (DESIGN.md, 7 and 8): no text keeps a placeholder, no text is
## left in English in another language, no two buttons are closer than 24
## pixels, nothing scrolls, and (but on the build site, whose world reaches
## beyond the screen) no visible control reaches beyond the screen.
##
## The screen and the build site are measured on the screen the game is
## designed for (the viewport size of project.godot, 1280 x 720): a headless
## window is 64 x 64, which the stretch "expand" turns into 1280 x 1280, where
## a screen too tall for 1280 x 720 still fits (see game_fixture.gd).
##
## Not a test itself (its name does not start with test_).

## The checklist is compared with a new evaluation on every this many frames
## (an evaluation takes a while).
const EVALUATE_EVERY := 10
## How many frames the camera inset may stay over the hook while it glides
## away.
const INSET_FRAMES := 60
## The closest two buttons may be, in pixels (DESIGN.md, 7: 48 in a row, 24
## in a column).
const BUTTON_GAP := 24.0
## A little slack for the floating point of the hook.
const EPSILON := 1e-3

var _violations: Array[String] = []
var _checks := 0
## The state of each build site seen, by its instance ID.
var _sites := {}


func violations() -> Array[String]:
    return _violations


func checks() -> int:
    return _checks


func _expect(condition: bool, message: String) -> void:
    _checks += 1
    if not condition and _violations.size() < 50:
        _violations.append(message)


## The size of the screen the game is designed for (project.godot).
static func design_size() -> Vector2:
    return Vector2(
        ProjectSettings.get_setting("display/window/size/viewport_width"),
        ProjectSettings.get_setting("display/window/size/viewport_height")
    )


## The screen of the node is the screen the game is designed for.
func _check_screen_size(node: Node, where: String) -> void:
    var size := node.get_viewport().get_visible_rect().size
    _expect(
        size.is_equal_approx(design_size()),
        "%s: measured on a screen of %s, not of %s" % [where, size, design_size()]
    )


## Check the contracts of the build site after a frame it played.
func check_site(site: Node, label: String) -> void:
    if site == null or not site.is_inside_tree() or site.grid == null:
        return
    _check_screen_size(site, label)
    var key := site.get_instance_id()
    if not _sites.has(key):
        _sites[key] = {
            "frame": 0,
            "hook": site.hook,
            "state": site.dispatcher.state,
            "covered": 0,
            "positions": {},
            "completed": false,
        }
    var seen: Dictionary = _sites[key]
    seen["frame"] = int(seen["frame"]) + 1
    var where := "%s, frame %d" % [label, seen["frame"]]
    _check_parts(site, where)
    _check_grid(site.grid, where)
    _check_hook(site, seen, where)
    _check_touch(site, where)
    if int(seen["frame"]) % EVALUATE_EVERY == 0:
        _check_checklist(site, where)
    _check_completion(site, seen, where)
    _check_residents(site, seen, where)
    _check_hud(site, seen, where)
    seen["hook"] = site.hook
    seen["state"] = site.dispatcher.state


func _check_parts(site: Node, where: String) -> void:
    var given: Dictionary = site.mission["parts"]
    for id in site.supply.counts:
        _expect(
            int(site.supply.counts[id]) >= 0,
            "%s: the yard holds %d of %s" % [where, site.supply.counts[id], id]
        )
    for id in given:
        var on_site := 0
        for instance_id in site.grid.instances:
            var instance: PartInstance = site.grid.instances[instance_id]
            if not instance.protected and instance.definition_id == str(id):
                on_site += 1
        var in_yard := int(site.supply.counts.get(str(id), 0))
        var on_hook := 1 if site.carried == str(id) else 0
        _expect(
            in_yard + on_site + on_hook == int(given[id]),
            (
                "%s: no %s is lost (%d in the yard, %d on the site, %d on the hook, %d given)"
                % [where, id, in_yard, on_site, on_hook, int(given[id])]
            )
        )


func _check_grid(grid: WorldGrid, where: String) -> void:
    var taken := 0
    for id in grid.instances:
        var instance: PartInstance = grid.instances[id]
        var definition := grid.definition_of(instance)
        _expect(definition != null, "%s: part %d is known" % [where, id])
        if definition == null:
            continue
        _expect(
            grid.slots_in_bounds(definition, instance.anchor),
            "%s: part %d (%s) is inside the site" % [where, id, instance.definition_id]
        )
        var map_name := WorldGrid.slot_map_name(definition)
        for slot in grid.slots_of(instance):
            taken += 1
            _expect(
                grid.at(map_name, slot) == id,
                "%s: the slot %s of part %d is its own" % [where, slot, id]
            )
    var filled := 0
    for map_name in grid._slots:
        for slot in grid._slots[map_name]:
            filled += 1
            _expect(
                grid.instances.has(grid._slots[map_name][slot]),
                "%s: the slot %s of %s belongs to a part" % [where, slot, map_name]
            )
    _expect(taken == filled, "%s: the parts cover %d slots, %d are taken" % [where, taken, filled])


func _check_hook(site: Node, seen: Dictionary, where: String) -> void:
    var hook: Vector2 = site.hook
    _expect(
        hook.x >= site.yard_left() - EPSILON and hook.x <= site.grid.width + EPSILON,
        "%s: the hook (x %.2f) is between the yard and the site's right" % [where, hook.x]
    )
    _expect(
        hook.y >= site.hook_floor - EPSILON,
        "%s: the hook (y %.2f) is above what is under it (%.2f)" % [where, hook.y, site.hook_floor]
    )
    _expect(
        hook.y <= site.top_height() + EPSILON,
        "%s: the hook (y %.2f) is below the top" % [where, hook.y]
    )
    var before: Vector2 = seen["hook"]
    var sunk := before.y - hook.y
    var allowed: float = site.HOOK_SPEED_Y * maxf(float(site._delta), 1.0 / 60.0) + EPSILON
    _expect(
        sunk <= allowed,
        "%s: the hook sank %.2f cells in a frame (at most %.2f)" % [where, sunk, allowed]
    )
    var building := InputDispatcher.BUILD
    if seen["state"] != building and site.dispatcher.state != building:
        _expect(
            hook.is_equal_approx(before),
            (
                "%s: the hook waits while %s (it moved from %s to %s)"
                % [where, site.dispatcher.state, before, hook]
            )
        )


func _check_touch(site: Node, where: String) -> void:
    var kind := str(site.touch.get("kind", "none"))
    _expect(
        site.carried == "" or site.content.part(site.carried) != null,
        "%s: the hook carries a known part (%s)" % [where, site.carried]
    )
    if kind == "return":
        _expect(site.carried != "", "%s: the hook gives back only what it carries" % where)
    if kind == "yard":
        _expect(site.carried == "", "%s: a full hook grabs nothing" % where)
        _expect(
            site.supply.count(int(site.touch["index"])) > 0,
            "%s: the hook grabs only where the yard has parts left" % where
        )
    if kind == "part":
        _expect(
            site.grid.instances.has(int(site.touch["id"])),
            "%s: the hook lifts only a part on the site" % where
        )


func _check_checklist(site: Node, where: String) -> void:
    if site.report == null:
        return
    var fresh := MissionEvaluator.evaluate(site.mission, site.grid)
    _expect(
        _satisfied(fresh.mandatory) == _satisfied(site.report.mandatory),
        "%s: the checklist shows the needs as they are" % where
    )
    _expect(
        _satisfied(fresh.optional) == _satisfied(site.report.optional),
        "%s: the checklist shows the wishes as they are" % where
    )


static func _satisfied(results: Array[Dictionary]) -> Array:
    var flags := []
    for result in results:
        flags.append([str(result["id"]), bool(result["satisfied"])])
    return flags


func _check_completion(site: Node, seen: Dictionary, where: String) -> void:
    if site.dispatcher.state != InputDispatcher.COMPLETE:
        return
    var game: Node = site.get_node("/root/Game")
    _expect(
        game.session.progress.has_completed(site.mission_id),
        "%s: a solved level is completed" % where
    )
    if bool(seen["completed"]):
        return
    seen["completed"] = true
    _expect(site.solved(), "%s: only a solved level completes" % where)
    var saved := GameSession.new(game.content, game.session.repository)
    _expect(
        saved.continue_game() and saved.progress.has_completed(site.mission_id),
        "%s: the completion is saved on the disk" % where
    )


func _check_residents(site: Node, seen: Dictionary, where: String) -> void:
    var walk: ResidentWalk = site._walk
    if walk == null:
        return
    var positions: Dictionary = seen["positions"]
    for i in range(walk.walkers.size()):
        var walker: Dictionary = walk.walkers[i]
        var at: Vector2 = walker["position"]
        _expect(_on_path(at, walker["path"]), "%s: resident %d walks on their path" % [where, i])
        if positions.has(i):
            var stride: float = at.distance_to(positions[i])
            var most: float = ResidentWalk.SPEED * maxf(float(site._delta), 1.0 / 60.0) + EPSILON
            _expect(
                stride <= most,
                "%s: resident %d walks at most %.2f cells a frame (%.2f)" % [where, i, most, stride]
            )
            var moved: float = at.x - float(positions[i].x)
            if absf(moved) > EPSILON:
                _expect(
                    signf(moved) == float(walker["look"].get("facing", 1.0)),
                    "%s: resident %d faces the way they walk" % [where, i]
                )
        positions[i] = at
    if not site.view.bubble.is_empty():
        var middle: Vector2 = (
            site.get_viewport().get_canvas_transform()
            * site.view.to_screen(site.view.bubble["position"])
        )
        var screen: Vector2 = site.get_viewport().get_visible_rect().size
        _expect(
            middle.x >= 190.0 and middle.x <= screen.x - 190.0,
            "%s: the thanks are on the screen (their middle at %s)" % [where, middle]
        )


## Whether the point lies on the path: on a straight piece between two of its
## cells (at the feet: the middle of the cell's bottom).
static func _on_path(point: Vector2, path: Array) -> bool:
    if path.is_empty():
        return false
    for i in range(path.size()):
        var a := Vector2(path[i].x + 0.5, path[i].y)
        var b := Vector2(
            path[mini(i + 1, path.size() - 1)].x + 0.5, path[mini(i + 1, path.size() - 1)].y
        )
        if Geometry2D.get_closest_point_to_segment(point, a, b).distance_to(point) < 0.01:
            return true
    return false


func _check_hud(site: Node, seen: Dictionary, where: String) -> void:
    var hud: Node = site.hud
    var screen := Rect2(Vector2.ZERO, site.get_viewport().get_visible_rect().size).grow(1.0)
    var pause: Button = null
    for node in hud.find_children("*", "Button", true, false):
        var button := node as Button
        if button.text == hud.tr("Pause"):
            pause = button
    _expect(pause != null, "%s: the site has a pause button" % where)
    if pause != null:
        _expect(
            pause.is_visible_in_tree() and screen.encloses(pause.get_global_rect()),
            "%s: the pause button is on the screen" % where
        )
    var frame: Control = hud.camera_frame
    if frame == null or not frame.is_visible_in_tree():
        seen["covered"] = 0
        return
    var hook_on_screen: Vector2 = (
        site.get_viewport().get_canvas_transform() * site.view.to_screen(site.hook)
    )
    if frame.get_global_rect().has_point(hook_on_screen):
        seen["covered"] = int(seen["covered"]) + 1
    else:
        seen["covered"] = 0
    _expect(
        int(seen["covered"]) <= INSET_FRAMES,
        "%s: the camera inset does not stay over the hook" % where
    )


## Check the contracts of a screen as it shows now; [param fits]: whether all
## of it must be on the screen (not the build site, whose world reaches
## beyond it).
func check_screen(scene: Node, label: String, fits := true) -> void:
    var where := "%s (%s)" % [label, TranslationServer.get_locale()]
    _check_screen_size(scene, where)
    var bounds := Rect2(Vector2.ZERO, scene.get_viewport().get_visible_rect().size).grow(1.0)
    var outside: Array[String] = []
    var placeholder := RegEx.create_from_string("\\{[a-z_|]+")
    var buttons: Array[Control] = []
    for node in scene.find_children("*", "Control", true, false):
        var control := node as Control
        if not control.is_visible_in_tree():
            continue
        _expect(not control is ScrollContainer, "%s: nothing scrolls" % where)
        if fits and not bounds.encloses(control.get_global_rect()):
            outside.append("%s %s" % [control.get_class(), control.get_global_rect()])
        var text := ""
        if control is Label:
            text = (control as Label).text
        elif control is Button:
            text = (control as Button).text
            buttons.append(control)
        if text == "":
            continue
        _expect(
            placeholder.search(text) == null, '%s: no placeholder is left in "%s"' % [where, text]
        )
        if TranslationServer.get_locale() != "en":
            _expect(
                TranslationServer.translate(text) == text,
                '%s: "%s" is shown in the language of the game' % [where, text]
            )
    _expect(outside.is_empty(), "%s: fits on one screen: %s" % [where, outside.slice(0, 3)])
    for i in range(buttons.size()):
        for j in range(i + 1, buttons.size()):
            var a := buttons[i].get_global_rect()
            var b := buttons[j].get_global_rect()
            _expect(
                _gap(a, b) >= BUTTON_GAP - 0.5,
                (
                    '%s: the buttons "%s" and "%s" are %.0f pixels apart'
                    % [where, buttons[i].text, buttons[j].text, _gap(a, b)]
                )
            )


## The distance between two rectangles (0 if they overlap).
static func _gap(a: Rect2, b: Rect2) -> float:
    var dx := maxf(0.0, maxf(a.position.x - b.end.x, b.position.x - a.end.x))
    var dy := maxf(0.0, maxf(a.position.y - b.end.y, b.position.y - a.end.y))
    return maxf(dx, dy)
