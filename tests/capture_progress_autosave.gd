extends SceneTree

const MAIN_SCENE := preload("res://scenes/main.tscn")
const STORE_SCRIPT := preload("res://scripts/checkpoint_store.gd")
const TEST_SAVE_PATH := "user://shattered_duat_progress_autosave_capture_test.json"
const OUTPUT_PATH := "res://screenshots/progress_autosave_gameplay.png"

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
        push_error("Gameplay scene must provide Kain, camera, and HUD")
        await _dispose_game(game)
        _cleanup_test_files()
        quit(1)
        return

    player.set_physics_process(false)
    game.set_process(false)
    for enemy_value in game.get("enemies"):
        var enemy := enemy_value as CharacterBody3D
        if enemy != null:
            enemy.set_physics_process(false)
    for companion_value in game.get("companions"):
        var companion := companion_value as CharacterBody3D
        if companion != null:
            companion.set_physics_process(false)

    game.set("checkpoint_store", STORE_SCRIPT.new(TEST_SAVE_PATH))
    game.call("start_game")
    var player_position := _ground_position(game, -21.0, 9.0)
    player.global_position = player_position
    var companions: Array = game.get("companions")
    for index in range(companions.size()):
        var companion := companions[index] as CharacterBody3D
        if companion != null:
            companion.global_position = _ground_position(game, -24.0 + float(index) * 6.0, 12.2)

    var victim := _find_named(game.get("enemies"), "Ashbound_00") as CharacterBody3D
    var visible_target := _find_named(game.get("enemies"), "Ashbound_01") as CharacterBody3D
    if victim == null or visible_target == null:
        push_error("The expected ash wardens were not created")
        await _dispose_game(game)
        _cleanup_test_files()
        quit(1)
        return
    victim.global_position = _ground_position(game, -21.0, 9.0)
    visible_target.global_position = _ground_position(game, -15.8, 9.6)
    var other := _find_named(game.get("enemies"), "Ashbound_02") as CharacterBody3D
    if other != null:
        other.global_position = _ground_position(game, -24.5, 15.2)
    victim.take_damage(1000.0, player.global_position, 100.0)

    var pickups: Array = game.get("ash_shard_pickups")
    if pickups.is_empty():
        push_error("The defeated warden did not create a shard drop")
        await _dispose_game(game)
        _cleanup_test_files()
        quit(1)
        return
    var pickup := pickups[0] as Node3D
    if pickup != null:
        pickup.set_process(false)
        game.call("collect_ash_shard", pickup)

    player.call("set_selected_enemy", visible_target)
    camera.global_position = player.global_position + Vector3(0.0, 8.0, 10.0)
    camera.look_at(player.global_position + Vector3(0.0, 1.0, -0.4), Vector3.UP)
    camera.current = true
    hud.call("_process", 0.0)

    var payload: Dictionary = STORE_SCRIPT.new(TEST_SAVE_PATH).call("load_payload")
    var toast_label := hud.get("toast_label") as Label
    if int(payload.get("kill_count", -1)) != 1 or int(payload.get("ash_shard_count", -1)) != 1:
        push_error("The screenshot fixture did not persist the expected kill and shard collection")
        await _dispose_game(game)
        _cleanup_test_files()
        quit(1)
        return
    if toast_label == null or not toast_label.text.contains("حُفظ التقدم محلياً"):
        push_error("The HUD did not show the local autosave confirmation")
        await _dispose_game(game)
        _cleanup_test_files()
        quit(1)
        return

    for _frame_index in range(4):
        await process_frame
    await RenderingServer.frame_post_draw
    var image := root.get_texture().get_image()
    if image == null:
        push_error("The rendered viewport did not provide an image")
        await _dispose_game(game)
        _cleanup_test_files()
        quit(1)
        return
    image.convert(Image.FORMAT_RGBA8)
    var error := image.save_png(OUTPUT_PATH)
    if error != OK:
        push_error("Could not save progress autosave screenshot: %s" % error_string(error))
        await _dispose_game(game)
        _cleanup_test_files()
        quit(1)
        return

    print("PROGRESS_AUTOSAVE_SCREENSHOT=%s size=%s" % [OUTPUT_PATH, image.get_size()])
    await _dispose_game(game)
    _cleanup_test_files()
    quit(0)

func _find_named(values: Array, wanted_name: String) -> Node3D:
    for value in values:
        var node := value as Node3D
        if node != null and node.name == wanted_name:
            return node
    return null

func _ground_position(game: Node3D, x: float, z: float) -> Vector3:
    return Vector3(x, float(game.call("ground_height_at", x, z)) + 0.1, z)

func _dispose_game(game: Node3D) -> void:
    if game == null or not is_instance_valid(game):
        return
    for audio_value in game.find_children("*", "AudioStreamPlayer3D", true, false):
        var audio_player := audio_value as AudioStreamPlayer3D
        if audio_player != null:
            audio_player.stop()
            audio_player.queue_free()
    game.queue_free()
    for _frame_index in range(90):
        await process_frame

func _cleanup_test_files() -> void:
    for suffix in ["", ".tmp", ".bak"]:
        var absolute_path := ProjectSettings.globalize_path(TEST_SAVE_PATH + suffix)
        if FileAccess.file_exists(absolute_path):
            DirAccess.remove_absolute(absolute_path)
