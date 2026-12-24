extends SceneTree

const MAIN_SCENE := preload("res://scenes/main.tscn")
const STORE_SCRIPT := preload("res://scripts/checkpoint_store.gd")
const TEST_SAVE_PATH := "user://shattered_duat_checkpoint_resume_test.json"

var failures: Array[String] = []

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    _cleanup_test_files()
    var source_game := await _create_frozen_game()
    if source_game == null:
        _finish()
        return
    source_game.set("checkpoint_store", STORE_SCRIPT.new(TEST_SAVE_PATH))
    source_game.call("start_game")
    var source_player := source_game.get("player") as CharacterBody3D
    var outside_shrine := Vector3(0.0, float(source_game.call("ground_height_at", 0.0, 27.0)) + 0.1, 27.0)
    source_player.global_position = outside_shrine
    _expect(not bool(source_game.call("save_checkpoint_at_shrine")), "Saving outside the ash shrine must be rejected")
    _expect(not FileAccess.file_exists(TEST_SAVE_PATH), "A rejected save must not create a checkpoint file")

    var shrine_ground := float(source_game.call("ground_height_at", -6.0, 27.0))
    source_player.global_position = Vector3(-6.0, shrine_ground + 0.1, 27.0)
    source_player.health = 73.0
    source_player.combat_stance = "duel"
    source_game.set("ash_shard_count", 8)
    source_game.set("squad_order", 2)

    var warden := _find_named_node(source_game.get("enemies"), "Ashbound_00") as CharacterBody3D
    var boss := _find_named_node(source_game.get("enemies"), "Gatebreaker") as CharacterBody3D
    var companions: Array = source_game.get("companions")
    var living_guardian := companions[0] as CharacterBody3D if not companions.is_empty() else null
    var fallen_guardian := companions[1] as CharacterBody3D if companions.size() > 1 else null
    if warden == null or boss == null or living_guardian == null or fallen_guardian == null:
        _fail("The test scene must provide the expected warden, boss, and two guardian slots")
        await _dispose_game(source_game)
        _cleanup_test_files()
        _finish()
        return

    var warden_ground := float(source_game.call("ground_height_at", 9.0, -12.0))
    warden.global_position = Vector3(9.0, warden_ground + 0.1, -12.0)
    warden.health = 63.0
    var boss_ground := float(source_game.call("ground_height_at", 18.0, -20.0))
    boss.global_position = Vector3(18.0, boss_ground + 0.1, -20.0)
    boss.health = 410.0
    boss.armor_gauge = 43.5
    boss.boss_phase = 2
    living_guardian.health = 91.0
    companions.remove_at(1)
    fallen_guardian.queue_free()
    var fallen_slots: Array[int] = [1]
    source_game.set("fallen_companion_slots", fallen_slots)
    var pickup_ground := float(source_game.call("ground_height_at", -13.0, 24.0))
    var pickup := source_game.call("spawn_ash_shard_drop", Vector3(-13.0, pickup_ground + 0.1, 24.0), 2) as Node3D
    if pickup != null:
        pickup.set_process(false)

    _expect(bool(source_game.call("save_checkpoint_at_shrine")), "A checkpoint should save while Kain is at the ash shrine")
    var saved_payload: Dictionary = STORE_SCRIPT.new(TEST_SAVE_PATH).call("load_payload")
    _expect(not saved_payload.is_empty(), "The isolated test checkpoint should contain a payload")
    _expect(bool(source_game.call("_is_valid_checkpoint_data", saved_payload)), "The saved round-trip fixture should satisfy game validation")
    var invalid_slot_payload: Dictionary = saved_payload.duplicate(true)
    invalid_slot_payload["fallen_companion_slots"] = [1.25]
    _expect(not bool(source_game.call("_is_valid_checkpoint_data", invalid_slot_payload)), "Fractional guardian slots must be rejected")
    var invalid_position_payload: Dictionary = saved_payload.duplicate(true)
    var invalid_enemies: Array = invalid_position_payload["enemies"]
    var invalid_enemy: Dictionary = invalid_enemies[0]
    invalid_enemy["position"] = [null, 0.0, 0.0]
    invalid_enemies[0] = invalid_enemy
    invalid_position_payload["enemies"] = invalid_enemies
    _expect(not bool(source_game.call("_is_valid_checkpoint_data", invalid_position_payload)), "Malformed enemy coordinates must be rejected")
    await _dispose_game(source_game)

    var restored_game := await _create_frozen_game()
    if restored_game == null:
        _cleanup_test_files()
        _finish()
        return
    restored_game.set("checkpoint_store", STORE_SCRIPT.new(TEST_SAVE_PATH))
    _expect(bool(restored_game.call("has_checkpoint")), "The manager should recognize its valid isolated checkpoint")
    _expect(bool(restored_game.call("continue_from_checkpoint")), "Continue should restore a valid checkpoint")
    var restored_player := restored_game.get("player") as CharacterBody3D
    _expect(is_equal_approx(restored_player.health, 73.0), "Kain's saved health should be restored")
    _expect(str(restored_player.get("combat_stance")) == "duel", "Kain's saved combat stance should be restored")
    _expect(int(restored_game.get("ash_shard_count")) == 8 and int(restored_game.get("squad_order")) == 2, "Ash shards and squad order should be restored")
    _expect(restored_player.global_position.distance_to(Vector3(-6.0, float(restored_game.call("ground_height_at", -6.0, 27.0)) + 0.1, 27.0)) < 0.02, "Continue should return Kain to the shrine")

    var restored_warden := _find_named_node(restored_game.get("enemies"), "Ashbound_00") as CharacterBody3D
    var restored_boss := _find_named_node(restored_game.get("enemies"), "Gatebreaker") as CharacterBody3D
    _expect(restored_warden != null and is_equal_approx(restored_warden.health, 63.0), "A living warden's health should be restored")
    if restored_warden != null:
        var expected_warden := Vector3(9.0, float(restored_game.call("ground_height_at", 9.0, -12.0)) + 0.1, -12.0)
        _expect(restored_warden.global_position.distance_to(expected_warden) < 0.02, "A living warden's position should be restored")
    _expect(restored_boss != null and is_equal_approx(restored_boss.health, 410.0), "The boss's health should be restored")
    if restored_boss != null:
        _expect(is_equal_approx(restored_boss.armor_gauge, 43.5) and restored_boss.boss_phase == 2, "The boss's armor and phase should be restored")
        var expected_boss := Vector3(18.0, float(restored_game.call("ground_height_at", 18.0, -20.0)) + 0.1, -20.0)
        _expect(restored_boss.global_position.distance_to(expected_boss) < 0.02, "The boss's position should be restored")

    var restored_guardians: Array = restored_game.get("companions")
    _expect(restored_guardians.size() == 1 and is_equal_approx(float(restored_guardians[0].get("health")), 91.0), "The living guardian's slot and health should be restored")
    var restored_fallen: Array = restored_game.get("fallen_companion_slots")
    _expect(restored_fallen.size() == 1 and int(restored_fallen[0]) == 1, "The fallen guardian slot should be restored")
    var restored_pickups: Array = restored_game.get("ash_shard_pickups")
    _expect(restored_pickups.size() == 1 and int(restored_pickups[0].get("amount")) == 2, "A dropped ash shard pickup should be restored")

    var store: Object = restored_game.get("checkpoint_store")
    _expect(bool(store.call("save_payload", {"player_health": 0})), "The storage layer should preserve arbitrary non-empty test data for manager validation")
    _expect(not bool(restored_game.call("has_checkpoint")), "Structurally invalid checkpoint data must not be advertised as resumable")
    restored_game.set("game_started", false)
    var health_before_invalid_continue: float = restored_player.health
    _expect(not bool(restored_game.call("continue_from_checkpoint")), "Continue must reject invalid checkpoint contents")
    _expect(is_equal_approx(restored_player.health, health_before_invalid_continue), "Rejected checkpoint data must not mutate the active game state")

    await _dispose_game(restored_game)
    _cleanup_test_files()
    if failures.is_empty():
        print("CHECKPOINT_RESUME_TESTS=PASS")
        quit(0)
        return
    for failure in failures:
        push_error(failure)
    print("CHECKPOINT_RESUME_TESTS=FAIL count=%d" % failures.size())
    quit(1)

func _create_frozen_game() -> Node3D:
    var game := MAIN_SCENE.instantiate() as Node3D
    if game == null:
        _fail("Main scene did not instantiate as Node3D")
        return null
    root.add_child(game)
    await process_frame
    await physics_frame
    var player := game.get("player") as CharacterBody3D
    if player == null:
        _fail("Main scene must provide Kain")
        await _dispose_game(game)
        return null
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
    return game

func _find_named_node(values: Array, wanted_name: String) -> Node3D:
    for value in values:
        var node := value as Node3D
        if node != null and node.name == wanted_name:
            return node
    return null

func _dispose_game(game: Node3D) -> void:
    if game == null or not is_instance_valid(game):
        return
    for audio_value in game.find_children("*", "AudioStreamPlayer3D", true, false):
        var audio_player := audio_value as AudioStreamPlayer3D
        if audio_player != null:
            audio_player.stop()
            audio_player.queue_free()
    game.queue_free()
    for _frame_index in range(3):
        await process_frame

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

func _finish() -> void:
    _cleanup_test_files()
    if failures.is_empty():
        print("CHECKPOINT_RESUME_TESTS=PASS")
        quit(0)
        return
    for failure in failures:
        push_error(failure)
    print("CHECKPOINT_RESUME_TESTS=FAIL count=%d" % failures.size())
    quit(1)
