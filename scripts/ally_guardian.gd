extends CharacterBody3D

const USER_GLB_VISUALS = preload("res://scripts/art/user_glb_variant_visual.gd")

const MOVE_SPEED := 6.1
const MOVE_ACCEL := 19.0
const MAX_HEALTH := 155.0
const HOLD_ATTACK_RANGE := 2.55
const HOLD_ARRIVAL_RADIUS := 0.55

var game_manager: Node
var leader: CharacterBody3D
var formation_slot := 0
var health := MAX_HEALTH
var attack_timer := 0.0
var animation_player: AnimationPlayer
var current_animation := ""
var hold_position := Vector3.ZERO
var visual_root: Node3D
var hold_marker: MeshInstance3D

func configure(manager: Node, leader_body: CharacterBody3D, slot: int) -> void:
    game_manager = manager
    leader = leader_body
    formation_slot = slot

func _ready() -> void:
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.38
    capsule.height = 1.72
    var collision := CollisionShape3D.new()
    collision.shape = capsule
    collision.position.y = capsule.height * 0.5
    add_child(collision)
    hold_position = global_position
    _load_character_model()
    _add_oath_ring()
    _build_hold_marker()
    _play_animation("idle")

func _load_character_model() -> void:
    var variant_file: String = USER_GLB_VISUALS.ally_file(formation_slot)
    visual_root = USER_GLB_VISUALS.instantiate_variant(variant_file, "OathWarden_UserGLBVariant")
    if visual_root != null:
        visual_root.set_meta("gameplay_visual_role", "ashgate_ally")
        add_child(visual_root)
        animation_player = USER_GLB_VISUALS.find_animation_player(visual_root)
        if animation_player == null:
            push_error("User ally GLB has no AnimationPlayer: " + variant_file)
        return

    var path := "res://assets/characters/faris_guardian_animated.glb"
    if ResourceLoader.exists(path):
        var packed := load(path) as PackedScene
        if packed != null:
            visual_root = packed.instantiate() as Node3D
            if visual_root != null:
                visual_root.name = "OathWardenModel"
                visual_root.scale = Vector3.ONE * 0.76
                add_child(visual_root)
                var found := visual_root.find_children("*", "AnimationPlayer", true, false)
                if not found.is_empty():
                    animation_player = found[0] as AnimationPlayer
                return
    var fallback := MeshInstance3D.new()
    var mesh := CapsuleMesh.new()
    mesh.radius = 0.4
    mesh.height = 1.7
    fallback.mesh = mesh
    var material := StandardMaterial3D.new()
    material.albedo_color = Color("#769db1")
    material.emission_enabled = true
    material.emission = Color("#42cbe7")
    material.emission_energy_multiplier = 0.35
    fallback.material_override = material
    fallback.position.y = 0.85
    add_child(fallback)

func _add_oath_ring() -> void:
    var ring := MeshInstance3D.new()
    ring.name = "OathWardenMarker"
    var ring_mesh := TorusMesh.new()
    ring_mesh.inner_radius = 0.43
    ring_mesh.outer_radius = 0.56
    ring_mesh.rings = 16
    ring_mesh.ring_segments = 8
    ring.mesh = ring_mesh
    ring.position.y = 0.12
    var material := StandardMaterial3D.new()
    material.albedo_color = Color("#48c7df")
    material.emission_enabled = true
    material.emission = Color("#35cbe8")
    material.emission_energy_multiplier = 0.7
    material.roughness = 0.35
    ring.material_override = material
    add_child(ring)

func _build_hold_marker() -> void:
    if game_manager == null:
        return
    hold_marker = MeshInstance3D.new()
    hold_marker.name = "GuardianHoldPoint_%02d" % (formation_slot + 1)
    var ring_mesh := TorusMesh.new()
    ring_mesh.inner_radius = 0.68
    ring_mesh.outer_radius = 0.79
    ring_mesh.rings = 32
    ring_mesh.ring_segments = 8
    hold_marker.mesh = ring_mesh
    hold_marker.visible = false
    hold_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var material := StandardMaterial3D.new()
    material.albedo_color = Color(0.92, 0.69, 0.36, 0.78)
    material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.emission_enabled = true
    material.emission = Color("#eab45f")
    material.emission_energy_multiplier = 0.72
    hold_marker.material_override = material
    game_manager.add_child(hold_marker)

func _physics_process(delta: float) -> void:
    if attack_timer > 0.0:
        attack_timer = maxf(0.0, attack_timer - delta)
    if game_manager == null or leader == null or not is_instance_valid(leader) or not game_manager.game_started:
        _stop_horizontal_motion(delta)
        _apply_gravity(delta)
        move_and_slide()
        return

    var order: int = game_manager.squad_order
    if order == 1:
        _hold_order_step(delta)
        return
    if hold_marker != null:
        hold_marker.visible = false
    var target_range := 34.0 if order == 2 else 10.0
    var target: Node3D = game_manager.get_nearest_enemy_from(global_position, target_range)
    if order == 2:
        target = _focused_attack_target(target, target_range)
    var destination := global_position
    var should_move := false

    if target != null:
        var to_target := target.global_position - global_position
        to_target.y = 0.0
        if to_target.length() > 2.55:
            destination = target.global_position
            should_move = true
        else:
            _stop_horizontal_motion(delta)
            _attack_target(target)
    elif order == 0:
        destination = _formation_position()
        var to_formation := destination - global_position
        to_formation.y = 0.0
        should_move = to_formation.length() > 1.5

    if should_move:
        var direction := destination - global_position
        direction.y = 0.0
        if direction.length() > 0.05:
            direction = direction.normalized()
            velocity.x = move_toward(velocity.x, direction.x * MOVE_SPEED, MOVE_ACCEL * delta)
            velocity.z = move_toward(velocity.z, direction.z * MOVE_SPEED, MOVE_ACCEL * delta)
            rotation.y = lerp_angle(rotation.y, atan2(direction.x, direction.z), 1.0 - exp(-delta * 9.0))
            _play_locomotion_animation()
    else:
        _stop_horizontal_motion(delta)
        if attack_timer <= 0.0:
            _play_animation("idle")

    _apply_gravity(delta)
    move_and_slide()

func _hold_order_step(delta: float) -> void:
    if hold_marker != null:
        var ground_y := float(game_manager.call("ground_height_at", hold_position.x, hold_position.z))
        hold_marker.global_position = Vector3(hold_position.x, ground_y + 0.075, hold_position.z)
        hold_marker.visible = true

    var anchor_offset := hold_position - global_position
    anchor_offset.y = 0.0
    var threat: Node3D = game_manager.get_nearest_enemy_from(global_position, HOLD_ATTACK_RANGE) as Node3D
    if anchor_offset.length() <= HOLD_ARRIVAL_RADIUS and threat != null:
        _stop_horizontal_motion(delta)
        var toward_threat: Vector3 = threat.global_position - global_position
        toward_threat.y = 0.0
        if toward_threat.length() > 0.01:
            rotation.y = lerp_angle(rotation.y, atan2(toward_threat.x, toward_threat.z), 1.0 - exp(-delta * 9.0))
        if attack_timer <= 0.0:
            _attack_target(threat)
        else:
            _play_animation("idle")
    elif anchor_offset.length() > HOLD_ARRIVAL_RADIUS:
        var direction := anchor_offset.normalized()
        velocity.x = move_toward(velocity.x, direction.x * MOVE_SPEED, MOVE_ACCEL * delta)
        velocity.z = move_toward(velocity.z, direction.z * MOVE_SPEED, MOVE_ACCEL * delta)
        rotation.y = lerp_angle(rotation.y, atan2(direction.x, direction.z), 1.0 - exp(-delta * 9.0))
        _play_locomotion_animation()
    else:
        _stop_horizontal_motion(delta)
        if attack_timer <= 0.0:
            _play_animation("idle")

    _apply_gravity(delta)
    move_and_slide()

func _formation_position() -> Vector3:
    var side := -1.0 if formation_slot == 0 else 1.0
    return leader.global_position + leader.global_basis.x * side * 2.0 + leader.global_basis.z * 2.5

func _focused_attack_target(fallback: Node3D, max_distance: float) -> Node3D:
    if game_manager == null or leader == null or not is_instance_valid(leader) or int(game_manager.get("squad_order")) != 2:
        return fallback
    var selected := leader.get("selected_enemy") as Node3D
    if selected == null or not is_instance_valid(selected) or selected.is_queued_for_deletion():
        return fallback
    var enemy_values: Variant = game_manager.get("enemies")
    if typeof(enemy_values) != TYPE_ARRAY or not (enemy_values as Array).has(selected):
        return fallback
    var health_value: Variant = selected.get("health")
    if health_value == null or float(health_value) <= 0.0 or global_position.distance_to(selected.global_position) > max_distance:
        return fallback
    return selected

func _attack_target(target: Node3D) -> void:
    if attack_timer > 0.0 or not is_instance_valid(target) or target.is_queued_for_deletion():
        return
    attack_timer = 1.35
    _play_animation("slash")
    target.take_damage(14.0, global_position)
    game_manager.spawn_hit_effect(target.global_position + Vector3(0.0, 1.0, 0.0), Color("#58d9ec"))

func _stop_horizontal_motion(delta: float) -> void:
    velocity.x = move_toward(velocity.x, 0.0, MOVE_ACCEL * delta)
    velocity.z = move_toward(velocity.z, 0.0, MOVE_ACCEL * delta)

func _apply_gravity(delta: float) -> void:
    if not is_on_floor():
        velocity.y -= 20.0 * delta
    elif velocity.y < 0.0:
        velocity.y = -0.5

func take_damage(amount: float) -> void:
    health = maxf(0.0, health - amount)
    if health <= 0.0:
        if hold_marker != null:
            hold_marker.queue_free()
        if game_manager != null:
            game_manager.register_companion_killed(self)
        queue_free()

func on_order_changed(new_order: int) -> void:
    if new_order == 1:
        hold_position = global_position

func _play_locomotion_animation() -> void:
    if animation_player != null and animation_player.has_animation("Run"):
        _play_animation("run")
    else:
        _play_animation("walk")

func _play_animation(animation_hint: String) -> void:
    if animation_player == null:
        return
    if current_animation == animation_hint and animation_player.is_playing():
        return
    for animation_name in animation_player.get_animation_list():
        if animation_name.to_lower().contains(animation_hint.to_lower()):
            animation_player.play(animation_name)
            current_animation = animation_hint
            return
