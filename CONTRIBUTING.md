# Contributing

## Overview

The game is made with [Godot] 4.6 (.NET), in GDScript and C#, like the other Dinamika games.

* **The construction model** (`scenes/construction/`) is pure GDScript without nodes: `WorldGrid` (the parts and their slots: cells, edges, background), `PartDef` and `PartInstance`, `Placement` (validation: offer, mass, geometry, support), `EditCommand` and `CommandHistory` (atomic edits, undo/redo), `SupportEvaluator`, `RoomDetector`, `NavigationGraph`, and `PartSupply` (the parts of a puzzle level in the yard).
* **The missions** (`scenes/missions/`): `Objectives` (validation and the predicates), `SiteAnalysis` (support, rooms and reachability once per edit), `MissionEvaluator` and `MissionText`.
* **The progress** (`scenes/progression/`): `Progress` (the completed missions and wishes), `Progression` (missions open in order, completions count once) and `Recognition` (the residents' gratitude, their gifts and the journeyman's book, all derived from the progress; DESIGN.md, 4.1).
* **The saves** (`scenes/session/`): `SaveRepository` (atomic JSON with backup and migration), `GameSession` (the progress and every mission's site), and the `Game` autoload, which holds them for the screens.
* **The input** (`scenes/input/`): `InputDispatcher` (the semantic commands and the input states), `InputActions` (the keys: pause and Escape), and the body controls: `PoseProvider` (with `VisionPoseProvider` and `SyntheticPoseProvider`), `PoseMeasure`, `PoseController` (smoothing, dead zone, velocity, the height of the body, dips, hand lifts, which the build site switches off) and `DwellSelector`.
* **The vision** (`scenes/vision/`, C#), taken over from Drunken Vikings: `VisionService` runs the camera and `PoseFollower` (RTMO finds the builder, RTMPose-t follows them) on a background thread. The core (`scenes/vision/core/`) does not depend on Godot and is unit-tested with plain .NET in `tests/Baugenossen.Tests/`.
* **The content** is data: `data/parts.json`, `sites.json`, `residents.json`, `missions.json` and `gifts.json` (the residents' gifts and the titles of the book), with their texts in English, loaded and validated by `ContentDb` (`scenes/content/`).
* **The screens**: `main_menu/`, `city_map/`, `book/` (the journeyman's book), `build_site/` (`SiteView` draws, `BuildHud` and `BuildOverlays` show, `build_site.gd` decides) and `settings/` (the settings store, no screen). `scenes/art/part_art.gd` draws every part as placeholder vector art; `scenes/ui/ui.gd` builds the interface.

[Godot]: https://godotengine.org

## Setting up

You need [Git LFS] (the ONNX models are in LFS), the .NET 8 SDK, the **.NET** build of Godot 4.6.2 and Python 3.10+.

```
git lfs install
git lfs pull
export GODOT=~/apps/Godot_v4.6.2-stable_mono_linux_x86_64/Godot_v4.6.2-stable_mono_linux.x86_64
python3 -m venv venv && touch venv/.gdignore
venv/bin/pip install -r dev/requirements.txt
dotnet build Baugenossen.sln
$GODOT --headless --path . --import
$GODOT --path .
```

**Do not skip the `.gdignore`!** Godot would otherwise try to import the virtual environment.

[Git LFS]: https://git-lfs.com

## Running

`$GODOT --path .` starts at the main menu (at the very first start, with the choice of the language first; delete `language.cfg` in the user data folder to see it again). The options after `--`:

* `--no-camera`: forbid the camera (then the hook can not move),
* `--synthetic-pose`: a made-up body in the push-up position, holding still, instead of the camera, to try the plumbing,
* `--saves=user://other_saves` and `--settings=user://other.cfg`: keep the saves and the settings elsewhere,
* `--mute`: start without sound, `--no-music`: without the music (M switches the music, S the effects anytime),
* `--high-contrast`, `--reduced-motion`, `--no-mirror`, `--sensitivity=<0.25 to 2>`, `--dead-zone=<0.05 to 0.4>`: there is no settings screen, so these are chosen here,
* `--windowed` (of Godot, before `--`): run in a window instead of full screen,
* `--log-pose` or `--log-pose=<lines a second>` (10 by default): log the body pose (see below).

The instruction (DESIGN.md, 7) plays on its own with `$GODOT --path . scenes/instruction/instruction.tscn -- --no-camera` (it goes on to the city map, which goes back to the main menu without a game). To look at it frame by frame, render it to PNGs with Godot's movie maker (a frame every half second; about 180 MB):

```
$GODOT --path . scenes/instruction/instruction.tscn --windowed --resolution 960x540 --fixed-fps 2 --write-movie /tmp/instruction/f.png --quit-after 260 -- --no-camera
```

## The pose log

To find the bugs of the body controls without recording any pictures (a recording is too heavy for the disk), start the game with `-- --log-pose`.
On the build site, the game then writes lines starting with `POSE ` with one JSON object each: the key points (as the camera sees them, normalized, with their confidence), the measures (`h`, `bend`, the lifts, the shoulder width), the smoothed signal, the velocity of the hook, the dip, the neutral lean, the phases of the hand gestures, the input state and the events (gestures, dips), the events always at once.
They go to the standard output and to Godot's log file (`~/.local/share/godot/app_userdata/Baugenossen/logs/godot.log` on Linux). Then:

```
python3 dev/pose/analyze_pose_log.py godot.log --csv pose.csv
```

prints, for each screen, the sample rate, the stale frames, the joints with low confidence, the time frozen and lost, the gestures started, completed and cancelled (many cancelled ones hint at false triggers), any hook movement while a gesture pends (a bug), the range of each measure and the jumps of key points; the CSV has every sample for a plot. It reads gzipped logs (`.gz`), too.
Log only with the player's consent; the log has no pictures, but it is a record of their movements.

With their consent, keep a log of real players for the tests in `dev/test_data/<date>-<who>/`: `pose.log.gz` (only the lines starting with `POSE `, gzipped, in Git LFS: `grep '^POSE ' godot.log | gzip -9 > pose.log.gz`), a `README.md` (who played what, and what is in it) and an `expected.json` (`{"push_ups": <the least number of push-ups to the ground>}`). `tests/godot/test_pose_logs.gd` replays every one of them through the controls, and `dev/pose/replay_pose_log.gd` replays one to look at it:

```
$GODOT --headless --path . --script dev/pose/replay_pose_log.gd -- dev/test_data/<dir>/pose.log.gz --every=5
```

The camera starts with the game (not in headless runs). The hook moves only with the body, without any calibration: the measures mean the same for every player. The keyboard and the mouse help with everything else, never with the hook. In the menus, the hand cursor (`scenes/hand_cursor/`, the autoload `HandCursor`, from Steppe Rescue) follows a raised hand, found by the hand detector (YOLOX) of the vision, sticks to the buttons and clicks them after two seconds; it works with every ordinary Godot button, and the screens use big ◀/▶ choosers (`Chooser`) instead of drop-down lists, which a hand can not open.

## Checks before a pull request

```
venv/bin/python dev/continuous_integration/precommit.py --overwrite
```

This formats (gdformat, `dotnet format`, black), lints (gdlint), runs the .NET tests, builds the C# part, imports the project, type-checks every GDScript and runs the Godot tests (`tests/godot/test_*.gd`). Without `--overwrite`, it only checks the formatting.

The Godot tests:

* `test_construction.gd`: edges, footprints, layers, atomic placement, support chains and floating cycles, overhangs, undo/redo, protected parts, windows, moves, mass, serialization;
* `test_missions.gd`: rooms and doors, roof gaps, stairs, green area, distinct-room matching, unknown objective types, and every initial mission with several valid layouts (`sample_builds.gd`) and the failures of DESIGN.md, 11, M2;
* `test_progression.gd`: missions open in order, every mission solvable, completions once, the parts of the levels (take, give back, every level gives enough for its sample solutions), the gratitude, the gifts and the titles of the book;
* `test_persistence.gd`: roundtrip, incomplete sites, backup after corruption, unknown versions, migration, invalid values, a completion counts once after a restart;
* `test_pose_logs.gd`: the pose logs of real players in `dev/test_data/` (tracked, push-ups to the ground, a clear lean moves the hook, also after a lost tracking, the hook goes fast to both sides alike, the leans named in a recording's `expected.json` move the hook, the background moves nothing, the bottom line of the push-up drawn with straight arms shows where the shoulders are when the hook reaches the ground);
* `test_input.gd`: synthetic pose sequences: neutral, the lean, dips, tracking loss, reacquisition, the catalogue, concurrent confirms, dwell;
* `test_body_loop.gd`: plays the tutorial with a synthetic body (leaning, going down and up: grabbing in the yard, putting down, lifting up again, giving back, solving the puzzle; losing the body and coming back low, which goes on by itself and puts nothing down; putting down the wall lifted from its tall card), and checks that neither the keys nor the mouse move the hook; `test_hand_cursor.gd`: the dwell clicks, toggles, disabled and scrolled-away buttons, and scrolling;
* `test_screens.gd`: starts every screen; `test_localization.gd`: the translation coverage.

Run one with `$GODOT --headless --fixed-fps 60 --path . --script tests/godot/test_missions.gd`. The tests write only into `user://tests/`.

While the tests play the game, they check its contracts (design by contract, in the tests only, so that the game never pays for them): `tests/godot/contracts/contract_book.gd` holds the invariants of the build site, checked after every frame of the tutorial played with the synthetic body (`test_body_loop.gd`) and of the residents moving in (`test_residents.gd`), e.g., no part is ever lost between the yard, the site and the hook, the grid's slots belong to their parts, the hook never moves while paused or solved and never sinks below what is under it, the checklist is the evaluation of the site, a solved level is saved; and those of every screen (`test_screens.gd`), e.g., no placeholder is left in a text, no English text in another language, no two buttons closer than 24 pixels, every screen but the build site fits on the screen. Both are measured on the screen the game is designed for, 1280 × 720 (`game_fixture.gd` sets it, and a contract checks it): a headless window is only 64 × 64 pixels, which the stretch "expand" turns into a screen of 1280 × 1280, where a screen too tall for 1280 × 720 would still fit. A test fails on every broken contract, with the frame where it broke. When you add a rule to the game, add its contract there.

## Screenshots

To review the screens and the placeholder art without playing (needs a display, or `xvfb-run`):

```
xvfb-run -a $GODOT --path . --audio-driver Dummy --resolution 1280x720 \
    --script dev/screenshots/take_screenshots.gd -- /tmp/shots
```

## Recording

To record yourself playing, e.g., for the GIF of the README, on GNOME (Wayland). GNOME's recording gets no frames of a game in exclusive full screen (`window/size/mode=3`), and Godot ignores `--windowed` then. So copy `dev/recording/override.cfg` next to the Godot executable (Godot reads it for every project, so delete it again if you don't want this elsewhere): it keeps the game out of exclusive full screen and on top of the other windows. Then start the game through XWayland, where "on top" works:

```
cp dev/recording/override.cfg "$(dirname "$GODOT")/"
$GODOT --display-driver x11 --path .
python3 dev/recording/record_screen.py ~/Videos/baugenossen.mkv 120
```

`record_screen.py` records the screen through Mutter's ScreenCast API with GStreamer (`apt install python3-gi gstreamer1.0-pipewire gstreamer1.0-plugins-ugly`) at 640 x 360 and 15 frames a second, for the given seconds or until Ctrl+C. The GIF of the README, `docs/baugenossen.gif` (`docs/` has a `.gdignore`), is the part from the 23rd to the 94th second, three times faster, at 8 frames a second and without dithering (about 6.5 MB; the camera picture in the corner changes in every frame and costs the most):

```
ffmpeg -ss 23 -to 94 -i ~/Videos/baugenossen.mkv -vf "setpts=PTS/3,fps=8,split[a][b];[a]palettegen=max_colors=128:stats_mode=diff[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" docs/baugenossen.gif
```

## Sounds and music

The effects are cut from CC0 recordings on Freesound, listed in `dev/sounds/sources.json` (the recording, its author, and the cut in seconds); a loop is cross-faded at its seam. The music is listed in `dev/music/sources.json`: CC0 and public-domain MIDI files from Wikimedia Commons, rendered with our own synthesized instruments (no sound font). The `.ogg` files (and the `.mid` files) are in the repository; you need this only to change them (sox with Vorbis, e.g., `apt install sox libsox-fmt-all`, and NumPy from `dev/requirements.txt`):

```
venv/bin/python dev/sounds/cut_sounds.py [name ...]
venv/bin/python dev/music/fetch_music.py [slug ...]
venv/bin/python dev/music/render_music.py [slug ...]
```

Both scripts check on the page that each source is still under its license. List every new sound and song in THIRD_PARTY_NOTICES.md. `scenes/sound/sounds.gd` (the autoload `Sounds`) plays `assets/sounds/<name>.ogg` and shuffles the songs of `assets/music/`; a missing file is skipped.

## Content

* **A part**: add it to `data/parts.json` (the layer, the footprint, the tags, the support rule, the requirements for advanced parts), its name and description in English (run `dev/translations/extract.py` afterwards), and its sprite `assets/parts/<visual_id>.png` (see "Sprites"; `PartArt.draw_part` draws a placeholder for a part without one).
* **A mission**: add it to `data/missions.json` with only implemented objective types (see `Objectives.TYPES`), its texts in English (run `dev/translations/extract.py` afterwards), and at least two sample solutions and the failures to `tests/godot/sample_builds.gd` and `test_missions.gd` before making it selectable (DESIGN.md, 5.4).

## Packaging

`export_presets.cfg` exports the game for Linux, Windows and macOS into `build/` (ignored by Git), with the icon; it needs the export templates of Godot 4.6.2 .NET (Editor → Manage Export Templates). Package with:

```
venv/bin/python dev/package.py
```

Pass `--platforms` to package only some, e.g., `--platforms linux`.
The script exports the presets, adds `LICENSE`, `THIRD_PARTY_NOTICES.md` and the licenses of Godot and the fonts (`licenses/`), of the models and of ONNX Runtime to every package, and copies the camera extension next to the Windows executable: Godot 4.6 has no camera on Windows, and the game loads the extension from there itself (see `addons/CameraServerExtension/CameraServerExtension.gdextension` and `VisionService.StartCameraExtension`).
Export with the script rather than from the editor, or the Windows package has no camera.
It fails if Godot reports an error (Godot exits with zero even if it fails to build the C# part) or a package misses ONNX Runtime.
It zips every package into `dist/baugenossen-<version>-<platform>.zip` (ignored by Git), with the version from `config/version` of `project.godot`.

The data files (`data/*.json`) are not resources, so the presets include them explicitly. Godot writes the icon into the Windows executable itself (no rcedit needed). The macOS app asks for the camera with `privacy/camera_usage_description`; `dev/package.py` signs it only ad hoc, and the publishing signs and notarizes it (see "Releasing").

On Linux, install an export for yourself with its launcher in the applications menu (`dev/packaging/linux/baugenossen.desktop`, with the paths filled in) and the icon in the icon theme:

```
dev/packaging/linux/install.sh [<folder of the export>]   # default: build/linux; into ~/.local/share
dev/packaging/linux/install.sh --uninstall
```

The launcher groups the game's window by its class, `Baugenossen` (Godot sets it to the project's name).

## Releasing

1. Bump `config/version` in `project.godot` and `application/short_version` and `application/version` of the macOS preset in `export_presets.cfg`.
2. Publish a GitHub release with the tag `v<version>` (e.g., `v1.0.0`).
   The workflow `.github/workflows/publish.yaml` packages the game and attaches the zips to the release (`dev/package.py --upload <tag>`, which fails if the tag does not match the version).
   Then it signs the macOS app with the Developer ID of Dinamika Games, notarizes it with Apple, staples the ticket and replaces the macOS zip of the release with it, with the shared workflow `notarize-macos.yml` of [dinamika-games/.github](https://github.com/dinamika-games/.github) (the certificate and the API key are secrets of the organization).

Run the workflow by hand (Actions, Publish, Run workflow) without a tag for a dry run: it only uploads the zips as the artifact `packages` of the run, and the notarized macOS zip as `packages-notarized`.

## Sprites

The sprites are painted by ChatGPT (image generation) from our prompts, and cut into the game's sprites by scripts in `dev/sprites/` (numpy, OpenCV and Pillow from `dev/requirements.txt`; inkscape renders the SVG references of the prompts):

```
venv/bin/python dev/sprites/write_sprite_prompts.py [<folder>]   # the prompts, one folder each
venv/bin/python dev/sprites/write_worker_prompt.py [<folder>]    # the helmet and the vest
venv/bin/python dev/sprites/write_look_prompts.py [<folder>]     # the earned looks: master's helmet, neckerchief, flower, patch
venv/bin/python -I dev/sprites/cut_sprites.py [<folder of the paintings>] [--only <id> ...] [--sheet <png>]
venv/bin/python -I dev/sprites/cut_worker.py [<folder of the paintings>] [--preview <png>]
venv/bin/python -I dev/sprites/cut_worker.py --looks [<folder of the paintings>]   # the earned looks (LOOK_PAINTINGS)
venv/bin/python -I dev/sprites/cut_ground.py [<folder of the paintings>] [--sheet <png>]   # the tiles of the ground
```

* The prompts go to `~/Downloads/baugenossen/` by default: one folder per prompt with the prompt (`prompt.md`), a layout of the sheet and a reference per sprite (at most 20 files, as ChatGPT takes at most 20 attachments). The references are drawn after the placeholder art at 128 pixels per cell, so the proportions match the footprints.
* `dev/sprites/sprites.json` says where each sprite is in which painting (the file name, a point on the sprite), its size and how it fills its box; `cut_sprites.py` keys out the faint glow which ChatGPT paints around the pieces and saves the sprites at 64 pixels per cell (the screen-sized pictures at full size): `assets/parts/<visual_id>.png` (with `<visual_id>_<n>.png` for the colour variants, e.g., the back walls and the trees) and `assets/sprites/<id>.png`. `--sheet` writes a contact sheet to look at.
* The worker's helmet and vest over the camera picture are painted over grey templates of the player in four push-up views, with black dots on the key points (`dev/sprites/worker_templates.py`). `cut_worker.py` aligns each painted panel to its template by the dots, keys out the magenta, the grey and the dots, splits the helmet from the vest and writes `assets/sprites/worker/` with the key points of each view (`anchors.json`), which `WorkerOutfit` maps onto the player. `--preview` cuts all the paintings into a contact sheet, to choose the best panel per view in `CHOSEN`. The upright view is painted alone (`12_webcam_upright`); list its painting in `UPRIGHT_PAINTINGS`.
* The ground is cut by `cut_ground.py` from paintings of one tile each (a side cut of the turf and the soil, 2:1), listed in `PLAIN` (`ground_tile`, `ground_tile_<n>`) and `FINDS` (`ground_find`, `ground_find_<n>`: a fossil or something lost in the soil). It lines up the turf of all tiles, fades their left and right edges into one shared strip of soil (so any tile fits next to any other) and their bottom into the plain soil below (`SOIL`, also in `site_view.gd`). The site shows a find in about every other tile, never two side by side.
* The office's backdrop, cork board and note paper come from the prompts `16_office_backdrop` and `17_office_board_note` (the screen-sized pictures at scale 1.0). The pin of the note stays in the middle of its top edge, so the note stretches only a little.
* The icon of the game (`icon.png` for the window and Linux, `icon.ico` for the Windows executable, `icon.icns` for the macOS app) is composed of the sprites: the crane lowers the last piece of roof onto a small house. After changing the sprites, compose it again with `venv/bin/python -I dev/sprites/make_icon.py`.
* The globe of the language (`assets/icons/globe.svg`, as on a television) is not painted but drawn by hand as SVG, in white: the buttons tint it in their ink.
* After new sprites, import them (`$GODOT --headless --path . --import`) and look at them with the screenshots. A missing sprite falls back to the placeholder drawing (`Sprites` returns null). Record the provenance in THIRD_PARTY_NOTICES.md.

## Handwriting

The residents write their notes in their own hand (`hand` in `data/residents.json`; the hands are `Handwriting.HANDS` in `scenes/ui/handwriting.gd`, the fonts are in `assets/fonts/` with their licenses in `licenses/fonts/`). Show a handwritten text with `HandwrittenLabel.make(text, hand, size)`: it is a `Label`, so its text, its size and its wrapping work as usual, but it writes every letter with a little wobble. A new hand must write every letter of Latin with its accents and of Russian and Serbian Cyrillic (`tests/godot/test_handwriting.gd` checks it); set `"serbian": true` only if the font has the Serbian `locl` forms (check with fontTools: the `cyrl:SRB` language system in its GSUB). List a new font in THIRD_PARTY_NOTICES.md and the credits.

Arabic, Hindi, Chinese, Japanese and Korean are written in Noto fonts (`assets/fonts/Noto*.ttf`), which the default font and the hands fall back on in that language only (`scenes/ui/script_fonts.gd`: a font of every script at once would make every line taller). Without them Godot would search the system fonts for every text, which is slow, and show nothing where there is none. The Chinese, Japanese and Korean fonts are cut down to the characters of their translations; `dev/translations/check.py` fails when a translation uses a character which its font lacks. Then fetch the fonts again (fontTools from `dev/requirements.txt`; the downloads are kept in `.cache/fonts/`):

```
venv/bin/python dev/fonts/fetch_fonts.py
```

## Translations

The game is written in English and translated with gettext: `translations/<code>.po` for every language of `translations/languages.json` (German, French, Italian, Spanish, Bosnian/Croatian/Serbian as one translation in Latin script (`sh`), Albanian, Turkish, Russian, Arabic, Hindi, Chinese, Japanese and Korean).

* **In the code,** every text a player sees goes through `tr("...")` with the whole sentence and named placeholders, filled by `Grammar.format(tr("Lift {part} up again: do a push-up."), {"part": name})`. Never glue a sentence together from pieces, and keep the literal in one piece (the extraction reads it from the code). A comment `# TRANSLATORS: ...` right above the call reaches the translators, e.g., `# TRANSLATORS: a button, at most 20 characters` (the check enforces the limit).
* **Messages with an ID** (the reasons of the placement, the hints, the messages of the saves, the ranks, the input states) live in `Texts.MESSAGES` (`scenes/languages/texts.gd`) and are shown with `Texts.of(id)`; the long texts live there, too.
* **The content** in `data/*.json` holds English texts in the fields `name`, `description`, `title`, `brief`, `thanks` and `text`, translated when shown (`tr(definition.name)`).
* **Collect the messages** after changing texts:

  ```
  venv/bin/python dev/translations/extract.py
  ```

  This updates `translations/messages.pot` and merges it into every `.po` file, keeping the existing translations.
* **Numbers and gender:** a translation may agree a word with a number, `{count} {count|Sitz|Sitze}` (by the plural rule of the language, see `Grammar.plural_index`), and follow the builder's gender, `{builder|Baumeister|Baumeisterin}` (constructor, constructrice); see `scenes/languages/grammar.gd`.
* **The forms of a part's name:** where a sentence needs the article or a case of a part's name, write `{part@acc}` and give every part its forms in the entry of its name with the context `grammatical forms`: `nom=die Holzwand|acc=die Holzwand|dat=der Holzwand` (name the forms as you like; `check.py` makes sure every part has every form your sentences use). Pass the English name to `Grammar.format` (`{"part": part.name}`, not `tr(part.name)`), so that its forms can be found.
* **Lists** are joined by `Texts.of("LIST_SEPARATOR")` (", " in English).
* **The residents' genders** (`gender` in `data/residents.json`) are written into the comments of their texts by `extract.py`.
* **Translate** the `.po` files with any PO editor (e.g., Poedit). A new translation stays marked *fuzzy* until a native speaker reviewed it in the game; the game shows it anyway. Review with `$GODOT --path . -- --lang=de`.
* **Add a language** with one entry in `translations/languages.json` (its code and its name in itself), run `extract.py`, set the `Plural-Forms` header of the new `.po` file, and add its plural rule to `Grammar.plural_index` if it is not "one and other".
* **Check that the screens fit** in a language (e.g., after translating it): `$GODOT --headless --fixed-fps 60 --path . --script tests/godot/test_screens.gd -- --locales=fr` (without `--locales`, every language).
* **Check** the placeholders and the coverage (`--verbose` lists the open messages):

  ```
  venv/bin/python dev/translations/check.py --verbose
  ```

The pre-commit checks run both: they fail if the translation files are out of date or a translation breaks a placeholder.

## Commit messages

We follow Chris Beams' [guidelines on commit messages](https://chris.beams.io/posts/git-commit/).
