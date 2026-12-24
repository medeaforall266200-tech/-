extends SceneTree

const OUTPUT_PATH := "res://screenshots/respawn_protection_gameplay.png"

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
    if player == null or camera == null or hud == null:
        push_error("Gameplay scene must provide Kain, camera, and HUD")
        quit(1)
        return
    player.set_physics_process(false)
    game.set_process(false)
    for enemy_value in game.get("enemies"):
        var enemy := enemy_value as CharacterBody3D
        if enemy != null:
            enemy.set_physics_process(false)
    for companion_value in game.get("companions"):
        var companion := companion_value as CharacterBody3D
        if companion != null:
            companion.set_physics_process(false)
    game.call("start_game")

    player.health = 12.0
    player.call("take_damage", 20.0)
    var focus := player.global_position
    camera.global_position = focus + Vector3(0.0, 7.3, 10.0)
    camera.look_at(focus + Vector3(0.0, 1.0, 0.0), Vector3.UP)
    camera.current = true
    hud.call("_process", 0.0)
    await process_frame
    await RenderingServer.frame_post_draw

    var image := root.get_texture().get_image()
    if image == null:
        push_error("The rendered viewport did not provide an image")
        quit(1)
        return
    image.convert(Image.FORMAT_RGBA8)
    var error := image.save_png(OUTPUT_PATH)
    if error != OK:
        push_error("Could not save respawn-protection screenshot: %s" % error_string(error))
        quit(1)
        return
    print("RESPAWN_PROTECTION_SCREENSHOT=%s size=%s" % [OUTPUT_PATH, image.get_size()])

    for audio_value in game.find_children("*", "AudioStreamPlayer3D", true, false):
        var audio_player := audio_value as AudioStreamPlayer3D
        if audio_player != null:
            audio_player.stop()
            audio_player.queue_free()
    game.queue_free()
    await process_frame
    quit(0)
