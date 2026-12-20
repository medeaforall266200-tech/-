extends SceneTree

const FACTORY = preload("res://scripts/art/egypt_art_factory.gd")
const FONT_BOLD = preload("res://assets/ui/NotoNaskhArabic-Bold.ttf")
const OBSIDIAN: StandardMaterial3D = preload("res://assets/egypt_art/materials/obsidian.tres")
const COPPER: StandardMaterial3D = preload("res://assets/egypt_art/materials/sun_copper.tres")
const OUTPUT_PATH := "res://screenshots/character_model_audit_1600x900.png"

func _initialize() -> void:
    root.borderless = true
    root.size = Vector2i(1600, 900)
    DisplayServer.window_set_size(Vector2i(1600, 900))
    call_deferred("_capture")

func _capture() -> void:
    var stage := Node3D.new()
    stage.name = "CharacterModelAuditPreview"
    root.add_child(stage)
    _build_environment(stage)
    _build_floor(stage)
    await _add_character(stage, FACTORY.build_kain(), -4.6, "كاين", "قاعدة بشرية مهيكلة")
    await _add_character(stage, FACTORY.build_enemy({"id": "sen_amon", "art_profile": "sun_throne_usurper"}), -1.55, "سن-آمون", "فرعون Mint ثابت")
    await _add_character(stage, FACTORY.build_enemy({"id": "ka_double", "art_profile": "shadow_double"}), 1.55, "القرين", "محارب أنوبيس Mint ثابت")
    await _add_character(stage, FACTORY.build_enemy({"id": "nile_bride", "art_profile": "nile_bride"}), 4.6, "عروس النيل", "ملكة Mint ثابتة + حجاب محلي")
    _build_camera(stage)
    _build_hud()
    await process_frame
    await process_frame
    await create_timer(0.75).timeout
    var viewport_texture := root.get_texture()
    if viewport_texture == null:
        push_error("No viewport texture available for the model audit preview")
        quit(1)
        return
    var image := viewport_texture.get_image()
    if image == null:
        push_error("The model audit preview produced no image")
        quit(1)
        return
    image.convert(Image.FORMAT_RGBA8)
    image.resize(1600, 900, Image.INTERPOLATE_LANCZOS)
    var error := image.save_png(OUTPUT_PATH)
    if error != OK:
        push_error("Could not save character model audit preview: %s" % error_string(error))
        quit(1)
        return
    print("CHARACTER_MODEL_AUDIT_SCREENSHOT=%s size=%s" % [OUTPUT_PATH, image.get_size()])
    stage.queue_free()
    await process_frame
    quit(0)

func _build_environment(parent: Node3D) -> void:
    var world := WorldEnvironment.new()
    world.name = "AshSlateAuditEnvironment"
    var environment := Environment.new()
    environment.background_mode = Environment.BG_COLOR
    environment.background_color = Color("#101218")
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = Color("#8a7f88")
    environment.ambient_light_energy = 0.42
    environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    environment.fog_enabled = true
    environment.fog_mode = Environment.FOG_MODE_DEPTH
    environment.fog_light_color = Color("#21191f")
    environment.fog_density = 0.004
    environment.fog_depth_begin = 16.0
    environment.fog_depth_end = 42.0
    world.environment = environment
    parent.add_child(world)

    var key := DirectionalLight3D.new()
    key.name = "WarmCopperKey"
    key.rotation_degrees = Vector3(-34.0, -25.0, 0.0)
    key.light_color = Color("#e7a16e")
    key.light_energy = 1.25
    key.shadow_enabled = true
    parent.add_child(key)
    var fill := DirectionalLight3D.new()
    fill.name = "CoolLapisFill"
    fill.rotation_degrees = Vector3(-18.0, 145.0, 0.0)
    fill.light_color = Color("#8a9dbd")
    fill.light_energy = 0.38
    parent.add_child(fill)

func _build_floor(parent: Node3D) -> void:
    var floor := MeshInstance3D.new()
    floor.name = "ObsidianRolePlinth"
    var plane := PlaneMesh.new()
    plane.size = Vector2(14.0, 8.0)
    floor.mesh = plane
    floor.position = Vector3(0.0, -0.06, 0.0)
    floor.material_override = OBSIDIAN
    parent.add_child(floor)
    for x in [-6.4, -3.2, 0.0, 3.2, 6.4]:
        var marker := MeshInstance3D.new()
        var line := BoxMesh.new()
        line.size = Vector3(0.025, 0.018, 6.5)
        marker.mesh = line
        marker.position = Vector3(x, -0.025, 0.0)
        marker.material_override = COPPER
        parent.add_child(marker)

func _add_character(parent: Node3D, character: Node3D, x: float, title: String, subtitle: String) -> void:
    character.position = Vector3(x, 0.0, 0.0)
    character.scale = Vector3.ONE
    character.rotation.y = -0.06
    parent.add_child(character)
    await process_frame
    var bounds := _local_visual_bounds(character)
    var scale_factor := 1.0
    if bounds.size.y > 0.01:
        scale_factor = 2.2 / bounds.size.y
        character.scale = Vector3.ONE * scale_factor
        character.position.y = -bounds.position.y * scale_factor
    var nameplate := Label3D.new()
    nameplate.name = "AuditRoleNameplate"
    nameplate.text = title
    nameplate.font = FONT_BOLD
    nameplate.font_size = 36
    nameplate.pixel_size = 0.008
    nameplate.outline_size = 7
    nameplate.outline_modulate = Color(0.015, 0.018, 0.025, 0.95)
    nameplate.modulate = Color("#f0bd84")
    nameplate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    nameplate.no_depth_test = true
    nameplate.position = Vector3(0.0, (3.2 - character.position.y) / scale_factor, 0.0)
    character.add_child(nameplate)
    var stateplate := Label3D.new()
    stateplate.name = "AuditRoleStateplate"
    stateplate.text = subtitle
    stateplate.font = FONT_BOLD
    stateplate.font_size = 17
    stateplate.pixel_size = 0.008
    stateplate.outline_size = 5
    stateplate.outline_modulate = Color(0.015, 0.018, 0.025, 0.95)
    stateplate.modulate = Color("#d6d0c8")
    stateplate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    stateplate.no_depth_test = true
    stateplate.position = Vector3(0.0, (2.93 - character.position.y) / scale_factor, 0.0)
    character.add_child(stateplate)

func _local_visual_bounds(character: Node3D) -> AABB:
    var bounds := AABB()
    var initialized := false
    var root_inverse := character.global_transform.affine_inverse()
    for mesh_value in character.find_children("*", "MeshInstance3D", true, false):
        var mesh_instance := mesh_value as MeshInstance3D
        if mesh_instance == null or mesh_instance.mesh == null:
            continue
        var local_aabb := mesh_instance.get_aabb()
        var to_character := root_inverse * mesh_instance.global_transform
        for x_value in [local_aabb.position.x, local_aabb.end.x]:
            for y_value in [local_aabb.position.y, local_aabb.end.y]:
                for z_value in [local_aabb.position.z, local_aabb.end.z]:
                    var point := to_character * Vector3(float(x_value), float(y_value), float(z_value))
                    if not initialized:
                        bounds = AABB(point, Vector3.ZERO)
                        initialized = true
                    else:
                        bounds = bounds.expand(point)
    return bounds

func _build_camera(parent: Node3D) -> void:
    var camera := Camera3D.new()
    camera.name = "AuditOrthographicCamera"
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.size = 7.5
    camera.position = Vector3(0.0, 5.5, 17.0)
    camera.current = true
    parent.add_child(camera)
    camera.look_at(Vector3(0.0, 1.28, 0.0), Vector3.UP)

func _build_hud() -> void:
    var layer := CanvasLayer.new()
    layer.name = "CharacterAuditOverlay"
    root.add_child(layer)
    var title := Label.new()
    title.position = Vector2(300.0, 18.0)
    title.size = Vector2(1000.0, 52.0)
    title.text = "SHATTERED DUAT  •  تدقيق نماذج الشخصيات"
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    title.add_theme_font_override("font", FONT_BOLD)
    title.add_theme_font_size_override("font_size", 30)
    title.add_theme_color_override("font_color", Color("#f2e6d7"))
    title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
    title.add_theme_constant_override("shadow_offset_x", 2)
    title.add_theme_constant_override("shadow_offset_y", 2)
    layer.add_child(title)
    var footer := Label.new()
    footer.position = Vector2(200.0, 844.0)
    footer.size = Vector2(1200.0, 36.0)
    footer.text = "مقياس العرض موحّد للمقارنة فقط — لم يُعتمد بديل لم يجتز فحص الملف والترخيص وGodot 4.7.2"
    footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    footer.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    footer.add_theme_font_override("font", FONT_BOLD)
    footer.add_theme_font_size_override("font_size", 20)
    footer.add_theme_color_override("font_color", Color("#d9a574"))
    footer.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
    footer.add_theme_constant_override("shadow_offset_x", 2)
    footer.add_theme_constant_override("shadow_offset_y", 2)
    layer.add_child(footer)
