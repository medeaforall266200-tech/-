extends SceneTree

const OUTPUT_PATH := "res://screenshots/target_cycle_gameplay.png"

func _initialize() -> void:
    root.borderless = true
    root.size = Vector2i(1600, 900)
    DisplayServer.window_set_size(Vector2i(1600, 900))
    call_deferred("_capture")

func _capture() -> void:
    var packed := ResourceLoader.load("res://scenes/main.tscn") as PackedScene
    if packed == null:
        push_error("Could not load the main gameplay scene")
        quit(1)
        return
    var game := packed.instantiate() as Node3D
    if game == null:
        push_error("Main gameplay scene is not a Node3D")
        quit(1)
        return
    root.add_child(game)
    await process_frame
    await physics_frame

    var player := game.get("player") as CharacterBody3D
    var camera := game.get("camera") as Camera3D
    var enemies: Array = game.get("enemies")
    if player == null or camera == null or enemies.size() < 2:
        push_error("Gameplay scene must provide a player, camera, and two enemies")
        quit(1)
        return
    player.set_physics_process(false)
    for enemy_value in enemies:
        var enemy := enemy_value as CharacterBody3D
        if enemy != null:
            enemy.set_physics_process(false)
    for companion_value in game.get("companions"):
        var companion := companion_value as CharacterBody3D
        if companion != null:
            companion.set_physics_process(false)

    var player_x := 0.0
    var player_z := 27.0
    player.global_position = Vector3(player_x, float(game.call("ground_height_at", player_x, player_z)) + 0.1, player_z)
    var target_positions: Array[Vector2] = [Vector2(-1.0, 24.0), Vector2(2.4, 23.8), Vector2(-3.6, 20.5), Vector2(4.6, 19.0)]
    for index in range(mini(enemies.size(), target_positions.size())):
        var enemy := enemies[index] as CharacterBody3D
        var target_position: Vector2 = target_positions[index]
        enemy.global_position = Vector3(target_position.x, float(game.call("ground_height_at", target_position.x, target_position.y)) + 0.1, target_position.y)
    await physics_frame

    game.set_process(false)
    camera.global_position = player.global_position + Vector3(0.0, 7.3, 9.4)
    camera.look_at(player.global_position + Vector3(0.0, 1.2, -1.0), Vector3.UP)
    camera.current = true
    game.call("start_game")
    var hud := game.get("hud") as CanvasLayer
    if hud != null:
        hud.set("toast_time", 0.0)
        var toast := hud.get("toast_panel") as Control
        if toast != null:
            toast.visible = false
        hud.call("_toggle_keybind_strip")

    _send_target_cycle(game)
    _send_target_cycle(game)
    if hud != null:
        hud.call("_process", 0.0)
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw

    var viewport_texture := root.get_texture()
    if viewport_texture == null:
        push_error("No rendered viewport texture is available; run this capture with an X11 display driver")
        quit(1)
        return
    var image := viewport_texture.get_image()
    if image == null:
        push_error("The rendered viewport did not provide an image")
        quit(1)
        return
    image.convert(Image.FORMAT_RGBA8)
    var error := image.save_png(OUTPUT_PATH)
    if error != OK:
        push_error("Could not save target-cycle screenshot: %s" % error_string(error))
        quit(1)
        return
    var selected: Node3D = player.get("selected_enemy")
    print("TARGET_CYCLE_SCREENSHOT=%s size=%s selected=%s" % [OUTPUT_PATH, image.get_size(), selected.name if selected != null else "none"])
    game.queue_free()
    await process_frame
    quit(0)

func _send_target_cycle(game: Node3D) -> void:
    var event := InputEventKey.new()
    event.physical_keycode = KEY_TAB
    event.pressed = true
    game.call("_input", event)
