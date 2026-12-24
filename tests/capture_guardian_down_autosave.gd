extends SceneTree

const OUTPUT_PATH := "res://screenshots/guardian_down_autosave_gameplay.png"
const SAVE_PATH := "user://shattered_duat_guardian_down_capture.json"
const STORE_SCRIPT := preload("res://scripts/checkpoint_store.gd")

func _initialize() -> void:
    root.borderless = true
    root.size = Vector2i(1600, 900)
    DisplayServer.window_set_size(Vector2i(1600, 900))
    call_deferred("_capture")

func _capture() -> void:
    _cleanup_test_files()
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
    var original_companions: Array = game.get("companions").duplicate()
    if player == null or camera == null or hud == null or original_companions.size() != 2:
        push_error("Gameplay scene must provide Kain, camera, HUD, and two guardians")
        quit(1)
        return

    player.set_physics_process(false)
    game.set_process(false)
    for enemy_value in game.get("enemies"):
        var enemy := enemy_value as CharacterBody3D
        if enemy != null:
            enemy.set_physics_process(false)
    for companion_value in original_companions:
        var companion := companion_value as CharacterBody3D
        if companion != null:
            companion.set_physics_process(false)

    game.set("checkpoint_store", STORE_SCRIPT.new(SAVE_PATH))
    game.call("start_game")
    player.global_position = Vector3(0.0, float(game.call("ground_height_at", 0.0, 27.0)) + 0.1, 27.0)
    var fallen := original_companions[0] as CharacterBody3D
    fallen.call("take_damage", 500.0)
    await process_frame

    var saved_payload: Dictionary = STORE_SCRIPT.new(SAVE_PATH).call("load_payload")
    var saved_companions: Array = saved_payload.get("companions", [])
    var saved_fallen_slots: Array = saved_payload.get("fallen_companion_slots", [])
    var living_companions: Array = game.get("companions")
    if saved_payload.is_empty() or saved_companions.size() != 1 or saved_fallen_slots.size() != 1 or living_companions.size() != 1:
        push_error("Guardian defeat did not persist the expected one-living, one-fallen roster")
        _cleanup_game(game)
        quit(1)
        return
    var survivor := living_companions[0] as CharacterBody3D
    survivor.set_physics_process(false)

    var focus_point := (player.global_position + survivor.global_position) * 0.5
    camera.global_position = focus_point + Vector3(0.0, 7.0, 10.0)
    camera.look_at(focus_point + Vector3(0.0, 1.0, 0.0), Vector3.UP)
    camera.current = true
    hud.call("_process", 0.0)
    await process_frame
    await RenderingServer.frame_post_draw

    var image := root.get_texture().get_image()
    if image == null:
        push_error("The rendered viewport did not provide an image")
        _cleanup_game(game)
        quit(1)
        return
    image.convert(Image.FORMAT_RGBA8)
    var error := image.save_png(OUTPUT_PATH)
    if error != OK:
        push_error("Could not save guardian-down screenshot: %s" % error_string(error))
        _cleanup_game(game)
        quit(1)
        return
    print("GUARDIAN_DOWN_AUTOSAVE_SCREENSHOT=%s size=%s" % [OUTPUT_PATH, image.get_size()])

    _cleanup_game(game)
    quit(0)

func _cleanup_game(game: Node3D) -> void:
    for audio_value in game.find_children("*", "AudioStreamPlayer3D", true, false):
        var audio_player := audio_value as AudioStreamPlayer3D
        if audio_player != null:
            audio_player.stop()
            audio_player.queue_free()
    game.queue_free()
    await process_frame
    _cleanup_test_files()

func _cleanup_test_files() -> void:
    for suffix in ["", ".tmp", ".bak"]:
        var absolute_path := ProjectSettings.globalize_path(SAVE_PATH + suffix)
        if FileAccess.file_exists(absolute_path):
            DirAccess.remove_absolute(absolute_path)
