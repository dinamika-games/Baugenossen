# 2026-12-05: painting_hut with many losses of the tracking

A pose log (`--log-pose`, see CONTRIBUTING.md, "The pose log") of one player
in the push-up position on 2026-12-05: the three screens of `painting_hut`
(210 to 734 s; the first two short, the third about 7.5 minutes, solved),
played right after the fix of the hook stuck after a lost tracking.
`pose.log.gz` (gzipped, in Git LFS) holds only the lines starting with
`POSE `: the key points with their confidence, the measures and what the
controls made of them; no pictures.

The controls of the time (commit af57cd7): the height control, no neutral
posture asked for after a lost tracking, the neutral lean following the
resting posture over 8 s while the lean stayed below 0.45 of the full lean.

What is in it:

* The first two screens (55 s and 14 s): the player is often out of the
  picture (lost 17 s and 6 s), and comes back again and again, sometimes
  leaning.
* The third screen: 45 push-ups, 10 s lost in all, and figures in the
  background now and then.

It guards against regressions: with the controls of commit 780ecca, the hook
stood still for 1.9 s after a lost tracking while the player leaned; with
those of af57cd7, a lost tracking reported cancelled gestures, also for a
figure in the background. `expected.json` holds what
`tests/godot/test_pose_logs.gd` checks on it.
