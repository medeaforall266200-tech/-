extends SceneTree

const OUTPUT_PATH := "res://screenshots/minion_telegraph_gameplay.png"
const MAIN_SCENE := preload("res://scenes/main.tscn")

func _initialize() -> void:
    root.borderless = true
    root.size = Vector2i(1600, 900)
    DisplayServer.window_set_size(Vector2i(1600, 900))
    call_deferred("_capture")

func _capture() -> void:
    var game := MAIN_SCENE.instantiate() as Node3D
    if game == null:
        push_error("Main scene did not instantiate for the minion telegraph capture")
        quit(1)
        return
    root.add_child(game)
    await process_frame
    await physics_frame

    var player := game.get("player") as CharacterBody3D
    var camera := game.get("camera") as Camera3D
    var enemies: Array = game.get("enemies")
    var minion: CharacterBody3D
    for enemy_value in enemies:
        var candidate := enemy_value as CharacterBody3D
        if candidate != null and not bool(candidate.get("is_boss")):
            minion = candidate
            break
    if player == null or camera == null or minion == null:
        push_error("Gameplay capture requires a player, camera, and minion")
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
    game.set_process(false)
    game.call("start_game")

    var player_x := 0.0
    var player_z := 27.0
    player.global_position = Vector3(player_x, float(game.call("ground_height_at", player_x, player_z)) + 0.1, player_z)
    var minion_x := 1.75
    var minion_z := 27.0
    minion.global_position = Vector3(minion_x, float(game.call("ground_height_at", minion_x, minion_z)) + 0.1, minion_z)
    minion.set("attack_timer", 0.0)
    minion.set_physics_process(true)

    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.size = 12.0
    camera.global_position = Vector3(0.0, 10.5, 35.0)
    camera.look_at(Vector3(0.0, 0.9, 26.5), Vector3.UP)
    camera.current = true

    var hud := game.get("hud") as CanvasLayer
    if hud != null:
        hud.set("toast_time", 0.0)
        var toast := hud.get("toast_panel") as Control
        if toast != null:
            toast.visible = false
        hud.call("_toggle_keybind_strip")

    var marker := minion.get("telegraph_marker") as AnimatedSprite3D
    if marker == null:
        push_error("Minion does not expose a telegraph marker")
        quit(1)
        return
    var marker_visible := false
    for frame_index in range(45):
        await physics_frame
        if marker.visible:
            marker_visible = true
            break
    if not marker_visible:
        push_error("Minion did not start its warning within the expected time")
        quit(1)
        return

    for capture_frame in range(10):
        await physics_frame
    game.get_tree().paused = true
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var viewport_texture := root.get_texture()
    if viewport_texture == null:
        push_error("No rendered viewport is available; use an X11 display driver for this capture")
        quit(1)
        return
    var image := viewport_texture.get_image()
    if image == null or image.is_empty():
        push_error("The gameplay viewport did not provide an image")
        quit(1)
        return
    image.convert(Image.FORMAT_RGBA8)
    var error := image.save_png(OUTPUT_PATH)
    if error != OK:
        push_error("Could not save minion telegraph screenshot: %s" % error_string(error))
        quit(1)
        return
    print("MINION_TELEGRAPH_SCREENSHOT=%s size=%s marker=%s" % [OUTPUT_PATH, image.get_size(), marker.name])
    game.get_tree().paused = false
    game.queue_free()
    await process_frame
    quit(0)
