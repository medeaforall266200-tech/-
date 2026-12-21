extends Node3D

const MODELS := [
    {"file": "model_a_figure_1_rigged.glb", "title": "A-1 • صدى الرماد", "height": 0.590159},
    {"file": "model_a_figure_2_rigged.glb", "title": "A-2 • مقنّع", "height": 0.585195},
    {"file": "model_a_figure_3_rigged.glb", "title": "A-3 • حامل النصل", "height": 0.588724},
    {"file": "model_b_guard_1_rigged.glb", "title": "B-1 • حارس الختم", "height": 0.573398},
    {"file": "model_b_guard_2_rigged.glb", "title": "B-2 • حارس الختم", "height": 0.572941},
    {"file": "model_b_guard_3_rigged.glb", "title": "B-3 • حارس الختم", "height": 0.579174},
]
const GROUP_POSITIONS := [
    Vector2(-4.0, -2.0), Vector2(0.0, -2.0), Vector2(4.0, -2.0),
    Vector2(-4.0, 2.0), Vector2(0.0, 2.0), Vector2(4.0, 2.0),
]
const CLIPS := ["Walk", "Run"]

func _ready() -> void:
    name = "UserGLBWalkRunReview"
    _build_lighting()
    _build_stage()
    _add_headers()
    _add_figures()
    _add_camera()
    if OS.get_environment("CAPTURE_USER_GLB_COMPARE") == "1":
        await get_tree().create_timer(0.18).timeout
        await RenderingServer.frame_post_draw
        var image := get_viewport().get_texture().get_image()
        image.save_png("res://screenshots/user_glb_walk_run_project_scene.png")
        print("USER_GLB_COMPARISON_SCREENSHOT=res://screenshots/user_glb_walk_run_project_scene.png")
        get_tree().quit()

func _build_lighting() -> void:
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color("#121620")
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color("#998f8c")
    env.ambient_light_energy = 0.78
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    var world := WorldEnvironment.new()
    world.environment = env
    add_child(world)

    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-36.0, -24.0, 0.0)
    sun.light_color = Color("#f4d1ad")
    sun.light_energy = 1.25
    add_child(sun)

    var rim := OmniLight3D.new()
    rim.position = Vector3(0.0, 3.7, -2.7)
    rim.light_color = Color("#ce7356")
    rim.light_energy = 4.0
    rim.omni_range = 12.0
    add_child(rim)

func _build_stage() -> void:
    var floor := MeshInstance3D.new()
    var plane := PlaneMesh.new()
    plane.size = Vector2(10.2, 7.4)
    floor.mesh = plane
    floor.position = Vector3(0.0, -0.09, 0.0)
    var material := StandardMaterial3D.new()
    material.albedo_color = Color("#262832")
    material.roughness = 0.94
    floor.material_override = material
    add_child(floor)

func _add_headers() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)

    var title := Label.new()
    title.text = "SHATTERED DUAT  •  USER-OWNED GLB  •  WALK / RUN REVIEW"
    title.position = Vector2(22.0, 14.0)
    title.add_theme_font_size_override("font_size", 23)
    title.add_theme_color_override("font_color", Color("#f3e3d0"))
    layer.add_child(title)

    var note := Label.new()
    note.text = "Role-timed Walk + Run at unchanged game speeds  •  approximate local rigs/clips  •  NOT FINAL ANIMATION"
    note.position = Vector2(22.0, 51.0)
    note.add_theme_font_size_override("font_size", 15)
    note.add_theme_color_override("font_color", Color("#e3b17d"))
    layer.add_child(note)

func _add_figures() -> void:
    var asset_dir := "res://assets/egypt_art/user_uploads/"
    for index in range(MODELS.size()):
        var record: Dictionary = MODELS[index]
        var center: Vector2 = GROUP_POSITIONS[index]
        _add_world_label(Vector3(center.x, 2.05, center.y), String(record["title"]), Color("#f3dfc7"), 23)

        for pose_index in range(CLIPS.size()):
            var clip_name: String = CLIPS[pose_index]
            var x_offset := -0.68 if pose_index == 0 else 0.68
            var x := center.x + x_offset
            _add_pedestal(x, center.y)

            var path := asset_dir + String(record["file"])
            var packed := ResourceLoader.load(path) as PackedScene
            if packed == null:
                push_error("User GLB failed to load: " + path)
                continue

            var model := packed.instantiate() as Node3D
            var base_name := String(record["file"]).get_basename()
            model.name = "%s_%s" % [base_name, clip_name]
            model.position = Vector3(x, 0.08, center.y)
            model.scale = Vector3.ONE * (1.72 / float(record["height"]))
            add_child(model)

            var players := model.find_children("*", "AnimationPlayer", true, false)
            if players.is_empty():
                push_error("Expected locally rigged model has no AnimationPlayer: " + path)
            else:
                var player := players[0] as AnimationPlayer
                if player.has_animation(clip_name):
                    player.play(clip_name)
                else:
                    push_error("Missing provisional clip %s: %s" % [clip_name, path])

            var clip_label := String(clip_name).to_upper()
            _add_world_label(Vector3(x, 0.14, center.y + 0.72), clip_label, Color("#edc18f"), 18)

func _add_pedestal(x: float, z: float) -> void:
    var pedestal := CylinderMesh.new()
    pedestal.top_radius = 0.55
    pedestal.bottom_radius = 0.62
    pedestal.height = 0.13
    var plinth := MeshInstance3D.new()
    plinth.mesh = pedestal
    plinth.position = Vector3(x, -0.01, z)
    var plinth_material := StandardMaterial3D.new()
    plinth_material.albedo_color = Color("#343039")
    plinth_material.roughness = 0.86
    plinth.material_override = plinth_material
    add_child(plinth)

    var torus := TorusMesh.new()
    torus.inner_radius = 0.47
    torus.outer_radius = 0.50
    var ring := MeshInstance3D.new()
    ring.mesh = torus
    ring.position = Vector3(x, 0.07, z)
    ring.rotation.x = PI * 0.5
    var ring_material := StandardMaterial3D.new()
    ring_material.albedo_color = Color("#b2654c")
    ring_material.emission_enabled = true
    ring_material.emission = Color("#5e2527")
    ring_material.emission_energy_multiplier = 0.35
    ring.material_override = ring_material
    add_child(ring)

func _add_world_label(position: Vector3, text_value: String, tint: Color, size: int) -> void:
    var label := Label3D.new()
    label.text = text_value
    label.font_size = size
    label.pixel_size = 0.006
    label.outline_size = 5
    label.outline_modulate = Color("#080a10")
    label.modulate = tint
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.no_depth_test = true
    label.position = position
    add_child(label)

func _add_camera() -> void:
    var camera := Camera3D.new()
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.size = 8.2
    camera.position = Vector3(0.0, 9.6, 14.0)
    camera.current = true
    add_child(camera)
    camera.look_at(Vector3(0.0, 0.9, 0.0), Vector3.UP)
