extends "res://tests/godot/godot_test.gd"
## Check the save files (DESIGN.md, 10): a save goes through a temporary file
## which is renamed, the previous good save is kept as the backup (a damaged
## one never replaces it), an unknown version is preserved and locks the
## repository, a damaged save falls back to the backup, setting a save aside
## keeps it, the migration of the old versions, and the checks of the values
## on load. The test writes only into its own temporary directory.

var directory := ""


func _run() -> void:
    directory = "user://tests/save_repository_%d" % Time.get_ticks_usec()
    _test_first_save()
    _test_backup()
    _test_damaged_save_is_no_backup()
    _test_locked()
    _test_load_states()
    _test_set_aside()
    _test_migrate()
    _test_unicode()


func _repository(name: String) -> SaveRepository:
    return SaveRepository.new(directory.path_join(name))


func _read(file_path: String) -> Variant:
    return Json.parse(FileAccess.get_file_as_string(file_path))


func _write(file_path: String, text: String) -> void:
    DirAccess.make_dir_recursive_absolute(file_path.get_base_dir())
    var file := FileAccess.open(file_path, FileAccess.WRITE)
    file.store_string(text)
    file.close()


func _test_first_save() -> void:
    var repository := _repository("first")
    check_equal(repository.path(), directory.path_join("first/baugenossen_save.json"), "the path")
    check_equal(repository.backup_path(), repository.path() + ".bak", "the backup next to it")
    check(not repository.exists(), "there is no save at first")
    check_equal(repository.load_save()["status"], "missing", "so nothing loads")
    var data := {"revision": 1, "progress": {"completed_missions": []}}
    check_equal(repository.save(data), OK, "the first save works")
    check(repository.exists(), "then there is a save")
    check(not FileAccess.file_exists(repository.path() + ".tmp"), "without a temporary file left")
    check(not FileAccess.file_exists(repository.backup_path()), "and without a backup yet")
    var saved: Variant = _read(repository.path())
    check(saved is Dictionary, "the save is a JSON object")
    if saved is Dictionary:
        check_equal(int(saved["schema_version"]), SaveRepository.SCHEMA_VERSION, "with its version")
        check_equal(int(saved["revision"]), 1, "and the data")
    check(not data.has("schema_version"), "the caller's data is not changed")
    var loaded := repository.load_save()
    check_equal(loaded["status"], "ok", "the save loads")
    check_equal(int(loaded["data"]["revision"]), 1, "with its data")
    check_equal(repository.last_message, "", "without a message")


func _test_backup() -> void:
    var repository := _repository("backup")
    for revision in [1, 2, 3]:
        check_equal(repository.save({"revision": revision}), OK, "save %d works" % revision)
    var main: Dictionary = _read(repository.path())
    var backup: Dictionary = _read(repository.backup_path())
    check_equal(int(main["revision"]), 3, "the save is the newest")
    check_equal(int(backup["revision"]), 2, "the backup the one before")
    var files := DirAccess.get_files_at(directory.path_join("backup"))
    check_equal(files.size(), 2, "only the save and its backup are there: %s" % [files])


func _test_damaged_save_is_no_backup() -> void:
    var repository := _repository("damaged")
    repository.save({"revision": 1})
    repository.save({"revision": 2})
    _write(repository.path(), "{ broken")
    check_equal(repository.save({"revision": 3}), OK, "saving over a damaged save works")
    check_equal(int(_read(repository.path())["revision"]), 3, "the new save is written")
    check_equal(
        int(_read(repository.backup_path())["revision"]),
        1,
        "the damaged one never becomes the backup"
    )
    _write(repository.path(), "[1, 2]")
    repository.save({"revision": 4})
    check_equal(
        int(_read(repository.backup_path())["revision"]), 1, "nor does a save which is no object"
    )


func _test_locked() -> void:
    var repository := _repository("locked")
    var text := JSON.stringify({"schema_version": SaveRepository.SCHEMA_VERSION + 1, "x": 1})
    _write(repository.path(), text)
    var loaded := repository.load_save()
    check_equal(loaded["status"], "unknown_version", "a newer version is not loaded")
    check_equal(loaded["data"], {}, "and gives no data")
    check_equal(int(loaded["version"]), SaveRepository.SCHEMA_VERSION + 1, "but tells the version")
    check(repository.locked, "the repository locks itself")
    check_equal(repository.last_message, "SAVE_ERROR_UNKNOWN_VERSION", "and says why")
    check_equal(repository.save({"revision": 9}), ERR_FILE_CANT_WRITE, "saving is refused")
    check_equal(repository.last_message, "SAVE_ERROR_LOCKED", "and says why")
    check_equal(FileAccess.get_file_as_string(repository.path()), text, "the file is untouched")
    check(not FileAccess.file_exists(repository.backup_path()), "and no backup is made")

    var negative := _repository("negative")
    _write(negative.path(), JSON.stringify({"schema_version": -1}))
    check_equal(negative.load_save()["status"], "unknown_version", "a negative version is unknown")
    check(negative.locked, "and locks, too")

    var unlocked := _repository("locked")
    unlocked.locked = false
    var reloaded := unlocked.load_save()
    check(unlocked.locked, "loading again locks again")
    check_equal(reloaded["status"], "unknown_version", "with the same answer")


func _test_load_states() -> void:
    var only_backup := _repository("only_backup")
    _write(only_backup.backup_path(), JSON.stringify({"schema_version": 2, "revision": 5}))
    check(only_backup.exists(), "a backup alone counts as a save")
    var recovered := only_backup.load_save()
    check_equal(recovered["status"], "recovered", "the backup is loaded")
    check_equal(int(recovered["data"]["revision"]), 5, "with its data")
    check_equal(only_backup.last_message, "SAVE_RECOVERED_FROM_BACKUP", "and the player is told")
    check(not only_backup.locked, "a recovered save can be saved again")

    var not_object := _repository("not_object")
    _write(not_object.path(), "[1, 2, 3]")
    check_equal(not_object.load_save()["status"], "corrupt", "a save which is no object is damaged")
    check(not_object.locked, "and is never overwritten")
    check_equal(not_object.last_message, "SAVE_ERROR_CORRUPT", "with a message")

    var newer_backup := _repository("newer_backup")
    _write(newer_backup.path(), "nonsense")
    _write(newer_backup.backup_path(), JSON.stringify({"schema_version": 7}))
    check_equal(
        newer_backup.load_save()["status"], "unknown_version", "a newer backup is not loaded"
    )
    check(newer_backup.locked, "and nothing is overwritten")

    var empty := _repository("empty")
    _write(empty.path(), "")
    check_equal(empty.load_save()["status"], "corrupt", "an empty save is damaged")

    var old := _repository("old")
    _write(old.path(), JSON.stringify({"character": {"completed_missions": ["place_to_sit"]}}))
    var migrated := old.load_save()
    check_equal(migrated["status"], "ok", "an old save loads")
    check_equal(
        migrated["data"]["progress"]["completed_missions"], ["place_to_sit"], "migrated on load"
    )
    check_equal(
        int(migrated["data"]["schema_version"]), SaveRepository.SCHEMA_VERSION, "to the version"
    )


func _test_set_aside() -> void:
    var repository := _repository("aside")
    _write(repository.path(), "damaged")
    _write(repository.backup_path(), "damaged too")
    repository.load_save()
    check(repository.locked, "a damaged save locks")
    var kept := repository.set_aside()
    check(kept.begins_with(repository.path() + ".kept_"), "setting aside renames it: %s" % kept)
    check_equal(FileAccess.get_file_as_string(kept), "damaged", "and keeps it")
    check(not repository.locked, "the repository is free again")
    check(not repository.exists(), "with no save in the way")
    check_equal(repository.save({"revision": 1}), OK, "a new game can be saved")
    var kept_files := 0
    for name in DirAccess.get_files_at(directory.path_join("aside")):
        if ".kept_" in name:
            kept_files += 1
    check_equal(kept_files, 2, "both damaged files are kept")
    check_equal(_repository("nothing").set_aside(), "", "with nothing to set aside, nothing")


func _test_migrate() -> void:
    var version_one := {
        "schema_version": 1,
        "character": {"name": "Ana", "completed_missions": ["place_to_sit", "first_home"]},
        "sites": {"place_to_sit": {"instances": []}, "first_home": {"instances": [], "next_id": 3}},
    }
    var migrated := SaveRepository.migrate(version_one)
    check_equal(int(migrated["schema_version"]), 2, "version 1 migrates to 2")
    check(not migrated.has("character"), "without the character")
    check(not migrated.has("sites"), "the sites move")
    check_equal(
        migrated["progress"],
        {"completed_missions": ["place_to_sit", "first_home"], "fulfilled_wishes": []},
        "the completions stay"
    )
    check_equal(migrated["missions"].size(), 2, "every site is a mission's site")
    check_equal(
        migrated["missions"]["first_home"],
        {"site": {"instances": [], "next_id": 3}, "status": "in_progress"},
        "in progress"
    )
    check(version_one.has("character"), "the original record is not changed")

    var both := SaveRepository.migrate(
        {"character": {"completed_missions": ["x"]}, "progress": {"completed_missions": ["y"]}}
    )
    check_equal(both["progress"]["completed_missions"], ["y"], "an existing progress wins")
    var current := {"schema_version": 2, "progress": {"completed_missions": []}, "missions": {}}
    check_equal(SaveRepository.migrate(current), current, "the current version stays as it is")
    var bare := SaveRepository.migrate({})
    check_equal(int(bare["schema_version"]), 2, "an empty record migrates")
    check_equal(
        bare["progress"], {"completed_missions": [], "fulfilled_wishes": []}, "to an empty progress"
    )


func _test_unicode() -> void:
    var repository := _repository("unicode")
    var data := {"note": "Žofie baut 🚧 für Ōtsuka", "revision": 1}
    repository.save(data)
    check_equal(
        repository.load_save()["data"]["note"], "Žofie baut 🚧 für Ōtsuka", "Unicode survives"
    )
