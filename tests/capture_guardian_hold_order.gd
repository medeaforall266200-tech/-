extends SceneTree

const OUTPUT_PATH := "res://screenshots/guardian_hold_order_gameplay.png"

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
    var companions: Array = game.get("companions")
    var enemies: Array = game.get("enemies")
    var camera := game.get("camera") as Camera3D
    if player == null or companions.size() < 2 or camera == null:
        push_error("Gameplay scene must provide the player, two guardians, and a camera")
        quit(1)
        return

    player.set_physics_process(false)
    for enemy_value in enemies:
        var enemy := enemy_value as CharacterBody3D
        if enemy != null:
            enemy.set_physics_process(false)
            enemy.global_position = _ground_position(game, 42.0, 48.0)
    for companion_value in companions:
        var guardian := companion_value as CharacterBody3D
        if guardian != null:
            guardian.set_physics_process(false)

    player.global_position = _ground_position(game, 0.0, 34.0)
    var anchor_positions: Array[Vector2] = [Vector2(-3.0, 31.0), Vector2(3.0, 31.0)]
    for index in range(mini(companions.size(), anchor_positions.size())):
        var guardian := companions[index] as CharacterBody3D
        if guardian == null:
            continue
        var anchor: Vector2 = anchor_positions[index]
        guardian.global_position = _ground_position(game, anchor.x, anchor.y)
        guardian.velocity = Vector3.ZERO

    game.set_process(false)
    game.call("start_game")
    game.call("cycle_squad_order")
    for companion_value in companions:
        var guardian := companion_value as CharacterBody3D
        if guardian != null:
            guardian.set_physics_process(true)
    for frame_index in range(3):
        await physics_frame
    for index in range(mini(companions.size(), anchor_positions.size())):
        var guardian := companions[index] as CharacterBody3D
        if guardian == null:
            continue
        guardian.set_physics_process(false)
        if index == 0:
            guardian.global_position = _ground_position(game, anchor_positions[index].x + 1.25, anchor_positions[index].y)
    camera.global_position = player.global_position + Vector3(0.0, 7.3, 9.4)
    camera.look_at(player.global_position + Vector3(0.0, 1.2, -1.0), Vector3.UP)
    camera.current = true

    var hud := game.get("hud") as CanvasLayer
    if hud != null:
        hud.call("_process", 0.0)
        hud.set("toast_time", 0.0)
        var toast := hud.get("toast_panel") as Control
        if toast != null:
            toast.visible = false

    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var viewport_texture := root.get_texture()
    if viewport_texture == null:
        push_error("No rendered viewport texture is available; use a desktop graphics driver")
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
        push_error("Could not save guardian hold-order screenshot: %s" % error_string(error))
        quit(1)
        return
    print("GUARDIAN_HOLD_ORDER_SCREENSHOT=%s size=%s order=%s" % [OUTPUT_PATH, image.get_size(), game.get_squad_order_label()])
    game.queue_free()
    await process_frame
    quit(0)

func _ground_position(game: Node3D, x: float, z: float) -> Vector3:
    return Vector3(x, float(game.call("ground_height_at", x, z)) + 0.1, z)
