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
    var hud := game.get("hud") as CanvasLayer
    var camera := game.get("camera") as Camera3D
    var enemies: Array = game.get("enemies")
    if player == null or hud == null or camera == null or enemies.size() < 4:
        _fail("The gameplay scene must provide Kain, HUD, camera, and four wardens plus the boss")
        game.queue_free()
        await process_frame
        _finish()
        return

    player.set_physics_process(false)
    game.set_process(false)
    var wardens: Array[CharacterBody3D] = []
    var boss: CharacterBody3D
    for enemy_value in enemies:
        var enemy := enemy_value as CharacterBody3D
        if enemy == null:
            continue
        enemy.set_physics_process(false)
        if bool(enemy.get("is_boss")):
            boss = enemy
        else:
            wardens.append(enemy)
    for companion_value in game.get("companions"):
        var companion := companion_value as CharacterBody3D
        if companion != null:
            companion.set_physics_process(false)

    game.call("start_game")
    var player_position := Vector3(0.0, float(game.call("ground_height_at", 0.0, 0.0)) + 0.1, 0.0)
    player.global_position = player_position
    wardens[0].global_position = Vector3(6.0, float(game.call("ground_height_at", 6.0, 0.0)) + 0.1, 0.0)
    wardens[0].set("health", 0.0)
    wardens[1].global_position = Vector3(-4.0, float(game.call("ground_height_at", -4.0, 0.0)) + 0.1, 0.0)
    wardens[2].global_position = Vector3(11.0, float(game.call("ground_height_at", 11.0, 0.0)) + 0.1, 0.0)
    wardens[3].global_position = Vector3(18.0, float(game.call("ground_height_at", 18.0, 0.0)) + 0.1, 0.0)
    boss.global_position = Vector3(0.0, float(game.call("ground_height_at", 0.0, -20.0)) + 0.1, -20.0)

    var compass := hud.get("objective_compass") as Control
    if compass == null:
        _fail("HUD should contain the objective compass component")
        game.queue_free()
        await process_frame
        _finish()
        return
    var destination_label := compass.get("destination_label") as Label
    var arrow_label := compass.get("arrow_label") as Label

    _expect(game.call("get_next_objective_waypoint") == wardens[1], "The compass should choose the nearest living warden and skip a defeated one")
    _expect(str(game.call("get_next_objective_label")) == "حارس الرماد", "The first objective label should identify Ash Wardens")
    compass.call("_process", 0.0)
    _expect(compass.visible, "The compass should show while the chapter is active")
    _expect(destination_label != null and destination_label.text.contains("حارس الرماد") and destination_label.text.contains("4 م"), "The HUD should show the nearest warden and its rounded horizontal distance")
    if arrow_label != null:
        var offset := wardens[1].global_position - player.global_position
        offset.y = 0.0
        var forward := -camera.global_transform.basis.z
        var right := camera.global_transform.basis.x
        forward.y = 0.0
        right.y = 0.0
        var expected_angle := -atan2(offset.dot(right.normalized()), offset.dot(forward.normalized()))
        _expect(absf(wrapf(arrow_label.rotation - expected_angle, -PI, PI)) < 0.01, "The direction arrow should track the target relative to the camera")

    game.set("kill_count", 3)
    _expect(game.call("get_next_objective_waypoint") == boss, "After three wardens, the compass should point to the boss")
    _expect(str(game.call("get_next_objective_label")) == "كاسر الختم", "The second objective label should identify the boss")
    compass.call("_process", 0.0)
    _expect(destination_label != null and destination_label.text.contains("كاسر الختم"), "The HUD should update to the boss objective")

    game.set("boss_defeated", true)
    _expect(game.call("get_next_objective_waypoint") == game.get("crystal_marker"), "After the boss falls, the compass should point to the gate shard")
    _expect(str(game.call("get_next_objective_label")) == "شظية الختم", "The final objective label should identify the gate shard")
    compass.call("_process", 0.0)
    _expect(destination_label != null and destination_label.text.contains("شظية الختم"), "The HUD should update to the gate-shard objective")

    game.set("quest_complete", true)
    _expect(game.call("get_next_objective_waypoint") == null, "Completed chapters should not expose an active waypoint")
    compass.call("_process", 0.0)
    _expect(not compass.visible, "The compass should hide after chapter completion")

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
        print("OBJECTIVE_COMPASS_TESTS=PASS")
        quit(0)
        return
    for failure in failures:
        push_error(failure)
    print("OBJECTIVE_COMPASS_TESTS=FAIL count=%d" % failures.size())
    quit(1)
