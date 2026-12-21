extends SceneTree

const OUTPUT_PATH := "res://screenshots/user_glb_combat_clips_brightened.png"
const FONT_BOLD := preload("res://assets/ui/NotoNaskhArabic-Bold.ttf")
const MINION_X := [-5.4, -1.8, 1.8, 5.4]
const ALLY_X := [-3.8, 3.8]
const MINION_LABELS := ["Ashbound A-1", "Ashbound B-1", "Ashbound A-2", "Ashbound B-2"]
const ALLY_LABELS := ["حارس سِخت B-3", "حارس سِخت A-3"]
const MINION_CLIPS := ["Local_Approx_Attack_Slash", "Local_Approx_Guard", "Local_Approx_Hit_Recoil", "Local_Approx_Fall"]
const ALLY_CLIPS := ["Local_Approx_Attack_Slash", "Local_Approx_Guard"]
const ACTION_LABELS := ["هجوم", "صدّ", "ارتداد", "سقوط"]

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

    var enemies: Array = game.get("enemies")
    var companions: Array = game.get("companions")
    if enemies.size() < 5 or companions.size() != 2:
        push_error("Gameplay scene does not contain its four minions, boss, and two guardians")
        quit(1)
        return

    for index in range(4):
        var enemy := enemies[index] as CharacterBody3D
        _place_actor(game, enemy, Vector3(MINION_X[index], 0.0, -28.0), MINION_LABELS[index], MINION_CLIPS[index], ACTION_LABELS[index])
    for index in range(2):
        var ally := companions[index] as CharacterBody3D
        _place_actor(game, ally, Vector3(ALLY_X[index], 0.0, -31.0), ALLY_LABELS[index], ALLY_CLIPS[index], ACTION_LABELS[index])

    var player := game.get("player") as CharacterBody3D
    if player != null:
        player.set_physics_process(false)
    for entity_value in enemies:
        var entity := entity_value as CharacterBody3D
        if entity != null:
            entity.set_physics_process(false)
    for entity_value in companions:
        var entity := entity_value as CharacterBody3D
        if entity != null:
            entity.set_physics_process(false)
    game.set_process(false)

    var camera := game.get("camera") as Camera3D
    if camera != null:
        camera.projection = Camera3D.PROJECTION_ORTHOGONAL
        camera.size = 9.6
        camera.far = 240.0
        camera.global_position = Vector3(0.0, 11.0, -10.0)
        camera.look_at(Vector3(0.0, 2.4, -30.0), Vector3.UP)
        camera.current = true
    var capture_fill := DirectionalLight3D.new()
    capture_fill.name = "CaptureOnlyCharacterFill"
    capture_fill.light_color = Color("#e8d7c1")
    capture_fill.light_energy = 1.1
    capture_fill.shadow_enabled = false
    capture_fill.rotation_degrees = Vector3(-38.0, 0.0, 0.0)
    game.add_child(capture_fill)

    game.call("start_game")
    var hud := game.get("hud") as CanvasLayer
    if hud != null:
        hud.set("toast_time", 0.0)
        var toast := hud.get("toast_panel") as Control
        if toast != null:
            toast.visible = false

    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var viewport_texture := root.get_texture()
    if viewport_texture == null:
        push_error("No rendered viewport texture is available; run this capture with an X11 display driver")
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
        push_error("Could not save in-game variant screenshot: %s" % error_string(error))
        quit(1)
        return
    print("USER_GLB_GAMEPLAY_SCREENSHOT=%s size=%s" % [OUTPUT_PATH, image.get_size()])
    game.queue_free()
    await process_frame
    quit(0)

func _place_actor(game: Node3D, actor: CharacterBody3D, target: Vector3, label_text: String, clip_name: String, action_label: String) -> void:
    if actor == null:
        return
    var x := target.x
    var z := target.z
    actor.global_position = Vector3(x, float(game.call("ground_height_at", x, z)) + 0.04, z)
    actor.rotation.y = 0.0
    actor.set_physics_process(false)
    var animation_player := actor.get("animation_player") as AnimationPlayer
    if animation_player != null and animation_player.has_animation(clip_name):
        animation_player.play(clip_name)
        animation_player.seek(animation_player.get_animation(clip_name).length * 0.55, true)
        animation_player.pause()
    else:
        push_error("Capture model is missing expected local clip: " + clip_name)
    _add_capture_label(actor, label_text + " · " + action_label)

func _add_capture_label(actor: CharacterBody3D, label_text: String) -> void:
    var label := Label3D.new()
    label.name = "CaptureOnlyVariantLabel"
    label.text = label_text
    label.font = FONT_BOLD
    label.font_size = 48
    label.pixel_size = 0.006
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.no_depth_test = true
    label.outline_size = 8
    label.modulate = Color("#f1d8aa")
    label.position = Vector3(0.0, 2.14, 0.0)
    actor.add_child(label)
