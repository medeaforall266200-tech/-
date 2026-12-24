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

    _expect(_has_mouse_binding("move_click", MOUSE_BUTTON_RIGHT), "Right mouse button must be bound to move_click")
    _expect(_has_mouse_binding("attack", MOUSE_BUTTON_LEFT), "Left mouse attack binding must remain available")

    var player := game.get("player") as CharacterBody3D
    var camera := game.get("camera") as Camera3D
    if player == null or camera == null:
        _fail("Main scene must expose the player and camera")
        game.queue_free()
        await process_frame
        _finish()
        return

    player.set_physics_process(false)
    game.call("start_game")
    var target_x := 6.0
    var target_z := 17.0
    var target := Vector3(target_x, float(game.call("ground_height_at", target_x, target_z)), target_z)
    var screen_position := camera.unproject_position(target)
    var click := InputEventMouseButton.new()
    click.button_index = MOUSE_BUTTON_RIGHT
    click.pressed = true
    click.position = screen_position
    game.call("_unhandled_input", click)
    _expect(bool(player.get("click_move_active")), "Right-click should set a movement destination from the camera ray")
    _expect(player.get_node_or_null("../ClickMoveDestinationMarker") != null, "The world-space destination marker should be present")

    var marker := game.get_node_or_null("ClickMoveDestinationMarker") as Node3D
    _expect(marker != null and marker.visible, "The destination ring should become visible after a valid ground click")
    var resolved_target: Vector3 = player.get("click_move_target")
    _expect(Vector2(resolved_target.x - target.x, resolved_target.z - target.z).length() < 0.6, "The camera ray should resolve close to the projected terrain point")

    player.call("_physics_process", 1.0 / 60.0)
    var move_direction := Vector3(target.x - player.global_position.x, 0.0, target.z - player.global_position.z).normalized()
    var velocity := player.velocity
    _expect(Vector2(velocity.x, velocity.z).length() > 0.05, "A queued destination should produce horizontal movement")
    _expect(Vector2(velocity.x, velocity.z).normalized().dot(Vector2(move_direction.x, move_direction.z)) > 0.97, "Movement should steer toward the clicked ground destination")

    Input.action_press("move_forward")
    player.call("_physics_process", 1.0 / 60.0)
    Input.action_release("move_forward")
    _expect(not bool(player.get("click_move_active")), "Manual keyboard input should cancel the active click destination")
    _expect(not marker.visible, "The destination ring should hide when keyboard input takes control")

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
        print("CLICK_TO_MOVE_TESTS=PASS")
        quit(0)
        return
    for failure in failures:
        push_error(failure)
    print("CLICK_TO_MOVE_TESTS=FAIL count=%d" % failures.size())
    quit(1)
