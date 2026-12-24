extends CharacterBody3D

# Kain's combat states stay independent of imported animation names so a custom GLB can be added later.
enum CombatState { IDLE, MOVE, LEAP, ATTACK, PARRY, DASH, ULTIMATE, STAGGER }
const DIRECTION_INDICATOR_SCRIPT = preload("res://scripts/player_direction_indicator.gd")
const TARGET_MARKER_SCRIPT = preload("res://scripts/combat_target_marker.gd")

const CAPSULE_HEIGHT := 1.8
const BASIC_ATTACK_RANGE := 4.4
const BASIC_ATTACK_RANGE_FLOAT_EPSILON := 0.000001
const MOVE_SPEED := 7.2
const MOVE_ACCEL := 24.0
const GRAVITY := 20.0
const LEAP_SPEED := 10.8
const DASH_SPEED := 24.0
const CLICK_MOVE_STOP_RADIUS := 0.58
const CLICK_MOVE_RAY_DISTANCE := 260.0
const RESPAWN_PROTECTION_SECONDS := 1.8

var game_manager: Node
var health := 100.0
var max_health := 100.0
var attack_cooldown := 0.0
var q_cooldown := 0.0
var w_cooldown := 0.0
var e_cooldown := 0.0
var r_cooldown := 0.0
var leap_cooldown := 0.0
var action_animation_time := 0.0
var parry_time := 0.0
var dash_time := 0.0
var stagger_time := 0.0
var ultimate_hit_timer := 0.0
var ultimate_hits_left := 0
var dash_direction := Vector3.FORWARD
var current_animation := ""
var combat_state: CombatState = CombatState.IDLE
var combat_stance := "raid"
var visual_root: Node3D
var animation_player: AnimationPlayer
var direction_indicator: Node3D
var click_move_target := Vector3.ZERO
var click_move_active := false
var click_move_marker: Node3D
var click_move_marker_clock := 0.0
var selected_enemy: Node3D
var target_marker: Node3D
var respawn_protection_time := 0.0
var respawn_guard_ring: MeshInstance3D
var respawn_guard_material: StandardMaterial3D

func configure(manager: Node) -> void:
    game_manager = manager

func _ready() -> void:
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.42
    capsule.height = CAPSULE_HEIGHT
    var collision := CollisionShape3D.new()
    collision.shape = capsule
    collision.position.y = CAPSULE_HEIGHT * 0.5
    add_child(collision)
    _load_character_model()
    _build_direction_indicator()
    _build_click_move_marker()
    _build_target_marker()
    _build_respawn_guard_ring()
    _play_animation("idle")

func _build_respawn_guard_ring() -> void:
    respawn_guard_ring = MeshInstance3D.new()
    respawn_guard_ring.name = "RespawnProtectionRing"
    var ring_mesh := TorusMesh.new()
    ring_mesh.inner_radius = 0.56
    ring_mesh.outer_radius = 0.64
    ring_mesh.rings = 40
    ring_mesh.ring_segments = 8
    respawn_guard_ring.mesh = ring_mesh
    respawn_guard_ring.position = Vector3(0.0, 1.0, 0.0)
    respawn_guard_ring.rotation.x = PI * 0.5
    respawn_guard_ring.visible = false
    respawn_guard_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    respawn_guard_material = StandardMaterial3D.new()
    respawn_guard_material.albedo_color = Color(0.55, 0.88, 0.92, 0.68)
    respawn_guard_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    respawn_guard_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    respawn_guard_material.emission_enabled = true
    respawn_guard_material.emission = Color("#77d9de")
    respawn_guard_material.emission_energy_multiplier = 1.1
    respawn_guard_ring.material_override = respawn_guard_material
    add_child(respawn_guard_ring)

func _build_direction_indicator() -> void:
    direction_indicator = DIRECTION_INDICATOR_SCRIPT.new()
    direction_indicator.name = "KainFacingVectorIndicator"
    add_child(direction_indicator)

func _build_click_move_marker() -> void:
    var world_root := game_manager as Node3D
    if world_root == null:
        return
    click_move_marker = Node3D.new()
    click_move_marker.name = "ClickMoveDestinationMarker"
    click_move_marker.visible = false
    var ring_instance := MeshInstance3D.new()
    ring_instance.name = "CopperDestinationRing"
    var ring := TorusMesh.new()
    ring.inner_radius = 0.42
    ring.outer_radius = 0.53
    ring.rings = 32
    ring.ring_segments = 8
    ring_instance.mesh = ring
    ring_instance.rotation.x = PI * 0.5
    var material := StandardMaterial3D.new()
    material.albedo_color = Color(0.78, 0.48, 0.28, 0.82)
    material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.emission_enabled = true
    material.emission = Color("#f0a76a")
    material.emission_energy_multiplier = 0.9
    ring_instance.material_override = material
    click_move_marker.add_child(ring_instance)
    world_root.add_child(click_move_marker)

func _build_target_marker() -> void:
    var world_root := game_manager as Node3D
    if world_root == null:
        return
    target_marker = TARGET_MARKER_SCRIPT.new() as Node3D
    if target_marker == null:
        return
    target_marker.name = "SelectedEnemyTargetMarker"
    target_marker.call("configure", game_manager)
    world_root.add_child(target_marker)

func request_target_selection(screen_position: Vector2) -> bool:
    if game_manager == null or not is_inside_tree():
        return false
    var camera := game_manager.get("camera") as Camera3D
    if camera == null:
        return false
    var ray_origin := camera.project_ray_origin(screen_position)
    var ray_end := ray_origin + camera.project_ray_normal(screen_position) * CLICK_MOVE_RAY_DISTANCE
    var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
    query.exclude = _target_selection_excluded_rids()
    query.collide_with_areas = false
    var hit := get_world_3d().direct_space_state.intersect_ray(query)
    if not hit.is_empty():
        var candidate := hit.get("collider") as Node3D
        var enemies: Array = game_manager.get("enemies")
        if candidate != null and enemies.has(candidate):
            return set_selected_enemy(candidate)
    set_selected_enemy(null)
    return false

func _target_selection_excluded_rids() -> Array[RID]:
    var excluded: Array[RID] = [get_rid()]
    var actors: Array = game_manager.get("companions")
    for actor in actors:
        if is_instance_valid(actor) and actor is CollisionObject3D:
            excluded.append((actor as CollisionObject3D).get_rid())
    return excluded

func set_selected_enemy(target: Node3D) -> bool:
    if target != null:
        if not is_instance_valid(target) or target.is_queued_for_deletion():
            return false
        var enemies: Array = game_manager.get("enemies")
        if not enemies.has(target):
            return false
    if selected_enemy == target:
        return target != null
    selected_enemy = target
    if target_marker != null:
        target_marker.call("set_target", target)
    if game_manager != null and game_manager.get("hud") != null:
        game_manager.get("hud").set_target_enemy(target)
    return true

func clear_selected_enemy() -> void:
    set_selected_enemy(null)

func cycle_target(direction: int = 1) -> Node3D:
    if game_manager == null:
        return null
    var enemies: Array = game_manager.get("enemies")
    var candidates: Array[Node3D] = []
    for enemy_value in enemies:
        var candidate := enemy_value as Node3D
        if candidate == null or not is_instance_valid(candidate) or candidate.is_queued_for_deletion():
            continue
        var candidate_health = candidate.get("health")
        if candidate_health != null and float(candidate_health) <= 0.0:
            continue
        candidates.append(candidate)
    if candidates.is_empty():
        set_selected_enemy(null)
        return null

    var next_target: Node3D
    var current_index := candidates.find(selected_enemy)
    if current_index < 0:
        var closest_distance_squared := INF
        for candidate in candidates:
            var distance_squared := global_position.distance_squared_to(candidate.global_position)
            if distance_squared < closest_distance_squared:
                closest_distance_squared = distance_squared
                next_target = candidate
    else:
        var step := 1 if direction >= 0 else -1
        var next_index := posmod(current_index + step, candidates.size())
        next_target = candidates[next_index]
    set_selected_enemy(next_target)
    return next_target

func request_click_move(screen_position: Vector2) -> bool:
    if game_manager == null or not is_inside_tree():
        return false
    var camera := game_manager.get("camera") as Camera3D
    if camera == null:
        return false
    var ray_origin := camera.project_ray_origin(screen_position)
    var ray_end := ray_origin + camera.project_ray_normal(screen_position) * CLICK_MOVE_RAY_DISTANCE
    var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
    query.exclude = _click_move_excluded_rids()
    query.collide_with_areas = false
    var hit := get_world_3d().direct_space_state.intersect_ray(query)
    if hit.is_empty():
        return false
    return set_click_move_destination(hit.position)

func _click_move_excluded_rids() -> Array[RID]:
    var excluded: Array[RID] = [get_rid()]
    for collection_name in ["enemies", "companions"]:
        var actors: Array = game_manager.get(collection_name)
        for actor in actors:
            if is_instance_valid(actor) and actor is CollisionObject3D:
                excluded.append((actor as CollisionObject3D).get_rid())
    return excluded

func set_click_move_destination(destination: Vector3) -> bool:
    if game_manager == null:
        return false
    var horizontal_distance := Vector2(destination.x - global_position.x, destination.z - global_position.z).length()
    if horizontal_distance <= 0.18:
        cancel_click_move()
        return true
    click_move_target = destination
    if game_manager.has_method("ground_height_at"):
        click_move_target.y = game_manager.ground_height_at(destination.x, destination.z)
    click_move_active = true
    if click_move_marker != null:
        click_move_marker.global_position = Vector3(click_move_target.x, click_move_target.y + 0.065, click_move_target.z)
        click_move_marker.visible = true
        click_move_marker.scale = Vector3.ONE * 1.16
        var pulse := create_tween()
        pulse.tween_property(click_move_marker, "scale", Vector3.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
    return true

func cancel_click_move() -> void:
    click_move_active = false
    if click_move_marker != null:
        click_move_marker.visible = false

func _load_character_model() -> void:
    # These legacy meshes are temporary visual stand-ins until the user's Kain GLB is ready.
    var candidates := [
        "res://assets/characters/kain_twin_blades_animated.glb",
        "res://assets/characters/kain_twin_blades_rigged.glb",
        "res://assets/characters/kain_twin_blades.glb",
        "res://assets/characters/faris_guardian_animated.glb",
        "res://assets/characters/faris_guardian_rigged.glb",
        "res://assets/characters/faris_guardian.glb"
    ]
    for path in candidates:
        if ResourceLoader.exists(path):
            var packed := load(path) as PackedScene
            if packed != null:
                visual_root = packed.instantiate() as Node3D
                if visual_root != null:
                    visual_root.name = "KainModel" if path.contains("kain_") else "KainVisualPlaceholder"
                    # The legacy placeholder is 1 m tall; custom Kain GLBs should be authored at 1.8 m.
                    visual_root.scale = Vector3.ONE * (1.0 if path.contains("kain_") else 1.8)
                    add_child(visual_root)
                    animation_player = _find_animation_player(visual_root)
                    return
    var fallback := MeshInstance3D.new()
    var capsule_mesh := CapsuleMesh.new()
    capsule_mesh.radius = 0.43
    capsule_mesh.height = 1.85
    fallback.mesh = capsule_mesh
    var material := StandardMaterial3D.new()
    material.albedo_color = Color("#29242b")
    material.roughness = 0.62
    material.emission_enabled = true
    material.emission = Color("#b34c4c")
    material.emission_energy_multiplier = 0.22
    fallback.material_override = material
    fallback.position.y = 0.93
    add_child(fallback)

func _find_animation_player(root: Node) -> AnimationPlayer:
    var found := root.find_children("*", "AnimationPlayer", true, false)
    if found.size() > 0:
        return found[0] as AnimationPlayer
    return null

func _physics_process(delta: float) -> void:
    attack_cooldown = maxf(0.0, attack_cooldown - delta)
    q_cooldown = maxf(0.0, q_cooldown - delta)
    w_cooldown = maxf(0.0, w_cooldown - delta)
    e_cooldown = maxf(0.0, e_cooldown - delta)
    r_cooldown = maxf(0.0, r_cooldown - delta)
    leap_cooldown = maxf(0.0, leap_cooldown - delta)
    respawn_protection_time = maxf(0.0, respawn_protection_time - delta)
    _update_respawn_guard_ring()
    if direction_indicator != null:
        direction_indicator.set_dash_active(dash_time > 0.0)
    action_animation_time = maxf(0.0, action_animation_time - delta)
    parry_time = maxf(0.0, parry_time - delta)
    stagger_time = maxf(0.0, stagger_time - delta)
    if selected_enemy != null and (not is_instance_valid(selected_enemy) or selected_enemy.is_queued_for_deletion()):
        set_selected_enemy(null)

    if game_manager == null or not game_manager.game_started:
        _apply_gravity(delta)
        velocity.x = move_toward(velocity.x, 0.0, MOVE_ACCEL * delta)
        velocity.z = move_toward(velocity.z, 0.0, MOVE_ACCEL * delta)
        move_and_slide()
        return

    var input_direction := Vector3(
        Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
        0.0,
        Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
    ).normalized()
    var movement_speed_scale := 1.0
    if input_direction.length() > 0.08:
        cancel_click_move()
    elif click_move_active:
        var target_offset := click_move_target - global_position
        target_offset.y = 0.0
        var target_distance := target_offset.length()
        if target_distance <= CLICK_MOVE_STOP_RADIUS:
            cancel_click_move()
        else:
            input_direction = target_offset / target_distance
            var braking_distance := maxf(target_distance - CLICK_MOVE_STOP_RADIUS * 0.35, 0.0)
            var desired_speed := minf(MOVE_SPEED, sqrt(2.0 * MOVE_ACCEL * braking_distance))
            movement_speed_scale = desired_speed / MOVE_SPEED
    if click_move_marker != null and click_move_active:
        click_move_marker_clock += delta
        click_move_marker.rotation.y += delta * 0.72
        click_move_marker.global_position.y = click_move_target.y + 0.065 + sin(click_move_marker_clock * 4.0) * 0.018

    if stagger_time > 0.0:
        combat_state = CombatState.STAGGER
        _move_normally(input_direction, delta, movement_speed_scale)
        _play_animation("stagger")
        return

    if dash_time > 0.0:
        dash_time = maxf(0.0, dash_time - delta)
        velocity.x = dash_direction.x * DASH_SPEED
        velocity.z = dash_direction.z * DASH_SPEED
        _apply_gravity(delta)
        move_and_slide()
        combat_state = CombatState.DASH
        _play_animation("dash")
        if dash_time <= 0.0:
            _resolve_dash_shadow()
        return

    if ultimate_hits_left > 0:
        _move_normally(input_direction, delta, 0.3)
        ultimate_hit_timer -= delta
        if ultimate_hit_timer <= 0.0:
            _perform_ultimate_hit()
        combat_state = CombatState.ULTIMATE
        _play_animation("attack")
        return

    _move_normally(input_direction, delta, movement_speed_scale)
    _update_locomotion_state(input_direction)

    if Input.is_action_just_pressed("leap"):
        _gate_leap()
    elif Input.is_action_just_pressed("ability_q"):
        _crescent_cleave()
    elif Input.is_action_just_pressed("ability_w"):
        _ward_parry()
    elif Input.is_action_just_pressed("ability_e"):
        _phantom_dash(input_direction)
    elif Input.is_action_just_pressed("ability_r"):
        _twin_tempest()
    elif Input.is_action_just_pressed("attack"):
        _basic_attack()
    elif Input.is_action_just_pressed("stance_toggle"):
        _toggle_stance()
    elif Input.is_action_just_pressed("interact"):
        game_manager.handle_interaction()
    elif Input.is_action_just_pressed("save_checkpoint"):
        game_manager.save_checkpoint_at_shrine()
    elif Input.is_action_just_pressed("revive_guardian"):
        game_manager.revive_guardian_at_shrine()

func _move_normally(input_direction: Vector3, delta: float, speed_scale: float = 1.0) -> void:
    var target_speed := MOVE_SPEED * speed_scale
    velocity.x = move_toward(velocity.x, input_direction.x * target_speed, MOVE_ACCEL * delta)
    velocity.z = move_toward(velocity.z, input_direction.z * target_speed, MOVE_ACCEL * delta)
    _apply_gravity(delta)
    move_and_slide()
    if input_direction.length() > 0.08:
        rotation.y = lerp_angle(rotation.y, atan2(input_direction.x, input_direction.z), 1.0 - exp(-delta * 12.0))

func _apply_gravity(delta: float) -> void:
    if not is_on_floor():
        velocity.y -= GRAVITY * delta
    elif velocity.y < 0.0:
        velocity.y = -0.5

func _update_locomotion_state(input_direction: Vector3) -> void:
    if action_animation_time > 0.0:
        return
    if input_direction.length() > 0.08:
        combat_state = CombatState.MOVE
        _play_animation("walk")
    else:
        combat_state = CombatState.IDLE
        _play_animation("idle")

func request_basic_attack() -> void:
    _basic_attack()

func _basic_attack() -> void:
    if attack_cooldown > 0.0:
        return
    attack_cooldown = 0.48
    action_animation_time = 0.32
    combat_state = CombatState.ATTACK
    _play_animation("slash")
    var target: Node3D
    var selected_target_is_far := false
    if selected_enemy != null and is_instance_valid(selected_enemy) and not selected_enemy.is_queued_for_deletion():
        if global_position.distance_to(selected_enemy.global_position) <= BASIC_ATTACK_RANGE + BASIC_ATTACK_RANGE_FLOAT_EPSILON:
            target = selected_enemy
            var toward_target := target.global_position - global_position
            toward_target.y = 0.0
            if toward_target.length() > 0.001:
                rotation.y = atan2(toward_target.x, toward_target.z)
        else:
            selected_target_is_far = true
    else:
        if selected_enemy != null:
            set_selected_enemy(null)
        target = game_manager.get_nearest_enemy(BASIC_ATTACK_RANGE + BASIC_ATTACK_RANGE_FLOAT_EPSILON)
    if game_manager.combat_presentation != null:
        var facing := -global_transform.basis.z.normalized()
        game_manager.combat_presentation.spawn_slash(global_position + facing * 0.72 + Vector3(0.0, 1.0, 0.0), rotation.y)
        game_manager.combat_presentation.play_sound("swing", global_position, -3.0)
    if target != null:
        _damage_target(target, 30.0, 0.0)
        game_manager.spawn_hit_effect(target.global_position + Vector3(0.0, 1.0, 0.0), Color("#d68a53"))
        if game_manager.combat_presentation != null:
            game_manager.combat_presentation.play_sound("impact", target.global_position, -6.0)
    elif game_manager.hud != null:
        var message := "الهدف المحدد خارج مدى الضربة." if selected_target_is_far else "مفيش عدو قريب من مدى الضربة."
        game_manager.hud.show_message(message, 1.2)

func _crescent_cleave() -> void:
    if q_cooldown > 0.0:
        return
    q_cooldown = 5.0 if combat_stance == "raid" else 4.2
    action_animation_time = 0.48
    combat_state = CombatState.ATTACK
    _play_animation("slash")
    var facing := -global_transform.basis.z.normalized()
    if game_manager.combat_presentation != null:
        game_manager.combat_presentation.spawn_slash(global_position + facing * 0.88 + Vector3(0.0, 1.0, 0.0), rotation.y, 1.35, Color("#f28b75"))
        game_manager.combat_presentation.play_sound("swing", global_position, -2.0)
    var hit_count := 0
    for target in game_manager.enemies.duplicate():
        if not is_instance_valid(target) or target.is_queued_for_deletion():
            continue
        var offset: Vector3 = target.global_position - global_position
        offset.y = 0.0
        var distance: float = offset.length()
        var allowed_distance := 8.0 if combat_stance == "raid" else 6.4
        if distance <= allowed_distance and (distance < 0.01 or facing.dot(offset.normalized()) >= -0.08):
            var damage := 48.0 if combat_stance == "raid" else 40.0
            _damage_target(target, damage, 4.0)
            if target.has_method("apply_bleed"):
                target.apply_bleed(2, 4.0)
            game_manager.spawn_hit_effect(target.global_position + Vector3(0.0, 1.05, 0.0), Color("#d74d61"))
            hit_count += 1
    if hit_count > 0 and game_manager.combat_presentation != null:
        game_manager.combat_presentation.play_sound("impact", global_position, -7.0)
    if hit_count == 0 and game_manager.hud != null:
        game_manager.hud.show_message("الهلال القاطع لم يصب أحداً.", 1.4)

func _ward_parry() -> void:
    if w_cooldown > 0.0:
        return
    w_cooldown = 3.6
    parry_time = 0.55
    action_animation_time = parry_time
    combat_state = CombatState.PARRY
    _play_animation("parry")
    if game_manager.combat_presentation != null:
        game_manager.combat_presentation.spawn_parry(global_position + Vector3(0.0, 1.05, 0.0))
    if game_manager.hud != null:
        game_manager.hud.show_message("صدّ Ward نشط — التوقيت الجيد يعكس الضربة.", 1.2)

func _phantom_dash(input_direction: Vector3) -> void:
    if e_cooldown > 0.0:
        return
    e_cooldown = 5.0 if combat_stance == "raid" else 3.8
    dash_direction = input_direction if input_direction.length() > 0.08 else -global_transform.basis.z.normalized()
    dash_time = 0.24
    action_animation_time = 0.42
    combat_state = CombatState.DASH
    game_manager.spawn_hit_effect(global_position + Vector3(0.0, 0.85, 0.0), Color("#ba5372"))
    if game_manager.combat_presentation != null:
        game_manager.combat_presentation.spawn_dash_afterimage(visual_root, dash_direction)
        game_manager.combat_presentation.play_sound("teleport", global_position, -8.0)

func _resolve_dash_shadow() -> void:
    game_manager.spawn_hit_effect(global_position + Vector3(0.0, 0.85, 0.0), Color("#e2a35e"))
    var target: Node3D = game_manager.get_nearest_enemy_from(global_position, 3.2)
    if target != null:
        _damage_target(target, 24.0, 8.0)
        if game_manager.hud != null:
            game_manager.hud.show_message("ظل الاندفاع أصاب الهدف وكسر توازنه.", 1.2)

func _twin_tempest() -> void:
    if r_cooldown > 0.0:
        return
    r_cooldown = 18.0
    ultimate_hits_left = 5
    ultimate_hit_timer = 0.0
    action_animation_time = 1.15
    combat_state = CombatState.ULTIMATE
    _play_animation("ultimate")
    if game_manager.combat_presentation != null:
        game_manager.combat_presentation.spawn_slash(global_position + Vector3(0.0, 1.1, 0.0), rotation.y, 1.5, Color("#ff9c69"))
        game_manager.combat_presentation.play_sound("darkness", global_position, -5.0)
    if game_manager.hud != null:
        game_manager.hud.show_message("العاصفة المزدوجة! اضغط الهجمات المتتابعة على الخصم.", 1.4)

func _perform_ultimate_hit() -> void:
    ultimate_hit_timer = 0.17
    ultimate_hits_left -= 1
    var hit_any := false
    for target in game_manager.enemies.duplicate():
        if not is_instance_valid(target) or target.is_queued_for_deletion():
            continue
        if global_position.distance_to(target.global_position) <= 8.2:
            _damage_target(target, 22.0, 13.0)
            game_manager.spawn_hit_effect(target.global_position + Vector3(0.0, 1.1, 0.0), Color("#ff8a56"))
            hit_any = true
    if hit_any and e_cooldown > 0.0:
        e_cooldown = maxf(0.0, e_cooldown - 0.7)
    if ultimate_hits_left <= 0:
        combat_state = CombatState.IDLE
        action_animation_time = 0.0

func _gate_leap() -> void:
    if leap_cooldown > 0.0 or not is_on_floor():
        return
    leap_cooldown = 2.7
    velocity.y = LEAP_SPEED
    action_animation_time = 0.52
    combat_state = CombatState.LEAP
    _play_animation("leap")
    if game_manager.hud != null:
        game_manager.hud.show_message("قفزة البوابة — اعبر الشقوق والحواف المنخفضة.", 1.0)

func _damage_target(target: Node3D, amount: float, armor_break: float, damage_tint: Color = Color("#ffe0a6")) -> void:
    if not target.has_method("take_damage"):
        return
    var health_before: Variant = target.get("health")
    target.take_damage(amount, global_position, armor_break)
    if health_before != null:
        _show_damage_feedback(target, float(health_before), damage_tint)

func _show_damage_feedback(target: Node3D, health_before: float, tint: Color, prefix: String = "") -> float:
    if target == null or not is_instance_valid(target) or game_manager == null:
        return 0.0
    var health_after: Variant = target.get("health")
    if health_after == null:
        return 0.0
    var actual_damage := maxf(0.0, health_before - float(health_after))
    if actual_damage > 0.0 and game_manager.combat_presentation != null:
        game_manager.combat_presentation.spawn_damage_number(actual_damage, target.global_position + Vector3(0.0, 1.95, 0.0), tint, prefix)
    return actual_damage

func take_damage(amount: float) -> void:
    if respawn_protection_time > 0.0:
        return
    if parry_time > 0.0:
        var attacker: Node3D = game_manager.get_nearest_enemy(3.6)
        if attacker != null and attacker.has_method("take_damage"):
            _damage_target(attacker, amount * 1.4, 9.0, Color("#f5d69e"))
        game_manager.spawn_hit_effect(global_position + Vector3(0.0, 1.0, 0.0), Color("#e5bd70"))
        if game_manager.combat_presentation != null:
            game_manager.combat_presentation.spawn_parry(global_position + Vector3(0.0, 1.05, 0.0))
            game_manager.combat_presentation.play_sound("block", global_position, -2.0)
        if game_manager.hud != null:
            game_manager.hud.show_message("صدّ مثالي! انعكست الضربة.", 1.1)
        parry_time = 0.0
        return
    var health_before := health
    health = maxf(0.0, health - amount)
    var actual_damage := _show_damage_feedback(self, health_before, Color("#ff7180"), "-")
    if actual_damage > 0.0 and game_manager.hud != null:
        game_manager.hud.call("show_player_damage_feedback", actual_damage, max_health)
    stagger_time = 0.22
    if health <= 0.0:
        health = max_health
        global_position = Vector3(0.0, game_manager.ground_height_at(0.0, 27.0) + 0.15, 27.0)
        velocity = Vector3.ZERO
        stagger_time = 0.0
        parry_time = 0.0
        action_animation_time = 0.0
        combat_state = CombatState.IDLE
        cancel_click_move()
        set_selected_enemy(null)
        respawn_protection_time = RESPAWN_PROTECTION_SECONDS
        _update_respawn_guard_ring()
        game_manager.call("_report_progress_autosave", "عادت شظية الختم وأنقذتك. حماية مؤقتة 1.8 ثانية — أعد تموضعك.", 3.0)

func _update_respawn_guard_ring() -> void:
    if respawn_guard_ring == null or not is_instance_valid(respawn_guard_ring):
        return
    var protected := respawn_protection_time > 0.0
    respawn_guard_ring.visible = protected
    if not protected:
        respawn_guard_ring.scale = Vector3.ONE
        return
    var elapsed := RESPAWN_PROTECTION_SECONDS - respawn_protection_time
    var pulse := 1.0 + sin(elapsed * 11.0) * 0.035
    respawn_guard_ring.scale = Vector3.ONE * pulse
    var remaining := clampf(respawn_protection_time / RESPAWN_PROTECTION_SECONDS, 0.0, 1.0)
    respawn_guard_material.albedo_color.a = 0.48 + remaining * 0.24
    respawn_guard_material.emission_energy_multiplier = 0.75 + remaining * 0.55

func _toggle_stance() -> void:
    if not game_manager.is_player_in_camp():
        if game_manager.hud != null:
            game_manager.hud.show_message("تغيير الوضع متاح داخل المخيم الآمن فقط.", 1.6)
        return
    combat_stance = "duel" if combat_stance == "raid" else "raid"
    if game_manager.hud != null:
        var stance_label := "المبارزة" if combat_stance == "duel" else "الغارة"
        game_manager.hud.show_message("وضع القتال: %s." % stance_label, 1.6)

func _play_animation(animation_hint: String) -> void:
    if animation_player == null:
        return
    if current_animation == animation_hint and animation_player.is_playing():
        return
    var names := animation_player.get_animation_list()
    for animation_name in names:
        if animation_name.to_lower().contains(animation_hint.to_lower()):
            animation_player.play(animation_name)
            current_animation = animation_hint
            return
