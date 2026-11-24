# 2026-12-05: the hook stuck after a loss of the tracking

A pose log (`--log-pose`, see CONTRIBUTING.md, "The pose log") of one player
in the push-up position on 2026-12-05: the whole screen of `wind_wall`
(518 to 894 s, about 6 minutes, not solved). `pose.log.gz` (gzipped, in Git
LFS) holds only the lines starting with `POSE `: the key points with their
confidence, the measures and what the controls made of them; no pictures.

The controls of the time (commit 780ecca): the height control, the neutral
lean following the resting posture, the neutral posture required after a loss
of the tracking (`PoseController.rearm`).

What is in it:

* 518 to 770 s: the player leans mostly to the left; the neutral lean follows
  the lean down to about -0.22 (in shoulder widths).
* 770 to 790 s: the tracking is lost; afterwards the hook waits for the neutral
  posture for about 7 s while the player leans.
* 859 to 894 s (the end): the tracking is lost twice, and the hook never moves
  again although the player leans to the left and to the right many times. The
  neutral lean stays at about -0.13, so that the player's upright posture
  (`h` about 0) reads as a lean of +0.6, outside the dead zone: the neutral
  posture is never reached, and the neutral lean no longer adapts beyond a
  lean of `LEAN_ADAPT_LIMIT`. The player gave up.

`expected.json` holds what `tests/godot/test_pose_logs.gd` checks on it; the
test does not yet replay the rearming, so it does not show the bug.
