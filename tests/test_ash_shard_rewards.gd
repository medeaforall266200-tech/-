extends SceneTree

const MAIN_SCENE := preload("res://scenes/main.tscn")

var failures: Array[String] = []

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var game := MAIN_SCENE.instantiate() as Node3D
    if game == null:
        _fail("Main scene did not instantiate as Node3D")
        _finish()
        return
    root.add_child(game)
    await process_frame
    await physics_frame

    var player := game.get("player") as CharacterBody3D
    var enemies: Array = game.get("enemies")
    var hud := game.get("hud") as CanvasLayer
    var minion: CharacterBody3D
    var boss: CharacterBody3D
    if player == null or hud == null:
        _fail("Main gameplay scene must provide Kain and the HUD")
        game.queue_free()
        await process_frame
        _finish()
        return

    player.set_physics_process(false)
    game.set_process(false)
    for enemy_value in enemies:
        var enemy := enemy_value as CharacterBody3D
        if enemy == null:
            continue
        enemy.set_physics_process(false)
        enemy.velocity = Vector3.ZERO
        if bool(enemy.get("is_boss")):
            boss = enemy
        elif minion == null:
            minion = enemy
    for companion_value in game.get("companions"):
        var companion := companion_value as CharacterBody3D
        if companion != null:
            companion.set_physics_process(false)

    if minion == null or boss == null:
        _fail("The scene must provide a minion and boss for reward testing")
        game.queue_free()
        await process_frame
        _finish()
        return

    game.call("start_game")
    var player_position := Vector3(0.0, float(game.call("ground_height_at", 0.0, 27.0)) + 0.1, 27.0)
    player.global_position = player_position
    minion.global_position = Vector3(0.0, float(game.call("ground_height_at", 0.0, 23.0)) + 0.1, 23.0)
    minion.call("_die")

    var pickups: Array = game.get("ash_shard_pickups")
    _expect(pickups.size() == 1, "A defeated minion should create one shard pickup")
    if pickups.size() == 1:
        var minion_pickup := pickups[0] as Node3D
        _expect(int(minion_pickup.get("amount")) == 1, "A minion should drop one ash shard")
        minion_pickup.global_position = player.global_position + Vector3(0.0, 0.0, 2.0)
        _expect(int(game.get("ash_shard_count")) == 0, "A shard should remain uncollected before Kain reaches its magnetic range")
        minion_pickup.call("_process", 0.2)
        _expect(int(game.get("ash_shard_count")) == 1, "Collecting a minion shard should add one to the session total")
        _expect((game.get("ash_shard_pickups") as Array).is_empty(), "Collected pickups should be removed from the active list")
        minion_pickup.call("_process", 0.0)
        _expect(int(game.get("ash_shard_count")) == 1, "A pickup must not award its value more than once")

    boss.call("_die")
    pickups = game.get("ash_shard_pickups")
    _expect(pickups.size() == 1, "A defeated boss should create one reward pickup")
    if pickups.size() == 1:
        var boss_pickup := pickups[0] as Node3D
        _expect(int(boss_pickup.get("amount")) == 5, "The boss should drop five ash shards")
        boss_pickup.global_position = player.global_position + Vector3(0.0, 0.0, 0.7)
        boss_pickup.call("_process", 0.0)
        _expect(int(game.get("ash_shard_count")) == 6, "Collecting the boss reward should bring the total to six")

    hud.call("_process", 0.0)
    var objective_progress := hud.get("objective_progress") as Label
    _expect(objective_progress != null and objective_progress.text.contains("شظايا الرماد") and objective_progress.text.contains("6"), "The objective HUD should report the current shard total")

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
    if failures.is_empty():
        print("ASH_SHARD_REWARD_TESTS=PASS")
        quit(0)
        return
    for failure in failures:
        push_error(failure)
    print("ASH_SHARD_REWARD_TESTS=FAIL count=%d" % failures.size())
    quit(1)
