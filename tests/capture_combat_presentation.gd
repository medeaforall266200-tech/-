extends SceneTree

const OUTPUT_PATH := "res://screenshots/combat_presentation_x11.png"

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
    var game = packed.instantiate()
    root.add_child(game)
    await process_frame

    var boss: Node3D = null
    var target: Node3D = null
    for enemy in game.get("enemies"):
        if bool(enemy.get("is_boss")):
            boss = enemy
        elif target == null:
            target = enemy
    if boss == null or target == null or game.get("player") == null:
        push_error("Gameplay scene is missing the player, a minion, or the boss")
        quit(1)
        return

    var player: CharacterBody3D = game.get("player") as CharacterBody3D
    var screenshot_camera := game.get("camera") as Camera3D
    if screenshot_camera != null:
        screenshot_camera.fov = 44.0
    target.global_position = player.global_position + Vector3(1.5, 0.0, -2.2)
    var boss_x := player.global_position.x + 3.0
    var boss_z := player.global_position.z - 6.0
    boss.global_position = Vector3(boss_x, float(game.call("ground_height_at", boss_x, boss_z)) + 0.1, boss_z)
    boss.set("spawn_position", boss.global_position)
    game.set("kill_count", 3)
    game.call("start_game")

    player.call("_basic_attack")
    await create_timer(0.27).timeout
    player.call("_ward_parry")
    player.call("_phantom_dash", Vector3.RIGHT)
    boss.call("_begin_boss_telegraph")

    await create_timer(0.12).timeout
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
        push_error("Could not save combat screenshot: %s" % error_string(error))
        quit(1)
        return
    print("COMBAT_SCREENSHOT=%s size=%s" % [OUTPUT_PATH, image.get_size()])
    game.queue_free()
    await process_frame
    quit(0)
