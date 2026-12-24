extends SceneTree

const MAIN_SCENE := preload("res://scenes/main.tscn")
const STORE_SCRIPT := preload("res://scripts/checkpoint_store.gd")
const TEST_SAVE_PATH := "user://shattered_duat_progress_autosave_test.json"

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
        _fail("Gameplay scene must provide Kain and the HUD")
        await _dispose_game(game)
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
    var boss := _find_boss(game.get("enemies"))
    if boss == null:
        _fail("The gameplay fixture must contain the gatebreaker boss")
        await _dispose_game(game)
        _finish()
        return

    boss.take_damage(1000.0, player.global_position, 100.0)
    _expect(bool(game.get("boss_defeated")) and int(game.get("kill_count")) == 0, "An early boss defeat should update its campaign state without crediting wardens")
    var boss_payload: Dictionary = STORE_SCRIPT.new(TEST_SAVE_PATH).call("load_payload")
    _expect(not boss_payload.is_empty(), "Defeating an enemy should create a local checkpoint immediately")
    _expect(bool(game.call("_is_valid_checkpoint_data", boss_payload)), "A checkpoint with an early boss defeat should remain valid and resumable")
    _expect(bool(boss_payload.get("boss_defeated", false)) and int(boss_payload.get("kill_count", -1)) == 0, "The early boss defeat should be persisted without changing warden progress")
    var boss_pickups: Array = boss_payload.get("shard_pickups", [])
    _expect(boss_pickups.size() == 1 and int(boss_pickups[0].get("amount", 0)) == 5, "The boss checkpoint should retain its uncollected five-shard reward")

    var resumed_game := MAIN_SCENE.instantiate() as Node3D
    root.add_child(resumed_game)
    await process_frame
    await physics_frame
    resumed_game.set_process(false)
    var resumed_player := resumed_game.get("player") as CharacterBody3D
    if resumed_player != null:
        resumed_player.set_physics_process(false)
    for enemy_value in resumed_game.get("enemies"):
        var enemy := enemy_value as CharacterBody3D
        if enemy != null:
            enemy.set_physics_process(false)
    for companion_value in resumed_game.get("companions"):
        var companion := companion_value as CharacterBody3D
        if companion != null:
            companion.set_physics_process(false)
    resumed_game.set("checkpoint_store", STORE_SCRIPT.new(TEST_SAVE_PATH))
    _expect(bool(resumed_game.call("has_checkpoint")) and bool(resumed_game.call("continue_from_checkpoint")), "The saved early-boss state should be accepted by Continue")
    _expect(bool(resumed_game.get("boss_defeated")) and int(resumed_game.get("kill_count")) == 0 and _find_boss(resumed_game.get("enemies")) == null, "Continue should restore the defeated boss and untouched warden count")
    await _dispose_game(resumed_game)

    player.global_position = Vector3(0.0, float(game.call("ground_height_at", 0.0, -39.2)) + 5.8, -39.2)
    game.call("handle_interaction")
    _expect(not bool(game.get("quest_complete")), "The gate shard must remain locked until three wardens are defeated")
    _expect(str(hud.get("toast_label").text).contains("ثلاثة حراس"), "The gate should explain the remaining warden requirement")

    var pickups: Array = game.get("ash_shard_pickups")
    if not pickups.is_empty():
        var boss_pickup := pickups[0] as Node3D
        if boss_pickup != null:
            boss_pickup.set_process(false)
            game.call("collect_ash_shard", boss_pickup)
    var collected_payload: Dictionary = STORE_SCRIPT.new(TEST_SAVE_PATH).call("load_payload")
    _expect(int(game.get("ash_shard_count")) == 5, "Collecting the boss reward should add five shards")
    _expect(int(collected_payload.get("ash_shard_count", -1)) == 5 and (collected_payload.get("shard_pickups", []) as Array).is_empty(), "Shard collection should autosave the new balance and remove the collected drop from the checkpoint")

    var wardens: Array = game.get("enemies").duplicate()
    for enemy_value in wardens:
        var enemy := enemy_value as CharacterBody3D
        if enemy == null or not is_instance_valid(enemy) or bool(enemy.get("is_boss")):
            continue
        enemy.take_damage(1000.0, player.global_position, 100.0)
        await process_frame
    _expect(int(game.get("kill_count")) == 4, "Defeating the four wardens should advance the regular-enemy count independently")
    var progress_payload: Dictionary = STORE_SCRIPT.new(TEST_SAVE_PATH).call("load_payload")
    _expect(bool(game.call("_is_valid_checkpoint_data", progress_payload)), "Autosaved kill and pickup progress should satisfy checkpoint validation")
    _expect(int(progress_payload.get("kill_count", -1)) == 4 and bool(progress_payload.get("boss_defeated", false)), "Later enemy defeats should overwrite the checkpoint with the current roster progress")

    game.call("handle_interaction")
    _expect(bool(game.get("quest_complete")), "The gate shard should complete the chapter after at least three wardens are defeated")
    var completed_payload: Dictionary = STORE_SCRIPT.new(TEST_SAVE_PATH).call("load_payload")
    _expect(bool(completed_payload.get("quest_complete", false)), "Chapter completion should still persist after the progress autosaves")

    await _dispose_game(game)
    _finish()

func _find_boss(values: Array) -> CharacterBody3D:
    for value in values:
        var enemy := value as CharacterBody3D
        if enemy != null and bool(enemy.get("is_boss")):
            return enemy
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
    for _frame_index in range(90):
        await process_frame

func _expect(condition: bool, message: String) -> void:
    if not condition:
        _fail(message)

func _fail(message: String) -> void:
    failures.append(message)

func _finish() -> void:
    _cleanup_test_files()
    if failures.is_empty():
        print("PROGRESS_AUTOSAVE_TESTS=PASS")
        quit(0)
        return
    for failure in failures:
        push_error(failure)
    print("PROGRESS_AUTOSAVE_TESTS=FAIL count=%d" % failures.size())
    quit(1)

func _cleanup_test_files() -> void:
    for suffix in ["", ".tmp", ".bak"]:
        var absolute_path := ProjectSettings.globalize_path(TEST_SAVE_PATH + suffix)
        if FileAccess.file_exists(absolute_path):
            DirAccess.remove_absolute(absolute_path)
