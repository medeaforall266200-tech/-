extends Node3D

const PLAYER_SCRIPT = preload("res://scripts/player.gd")
const ENEMY_SCRIPT = preload("res://scripts/enemy.gd")
const ALLY_SCRIPT = preload("res://scripts/ally_guardian.gd")
const HUD_SCRIPT = preload("res://scripts/hud.gd")
const ATMOSPHERE_SCRIPT = preload("res://scripts/ashgate_atmosphere.gd")
const COMBAT_PRESENTATION_SCRIPT = preload("res://scripts/combat_presentation.gd")
const SHARD_PICKUP_SCRIPT = preload("res://scripts/ash_shard_pickup.gd")
const CHECKPOINT_STORE_SCRIPT = preload("res://scripts/checkpoint_store.gd")
const SQUAD_ORDER_LABELS := ["اتبعني", "اثبت هنا", "اهجم"]
const SQUAD_SIZE := 2
const ASH_SHRINE_POSITION := Vector2(-6.0, 27.0)
const ASH_SHRINE_RANGE := 3.2
const ASH_SHRINE_COST := 3
const ASH_SHRINE_HEAL := 35.0
const ASH_SHRINE_REVIVE_COST := 2
const WORLD_SIZE := 180.0
const TERRAIN_RES := 112

var player: CharacterBody3D
var camera: Camera3D
var hud: CanvasLayer
var enemies: Array[Node3D] = []
var companions: Array[CharacterBody3D] = []
var fallen_companion_slots: Array[int] = []
var combat_presentation: Node3D
var squad_order := 0
var crystal_marker: Node3D
var game_started := false
var kill_count := 0
var boss_defeated := false
var quest_complete := false
var boss_intro_shown := false
var rng := RandomNumberGenerator.new()
var squad_order_cooldown := 0.0
var ash_shard_count := 0
var ash_shard_pickups: Array[Node3D] = []
var ash_shard_sequence := 0
var checkpoint_store: Object

func _ready() -> void:
    checkpoint_store = CHECKPOINT_STORE_SCRIPT.new()
    rng.seed = 4182026
    _setup_input()
    _setup_environment()
    combat_presentation = COMBAT_PRESENTATION_SCRIPT.new()
    combat_presentation.name = "CombatPresentation"
    add_child(combat_presentation)
    _build_terrain()
    _build_ash_cistern()
    _build_ruins()
    _scatter_world()
    _spawn_player()
    _spawn_enemies()
    _spawn_squad()
    _spawn_camera()
    hud = HUD_SCRIPT.new()
    add_child(hud)
    hud.setup(self)

func _process(delta: float) -> void:
    squad_order_cooldown = maxf(0.0, squad_order_cooldown - delta)
    if camera != null and player != null:
        var desired := player.global_position + Vector3(0.0, 7.3, 9.4)
        camera.global_position = camera.global_position.lerp(desired, 1.0 - exp(-delta * 4.0))
        camera.look_at(player.global_position + Vector3(0.0, 1.2, -1.0), Vector3.UP)
    if crystal_marker != null:
        crystal_marker.rotate_y(delta * 0.55)
    if game_started and not boss_defeated and not boss_intro_shown and kill_count >= 3:
        if player.global_position.distance_to(Vector3(0.0, _terrain_height(0.0, -32.0), -32.0)) < 7.0:
            boss_intro_shown = true
            if hud != null:
                hud.show_message("كاسر الختم يحرس بوابة سِخت! اكسر درعه ثم اضربه.", 3.5)

func _input(event: InputEvent) -> void:
    if not game_started or get_tree().paused or quest_complete:
        return
    if event.is_action_pressed("target_cycle") and not event.is_echo():
        var key_event := event as InputEventKey
        if player != null:
            player.cycle_target(-1 if key_event != null and key_event.shift_pressed else 1)
        get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
    if game_started and event.is_action_pressed("move_click") and not event.is_echo():
        var mouse_event := event as InputEventMouseButton
        if mouse_event != null and player != null:
            player.request_click_move(mouse_event.position)
        get_viewport().set_input_as_handled()
        return
    if game_started and event.is_action_pressed("attack") and not event.is_echo():
        var mouse_event := event as InputEventMouseButton
        if mouse_event != null and player != null:
            player.request_target_selection(mouse_event.position)
            player.request_basic_attack()
        get_viewport().set_input_as_handled()
        return
    if event.is_action_pressed("squad_order") and not event.is_echo() and game_started:
        cycle_squad_order()
        get_viewport().set_input_as_handled()
        return
    if event.is_action_pressed("ui_cancel") and not event.is_echo() and game_started:
        toggle_pause()
        get_viewport().set_input_as_handled()

func _setup_input() -> void:
    # Arrow keys avoid a direct conflict with W = Ward Parry in the requested Q/W/E/R layout.
    _bind_key("move_forward", KEY_UP)
    _bind_key("move_back", KEY_DOWN)
    _bind_key("move_left", KEY_LEFT)
    _bind_key("move_right", KEY_RIGHT)
    _bind_key("ability_q", KEY_Q)
    _bind_key("ability_w", KEY_W)
    _bind_key("ability_e", KEY_E)
    _bind_key("ability_r", KEY_R)
    _bind_key("leap", KEY_SPACE)
    _bind_key("interact", KEY_F)
    _bind_key("save_checkpoint", KEY_H)
    _bind_key("revive_guardian", KEY_G)
    _bind_key("squad_order", KEY_T)
    _bind_key("target_cycle", KEY_TAB)
    _bind_key("stance_toggle", KEY_V)
    _bind_mouse_button("move_click", MOUSE_BUTTON_RIGHT)
    if not InputMap.has_action("attack"):
        InputMap.add_action("attack")
        var attack_event := InputEventMouseButton.new()
        attack_event.button_index = MOUSE_BUTTON_LEFT
        InputMap.action_add_event("attack", attack_event)

func _bind_key(action_name: String, key_code: Key) -> void:
    if not InputMap.has_action(action_name):
        InputMap.add_action(action_name)
        var event := InputEventKey.new()
        event.physical_keycode = key_code
        InputMap.action_add_event(action_name, event)

func _bind_mouse_button(action_name: String, button: MouseButton) -> void:
    if InputMap.has_action(action_name):
        return
    InputMap.add_action(action_name)
    var event := InputEventMouseButton.new()
    event.button_index = button
    InputMap.action_add_event(action_name, event)

func _setup_environment() -> void:
    var atmosphere = ATMOSPHERE_SCRIPT.new()
    atmosphere.name = "AshgateAtmosphere"
    add_child(atmosphere)
    atmosphere.configure(self)

func _build_terrain() -> void:
    var tool := SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    var step := WORLD_SIZE / float(TERRAIN_RES)
    var start := -WORLD_SIZE * 0.5
    for z_index in range(TERRAIN_RES):
        for x_index in range(TERRAIN_RES):
            var x0 := start + float(x_index) * step
            var x1 := x0 + step
            var z0 := start + float(z_index) * step
            var z1 := z0 + step
            var p00 := Vector3(x0, _terrain_height(x0, z0), z0)
            var p10 := Vector3(x1, _terrain_height(x1, z0), z0)
            var p01 := Vector3(x0, _terrain_height(x0, z1), z1)
            var p11 := Vector3(x1, _terrain_height(x1, z1), z1)
            _add_terrain_vertex(tool, p00, x0, z0)
            _add_terrain_vertex(tool, p01, x0, z1)
            _add_terrain_vertex(tool, p10, x1, z0)
            _add_terrain_vertex(tool, p10, x1, z0)
            _add_terrain_vertex(tool, p01, x0, z1)
            _add_terrain_vertex(tool, p11, x1, z1)
    tool.generate_normals()
    var terrain_mesh := tool.commit()
    var terrain_material := StandardMaterial3D.new()
    terrain_material.vertex_color_use_as_albedo = true
    terrain_material.roughness = 0.96
    terrain_material.cull_mode = BaseMaterial3D.CULL_DISABLED
    terrain_mesh.surface_set_material(0, terrain_material)
    var terrain_instance := MeshInstance3D.new()
    terrain_instance.name = "AshSlateGround"
    terrain_instance.mesh = terrain_mesh
    add_child(terrain_instance)

    var terrain_body := StaticBody3D.new()
    terrain_body.name = "TerrainCollision"
    var terrain_shape := ConcavePolygonShape3D.new()
    terrain_shape.set_faces(terrain_mesh.get_faces())
    terrain_shape.backface_collision = true
    var collision := CollisionShape3D.new()
    collision.shape = terrain_shape
    terrain_body.add_child(collision)
    add_child(terrain_body)

func _add_terrain_vertex(tool: SurfaceTool, point: Vector3, x: float, z: float) -> void:
    var variation := sin(x * 0.18 + z * 0.07) * 0.035 + cos(z * 0.21 - x * 0.05) * 0.03
    var height_tint := clampf((point.y + 2.0) / 7.0, 0.0, 1.0)
    var base := Color("#15191f").lerp(Color("#37363b"), 0.22 + height_tint * 0.19)
    if abs(x - 24.0) < 18.0 and abs(z + 8.0) < 17.0:
        base = base.lerp(Color("#292a31"), 0.22)
    base.r += variation
    base.g += variation * 0.82
    base.b += variation * 0.48
    tool.set_color(base)
    tool.add_vertex(point)

func _terrain_height(x: float, z: float) -> float:
    var oasis_distance := Vector2(x - 24.0, z + 8.0).length()
    if oasis_distance < 13.5:
        return -0.18 + sin(x * 0.35) * 0.035 + cos(z * 0.31) * 0.035
    var rolling := sin(x * 0.036) * 1.05 + cos(z * 0.045) * 1.2 + sin((x + z) * 0.022) * 1.25
    var ridge := maxf(0.0, 2.2 - abs(x + z * 0.42 + 36.0) * 0.052)
    var edge := maxf(abs(x), abs(z))
    return rolling + ridge + maxf(0.0, edge - 62.0) * 0.13

func ground_height_at(x: float, z: float) -> float:
    return _terrain_height(x, z)

func _build_ash_cistern() -> void:
    var water := CylinderMesh.new()
    water.top_radius = 13.0
    water.bottom_radius = 13.0
    water.height = 0.12
    water.radial_segments = 64
    var water_material := StandardMaterial3D.new()
    water_material.albedo_color = Color(0.075, 0.09, 0.12, 0.9)
    water_material.metallic = 0.32
    water_material.roughness = 0.18
    water_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    water_material.emission_enabled = true
    water_material.emission = Color("#241c2a")
    water_material.emission_energy_multiplier = 0.18
    _add_mesh(self, "AshgateBlackglassCistern", water, Vector3(24.0, -0.14, -8.0), water_material)

    var rim_material := _material(Color("#343238"), 0.94)
    for i in range(18):
        var angle := TAU * float(i) / 18.0
        var radius := 13.7 + rng.randf_range(-0.45, 0.45)
        var rock := SphereMesh.new()
        rock.radius = rng.randf_range(0.7, 1.2)
        rock.height = rng.randf_range(0.55, 1.0)
        var rock_node := _add_mesh(self, "CisternRimStone", rock, Vector3(24.0 + cos(angle) * radius, -0.12, -8.0 + sin(angle) * radius), rim_material)
        rock_node.scale = Vector3(1.25, 0.55, 0.8)
        rock_node.rotation.y = angle

func _build_ruins() -> void:
    var stone := _material(Color("#34363d"), 0.92)
    var stone_light := _material(Color("#555058"), 0.88)
    var dark_stone := _material(Color("#191a20"), 0.94)
    var rune_material := _material(Color("#7c3439"), 0.24, Color("#db4d53"), 1.05)
    var shrine_z := -32.0
    var ground := _terrain_height(0.0, shrine_z)

    for side in [-1.0, 1.0]:
        var column_mesh := CylinderMesh.new()
        column_mesh.top_radius = 0.32
        column_mesh.bottom_radius = 0.95
        column_mesh.height = 7.7
        column_mesh.radial_segments = 10
        _add_mesh(self, "BrokenObsidianGatePillar", column_mesh, Vector3(side * 7.0, ground + 3.85, shrine_z), stone)
        var broken_cap := PrismMesh.new()
        broken_cap.size = Vector3(1.45, 1.05, 1.4)
        var cap := _add_mesh(self, "FracturedPillarCrown", broken_cap, Vector3(side * 7.0, ground + 7.95, shrine_z), stone_light)
        cap.rotation.z = -0.12 if side < 0.0 else 0.1
        _add_box(self, "BrokenFoundation", Vector3(3.1, 0.85, 3.0), Vector3(side * 7.0, ground + 0.42, shrine_z), dark_stone)
    _add_box(self, "AshgateBrokenLintel", Vector3(16.4, 1.15, 2.2), Vector3(0.0, ground + 9.3, shrine_z), stone_light)
    _add_box(self, "LintelShadow", Vector3(17.2, 0.25, 2.45), Vector3(0.0, ground + 8.62, shrine_z), dark_stone)

    # Narrow, irregular emissive seams read as ancient seal cracks rather than bright signage.
    for side in [-1.0, 1.0]:
        for crack_index in range(4):
            var crack := _add_box(self, "CrackedSealRune", Vector3(0.07, rng.randf_range(0.7, 1.45), 0.045), Vector3(side * 7.0 + rng.randf_range(-0.35, 0.35), ground + 1.8 + float(crack_index) * 1.35, shrine_z - 0.52), rune_material)
            crack.rotation.z = rng.randf_range(-0.28, 0.28)
    for rune_index in range(7):
        var rune_x := -4.2 + float(rune_index) * 1.4
        var ground_rune := _add_box(self, "GroundSealFracture", Vector3(0.075, 0.028, 1.7 + rng.randf_range(-0.45, 0.45)), Vector3(rune_x, ground + 0.045, shrine_z - 2.1 - rng.randf_range(0.2, 1.2)), rune_material)
        ground_rune.rotation.y = rng.randf_range(-0.48, 0.48)

    for i in range(5):
        var stair := _add_box(self, "TempleStair", Vector3(10.0 - float(i) * 0.45, 0.42, 1.4), Vector3(0.0, ground + 0.2 + float(i) * 0.43, shrine_z - 2.7 - float(i) * 1.15), stone)
        stair.rotation.y = 0.0

    var obelisk_base := CylinderMesh.new()
    obelisk_base.top_radius = 1.45
    obelisk_base.bottom_radius = 1.8
    obelisk_base.height = 0.8
    obelisk_base.radial_segments = 8
    _add_mesh(self, "ShardAltar", obelisk_base, Vector3(0.0, ground + 0.4, shrine_z - 7.2), dark_stone)
    var obelisk := PrismMesh.new()
    obelisk.size = Vector3(1.65, 7.0, 1.65)
    _add_mesh(self, "OathObelisk", obelisk, Vector3(0.0, ground + 4.2, shrine_z - 7.2), stone_light)

    crystal_marker = Node3D.new()
    crystal_marker.name = "FloatingSealShard"
    crystal_marker.position = Vector3(0.0, ground + 6.0, shrine_z - 7.2)
    add_child(crystal_marker)
    var crystal_material := _material(Color("#c66b5a"), 0.2, Color("#ff583f"), 1.2)
    var crystal_mesh := CylinderMesh.new()
    crystal_mesh.bottom_radius = 0.78
    crystal_mesh.top_radius = 0.04
    crystal_mesh.height = 2.4
    crystal_mesh.radial_segments = 6
    var shard := _add_mesh(crystal_marker, "TwinGateShard", crystal_mesh, Vector3.ZERO, crystal_material)
    shard.rotation.x = PI
    var lower_shard := _add_mesh(crystal_marker, "TwinGateShardLower", crystal_mesh, Vector3(0.0, -0.95, 0.0), crystal_material)
    lower_shard.rotation.x = 0.0
    var glow := OmniLight3D.new()
    glow.light_color = Color("#e85c46")
    glow.light_energy = 1.5
    glow.omni_range = 11.0
    glow.position.y = 0.2
    crystal_marker.add_child(glow)

    for i in range(8):
        var broken_column := CylinderMesh.new()
        var height := rng.randf_range(1.8, 4.0)
        broken_column.top_radius = 0.35
        broken_column.bottom_radius = 0.62
        broken_column.height = height
        broken_column.radial_segments = 8
        var x := rng.randf_range(-18.0, 18.0)
        var z := rng.randf_range(-46.0, -21.0)
        if abs(x) > 9.0:
            _add_mesh(self, "BrokenTempleColumn", broken_column, Vector3(x, _terrain_height(x, z) + height * 0.5, z), stone)

func _scatter_world() -> void:
    var rubble_mats: Array[StandardMaterial3D] = [
        _material(Color("#202229"), 0.95),
        _material(Color("#34343b"), 0.9),
        _material(Color("#171a20"), 0.82),
        _material(Color("#3a3038"), 0.76, Color("#451d28"), 0.12)
    ]
    for index in range(112):
        var x := rng.randf_range(-78.0, 78.0)
        var z := rng.randf_range(-78.0, 78.0)
        var cistern_dist := Vector2(x - 24.0, z + 8.0).length()
        if abs(x) < 11.0 and z > -8.0 and z < 45.0:
            continue
        if Vector2(x, z + 32.0).length() < 10.5 or cistern_dist < 15.5:
            continue
        var chunk := PrismMesh.new()
        chunk.size = Vector3(rng.randf_range(0.45, 1.65), rng.randf_range(0.3, 1.15), rng.randf_range(0.55, 2.0))
        var rubble := _add_mesh(self, "ObsidianRubble", chunk, Vector3(x, _terrain_height(x, z) + 0.16, z), rubble_mats[rng.randi_range(0, rubble_mats.size() - 1)])
        rubble.rotation = Vector3(rng.randf_range(-0.14, 0.14), rng.randf_range(0.0, TAU), rng.randf_range(-0.18, 0.18))
    for index in range(22):
        var x := rng.randf_range(-16.0, 16.0)
        var z := rng.randf_range(-49.0, -19.0)
        if abs(x) < 5.3 and z > -37.0:
            continue
        var decal := CylinderMesh.new()
        decal.top_radius = rng.randf_range(0.8, 1.7)
        decal.bottom_radius = decal.top_radius
        decal.height = 0.025
        decal.radial_segments = 7
        var stain_mat := _material(Color(0.025, 0.028, 0.035, 0.72), 1.0)
        stain_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        var stain := _add_mesh(self, "AshRubbleScorchDecal", decal, Vector3(x, _terrain_height(x, z) + 0.025, z), stain_mat)
        stain.scale = Vector3(rng.randf_range(0.8, 1.45), 1.0, rng.randf_range(0.65, 1.35))
        stain.rotation.y = rng.randf_range(0.0, TAU)

    var camp_z := 27.0
    var camp_stone := _material(Color("#292a30"), 0.9)
    var plinth := CylinderMesh.new()
    plinth.top_radius = 1.15
    plinth.bottom_radius = 1.4
    plinth.height = 0.75
    plinth.radial_segments = 7
    _add_mesh(self, "WayfarerAshShrine", plinth, Vector3(-6.0, _terrain_height(-6.0, camp_z) + 0.37, camp_z), camp_stone)
    var fire := SphereMesh.new()
    fire.radius = 0.38
    fire.height = 0.72
    var fire_material := _material(Color("#ba493f"), 0.35, Color("#ff694b"), 1.15)
    _add_mesh(self, "RefugeEmber", fire, Vector3(2.0, _terrain_height(2.0, camp_z) + 0.52, camp_z), fire_material)
    var camp_light := OmniLight3D.new()
    camp_light.light_color = Color("#dc7553")
    camp_light.light_energy = 1.15
    camp_light.omni_range = 9.5
    camp_light.position = Vector3(2.0, _terrain_height(2.0, camp_z) + 1.0, camp_z)
    camp_light.shadow_enabled = false
    add_child(camp_light)

func _add_mesh(parent: Node3D, node_name: String, mesh: Mesh, position_value: Vector3, material: Material) -> MeshInstance3D:
    var instance := MeshInstance3D.new()
    instance.name = node_name
    instance.mesh = mesh
    instance.position = position_value
    instance.material_override = material
    parent.add_child(instance)
    return instance

func _add_box(parent: Node3D, node_name: String, dimensions: Vector3, position_value: Vector3, material: Material) -> MeshInstance3D:
    var box := BoxMesh.new()
    box.size = dimensions
    return _add_mesh(parent, node_name, box, position_value, material)

func _material(color: Color, roughness_value: float = 0.9, emission_color: Color = Color.BLACK, glow: float = 0.0) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = roughness_value
    if glow > 0.0:
        material.emission_enabled = true
        material.emission = emission_color
        material.emission_energy_multiplier = glow
    return material

func _spawn_player() -> void:
    player = CharacterBody3D.new()
    player.name = "KainPlayer"
    player.set_script(PLAYER_SCRIPT)
    player.configure(self)
    player.position = Vector3(0.0, _terrain_height(0.0, 27.0) + 0.1, 27.0)
    add_child(player)

func _spawn_enemies() -> void:
    var positions: Array[Vector3] = [
        Vector3(-21.0, 0.0, 9.0),
        Vector3(20.0, 0.0, -4.0),
        Vector3(-19.0, 0.0, -26.0),
        Vector3(19.0, 0.0, -39.0)
    ]
    for index in range(positions.size()):
        _create_enemy(positions[index], false, index)
    _create_enemy(Vector3(0.0, 0.0, -36.0), true, 99)

func _spawn_squad() -> void:
    for slot in range(SQUAD_SIZE):
        var companion := CharacterBody3D.new()
        companion.name = "AshgateSentinel_%02d" % (slot + 1)
        companion.set_script(ALLY_SCRIPT)
        companion.configure(self, player, slot)
        companion.position = player.position + Vector3(-2.1 if slot == 0 else 2.1, 0.0, 2.7)
        add_child(companion)
        companions.append(companion)

func _create_enemy(spawn: Vector3, boss: bool, index: int) -> void:
    var enemy := CharacterBody3D.new()
    enemy.name = "Gatebreaker" if boss else "Ashbound_%02d" % index
    enemy.set_script(ENEMY_SCRIPT)
    enemy.configure(self, player, boss, index)
    enemy.position = Vector3(spawn.x, _terrain_height(spawn.x, spawn.z) + 0.1, spawn.z)
    add_child(enemy)
    enemies.append(enemy)

func _spawn_camera() -> void:
    camera = Camera3D.new()
    camera.name = "FollowCamera"
    camera.current = true
    camera.fov = 50.0
    camera.far = 240.0
    camera.position = player.position + Vector3(0.0, 7.3, 9.4)
    add_child(camera)
    camera.look_at(player.position + Vector3(0.0, 1.2, -1.0), Vector3.UP)

func start_game() -> void:
    game_started = true
    get_tree().paused = false
    if hud != null:
        hud.show_hud()
        hud.show_message("اخرج من المخيم واتجه إلى بوابة سِخت؛ اهزم الحراس لتفتح ساحة كاسر الختم.", 4.0)

func has_checkpoint() -> bool:
    if checkpoint_store == null:
        return false
    var payload: Dictionary = checkpoint_store.call("load_payload")
    return _is_valid_checkpoint_data(payload)

func continue_from_checkpoint() -> bool:
    if game_started or checkpoint_store == null:
        return false
    var payload: Dictionary = checkpoint_store.call("load_payload")
    if not _is_valid_checkpoint_data(payload):
        if hud != null:
            hud.show_message("ملف الحفظ غير صالح؛ ابدأ رحلة جديدة.", 2.2)
        return false
    _restore_checkpoint_data(payload)
    game_started = true
    get_tree().paused = false
    if hud != null:
        hud.show_hud()
        if quest_complete:
            hud.show_victory()
        else:
            hud.show_message("استُعيد تقدمك من مزار الرماد.", 2.3)
    return true

func toggle_pause() -> void:
    if not game_started:
        return
    var paused := not get_tree().paused
    get_tree().paused = paused
    if hud != null:
        hud.show_pause(paused)

func get_nearest_enemy(max_distance: float) -> Node3D:
    var closest: Node3D = null
    var closest_distance := max_distance
    for candidate in enemies:
        if not is_instance_valid(candidate) or candidate.is_queued_for_deletion():
            continue
        var distance := player.global_position.distance_to(candidate.global_position)
        if distance < closest_distance:
            closest_distance = distance
            closest = candidate
    return closest

func get_nearest_enemy_from(origin: Vector3, max_distance: float) -> Node3D:
    var closest: Node3D = null
    var closest_distance := max_distance
    for candidate in enemies:
        if not is_instance_valid(candidate) or candidate.is_queued_for_deletion():
            continue
        var distance := origin.distance_to(candidate.global_position)
        if distance < closest_distance:
            closest_distance = distance
            closest = candidate
    return closest

func is_player_in_camp() -> bool:
    return player != null and Vector2(player.global_position.x - 2.0, player.global_position.z - 27.0).length() <= 12.0

func is_player_near_ash_shrine() -> bool:
    if not game_started or player == null or not is_instance_valid(player):
        return false
    var player_xz := Vector2(player.global_position.x, player.global_position.z)
    return player_xz.distance_to(ASH_SHRINE_POSITION) <= ASH_SHRINE_RANGE

func get_ash_shrine_hint() -> String:
    if not is_player_near_ash_shrine():
        return ""
    var save_hint := "H: حفظ يدوي • نجاح F/G يحفظ تلقائياً"
    if not fallen_companion_slots.is_empty():
        var heal_hint := "F: صحتك كاملة" if player.health >= player.max_health else "F: شفاء حتى 35 (3 شظايا)" if ash_shard_count >= ASH_SHRINE_COST else "F: تحتاج %d شظايا للشفاء" % (ASH_SHRINE_COST - ash_shard_count)
        var revive_hint := "G: إحياء حارس (2 شظايا؛ %d ساقط)" % fallen_companion_slots.size() if ash_shard_count >= ASH_SHRINE_REVIVE_COST else "G: يلزم 2 شظايا للإحياء (%d ساقط)" % fallen_companion_slots.size()
        return "%s\n%s\n%s" % [save_hint, heal_hint, revive_hint]
    if player.health >= player.max_health:
        return "%s\nمزار الرماد: صحتك كاملة" % save_hint
    if ash_shard_count < ASH_SHRINE_COST:
        return "%s\nينقصك %d من الشظايا للشفاء" % [save_hint, ASH_SHRINE_COST - ash_shard_count]
    return "%s\nF: استبدل 3 شظايا لشفاء 35 صحة" % save_hint

func save_checkpoint_at_shrine() -> bool:
    if not game_started or player == null or not is_instance_valid(player):
        return false
    if not is_player_near_ash_shrine():
        if is_player_in_camp() and hud != null:
            hud.show_message("اقترب من مزار الرماد للحفظ.", 1.7)
        return false
    var saved := _write_checkpoint()
    if hud != null:
        hud.show_message("تم حفظ تقدمك محلياً عند مزار الرماد." if saved else "تعذر حفظ التقدم على هذا الجهاز.", 2.0)
    return saved

func handle_interaction() -> void:
    if not game_started or player == null:
        return
    if is_player_near_ash_shrine():
        _use_ash_shrine()
        return
    if boss_defeated:
        if kill_count < 3:
            if hud != null:
                hud.show_message("هُزم كاسر الختم مبكراً؛ اهزم ثلاثة حراس لفتح شظية البوابة.", 2.5)
            return
        update_quest_completion()
        return
    if is_player_in_camp() and hud != null:
        hud.show_message("اقترب من مزار الرماد في المخيم للتبادل.", 1.8)

func _use_ash_shrine() -> void:
    if player.health >= player.max_health:
        if hud != null:
            hud.show_message("صحتك كاملة؛ احتفظ بشظايا الرماد.", 1.5)
        return
    if ash_shard_count < ASH_SHRINE_COST:
        if hud != null:
            hud.show_message("تحتاج 3 شظايا رماد للشفاء. معك %d." % ash_shard_count, 1.8)
        return
    var restored_health := minf(ASH_SHRINE_HEAL, player.max_health - player.health)
    ash_shard_count -= ASH_SHRINE_COST
    player.health += restored_health
    _report_shrine_transaction("استبدلت 3 شظايا واستعدت %d صحة." % int(restored_health))

func _report_shrine_transaction(success_message: String) -> void:
    var saved := _write_checkpoint()
    if hud == null:
        return
    var save_message := "حُفظ التقدم تلقائياً." if saved else "تعذر الحفظ؛ اضغط H لإعادة المحاولة."
    hud.show_message("%s %s" % [success_message, save_message], 2.5)

func revive_guardian_at_shrine() -> void:
    if not game_started or player == null or not is_instance_valid(player):
        return
    if not is_player_near_ash_shrine():
        if is_player_in_camp() and hud != null:
            hud.show_message("اقترب من مزار الرماد لإحياء الحارس.", 1.8)
        return
    if fallen_companion_slots.is_empty():
        if hud != null:
            hud.show_message("لا يوجد حارس ساقط لإعادته.", 1.5)
        return
    if ash_shard_count < ASH_SHRINE_REVIVE_COST:
        if hud != null:
            hud.show_message("تحتاج شظيتين لإحياء حارس. معك %d." % ash_shard_count, 1.8)
        return

    var slot: int = int(fallen_companion_slots.pop_front())
    ash_shard_count -= ASH_SHRINE_REVIVE_COST
    var companion := CharacterBody3D.new()
    companion.name = "AshgateSentinel_%02d" % (slot + 1)
    companion.set_script(ALLY_SCRIPT)
    companion.configure(self, player, slot)
    var spawn_x := player.global_position.x + (-2.1 if slot == 0 else 2.1)
    var spawn_z := player.global_position.z + 2.7
    companion.position = Vector3(spawn_x, ground_height_at(spawn_x, spawn_z) + 0.1, spawn_z)
    add_child(companion)
    companions.append(companion)
    _report_shrine_transaction("عاد حارس سِخت إلى القتال؛ أنفقت شظيتين. (%d ساقط)" % fallen_companion_slots.size())

func cycle_squad_order() -> void:
    if squad_order_cooldown > 0.0:
        return
    squad_order_cooldown = 0.45
    squad_order = (squad_order + 1) % SQUAD_ORDER_LABELS.size()
    for companion in companions:
        if is_instance_valid(companion) and not companion.is_queued_for_deletion():
            companion.on_order_changed(squad_order)
    if hud != null:
        var message := "أمر حرس سِخت: اهجم على هدف كاين المحدد ضمن 34م، أو الأقرب" if squad_order == 2 else "أمر حرس سِخت: %s" % SQUAD_ORDER_LABELS[squad_order]
        hud.show_message(message, 2.3 if squad_order == 2 else 2.0)

func get_squad_order_label() -> String:
    return SQUAD_ORDER_LABELS[squad_order]

func get_fallen_companion_count() -> int:
    return fallen_companion_slots.size()

func get_next_objective_waypoint() -> Node3D:
    if not game_started or quest_complete:
        return null
    if kill_count < 3:
        var nearest_warden: Node3D
        var nearest_distance := INF
        for candidate in enemies:
            if not is_instance_valid(candidate) or candidate.is_queued_for_deletion() or bool(candidate.get("is_boss")):
                continue
            var health_value: Variant = candidate.get("health")
            if health_value == null or float(health_value) <= 0.0:
                continue
            var offset := candidate.global_position - player.global_position
            offset.y = 0.0
            var distance := offset.length()
            if distance < nearest_distance:
                nearest_distance = distance
                nearest_warden = candidate
        return nearest_warden
    if not boss_defeated:
        for candidate in enemies:
            if not is_instance_valid(candidate) or candidate.is_queued_for_deletion() or not bool(candidate.get("is_boss")):
                continue
            var boss_health: Variant = candidate.get("health")
            if boss_health != null and float(boss_health) > 0.0:
                return candidate
        return null
    if crystal_marker != null and is_instance_valid(crystal_marker) and not crystal_marker.is_queued_for_deletion():
        return crystal_marker
    return null

func get_next_objective_label() -> String:
    if not game_started or quest_complete:
        return ""
    if kill_count < 3:
        return "حارس الرماد"
    if not boss_defeated:
        return "كاسر الختم"
    return "شظية الختم"

func _write_checkpoint() -> bool:
    if checkpoint_store == null or player == null or not is_instance_valid(player):
        return false
    var enemy_states: Array[Dictionary] = []
    for enemy_value in enemies:
        var enemy := enemy_value as Node3D
        if enemy == null or not is_instance_valid(enemy) or enemy.is_queued_for_deletion() or float(enemy.get("health")) <= 0.0:
            continue
        enemy_states.append({
            "id": enemy.name,
            "position": _checkpoint_vector_to_array(enemy.global_position),
            "health": float(enemy.get("health")),
            "armor": float(enemy.get("armor_gauge")),
            "phase": int(enemy.get("boss_phase"))
        })
    var companion_states: Array[Dictionary] = []
    for companion_value in companions:
        var companion := companion_value as CharacterBody3D
        if companion == null or not is_instance_valid(companion) or companion.is_queued_for_deletion() or companion.health <= 0.0:
            continue
        companion_states.append({"slot": companion.formation_slot, "health": companion.health})
    var pickup_states: Array[Dictionary] = []
    for pickup_value in ash_shard_pickups:
        var pickup := pickup_value as Node3D
        if pickup == null or not is_instance_valid(pickup) or pickup.is_queued_for_deletion():
            continue
        pickup_states.append({"amount": maxi(0, int(pickup.get("amount"))), "position": _checkpoint_vector_to_array(pickup.global_position)})

    var payload := {
        "player_health": clampf(player.health, 1.0, player.max_health),
        "player_stance": str(player.get("combat_stance")),
        "kill_count": kill_count,
        "boss_defeated": boss_defeated,
        "quest_complete": quest_complete,
        "ash_shard_count": ash_shard_count,
        "squad_order": squad_order,
        "fallen_companion_slots": fallen_companion_slots.duplicate(),
        "enemies": enemy_states,
        "companions": companion_states,
        "shard_pickups": pickup_states
    }
    if not _is_valid_checkpoint_data(payload):
        return false
    return bool(checkpoint_store.call("save_payload", payload))

func _is_integer_variant(value: Variant) -> bool:
    if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
        return false
    var numeric_value := float(value)
    return is_finite(numeric_value) and absf(numeric_value - roundf(numeric_value)) < 0.00001

func _is_valid_checkpoint_data(data: Dictionary) -> bool:
    var required_fields := ["player_health", "player_stance", "kill_count", "boss_defeated", "quest_complete", "ash_shard_count", "squad_order", "fallen_companion_slots", "enemies", "companions", "shard_pickups"]
    for field in required_fields:
        if not data.has(field):
            return false
    var player_health := float(data.get("player_health", 0.0))
    var raw_kill_value: Variant = data.get("kill_count", null)
    var raw_shard_value: Variant = data.get("ash_shard_count", null)
    var raw_order_value: Variant = data.get("squad_order", null)
    if not _is_integer_variant(raw_kill_value) or not _is_integer_variant(raw_shard_value) or not _is_integer_variant(raw_order_value):
        return false
    var kill_value := int(raw_kill_value)
    var shard_value := int(raw_shard_value)
    var order_value := int(raw_order_value)
    var defeated_value: Variant = data.get("boss_defeated")
    var complete_value: Variant = data.get("quest_complete")
    var stance_value := str(data.get("player_stance", ""))
    if not is_finite(player_health) or player_health < 1.0 or player_health > 100.0 or kill_value < 0 or kill_value > 4 or shard_value < 0 or shard_value > 999999 or order_value < 0 or order_value >= SQUAD_ORDER_LABELS.size():
        return false
    if typeof(defeated_value) != TYPE_BOOL or typeof(complete_value) != TYPE_BOOL or not ["raid", "duel"].has(stance_value):
        return false
    var boss_is_defeated := bool(defeated_value)
    if bool(complete_value) and (not boss_is_defeated or kill_value < 3):
        return false

    var enemy_values: Variant = data.get("enemies")
    if typeof(enemy_values) != TYPE_ARRAY or (enemy_values as Array).size() > 5:
        return false
    var enemy_ids: Dictionary = {}
    var warden_count := 0
    var boss_present := false
    for enemy_value in enemy_values as Array:
        if typeof(enemy_value) != TYPE_DICTIONARY:
            return false
        var state: Dictionary = enemy_value
        var enemy_id := str(state.get("id", ""))
        if enemy_ids.has(enemy_id) or not state.has("position") or not state.has("health") or not state.has("armor") or not state.has("phase"):
            return false
        var raw_phase: Variant = state.get("phase")
        if not _is_integer_variant(raw_phase):
            return false
        var phase_value := int(raw_phase)
        var position_value := _checkpoint_vector_from_array(state.get("position"))
        var health_value := float(state.get("health", 0.0))
        var armor_value := float(state.get("armor", -1.0))
        if not is_finite(health_value) or not is_finite(armor_value) or absf(position_value.x) > WORLD_SIZE or absf(position_value.z) > WORLD_SIZE or absf(position_value.y) > 100.0 or health_value <= 0.0 or armor_value < 0.0 or armor_value > 100.0:
            return false
        if enemy_id == "Gatebreaker":
            if boss_is_defeated or health_value > 520.0 or phase_value < 1 or phase_value > 3:
                return false
            boss_present = true
        elif ["Ashbound_00", "Ashbound_01", "Ashbound_02", "Ashbound_03"].has(enemy_id):
            if health_value > 118.0:
                return false
            warden_count += 1
        else:
            return false
        enemy_ids[enemy_id] = true
    if warden_count != 4 - kill_value or boss_present == boss_is_defeated:
        return false

    var fallen_value: Variant = data.get("fallen_companion_slots")
    var companion_values: Variant = data.get("companions")
    if typeof(fallen_value) != TYPE_ARRAY or typeof(companion_values) != TYPE_ARRAY:
        return false
    if (fallen_value as Array).size() > SQUAD_SIZE or (companion_values as Array).size() > SQUAD_SIZE:
        return false
    var occupied_slots: Dictionary = {}
    for slot_value in fallen_value as Array:
        if not _is_integer_variant(slot_value):
            return false
        var slot := int(slot_value)
        if slot < 0 or slot >= SQUAD_SIZE or occupied_slots.has(slot):
            return false
        occupied_slots[slot] = "fallen"
    for companion_value in companion_values as Array:
        if typeof(companion_value) != TYPE_DICTIONARY:
            return false
        var companion_state: Dictionary = companion_value
        var raw_slot: Variant = companion_state.get("slot", null)
        if not companion_state.has("health") or not _is_integer_variant(raw_slot):
            return false
        var slot := int(raw_slot)
        var health_value := float(companion_state.get("health", 0.0))
        if slot < 0 or slot >= SQUAD_SIZE or occupied_slots.has(slot) or not is_finite(health_value) or health_value <= 0.0 or health_value > 155.0:
            return false
        occupied_slots[slot] = "alive"
    if occupied_slots.size() != SQUAD_SIZE:
        return false

    var pickup_values: Variant = data.get("shard_pickups")
    if typeof(pickup_values) != TYPE_ARRAY or (pickup_values as Array).size() > 128:
        return false
    for pickup_value in pickup_values as Array:
        if typeof(pickup_value) != TYPE_DICTIONARY:
            return false
        var pickup_state: Dictionary = pickup_value
        var raw_amount: Variant = pickup_state.get("amount", null)
        if not _is_integer_variant(raw_amount) or not pickup_state.has("position"):
            return false
        var amount := int(raw_amount)
        var pickup_position := _checkpoint_vector_from_array(pickup_state.get("position"))
        if amount <= 0 or amount > 50 or absf(pickup_position.x) > WORLD_SIZE or absf(pickup_position.z) > WORLD_SIZE or absf(pickup_position.y) > 100.0:
            return false
    return true

func _restore_checkpoint_data(data: Dictionary) -> void:
    kill_count = int(data["kill_count"])
    boss_defeated = bool(data["boss_defeated"])
    quest_complete = bool(data["quest_complete"])
    boss_intro_shown = kill_count >= 3
    ash_shard_count = int(data["ash_shard_count"])
    squad_order = int(data["squad_order"])
    squad_order_cooldown = 0.0
    fallen_companion_slots.clear()
    for slot_value in data["fallen_companion_slots"]:
        fallen_companion_slots.append(int(slot_value))
    fallen_companion_slots.sort()

    player.global_position = Vector3(ASH_SHRINE_POSITION.x, ground_height_at(ASH_SHRINE_POSITION.x, ASH_SHRINE_POSITION.y) + 0.1, ASH_SHRINE_POSITION.y)
    player.velocity = Vector3.ZERO
    player.health = clampf(float(data["player_health"]), 1.0, player.max_health)
    player.set("combat_stance", str(data["player_stance"]))
    player.set("combat_state", 0)
    player.set("attack_cooldown", 0.0)
    player.set("q_cooldown", 0.0)
    player.set("w_cooldown", 0.0)
    player.set("e_cooldown", 0.0)
    player.set("r_cooldown", 0.0)
    player.set("leap_cooldown", 0.0)
    player.set("stagger_time", 0.0)
    player.set("respawn_protection_time", 0.0)
    player.call("_update_respawn_guard_ring")
    player.call("cancel_click_move")
    player.call("clear_selected_enemy")

    var enemy_states: Dictionary = {}
    for state_value in data["enemies"]:
        var state: Dictionary = state_value
        enemy_states[str(state["id"])] = state
    for enemy_value in enemies.duplicate():
        var enemy := enemy_value as Node3D
        if enemy == null or not is_instance_valid(enemy):
            continue
        if not enemy_states.has(enemy.name):
            enemies.erase(enemy)
            enemy.queue_free()
            continue
        var state: Dictionary = enemy_states[enemy.name]
        enemy.global_position = _checkpoint_vector_from_array(state["position"])
        enemy.set("health", float(state["health"]))
        enemy.set("bleed_stacks", 0)
        enemy.set("bleed_time", 0.0)
        if bool(enemy.get("is_boss")):
            enemy.set("armor_gauge", float(state["armor"]))
            enemy.set("boss_phase", int(state["phase"]))
            enemy.set("boss_state", 0)
            enemy.set("boss_state_timer", 0.85)
            enemy.set("stagger_time", 0.0)
        else:
            enemy.set("attack_timer", 0.7)
            enemy.call("_cancel_minion_telegraph")

    var companion_states: Dictionary = {}
    for state_value in data["companions"]:
        var state: Dictionary = state_value
        companion_states[int(state["slot"])] = float(state["health"])
    for companion_value in companions.duplicate():
        var companion := companion_value as CharacterBody3D
        if companion == null or not is_instance_valid(companion):
            continue
        var slot: int = int(companion.get("formation_slot"))
        if not companion_states.has(slot):
            companions.erase(companion)
            companion.queue_free()
            continue
        var spawn_x := player.global_position.x + (-2.1 if slot == 0 else 2.1)
        var spawn_z := player.global_position.z + 2.7
        companion.global_position = Vector3(spawn_x, ground_height_at(spawn_x, spawn_z) + 0.1, spawn_z)
        companion.velocity = Vector3.ZERO
        companion.health = float(companion_states[slot])
        companion.attack_timer = 0.0
        companion.on_order_changed(squad_order)
        companion_states.erase(slot)
    for missing_slot_value in companion_states.keys():
        var missing_slot := int(missing_slot_value)
        var restored := CharacterBody3D.new()
        restored.name = "AshgateSentinel_%02d" % (missing_slot + 1)
        restored.set_script(ALLY_SCRIPT)
        restored.configure(self, player, missing_slot)
        var spawn_x := player.global_position.x + (-2.1 if missing_slot == 0 else 2.1)
        var spawn_z := player.global_position.z + 2.7
        restored.position = Vector3(spawn_x, ground_height_at(spawn_x, spawn_z) + 0.1, spawn_z)
        add_child(restored)
        companions.append(restored)
        restored.health = float(companion_states[missing_slot])
        restored.on_order_changed(squad_order)

    for pickup_value in ash_shard_pickups.duplicate():
        var pickup := pickup_value as Node3D
        if pickup != null and is_instance_valid(pickup):
            pickup.queue_free()
    ash_shard_pickups.clear()
    for pickup_value in data["shard_pickups"]:
        var pickup_state: Dictionary = pickup_value
        spawn_ash_shard_drop(_checkpoint_vector_from_array(pickup_state["position"]), int(pickup_state["amount"]))

func _checkpoint_vector_to_array(value: Vector3) -> Array[float]:
    return [value.x, value.y, value.z]

func _checkpoint_vector_from_array(value: Variant) -> Vector3:
    if typeof(value) != TYPE_ARRAY or (value as Array).size() != 3:
        return Vector3(INF, INF, INF)
    var components: Array = value
    for component in components:
        if (typeof(component) != TYPE_FLOAT and typeof(component) != TYPE_INT) or not is_finite(float(component)):
            return Vector3(INF, INF, INF)
    return Vector3(float(components[0]), float(components[1]), float(components[2]))

func spawn_ash_shard_drop(world_position: Vector3, amount: int = 1) -> Node3D:
    if amount <= 0:
        return null
    var pickup := Node3D.new()
    pickup.set_script(SHARD_PICKUP_SCRIPT)
    ash_shard_sequence += 1
    pickup.name = "AshShardPickup_%03d" % ash_shard_sequence
    var ground_y := ground_height_at(world_position.x, world_position.z)
    var spawn_position := Vector3(world_position.x, maxf(world_position.y, ground_y) + 0.12, world_position.z)
    pickup.call("configure", self, amount, spawn_position)
    add_child(pickup)
    ash_shard_pickups.append(pickup)
    return pickup

func collect_ash_shard(pickup: Node3D) -> void:
    if pickup == null or not is_instance_valid(pickup) or not ash_shard_pickups.has(pickup):
        return
    var amount := maxi(0, int(pickup.get("amount")))
    ash_shard_pickups.erase(pickup)
    ash_shard_count += amount
    _report_progress_autosave("جمعت شظايا الرماد: +%d  •  المجموع %d" % [amount, ash_shard_count], 2.3)

func _report_progress_autosave(message: String, duration: float = 2.5) -> bool:
    var saved := _write_checkpoint()
    if hud != null:
        var save_status := "حُفظ التقدم محلياً." if saved else "تعذر الحفظ؛ اقترب من المزار واضغط H."
        hud.show_message("%s  •  %s" % [message, save_status], duration)
    return saved

func register_companion_killed(companion: CharacterBody3D) -> void:
    if companion != null:
        var slot := int(companion.get("formation_slot"))
        if slot >= 0 and slot < SQUAD_SIZE and not fallen_companion_slots.has(slot):
            fallen_companion_slots.append(slot)
            fallen_companion_slots.sort()
    companions.erase(companion)
    if hud != null:
        hud.show_message("سقط أحد حراس سِخت؛ غيّر أمرك واضبط موقعك.", 2.5)

func register_enemy_killed(enemy: Node3D, is_boss: bool) -> void:
    spawn_ash_shard_drop(enemy.global_position, 5 if is_boss else 1)
    enemies.erase(enemy)
    if is_boss:
        boss_defeated = true
        _report_progress_autosave("سقط كاسر الختم. اقترب من شظية البوابة.", 3.5)
        return
    kill_count += 1
    var message := "تم تطهير الطريق (%d/3)." % kill_count if kill_count < 3 else "الطريق مفتوح. تقدّم إلى بوابة سِخت وواجه كاسر الختم."
    _report_progress_autosave(message, 3.0)

func update_quest_completion() -> void:
    if not game_started or quest_complete or player == null or kill_count < 3:
        return
    if boss_defeated and player.global_position.distance_to(Vector3(0.0, _terrain_height(0.0, -39.2) + 5.8, -39.2)) < 6.0:
        quest_complete = true
        _write_checkpoint()
        if hud != null:
            hud.show_victory()

func spawn_hit_effect(world_position: Vector3, effect_color: Color = Color("#55e9ff")) -> void:
    var effect := MeshInstance3D.new()
    var sphere := SphereMesh.new()
    sphere.radius = 0.36
    sphere.height = 0.72
    effect.mesh = sphere
    var glow_material := _material(Color(effect_color.r, effect_color.g, effect_color.b, 0.82), 0.2, effect_color, 1.6)
    glow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    effect.material_override = glow_material
    add_child(effect)
    effect.global_position = world_position
    var tween := create_tween()
    tween.tween_property(effect, "scale", Vector3(2.8, 2.8, 2.8), 0.22)
    tween.parallel().tween_property(glow_material, "albedo_color:a", 0.0, 0.24)
    tween.tween_callback(effect.queue_free)
