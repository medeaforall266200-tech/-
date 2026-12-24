extends RefCounted

const DEFAULT_PATH := "user://shattered_duat_checkpoint.json"
const SCHEMA_VERSION := 1

var save_path := DEFAULT_PATH

func _init(path_override: String = DEFAULT_PATH) -> void:
    if not path_override.strip_edges().is_empty():
        save_path = path_override

func save_payload(payload: Dictionary) -> bool:
    if payload.is_empty():
        return false
    var directory_path := ProjectSettings.globalize_path(save_path.get_base_dir())
    var make_directory_result := DirAccess.make_dir_recursive_absolute(directory_path)
    if make_directory_result != OK and make_directory_result != ERR_ALREADY_EXISTS:
        return false

    var temporary_path := save_path + ".tmp"
    var backup_path := save_path + ".bak"
    var file := FileAccess.open(temporary_path, FileAccess.WRITE)
    if file == null:
        return false
    file.store_string(JSON.stringify({"schema_version": SCHEMA_VERSION, "payload": payload}))
    file.flush()
    file.close()

    var absolute_path := ProjectSettings.globalize_path(save_path)
    var absolute_temporary_path := ProjectSettings.globalize_path(temporary_path)
    var absolute_backup_path := ProjectSettings.globalize_path(backup_path)
    var moved_existing_save := false
    if FileAccess.file_exists(save_path):
        if FileAccess.file_exists(backup_path):
            DirAccess.remove_absolute(absolute_backup_path)
        if DirAccess.rename_absolute(absolute_path, absolute_backup_path) != OK:
            DirAccess.remove_absolute(absolute_temporary_path)
            return false
        moved_existing_save = true

    if DirAccess.rename_absolute(absolute_temporary_path, absolute_path) != OK:
        if moved_existing_save:
            DirAccess.rename_absolute(absolute_backup_path, absolute_path)
        DirAccess.remove_absolute(absolute_temporary_path)
        return false
    if FileAccess.file_exists(backup_path):
        DirAccess.remove_absolute(absolute_backup_path)
    return true

func load_payload() -> Dictionary:
    var payload := _load_payload_at(save_path)
    if not payload.is_empty():
        return payload
    return _load_payload_at(save_path + ".bak")

func _load_payload_at(path: String) -> Dictionary:
    if not FileAccess.file_exists(path):
        return {}
    var file := FileAccess.open(path, FileAccess.READ)
    if file == null:
        return {}
    if file.get_length() > 262144:
        file.close()
        return {}
    var contents := file.get_as_text()
    file.close()
    var parser := JSON.new()
    if parser.parse(contents) != OK:
        return {}
    var root_value: Variant = parser.data
    if typeof(root_value) != TYPE_DICTIONARY:
        return {}
    var root_data: Dictionary = root_value
    var version_value: Variant = root_data.get("schema_version", null)
    if (typeof(version_value) != TYPE_INT and typeof(version_value) != TYPE_FLOAT) or not is_finite(float(version_value)) or not is_equal_approx(float(version_value), float(SCHEMA_VERSION)):
        return {}
    var payload_value: Variant = root_data.get("payload")
    if typeof(payload_value) != TYPE_DICTIONARY:
        return {}
    return (payload_value as Dictionary).duplicate(true)
