extends SceneTree

const OUTPUT_PATH := "res://screenshots/objective_compass_gameplay.png"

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
    var boss: CharacterBody3D
    for enemy_value in enemies:
        var enemy := enemy_value as CharacterBody3D
        if enemy == null:
            continue
        enemy.set_physics_process(false)
        if bool(enemy.get("is_boss")):
            boss = enemy
    if player == null or camera == null or hud == null or boss == null:
        push_error("Gameplay scene must provide Kain, camera, HUD, and the boss")
        quit(1)
        return
    player.set_physics_process(false)
    game.set_process(false)
    for companion_value in game.get("companions"):
        var companion := companion_value as CharacterBody3D
        if companion != null:
            companion.set_physics_process(false)

    game.call("start_game")
    var player_x := 0.0
    var player_z := -13.0
    player.global_position = Vector3(player_x, float(game.call("ground_height_at", player_x, player_z)) + 0.1, player_z)
    var boss_x := 8.0
    var boss_z := -23.0
    boss.global_position = Vector3(boss_x, float(game.call("ground_height_at", boss_x, boss_z)) + 0.1, boss_z)
    game.set("kill_count", 3)

    camera.global_position = player.global_position + Vector3(0.0, 7.3, 9.4)
    camera.look_at(player.global_position + Vector3(0.0, 1.2, -1.0), Vector3.UP)
    camera.current = true
    hud.set("toast_time", 0.0)
    var toast := hud.get("toast_panel") as Control
    if toast != null:
        toast.visible = false
    hud.call("_process", 0.0)
    var compass := hud.get("objective_compass") as Control
    if compass != null:
        compass.call("_process", 0.0)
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
        push_error("Could not save objective-compass screenshot: %s" % error_string(error))
        quit(1)
        return
    print("OBJECTIVE_COMPASS_SCREENSHOT=%s size=%s" % [OUTPUT_PATH, image.get_size()])

    for audio_value in game.find_children("*", "AudioStreamPlayer3D", true, false):
        var audio_player := audio_value as AudioStreamPlayer3D
        if audio_player != null:
            audio_player.stop()
            audio_player.queue_free()
    game.queue_free()
    await process_frame
    quit(0)
