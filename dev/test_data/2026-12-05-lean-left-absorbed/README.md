# 2026-12-05: a lean to the left recentred

A pose log (`--log-pose`, see CONTRIBUTING.md, "The pose log") of one player
in the push-up position on 2026-12-05: the whole screen of `night_room`
(734 to 1007 s, about 4.5 minutes, not solved). `pose.log.gz` (gzipped, in Git
LFS) holds only the lines starting with `POSE `: the key points with their
confidence, the measures and what the controls made of them; no pictures.

The controls of the time (commit af57cd7): the height control, the neutral
lean following the resting posture over 8 s while the lean stayed below 0.45
of the full lean; no neutral posture asked for after a lost tracking.

What is in it:

* A player whose upright posture leans a little to the left (`h` about -0.05
  to -0.1 at the push-ups), leaning to the right up to 0.2 and to the left
  only to about -0.35.
* 970 to 1007 s (the end): the player leans gently to the left (a signal of
  -0.2 to -0.4) again and again; the neutral lean follows it from -0.14 to
  -0.21, so that the lean to the left moves the hook at 0 to 1.5 cells a
  second only, while coming back upright already sends it to the right at
  full speed. The player felt the hook not going to the left.
* Figures in the background now and then (26 frames).

`expected.json` holds what `tests/godot/test_pose_logs.gd` checks on it: among
others, that the leans to the left from 985 s on (beyond -0.18) move the hook at
3 cells a second at least (0.2 with the controls of the time, 0.9 with the
neutral lean learned during the push-ups, which were done while leaning).
