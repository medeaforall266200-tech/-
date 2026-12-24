extends SceneTree

const OUTPUT_PATH := "res://screenshots/telegraph_progress_glow.png"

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
    if player == null or camera == null or hud == null:
        push_error("Gameplay scene must provide Kain, camera, and HUD")
        quit(1)
        return
    player.set_physics_process(false)
    game.set_process(false)
    for enemy_value in enemies:
        var enemy := enemy_value as CharacterBody3D
        if enemy == null:
            continue
        enemy.set_physics_process(false)
        if bool(enemy.get("is_boss")):
            boss = enemy
        else:
            enemy.global_position = _ground_position(game, 48.0, 48.0)
    for companion_value in game.get("companions"):
        var companion := companion_value as CharacterBody3D
        if companion != null:
            companion.set_physics_process(false)
            companion.global_position = _ground_position(game, 45.0, 45.0)
    if boss == null:
        push_error("Gameplay scene must provide the seal-breaker boss")
        quit(1)
        return

    game.call("start_game")
    game.set("kill_count", 3)
    player.global_position = _ground_position(game, 0.0, 20.0)
    player.health = 100.0
    boss.global_position = _ground_position(game, -0.65, 17.5)
    boss.set("boss_phase", 1)
    player.call("set_selected_enemy", boss)
    camera.global_position = player.global_position + Vector3(0.0, 10.8, 14.0)
    camera.look_at(player.global_position + Vector3(0.0, 0.45, -1.0), Vector3.UP)
    camera.current = true

    boss.call("_begin_boss_telegraph")
    boss.call("_physics_process", 0.78)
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
        push_error("Could not save telegraph progress screenshot: %s" % error_string(error))
        quit(1)
        return
    var ring := boss.get("boss_warning_ring") as MeshInstance3D
    var warning_material := ring.material_override as StandardMaterial3D if ring != null else null
    print("TELEGRAPH_PROGRESS_SCREENSHOT=%s size=%s glow=%s" % [OUTPUT_PATH, image.get_size(), warning_material.emission_energy_multiplier if warning_material != null else -1.0])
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
