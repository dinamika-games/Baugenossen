# 2026-12-01: an adult and a child

A pose log (`--log-pose`, see CONTRIBUTING.md, "The pose log") of a parent and
their son playing at home on the evening of 2026-12-01: the tutorial
(`place_to_sit`, 75 s, solved) and the first house (`first_home`, about 11
minutes, not solved). `pose.log.gz` (gzipped, in Git LFS) holds only the
lines starting with `POSE `: the key points with
their confidence, the measures and what the controls made of them; no
pictures.

The controls of the time (commit 877d32e): no calibration, the dip from how far
the upper arms splay out.

What is in it:

* 0 to 482 s of the house, and the whole tutorial: a player in the push-up
  position, shoulders 130 to 260 pixels wide (of 640), tracked nearly all the
  time; 42 push-ups which bring the hook to the ground.
* 482 to 542 s of the house: a smaller player at another place (shoulders
  about 133 pixels), probably the child; few push-ups.
* From 542 s on: the vision followed small, upright, nearly motionless figures
  in the background (shoulders 25 to 30 pixels, still within half a pixel for
  20 s), which moved the hook and placed parts; the players were not seen.

`expected.json` holds what `tests/godot/test_pose_logs.gd` checks on it.
