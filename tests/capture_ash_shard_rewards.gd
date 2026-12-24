extends SceneTree

const OUTPUT_PATH := "res://screenshots/ash_shard_rewards_gameplay.png"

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
    if player == null or camera == null:
        push_error("Gameplay scene must provide Kain and the follow camera")
        quit(1)
        return
    player.set_physics_process(false)
    game.set_process(false)
    for enemy_value in game.get("enemies"):
        var enemy := enemy_value as CharacterBody3D
        if enemy != null:
            enemy.set_physics_process(false)
            enemy.global_position = _ground_position(game, 42.0, 48.0)
    for companion_value in game.get("companions"):
        var companion := companion_value as CharacterBody3D
        if companion != null:
            companion.set_physics_process(false)
            companion.global_position = _ground_position(game, 40.0, 45.0)

    player.global_position = _ground_position(game, 0.0, 33.0)
    game.set("ash_shard_count", 2)
    game.call("start_game")
    var pickup := game.call("spawn_ash_shard_drop", _ground_position(game, 2.0, 33.0), 1) as Node3D
    if pickup == null:
        push_error("Could not spawn a preview ash shard")
        quit(1)
        return
    pickup.set_process(false)

    camera.global_position = player.global_position + Vector3(0.0, 7.3, 9.4)
    camera.look_at(player.global_position + Vector3(0.0, 1.2, -1.0), Vector3.UP)
    camera.current = true
    var hud := game.get("hud") as CanvasLayer
    if hud != null:
        hud.call("_process", 0.0)
        hud.set("toast_time", 0.0)
        var toast := hud.get("toast_panel") as Control
        if toast != null:
            toast.visible = false

    await process_frame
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
        push_error("Could not save ash shard screenshot: %s" % error_string(error))
        quit(1)
        return
    print("ASH_SHARD_REWARDS_SCREENSHOT=%s size=%s" % [OUTPUT_PATH, image.get_size()])
    game.queue_free()
    await process_frame
    quit(0)

func _ground_position(game: Node3D, x: float, z: float) -> Vector3:
    return Vector3(x, float(game.call("ground_height_at", x, z)) + 0.1, z)
