extends RefCounted
## Point the Game and Settings autoloads at a temporary directory, so that the
## screen tests never touch the player's saves and settings, and show the
## screens on the screen the game is designed for (the contract book checks
## it): a headless window is only 64 x 64 pixels, which the stretch "expand"
## of project.godot turns into a screen of 1280 x 1280.

var directory := ""


func _init(tree: SceneTree, name: String) -> void:
    tree.root.size = Vector2i(
        ProjectSettings.get_setting("display/window/size/viewport_width"),
        ProjectSettings.get_setting("display/window/size/viewport_height")
    )
    directory = "user://tests/%s_%d" % [name, Time.get_ticks_usec()]
    DirAccess.make_dir_recursive_absolute(directory)
    var settings: Node = tree.root.get_node("Settings")
    settings.path = directory.path_join("settings.cfg")
    settings.load_settings()
    var game: Node = tree.root.get_node("Game")
    game.session = GameSession.new(game.content, SaveRepository.new(directory.path_join("saves")))
