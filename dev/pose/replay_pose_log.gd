extends SceneTree
## Replay a pose log (--log-pose) through the body controls of the game, as if
## the logged player played again: the measures, the smoothed signal, the hook velocity and the gestures, one line per logged
## frame. Use it to tune the controls on real movements without a camera.
##
## $GODOT --headless --path . --script dev/pose/replay_pose_log.gd -- <log> [--every=5]

func _initialize() -> void:
    var args := OS.get_cmdline_user_args()
    if args.is_empty():
        print("Usage: -- <log> [--every=N]")
        quit(1)
        return
    var every := 5
    for arg in args:
        if arg.begins_with("--every="):
            every = int(arg.trim_prefix("--every="))
    var controller := PoseController.new()
    controller.height_control = true
    controller.hand_gestures = false
    controller.needs_neutral = false
    var line_number := 0
    var printed := 0
    var hook := Vector2.ZERO
    var last_t := -1.0
    for record in PoseLog.records(FileAccess.get_file_as_string(args[0])):
        if record.get("kind") != "sample" or not record.has("kp"):
            continue
        line_number += 1
        var frame := PoseLog.frame_of(record)
        var now := float(record["t"])
        var events: Array = []
        var output := controller.update(frame, now, InputDispatcher.BUILD)
        var velocity: Vector2 = output["velocity"]
        events.append_array(output["events"])
        if last_t >= 0.0:
            hook += velocity * (now - last_t)
        last_t = now
        if line_number % every == 0 or not events.is_empty():
            printed += 1
            var m := PoseMeasure.measure(frame) if PoseMeasure.confident(frame, 0.3) else {}
            print(
                (
                    "t=%7.2f h=%+.2f bend=%5.1f s=(%+.2f, height %.2f) vel=(%+5.1f, %+5.1f) hook=(%+6.1f, %+6.1f) %s %s"
                    % [
                        now,
                        float(m.get("h", NAN)),
                        float(m.get("bend", NAN)),
                        controller.smoothed.x,
                        controller.height,
                        velocity.x,
                        velocity.y,
                        hook.x,
                        hook.y,
                        controller.tracking,
                        " ".join(events)
                    ]
                )
            )
    print("%d frames replayed." % line_number)
    quit(0)

