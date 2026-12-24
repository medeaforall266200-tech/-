extends SceneTree

const STORE_SCRIPT := preload("res://scripts/checkpoint_store.gd")
const TEST_SAVE_PATH := "user://shattered_duat_checkpoint_storage_test.json"

var failures: Array[String] = []

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    _cleanup_test_files()
    var store: Object = STORE_SCRIPT.new(TEST_SAVE_PATH)
    _expect((store.call("load_payload") as Dictionary).is_empty(), "A missing checkpoint should load as an empty dictionary")
    _expect(bool(store.call("save_payload", {"marker": "first", "value": 7})), "A valid test payload should save")
    var first_payload: Dictionary = store.call("load_payload")
    _expect(str(first_payload.get("marker", "")) == "first" and int(first_payload.get("value", -1)) == 7, "A saved payload should round-trip unchanged")
    _expect(bool(store.call("save_payload", {"marker": "second"})), "A replacement payload should save atomically")
    var second_payload: Dictionary = store.call("load_payload")
    _expect(str(second_payload.get("marker", "")) == "second", "A replacement save should be the current checkpoint")
    _expect(not bool(store.call("save_payload", {})), "An empty checkpoint payload should be rejected")

    var backup_envelope := JSON.stringify({"schema_version": 1, "payload": {"marker": "backup"}})
    _write_raw_file(backup_envelope, ".bak")
    DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))
    var recovered_payload: Dictionary = store.call("load_payload")
    _expect(str(recovered_payload.get("marker", "")) == "backup", "A valid backup should recover when the primary save is absent")
    _write_raw_file("{broken primary")
    recovered_payload = store.call("load_payload")
    _expect(str(recovered_payload.get("marker", "")) == "backup", "A valid backup should recover when the primary save is corrupted")

    DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH + ".bak"))
    _write_raw_file("{not valid json")
    _expect((store.call("load_payload") as Dictionary).is_empty(), "Malformed JSON must not load as a checkpoint")
    _write_raw_file(JSON.stringify({"schema_version": 999, "payload": {"marker": "future"}}))
    _expect((store.call("load_payload") as Dictionary).is_empty(), "An unsupported schema version must not load")

    _cleanup_test_files()
    if failures.is_empty():
        print("CHECKPOINT_STORAGE_TESTS=PASS")
        quit(0)
        return
    for failure in failures:
        push_error(failure)
    print("CHECKPOINT_STORAGE_TESTS=FAIL count=%d" % failures.size())
    quit(1)

func _write_raw_file(contents: String, suffix: String = "") -> void:
    var file := FileAccess.open(TEST_SAVE_PATH + suffix, FileAccess.WRITE)
    if file == null:
        _fail("Could not open the isolated checkpoint test file")
        return
    file.store_string(contents)
    file.flush()
    file.close()

func _cleanup_test_files() -> void:
    for suffix in ["", ".tmp", ".bak"]:
        var absolute_path := ProjectSettings.globalize_path(TEST_SAVE_PATH + suffix)
        if FileAccess.file_exists(absolute_path):
            DirAccess.remove_absolute(absolute_path)

func _expect(condition: bool, message: String) -> void:
    if not condition:
        _fail(message)

func _fail(message: String) -> void:
    failures.append(message)
