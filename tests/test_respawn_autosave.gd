extends SceneTree

const MAIN_SCENE := preload("res://scenes/main.tscn")
const STORE_SCRIPT := preload("res://scripts/checkpoint_store.gd")
const TEST_SAVE_PATH := "user://shattered_duat_respawn_autosave_test.json"

var failures: Array[String] = []

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    _cleanup_test_files()
    var game := MAIN_SCENE.instantiate() as Node3D
    if game == null:
        _fail("Main scene did not instantiate as Node3D")
        _finish()
        return
    root.add_child(game)
    await process_frame
    await physics_frame

    var player := game.get("player") as CharacterBody3D
    var original_companions: Array = game.get("companions").duplicate()
    if player == null or original_companions.size() != 2:
        _fail("Gameplay scene must provide Kain and two guardians")
        game.queue_free()
        await process_frame
        _finish()
        return

    player.set_physics_process(false)
    game.set_process(false)
    for enemy_value in game.get("enemies"):
        var enemy := enemy_value as CharacterBody3D
        if enemy != null:
            enemy.set_physics_process(false)
    for companion_value in original_companions:
        var companion := companion_value as CharacterBody3D
        if companion != null:
            companion.set_physics_process(false)

    game.set("checkpoint_store", STORE_SCRIPT.new(TEST_SAVE_PATH))
    game.call("start_game")
    game.set("ash_shard_count", 7)
    player.health = 10.0
    var fallen := original_companions[0] as CharacterBody3D
    fallen.call("take_damage", 500.0)
    await process_frame

    var store = STORE_SCRIPT.new(TEST_SAVE_PATH)
    var before_respawn: Dictionary = store.call("load_payload")
    var saved_fallen_before: Array = before_respawn.get("fallen_companion_slots", [])
    var saved_companions_before: Array = before_respawn.get("companions", [])
    _expect(bool(game.call("_is_valid_checkpoint_data", before_respawn)), "The pre-respawn checkpoint should be valid")
    _expect(is_equal_approx(float(before_respawn.get("player_health", -1.0)), 10.0), "The preceding checkpoint should still contain Kain's low health before rescue")
    _expect(saved_fallen_before.size() == 1 and saved_companions_before.size() == 1, "The pre-respawn checkpoint should preserve the mixed living and fallen roster")
    _expect(int(before_respawn.get("ash_shard_count", -1)) == 7, "The pre-respawn checkpoint should retain the current shard balance")

    player.call("take_damage", 12.0)
    await process_frame
    var after_respawn: Dictionary = store.call("load_payload")
    var saved_fallen_after: Array = after_respawn.get("fallen_companion_slots", [])
    var saved_companions_after: Array = after_respawn.get("companions", [])
    var shrine_y := float(game.call("ground_height_at", 0.0, 27.0)) + 0.15
    _expect(bool(game.call("_is_valid_checkpoint_data", after_respawn)), "The respawn autosave should produce a valid checkpoint")
    _expect(is_equal_approx(float(after_respawn.get("player_health", -1.0)), float(player.get("max_health"))), "The respawn autosave should persist Kain at full recovery health")
    _expect(is_equal_approx(float(player.get("health")), float(player.get("max_health"))), "Kain should retain the established full-health recovery")
    _expect(player.global_position.distance_to(Vector3(0.0, shrine_y, 27.0)) < 0.02, "Kain should remain at the established recovery point")
    _expect(is_equal_approx(float(player.get("respawn_protection_time")), 1.8), "The recovery protection duration should remain unchanged")
    _expect(saved_fallen_after == saved_fallen_before and saved_companions_after.size() == saved_companions_before.size(), "The respawn autosave should preserve the fallen and living guardian roster")
    _expect(int(after_respawn.get("ash_shard_count", -1)) == 7, "The respawn autosave should not alter shard balance")

    for audio_value in game.find_children("*", "AudioStreamPlayer3D", true, false):
        var audio_player := audio_value as AudioStreamPlayer3D
        if audio_player != null:
            audio_player.stop()
            audio_player.queue_free()
    for frame_index in range(90):
        await process_frame
    game.queue_free()
    await process_frame
    _finish()

func _expect(condition: bool, message: String) -> void:
    if not condition:
        _fail(message)

func _fail(message: String) -> void:
    failures.append(message)

func _finish() -> void:
    _cleanup_test_files()
    if failures.is_empty():
        print("RESPAWN_AUTOSAVE_TESTS=PASS")
        quit(0)
        return
    for failure in failures:
        push_error(failure)
    print("RESPAWN_AUTOSAVE_TESTS=FAIL count=%d" % failures.size())
    quit(1)

func _cleanup_test_files() -> void:
    for suffix in ["", ".tmp", ".bak"]:
        var absolute_path := ProjectSettings.globalize_path(TEST_SAVE_PATH + suffix)
        if FileAccess.file_exists(absolute_path):
            DirAccess.remove_absolute(absolute_path)
