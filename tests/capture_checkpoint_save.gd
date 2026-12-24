extends SceneTree

const MAIN_SCENE := preload("res://scenes/main.tscn")
const STORE_SCRIPT := preload("res://scripts/checkpoint_store.gd")
const TEST_SAVE_PATH := "user://shattered_duat_checkpoint_capture_test.json"
const OUTPUT_PATH := "res://screenshots/checkpoint_save_gameplay.png"
const MENU_OUTPUT_PATH := "res://screenshots/checkpoint_continue_menu.png"

func _initialize() -> void:
    root.borderless = true
    root.size = Vector2i(1600, 900)
    DisplayServer.window_set_size(Vector2i(1600, 900))
    call_deferred("_capture")

func _capture() -> void:
    _cleanup_test_files()
    var game := MAIN_SCENE.instantiate() as Node3D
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
        push_error("Gameplay scene must provide Kain, the camera, and HUD")
        game.queue_free()
        await process_frame
        _cleanup_test_files()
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

    game.set("checkpoint_store", STORE_SCRIPT.new(TEST_SAVE_PATH))
    player.global_position = _ground_position(game, -3.8, 27.0)
    player.health = 60.0
    game.set("ash_shard_count", 3)
    game.call("start_game")
    hud.call("_process", 0.0)
    var saved := bool(game.call("save_checkpoint_at_shrine"))
    if not saved:
        push_error("Could not save the isolated screenshot checkpoint at the shrine")
        game.queue_free()
        await process_frame
        _cleanup_test_files()
        quit(1)
        return
    hud.call("_process", 0.0)

    camera.global_position = player.global_position + Vector3(0.0, 7.3, 9.4)
    camera.look_at(player.global_position + Vector3(0.0, 1.2, -1.0), Vector3.UP)
    camera.current = true
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image := root.get_texture().get_image()
    if image == null:
        push_error("The rendered viewport did not provide an image")
        game.queue_free()
        await process_frame
        _cleanup_test_files()
        quit(1)
        return
    image.convert(Image.FORMAT_RGBA8)
    var error := image.save_png(OUTPUT_PATH)
    if error != OK:
        push_error("Could not save checkpoint screenshot: %s" % error_string(error))
        game.queue_free()
        await process_frame
        _cleanup_test_files()
        quit(1)
        return

    print("CHECKPOINT_SAVE_SCREENSHOT=%s size=%s" % [OUTPUT_PATH, image.get_size()])
    var old_title := hud.get("title_overlay") as Control
    if old_title != null:
        old_title.queue_free()
    await process_frame
    hud.set("title_overlay", null)
    game.set("game_started", false)
    hud.call("_build_title_screen")
    hud.call("show_title")
    var continue_button := hud.get("continue_button") as Button
    if continue_button == null or not continue_button.visible:
        push_error("A valid local checkpoint should expose the continue button on the title screen")
        game.queue_free()
        await process_frame
        _cleanup_test_files()
        quit(1)
        return
    await process_frame
    await RenderingServer.frame_post_draw
    var menu_image := root.get_texture().get_image()
    if menu_image == null:
        push_error("The title viewport did not provide an image")
        game.queue_free()
        await process_frame
        _cleanup_test_files()
        quit(1)
        return
    menu_image.convert(Image.FORMAT_RGBA8)
    var menu_error := menu_image.save_png(MENU_OUTPUT_PATH)
    if menu_error != OK:
        push_error("Could not save continue menu screenshot: %s" % error_string(menu_error))
        game.queue_free()
        await process_frame
        _cleanup_test_files()
        quit(1)
        return
    print("CHECKPOINT_CONTINUE_MENU_SCREENSHOT=%s size=%s" % [MENU_OUTPUT_PATH, menu_image.get_size()])
    for audio_value in game.find_children("*", "AudioStreamPlayer3D", true, false):
        var audio_player := audio_value as AudioStreamPlayer3D
        if audio_player != null:
            audio_player.stop()
            audio_player.queue_free()
    game.queue_free()
    for _frame_index in range(3):
        await process_frame
    _cleanup_test_files()
    quit(0)

func _ground_position(game: Node3D, x: float, z: float) -> Vector3:
    return Vector3(x, float(game.call("ground_height_at", x, z)) + 0.1, z)

func _cleanup_test_files() -> void:
    for suffix in ["", ".tmp", ".bak"]:
        var absolute_path := ProjectSettings.globalize_path(TEST_SAVE_PATH + suffix)
        if FileAccess.file_exists(absolute_path):
            DirAccess.remove_absolute(absolute_path)
