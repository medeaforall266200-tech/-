extends Node3D

const FACTORY = preload("res://scripts/art/egypt_art_factory.gd")
const FONT_REGULAR = preload("res://assets/ui/NotoNaskhArabic-Regular.ttf")
const FONT_BOLD = preload("res://assets/ui/NotoNaskhArabic-Bold.ttf")
const OBSIDIAN: StandardMaterial3D = preload("res://assets/egypt_art/materials/obsidian.tres")
const COPPER: StandardMaterial3D = preload("res://assets/egypt_art/materials/sun_copper.tres")
const SHARD: StandardMaterial3D = preload("res://assets/egypt_art/materials/sun_shard.tres")
const LINEN: StandardMaterial3D = preload("res://assets/egypt_art/materials/linen.tres")
const LAPIS: StandardMaterial3D = preload("res://assets/egypt_art/materials/lapis.tres")
const SLATE_FLOOR_PBR: StandardMaterial3D = preload("res://assets/egypt_art/materials/slate_floor_pbr.tres")
const ROCK063_PBR: StandardMaterial3D = preload("res://assets/egypt_art/materials/rock063_pbr.tres")

var stage_root: Node3D
var showcase_camera: Camera3D
var npc_records: Array = []
var enemy_records: Array = []
var preview_swing: AudioStreamPlayer
var preview_magic: AudioStreamPlayer

func _ready() -> void:
    name = "SHATTERED_DUAT_Art_Showcase_v0_4"
    _load_catalogs()
    _build_environment()
    _build_stage()
    _build_sekht_gate()
    _populate_gallery()
    _build_pvfx_preview()
    _build_kenney_vfx_preview()
    _build_camera()
    _build_overlay()
    _build_audio_preview()

func _load_catalogs() -> void:
    var npc_data := _read_json("res://data/lore_npcs.json")
    var enemy_data := _read_json("res://data/enemy_roster.json")
    npc_records = npc_data.get("npcs", [])
    enemy_records = enemy_data.get("enemies", [])

func _read_json(path: String) -> Dictionary:
    if not FileAccess.file_exists(path):
        push_warning("Showcase data file is missing: " + path)
        return {}
    var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
    return parsed if parsed is Dictionary else {}

func _build_environment() -> void:
    var world_env := WorldEnvironment.new()
    world_env.name = "ShamsAlRamadEnvironment"
    var environment := Environment.new()
    environment.background_mode = Environment.BG_SKY
    var sky := Sky.new()
    var sky_material := ProceduralSkyMaterial.new()
    sky_material.sky_top_color = Color("#090d16")
    sky_material.sky_horizon_color = Color("#20171d")
    sky_material.ground_bottom_color = Color("#111216")
    sky_material.ground_horizon_color = Color("#272124")
    sky_material.sun_angle_max = 24.0
    sky.sky_material = sky_material
    environment.sky = sky
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = Color("#635d69")
    environment.ambient_light_energy = 0.36
    environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    environment.fog_enabled = true
    environment.fog_mode = Environment.FOG_MODE_DEPTH
    environment.fog_light_color = Color("#21191f")
    environment.fog_density = 0.006
    environment.fog_depth_begin = 18.0
    environment.fog_depth_end = 88.0
    environment.fog_depth_curve = 1.2
    environment.glow_enabled = true
    environment.glow_intensity = 0.28
    world_env.environment = environment
    add_child(world_env)

    var key_light := DirectionalLight3D.new()
    key_light.name = "SunAshRim"
    key_light.rotation_degrees = Vector3(-38.0, -28.0, 0.0)
    key_light.light_color = Color("#e6a277")
    key_light.light_energy = 0.9
    key_light.shadow_enabled = true
    key_light.directional_shadow_max_distance = 48.0
    add_child(key_light)
    var fill := DirectionalLight3D.new()
    fill.name = "LapisFill"
    fill.rotation_degrees = Vector3(26.0, 143.0, 0.0)
    fill.light_color = Color("#869abd")
    fill.light_energy = 0.22
    add_child(fill)

func _build_stage() -> void:
    stage_root = Node3D.new()
    stage_root.name = "SekhtArtStage"
    add_child(stage_root)
    var foundation := BoxMesh.new()
    foundation.size = Vector3(29.0, 0.42, 18.0)
    _mesh(stage_root, "ObsidianShowcaseFoundation", foundation, Vector3(0.0, -0.27, -0.7), OBSIDIAN)
    var tile_materials: Array[Material] = [SLATE_FLOOR_PBR, _material(Color("#181a21"), 0.92), _material(Color("#252125"), 0.85, Color("#301518"), 0.04)]
    for z_index in range(9):
        for x_index in range(15):
            var tile := BoxMesh.new()
            tile.size = Vector3(1.88, 0.05, 1.88)
            var x := -13.2 + float(x_index) * 1.88
            var z := -8.25 + float(z_index) * 1.88
            var tile_index := (x_index * 7 + z_index * 3) % tile_materials.size()
            _mesh(stage_root, "CrackedSekhtFloorTile", tile, Vector3(x, -0.035, z), tile_materials[tile_index])
    var seam_mat := _material(Color("#7f3738"), 0.38, Color("#bd4a43"), 0.62)
    for crack_index in range(18):
        var crack := BoxMesh.new()
        crack.size = Vector3(0.045, 0.018, 1.1 + float(crack_index % 4) * 0.35)
        var x := -12.0 + float((crack_index * 13) % 24)
        var z := -7.0 + float((crack_index * 5) % 13)
        var node := _mesh(stage_root, "SunSealFloorFracture", crack, Vector3(x, 0.002, z), seam_mat)
        node.rotation.y = float(crack_index % 5) * 0.18 - 0.36

    for side in [-1.0, 1.0]:
        var border := BoxMesh.new()
        border.size = Vector3(0.11, 0.08, 14.0)
        _mesh(stage_root, "CopperFloorInlay", border, Vector3(side * 13.8, 0.03, -0.7), COPPER)

func _build_sekht_gate() -> void:
    var gate := Node3D.new()
    gate.name = "BrokenSekhtGate"
    stage_root.add_child(gate)
    _add_environment_model(gate, "res://assets/models/ruins/ruin_arch_01.glb", "Imported_RuinArch_CC0", Vector3(0.0, 0.0, -7.3), 0.82, 0.0)
    _add_environment_model(stage_root, "res://assets/models/ruins/temple_ruin_01.glb", "Imported_TempleBackdrop_CC0", Vector3(0.0, 0.0, -15.4), 0.44, 0.0)
    _add_environment_model(stage_root, "res://assets/models/ruins/ruin_wall_segment_01.glb", "Imported_WestWall_CC0", Vector3(-11.3, 0.0, -6.2), 0.32, -0.08)
    _add_environment_model(stage_root, "res://assets/models/ruins/ruin_wall_segment_01.glb", "Imported_EastWall_CC0", Vector3(11.3, 0.0, -6.2), 0.32, PI + 0.08)
    for side in [-1.0, 1.0]:
        var pillar := FACTORY.build_gate_prop()
        pillar.position = Vector3(side * 5.9, 0.0, -6.2)
        pillar.rotation.y = side * 0.045
        gate.add_child(pillar)
        var lamp := OmniLight3D.new()
        lamp.position = Vector3(side * 5.9, 5.4, -5.7)
        lamp.light_color = Color("#f07756") if side < 0.0 else Color("#d79a57")
        lamp.light_energy = 2.0
        lamp.omni_range = 15.0
        lamp.shadow_enabled = false
        gate.add_child(lamp)
        var ember := SphereMesh.new()
        ember.radius = 0.2
        ember.height = 0.38
        var ember_mat := _material(Color("#ff9a60"), 0.22, Color("#fb4b3d"), 1.7)
        _mesh(gate, "PylonSunEmber", ember, Vector3(side * 5.9, 5.4, -5.7), ember_mat)

    var lintel_left := BoxMesh.new()
    lintel_left.size = Vector3(5.7, 0.78, 1.1)
    _mesh(gate, "BrokenGateLintel_Left", lintel_left, Vector3(-2.75, 5.75, -6.15), OBSIDIAN)
    var lintel_trim_left := BoxMesh.new()
    lintel_trim_left.size = Vector3(4.8, 0.075, 0.055)
    _mesh(gate, "CopperLintelInlay_Left", lintel_trim_left, Vector3(-2.75, 5.47, -5.58), COPPER)
    var lintel_right := BoxMesh.new()
    lintel_right.size = Vector3(4.1, 0.72, 1.0)
    var right_lintel_node := _mesh(gate, "BrokenGateLintel_Right", lintel_right, Vector3(3.55, 5.92, -6.15), OBSIDIAN)
    right_lintel_node.rotation.z = -0.08
    var lintel_trim_right := BoxMesh.new()
    lintel_trim_right.size = Vector3(3.35, 0.07, 0.055)
    var trim_right_node := _mesh(gate, "CopperLintelInlay_Right", lintel_trim_right, Vector3(3.45, 5.66, -5.62), COPPER)
    trim_right_node.rotation.z = -0.08

    var solar_ring := TorusMesh.new()
    solar_ring.inner_radius = 2.18
    solar_ring.outer_radius = 2.37
    solar_ring.rings = 64
    solar_ring.ring_segments = 10
    var ring_node := _mesh(gate, "BrokenSunSealHalo", solar_ring, Vector3(0.0, 4.25, -7.0), _material(Color("#a9473c"), 0.26, Color("#f05b45"), 1.1))
    ring_node.scale = Vector3(1.0, 1.0, 1.0)
    var inner_sun := PrismMesh.new()
    inner_sun.size = Vector3(0.74, 1.35, 0.28)
    _mesh(gate, "SunShardObelisk", inner_sun, Vector3(0.0, 4.25, -6.9), SHARD)
    for index in range(9):
        var glyph := BoxMesh.new()
        glyph.size = Vector3(0.08, 0.52 + float(index % 3) * 0.15, 0.055)
        var x := -3.9 + float(index) * 0.97
        var glyph_node := _mesh(gate, "CarvedSealGlyph", glyph, Vector3(x, 2.65 + float(index % 2) * 0.12, -5.52), SHARD)
        glyph_node.rotation.z = -0.2 if index % 2 == 0 else 0.16

    var rubble_material: Array[Material] = [OBSIDIAN, _material(Color("#3c3336"), 0.88), _material(Color("#51413b"), 0.72, Color("#5a242a"), 0.15)]
    for index in range(28):
        var chunk := PrismMesh.new()
        chunk.size = Vector3(0.35 + float(index % 4) * 0.12, 0.25 + float(index % 3) * 0.15, 0.45 + float(index % 5) * 0.11)
        var x := -7.3 + float((index * 11) % 15)
        var z := -6.8 + float((index * 7) % 5) * 0.38
        var piece := _mesh(gate, "FallenGateRubble", chunk, Vector3(x, 0.12, z), rubble_material[index % rubble_material.size()])
        piece.rotation.y = float(index) * 0.47

func _populate_gallery() -> void:
    var npc_spacing := 2.05
    var npc_start_x := -0.5 * float(npc_records.size() - 1) * npc_spacing
    for index in range(npc_records.size()):
        var profile: Dictionary = npc_records[index]
        var npc := FACTORY.build_npc(profile)
        var npc_x := npc_start_x + float(index) * npc_spacing
        if str(profile.get("id", "")) == "broken_sphinx":
            npc_x += 0.65
        npc.position = Vector3(npc_x, 0.0, 0.3)
        npc.scale = Vector3.ONE * (0.8 if str(profile.get("role", "")) == "combat_tutor" else 0.92)
        npc.rotation.y = -0.08
        stage_root.add_child(npc)
        _add_nameplate(npc, str(profile.get("name_ar", profile.get("name_en", "NPC"))), Color("#e7cb9c"))

    var kain := FACTORY.build_kain()
    kain.name = "KainHeroShowcase_DecoupledVisualRoot"
    kain.position = Vector3(0.0, 0.0, 4.2)
    kain.scale = Vector3.ONE * 1.2
    stage_root.add_child(kain)
    _add_nameplate(kain, "كاين  •  نصل البوابتين", Color("#ffbd83"), 2.52)
    _add_cethiel_slash_preview(kain)

    var visible_enemy_count := 0
    for profile_value in enemy_records:
        var profile: Dictionary = profile_value
        var art_profile := str(profile.get("art_profile", ""))
        if art_profile == "sun_throne_usurper":
            continue
        var enemy := FACTORY.build_boss(profile) if art_profile == "ash_gate_boss" else FACTORY.build_enemy(profile)
        var enemy_x := -4.8 + float(visible_enemy_count) * 2.4
        enemy.position = Vector3(enemy_x, 0.0, -3.4)
        enemy.scale = Vector3.ONE * (1.25 if art_profile == "ash_gate_boss" else 1.0)
        enemy.rotation.y = 0.06
        stage_root.add_child(enemy)
        _add_nameplate(enemy, str(profile.get("name_ar", profile.get("name_en", "Enemy"))), Color("#e8a69a"), 2.36)
        visible_enemy_count += 1

    var sen_amon_profile := {"id": "sen_amon", "art_profile": "sun_throne_usurper"}
    var usurper := FACTORY.build_enemy(sen_amon_profile)
    usurper.position = Vector3(7.2, 0.0, -4.4)
    usurper.scale = Vector3.ONE * 0.92
    stage_root.add_child(usurper)
    _add_nameplate(usurper, "سن-آمون  •  ظل العرش", Color("#ff866b"), 2.55)

    var sphinx_altar := Node3D.new()
    sphinx_altar.name = "CombatTutorMarker"
    sphinx_altar.position = Vector3(-7.5, 0.0, 0.0)
    stage_root.add_child(sphinx_altar)
    var training_ring := TorusMesh.new()
    training_ring.inner_radius = 0.78
    training_ring.outer_radius = 0.84
    training_ring.rings = 32
    training_ring.ring_segments = 8
    var training_ring_node := _mesh(sphinx_altar, "TrainingSealRing", training_ring, Vector3(0.0, 0.07, 0.0), COPPER)
    training_ring_node.rotation.x = PI * 0.5

func _build_camera() -> void:
    showcase_camera = Camera3D.new()
    showcase_camera.name = "ArtShowcaseIsometricCamera"
    showcase_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    showcase_camera.size = 12.4
    showcase_camera.position = Vector3(0.0, 11.3, 18.0)
    showcase_camera.current = true
    add_child(showcase_camera)
    showcase_camera.look_at(Vector3(0.0, 2.3, -0.8), Vector3.UP)

func _build_overlay() -> void:
    var layer := CanvasLayer.new()
    layer.name = "ArtShowcaseHud"
    add_child(layer)
    var canvas := Control.new()
    canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
    layer.add_child(canvas)

    var title_panel := PanelContainer.new()
    title_panel.position = Vector2(382.0, 20.0)
    title_panel.size = Vector2(836.0, 94.0)
    title_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.025, 0.035, 0.055, 0.87), Color("#b66a4c"), 13))
    canvas.add_child(title_panel)
    var title_stack := VBoxContainer.new()
    title_stack.alignment = BoxContainer.ALIGNMENT_CENTER
    title_stack.add_theme_constant_override("separation", 1)
    title_panel.add_child(title_stack)
    var title := _make_label("SHATTERED DUAT", 34, Color("#f3e6d0"), true)
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title_stack.add_child(title)
    var subtitle := _make_label("شمس الرماد  •  v0.4-egypt-art  •  نماذج CC0 وPBR  •  F6 صوت الضربة / F7 السحر", 17, Color("#d9a574"), false)
    subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title_stack.add_child(subtitle)

    _add_info_panel(canvas, Vector2(24.0, 756.0), Vector2(485.0, 120.0), "NPCs  •  شخصيات المخيم", "مِريت  خرائط/مهام  •  حورس-عـا  تعزيز العتاد\nنِفرت-إم-حت  الجواهر  •  أبو الهول  تدريب\nسِبا  بوابات السفر  •  إيزي-موت  النهايات", Color("#dfc49b"))
    _add_info_panel(canvas, Vector2(534.0, 756.0), Vector2(520.0, 120.0), "كاين  •  البطل", "نصلان خطّافان  •  شظية الشمس في الصدر\nدرع مقسّم وفتحات جواهر  •  وشاح Verlet\nGLB rigged مستقل عن المتحكّم والاصطدام", Color("#f0a875"))
    _add_info_panel(canvas, Vector2(1079.0, 756.0), Vector2(497.0, 120.0), "خصوم سِخت  •  أصداء الفصول", "غول البا  •  حارس الختم المحنّط  •  القرين\nعروس النيل الغارقة  •  كاسر الختم\nسن-آمون  •  زعيم القلب في الفصول اللاحقة", Color("#e79b91"))

func _add_environment_model(parent: Node3D, path: String, node_name: String, position_value: Vector3, uniform_scale: float, yaw: float) -> void:
    if not ResourceLoader.exists(path):
        push_warning("Showcase model is missing: " + path)
        return
    var packed_model := ResourceLoader.load(path) as PackedScene
    if packed_model == null:
        push_warning("Showcase model could not be loaded: " + path)
        return
    var model := packed_model.instantiate() as Node3D
    if model == null:
        push_warning("Showcase model root is not Node3D: " + path)
        return
    model.name = node_name
    model.position = position_value
    model.rotation.y = yaw
    model.scale = Vector3.ONE * uniform_scale
    _apply_ruin_material_tint(model)
    parent.add_child(model)

func _apply_ruin_material_tint(model: Node3D) -> void:
    var shade := Color(0.38, 0.35, 0.38, 1.0)
    for mesh_node in model.find_children("*", "MeshInstance3D", true, false):
        var mesh_instance := mesh_node as MeshInstance3D
        if mesh_instance == null or mesh_instance.mesh == null:
            continue
        for surface_index in range(mesh_instance.mesh.get_surface_count()):
            var source_material := mesh_instance.mesh.surface_get_material(surface_index)
            if source_material is StandardMaterial3D:
                var tinted := (source_material as StandardMaterial3D).duplicate() as StandardMaterial3D
                tinted.albedo_color = tinted.albedo_color * shade
                tinted.roughness = maxf(tinted.roughness, 0.72)
                mesh_instance.set_surface_override_material(surface_index, tinted)
            else:
                mesh_instance.set_surface_override_material(surface_index, OBSIDIAN)

func _add_slash_preview(parent: Node3D, texture_path: String, node_name: String, position_value: Vector3, tint: Color) -> void:
    var slash := Sprite3D.new()
    slash.name = node_name
    slash.texture = ResourceLoader.load(texture_path) as Texture2D
    slash.pixel_size = 0.0026
    slash.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    slash.no_depth_test = true
    slash.modulate = tint
    slash.position = position_value
    parent.add_child(slash)

func _add_cethiel_slash_preview(parent: Node3D) -> void:
    var slash := AnimatedSprite3D.new()
    slash.name = "CethielClassicSlash_CC0_Animated"
    slash.sprite_frames = SpriteFrames.new()
    slash.sprite_frames.add_animation("slash")
    slash.sprite_frames.set_animation_speed("slash", 20.0)
    slash.sprite_frames.set_animation_loop("slash", true)
    for frame_index in range(1, 13):
        var frame_path := "res://assets/egypt_art/vfx/cethiel_classic/frame_%02d.png" % frame_index
        var frame_texture := ResourceLoader.load(frame_path) as Texture2D
        if frame_texture != null:
            slash.sprite_frames.add_frame("slash", frame_texture)
    slash.animation = "slash"
    slash.pixel_size = 0.012
    slash.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    slash.no_depth_test = true
    slash.modulate = Color("#ffbd83")
    slash.position = Vector3(0.95, 1.35, 0.4)
    parent.add_child(slash)
    slash.play()

func _build_pvfx_preview() -> void:
    var display := Node3D.new()
    display.name = "PVFXFoundry_ParryAndTelegraph_Display"
    display.position = Vector3(-7.4, 0.0, 4.6)
    display.scale = Vector3.ONE * 0.72
    stage_root.add_child(display)

    var plinth := CylinderMesh.new()
    plinth.top_radius = 1.35
    plinth.bottom_radius = 1.48
    plinth.height = 0.18
    var plinth_node := _mesh(display, "PVFXShowcaseObsidianPlinth", plinth, Vector3(0.0, 0.09, 0.0), OBSIDIAN)
    plinth_node.rotation.x = 0.0
    var inlay := TorusMesh.new()
    inlay.inner_radius = 1.18
    inlay.outer_radius = 1.24
    inlay.rings = 48
    inlay.ring_segments = 8
    var inlay_node := _mesh(display, "PVFXShowcaseCopperInlay", inlay, Vector3(0.0, 0.19, 0.0), COPPER)
    inlay_node.rotation.x = PI * 0.5

    var telegraph := _make_pvfx_animation("PVFX_AOE_CircleWarn_Amber", "res://assets/egypt_art/vfx/pvfx/telegraph/frames", 19, 65.0, true)
    telegraph.pixel_size = 0.022
    telegraph.position = Vector3(-0.66, 0.24, 0.0)
    telegraph.rotation.x = -PI * 0.5
    telegraph.billboard = BaseMaterial3D.BILLBOARD_DISABLED
    display.add_child(telegraph)
    telegraph.play()

    var parry := _make_pvfx_animation("PVFX_Parry_Lit", "res://assets/egypt_art/vfx/pvfx/parry/frames", 13, 60.0, true)
    parry.pixel_size = 0.031
    parry.position = Vector3(0.63, 1.05, -0.02)
    display.add_child(parry)
    parry.play()

    var caption := Label3D.new()
    caption.name = "PVFXShowcaseCaption"
    caption.text = "PVFX  •  تحذير هجوم / صدّ"
    caption.font = FONT_BOLD
    caption.font_size = 28
    caption.pixel_size = 0.009
    caption.outline_size = 6
    caption.outline_modulate = Color(0.025, 0.025, 0.035, 0.95)
    caption.modulate = Color("#f2c77e")
    caption.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    caption.no_depth_test = true
    caption.position = Vector3(0.0, 1.68, 0.0)
    display.add_child(caption)

func _build_kenney_vfx_preview() -> void:
    var display := Node3D.new()
    display.name = "Kenney_CC0_AshVFX_Display"
    display.position = Vector3(7.25, 0.0, 1.45)
    stage_root.add_child(display)

    var plinth := CylinderMesh.new()
    plinth.top_radius = 1.05
    plinth.bottom_radius = 1.18
    plinth.height = 0.16
    _mesh(display, "KenneyVFX_ObsidianPlinth", plinth, Vector3(0.0, 0.08, 0.0), OBSIDIAN)

    var inlay := TorusMesh.new()
    inlay.inner_radius = 0.88
    inlay.outer_radius = 0.94
    inlay.rings = 40
    inlay.ring_segments = 8
    var inlay_node := _mesh(display, "KenneyVFX_CopperInlay", inlay, Vector3(0.0, 0.17, 0.0), COPPER)
    inlay_node.rotation.x = PI * 0.5

    _add_kenney_particle_system(display, {
        "name": "Kenney_CC0_AshEmbers",
        "texture": "res://assets/egypt_art/vfx/kenney/star_01_alpha.png",
        "tint": Color("#ffc17b"),
        "emission": Color("#ff744b"),
        "emission_energy": 1.0,
        "amount": 18,
        "lifetime": 1.55,
        "preprocess": 1.55,
        "radius": 0.12,
        "speed_min": 0.28,
        "speed_max": 0.82,
        "gravity_y": -0.34,
        "spread": 32.0,
        "scale_min": 0.36,
        "scale_max": 0.68,
        "quad_size": 0.36,
        "alpha_peak": 0.92,
        "material_alpha": 0.92,
    })
    _add_kenney_particle_system(display, {
        "name": "Kenney_CC0_AshSmoke",
        "texture": "res://assets/egypt_art/vfx/kenney/smoke_03_alpha.png",
        "tint": Color("#aaa3a2"),
        "emission": Color.BLACK,
        "emission_energy": 0.0,
        "amount": 9,
        "lifetime": 2.65,
        "preprocess": 2.65,
        "radius": 0.10,
        "speed_min": 0.10,
        "speed_max": 0.28,
        "gravity_y": -0.12,
        "spread": 18.0,
        "scale_min": 0.72,
        "scale_max": 1.35,
        "quad_size": 0.80,
        "alpha_peak": 0.38,
        "material_alpha": 0.84,
    })

    var caption := Label3D.new()
    caption.name = "KenneyVFXShowcaseCaption"
    caption.text = "KENNEY VFX  •  شرر الرماد"
    caption.font = FONT_BOLD
    caption.font_size = 26
    caption.pixel_size = 0.009
    caption.outline_size = 6
    caption.outline_modulate = Color(0.025, 0.025, 0.035, 0.95)
    caption.modulate = Color("#f2c77e")
    caption.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    caption.no_depth_test = true
    caption.position = Vector3(0.0, 2.15, 0.0)
    display.add_child(caption)

func _add_kenney_particle_system(parent: Node3D, config: Dictionary) -> void:
    var particles := GPUParticles3D.new()
    particles.name = String(config["name"])
    particles.amount = int(config["amount"])
    particles.lifetime = float(config["lifetime"])
    particles.preprocess = float(config["preprocess"])
    particles.emitting = true
    particles.visibility_aabb = AABB(Vector3(-1.6, -0.45, -1.6), Vector3(3.2, 4.0, 3.2))
    particles.position = Vector3(0.0, 0.28, 0.0)

    var process := ParticleProcessMaterial.new()
    process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
    process.emission_sphere_radius = float(config["radius"])
    process.direction = Vector3.UP
    process.spread = float(config["spread"])
    process.initial_velocity_min = float(config["speed_min"])
    process.initial_velocity_max = float(config["speed_max"])
    process.gravity = Vector3(0.0, float(config["gravity_y"]), 0.0)
    process.scale_min = float(config["scale_min"])
    process.scale_max = float(config["scale_max"])

    var tint: Color = config["tint"]
    var peak_alpha := float(config["alpha_peak"])
    var fade := Gradient.new()
    fade.add_point(0.0, Color(1.0, 1.0, 1.0, 0.0))
    fade.add_point(0.12, Color(1.0, 1.0, 1.0, peak_alpha))
    fade.add_point(0.78, Color(1.0, 1.0, 1.0, peak_alpha * 0.78))
    fade.add_point(1.0, Color(1.0, 1.0, 1.0, 0.0))
    var fade_texture := GradientTexture1D.new()
    fade_texture.gradient = fade
    process.color_ramp = fade_texture
    particles.process_material = process

    var quad := QuadMesh.new()
    var quad_size := float(config["quad_size"])
    quad.size = Vector2(quad_size, quad_size)
    var material := StandardMaterial3D.new()
    material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
    material.albedo_texture = ResourceLoader.load(String(config["texture"])) as Texture2D
    material.albedo_color = Color(tint.r, tint.g, tint.b, float(config["material_alpha"]))
    var emission_energy := float(config["emission_energy"])
    if emission_energy > 0.0:
        material.emission_enabled = true
        material.emission = config["emission"]
        material.emission_energy_multiplier = emission_energy
    quad.material = material
    particles.draw_pass_1 = quad
    parent.add_child(particles)

func _make_pvfx_animation(node_name: String, frames_dir: String, frame_count: int, frame_ms: float, loop: bool) -> AnimatedSprite3D:
    var sprite := AnimatedSprite3D.new()
    sprite.name = node_name
    sprite.sprite_frames = SpriteFrames.new()
    sprite.sprite_frames.add_animation("effect")
    sprite.sprite_frames.set_animation_speed("effect", 1000.0 / frame_ms)
    sprite.sprite_frames.set_animation_loop("effect", loop)
    for index in range(1, frame_count + 1):
        var frame_path := "%s/frame_%02d.png" % [frames_dir, index]
        var texture := ResourceLoader.load(frame_path) as Texture2D
        if texture != null:
            sprite.sprite_frames.add_frame("effect", texture)
        else:
            push_warning("PVFX showcase frame is missing: " + frame_path)
    sprite.animation = "effect"
    sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    sprite.no_depth_test = true
    return sprite

func _build_audio_preview() -> void:
    preview_swing = AudioStreamPlayer.new()
    preview_swing.name = "PreviewAudio_CombatSwing"
    preview_swing.stream = ResourceLoader.load("res://assets/audio/combat_swing.wav") as AudioStream
    add_child(preview_swing)
    preview_magic = AudioStreamPlayer.new()
    preview_magic.name = "PreviewAudio_DarknessSpell"
    preview_magic.stream = ResourceLoader.load("res://assets/audio/spell_darkness.wav") as AudioStream
    add_child(preview_magic)

func _input(event: InputEvent) -> void:
    if not event is InputEventKey or not event.pressed or event.echo:
        return
    if event.keycode == KEY_F6 and preview_swing != null:
        preview_swing.play()
    elif event.keycode == KEY_F7 and preview_magic != null:
        preview_magic.play()

func _add_nameplate(target: Node3D, text_value: String, tint: Color, height: float = 2.27) -> void:
    var label := Label3D.new()
    label.name = "ArtNameplate"
    label.text = text_value
    label.font = FONT_BOLD
    label.font_size = 29
    label.pixel_size = 0.008
    label.outline_size = 7
    label.outline_modulate = Color(0.025, 0.025, 0.035, 0.95)
    label.modulate = tint
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.no_depth_test = true
    label.position = Vector3(0.0, height, 0.0)
    target.add_child(label)

func _add_info_panel(parent: Control, at: Vector2, dimensions: Vector2, heading: String, content: String, tint: Color) -> void:
    var panel := PanelContainer.new()
    panel.position = at
    panel.size = dimensions
    panel.add_theme_stylebox_override("panel", _panel_style(Color(0.025, 0.035, 0.052, 0.91), Color(tint.r, tint.g, tint.b, 0.58), 10))
    parent.add_child(panel)
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 3)
    panel.add_child(column)
    column.add_child(_make_label(heading, 18, tint, true))
    var body := _make_label(content, 14, Color("#ded8ce"), false)
    body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    column.add_child(body)

func _make_label(text_value: String, font_size: int, color: Color, bold: bool) -> Label:
    var label := Label.new()
    label.text = text_value
    label.add_theme_font_override("font", FONT_BOLD if bold else FONT_REGULAR)
    label.add_theme_font_size_override("font_size", font_size)
    label.add_theme_color_override("font_color", color)
    label.add_theme_color_override("font_shadow_color", Color(0.01, 0.015, 0.025, 0.84))
    label.add_theme_constant_override("shadow_offset_x", 1)
    label.add_theme_constant_override("shadow_offset_y", 2)
    return label

func _panel_style(background: Color, border: Color, radius: int) -> StyleBoxFlat:
    var style := StyleBoxFlat.new()
    style.bg_color = background
    style.border_color = border
    style.set_border_width_all(1)
    style.set_corner_radius_all(radius)
    style.content_margin_left = 14.0
    style.content_margin_right = 14.0
    style.content_margin_top = 9.0
    style.content_margin_bottom = 9.0
    return style

func _mesh(parent: Node3D, node_name: String, mesh: Mesh, position_value: Vector3, material: Material) -> MeshInstance3D:
    var instance := MeshInstance3D.new()
    instance.name = node_name
    instance.mesh = mesh
    instance.position = position_value
    instance.material_override = material
    parent.add_child(instance)
    return instance

func _material(color: Color, roughness: float, emission: Color = Color.BLACK, energy: float = 0.0) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = roughness
    if energy > 0.0:
        material.emission_enabled = true
        material.emission = emission
        material.emission_energy_multiplier = energy
    return material
