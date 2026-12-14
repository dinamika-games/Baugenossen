class_name PoseController
extends RefCounted
## Turn the body signals into the crane's commands (DESIGN.md, 3.3), without
## any calibration: the signals mean the same for every player. The player is
## in the push-up position (or on the knees):
##
## * The hook moves sideways with the lean (the shoulders over the elbows, 0
##   when they are right above them, full speed at [constant LEAN_RANGE]):
##   smoothed with a 1€ filter, with a dead zone of 0.15 and the velocity
##   sign(s) * max(0, (|s| - 0.15) / 0.85)^1.5 * max_speed.
## * A dip (lowering the body, as in a push-up) is the bend of the arms (the
##   upper arms splaying out, see [method PoseMeasure.bend]) beyond the
##   baseline of the straight arms (from [constant STRAIGHT_BEND] on), which
##   follows the player's posture slowly; while the camera is unsure of an
##   elbow, the dip stays as it was. With the height control, the height of
##   the hook follows the dip. A short dip ([constant DIP_SHORT] of the range,
##   and back up) gives "level"; a full dip ([constant DIP_FULL]) gives
##   "confirm", or resumes after a pause. Without the height control, the hook
##   stands still while the player dips.
## * A deliberate lift and return of a hand opens the catalogue. A lift must
##   hold [member qualify_seconds],
##   the return [member return_seconds]; then a cooldown follows. One lift is
##   one event; a held hand repeats nothing; both hands at once do nothing.
##   While a lift is recognized, the hook stands still.
## * In the catalogue, the return of the hand completes the selection. The
##   hands never point: the dialogues click with the hand cursor, which the
##   hand detector drives (see hand_cursor.gd), never with the wrists.
## * If a required joint is less confident than [member min_confidence], the
##   body is too small to be the player (a figure in the background, see
##   [constant MIN_SHOULDER_SHARE]), or the frame is older than
##   [member stale_seconds], everything freezes at once;
##   after [member lost_seconds] the tracking counts as lost. After that, and
##   after a catalogue selection, the hook moves only once the player held the
##   neutral posture for [member neutral_seconds] (with the height control, at
##   once); a pending gesture is dropped, never queued.
##
## These are debounce values, not exercise targets.

## How far the lean goes, in shoulder widths, from the shoulders right above
## the elbows to the full speed of the hook. From the first pose log of a
## player in the push-up position: the shoulders lean about ±0.25 over the
## elbows.
const LEAN_RANGE := 0.25
## The bend of straight arms, in degrees, where the baseline starts (the pose
## logs: 8 to 23 at rest, mostly 12 to 18).
const STRAIGHT_BEND := 15.0
## The bend beyond the baseline which still counts as straight, in degrees (the
## arms wobble at rest), and the range from there to the full dip (the pose
## logs: about 60 at the bottom of a push-up).
const BEND_SLACK := 6.0
const BEND_RANGE := 30.0
## How high the elbows rest relative to their shoulders, in shoulder widths
## (below them), for the lifted hands.
const RESTING_LIFT := -0.75
## The least width of the shoulders, as a share of the width of the picture,
## for a body to count as the player: in the pose log of a parent and a child,
## the players' shoulders were 130 to 180 of 640 pixels wide, while a figure
## in the background (25 to 30 pixels) moved the hook and placed parts.
const MIN_SHOULDER_SHARE := 0.08
## The dips, as shares of [constant BEND_RANGE] beyond the baseline and the
## slack: a short dip, a full dip, and back up.
const DIP_SHORT := 0.45
const DIP_FULL := 0.75
const DIP_RELEASE := 0.15
## How fast the baseline of the straight arms (the bend) follows the posture,
## in seconds: to straighter arms at once, to more bent ones slowly (and not at
## all during a dip).
const BASELINE_UP_SECONDS := 0.5
const BASELINE_DOWN_SECONDS := 4.0
## With the height control, the baseline follows more bent arms only near the
## top, and slowly, since the player holds low positions on purpose.
const HEIGHT_BASELINE_DOWN_SECONDS := 8.0
## With the height control, the baseline follows straighter arms over this
## time, so that a brief outlier does not lower the hook for long.
const HEIGHT_BASELINE_UP_SECONDS := 1.5
const HEIGHT_BASELINE_NEAR_TOP := 0.5
## The hook reaches the ground at this share of the dip's range already, so
## that the player need not do the full push-up every time.
const GROUND_DIP := 0.7
## How far the middle of the shoulders drops in the picture over the dip's
## range, in shoulder widths, for the guides of the push-up: 0.40 to 0.67 in
## the pose logs, nearly linear, and a little before the dip starts (the
## slack); 0.6 puts the bottom line best where the shoulders are when the hook
## reaches the ground, over the pose logs (test_pose_logs.gd checks it). The
## dip is the angle of the upper arms, so the shoulders and the elbows go down
## and out together; a line from the angle with the elbows held where they
## were lay far below the shoulders.
const SHOULDER_DROP := 0.6
## With the height control, the neutral lean is the middle of the player's
## reach: how far they lean to the left and to the right lately (in shoulder
## widths). A reach grows over [constant LEAN_REACH_RISE] seconds when the
## player leans beyond it, and else goes towards their posture (to
## [constant LEAN_REACH_MIN] beyond it) over [constant LEAN_REACH_REST] seconds
## while they stand upright (within the dead zone), and over
## [constant LEAN_REACH_SECONDS] while they lean. So the neutral lean follows
## the resting posture, which drifts, but neither a lean nor a push-up done
## while leaning is taken for the rest: the pose log of 2026-12-05 (night_room)
## showed both recentred until the hook barely moved to the left, while
## coming back upright sent it to the right at full speed.
const LEAN_REACH_MIN := 0.2
const LEAN_REACH_RISE := 1.0
const LEAN_REACH_REST := 10.0
const LEAN_REACH_SECONDS := 200.0

## The neutral lean, in shoulder widths: the shoulders right above the elbows
## at first; with the height control, the middle of the player's reach.
var neutral_lean := 0.0
var dead_zone := 0.15
var max_speed := 10.0
var sensitivity := 1.0
## The shoulders and an elbow count from this confidence on; the pose logs
## showed them well placed at 0.3 to 0.5, and 0.4 froze the hook needlessly.
var min_confidence := 0.3
var stale_seconds := 0.25
var lost_seconds := 0.5
var qualify_seconds := 0.2
var return_seconds := 0.15
var cooldown_seconds := 0.35
var neutral_seconds := 0.5
## How far a wrist must rise above its neutral height, in shoulder widths, to
## count as lifted, and how far back down it must come to count as returned.
var lift_threshold := 0.6
var release_threshold := 0.3
## Whether a lifted hand gives events (the catalogue); the build site plays
## with push-ups only and switches them off.
var hand_gestures := true
## Whether the height of the body sets the height of the hook (see
## [member height]): then the hook keeps moving sideways while the player is
## low.
var height_control := false
## How high the body is, smoothed: 1 with straight arms, 0 at the bottom of a
## push-up (one minus [member dip]).
var height := 1.0
## The 1€ filters of the lean and of the height: calm at rest, quick when the
## player moves.
var lean_filter := OneEuroFilter.new(0.8, 1.5)
var height_filter := OneEuroFilter.new(0.4, 0.8)

## The smoothed signal in [-1, 1]^2.
var smoothed := Vector2.ZERO
var tracking := "lost"
var needs_neutral := true
## The raw measures of the latest usable frame (see [PoseMeasure]), or {}.
var last_measures: Dictionary = {}
## How deep the player dips now, in [0, 1] of the range.
var dip := 0.0

var _last_time := -1.0
var _bad_since := -1.0
var _neutral_since := -1.0
var _hands := {"left": _new_hand(), "right": _new_hand()}
var _baseline := STRAIGHT_BEND
## The player's reach to the left and to the right (see
## [constant LEAN_REACH_MIN]).
var _reach_left := -LEAN_REACH_MIN
var _reach_right := LEAN_REACH_MIN
## "", "short" (deeper than a short dip) or "full" (placed) during a dip.
var _dip_phase := ""
var _both_lifted := false


static func _new_hand() -> Dictionary:
    return {"phase": "rest", "since": 0.0, "cooldown_until": -1.0}


## Require the neutral posture before the hook moves again (after selecting in
## the catalogue, or after the tracking was lost); with the height control, the
## hook follows the lean at once.
func rearm() -> void:
    # NOTE (mristin):
    # With the height control, the neutral lean follows the resting posture,
    # and may have drifted far by the time the player comes back: the pose log
    # of 2026-12-05 showed the hook stuck for 35 s after a lost tracking, since
    # the upright posture read as a lean outside the dead zone, and the
    # neutral lean does not follow a clear lean. The hook must rise again
    # before it acts anyway (build_site.gd), so coming back puts nothing down.
    needs_neutral = not height_control
    _neutral_since = -1.0
    # NOTE (mristin):
    # A hand still raised (e.g., pointing in the catalogue) must come down
    # before it can start a new gesture.
    for hand in _hands.values():
        hand["phase"] = "blocked"


func reset_gestures() -> void:
    _hands = {"left": _new_hand(), "right": _new_hand()}
    _both_lifted = false


## Process the latest frame in the given input state; return
## {"velocity": Vector2 (cells per second, y up), "events": Array[String]}.
## The events: "gesture_started", "gesture_cancelled", "confirm", "level",
## "open_catalogue", "catalogue_release" and "resume".
func update(frame: Dictionary, now: float, input_state: String) -> Dictionary:
    var events: Array[String] = []
    var output := {"velocity": Vector2.ZERO, "events": events}
    var dt := 1.0 / 30.0 if _last_time < 0.0 else clampf(now - _last_time, 0.0, 0.5)
    _last_time = now

    var fresh := not frame.is_empty() and now - float(frame["timestamp"]) <= stale_seconds
    var measures := {}
    if fresh and PoseMeasure.confident(frame, min_confidence):
        measures = PoseMeasure.measure(frame)
        if not measures.is_empty() and not _large_enough(measures):
            measures = {}
    last_measures = measures
    if measures.is_empty():
        _lose(now, events)
        return output

    _bad_since = -1.0
    tracking = "ok"
    var lean := clampf((float(measures["h"]) - neutral_lean) / LEAN_RANGE, -1.0, 1.0)
    smoothed = Vector2(lean_filter.filter(lean, now), 0.0)
    if height_control:
        _follow_reach(float(measures["h"]), dt)

    # NOTE (mristin):
    # Raising or lowering the torso moves both wrists relative to the shoulders
    # alike, so a lift counts relative to the other hand. Both hands raised
    # together count as both lifted, which does nothing.
    var raw_left := float(measures["lift_left"]) - RESTING_LIFT
    var raw_right := float(measures["lift_right"]) - RESTING_LIFT
    var lifts := {"left": raw_left - raw_right, "right": raw_right - raw_left}
    var both_up := minf(raw_left, raw_right) >= lift_threshold
    var hand_events: Array[String] = events
    if not hand_gestures:
        hand_events = []
    _update_hands(lifts, both_up, now, input_state, hand_events)
    # NOTE (mristin):
    # While a hand is lifted, the body moves, too: no dip counts then.
    # NOTE (mristin):
    # Without the hand gestures, a lean lifts one elbow over the other, and
    # it must neither stop the hook nor the dips (the pose logs).
    var lifting: bool = both_up or _hands["left"]["phase"] in ["rising", "qualified", "returning"]
    lifting = lifting or _hands["right"]["phase"] in ["rising", "qualified", "returning"]
    lifting = lifting and hand_gestures
    var bend := float(measures["bend"])
    if not is_nan(bend):
        _update_dip(bend, dt, input_state, [] as Array[String] if lifting else events)
    height = clampf(height_filter.filter(1.0 - minf(dip / GROUND_DIP, 1.0), now), 0.0, 1.0)

    var resting: bool = (
        not hand_gestures
        or (
            _hands["left"]["phase"] in ["rest", "blocked"]
            and _hands["right"]["phase"] in ["rest", "blocked"]
            and float(lifts["left"]) < release_threshold
            and float(lifts["right"]) < release_threshold
        )
    )
    var neutral: bool = resting and absf(smoothed.x) < dead_zone and _dip_phase == ""
    if neutral:
        if _neutral_since < 0.0:
            _neutral_since = now
        if needs_neutral and now - _neutral_since >= neutral_seconds:
            needs_neutral = false
    else:
        _neutral_since = -1.0

    var still := _dip_phase != "" and not height_control
    if input_state == InputDispatcher.BUILD and resting and not needs_neutral and not still:
        output["velocity"] = Vector2(_curve(smoothed.x), 0.0) * max_speed * sensitivity
    return output


## Follow the player's reach with the lean [param h], and put the neutral lean
## in its middle.
func _follow_reach(h: float, dt: float) -> void:
    var rise := minf(1.0, dt / LEAN_REACH_RISE)
    var seconds := LEAN_REACH_REST if absf(smoothed.x) < dead_zone else LEAN_REACH_SECONDS
    var shrink := minf(1.0, dt / seconds)
    if h > _reach_right:
        _reach_right += (h - _reach_right) * rise
    else:
        _reach_right += (h + LEAN_REACH_MIN - _reach_right) * shrink
    if h < _reach_left:
        _reach_left += (h - _reach_left) * rise
    else:
        _reach_left += (h - LEAN_REACH_MIN - _reach_left) * shrink
    neutral_lean = (_reach_left + _reach_right) / 2.0


## Follow the baseline of the straight arms and recognize the dips, from the
## bend of the arms in degrees.
func _update_dip(bend: float, dt: float, input_state: String, events: Array[String]) -> void:
    if bend < _baseline:
        var up := HEIGHT_BASELINE_UP_SECONDS if height_control else BASELINE_UP_SECONDS
        _baseline += (bend - _baseline) * minf(1.0, dt / up)
    elif height_control:
        var near_top := (bend - _baseline - BEND_SLACK) / BEND_RANGE < HEIGHT_BASELINE_NEAR_TOP
        if near_top:
            _baseline += (bend - _baseline) * minf(1.0, dt / HEIGHT_BASELINE_DOWN_SECONDS)
    elif _dip_phase == "":
        # NOTE (mristin):
        # The arms may relax a little while playing; the baseline follows
        # slowly, so that a quick dip still counts.
        _baseline += (bend - _baseline) * minf(1.0, dt / BASELINE_DOWN_SECONDS)
    dip = clampf((bend - _baseline - BEND_SLACK) / BEND_RANGE, 0.0, 1.0)
    match _dip_phase:
        "":
            if dip >= DIP_SHORT:
                _dip_phase = "short"
        "short":
            if dip >= DIP_FULL:
                _dip_phase = "full"
                if input_state == InputDispatcher.BUILD:
                    events.append("confirm")
                elif input_state == InputDispatcher.PAUSED and not needs_neutral:
                    events.append("resume")
                elif input_state == InputDispatcher.COMPLETE:
                    events.append("resume")
            elif dip < DIP_RELEASE:
                _dip_phase = ""
                if input_state == InputDispatcher.BUILD:
                    events.append("level")
        "full":
            if dip < DIP_RELEASE:
                _dip_phase = ""


## Whether the player has held the neutral posture for a while.
## The phase of each hand's gesture ("rest", "rising", "qualified",
## "returning" or "blocked"), for the pose log.
func hand_phases() -> Dictionary:
    return {"left": _hands["left"]["phase"], "right": _hands["right"]["phase"]}


func neutral_held(now: float, seconds: float) -> bool:
    return _neutral_since >= 0.0 and now - _neutral_since >= seconds


func _curve(value: float) -> float:
    var magnitude := maxf(0.0, (absf(value) - dead_zone) / (1.0 - dead_zone))
    return signf(value) * pow(magnitude, 1.5)


func _lose(now: float, events: Array[String]) -> void:
    if _bad_since < 0.0:
        _bad_since = now
    tracking = "lost" if now - _bad_since >= lost_seconds else "frozen"
    smoothed = Vector2.ZERO
    lean_filter.reset()
    var pending := false
    for hand in _hands.values():
        pending = pending or hand["phase"] in ["rising", "qualified", "returning"]
    if pending and hand_gestures:
        events.append("gesture_cancelled")
    reset_gestures()
    # NOTE (mristin):
    # With the height control, a frame or two without the player (a freeze)
    # does not block the hands again: a lost tracking pauses anyway.
    if not height_control or tracking == "lost":
        rearm()


func _update_hands(
    lifts: Dictionary, both_up: bool, now: float, input_state: String, events: Array[String]
) -> void:
    if both_up:
        if not _both_lifted:
            events.append("gesture_cancelled")
        _both_lifted = true
        reset_gestures()
        _both_lifted = true
        return
    if _both_lifted:
        if absf(float(lifts["left"])) < release_threshold:
            _both_lifted = false
        return
    for side in ["left", "right"]:
        var event := _update_hand(side, float(lifts[side]), now, input_state, events)
        if event != "":
            events.append(event)


func _update_hand(
    side: String, lift: float, now: float, input_state: String, events: Array[String]
) -> String:
    var hand: Dictionary = _hands[side]
    var other: Dictionary = _hands["right" if side == "left" else "left"]
    match hand["phase"]:
        "blocked":
            if lift < release_threshold:
                hand["phase"] = "rest"
        "rest":
            if lift >= lift_threshold and now >= float(hand["cooldown_until"]):
                if other["phase"] != "rest":
                    return ""
                hand["phase"] = "rising"
                hand["since"] = now
                events.append("gesture_started")
        "rising":
            if lift < release_threshold:
                hand["phase"] = "rest"
                return "gesture_cancelled"
            if now - float(hand["since"]) >= qualify_seconds:
                hand["phase"] = "qualified"
        "qualified":
            if lift < release_threshold:
                hand["phase"] = "returning"
                hand["since"] = now
        "returning":
            if lift >= lift_threshold:
                hand["phase"] = "qualified"
            elif now - float(hand["since"]) >= return_seconds:
                hand["phase"] = "rest"
                hand["cooldown_until"] = now + cooldown_seconds
                return _event_for(input_state)
    return ""


func _event_for(input_state: String) -> String:
    match input_state:
        InputDispatcher.CATALOGUE:
            return "catalogue_release"
        InputDispatcher.PAUSED:
            return "gesture_cancelled"
        _:
            return "open_catalogue"


## Whether the body is large enough to be the player (see
## [constant MIN_SHOULDER_SHARE]).
static func _large_enough(measures: Dictionary) -> bool:
    var size: Vector2 = measures["size"]
    return float(measures["unit"]) >= MIN_SHOULDER_SHARE * size.x


## The guides of the camera picture, as the player sees them (mirrored like
## the picture, normalized to [0, 1]): "shoulders", the middle of the
## shoulders now, and "left" and "right", where to lean it to steer the hook
## to the left or to the right at full speed (with the elbows where they are,
## [constant LEAN_RANGE] from the neutral lean), and "top" and "bottom", how
## high it must go up or down from here for the hook to be at the top or on
## the ground (see [constant SHOULDER_DROP]). Empty without measures.
func guides() -> Dictionary:
    var m := last_measures
    if m.is_empty() or not m.has("size"):
        return {}
    var size: Vector2 = m["size"]
    var shoulders: Vector2 = m["shoulders"]
    var elbows: Vector2 = m["elbows"]
    var unit := float(m["unit"])
    var result := {
        "shoulders": Vector2(shoulders.x / size.x, shoulders.y / size.y),
        "left": (elbows.x + (neutral_lean - LEAN_RANGE) * unit) / size.x,
        "right": (elbows.x + (neutral_lean + LEAN_RANGE) * unit) / size.x,
    }
    # NOTE (mristin):
    # How much further to go from here: the shoulders drop about
    # SHOULDER_DROP shoulder widths over the dip's range.
    var drop := SHOULDER_DROP * unit
    result["top"] = (shoulders.y - dip * drop) / size.y
    result["bottom"] = (shoulders.y + maxf(GROUND_DIP - dip, 0.0) * drop) / size.y
    return result
