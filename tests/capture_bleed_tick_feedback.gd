extends SceneTree

const OUTPUT_PATH := "res://screenshots/bleed_tick_feedback_gameplay.png"
const MAIN_SCENE := preload("res://scenes/main.tscn")

func _initialize() -> void:
    root.borderless = true
    root.size = Vector2i(1600, 900)
    DisplayServer.window_set_size(Vector2i(1600, 900))
    call_deferred("_capture")

func _capture() -> void:
    var game := MAIN_SCENE.instantiate() as Node3D
    if game == null:
        push_error("Main scene did not instantiate for the bleed-tick capture")
        quit(1)
        return
    root.add_child(game)
    await process_frame
    await physics_frame

    var player := game.get("player") as CharacterBody3D
    var camera := game.get("camera") as Camera3D
    var enemies: Array = game.get("enemies")
    var target: CharacterBody3D
    if player == null or camera == null:
        push_error("Bleed-tick capture requires Kain and a gameplay camera")
        quit(1)
        return

    player.set_physics_process(false)
    for index in range(enemies.size()):
        var enemy := enemies[index] as CharacterBody3D
        if enemy == null:
            continue
        enemy.set_physics_process(false)
        enemy.global_position = Vector3(42.0 + float(index) * 3.0, 0.0, 42.0)
        if target == null and not bool(enemy.get("is_boss")):
            target = enemy
    for companion_value in game.get("companions"):
        var companion := companion_value as CharacterBody3D
        if companion != null:
            companion.set_physics_process(false)
            companion.global_position = Vector3(58.0, 0.0, 58.0)
    game.call("start_game")
    if target == null:
        push_error("Bleed-tick capture requires a minion target")
        quit(1)
        return

    var player_z := 27.0
    var target_x := 1.25
    var target_z := 25.5
    player.global_position = Vector3(0.0, float(game.call("ground_height_at", 0.0, player_z)) + 0.1, player_z)
    target.global_position = Vector3(target_x, float(game.call("ground_height_at", target_x, target_z)) + 0.1, target_z)
    target.set("attack_timer", 12.0)
    player.rotation.y = 0.0
    player.call("set_selected_enemy", target)

    var hud := game.get("hud") as CanvasLayer
    if hud != null:
        hud.set("toast_time", 0.0)
        var toast := hud.get("toast_panel") as Control
        if toast != null:
            toast.visible = false
        hud.call("_toggle_keybind_strip")
    target.call("apply_bleed", 2, 4.0)

    var presentation := game.get("combat_presentation") as Node3D
    if presentation == null:
        push_error("Bleed-tick capture requires the combat presentation layer")
        quit(1)
        return
    target.set_physics_process(true)
    var waited_frames := 0
    while waited_frames < 24 and presentation.get_node_or_null("CombatDamageNumber_001") == null:
        await physics_frame
        waited_frames += 1
    target.set_physics_process(false)
    var bleed_number := presentation.get_node_or_null("CombatDamageNumber_001") as Label3D
    if bleed_number == null:
        push_error("No actual bleed tick was rendered before the capture timeout")
        quit(1)
        return
    await create_timer(0.10).timeout

    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.size = 12.0
    camera.global_position = Vector3(0.0, 10.5, 35.0)
    camera.look_at(Vector3(0.5, 0.9, 26.5), Vector3.UP)
    camera.current = true
    game.set_process(false)
    if hud != null:
        hud.call("_process", 0.0)
    game.get_tree().paused = true
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw

    var viewport_texture := root.get_texture()
    if viewport_texture == null:
        push_error("No rendered viewport is available; run the capture with an X11 display driver")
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
        push_error("Could not save bleed-tick screenshot: %s" % error_string(error))
        quit(1)
        return
    print("BLEED_TICK_SCREENSHOT=%s size=%s popup=%s health=%s" % [OUTPUT_PATH, image.get_size(), bleed_number.text, target.get("health")])

    game.get_tree().paused = false
    for audio_value in game.find_children("*", "AudioStreamPlayer3D", true, false):
        var audio_player := audio_value as AudioStreamPlayer3D
        if audio_player != null:
            audio_player.stop()
            audio_player.queue_free()
    for frame_index in range(90):
        await process_frame
    game.queue_free()
    await process_frame
    quit(0)
