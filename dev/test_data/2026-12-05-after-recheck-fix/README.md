# 2026-12-05: the same laptop after the recheck went to the background

A pose log (`--log-pose`, see CONTRIBUTING.md, "The pose log") of the same
player on the same laptop as `2026-12-05-recheck-freezes` (its built-in camera,
640 × 480, an Intel HD Graphics 520), right after the fix: the screen of
`little_kitchen` (about 72 s from 19:07:39, not solved). `pose.log.gz`
(gzipped, in Git LFS) holds only the lines starting with `POSE `: the key
points with their confidence, the measures and what the controls made of
them; no pictures.

The controls of the time (commit 9bc261f): the height control, the push-up
lines across the camera inset (the shoulders dropping 0.6 shoulder widths
over the dip's range), the recheck of RTMO in the background.

What is in it:

* 9 push-ups which bring the hook to the ground (the bend of the arms up to
  75 degrees), and leans to both sides (`h` from -0.35 to 0.29).
* No stale frame and no freeze in 72.5 s (`dev/pose/analyze_pose_log.py`),
  against 94 stale frames and 7.8 s frozen before the fix.
* A player whose shoulders go further down than the bottom line shows: by
  about 0.26 shoulder widths when the dip reaches the ground (the median of
  the push-ups), near the limit of `tests/godot/test_pose_logs.gd` (0.3).
