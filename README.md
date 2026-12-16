# Baugenossen — A City Built Together

**Baugenossen is a nonviolent construction puzzle game played with push-ups: you work for a housing cooperative, and every level is a puzzle. The level gives you the parts and a few conditions which must hold; you take the parts with a crane you steer with your body, seen from the side, put them wherever you want, and lift them again to put them elsewhere.**

![Building "A Place to Sit": the crane, steered by the body, lifts a tree, grass and a bench from the yard and puts them down until the level is solved (three times faster than played)](docs/baugenossen.gif)

Every level is a problem, not a blueprint: a bench under a tree, a first home, a garden, a workshop.
The conditions are relations (e.g., two beds in a closed room which one can reach), so every level has many solutions, and any design that fulfils them counts.

See [DESIGN.md](DESIGN.md) for the design and [CONTRIBUTING.md](CONTRIBUTING.md) for how to run, test and develop the game.

**No network access.**
The game runs entirely on your computer and works offline.
The camera starts with the game; its pictures are processed locally, in memory, and are never saved nor sent anywhere.

## Download

Download the game for Linux, Windows or macOS from the [releases].
Unzip the package and start the game.
You need a webcam which supports 640x480; on Linux and Windows, preferably in the YUYV format.

Godot 4.6 has no camera on Windows, so the Windows package brings [CameraServerExtension] along.
The Windows executable is not signed: if Windows warns about an unknown publisher, click "More info" and "Run anyway".
The macOS package runs on the Intel and the Apple Silicon Macs, from macOS 11 on.
macOS asks for the permission to use the camera on the first start.
The app is signed and notarized, so macOS opens it without asking.

The packages for Windows and macOS are built, but not yet tested on those systems; please report any problems.

[CameraServerExtension]: https://github.com/j20001970/godot-cameraserver-extension

[releases]: https://github.com/dinamika-games/Baugenossen/releases

## Status

The game is playable from start to end:

* fourteen puzzle levels, from a bench under a tree to a first home, with residents who move in, thank you and give gifts,
* the construction model (grid, layers, placement, support, undo/redo, rooms, navigation),
* saving and resuming, with backups and migration,
* the body controls (no calibration: the lean from the shoulders over the elbows, the dips from how far the upper arms splay out; smoothing) on the RTMO and RTMPose models, and a hand cursor for the menus on the YOLOX hand detector,
* painted sprites for the parts, the crane, the residents and the screens,
* English and thirteen machine-made translations which wait for native speakers.

The sound effects are cut from CC0 recordings, and the music is work songs and the old songs of the journeymen on their Wanderschaft.

The body controls are tested only with synthetic pose sequences and a few pose logs so far, not yet with many players and cameras (see DESIGN.md, section 13).

## Controls

The game runs full screen and is played with the body: **the hook moves only when you move.** Go into your push-up position (or on your knees, hands on the floor) where the camera sees your shoulders and elbows; there is nothing to calibrate. Then:

* lean left and right to move the hook;
* go down and up to lower and raise the hook: straight arms hold it high, the bottom of a push-up brings it to the ground;
* lower the empty hook onto a part in the yard (on the left) to grab it;
* carry it over the site and go down until it sits: it is put there (a ghost shows where it lands);
* lower the empty hook onto a placed part to lift it up again, and put it elsewhere, or lower it onto the yard to give it back;
* when all the conditions hold, the puzzle is solved and the residents move in.

Your hands stay on the floor while you build. There is no helper and no keyboard control: the keyboard only pauses (**P**), and **Esc** twice quits.

In the menus, raise a hand: a hand cursor follows it, sticks to the buttons, and clicks a button when you hold it there for two seconds (a ring fills around the button). The mouse works, too.

**Sound:** press **M** to switch the music off and on, and **S** to switch the sound effects off and on.

## License

Baugenossen is licensed under the [MIT License](LICENSE).
The third-party components (e.g., Godot Engine, ONNX Runtime and the pose models) keep their own licenses; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
