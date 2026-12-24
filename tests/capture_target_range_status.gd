extends SceneTree

const OUTPUT_PATH := "res://screenshots/target_range_status_gameplay.png"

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
    var hud := game.get("hud") as CanvasLayer
    var enemies: Array = game.get("enemies")
    if player == null or camera == null or hud == null or enemies.size() < 2:
        push_error("Gameplay scene must provide Kain, camera, HUD, and multiple enemies")
        quit(1)
        return

    player.set_physics_process(false)
    game.set_process(false)
    var target: CharacterBody3D
    var boss: CharacterBody3D
    for enemy_value in enemies:
        var enemy := enemy_value as CharacterBody3D
        if enemy == null:
            continue
        enemy.set_physics_process(false)
        if bool(enemy.get("is_boss")):
            boss = enemy
        elif target == null:
            target = enemy
        else:
            enemy.global_position = _ground_position(game, 48.0, 48.0)
    for companion_value in game.get("companions"):
        var companion := companion_value as CharacterBody3D
        if companion != null:
            companion.set_physics_process(false)
            companion.global_position = _ground_position(game, 45.0, 45.0)
    if target == null:
        push_error("Gameplay scene must provide a regular enemy target")
        quit(1)
        return
    if boss != null:
        boss.global_position = _ground_position(game, 52.0, 52.0)

    player.global_position = _ground_position(game, 0.0, -20.0)
    target.global_position = _ground_position(game, -5.3, -22.3)
    camera.global_position = player.global_position + Vector3(0.0, 7.3, 9.4)
    camera.look_at(player.global_position + Vector3(0.0, 1.2, -1.0), Vector3.UP)
    camera.current = true
    game.call("start_game")
    hud.set("toast_time", 0.0)
    var toast := hud.get("toast_panel") as Control
    if toast != null:
        toast.visible = false
    player.call("set_selected_enemy", target)
    hud.call("_process", 0.0)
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
        push_error("Could not save target range screenshot: %s" % error_string(error))
        quit(1)
        return
    print("TARGET_RANGE_STATUS_SCREENSHOT=%s size=%s distance=%.2f" % [OUTPUT_PATH, image.get_size(), player.global_position.distance_to(target.global_position)])
    for audio_value in game.find_children("*", "AudioStreamPlayer3D", true, false):
        var audio_player := audio_value as AudioStreamPlayer3D
        if audio_player != null:
            audio_player.stop()
            audio_player.queue_free()
    game.queue_free()
    await process_frame
    quit(0)

func _ground_position(game: Node3D, x: float, z: float) -> Vector3:
    return Vector3(x, float(game.call("ground_height_at", x, z)) + 0.1, z)
