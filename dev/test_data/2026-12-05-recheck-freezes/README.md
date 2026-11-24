# 2026-12-05: the tracking froze once a second

A pose log (`--log-pose`, see CONTRIBUTING.md, "The pose log") of one player
in the push-up position on 2026-12-05, on a laptop with its built-in camera
(640 × 480) and an Intel HD Graphics 520: the screen of `little_kitchen`
(10.9 to 61.1 s, about 50 s, not solved). `pose.log.gz` (gzipped, in Git LFS)
holds only the lines starting with `POSE `: the key points with their
confidence, the measures and what the controls made of them; no pictures.

The controls of the time (commit cd89d73, with the push-up lines across the
camera inset): the height control, the neutral lean following the resting
posture.

What is in it:

* 6 push-ups which bring the hook to the ground, deeper than in the other
  logs (the bend of the arms up to 78 degrees), and leans to both sides
  (`h` from -0.34 to 0.30).
* The tracking froze about once a second (94 stale frames, 7.8 s frozen in
  all, once lost for 0.3 s): RTMO, which looks for a closer person once a
  second, ran on the pose thread and held up RTMPose-t for longer than the
  controls wait for a frame (0.25 s). `PoseFollower` now runs that recheck in
  the background (`BackgroundSearch`).

The replay (`tests/godot/test_pose_logs.gd`) feeds the frames with the times
they were logged at, so it can not show the freezes, which came from the
vision before the log: compare `dev/pose/analyze_pose_log.py` on this log
(`stale (> 0.25 s): 94`, `frozen 7.8 s`) with a new log of the same laptop.
