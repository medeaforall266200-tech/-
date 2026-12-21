extends CharacterBody3D

const USER_GLB_VISUALS = preload("res://scripts/art/user_glb_variant_visual.gd")

const MOVE_SPEED := 6.1
const MOVE_ACCEL := 19.0
const MAX_HEALTH := 155.0

var game_manager: Node
var leader: CharacterBody3D
var formation_slot := 0
var health := MAX_HEALTH
var attack_timer := 0.0
var animation_player: AnimationPlayer
var current_animation := ""
var hold_position := Vector3.ZERO
var visual_root: Node3D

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

func _physics_process(delta: float) -> void:
    if attack_timer > 0.0:
        attack_timer = maxf(0.0, attack_timer - delta)
    if game_manager == null or leader == null or not is_instance_valid(leader) or not game_manager.game_started:
        _stop_horizontal_motion(delta)
        _apply_gravity(delta)
        move_and_slide()
        return

    var order: int = game_manager.squad_order
    var target_range := 34.0 if order == 2 else 10.0
    var target: Node3D = game_manager.get_nearest_enemy_from(global_position, target_range)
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

func _formation_position() -> Vector3:
    var side := -1.0 if formation_slot == 0 else 1.0
    return leader.global_position + leader.global_basis.x * side * 2.0 + leader.global_basis.z * 2.5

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
