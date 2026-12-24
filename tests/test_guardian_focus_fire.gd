extends SceneTree

const MAIN_SCENE := preload("res://scenes/main.tscn")

var failures: Array[String] = []

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var game := MAIN_SCENE.instantiate() as Node3D
    if game == null:
        _fail("Main gameplay scene did not instantiate")
        _finish()
        return
    root.add_child(game)
    await process_frame
    await physics_frame

    var player := game.get("player") as CharacterBody3D
    var enemies: Array = game.get("enemies")
    var guardians: Array = game.get("companions")
    var wardens: Array[CharacterBody3D] = []
    for index in range(enemies.size()):
        var enemy := enemies[index] as CharacterBody3D
        if enemy == null:
            continue
        enemy.set_physics_process(false)
        enemy.global_position = _ground_position(game, 45.0 + float(index) * 5.0, 50.0)
        if not bool(enemy.get("is_boss")):
            wardens.append(enemy)
    if player == null or wardens.size() < 2 or guardians.is_empty():
        _fail("The scene must provide Kain, two wardens, and at least one guardian")
        await _dispose_game(game)
        _finish()
        return

    player.set_physics_process(false)
    game.set_process(false)
    for guardian_value in guardians:
        var guardian := guardian_value as CharacterBody3D
        if guardian != null:
            guardian.set_physics_process(false)
    var anchor := _ground_position(game, -2.1, 29.7)
    player.global_position = _ground_position(game, 0.0, 27.0)
    game.call("start_game")

    var guardian := guardians[0] as CharacterBody3D
    var nearest_warden := wardens[0]
    var selected_warden := wardens[1]
    if guardian == null:
        _fail("The first guardian must be a CharacterBody3D")
        await _dispose_game(game)
        _finish()
        return

    guardian.global_position = anchor
    guardian.velocity = Vector3.ZERO
    nearest_warden.global_position = _ground_position(game, anchor.x + 4.0, anchor.z)
    selected_warden.global_position = _ground_position(game, anchor.x - 7.0, anchor.z)
    game.set("squad_order", 2)
    player.call("set_selected_enemy", selected_warden)
    guardian.set_physics_process(true)

    var focused_distance_before := _horizontal_distance(guardian.global_position, selected_warden.global_position)
    var nearest_distance_before := _horizontal_distance(guardian.global_position, nearest_warden.global_position)
    _expect(nearest_distance_before < focused_distance_before, "The fallback warden should begin closer than Kain's selected target")
    await _wait_physics_frames(36)
    var focused_distance_after := _horizontal_distance(guardian.global_position, selected_warden.global_position)
    var nearest_distance_after := _horizontal_distance(guardian.global_position, nearest_warden.global_position)
    _expect(focused_distance_after < focused_distance_before - 0.35, "Attack order should move toward Kain's selected living target even when another warden is nearer")
    _expect(nearest_distance_after > nearest_distance_before + 0.2, "Focus fire should move the guardian away from the nearer unselected enemy")

    guardian.global_position = anchor
    guardian.velocity = Vector3.ZERO
    nearest_warden.global_position = _ground_position(game, anchor.x + 4.0, anchor.z)
    selected_warden.global_position = _ground_position(game, anchor.x - 50.0, anchor.z)
    player.call("set_selected_enemy", selected_warden)
    var fallback_distance_before := _horizontal_distance(guardian.global_position, nearest_warden.global_position)
    await _wait_physics_frames(36)
    _expect(_horizontal_distance(guardian.global_position, nearest_warden.global_position) < fallback_distance_before - 0.5, "An out-of-range selected target should fall back to the nearest enemy")

    guardian.global_position = anchor
    guardian.velocity = Vector3.ZERO
    nearest_warden.global_position = _ground_position(game, anchor.x + 4.0, anchor.z)
    selected_warden.global_position = _ground_position(game, anchor.x - 6.0, anchor.z)
    selected_warden.set("health", 0.0)
    player.call("set_selected_enemy", selected_warden)
    var living_fallback_distance_before := _horizontal_distance(guardian.global_position, nearest_warden.global_position)
    await _wait_physics_frames(36)
    _expect(_horizontal_distance(guardian.global_position, nearest_warden.global_position) < living_fallback_distance_before - 0.5, "A defeated selected target should fall back to a living nearby enemy")

    await _dispose_game(game)
    _finish()

func _ground_position(game: Node3D, x: float, z: float) -> Vector3:
    return Vector3(x, float(game.call("ground_height_at", x, z)) + 0.1, z)

func _horizontal_distance(first: Vector3, second: Vector3) -> float:
    return Vector2(first.x - second.x, first.z - second.z).length()

func _wait_physics_frames(count: int) -> void:
    for _frame_index in range(count):
        await physics_frame

func _dispose_game(game: Node3D) -> void:
    for audio_value in game.find_children("*", "AudioStreamPlayer3D", true, false):
        var audio_player := audio_value as AudioStreamPlayer3D
        if audio_player != null:
            audio_player.stop()
            audio_player.queue_free()
    game.queue_free()
    await process_frame

func _expect(condition: bool, message: String) -> void:
    if not condition:
        _fail(message)

func _fail(message: String) -> void:
    failures.append(message)

func _finish() -> void:
    if failures.is_empty():
        print("GUARDIAN_FOCUS_FIRE_TESTS=PASS")
        quit(0)
        return
    for failure in failures:
        push_error(failure)
    print("GUARDIAN_FOCUS_FIRE_TESTS=FAIL count=%d" % failures.size())
    quit(1)
