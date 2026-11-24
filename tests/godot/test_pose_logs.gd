extends "res://tests/godot/godot_test.gd"
## Replay the pose logs of real players (dev/test_data/*/pose.log.gz, recorded
## with `-- --log-pose`: key points only, never pictures) through the body
## controls, and check what any algorithm must keep doing on them: the players
## are tracked nearly all the time, their push-ups bring the hook to the ground
## and back up, and a figure in the background (shoulders narrower than
## [constant PoseController.MIN_SHOULDER_SHARE] of the picture) never moves the
## hook nor places anything. The bottom line of the push-up (see
## [method PoseController.guides]), drawn before a push-up, shows where the
## shoulders are when it reaches the ground.

const TEST_DATA := "res://dev/test_data"
## The least share of the players' frames which must be tracked.
const MIN_TRACKED := 0.9
## The hook counts as on the ground below this height, and back up above the
## other.
const GROUND := 0.1
const TOP := 0.9
## A clear lean (of the smoothed signal) must move the hook: it may stand still
## at most this long while the player leans so (the 1€ filter and the
## reacquisition take a moment).
const CLEAR_LEAN := 0.5
const MAX_STUCK_SECONDS := 1.0
## The game resumes by itself once the body is tracked again for this long
## after a lost tracking (build_site.gd), and rearms the controls.
const RESUME_SECONDS := 0.3
## The hook goes fast (from this speed on, in cells a second) to both sides
## alike, within this factor: the neutral lean must follow neither side (the
## pose log of 2026-12-05 of wind_wall went fast to the right almost four times
## as often as to the left, since a lean to the left was recentred).
const FAST := 5.0
const FAST_BALANCE := 2.0
## The bottom line, drawn with straight arms, must be this near to the
## shoulders when the dip reaches the ground, in shoulder widths (the median
## over the push-ups of a recording).
const MAX_BOTTOM_MISS := 0.3


func _run() -> void:
    var directories := DirAccess.get_directories_at(TEST_DATA)
    check(directories.size() > 0, "there are pose logs to replay")
    for directory in directories:
        var path := "%s/%s/pose.log.gz" % [TEST_DATA, directory]
        if not FileAccess.file_exists(path):
            continue
        _replay(directory, PoseLog.records(PoseLog.read(path)))


## The expectations of a recording (its expected.json): "push_ups", the least
## number of push-ups to the ground over all of its screens, and optionally
## "leans": stretches where the player's leans must move the hook, each
## {"from": s, "to": s, "beyond": the lean in shoulder widths (negative: to the
## left), "speed": the least mean speed in cells a second towards that side}.
func _expected(directory: String) -> Dictionary:
    var text := FileAccess.get_file_as_string("%s/%s/expected.json" % [TEST_DATA, directory])
    var parsed: Variant = Json.parse(text)
    return parsed if parsed is Dictionary else {}


func _replay(directory: String, records: Array[Dictionary]) -> void:
    var expected := _expected(directory)
    check(expected.has("push_ups"), "%s says how many push-ups it holds" % directory)
    var controller: PoseController = null
    var players := 0
    var tracked := 0
    var background := 0
    var background_moves := 0
    var background_events: Array[String] = []
    var push_ups := 0
    var down := false
    var lost_at := -1.0
    var back_since := -1.0
    var stuck_since := -1.0
    var stuck_longest := 0.0
    var stuck_at := 0.0
    var fast_left := 0
    var fast_right := 0
    var leans: Array = expected.get("leans", [])
    var bottom_misses: Array[float] = []
    var bottom := {}
    var lean_speeds: Array[float] = []
    var lean_frames: Array[int] = []
    for i in range(leans.size()):
        lean_speeds.append(0.0)
        lean_frames.append(0)
    for record in records:
        if record.get("kind") == "start":
            controller = _controller()
            down = false
            lost_at = -1.0
            back_since = -1.0
            stuck_since = -1.0
            bottom = {}
            continue
        if record.get("kind") != "sample" or controller == null:
            continue
        var frame := PoseLog.frame_of(record)
        if frame.is_empty():
            continue
        var now := float(record["t"])
        var output := controller.update(frame, now, InputDispatcher.BUILD)
        if controller.tracking == "lost":
            lost_at = now
            back_since = -1.0
        elif lost_at >= 0.0 and controller.tracking == "ok":
            if back_since < 0.0:
                back_since = now
            if now - back_since >= RESUME_SECONDS:
                controller.rearm()
                lost_at = -1.0
        var unit := _unit(frame)
        var player := unit >= PoseController.MIN_SHOULDER_SHARE * float(frame["width"])
        var clear_lean := absf(controller.smoothed.x) >= CLEAR_LEAN
        var still := Vector2(output["velocity"]).x == 0.0
        if player and controller.tracking == "ok" and controller.last_measures.has("h"):
            var h := float(controller.last_measures["h"])
            for i in range(leans.size()):
                var lean: Dictionary = leans[i]
                var beyond := float(lean["beyond"])
                var leaning := h < beyond if beyond < 0.0 else h > beyond
                if now >= float(lean["from"]) and now <= float(lean["to"]) and leaning:
                    lean_speeds[i] += Vector2(output["velocity"]).x * signf(beyond)
                    lean_frames[i] += 1
        if player and Vector2(output["velocity"]).x <= -FAST:
            fast_left += 1
        if player and Vector2(output["velocity"]).x >= FAST:
            fast_right += 1
        if player and controller.tracking == "ok" and clear_lean and still:
            if stuck_since < 0.0:
                stuck_since = now
            if now - stuck_since > stuck_longest:
                stuck_longest = now - stuck_since
                stuck_at = stuck_since
        else:
            stuck_since = -1.0
        if unit < PoseController.MIN_SHOULDER_SHARE * float(frame["width"]):
            if unit > 0.0:
                background += 1
                if Vector2(output["velocity"]).length() > 0.0:
                    background_moves += 1
                background_events.append_array(output["events"])
            continue
        if not PoseMeasure.confident(frame, controller.min_confidence):
            continue
        _follow_bottom(controller, bottom, bottom_misses)
        players += 1
        if controller.tracking == "ok":
            tracked += 1
        if not down and controller.height < GROUND:
            down = true
            push_ups += 1
        elif down and controller.height > TOP:
            down = false
    check(players > 0, "%s has frames of the players" % directory)
    check(
        tracked >= MIN_TRACKED * players,
        "%s: the players are tracked (%d of %d)" % [directory, tracked, players]
    )
    check(
        push_ups >= int(expected.get("push_ups", 1)),
        "%s: the push-ups bring the hook to the ground (%d)" % [directory, push_ups]
    )
    check(
        stuck_longest <= MAX_STUCK_SECONDS,
        (
            "%s: the hook follows a clear lean (it stood still for %.1f s from %.1f s on)"
            % [directory, stuck_longest, stuck_at]
        )
    )
    check(
        fast_left * FAST_BALANCE >= fast_right and fast_right * FAST_BALANCE >= fast_left,
        (
            "%s: the hook goes fast to both sides alike (%d frames to the left, %d to the right)"
            % [directory, fast_left, fast_right]
        )
    )
    for i in range(leans.size()):
        var lean: Dictionary = leans[i]
        var speed := lean_speeds[i] / maxf(1.0, lean_frames[i])
        check(
            lean_frames[i] > 0 and speed >= float(lean["speed"]),
            (
                (
                    "%s: from %.0f to %.0f s, the leans beyond %.2f move the hook"
                    + " at %.2f cells a second (at least %.2f)"
                )
                % [directory, lean["from"], lean["to"], lean["beyond"], speed, lean["speed"]]
            )
        )
    bottom_misses.sort()
    var miss := bottom_misses[bottom_misses.size() / 2] if not bottom_misses.is_empty() else 0.0
    print(
        (
            (
                "%s: %d frames of the players, %d tracked, %d push-ups; %d frames in the"
                + " background; the bottom line missed by %.2f shoulder widths"
            )
            % [directory, players, tracked, push_ups, background, miss]
        )
    )
    check(
        absf(miss) <= MAX_BOTTOM_MISS,
        (
            (
                "%s: the bottom line shows where the push-ups reach the ground (missed by %.2f"
                + " shoulder widths, the median of %d)"
            )
            % [directory, miss, bottom_misses.size()]
        )
    )
    check_equal(background_moves, 0, "%s: the background never moves the hook" % directory)
    check(
        background_events.is_empty(), "%s: nor places anything: %s" % [directory, background_events]
    )


## Keep the bottom line drawn with straight arms in [param bottom] (its height
## in pixels and the width of the shoulders then), and once the dip reaches the
## ground, add how far the shoulders are below it to [param misses], in
## shoulder widths.
static func _follow_bottom(
    controller: PoseController, bottom: Dictionary, misses: Array[float]
) -> void:
    var guides := controller.guides()
    if controller.tracking != "ok" or not guides.has("bottom"):
        return
    var size: Vector2 = controller.last_measures["size"]
    var unit := float(controller.last_measures["unit"])
    if controller.dip == 0.0:
        bottom["y"] = float(guides["bottom"]) * size.y
        bottom["unit"] = unit
    elif controller.dip >= PoseController.GROUND_DIP and bottom.has("y"):
        var shoulders := (guides["shoulders"] as Vector2).y * size.y
        misses.append((shoulders - float(bottom["y"])) / float(bottom["unit"]))
        bottom.clear()


static func _controller() -> PoseController:
    var controller := PoseController.new()
    controller.height_control = true
    controller.hand_gestures = false
    controller.needs_neutral = false
    return controller


## The width of the shoulders in pixels, or 0 if they are not seen.
static func _unit(frame: Dictionary) -> float:
    var scores: Array = frame["scores"]
    if (
        float(scores[PoseProvider.LEFT_SHOULDER]) <= 0.0
        or float(scores[PoseProvider.RIGHT_SHOULDER]) <= 0.0
    ):
        return 0.0
    return PoseMeasure.point(frame, PoseProvider.LEFT_SHOULDER).distance_to(
        PoseMeasure.point(frame, PoseProvider.RIGHT_SHOULDER)
    )
