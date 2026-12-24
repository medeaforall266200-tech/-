extends SceneTree

const OUTPUT_PATH := "res://screenshots/damage_vignette_gameplay.png"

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
    var player_z := -20.0
    player.global_position = Vector3(player_x, float(game.call("ground_height_at", player_x, player_z)) + 0.1, player_z)
    var first_enemy := enemies[0] as CharacterBody3D
    first_enemy.global_position = Vector3(-3.0, float(game.call("ground_height_at", -3.0, -22.5)) + 0.1, -22.5)
    var second_enemy := enemies[1] as CharacterBody3D
    second_enemy.global_position = Vector3(2.0, float(game.call("ground_height_at", 2.0, -21.5)) + 0.1, -21.5)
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

    player.call("take_damage", 35.0)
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
        push_error("Could not save damage-vignette screenshot: %s" % error_string(error))
        quit(1)
        return
    print("DAMAGE_VIGNETTE_SCREENSHOT=%s size=%s health=%s" % [OUTPUT_PATH, image.get_size(), player.get("health")])
    game.queue_free()
    await process_frame
    quit(0)
