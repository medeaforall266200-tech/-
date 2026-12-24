extends SceneTree

const OUTPUT_PATH := "res://screenshots/click_to_move_gameplay.png"
const MAIN_SCENE := preload("res://scenes/main.tscn")
const FONT_BOLD := preload("res://assets/ui/NotoNaskhArabic-Bold.ttf")

func _initialize() -> void:
    root.borderless = true
    root.size = Vector2i(1600, 900)
    DisplayServer.window_set_size(Vector2i(1600, 900))
    call_deferred("_capture")

func _capture() -> void:
    var game := MAIN_SCENE.instantiate() as Node3D
    if game == null:
        push_error("Main scene did not instantiate for the click-to-move capture")
        quit(1)
        return
    root.add_child(game)
    await process_frame

    var player := game.get("player") as CharacterBody3D
    var camera := game.get("camera") as Camera3D
    if player == null or camera == null:
        push_error("Gameplay capture requires the player and follow camera")
        quit(1)
        return
    player.set_physics_process(false)
    for actor in game.get("enemies"):
        if is_instance_valid(actor):
            actor.set_physics_process(false)
    for actor in game.get("companions"):
        if is_instance_valid(actor):
            actor.set_physics_process(false)
    game.set_process(false)
    game.call("start_game")

    var target_x := -5.0
    var target_z := 22.5
    var target := Vector3(target_x, float(game.call("ground_height_at", target_x, target_z)), target_z)
    player.call("set_click_move_destination", target)
    var marker := game.get_node_or_null("ClickMoveDestinationMarker") as Node3D
    if marker == null or not marker.visible:
        push_error("Click-move ring did not become visible in the capture")
        quit(1)
        return
    var callout := Label3D.new()
    callout.name = "CaptureOnlyMoveClickLabel"
    callout.text = "زر الفأرة الأيمن · نقطة الحركة"
    callout.font = FONT_BOLD
    callout.font_size = 48
    callout.pixel_size = 0.006
    callout.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    callout.no_depth_test = true
    callout.outline_size = 8
    callout.modulate = Color("#f1d8aa")
    callout.position = Vector3(0.0, 0.72, 0.0)
    marker.add_child(callout)

    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.size = 16.0
    camera.far = 240.0
    camera.global_position = Vector3(-2.5, 12.5, 35.0)
    camera.look_at(Vector3(-2.5, 1.0, 24.5), Vector3.UP)
    camera.current = true
    var hud := game.get("hud") as CanvasLayer
    if hud != null:
        hud.set("toast_time", 0.0)
        var toast := hud.get("toast_panel") as Control
        if toast != null:
            toast.visible = false
        hud.call("_toggle_keybind_strip")

    var capture_fill := DirectionalLight3D.new()
    capture_fill.name = "CaptureOnlyGameplayFill"
    capture_fill.light_color = Color("#e8d7c1")
    capture_fill.light_energy = 0.9
    capture_fill.shadow_enabled = false
    capture_fill.rotation_degrees = Vector3(-38.0, 0.0, 0.0)
    game.add_child(capture_fill)

    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var viewport_texture := root.get_texture()
    if viewport_texture == null:
        push_error("No rendered viewport texture is available; this capture requires a display rendering driver")
        quit(1)
        return
    var image := viewport_texture.get_image()
    if image == null or image.is_empty():
        push_error("The game viewport did not provide a rendered image")
        quit(1)
        return
    image.convert(Image.FORMAT_RGBA8)
    var error := image.save_png(OUTPUT_PATH)
    if error != OK:
        push_error("Could not save click-to-move screenshot: %s" % error_string(error))
        quit(1)
        return
    print("CLICK_TO_MOVE_SCREENSHOT=%s size=%s" % [OUTPUT_PATH, image.get_size()])
    game.queue_free()
    await process_frame
    quit(0)
