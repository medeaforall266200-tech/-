extends SceneTree

const MAIN_SCENE := preload("res://scenes/main.tscn")
const PLAYER_SCRIPT := preload("res://scripts/player.gd")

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
    var camera := game.get("camera") as Camera3D
    var enemies: Array = game.get("enemies")
    if player == null or camera == null or enemies.size() < 2:
        _fail("Main gameplay scene must provide a player, camera, and at least two enemies")
        game.queue_free()
        await process_frame
        _finish()
        return

    _expect(_has_mouse_binding("attack", MOUSE_BUTTON_LEFT), "Left mouse must remain bound to the basic attack")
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

    var focused_enemy := enemies[0] as CharacterBody3D
    var nearer_enemy := enemies[1] as CharacterBody3D
    var target_x := -3.0
    var target_z := 24.5
    focused_enemy.global_position = Vector3(target_x, float(game.call("ground_height_at", target_x, target_z)) + 0.1, target_z)
    var nearer_x := 1.2
    var nearer_z := 26.4
    nearer_enemy.global_position = Vector3(nearer_x, float(game.call("ground_height_at", nearer_x, nearer_z)) + 0.1, nearer_z)
    await physics_frame

    var target_screen := camera.unproject_position(focused_enemy.global_position + Vector3(0.0, 0.82, 0.0))
    var click := InputEventMouseButton.new()
    click.button_index = MOUSE_BUTTON_LEFT
    click.pressed = true
    click.position = target_screen
    game.call("_unhandled_input", click)

    _expect(player.get("selected_enemy") == focused_enemy, "A left-click ray should select the exact enemy under the cursor")
    _expect(is_equal_approx(float(focused_enemy.get("health")), 88.0), "The same left-click should basic-attack the selected enemy")
    _expect(is_equal_approx(float(nearer_enemy.get("health")), 118.0), "A selected enemy must take priority even when another enemy is closer")

    var marker := game.get_node_or_null("SelectedEnemyTargetMarker") as Node3D
    _expect(marker != null and marker.visible, "Selecting an enemy should show its ground reticle")
    if marker != null:
        var marker_ring := marker.get_node_or_null("SelectedEnemyGroundRing") as MeshInstance3D
        _expect(marker_ring != null and absf(marker_ring.rotation.x) < 0.001, "The target reticle should be a complete horizontal ground ring")
    var hud := game.get("hud") as CanvasLayer
    var target_range_label: Label
    if hud != null:
        hud.call("_process", 0.0)
        _expect(bool((hud.get("target_panel") as Control).visible), "Selecting an enemy should show the target HUD panel")
        _expect(is_equal_approx(float(hud.get("target_health_bar").value), 88.0), "The target health bar should update after the left-click attack")
        target_range_label = hud.get("target_range_label") as Label
        _expect(target_range_label != null and target_range_label.text.contains("متاحة"), "The target HUD should show the basic attack is available when the selected enemy was hit")
    else:
        _fail("The gameplay HUD must exist")

    var exact_attack_range: float = float(PLAYER_SCRIPT.BASIC_ATTACK_RANGE)
    player.global_position = Vector3.ZERO
    focused_enemy.global_position = Vector3(0.0, 0.0, -exact_attack_range)
    await physics_frame
    if hud != null:
        hud.call("_process", 0.0)
        _expect(target_range_label != null and target_range_label.text.contains("4.4م") and target_range_label.text.contains("متاحة"), "The HUD should treat the exact 4.4 m attack boundary as available")
    player.set("attack_cooldown", 0.0)
    player.call("_basic_attack")
    _expect(is_equal_approx(float(focused_enemy.get("health")), 58.0), "The basic attack should hit a selected target at exactly 4.4 m")

    focused_enemy.global_position = Vector3(0.0, 0.0, -(exact_attack_range + 0.01))
    await physics_frame
    if hud != null:
        hud.call("_process", 0.0)
        _expect(target_range_label != null and target_range_label.text.contains("خارج مدى الضربة"), "The target HUD should report when a selected enemy is just beyond the 4.4 m boundary")
    player.set("attack_cooldown", 0.0)
    player.call("_basic_attack")
    _expect(is_equal_approx(float(nearer_enemy.get("health")), 118.0), "An out-of-range selected target must not redirect the attack to another enemy")

    player.global_position = Vector3(0.0, float(game.call("ground_height_at", 0.0, 27.0)) + 0.1, 27.0)
    player.set("attack_cooldown", 0.0)
    var empty_click := InputEventMouseButton.new()
    empty_click.button_index = MOUSE_BUTTON_LEFT
    empty_click.pressed = true
    empty_click.position = Vector2(18.0, 18.0)
    game.call("_unhandled_input", empty_click)
    _expect(player.get("selected_enemy") == null, "Left-clicking away from enemies should clear the selection")
    _expect(marker != null and not marker.visible, "Clearing the target should hide its ground reticle")
    if hud != null:
        _expect(not bool((hud.get("target_panel") as Control).visible), "Clearing the target should hide the target HUD panel")
    _expect(is_equal_approx(float(nearer_enemy.get("health")), 88.0), "After clearing focus, the same left-click should retain the old nearest-enemy attack behavior")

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

func _has_mouse_binding(action_name: String, button: MouseButton) -> bool:
    if not InputMap.has_action(action_name):
        return false
    for event in InputMap.action_get_events(action_name):
        var mouse_event := event as InputEventMouseButton
        if mouse_event != null and mouse_event.button_index == button:
            return true
    return false

func _expect(condition: bool, message: String) -> void:
    if not condition:
        _fail(message)

func _fail(message: String) -> void:
    failures.append(message)

func _finish() -> void:
    if failures.is_empty():
        print("TARGET_SELECTION_TESTS=PASS")
        quit(0)
        return
    for failure in failures:
        push_error(failure)
    print("TARGET_SELECTION_TESTS=FAIL count=%d" % failures.size())
    quit(1)
