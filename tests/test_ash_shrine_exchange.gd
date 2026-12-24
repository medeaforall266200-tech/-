extends SceneTree

const MAIN_SCENE := preload("res://scenes/main.tscn")
const STORE_SCRIPT := preload("res://scripts/checkpoint_store.gd")
const TEST_SAVE_PATH := "user://shattered_duat_shrine_exchange_test.json"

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
    var hud := game.get("hud") as CanvasLayer
    if player == null or hud == null:
        _fail("Main gameplay scene must provide Kain and the HUD")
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
    var shrine_position := Vector3(-6.0, float(game.call("ground_height_at", -6.0, 27.0)) + 0.1, 27.0)
    player.global_position = shrine_position
    player.health = 60.0
    game.set("ash_shard_count", 3)

    _expect(bool(game.call("is_player_near_ash_shrine")), "Kain at the camp plinth should be in shrine range")
    var hint := str(game.call("get_ash_shrine_hint"))
    _expect(hint.contains("H") and hint.contains("F") and hint.contains("3"), "The contextual prompt should explain local saving and the shard cost for F")
    hud.call("_process", 0.0)
    var hint_label := hud.get("shrine_hint_label") as Label
    _expect(hint_label != null and hint_label.visible and hint_label.text.contains("F"), "The HUD should display the shrine prompt when Kain is nearby")

    game.call("handle_interaction")
    _expect(int(game.get("ash_shard_count")) == 0, "A successful shrine exchange should spend exactly three shards")
    _expect(is_equal_approx(player.health, 95.0), "The shrine should restore 35 health when Kain is missing at least that much")
    var healed_payload: Dictionary = STORE_SCRIPT.new(TEST_SAVE_PATH).call("load_payload")
    _expect(int(healed_payload.get("ash_shard_count", -1)) == 0 and is_equal_approx(float(healed_payload.get("player_health", 0.0)), 95.0), "A successful F shrine exchange should automatically save the shard and health changes")

    game.set("ash_shard_count", 3)
    player.health = player.max_health
    game.call("handle_interaction")
    _expect(int(game.get("ash_shard_count")) == 3, "The shrine must not charge when health is already full")

    game.set("ash_shard_count", 2)
    player.health = 50.0
    game.call("handle_interaction")
    _expect(int(game.get("ash_shard_count")) == 2 and is_equal_approx(player.health, 50.0), "Insufficient shards must not spend currency or restore health")

    game.set("ash_shard_count", 3)
    player.global_position = Vector3(0.0, float(game.call("ground_height_at", 0.0, 27.0)) + 0.1, 27.0)
    game.call("handle_interaction")
    _expect(int(game.get("ash_shard_count")) == 3 and is_equal_approx(player.health, 50.0), "The shrine should not be usable outside its interaction radius")

    game.set("kill_count", 4)
    for enemy_value in game.get("enemies"):
        var enemy := enemy_value as Node3D
        if enemy != null:
            enemy.set("health", 0.0)
    game.set("boss_defeated", true)
    player.global_position = Vector3(0.0, float(game.call("ground_height_at", 0.0, -39.2)) + 5.8, -39.2)
    game.call("handle_interaction")
    _expect(bool(game.get("quest_complete")), "F should still complete the intro at the gate crystal after the boss is defeated")
    _expect(bool(game.call("has_checkpoint")), "Completing the chapter should automatically save a valid local checkpoint")
    var completion_payload: Dictionary = STORE_SCRIPT.new(TEST_SAVE_PATH).call("load_payload")
    _expect(bool(completion_payload.get("quest_complete", false)), "The isolated completion checkpoint should record chapter completion")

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
        print("ASH_SHRINE_EXCHANGE_TESTS=PASS")
        quit(0)
        return
    for failure in failures:
        push_error(failure)
    print("ASH_SHRINE_EXCHANGE_TESTS=FAIL count=%d" % failures.size())
    quit(1)

func _cleanup_test_files() -> void:
    for suffix in ["", ".tmp", ".bak"]:
        var absolute_path := ProjectSettings.globalize_path(TEST_SAVE_PATH + suffix)
        if FileAccess.file_exists(absolute_path):
            DirAccess.remove_absolute(absolute_path)
