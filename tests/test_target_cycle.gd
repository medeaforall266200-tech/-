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
    if player == null or enemies.size() < 5:
        _fail("Main gameplay scene must provide a player and the expected enemy roster")
        game.queue_free()
        await process_frame
        _finish()
        return

    var original_enemies: Array = enemies.duplicate()
    _expect(_has_key_binding("target_cycle", KEY_TAB), "Tab must be bound to target_cycle")
    player.set_physics_process(false)
    for enemy_value in enemies:
        var enemy := enemy_value as CharacterBody3D
        if enemy != null:
            enemy.set_physics_process(false)
    for companion_value in game.get("companions"):
        var companion := companion_value as CharacterBody3D
        if companion != null:
            companion.set_physics_process(false)
    game.set_process(false)
    game.call("start_game")

    var player_x := 0.0
    var player_z := 27.0
    player.global_position = Vector3(player_x, float(game.call("ground_height_at", player_x, player_z)) + 0.1, player_z)
    var arranged_positions: Array[Vector2] = [
        Vector2(-1.0, 27.0),
        Vector2(2.5, 26.0),
        Vector2(-3.0, 22.0),
        Vector2(4.0, 21.0),
        Vector2(0.0, 18.0)
    ]
    for index in range(enemies.size()):
        var enemy := enemies[index] as CharacterBody3D
        var position_2d: Vector2 = arranged_positions[index] if index < arranged_positions.size() else Vector2(8.0 + float(index), 18.0)
        enemy.global_position = Vector3(position_2d.x, float(game.call("ground_height_at", position_2d.x, position_2d.y)) + 0.1, position_2d.y)
    await physics_frame

    var health_before: Array[float] = []
    for enemy_value in enemies:
        health_before.append(float((enemy_value as Node3D).get("health")))

    _send_target_cycle(game, false)
    _expect(player.get("selected_enemy") == enemies[0], "First Tab with no selection should choose the nearest living enemy")
    _expect(_all_health_unchanged(enemies, health_before), "Changing target must not apply damage")
    var marker := game.get_node_or_null("SelectedEnemyTargetMarker") as Node3D
    _expect(marker != null and marker.visible and marker.get("target_actor") == enemies[0], "The ground ring must follow the current keyboard-selected target")
    var hud := game.get("hud") as CanvasLayer
    if hud != null:
        hud.call("_process", 0.0)
        _expect(bool((hud.get("target_panel") as Control).visible), "Cycling to a target should show the target HUD")
        _expect(is_equal_approx(float(hud.get("target_health_bar").value), health_before[0]), "The target HUD should show the selected enemy's current health")
    else:
        _fail("The gameplay HUD must exist")

    _send_target_cycle(game, false)
    _expect(player.get("selected_enemy") == enemies[1], "Tab should advance to the next living enemy in roster order")
    _send_target_cycle(game, true)
    _expect(player.get("selected_enemy") == enemies[0], "Shift+Tab should move backward through the roster")
    _send_target_cycle(game, true)
    _expect(player.get("selected_enemy") == enemies[enemies.size() - 1], "Shift+Tab from the first target should wrap to the last")
    _send_target_cycle(game, false)
    _expect(player.get("selected_enemy") == enemies[0], "Tab from the last target should wrap to the first")

    var selected_before_pause: Node3D = player.get("selected_enemy")
    paused = true
    _send_target_cycle(game, false)
    _expect(player.get("selected_enemy") == selected_before_pause, "Target cycling should be ignored while paused")
    paused = false
    game.set("quest_complete", true)
    _send_target_cycle(game, false)
    _expect(player.get("selected_enemy") == selected_before_pause, "Target cycling should be ignored after completing the objective")
    game.set("quest_complete", false)

    var defeated := enemies[1] as Node3D
    defeated.set("health", 0.0)
    game.call("register_enemy_killed", defeated, false)
    defeated.queue_free()
    _send_target_cycle(game, false)
    _expect(player.get("selected_enemy") == original_enemies[2], "Cycling should skip enemies removed after defeat")
    _expect(_all_health_unchanged_except_defeated(original_enemies, health_before, 1), "Target cycling must preserve all living enemies' health")

    var remaining: Array = game.get("enemies").duplicate()
    for enemy_value in remaining:
        var enemy := enemy_value as Node3D
        game.call("register_enemy_killed", enemy, bool(enemy.get("is_boss")))
        enemy.queue_free()
    var empty_cycle = player.call("cycle_target", 1)
    _expect(empty_cycle == null and player.get("selected_enemy") == null, "Cycling with no living enemies should clear the target")
    _expect(marker != null and not marker.visible, "Clearing the last target should hide the ground ring")
    if hud != null:
        _expect(not bool((hud.get("target_panel") as Control).visible), "Clearing the last target should hide the target HUD")

    game.queue_free()
    await process_frame
    _finish()

func _send_target_cycle(game: Node3D, reverse: bool) -> void:
    var event := InputEventKey.new()
    event.physical_keycode = KEY_TAB
    event.pressed = true
    event.shift_pressed = reverse
    game.call("_input", event)

func _has_key_binding(action_name: String, key_code: Key) -> bool:
    if not InputMap.has_action(action_name):
        return false
    for event in InputMap.action_get_events(action_name):
        var key_event := event as InputEventKey
        if key_event != null and key_event.physical_keycode == key_code:
            return true
    return false

func _all_health_unchanged(enemies: Array, health_before: Array[float]) -> bool:
    for index in range(mini(enemies.size(), health_before.size())):
        if not is_equal_approx(float((enemies[index] as Node3D).get("health")), health_before[index]):
            return false
    return true

func _all_health_unchanged_except_defeated(enemies: Array, health_before: Array[float], defeated_index: int) -> bool:
    for index in range(mini(enemies.size(), health_before.size())):
        if index == defeated_index:
            continue
        if not is_equal_approx(float((enemies[index] as Node3D).get("health")), health_before[index]):
            return false
    return true

func _expect(condition: bool, message: String) -> void:
    if not condition:
        _fail(message)

func _fail(message: String) -> void:
    failures.append(message)

func _finish() -> void:
    if failures.is_empty():
        print("TARGET_CYCLE_TESTS=PASS")
        quit(0)
        return
    for failure in failures:
        push_error(failure)
    print("TARGET_CYCLE_TESTS=FAIL count=%d" % failures.size())
    quit(1)
