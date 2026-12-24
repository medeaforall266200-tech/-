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
    var companions: Array = game.get("companions")
    if player == null or enemies.is_empty() or companions.size() < 2:
        _fail("Gameplay scene must provide the player, enemies, and both guardians")
        game.queue_free()
        await process_frame
        _finish()
        return

    player.set_physics_process(false)
    for index in range(enemies.size()):
        var enemy := enemies[index] as CharacterBody3D
        if enemy == null:
            continue
        enemy.set_physics_process(false)
        var x := 42.0 + float(index) * 5.0
        enemy.global_position = _ground_position(game, x, 48.0)
    for index in range(companions.size()):
        var guardian := companions[index] as CharacterBody3D
        if guardian == null:
            continue
        guardian.set_physics_process(false)
        guardian.global_position = _ground_position(game, -30.0 - float(index) * 5.0, 48.0)
    player.global_position = _ground_position(game, 0.0, 27.0)
    game.set_process(false)
    game.call("start_game")

    var companion := companions[0] as CharacterBody3D
    var minion := enemies[0] as CharacterBody3D
    if companion == null or minion == null:
        _fail("The selected guardian and test minion must be CharacterBody3D nodes")
        game.queue_free()
        await process_frame
        _finish()
        return

    var anchor := _ground_position(game, -2.1, 29.7)
    companion.global_position = anchor
    companion.velocity = Vector3.ZERO
    minion.global_position = _ground_position(game, 4.8, 27.0)
    companion.set_physics_process(true)

    _expect(_has_key_binding("squad_order", KEY_T), "T must remain bound to the squad-order action")
    _send_squad_order(game)
    _expect(int(game.get("squad_order")) == 1, "T should switch the squad from follow to hold position")
    _expect(_horizontal_distance(companion.global_position, companion.get("hold_position")) < 0.05, "Entering hold order should record each guardian's current post")

    var hold_marker := companion.get("hold_marker") as MeshInstance3D
    _expect(hold_marker != null and hold_marker.get_parent() == game, "The hold-point indicator should be an independent world-space marker")
    await _wait_physics_frames(24)
    _expect(hold_marker != null and hold_marker.visible, "The hold-point marker should appear while guardians are ordered to hold")
    _expect(_horizontal_distance(companion.global_position, anchor) < 0.2, "A guardian should not chase a nearby enemy that is outside its local melee reach while holding")

    companion.global_position = _ground_position(game, anchor.x + 2.0, anchor.z)
    companion.velocity = Vector3.ZERO
    minion.global_position = _ground_position(game, 20.0, 27.0)
    var distance_before_return := _horizontal_distance(companion.global_position, anchor)
    await _wait_physics_frames(30)
    var distance_after_return := _horizontal_distance(companion.global_position, anchor)
    _expect(distance_after_return < distance_before_return - 0.8, "A displaced guardian should return to its assigned hold point")

    companion.global_position = anchor
    companion.velocity = Vector3.ZERO
    companion.set("attack_timer", 0.0)
    minion.global_position = _ground_position(game, anchor.x + 1.8, anchor.z)
    var minion_health_before := float(minion.get("health"))
    await _wait_physics_frames(1)
    _expect(is_equal_approx(float(minion.get("health")), minion_health_before - 14.0), "A guardian at its post should still punish an enemy entering melee range with the existing 14 damage")
    _expect(hold_marker != null and hold_marker.visible, "The hold-point indicator should persist while defending the post")

    minion.global_position = _ground_position(game, anchor.x + 4.8, anchor.z)
    game.set("squad_order_cooldown", 0.0)
    var pursuit_distance_before := _horizontal_distance(companion.global_position, minion.global_position)
    _send_squad_order(game)
    _expect(int(game.get("squad_order")) == 2, "A second T command should switch from hold to attack order")
    await _wait_physics_frames(18)
    var pursuit_distance_after := _horizontal_distance(companion.global_position, minion.global_position)
    _expect(hold_marker != null and not hold_marker.visible, "Leaving hold order should hide the world-space hold-point marker")
    _expect(pursuit_distance_after < pursuit_distance_before - 0.18, "Attack order should preserve its existing enemy-pursuit behavior")

    game.queue_free()
    await process_frame
    _finish()

func _ground_position(game: Node3D, x: float, z: float) -> Vector3:
    return Vector3(x, float(game.call("ground_height_at", x, z)) + 0.1, z)

func _horizontal_distance(first: Vector3, second: Vector3) -> float:
    return Vector2(first.x - second.x, first.z - second.z).length()

func _wait_physics_frames(count: int) -> void:
    for frame_index in range(count):
        await physics_frame

func _send_squad_order(game: Node3D) -> void:
    var event := InputEventKey.new()
    event.physical_keycode = KEY_T
    event.pressed = true
    game.call("_unhandled_input", event)

func _has_key_binding(action_name: String, key_code: Key) -> bool:
    if not InputMap.has_action(action_name):
        return false
    for event in InputMap.action_get_events(action_name):
        var key_event := event as InputEventKey
        if key_event != null and key_event.physical_keycode == key_code:
            return true
    return false

func _expect(condition: bool, message: String) -> void:
    if not condition:
        _fail(message)

func _fail(message: String) -> void:
    failures.append(message)

func _finish() -> void:
    if failures.is_empty():
        print("GUARDIAN_HOLD_ORDER_TESTS=PASS")
        quit(0)
        return
    for failure in failures:
        push_error(failure)
    print("GUARDIAN_HOLD_ORDER_TESTS=FAIL count=%d" % failures.size())
    quit(1)
