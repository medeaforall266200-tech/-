extends SceneTree

const OUTPUT_PATH := "res://screenshots/damage_feedback_gameplay.png"
const MAIN_SCENE := preload("res://scenes/main.tscn")

func _initialize() -> void:
    root.borderless = true
    root.size = Vector2i(1600, 900)
    DisplayServer.window_set_size(Vector2i(1600, 900))
    call_deferred("_capture")

func _capture() -> void:
    var game := MAIN_SCENE.instantiate() as Node3D
    if game == null:
        push_error("Main scene did not instantiate for the damage feedback capture")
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
        push_error("Gameplay capture requires Kain, a camera, and a minion")
        quit(1)
        return

    player.set_physics_process(false)
    for enemy_value in enemies:
        var enemy := enemy_value as CharacterBody3D
        if enemy != null:
            enemy.set_physics_process(false)
    var companion_index := 0
    for companion_value in game.get("companions"):
        var companion := companion_value as CharacterBody3D
        if companion != null:
            companion.set_physics_process(false)
            companion.global_position = Vector3(55.0 + float(companion_index) * 4.0, 0.0, 55.0)
            companion_index += 1
    game.call("start_game")

    var player_x := 0.0
    var player_z := 27.0
    player.global_position = Vector3(player_x, float(game.call("ground_height_at", player_x, player_z)) + 0.1, player_z)
    var minion_x := 1.75
    minion.global_position = Vector3(minion_x, float(game.call("ground_height_at", minion_x, player_z)) + 0.1, player_z)
    player.call("set_selected_enemy", minion)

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

    player.call("request_basic_attack")
    await create_timer(0.4).timeout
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
        push_error("Could not save damage feedback screenshot: %s" % error_string(error))
        quit(1)
        return
    print("DAMAGE_FEEDBACK_SCREENSHOT=%s size=%s target_health=%s" % [OUTPUT_PATH, image.get_size(), minion.get("health")])
    game.get_tree().paused = false
    for frame_index in range(60):
        await process_frame
    game.queue_free()
    await process_frame
    quit(0)
