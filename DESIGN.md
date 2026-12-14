# Baugenossen — A City Built Together

**Game design and implementation specification, v0.2**  
**Audience:** Claude Code and human contributors  
**Language:** English (including source identifiers, content and documentation)  
**Target:** Godot 4.x, GDScript, desktop, open-source project

## 0. Instructions for the implementation agent

Read this entire document before implementing. Inspect the existing repository, project settings, dependencies and available pose-tracking code before changing anything. Preserve established conventions and working integrations. If starting from an empty repository, use the architecture below. Implement milestones in order, keeping the project playable and tests passing after each milestone. Do not silently invent additional game systems. Keep this document the single description of the game: when the design changes, change it here, and record the open questions in section 13. Use placeholder vector/rectangle art until the core mechanics work. Do not require a webcam for the tests: they drive a synthetic body. Do not claim tests passed unless actually run. The numbers in this specification are initial balancing defaults, not empirically validated values.

## 1. Vision and non-negotiable requirements

Baugenossen is a nonviolent, motion-controlled 2D construction puzzle game, played with push-ups. **Every level is a puzzle:** the level gives the parts, which wait in a yard on the left, and a few relations which must hold (e.g., two beds in a closed room which one can reach); the player takes the parts with a crane, puts them wherever they want on the site, seen from the side, and lifts them again to put them elsewhere, until the relations hold. Every level has many solutions: the conditions are relations, never a blueprint, and the level gives more parts than one solution needs. There is no character sheet and no RPG: the only thing which builds up besides the city is the residents' gratitude and the player's journeyman's book (section 4). The player works for a housing cooperative. Future residents and community members request useful things: houses, parks, bridges, schools, workshops, gardens and public spaces. The player designs and constructs them, rather than buying a predefined building. Residents have secure ownership or collective control through the cooperative; buildings are never speculative assets, sold for profit or used to extract rent in the game.

Design source: [Dinamika Games Manifesto](https://github.com/dinamika-games), consulted 2026-11-24. Apply its emphasis on movement, cooperation, nonviolent challenges, open-ended rules and sessions that are easy to stop. No ads, loot boxes, streak pressure, leaderboards, competitive scoring or monetization. No combat. No city management simulation (taxes, zoning, rent, traffic, elections, stock market). The city grows through completed projects, not passive economic optimization.

### Core loop

1. Accept a construction request from named residents.
2. Inspect the site and the checklist (the needs and the optional wishes).
3. Move the crane's hook by leaning, and raise and lower it with the body: straight arms hold it high, the deeper the push-up, the lower the hook.
4. Lower the empty hook onto a part in the yard to grab it; carry it over the site and lower it until it sits on something: it is put there.
5. Repeat; lower the empty hook onto a placed part to lift it up again, and put it down elsewhere or give it back to the yard; inspect live objective feedback.
6. The level is solved as soon as its conditions hold: the residents move in at once and give the player their thank-you note and the gifts of this level, each on a card (section 4.1), with one button, **Hurrah!** (or a push-up, after 1.5 s), which goes straight on to the next level; after 15 s (counted down under the button), the next level starts by itself. There is no hand-over step (a bell for it, right of the site, was hidden under the checklist) and no results screen.
7. Escape twice quits at any point (the first press dims the screen and shows a dialogue: press Escape again to quit), and saves the level being played. A solved level is never changed again: the map offers to play it again, from an empty site.

Every mission specifies a problem, not a blueprint. No image matching or scoring against a canonical layout. At least two meaningfully different valid designs should be possible for each ordinary mission. Tutorials may suggest one design but should not require it unless teaching a single action.

## 2. Presentation and construction model

### 2.1 World

Use a true 2D orthographic side elevation/cutaway, not isometric or 3D. Interior rooms and inhabitants are visible like a dollhouse. X increases rightwards, grid Y increases upwards; rendering converts Y to Godot's downward screen coordinates. Each grid cell is initially 32 px, representing roughly half a metre; a standard storey is 6 cells high. MVP site is 40×24 cells above a flat ground row at y=0. Coordinates outside the grid are invalid. Camera pan and zoom must not affect saved geometry. Future sites support terrain, underground and water via explicit cell properties, not a new coordinate system.

Show crane mast, horizontal trolley, cable and hook. The hook moves sideways and up and down; the carried part hangs under it, and a ghost shows where it would land. The crane is a visual representation of input, not a physical simulation: no swinging load, inertia, collisions while transporting or punishment for dropping a block. Default crane reach covers the whole site; nothing the player earns changes the reach, the speed or the touch of the crane (the residents' gifts only dress it, section 4).

### 2.2 Grid layers and components

Distinguish occupancy from boundaries. Use cell-centred volumes for furniture and obstacles, horizontal edges for floors/ceilings, vertical edges for walls and doors, and a separate background layer for back walls and windows. Use integer grid coordinates for authoritative state. An edge is canonical: H(x,y) separates (x,y-1) and (x,y); V(x,y) separates (x-1,y) and (x,y). A segment spanning N cells occupies N consecutive edges. Ground is an implicit support surface H(x,0). Floor at y=k supports objects whose bottom is y=k. No two parts may occupy the same exclusive slot; different layers can coexist. A window in the background does not block movement. A door occupies vertical boundary slots, is weather-sealing when closed and traversable when opened. Stairs occupy reserved cells and add a traversal link between landings. Roofs use horizontal or stepped boundary segments in MVP; curved geometry later.

Component definition fields: stable `id`, `name`, `description` (English, translated when shown), `category_id`, `layer`, `footprint`, `edge_offsets`, `blocked_cells`, `support_points`, `interaction_offsets`, `tags`, `mass`, `material_id`, `requirements` (skill/attribute/perk), `visual_id`, `allowed_transforms`. Instance: unique ID, definition ID, anchor (x,y), transform, optional colour variant. Do not serialize translated names or scene node pointers. All coordinates derived from definitions. Horizontal mirroring only for asymmetric furniture in MVP; no arbitrary rotation. Keep definitions data-driven.

### 2.3 Initial catalogue

All listed pieces are available from the start (a mission may offer only some of them). Dimensions in cells/edge units; weights are abstract units.

| ID | Slot / size | Mass | Tags / effect |
|---|---|---:|---|
| floor_wood | H × 2 | 2 | floor, walkable, weather_seal |
| wall_wood | V × 6 | 3 | wall, structural, weather_seal |
| wall_short | V × 2 | 1 | wall, structural, weather_seal |
| roof_flat | H × 2 | 2 | roof, weather_seal |
| door_wood | V × 4 | 2 | door, weather_seal, traversable |
| back_wall | background 2×6 | 1 | enclosure_visual |
| window_basic | window 2×2 | 1 | daylight; over the back wall |
| stairs_basic | volume 6×6 | 3 | traversal, two landing anchors |
| bed_single | volume 3×2 | 1 | sleep_capacity:1 |
| table_basic | volume 2×1 (the tabletop at its top, so that a lamp stands on it) | 1 | table |
| chair_basic | volume 1×2 | 1 | seat_capacity:1 |
| sink_basic | volume 2×2 | 1 | hygiene |
| washbasin | volume 2×2 | 1 | hygiene (the washroom's; the kitchen's is sink_basic) |
| toilet_basic | volume 1×2 | 1 | toilet |
| stove_basic | volume 2×2 | 1 | cooking |
| lamp_basic | decor 1×1 | 1 | lighting, on_table (a table lamp, indoors; it may stand on a table) |
| lamp_street | decor 1×4 | 1 | lighting (on a tall post, outdoors: the lunch and the garden) |
| bench_basic | volume 3×2 | 1 | seat_capacity:2 |
| flower_bed | decor 2×1 | 1 | planted_area |
| tree_small | decor 3×5 | 1 | tree, shade |
| grass_patch | surface decor 2×1 | 1 | green_area |
| ladder_basic | traversal 1×6 | 1 | vertical_access |
| beam_wood | structural volume 4×1 | 3 | support |

Windows live in their own slot (`window`) over the back wall and conflict only with other windows: a 2×2 window can not replace a part of a 2×6 back wall without a filler part. Removing a window shows the back wall again. In MVP furnishings use reserved footprint for placement; walking collision uses `blocked_cells` separately so tables, chairs and beds can be approached. Decorative overlays must never accidentally block navigation; in the MVP no furniture blocks walking either (people walk past tables and beds in the cutaway and use them from their bottom row), only beams. A door is 4 cells high; a wall with a door is a door plus a short wall of 2 above it. An edge may not cut through a volume (a wall through a bed, a floor through stairs), nor a volume be placed around an existing edge. Stairs are 6×6 cells; their landings are the bottom-left cell and the cell one storey up above their last column (mirrored: the other way round); ladders link their foot to the cell one storey up. Roof, floor and walls may be assembled from multiple segments. Advanced parts come as the residents' gifts (section 4): stone walls (Karim), steel beams (Noor), the large tree (Leo), large windows (Tomás) and the sofa for three (Amina); each uses mechanics which exist. Each part is drawn by its painted sprite per `visual_id` (`assets/parts/`), stretched onto its footprint; the back walls and the trees have several painted colour variants (the instance's colour variant picks one). A part without a sprite falls back to a placeholder vector drawing.

### 2.4 Placement and editing

**The yard** (`PartSupply`): the level's parts wait on the ground in a yard left of the site, one card for each kind, as large as the part (a tree has a tall card, a floor a flat one), with how many are left (×n; greyed when none). The level gives the parts as `parts` in `data/missions.json` (part ID → count): at least the parts of its sample solutions (both designs of the home), and some more, so that many solutions work (a test checks it). Nothing comes at random and nothing leaves: a part given back (lowered onto the yard) is there again, so no part is ever lost. A part lifted from the site of an older game which the level does not give gets a new place at the end of the yard.

**The hook** (as in a tower crane, the hook only touches): its height follows the body (see section 3.3), but it never goes below what is under it. When the player brings it down onto what is under it (within 0.3 cells), it acts once, and acts again only after rising 1.5 cells (at most to the top of its way: a wall lifted from its tall card in the yard could never be put down): the empty hook grabs a part of the yard, or lifts the top part of the column under it up again (to put it elsewhere; a wall or a door counts only while the hook is within a quarter cell of its line, else the hook takes what stands in the cell: a chair right next to a wall could not be lifted, since the wall was higher); the hook with a part puts it down where it lands, or gives it back when lowered onto the yard;. A part lifted from the site can always be put down again, also one which the mission does not offer (the fourth pose log: a stove of an older game could not be put down). There is no other tool: no review screen, no separate remove, move, undo, mirror or colour.

Where a carried part lands: in the column under the hook, from the top down, the first height where it can stand (furniture on a floor, a wall on a support...), or it stops on a part in its way. Back walls and windows need no support; they fall until they stand on the ground, a floor or a part, and a window keeps a sill of one cell. A floor or a roof may lie on the ground, so that the player can put it aside while building (it then rests on the ground everywhere). **A door keeps its doorway free**: nothing which stands in the cells (furniture, plants, stairs) may stand in the cell on either side of a door along its height, and a door is not put next to such a part ("Keep the doorway free"); a player put a chair right next to the door, where it looked as if it stood in the door. The hook can go down only to that height, and the block is put there when the hook reaches it.

### 2.5 Simplified structural rules

Not an engineering simulator. For MVP validate all new non-background parts have a support chain to terrain or existing anchored structural parts; furniture rests on floor/ground (and carries nothing, except that a supported table carries a part tagged `on_table`, the table lamp, on its top, which is then usable when the table is: a player could not put the lamp on the table), walls rest on support at their base, floors/roofs attach to supporting walls or beams, or lie on the ground (allow basic overhang of 2 cells): a contiguous run of floor or roof edges at one height is anchored where it rests on top of a supported wall or on a beam; the edges between the outermost anchors are supported (no span limit in the MVP), and up to 2 cells beyond them, measured from the wall or the end of the beam (a floor across a wall's top does not reach farther). Farther edges are connected but overhanging: the player may build a span from one side (placing is allowed, with a warning), but nothing can stand on them and the submission is blocked until the span is closed. Stairs need both landings before mission submission; allow placement with lower support while building. Recompute support graph after any edit; do not auto-collapse anything or injure residents. Removing a supporting part may leave a warning and an unsupported design; submission is blocked until fixed. A cycle of floating elements is not support. Later add material-specific spans (wood 6, stone 8, steel 12 cells as game abstractions) and load checks. Explain every invalid result to the player.

## 3. Body controls and input architecture

### 3.1 Unified semantic actions

All inputs emit the same normalized commands, regardless of backend: `move_hook(Vector2)`, `confirm`, `cancel`, `pause`, `resume` (the dispatcher keeps a few older commands, e.g., `open_catalogue`, for its tests). Do not couple game rules to pose estimation.

**The player plays with push-ups only: leaning moves the hook sideways, the height of the body is the height of the hook.** The hands stay on the floor while building. **There is no helper:** the keyboard only pauses, and the mouse does nothing on the build site. Without a camera, the build site says so.

| Action | Body | Keyboard |
|---|---|---|
| Hook horizontal velocity | Lean the torso left/right over the arms | — |
| Hook height | The height of the body: straight arms = top, the bottom of a push-up = the ground | — |
| Grab a part / lift it up / put it down / give it back | Lower the hook onto it (the yard, a part, the landing, the yard) | — |
| Pause | Tracking lost (e.g., getting up) | P / Escape |
| Resume | A push-up after holding the posture | P / Escape |
| Menus | The hand cursor (section 7) | — (the mouse works) |
| Music / sound effects | — | M / S |
| Quit | — | Escape twice within 2 s |

Control mapping is a proposed implementation choice, subject to testing. Never require lifting a hand in the push-up position. Never infer body weight or true force from camera images; use visual proxies. The player plays in the push-up position: a supported plank, or, easier, on the knees with the hands on the floor; never standing or seated. Do not make real physical strength, speed or endurance affect the game. No mandatory hold durations, timed punishments or exercise streaks.

### 3.2 Pose provider

Interface `PoseProvider`: `start()`, `stop()`, `latest_frame()`; frame includes monotonic timestamp, image dimensions, keypoints with confidence (shoulders, elbows, wrists, hips at minimum), mirror flag. The vision runs locally in C# through ONNX Runtime on background threads: RTMO-t finds the person, RTMPose-t (17 COCO key points) follows them, and RTMO-t looks again once a second, in the background (on the pose thread, it held up RTMPose-t on a slow laptop for longer than the controls wait, and the hook froze once a second: the pose log of 2026-12-05 in `dev/test_data`, recheck-freezes): a person whose shoulders are more than 1.5 times as wide takes over (RTMPose-t would otherwise follow a small figure in the background for ever: the pose log of a parent and a child showed it stuck there for minutes while they played in front); the hand detector YOLOX-Body-Head-Hand finds the raised hands for the hand cursor of the menus (it runs only while a screen shows the cursor). Never fabricate tracking results. The camera starts with the game (not in headless runs; `--no-camera` forbids it); its pictures stay in memory and are never saved, recorded or sent. Handle a missing camera, permission or model gracefully. A synthetic provider (a made-up body) drives the tests.

**The pose log.** With `-- --log-pose[=<lines a second>]`, the build site logs the pose and what the controls make of it as JSON lines (the key points with their confidence, the measures, the smoothed signal, the hook velocity, the dip, the neutral lean, the gesture phases, the input state and the events; numbers only, never pictures). `dev/pose/analyze_pose_log.py` summarizes a log (tracking losses, low-confidence joints, gestures started vs. completed, hook movement while a gesture is pending, key point jumps) and writes a CSV. We log instead of recording frames, which are too heavy for the disk; the log finds most bugs.

### 3.3 Signals, without calibration

Camera angle is empirical: the camera in front of the player, a bit to the side, seeing the shoulders and the elbows. The camera does not see the hands on the floor (they are at the bottom edge of the picture or below it, in every pose log so far), so the controls rest on the shoulders and the elbows only. **There is no calibration:** every signal means the same for every player, so the hook follows the body at once, wherever the player is in the picture and however far from the camera (a calibration screen, then a calibration by holding still for 2 s, kept the players waiting: the hook did not move for most of a level, and it calibrated anew whenever the hands moved).

- **Lean** = the shoulder midpoint relative to the elbow midpoint, horizontally, in shoulder widths, sign adjusted for mirroring: 0 with the shoulders right above the elbows, the full speed of the hook at ±0.25 (about ±0.25 when leaning, in the logs).
- **Dip** = how far the upper arms splay out from hanging straight down, in degrees, from both arms together: the angle of the mean upper arm, from how much wider the elbows are than the shoulders (half of it on each side) and how far below the shoulders they are. Going down in a push-up, the elbows go out and up: 8 to 23 degrees at rest, about 60 at the bottom of a push-up (the sixth pose log). Both arms together, so that a lean (the shoulders moving sideways over the elbows) does not change it, nor the distance to the camera; it needs both elbows (confidence 0.2), else the dip stays as it was. (The first versions measured how far the lower elbow was below the shoulders, which needed a calibration; then the angle at the elbows, which needs the wrists, which the camera does not see.) The dip is measured against a baseline of the straight arms, from 15 degrees on, which follows the player's posture (to straighter arms over 1.5 s; to more bent ones over 8 s, and only in the upper half), since the arms may relax while playing. The first 6 degrees beyond the baseline still count as straight (the arms wobble at rest). **The height of the hook** is one minus the dip, over a range of 30 degrees beyond that, and the hook reaches the ground at 0.7 of that range already, so that the player need not do the full push-up every time; a 1€ filter smooths it (cutoff 0.4 Hz, beta 0.8), and the hook follows only a change of more than 0.8 cells (a dead band, except at the top and the ground), so that it stands still while the player holds still (the fourth pose log: too wobbly): straight arms put the hook at the top of the site (one cell above it), the bottom of a push-up on the ground; it follows at most 30 cells a second. The hook keeps moving sideways while the player is low. A full dip (0.75 of the range) still resumes a pause.
- **Lifts** = each elbow's height relative to its shoulder, relative to the other elbow (a lifted arm lifts its elbow; the body's own movement lifts both alike). Only for the hand gestures, which the build site switches off: there, a lean (which lifts one elbow over the other) never stops the hook.
- A body whose shoulders are narrower than 8 % of the picture's width is not the player but a figure in the background (the players' shoulders were 130 to 260 of 640 pixels, the background's 25 to 30): it counts as no body, so the tracking is lost and the game pauses.
- The shoulders and an elbow count from confidence 0.3 (the logs showed them well placed at 0.3 to 0.5, and 0.4 froze the hook needlessly); an elbow below 0.2 is mirrored from the other one across the shoulders (in the sixth pose log, both elbows were above 0.4 in only half of the frames, but above 0.2 in 86 %, and mirroring snapped the lean to zero).

Smooth the lean with a 1€ filter (cutoff 0.8 Hz, beta 1.5; calm at rest, quick when moving), dead zone 0.15, clamp to [-1,1]. Hook velocity = sign(s) * max(0,(abs(s)-0.15)/0.85)^1.5 * max_speed; initial max_speed 10 cells/s. Zero in neutral; the hook follows the body as soon as the build site opens. The neutral lean is the middle of the player's reach, how far they lean to the left and to the right lately: a reach grows within 1 s when the player leans beyond it, and else goes towards their posture (to 0.2 shoulder widths beyond it) over 10 s while they stand upright (within the dead zone) and over 200 s while they lean. So the neutral lean follows the resting posture, which drifts (0.4 at rest in the third pose log, which kept the hook creeping), but neither a lean nor a push-up done while leaning is taken for the rest: the pose logs of 2026-12-05 in `dev/test_data` showed both recentred (following every lean below 0.45 of the full lean, then the posture during the push-ups), until the hook barely moved to the left at the end of night_room, while coming back upright sent it to the right at full speed. Over the pose logs, the hook goes fast to both sides alike within a factor of two. Neither a tracking freeze of a few frames nor a lost tracking nor a resume asks for the neutral posture again (the third pose log: one bad frame stuck the hook sideways for 12 s; the pose log of 2026-12-05 in `dev/test_data`: after a lost tracking, the drifted neutral lean read the upright posture as a lean, and the hook ignored every lean for 35 s); a lost tracking pauses, and the game goes on by itself once the body is tracked again for 0.3 s (a player came back and had to press a button); the hook then acts only after it rose again (1.5 cells, or to the top of its way), so that coming back never puts anything down. `dev/pose/replay_pose_log.gd` replays a pose log through the controls, to tune them on real movements.

Hand lift detector: threshold and hysteresis configurable (0.6 and 0.3 shoulder widths). Initial gesture qualification 200 ms, return to neutral 150 ms, cooldown 350 ms; no dip counts while a hand is lifted. These are debounce defaults, not exercise targets. Detect one event per lift; no repeats from held hand. Freeze hook during gesture recognition to prevent placement drift; capture target and validate on commit. In catalogue mode freeze crane; returning hand completes selection, then require stable neutral before resuming movement. A required joint below confidence 0.4 or frames older than 250 ms: freeze immediately; after 500 ms show paused tracking overlay. After a lost tracking, reacquisition resumes by itself (section 3.3); a pause of the player (the pause button, P) needs an explicit resume (the button, P, or, after 0.5 s of neutral, a full dip, which then only resumes); never trigger queued placement. The wrists never point: every dialogue and menu clicks with the hand cursor, which only the hand detector (YOLOX) drives (a wrist cursor in the pose controller, unused, was removed). Prefer conservative false-negative behavior.

### 3.4 Input state machine

States: `CALIBRATION`, `BUILD`, `CATALOGUE`, `GESTURE_PENDING`, `PAUSED`, `REVIEW`, `COMPLETE`. Only BUILD accepts movement and construction commits; REVIEW is read-only until edit/resume. Pause cancels pending gesture, freezes hook and dwell, preserves project. The catalogue state is left from the first versions, for the tests of the hand gestures; the build site does not use it, nor the calibration state (there is no calibration). Handle keyboard and gesture events through a single dispatcher; simultaneous confirms in one tick produce at most one command. A helper can click a block of the row while the active player controls the crane; later formalize local cooperation without requiring a second camera.

## 4. Progress

There is no character sheet, no XP, no levels, no attributes and no perks: the first versions had them, and they made the game too complicated for a game played with push-ups. The cooperative's progress is the completed missions and the fulfilled wishes (`Progress`, saved). A mission opens when its prerequisites are completed. A solved level may be played again (from an empty site); its completion and every wish count once. Every part of the catalogue may be given by a level; a level gives only some of them (the tutorial: the bench, chairs, trees, grass and flowers).

### 4.1 Gratitude and the journeyman's book

**Gratitude, not money:** what the player gets for their hard work is not money but the gratitude of the people they build for, and recognition. Nothing is bought, spent, lost or traded; it never comes from push-ups (their number, speed or depth), only from the solved projects; there are no daily rewards and nothing decays while the player is away. All of it is derived from the progress (`Recognition`, pure), so nothing more is saved.

- **Gratitude is personal, never fungible.** Every resident has their own: each solved project gives each of its requesters its `gratitude` (3), each fulfilled wish its own (2), once. Vera's gratitude can not pay for anything of Karim's.
- **The residents give, the player does not buy.** When a resident's gratitude reaches one of their gifts (`data/gifts.json`), they give it, and the solved dialogue hands it over on a card: its picture, a sentence ("Vera knitted a striped cover for the hook of your crane.") and the giver's signature. A gift is either a **look** (the crane: Vera's knitted hook cover, Tomás's bunting along the jib, Ida's flower box on the cab, Priya's paper lantern under the jib, Mei's windsock on the mast just under the jib, Kofi's birdhouse on the mast below the cab, Lucía's brass bell under the cab; the clothes: Vera's flower on the helmet, Fatima's headlamp on its front, Amina's patch of the cooperative on the vest, Maya's paintbrushes in a pocket at the other shoulder) or **parts**, which wait from then on in the yard of every level which gives a part of their kind (`joins`: Karim's three stone walls and Noor's two steel beams join the wooden walls, Leo's large tree the small trees, Tomás's two large windows the windows, Amina's sofa the chairs, Sam's workbench (a table) the tables, Fatima's double bed (sleeps two) the beds, Yuki's little kitchen (a stove and a kitchen sink in one part) the stoves, Olga's bathtub (washes) the washbasins, Nikola's bunk bed (sleeps two) the beds). A level stays solvable with its own parts alone; the gifts only open more solutions. A gift can not need more gratitude than its resident can ever feel (the load fails).
- **The journeyman's book is the recognition**, after the stamps journeymen collect on their Wanderschaft (the songs of the game's music): a stamp for every solved project and for every fulfilled wish. Enough stamps give a title, which the player wears in the camera picture: Apprentice (none), Journeyman (3 stamps: the red neckerchief, seen upright, in the menus, since in the push-up position the head hides the neck), Master builder (9: a golden band on the helmet).
- **The solved dialogue** is the positive feedback after every level: the residents hand over their thank-you note (as on the board of the office, in their hands) and beside it a card for every gift given now (two in a row; the first home gives four at once), one after the other, each growing in a little beyond its size and back (simply there with reduced motion); below them, the new title or the new stamps in a sentence, and the button to the next level.
- **The office** (the one button of the city map, for the recognition) is the builder's site hut: on the left, a cork board with a thank-you note for every solved project (its `thanks`), written in the hand of the first resident who asked for it and signed by each of them in their own hand (four at a time, the newest first; buttons turn to the older and newer notes); on the right, the shelf with every gift given (eight at a time; buttons turn to the previous and next gifts), its picture (the sprite of its first part, or of its look, else a wrapped present), its name and the giver's signature. The journeyman's book lies on the desk: a button away (and back to the office).
- **The handwriting.** Every resident writes in their own hand (`hand` in `data/residents.json`, validated at load): a handwriting font (Caveat, Bad Script, Shantell Sans or Pangolin, all under the SIL Open Font License) with its own ink. No neural handwriting synthesis: none of the open models writes Latin with its accents and Cyrillic (Russian and Serbian) together, and the notes must be translated like every text; so the notes are written when shown, in the language of the game, never baked into a picture. A font writes every letter the same, so `HandwrittenLabel` turns, lifts, scales and presses every letter a little (seeded by the text: the same note always looks the same) and lets each line run a little off level, on a gentle wave. Every hand writes every letter of Latin with the umlauts and accents and of Russian and Serbian Cyrillic itself (a test checks it); in Serbian, the hands without the Serbian letter forms (б, and the cursive г, д, п, т) write with Shantell Sans, which has them.
- **The book** (a button in the office) shows on one screen the title, the stamps (a seal for every solved project, with how many of its wishes came true) and a card for every resident met (those of the open projects; three in a row): their thanks and the gifts they gave. No text of the game counts down to a reward or says what to do to get one (no "3 more stamps and you are a journeyman", no "a gift is on the way"): the book, the office and the dialogues say what was given, and a gift comes as a surprise.

## 5. Mission evaluation

Use deterministic predicates over the construction model. Each objective returns `satisfied`, `current`, `required`, a localization key for feedback and optional highlighted cells/instances. Mandatory predicates must all pass to submit. Optional predicates never make an otherwise valid project fail. Update after edits, not every render frame. Keep evaluation independent of the renderer, pose input and NPC animation.

### 5.1 Rooms and paths

Flood-fill the cell grid from exterior sentinel cells through absent boundary edges. Treat closed doors as sealed for weather evaluation, but traversable for pathfinding. Indoor cells are those unreachable from exterior; connected enclosed regions separated by walls/closed doors are rooms. Background windows are visual/daylight elements, not weather openings in this abstract 2D model. Ground seals bottom boundaries. For room requirements count only usable cells and fixture instances inside their room. A basic room has at least 12 enclosed cells, enough vertical clearance for a 3-cell-tall avatar, and an entrance. Assign room types from actual contents rather than requiring a room label. Distinct-room objectives use distinct region IDs. An apartment is a connected collection of rooms with independent exterior access; implement apartment-specific separation rules before adding multi-apartment missions.

Build a navigation graph of walkable standing cells with floor support, clearance and no blocking occupancy. Add horizontal edges between adjacent standing positions except across non-door walls; add explicit stair/ladder links between landings. Door traversal links respect clearance. Fixtures expose at least one adjacent interaction position. Spawn entry is defined by mission. Reachability is breadth-first search from entry. A usable fixture must have an accessible interaction position. For wheelchair objectives use a separate graph excluding ladders/stairs and including ramps/elevators when implemented. Do not conflate geometric room enclosure with walkability. Test doors in both graphs.

### 5.2 Objective types

- `usable_tag_count(tag, minimum, zone?)`: count reachable tagged fixtures or capacity, as specified by the tag.
- `enclosed_room_count(minimum, minimum_width)`: the rooms measure by their inner width in cells (the walls are one storey high; an area of "12 cells" was only 2 cells wide and misled the player).
- `room_with_tags(tags, minimum_count)`; each candidate room must contain all requested usable tags.
- `distinct_rooms_with_tags(requirements[])`: use matching so one room cannot count twice.
- `reachable_zone(zone_id)` and `connected_zones(a,b,mode)`.
- `green_area(minimum_cells)`; count unique planted ground cells, not stacked decorations.
- `preserve_instances(ids)`; protected starting components unchanged.
- `max_height(cells)`, `forbidden_occupancy(zone_id)`, `no_unsupported_parts()`.
- `all_of(objectives[])`: a composite, for the wishes which combine conditions (e.g., an outdoor bench and four green cells).
- Future: `daylight`, `wheelchair_access`, `material_budget`, `water_clearance`, `habitat`, `heritage_preservation`. Do not activate missions until all their predicates are implemented.

`usable_tag_count` takes, besides `tag`, `minimum` and `zone`: `indoors`, `outdoors`, `reachable` (default true; false for trees, flowers and windows) and `count_instances` (count parts instead of summing capacities like `seat_capacity:2`). \"Windows facing enclosed cells\" counts windows with a cell inside a room. `preserve_instances` refers to the IDs of the site's protected initial parts, numbered 1, 2, … in the order of the site's `initial_instances`. Each objective has its own text key per mission (`OBJ_<MISSION>_<ID>`), since the same ID means different things in different missions.

Every unmet objective says why it fails, behind its line in the checklist, with the most specific reason found (the parts concerned are highlighted): for a count, none placed yet, not enough, not inside or not outside a room, in the wrong zone, nowhere to stand at it, a wall in the way from the entry, no way up (stairs or a ladder), or else nobody can reach it; for the rooms, no room, one more room needed, too narrow, no way in, the room still needs a named part (one the level gives), or the parts stand in different rooms; for the green, none yet or more needed; for a zone, nothing to stand on there, a wall in the way, no way up, or else unreachable; a part which must stay is gone; too high; a zone which must stay free; and the part which needs support, by name.

Mission definition: `id`, `title_key`, `brief_key`, `site_id`, `requester_ids`, `prerequisite_ids`, `parts` (the parts the level gives: part ID → count), `mandatory_objectives`, `optional_objectives`, `completion_dialogue_key`, `npc_spawn_defs`. Objectives have stable IDs, predicate parameters and text keys. Invalid or unknown predicate type fails content loading with a developer diagnostic, never silently passes.

### 5.3 Initial missions (MVP)

All initial tasks use only universal parts. Explicit completion button, enabled once valid. No time limit. Site geometry may be reused between missions, but each site has separate saved state.

**M01 — A Place to Sit** (tutorial). A neighbour wants a pleasant spot to rest. Flat 20×12 site. Mandatory: reachable seats for 2 (a bench or two chairs), 1 tree, 2 cells of green area, no unsupported parts. Optional: 2 flower beds (each wish thanks its residents with 2 gratitude). Teach catalogue, hook movement, preview, place, remove and undo. This is a suggested small tutorial, not a mandatory blueprint.

**M02–M07 — The first steps** (after M01, one after the other). The first home was too big a step after the tutorial, so six small levels on the meadow (20×12) come between them, each adding one idea to the one before and asked by one of the residents who had no project yet (so the gifts come as before). Each has two sample solutions in the tests.

| Mission | Resident | Mandatory | The new idea | Optional |
|---|---|---|---|---|
| M02 Lunch in the Open | Priya | a table, seats for 2, a street lamp | more furniture, outdoors | a tree |
| M03 A Wall Against the Wind | Mei | a wall, seats for 2 | an upright wall on the ground; a wall blocks the path, so the bench goes on the near side | 2 flower beds |
| M04 A Shed for the Tools | Sam | a closed room of ≥2 cells wide (no entrance needed) | a roof across two walls closes a room | 2 cells of green |
| M05 A Hut with a Door | Maya | an accessible room of ≥2 cells wide, a seat and a lamp inside | the door with a short wall on top; the furniture goes in before the roof | a window |
| M06 A Room for the Night | Fatima | an accessible room of ≥3 cells wide, a bed, a seat and a lamp inside | a bigger room with a bed | a window, a tree |
| M07 A Small Home with a Kitchen | Yuki | an accessible room of ≥4 cells wide, a bed, a table, a seat, a stove and a kitchen sink inside | most of a home, in one room | 2 windows, a bench and green outside |

**M08–M11 — The next steps** (after M07, one after the other). The small home still left the first home a big step: a second room, a toilet, a floor up high, stairs and the big plot all came at once. Four levels come between them, each adding one of these ideas, asked by four new residents (Olga, Kofi, Lucía, Nikola). Each has two sample solutions in the tests.

| Mission | Resident | Mandatory | The new idea | Optional |
|---|---|---|---|---|
| M08 A Bedroom and a Washroom | Olga | two distinct accessible rooms: ≥3 cells wide with a bed, ≥2 cells wide with a toilet and a washbasin | an inner wall with a door makes two rooms; the toilet | a lamp in each room, a tree |
| M09 A Lookout for the Birds | Kofi | seats for 2 in the zone one storey up (y ≥ 6) | a floor across the tops of two walls (overhanging up to 2 cells) and a ladder up to it | a lamp up there, a tree |
| M10 A Bedroom Upstairs | Lucía | a room of ≥3 cells wide with a bed; the bed upstairs and a seat downstairs, indoors | two storeys: a floor between them, stairs (or the ladder) inside | a window and a lamp upstairs |
| M11 Two Bedrooms for the Summer | Nikola | two distinct rooms of ≥3 cells wide with a bed each, a table and seats for 3 inside | the big plot (40×24); side by side or one above the other | a lamp in each bedroom, a tree and 4 cells of green |

**M12 — The First Home** (after M11). Two residents need a weatherproof home. Site 40×24. Mandatory: at least one accessible enclosed room of ≥4 cells wide; two reachable beds inside enclosed rooms; one reachable table and two seats, stove, washbasin and toilet, all inside accessible enclosed rooms; no unsupported components. Optional: two distinct sleeping rooms, two windows facing enclosed cells, outdoor bench and four green cells. No requirement for separate kitchens/bathrooms in this simplified first mission. A single-storey house and a two-storey house with stairs should both be valid. Starting entry is at left ground edge; ground is walkable unless blocked. Ensure enough plot space for both designs. Residents move in after submission and use reachable fixtures.

**M13 — A Garden for Everyone** (after M12). Mandatory: 4 accessible seats, 12 unique green cells, 2 trees, reachable garden zone; optional 4 flower beds, seating in two separate zones. Different seating and planting layouts accepted. Do not require ponds until available.

**M14 — The Neighbourhood Workshop** (after M13). Mandatory: 2 distinct reachable enclosed rooms ≥18 cells each, each with a table, seat and lamp; no unsupported parts. Optional garden/bench. Use existing furniture definitions; later add workbenches.

### 5.4 Campaign backlog (not part of first vertical slice)

| Mission | Core requirement | Creative constraint / alternative |
|---|---|---|
| Three Families | Three independent dwellings | Terrace, tower or row houses |
| Grandma's Home | Accessible bed, bath, kitchen | Level layout or ramp/elevator |
| The Treehouse | Habitable room near protected tree | Support from ground or permitted tree mounts |
| The River Crossing | Join opposite banks | Keep navigation channel clear |
| The Kindergarten | Play, rest, toilets, outdoor access | Separate or mixed activity spaces |
| The School | Three classrooms, shared recreation | Vertical or horizontal arrangement |
| The Library | Reading seats and shelves | Quiet and social spaces |
| The Skatepark | Connected recreational surfaces | Design ramp and rail arrangements |
| The Hill | Build on sloped terrain | Terraces or elevated structures |
| The Old Factory | Reuse existing shell | Preserve marked walls |
| The Community Hall | 20 seats, accessible interior | Timber, masonry or steel |
| The Market | Six reachable stalls | Covered or outdoor layout |
| The Rooftop Forest | Green space above existing building | Respect support constraints |
| The Public Bath | Pools and changing rooms | Water connectivity |
| The Mountain Refuge | Shelter on difficult terrain | Small footprint, accessible paths |
| The Floating Village | Homes above water | Floating supports and bridges |
| The Animal Sanctuary | Separate suitable habitats | Safe circulation, plants and water |
| The Amphitheatre | Seating and performance area | Sloped or stepped site |
| The Botanical Garden | Multiple habitats | Greenhouses and open spaces |
| The Vertical Village | 30 residents on narrow site | Efficient shared infrastructure |

For each future mission create actual content records, objective tests and at least two sample solutions before making it selectable. Prefer mission variety over artificially increasing block count.

## 6. Residents, rewards and persistent world

Residents are fictional NPCs with stable IDs, name keys, appearance, preferences and dialogue. Request cards describe the people and the practical problem in plain English. Optional wishes are always inspectable once revealed; Wishes never hide mandatory requirements. MVP uses simple authored dialogue, no generative AI. Upon completion, spawn residents at entry, navigate to usable fixtures, play idle/use animations, and display a short thank-you. NPCs never permanently obstruct construction. If a saved project becomes invalid after editing, show its current unmet requirements; allow recovery without losing the completion. Do not animate NPCs using invalid unreachable fixtures. No injury simulation.

Persistent city map: a list of the levels (locked, available, in progress, solved; a solved one is played again from an empty site, never edited). All sites persist. Later show a continuous side-scrolling city if useful, but do not require it for MVP. The progress is global; site geometry, undo session and camera are local. Session end: a solved level goes on to the next open one not solved yet (Hurrah! or a push-up), or to the map when every open level is solved. Escape twice quits and saves. Pause any time.

Local cooperation: none in the first version (there is no helper; one player plays with the body). Later maybe turn taking. No individual competitive scoring. Do not require networking or multiple webcams.

## 7. Interface and art direction

- The game runs full screen (`--windowed` for a window). There is no settings screen: the camera starts with the game, M switches the music, S the sound effects, Escape twice within 2 s quits, and the rest is chosen on the command line (`--high-contrast`, `--reduced-motion`, `--no-mirror`, `--sensitivity=`, `--dead-zone=`, `--mute`, `--no-music`).
- **The hand cursor.** In the menus and the dialogues, every hand moves a cursor (the hand detector finds it), wherever it is: there, the player has left the push-up position (a hand counted only a little above the shoulders once, which left the lower part of the screen out of reach). The cursor sits on the middle of the hand where the player sees it in the mirrored camera picture behind the menu (1:1, the picture covers the screen), not on the wrist. The cursor glides, sticks to the button under it (drawn towards its middle, leaving only beyond its edge), and clicks after the hand holds still for 2 s while a construction goes up at the button (a shader: yellow-and-black caution tape is laid around it, clockwise, closing at the click, and bricks are laid inside it row by row; the stripes and the bricks stand still with `--reduced-motion`); it clicks once until the hand leaves. No screen scrolls: everything fits on one screen of 1280×720, in every language (a test checks it). Choices are big ◀/▶ choosers, never drop-down lists, which a hand can not open. The build site switches the cursor off while building: the hands stay on the floor there.
- **The player sees themselves**: the mirrored camera picture dimly behind every menu (without the skeleton: only the hands count there), and as an inset on the build site with a yellow dot on the middle of the shoulders, two dashed lines up and down to aim the dot at, where the hook goes to that side at full speed, and two dashed lines across, how much further the dot must go up for the hook to be at the top and down for it to be on the ground (0.7 of the dip's range), from where it is now: the middle of the shoulders drops about 0.6 shoulder widths over the dip's range (0.40 to 0.67 in the pose logs, and a little before the dip starts; 0.6 puts the bottom line best where the shoulders are when the hook reaches the ground, which the replay of the pose logs checks; a line from the angle of the upper arms with the elbows held where they were lay far below the shoulders) (the full lean around the neutral lean, with the elbows where they are; the skeleton only cluttered it, and so did lines of the limits once, but the player wanted to see how far to lean). The inset clips what it draws (the vest reached over the site). Behind the dialogues of the build site (pause, solved), the camera picture covers the whole screen, and the inset hides, so that the player points with the hand cursor. The inset glides out of the hook's way (top left, or left of the checklist). **Dressed as a construction worker:** a yellow hard hat on the head and an orange hi-vis vest on the shoulders follow the key points (`WorkerOutfit`). Since the player is in the push-up position, the clothes are painted in four views of it: the camera on the floor in front (straight arms), looking down at the back from a table, from the side (mirrored for the other side), and the bottom of a push-up (the elbows out). The view is picked from the key points (the hips below the shoulders or the nose well above them: upright; narrow shoulders against the head: the side; elbows wider than the shoulders: the bottom; the nose below the shoulders: from above; else the front) and changes only after holding for 6 frames. The helmet and the vest are always the upright ones, straight as worn, whatever the view (the push-up clothes of the other views jumped with the view, the vest from the chest to the back, which looked odd; they are kept as paintings only); they are mirrored when the shoulders are (as from the side). The vest is fitted to the shoulders, smoothed with a 1€ filter (cutoff 1 Hz, beta 0.007, on pixels; the raw key points shook it), which starts anew after a loss of 0.5 s. The helmet sits on the player's head as the head detector finds it (YOLOX, the same run as for the hands, at 12 frames a second while only the heads are needed): the head nearest the player's nose, its box smoothed with a 1€ filter, without turning (the key points of the face made it wobble); a head missed for a moment is held for 0.5 s, and without a head the ears (or the eyes) carry it. The looks the player earned (section 4.1) are painted over the same templates and drawn with the same transforms (`OutfitLooks`, prompts of `dev/sprites/write_look_prompts.py`, cut by `cut_worker.py --looks`): the master builder wears the master's helmet with its golden band in every view (fitted to the size of the worker's helmet), the journeyman the red neckerchief upright and at the bottom of a push-up (where the chin is seen; in the other push-up views the head hides the neck), Vera's flower sits on the side of the helmet (mirrored with it) and Amina's patch and Maya's pocket on the chest, as the vest is worn (they sat on the top of the shoulders in the push-up views once, and jumped there from the chest whenever the view changed). A look without its painting is drawn as a simple vector shape. Upright (in the menus), the player wears the upright view (`12_webcam_upright`, a sleeveless vest worn like a shirt, since the arms move freely); until it is painted, the front helmet and no vest. Without the shoulders, no clothes.
- Main menu: the title, the subtitle, and big signboard buttons (a cream board in a wooden frame with nail heads; the main one orange; they grow a little under the mouse): Continue, New game, How to play and Credits side by side, Quit.
- New game shows the instruction (below) once, then goes to the city map; How to play on the main menu shows it again and comes back. City map: on one screen, the titles of the projects as buttons on the left (two columns, the campaign running down the first and then the second; a locked one greyed), and on the right a card about the project under the mouse, a hand or the focus (title, state, residents, the problem, and what opens a locked one; it stays on the last one pointed at); a title opens its project; and the button to the office with the notes, the gifts and the journeyman's book (section 4.1); the needs and the wishes are on the build site's checklist.
- A roof is drawn three courses of tiles high, rising from its edge, with a darker ridge (as thin as a floor, a player could not see that it was a roof); it is still one edge in the grid.
- The buttons are shaded by a static shader (`button_face.gdshader`): light from above, a bevel, a fine grain, and a caution strip along the bottom of the plain buttons (not on the signboards of the main menu).
- The dialogues keep their buttons far apart (48 px in a row, 24 px in a column), so that the hand cursor never takes the neighbour.
- Build HUD: the site from the side, following the hook sideways, with the yard on the left, the crane with the carried block and the ghost where it lands, the camera inset, the message of what the hook would do at the bottom, the mission checklist on the right (with why an unmet condition fails, e.g., "a wall stands in the way from the entry": a player put the wind wall between the entry and the bench and could not see why the seats did not count), and an always visible pause button. Show a clear tracking status and current input state.
- No review screen and no tutorial panel: the checklist shows the conditions all the time, and the level completes by itself when they hold.
- **The instruction** (built: `scenes/instruction/`, as the instruction of Bird Dog): an animation of about two minutes, in two parts, with a big caption of one sentence at a time, a tick or a cross for the right way and the mistakes, and a Skip button (the hand cursor, the mouse, Space or Enter; Esc skips, too). With `--reduced-motion`, the camera cuts instead of circling.
  - **Part 1: a push-up, done right.** A toy-like 3D construction worker (yellow hard hat, orange hi-vis vest, built from simple shapes in code: `Worker3D`) on the mat of a small building site (`SiteWorld`), seen from the side as the camera circles: kneel and put the hands on the floor, a bit wider than the shoulders; on the knees it is easier, on the toes harder, both are good; the body straight like a plank (a see-through green board along the back); look at the floor a little ahead of the hands; bend the elbows slowly down towards the floor and push back up. Then the mistakes, each with a red cross and then the right way with a green tick: the hips sag, the bottom sticks up, the head hangs, fast and jerky instead of slow and calm. It ends kneeling: rest whenever you like, go slowly, do as many as feel good (no hold, no count; section 3.1).
  - **Part 2: how you move the crane.** The worker from the front, as the camera sees the player (in front, a bit to the side), with the yellow dot between the shoulders as on the build site, and beside it the crane over the yard and the site (the painted jib, trolley, hook, bench, sky and hills), whose hook follows the worker as on the build site (section 3.3: the lean with its dead zone moves it sideways, the depth of the push-up lowers it, reaching the ground before the bottom): lean left, the hook goes left; hold still, it stops; lean right, it goes right; go down onto the bench in the yard, the hook takes it; push up, it lifts it; lean to carry it over the site and go down to put it there; get up, the game pauses (the pause icon); back on the hands, it goes on by itself.
  - **The poses are solved, not keyed** (`PushUpPoses`): the hands stay where they were put and the toes (or the knees) where they rest, while the body goes down, leans, sags or sticks the bottom up; the arms reach the hands with a two-bone inverse kinematics, the elbows bending back and a little out (a test checks that nothing slides or sinks into the floor).

Art: warm hand-drawn 2D cutaway, readable silhouettes, visible residents and interiors. Side-view perspective consistent across parts. Use separate transparent sprites and grid footprint metadata; no baked English text into assets. The sprites are painted with ChatGPT from our prompts and cut by the scripts of `dev/sprites/` (CONTRIBUTING.md, "Sprites"): the parts, the residents (side view, walking right, flipped to walk left), the tower crane (mast and jib repeated, cab, trolley, hook), the sky, the hills and the ground of the site (tiles of turf and soil, with a find in about every other one: a fossil or something lost, such as a key, a rubber duck or a toy car), the entry flag, the speech bubble, the signboard buttons, the cards of the map, the hand cursor, the icons (tick, cross, pause, spanner), and the office (its backdrop, the cork board and the paper of the notes). Anything without a sprite is drawn as a placeholder in code. Valid/invalid state must be indicated by icon/text as well as colour. UI must scale to 1280×720 and larger without overlapping the site or hiding pause.

Sound: CC0 effects cut from recordings on Freesound (`dev/sounds/sources.json`), and music rendered from CC0 and public-domain MIDI files on Wikimedia Commons with instruments synthesized in code (`dev/music/sources.json`): work songs and the songs of the journeymen on their Wanderschaft, plus two rags. No stressful timer sounds; an invalid placement is a soft knock. Record the provenance of every asset in THIRD_PARTY_NOTICES.md.

## 8. Localization

English is the source language; the translations use gettext, as the other texts of the game: every visible text in the code is a whole English sentence in `tr("...")`, with named placeholders (`{part}`), never glued together from pieces and never used as an ID. The content (`data/*.json`) holds its texts in English (`name`, `description`, `title`, `brief`, `thanks`, `text`), translated when shown. The messages which the game passes around by an ID (the reasons of the placement, the hints, the messages of the saves, the ranks, the input states) keep their stable IDs and get their English texts from one table, `Texts.MESSAGES`.

`dev/translations/extract.py` collects all of them into `translations/messages.pot` and merges it into `translations/<code>.po` for every language listed in `translations/languages.json` (the only place to add a language); `dev/translations/check.py` fails on a translation which breaks a placeholder, and reports what is still to review. A new translation stays marked fuzzy until a native speaker reviewed it in the game; the game shows it anyway. The language is chosen first: at the very first start the game opens with the choice of the language (a signboard per language, each named in itself in its own script), and the board "Language" of the main menu opens it again (with a globe, as on a television, so that a player who chose a language they can not read finds the way back); `--lang=<code>` skips it. The choice is remembered apart from the game data. The game is translated into German, French, Italian, Spanish, Bosnian/Croatian/Serbian (one translation, `sh`, ijekavian in Latin script, in words all three accept), Albanian, Turkish, Russian, Arabic, Hindi, Chinese (simplified), Japanese and Korean; all machine-made first, fuzzy until native speakers review them.

The grammar (`Grammar`) fills the placeholders and lets a translation:

- agree a word with a number: `{count|Sitz|Sitze}` picks the form by the plural rule of the language (one/other; one/few/many for Slavic languages; French counts zero as one);
- follow the builder's gender: `{builder|Baumeister|Baumeisterin}` picks the form for a constructor or a constructrice, in every text;
- give a name its article or case: `{part@acc}` picks the form "acc" of a part's name, which the translation of the name gives in the context "grammatical forms" (`nom=die Holzwand|acc=die Holzwand|dat=der Holzwand`; each language names its own forms, and the check makes sure every part has those its sentences use); without forms, the name shows as it is;
- join a list with its own separator (`LIST_SEPARATOR`: ", " in English, "、" in Chinese and Japanese, "، " in Arabic).

Every resident is a woman or a man (`gender` in `data/residents.json`, as painted); the translations agree their words with it (e.g., a past tense in Russian, a verb in Arabic), and the extraction says it in a comment on each of their texts. The kitchen sink and the washbasin are two parts (one "Sink" read wrong in the kitchen or in the washroom in many languages); the washbasin is a pedestal basin with a tap, soap and a towel, so that it does not read as the kitchen sink (a cabinet with a counter). No text plays on sex: "A Room for the Night" became "A Room to Sleep by Day", and Fatima passes her double bed on to the cooperative rather than to the player.

No German-only names except the brand Baugenossen; English subtitle A City Built Together. Test long translations and Unicode player names.

## 9. Technical architecture

Godot 4.6.2 (.NET): GDScript for the game, C# for the vision. GDScript typed where practical. Separate pure game model from nodes. Do not introduce a database, cloud service or mandatory external runtime. Prefer built-in Godot facilities; if using ONNX/native extension, document platform/version and graceful fallback. Target desktop Windows, Linux and macOS; verify actual platform support rather than promise it.

```text
project.godot, Baugenossen.csproj, Baugenossen.sln
README.md, CONTRIBUTING.md, CLAUDE.md, DESIGN.md, THIRD_PARTY_NOTICES.md
data/                     # parts, missions, sites, residents, gifts and titles (JSON, English texts)
translations/             # languages.json, messages.pot, <code>.po (gettext)
scenes/
  construction/           # grid, part definitions, placement, commands, support, rooms, navigation, the yard of the level's parts
  missions/               # objectives, site analysis, evaluator, texts
  progression/            # the cooperative's progress and its rules
  languages/              # languages, grammar, the texts with an ID
  input/                  # dispatcher, the keys (pause), pose providers, measures, controller, pose log
  session/                # save repository, game session, the Game autoload
  vision/                 # C#: camera, RTMO, RTMPose, YOLOX (core/ without Godot)
  hand_cursor/, sound/, settings/, content/, art/, ui/
  main_menu/, city_map/, book/, build_site/
assets/                   # sounds/ and music/
dev/                      # pre-commit checks, sound and music pipelines, pose log analysis, screenshots
tests/godot/              # Godot tests (headless)
tests/Baugenossen.Tests/  # .NET tests of the vision core
```

Suggested domain API (names illustrative): `WorldGrid.can_place(def_id, anchor, transform) -> PlacementResult`; `WorldGrid.apply(command) -> Result`; `CommandHistory.execute/undo/redo`; `SupportEvaluator.evaluate(world) -> SupportReport`; `RoomDetector.detect(world) -> Array[Room]`; `NavigationGraph.build(world, mobility_mode)`; `MissionEvaluator.evaluate(mission, world) -> MissionReport`; `Progression.complete_mission(progress, mission, report)`; `BlockQueue.take/advance`; `SaveRepository.load/save`. UI observes domain change signals and renders snapshots. Scene nodes never own authoritative grid, mission or progression state. Deterministic iteration order when ties matter. Validate all content IDs and references at startup. Use stable IDs rather than engine instance IDs in saves.

Example mission fragment (illustrative JSON shape; implement validators):

```json
{
  "id": "first_home",
  "title_key": "MISSION_FIRST_HOME",
  "brief_key": "MISSION_FIRST_HOME_BRIEF",
  "site_id": "flat_40_24",
  "prerequisite_ids": ["place_to_sit"],
  "mandatory_objectives": [
    {"id": "beds", "type": "usable_tag_count", "tag": "sleep_capacity", "minimum": 2, "indoors": true},
    {"id": "room", "type": "enclosed_room_count", "minimum": 1, "minimum_width": 4, "accessible": true}
  ],
  "optional_objectives": [
    {"id": "green_space", "type": "green_area", "minimum_cells": 4}
  ]
}
```

The fragment is not the full mission; implement all M12 predicates listed in section 5.3.

## 10. Persistence and integrity

Save to `user://` JSON with schema version and revision. Store the completed mission IDs, the fulfilled wishes and the site instances (schema version 2; versions 0 and 1 had a character, whose completed missions migrate). The gratitude, the gifts and the stamps are derived from the completed missions and the wishes, never saved. Keep derived stats reproducible. Validate all IDs, coordinates, data types and caps on load. Unknown version: preserve original file, show informative error, do not overwrite. Migrate old versions explicitly. Use temp file then replacement/rename, keep last known-good backup and verify errors. The mission completion and its site are saved in the same snapshot; if saving fails retain it in memory and report. Autosave after valid committed edits (debounced) and progression changes, on pause and explicit quit; no camera frames or telemetry. Save incomplete missions. Undo need not persist across restart, clearly document that choice. Use tests with temporary directories.

## 11. Implementation milestones and acceptance criteria

### M0 — Bootstrap
Inspect repo, select engine version, establish code layout, input actions, placeholder art, README with run/test commands. Headless boot succeeds. Add test harness (existing project harness or lightweight GDScript runner exiting nonzero on failure). Keep project offline runnable.

### M1 — Playable construction
Implement grid layers, catalogue, hook preview, placement, removal, move, undo/redo, support checking, camera and HUD. Universal parts only. Acceptance: place at least 10 different part types, build a two-storey cutaway, reject overlap and bounds violations without mutation, undo and redo, navigate catalogue and pause; the tests need no webcam. Render deterministic part positions. No mission reward yet.

### M2 — First complete mission loop
Implement room detection, navigation, objective engine, M01 and M02, basic residents, review and results, persistence. Acceptance: two distinct layouts of the first home (single-storey and multi-storey) pass; an open roof, inaccessible bed and unsupported roof fail with specific feedback. Completing M01 unlocks M02; both persist after restart; no duplicate reward when resubmitted. Player can quit from results or mid-build.

### M3 — Simplification
The first versions had a character (attributes, perks, XP, karma, levels) and a catalogue opened by lifting a hand; both were removed in favour of the yard of five blocks and the push-ups only (section 4). A row of blocks picked with short dips and a drop-and-place with push-ups followed, and were replaced by the crane seen from the side, whose hook follows the height of the body. Then the yard became the level's fixed set of parts, and every level a puzzle. Old saves migrate: their completed missions stay.

### M4 — Motion controls
Inspect and integrate existing pose provider or implement suitable adapter. Add smoothing, input state machine, gesture recognition and accessible fallbacks. Use synthetic pose sequences before webcam testing. Acceptance: hold neutral with no motion, left/right move the hook, the body's height sets the hook's height, lowering the hook onto something acts exactly once, loss of tracking freezes within stale-frame threshold, reacquisition cannot auto-place, the keyboard and the mouse never move the hook. Test real camera positioning across users/devices; record measured false-trigger rates and tuning decisions. Do not assume gesture approach works before real-world trials.

### M5 — Polish and expanded campaign
Improve original art, animation, accessibility, localization and content. Add at least one new construction mechanic and associated objective tests before its mission. Optional local co-op roles. Validate platform exports and document actual supported cameras/OS versions. End each session with explicit stopping point.

## 12. Required tests

Unit tests: edge canonicalization; coordinate transforms; multi-cell footprint; compatible layers; invalid placement atomicity; support chain vs floating cycle; remove support warning; undo/redo roundtrip and branching; protected instances; window replacement; stair links; closed-door room seal vs navigation; roof gaps; separate regions; accessible fixtures; no double-count in distinct-room matching; green area unique coverage; objective unknown-type rejection; the parts of the levels (take, give back, every level gives enough for its sample solutions); completion counted once; the gratitude per resident, the gifts (given once, at their gratitude, parts joining only the yards of their kind) and the titles of the book; save roundtrip/migration/corruption fallback; localization key coverage.

Integration tests: M01 complete from clean state; M12 two valid layouts and invalid variations; save/reload incomplete site; resume complete mission without counting it twice; change locale without altering IDs; keyboard-only full loop; synthetic pose sequence (neutral, lean, going down and up: grab, put down, lift again, give back, solved by itself; tracking drop, resume); concurrent keyboard/pose confirm deduplicated. Content test validates all active missions are solvable using allowed capabilities and sample layouts. Test expected values, not just absence of crashes.

Manual tests: camera setup, different body proportions and lighting, mirrored feed, reduced-range posture, the plank and the knees, rest/pause, input latency, no unintended crane movement when selecting, long UI translations, readability, resident paths, large builds. Prefer comfort over maximum exercise intensity. Record what has and has not been tested.

## 13. Out of scope and open decisions

Not required: real structural engineering, material economics, fluid/heat/electrical simulations, procedurally generated quests, multiplayer networking, 3D building depth, real-money economy, combat, generative NPC dialogue, competitive fitness metrics. Parks are represented as side-view walkable landscapes, not top-down plans. Real-world weight shift is only a pose proxy; camera angle, vertical signal and hand gestures need prototyping. The row (5 blocks, 15 s, the weights), grid dimensions and art are design proposals. The initial tutorial is deliberately a small park feature rather than a house to teach placement; change if playtests favour a house-first tutorial. Persistent sites use separate scenes first. The choice of Godot/GDScript follows existing Dinamika project patterns but must be confirmed against the actual repository. No implementation or camera testing has been performed by the author of this specification.

Open questions:

- The bend of the upper arms is measured from the front: whether it holds when a player keeps the elbows close to the body (then the elbows go back rather than out, and only their rise shows), on the knees, and for children, is untested; its range (30 degrees beyond a slack of 6, from one pose log) needs more pose logs. The lean's neutral (the shoulders right above the elbows) is untested for players whose hands are not under their shoulders.
- The camera position, the gesture thresholds and the dwell of the hand cursor need trials with children and adults, in the plank and on the knees; nothing about false triggers, lighting or body proportions has been measured yet. The calibration, the thresholds and the gestures are tested with synthetic pose sequences only.
- How many spare parts make a level a good puzzle (now the parts of the sample solutions and a few more), the range of the height control (30 degrees of the upper arms' bend from the top to the ground), the touch (0.3 cells) and the re-arm (1.5 cells) need trials.
- The cut points of the sound effects were chosen from their loudness envelopes, not by ear.
- Packaging: `export_presets.cfg` exports for Linux, Windows and macOS with the icon (the exports are built, but none was started on its system: whether the camera, the ONNX Runtime of the vision and the .NET assemblies work in them is untested). Publishing a release (`.github/workflows/publish.yaml`) packages the game, signs and notarizes the macOS app with the shared workflow of the organization, and attaches the zips. The Windows executable is not signed (as in the other games of Dinamika Games), so SmartScreen warns about an unknown publisher. On Linux, `dev/packaging/linux/install.sh` installs an export with its launcher and icon for the user; whether the launcher groups the window under Wayland (checked only under X11) is untested.
- The gratitude and the book (section 4.1) bring back a little of what section 4 removed: whether players notice the gifts, whether the book is worth a screen, and how much gratitude a gift should need are untested. The gifted parts change the puzzles of the levels which they join (e.g., a steel beam spans farther); whether they make levels too easy needs trials. The looks on the clothes are painted, but checked only on the templates' own key points: how they sit and move on real players in the plank and on the knees is untested with a camera (the master's helmet of the three-quarter view was painted more from the front than the worker's). Each new mission needs gifts for its residents.
- The handwriting is fonts with a jitter, not a model of handwriting (section 4.1): whether the residents' hands read well from 2–3 m, at which size, and whether the cursive hands (Bad Script, Caveat) are legible enough for children, is untested. The Serbian forms come only from Shantell Sans.
- The translations (section 8) are machine-made and wait for native speakers. The handwriting fonts have no Chinese, Japanese, Korean, Arabic or Devanagari letters: these notes are written in the printed Noto font of the script (with the jitter, see `ScriptFonts`); a handwriting font per script (OFL, e.g., Kalam for Hindi) is open. Arabic mirrors the layout by itself, but its letters sit low on the signboard buttons. English itself still shows the part names bare in its sentences ("Go down to grab Wooden wall."); English forms would need a place of their own, since English has no translation.
- The instruction (section 7) is a first guess: whether two minutes are too long before the first level, whether its push-up cues (the hands a bit wider than the shoulders, the elbows bending back and a little out, the head looking a little ahead of the hands) suit the players and the signals of section 3.3 (the dip measures how far the elbows go out), whether the players understand the lean from the worker seen from the front (as in a mirror), and whether an interactive instruction with the player's own camera (one lean, one push-up, one part taken and put down) would teach better, needs playtests.
- The first steps (M02–M07) and the next steps (M08–M11) are guesses at a gentle slope from the tutorial to the first home: whether each step is small enough, and whether ten are too many, needs playtests (with the push-ups, a placement takes long). Their residents give a look at their first thanks (Priya, Mei, Maya, Fatima) and parts with their wishes (Sam at 5, Yuki at 5, Fatima at 7): whether a kitchen in one part and a bed for two make the first home too easy, and whether the headlamp and the brushes sit well on real players, needs trials. The residents of the next steps give a look at their first thanks (Kofi, Lucía) and parts with a wish (Olga's bathtub and Nikola's bunk bed at 5). Fourteen projects still fit the city map (two columns of seven titles) and the office (pages of notes); the campaign backlog (section 5.4) will need a map which grows, e.g., the side-scrolling city.
- The worker's helmet and vest are fitted with a similarity from two key points per piece and four painted views; whether they sit well on real players in the plank and on the knees, and whether the view thresholds hold, is untested with a camera (only with the templates' own key points).


## 14. Definition of first release

A user can complete at least four creative construction tasks with push-ups only, save and resume, and observe residents use the projects. The player can stop comfortably at any time. Each mandatory mission has multiple solutions and no dependency on real-world physical performance. All UI text is English and localizable. Project runs without network and fails gracefully without camera.
