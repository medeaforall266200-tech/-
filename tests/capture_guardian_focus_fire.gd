extends SceneTree

const MAIN_SCENE := preload("res://scenes/main.tscn")
const OUTPUT_PATH := "res://screenshots/guardian_focus_fire.png"

func _initialize() -> void:
    root.borderless = true
    root.size = Vector2i(1600, 900)
    DisplayServer.window_set_size(Vector2i(1600, 900))
    call_deferred("_capture")

func _capture() -> void:
    var game := MAIN_SCENE.instantiate() as Node3D
    if game == null:
        push_error("Main gameplay scene did not instantiate")
        quit(1)
        return
    root.add_child(game)
    await process_frame
    await physics_frame

    var player := game.get("player") as CharacterBody3D
    var enemies: Array = game.get("enemies")
    var companions: Array = game.get("companions")
    var boss: CharacterBody3D
    var wardens: Array[CharacterBody3D] = []
    for index in range(enemies.size()):
        var enemy := enemies[index] as CharacterBody3D
        if enemy == null:
            continue
        enemy.set_physics_process(false)
        if bool(enemy.get("is_boss")):
            boss = enemy
        else:
            wardens.append(enemy)
    if player == null or boss == null or wardens.size() < 2 or companions.size() < 2:
        push_error("Capture scene must provide Kain, the boss, two wardens, and both guardians")
        game.queue_free()
        await process_frame
        quit(1)
        return

    game.call("start_game")
    game.set("kill_count", 3)
    game.set("boss_defeated", false)
    game.set("quest_complete", false)
    var player_position := _ground_position(game, 0.0, -14.5)
    player.global_position = player_position
    var boss_position := _ground_position(game, 5.2, -22.0)
    boss.global_position = boss_position
    boss.set("health", 520.0)
    boss.set("armor_gauge", 100.0)
    boss.set("boss_phase", 1)
    boss.set("attack_timer", 10.0)
    var decoy_position := _ground_position(game, 0.0, -18.8)
    wardens[0].global_position = decoy_position
    wardens[0].set("health", 118.0)
    wardens[1].global_position = _ground_position(game, 48.0, 50.0)
    wardens[1].set("health", 118.0)
    for index in range(2, wardens.size()):
        wardens[index].global_position = _ground_position(game, 52.0 + float(index) * 5.0, 50.0)
    var guardian_positions := [Vector2(2.5, -19.4), Vector2(5.5, -18.5)]
    for index in range(companions.size()):
        var guardian := companions[index] as CharacterBody3D
        if guardian == null:
            continue
        guardian.global_position = _ground_position(game, guardian_positions[index].x, guardian_positions[index].y)
        guardian.velocity = Vector3.ZERO
        guardian.set("attack_timer", 0.0)
        guardian.set_physics_process(false)

    game.set("squad_order", 2)
    player.set_physics_process(false)
    player.call("set_selected_enemy", boss)
    game.set_process(false)
    var camera := game.get("camera") as Camera3D
    if camera != null:
        camera.current = true
        camera.global_position = player.global_position + Vector3(0.0, 8.2, 10.4)
        camera.look_at(player.global_position + Vector3(0.0, 1.2, -4.8), Vector3.UP)
    var hud := game.get("hud") as CanvasLayer
    if hud != null:
        hud.call("_process", 0.0)
        hud.call("show_message", "أمر حرس سِخت: هجوم على هدف كاين المحدد ضمن 34م، أو الأقرب", 3.0)
    for _frame_index in range(3):
        await process_frame
    await RenderingServer.frame_post_draw
    var image := root.get_texture().get_image()
    if image == null:
        push_error("Could not read the rendered gameplay image")
        game.queue_free()
        await process_frame
        quit(1)
        return
    image.convert(Image.FORMAT_RGBA8)
    var error := image.save_png(OUTPUT_PATH)
    if error != OK:
        push_error("Could not write the focus-fire screenshot: %s" % error_string(error))
        game.queue_free()
        await process_frame
        quit(1)
        return
    print("GUARDIAN_FOCUS_FIRE_SCREENSHOT=%s size=%s" % [OUTPUT_PATH, image.get_size()])
    for audio_value in game.find_children("*", "AudioStreamPlayer3D", true, false):
        var audio_player := audio_value as AudioStreamPlayer3D
        if audio_player != null:
            audio_player.stop()
            audio_player.queue_free()
    game.queue_free()
    for _frame_index in range(3):
        await process_frame
    quit(0)

func _ground_position(game: Node3D, x: float, z: float) -> Vector3:
    return Vector3(x, float(game.call("ground_height_at", x, z)) + 0.1, z)
