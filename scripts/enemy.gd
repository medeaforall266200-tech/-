extends CharacterBody3D

const USER_GLB_VISUALS = preload("res://scripts/art/user_glb_variant_visual.gd")

enum BossState { HUNT, TELEGRAPH, STRIKE, RECOVERY, STAGGER }

const MINION_ATTACK_RANGE := 2.1
const MINION_TELEGRAPH_SECONDS := 0.58
const MINION_STRIKE_RADIUS := 1.25
const MINION_COOLDOWN_AFTER_STRIKE := 1.32
const BOSS_TELEGRAPH_PHASE_ONE_SECONDS := 1.05
const BOSS_TELEGRAPH_LATER_SECONDS := 0.8

var game_manager: Node
var player: CharacterBody3D
var is_boss := false
var health := 120.0
var max_health := 120.0
var armor_gauge := 100.0
var move_speed := 3.1
var attack_timer := 0.7
var boss_state: BossState = BossState.HUNT
var boss_state_timer := 0.0
var boss_attack_kind := "gate_slam"
var boss_attack_origin := Vector3.ZERO
var boss_phase := 1
var stagger_time := 0.0
var bleed_stacks := 0
var bleed_time := 0.0
var animation_player: AnimationPlayer
var current_animation := ""
var visual_root: Node3D
var telegraph_marker: AnimatedSprite3D
var minion_warning_ring: MeshInstance3D
var boss_warning_ring: MeshInstance3D
var minion_telegraph_time := 0.0
var minion_attack_target: CharacterBody3D
var minion_attack_center := Vector3.ZERO
var spawn_position := Vector3.ZERO
var visual_variant_index := 0

func configure(manager: Node, target: CharacterBody3D, boss: bool, requested_variant_index: int = 0) -> void:
    game_manager = manager
    player = target
    is_boss = boss
    visual_variant_index = requested_variant_index
    max_health = 520.0 if boss else 118.0
    health = max_health
    armor_gauge = 100.0 if boss else 0.0
    move_speed = 2.55 if boss else 3.25

func _ready() -> void:
    spawn_position = global_position
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.62 if is_boss else 0.42
    capsule.height = 2.45 if is_boss else 1.8
    var collision := CollisionShape3D.new()
    collision.shape = capsule
    collision.position.y = capsule.height * 0.5
    add_child(collision)
    _load_model()
    _create_telegraph()
    _play_animation("idle")

func _load_model() -> void:
    if not is_boss:
        var variant_file: String = USER_GLB_VISUALS.enemy_file(visual_variant_index)
        visual_root = USER_GLB_VISUALS.instantiate_variant(variant_file)
        if visual_root != null:
            visual_root.set_meta("gameplay_visual_role", "enemy_minion")
            add_child(visual_root)
            animation_player = USER_GLB_VISUALS.find_animation_player(visual_root)
            if animation_player == null:
                push_error("User enemy GLB has no AnimationPlayer: " + variant_file)
            return

    # Legacy meshes remain temporary stand-ins until production GLB assets are supplied.
    var candidates := [
        "res://assets/creatures/ashbound_gatebreaker_animated.glb",
        "res://assets/creatures/ashbound_gatebreaker_rigged.glb",
        "res://assets/creatures/ashbound_gatebreaker.glb",
        "res://assets/creatures/kharaz_revenant_animated.glb",
        "res://assets/creatures/kharaz_revenant_rigged.glb",
        "res://assets/creatures/kharaz_revenant.glb"
    ]
    for path in candidates:
        if ResourceLoader.exists(path):
            var packed := load(path) as PackedScene
            if packed != null:
                visual_root = packed.instantiate() as Node3D
                if visual_root != null:
                    visual_root.name = "SekhtGatebreakerModel" if path.contains("ashbound_") else "AshboundVisualPlaceholder"
                    var uses_new_asset: bool = path.contains("ashbound_")
                    var visual_scale := 1.0 if uses_new_asset and is_boss else (0.78 if uses_new_asset else (2.45 if is_boss else 1.8))
                    visual_root.scale = Vector3.ONE * visual_scale
                    add_child(visual_root)
                    animation_player = _find_animation_player(visual_root)
                    return
    var fallback := MeshInstance3D.new()
    var mesh := CapsuleMesh.new()
    mesh.radius = 0.62 if is_boss else 0.42
    mesh.height = 2.35 if is_boss else 1.8
    fallback.mesh = mesh
    var material := StandardMaterial3D.new()
    material.albedo_color = Color("#28232a") if is_boss else Color("#555052")
    material.roughness = 0.66
    material.emission_enabled = true
    material.emission = Color("#a94845")
    material.emission_energy_multiplier = 0.42 if is_boss else 0.18
    fallback.material_override = material
    fallback.position.y = mesh.height * 0.5
    add_child(fallback)

func _create_telegraph() -> void:
    if game_manager == null or game_manager.combat_presentation == null:
        return
    telegraph_marker = game_manager.combat_presentation.make_telegraph_sprite()
    if telegraph_marker == null:
        return
    telegraph_marker.name = "SekhtBossAttackTelegraph" if is_boss else "AshboundMinionAttackTelegraph"
    telegraph_marker.visible = false
    if is_boss:
        add_child(telegraph_marker)
    else:
        game_manager.add_child(telegraph_marker)
    var ring_name := "BossStrikeRadiusOutline" if is_boss else "MinionStrikeRadiusOutline"
    var ring_radius := 3.35 if is_boss else MINION_STRIKE_RADIUS
    var ring_tint := Color("#ffd080") if is_boss else Color(1.0, 0.28, 0.34)
    var ring_emission := Color("#ffd080") if is_boss else Color("#ff334e")
    var warning_ring := game_manager.combat_presentation.call("make_ground_warning_ring", ring_name, ring_radius, ring_tint, ring_emission) as MeshInstance3D
    if warning_ring != null:
        game_manager.add_child(warning_ring)
        if is_boss:
            boss_warning_ring = warning_ring
        else:
            minion_warning_ring = warning_ring

func _find_animation_player(root: Node) -> AnimationPlayer:
    var found := root.find_children("*", "AnimationPlayer", true, false)
    if found.size() > 0:
        return found[0] as AnimationPlayer
    return null

func _physics_process(delta: float) -> void:
    if game_manager == null or player == null or not game_manager.game_started:
        _apply_gravity(delta)
        velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
        velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)
        move_and_slide()
        return

    bleed_time = maxf(0.0, bleed_time - delta)
    if bleed_time <= 0.0:
        bleed_stacks = 0
    if bleed_stacks > 0 and Engine.get_physics_frames() % 20 == 0:
        var health_before_bleed := health
        health = maxf(0.0, health - float(bleed_stacks) * 0.45)
        var actual_bleed_damage := health_before_bleed - health
        if actual_bleed_damage > 0.0 and game_manager.combat_presentation != null:
            game_manager.combat_presentation.spawn_damage_number(actual_bleed_damage, global_position + Vector3(0.0, 1.95, 0.0), Color("#f07883"), "−", true)
        if health <= 0.0:
            _die()
            return

    if is_boss:
        _boss_step(delta)
    else:
        _minion_step(delta)

func _minion_step(delta: float) -> void:
    attack_timer = maxf(0.0, attack_timer - delta)
    if minion_telegraph_time > 0.0:
        _advance_minion_telegraph(delta)
        _apply_gravity(delta)
        move_and_slide()
        return
    var combat_target := _get_combat_target()
    var offset := combat_target.global_position - global_position
    offset.y = 0.0
    var distance := offset.length()
    if distance > MINION_ATTACK_RANGE and distance < 26.0:
        var direction := offset.normalized()
        velocity.x = move_toward(velocity.x, direction.x * move_speed, 13.0 * delta)
        velocity.z = move_toward(velocity.z, direction.z * move_speed, 13.0 * delta)
        rotation.y = lerp_angle(rotation.y, atan2(direction.x, direction.z), 1.0 - exp(-delta * 7.0))
        _play_locomotion_animation()
    else:
        velocity.x = move_toward(velocity.x, 0.0, 15.0 * delta)
        velocity.z = move_toward(velocity.z, 0.0, 15.0 * delta)
        _play_animation("idle")
        if distance <= MINION_ATTACK_RANGE and attack_timer <= 0.0:
            _begin_minion_telegraph(combat_target)
    _apply_gravity(delta)
    move_and_slide()

func _begin_minion_telegraph(target: CharacterBody3D) -> void:
    if target == null or not is_instance_valid(target) or target.is_queued_for_deletion():
        return
    minion_attack_target = target
    minion_attack_center = target.global_position
    minion_attack_center.y = float(game_manager.call("ground_height_at", minion_attack_center.x, minion_attack_center.z))
    minion_telegraph_time = MINION_TELEGRAPH_SECONDS
    if telegraph_marker != null:
        telegraph_marker.global_position = minion_attack_center + Vector3(0.0, 0.065, 0.0)
        telegraph_marker.pixel_size = (MINION_STRIKE_RADIUS * 2.16) / 96.0
        telegraph_marker.modulate = Color("#f07872")
        telegraph_marker.visible = true
        telegraph_marker.stop()
        telegraph_marker.frame = 0
        telegraph_marker.play()
    if minion_warning_ring != null:
        minion_warning_ring.global_position = minion_attack_center + Vector3(0.0, 0.085, 0.0)
        minion_warning_ring.visible = true
    _set_warning_ring_progress(minion_warning_ring, MINION_TELEGRAPH_SECONDS, MINION_TELEGRAPH_SECONDS)
    _play_animation("attack")

func _advance_minion_telegraph(delta: float) -> void:
    if minion_attack_target == null or not is_instance_valid(minion_attack_target) or minion_attack_target.is_queued_for_deletion():
        _cancel_minion_telegraph()
        attack_timer = maxf(attack_timer, 0.25)
        return
    var target_offset := minion_attack_target.global_position - global_position
    target_offset.y = 0.0
    if target_offset.length() > 0.01:
        rotation.y = lerp_angle(rotation.y, atan2(target_offset.x, target_offset.z), 1.0 - exp(-delta * 8.0))
    velocity.x = move_toward(velocity.x, 0.0, 18.0 * delta)
    velocity.z = move_toward(velocity.z, 0.0, 18.0 * delta)
    _play_animation("attack")
    minion_telegraph_time = maxf(0.0, minion_telegraph_time - delta)
    _set_warning_ring_progress(minion_warning_ring, minion_telegraph_time, MINION_TELEGRAPH_SECONDS)
    if minion_telegraph_time <= 0.0:
        _execute_minion_strike()

func _execute_minion_strike() -> void:
    var target := minion_attack_target
    if target != null and is_instance_valid(target) and not target.is_queued_for_deletion():
        var marker_offset := target.global_position - minion_attack_center
        marker_offset.y = 0.0
        var attacker_offset := target.global_position - global_position
        attacker_offset.y = 0.0
        if marker_offset.length() <= MINION_STRIKE_RADIUS and attacker_offset.length() <= MINION_ATTACK_RANGE:
            target.take_damage(8.0)
            _notify_target_hit(target)
    attack_timer = MINION_COOLDOWN_AFTER_STRIKE
    _cancel_minion_telegraph()

func _cancel_minion_telegraph() -> void:
    minion_telegraph_time = 0.0
    minion_attack_target = null
    if telegraph_marker != null:
        telegraph_marker.visible = false
    if minion_warning_ring != null:
        minion_warning_ring.visible = false

func _boss_step(delta: float) -> void:
    boss_state_timer = maxf(0.0, boss_state_timer - delta)
    if stagger_time > 0.0:
        stagger_time = maxf(0.0, stagger_time - delta)
        boss_state = BossState.STAGGER
        velocity.x = move_toward(velocity.x, 0.0, 18.0 * delta)
        velocity.z = move_toward(velocity.z, 0.0, 18.0 * delta)
        _play_animation("stagger")
        if telegraph_marker != null:
            telegraph_marker.visible = false
        if boss_warning_ring != null:
            boss_warning_ring.visible = false
        _apply_gravity(delta)
        move_and_slide()
        if stagger_time <= 0.0:
            boss_state = BossState.RECOVERY
            boss_state_timer = 0.65
            armor_gauge = 35.0
        return

    var offset := player.global_position - global_position
    offset.y = 0.0
    var distance := offset.length()
    if distance > 0.01:
        rotation.y = lerp_angle(rotation.y, atan2(offset.x, offset.z), 1.0 - exp(-delta * 7.0))

    match boss_state:
        BossState.HUNT:
            if distance > 3.0 and distance < 32.0:
                var direction := offset.normalized()
                velocity.x = move_toward(velocity.x, direction.x * move_speed, 11.0 * delta)
                velocity.z = move_toward(velocity.z, direction.z * move_speed, 11.0 * delta)
                _play_animation("walk")
            else:
                velocity.x = move_toward(velocity.x, 0.0, 15.0 * delta)
                velocity.z = move_toward(velocity.z, 0.0, 15.0 * delta)
                _play_animation("idle")
            if boss_state_timer <= 0.0 and distance < 14.0:
                _begin_boss_telegraph()
        BossState.TELEGRAPH:
            velocity.x = move_toward(velocity.x, 0.0, 18.0 * delta)
            velocity.z = move_toward(velocity.z, 0.0, 18.0 * delta)
            _play_animation("attack")
            _set_warning_ring_progress(boss_warning_ring, boss_state_timer, _boss_telegraph_duration())
            if boss_state_timer <= 0.0:
                _execute_boss_strike()
        BossState.STRIKE:
            velocity.x = move_toward(velocity.x, 0.0, 18.0 * delta)
            velocity.z = move_toward(velocity.z, 0.0, 18.0 * delta)
            if boss_state_timer <= 0.0:
                boss_state = BossState.RECOVERY
                boss_state_timer = 1.15
                if telegraph_marker != null:
                    telegraph_marker.visible = false
        BossState.RECOVERY:
            velocity.x = move_toward(velocity.x, 0.0, 15.0 * delta)
            velocity.z = move_toward(velocity.z, 0.0, 15.0 * delta)
            _play_animation("stagger")
            if boss_state_timer <= 0.0:
                boss_state = BossState.HUNT
                boss_state_timer = 1.0 if boss_phase == 1 else 0.7
    _apply_gravity(delta)
    move_and_slide()

func _begin_boss_telegraph() -> void:
    boss_state = BossState.TELEGRAPH
    boss_state_timer = _boss_telegraph_duration()
    boss_attack_kind = "gate_slam" if boss_phase == 1 else "ember_sweep"
    boss_attack_origin = player.global_position
    var warning_radius := 3.35 if boss_phase == 1 else 4.3
    var warning_tint := Color("#ffd080") if boss_phase == 1 else Color("#ff8a69")
    if telegraph_marker != null:
        telegraph_marker.global_position = Vector3(boss_attack_origin.x, game_manager.ground_height_at(boss_attack_origin.x, boss_attack_origin.z) + 0.06, boss_attack_origin.z)
        telegraph_marker.visible = true
        telegraph_marker.pixel_size = warning_radius * 2.0 / 96.0
        telegraph_marker.modulate = warning_tint
        telegraph_marker.stop()
        telegraph_marker.frame = 0
        telegraph_marker.play()
    if boss_warning_ring != null:
        game_manager.combat_presentation.call("set_ground_warning_ring", boss_warning_ring, warning_radius, warning_tint, warning_tint)
        boss_warning_ring.global_position = Vector3(boss_attack_origin.x, game_manager.ground_height_at(boss_attack_origin.x, boss_attack_origin.z) + 0.28, boss_attack_origin.z)
        boss_warning_ring.visible = true
        _set_warning_ring_progress(boss_warning_ring, boss_state_timer, boss_state_timer)
    if game_manager.combat_presentation != null:
        game_manager.combat_presentation.play_sound("darkness", boss_attack_origin, -8.0)
    if game_manager.hud != null:
        var warning := "الزعيم يهيّئ ضربة بوابة — اخرج من الدائرة أو صدّها!" if boss_phase == 1 else "توهج الرماد: دائرة واسعة على الأرض، تحرّك الآن!"
        game_manager.hud.show_message(warning, boss_state_timer)

func _boss_telegraph_duration() -> float:
    return BOSS_TELEGRAPH_PHASE_ONE_SECONDS if boss_phase == 1 else BOSS_TELEGRAPH_LATER_SECONDS

func _set_warning_ring_progress(ring: MeshInstance3D, remaining: float, duration: float) -> void:
    if game_manager == null or game_manager.combat_presentation == null:
        return
    var progress := 1.0 - clampf(remaining / maxf(duration, 0.001), 0.0, 1.0)
    game_manager.combat_presentation.call("set_ground_warning_progress", ring, progress)

func _execute_boss_strike() -> void:
    boss_state = BossState.STRIKE
    boss_state_timer = 0.32
    if telegraph_marker != null:
        telegraph_marker.visible = false
    if boss_warning_ring != null:
        boss_warning_ring.visible = false
    var radius := 3.35 if boss_phase == 1 else 4.3
    var distance := player.global_position.distance_to(boss_attack_origin)
    if distance <= radius:
        player.take_damage(18.0 if boss_phase == 1 else 25.0)
        _notify_target_hit(player)
    if game_manager.hud != null:
        game_manager.hud.show_message("ارتطمت ضربة كاسر الختم بالأرض!", 1.1)

func _notify_target_hit(combat_target: CharacterBody3D) -> void:
    if game_manager.hud != null:
        var warning := "خد بالك — اتعرضت لهجوم!" if combat_target == player else "حارس سِخت صدّ ضربة عنك."
        game_manager.hud.show_message(warning, 1.0)

func _get_combat_target() -> CharacterBody3D:
    var best_target: CharacterBody3D = player
    var best_distance := global_position.distance_to(player.global_position)
    for companion in game_manager.companions:
        if not is_instance_valid(companion) or companion.is_queued_for_deletion():
            continue
        var distance := global_position.distance_to(companion.global_position)
        if distance < best_distance and distance < 8.5:
            best_distance = distance
            best_target = companion
    return best_target

func apply_bleed(stacks: int, duration: float) -> void:
    bleed_stacks = mini(5, bleed_stacks + stacks)
    bleed_time = maxf(bleed_time, duration)

func take_damage(amount: float, source_position: Vector3 = Vector3.ZERO, armor_break: float = 0.0) -> void:
    var damage := amount
    if is_boss and armor_gauge > 0.0:
        armor_gauge = maxf(0.0, armor_gauge - armor_break)
        if armor_gauge <= 0.0:
            stagger_time = 2.2
            boss_state = BossState.STAGGER
            if game_manager.hud != null:
                game_manager.hud.show_message("انكسر درع كاسر الختم — نافذة stagger مفتوحة!", 2.0)
    if is_boss and stagger_time <= 0.0:
        damage *= 0.8
    health = maxf(0.0, health - damage)
    if source_position != Vector3.ZERO:
        var direction := global_position - source_position
        direction.y = 0.0
        if direction.length() > 0.01:
            velocity += direction.normalized() * (2.3 if is_boss else 4.0)
    if is_boss:
        var next_phase := 3 if health <= max_health * 0.25 else (2 if health <= max_health * 0.6 else 1)
        if next_phase != boss_phase:
            boss_phase = next_phase
            armor_gauge = 70.0
            if game_manager.hud != null:
                game_manager.hud.show_message("كاسر الختم يدخل المرحلة %d — الهجمات أسرع." % boss_phase, 2.0)
    if health <= 0.0:
        _die()

func _die() -> void:
    _cancel_minion_telegraph()
    if boss_warning_ring != null:
        boss_warning_ring.visible = false
    if game_manager != null:
        game_manager.register_enemy_killed(self, is_boss)
    queue_free()

func _apply_gravity(delta: float) -> void:
    if not is_on_floor():
        velocity.y -= 20.0 * delta
    elif velocity.y < 0.0:
        velocity.y = -0.5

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
