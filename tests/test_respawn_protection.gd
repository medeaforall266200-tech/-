extends SceneTree

const MAIN_SCENE := preload("res://scenes/main.tscn")
const STORE_SCRIPT := preload("res://scripts/checkpoint_store.gd")
const TEST_SAVE_PATH := "user://shattered_duat_respawn_protection_test.json"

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
    if player == null:
        _fail("The gameplay scene must provide Kain")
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
    for companion_value in game.get("companions"):
        var companion := companion_value as CharacterBody3D
        if companion != null:
            companion.set_physics_process(false)
    game.set("checkpoint_store", STORE_SCRIPT.new(TEST_SAVE_PATH))
    game.call("start_game")

    player.health = 10.0
    player.call("take_damage", 12.0)
    var saved_payload: Dictionary = STORE_SCRIPT.new(TEST_SAVE_PATH).call("load_payload")
    var shrine_y := float(game.call("ground_height_at", 0.0, 27.0)) + 0.15
    _expect(is_equal_approx(float(player.get("health")), float(player.get("max_health"))), "Lethal damage should preserve the established full-health recovery")
    _expect(is_equal_approx(float(saved_payload.get("player_health", -1.0)), float(player.get("max_health"))), "The recovery should autosave Kain's restored health")
    _expect(player.global_position.distance_to(Vector3(0.0, shrine_y, 27.0)) < 0.02, "Kain should return to the established ash-gate recovery point")
    _expect(is_equal_approx(float(player.get("respawn_protection_time")), 1.8), "Recovery should start exactly 1.8 seconds of temporary protection")
    var guard_ring := player.get("respawn_guard_ring") as MeshInstance3D
    _expect(guard_ring != null and guard_ring.visible, "A visible ring should identify the protection window")

    player.call("take_damage", 25.0)
    _expect(is_equal_approx(float(player.get("health")), float(player.get("max_health"))), "Damage should be ignored during the recovery protection window")

    player.set("respawn_protection_time", 0.0)
    player.call("_update_respawn_guard_ring")
    player.call("take_damage", 8.0)
    _expect(is_equal_approx(float(player.get("health")), float(player.get("max_health")) - 8.0), "Ordinary incoming damage should resume unchanged after protection ends")
    _expect(guard_ring != null and not guard_ring.visible, "The protection ring should disappear when the window ends")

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
        print("RESPAWN_PROTECTION_TESTS=PASS")
        quit(0)
        return
    for failure in failures:
        push_error(failure)
    print("RESPAWN_PROTECTION_TESTS=FAIL count=%d" % failures.size())
    quit(1)

func _cleanup_test_files() -> void:
    for suffix in ["", ".tmp", ".bak"]:
        var absolute_path := ProjectSettings.globalize_path(TEST_SAVE_PATH + suffix)
        if FileAccess.file_exists(absolute_path):
            DirAccess.remove_absolute(absolute_path)
