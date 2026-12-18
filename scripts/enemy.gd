extends CharacterBody3D

enum BossState { HUNT, TELEGRAPH, STRIKE, RECOVERY, STAGGER }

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
var telegraph_marker: MeshInstance3D
var telegraph_material: StandardMaterial3D
var spawn_position := Vector3.ZERO

func configure(manager: Node, target: CharacterBody3D, boss: bool) -> void:
    game_manager = manager
    player = target
    is_boss = boss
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
    if is_boss:
        _create_telegraph()
    _play_animation("idle")

func _load_model() -> void:
    # The legacy revenant remains only a temporary stand-in until the Ashbound asset is supplied.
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
                    visual_root.name = "AshgateGatebreakerModel" if path.contains("ashbound_") else "AshboundVisualPlaceholder"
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
    telegraph_marker = MeshInstance3D.new()
    telegraph_marker.name = "AshgateBossAttackTelegraph"
    var ring := CylinderMesh.new()
    ring.top_radius = 3.35
    ring.bottom_radius = 3.35
    ring.height = 0.07
    ring.radial_segments = 48
    telegraph_marker.mesh = ring
    telegraph_material = StandardMaterial3D.new()
    telegraph_material.albedo_color = Color(0.86, 0.12, 0.2, 0.4)
    telegraph_material.emission_enabled = true
    telegraph_material.emission = Color("#e23b50")
    telegraph_material.emission_energy_multiplier = 0.85
    telegraph_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    telegraph_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    telegraph_marker.material_override = telegraph_material
    telegraph_marker.visible = false
    add_child(telegraph_marker)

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
        health = maxf(0.0, health - float(bleed_stacks) * 0.45)
        if health <= 0.0:
            _die()
            return

    if is_boss:
        _boss_step(delta)
    else:
        _minion_step(delta)

func _minion_step(delta: float) -> void:
    attack_timer = maxf(0.0, attack_timer - delta)
    var combat_target := _get_combat_target()
    var offset := combat_target.global_position - global_position
    offset.y = 0.0
    var distance := offset.length()
    if distance > 2.1 and distance < 26.0:
        var direction := offset.normalized()
        velocity.x = move_toward(velocity.x, direction.x * move_speed, 13.0 * delta)
        velocity.z = move_toward(velocity.z, direction.z * move_speed, 13.0 * delta)
        rotation.y = lerp_angle(rotation.y, atan2(direction.x, direction.z), 1.0 - exp(-delta * 7.0))
        _play_animation("walk")
    else:
        velocity.x = move_toward(velocity.x, 0.0, 15.0 * delta)
        velocity.z = move_toward(velocity.z, 0.0, 15.0 * delta)
        _play_animation("idle")
        if distance <= 2.5 and attack_timer <= 0.0:
            attack_timer = 1.9
            combat_target.take_damage(8.0)
            _notify_target_hit(combat_target)
    _apply_gravity(delta)
    move_and_slide()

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
    boss_state_timer = 1.05 if boss_phase == 1 else 0.8
    boss_attack_kind = "gate_slam" if boss_phase == 1 else "ember_sweep"
    boss_attack_origin = player.global_position
    if telegraph_marker != null:
        telegraph_marker.global_position = Vector3(boss_attack_origin.x, game_manager.ground_height_at(boss_attack_origin.x, boss_attack_origin.z) + 0.06, boss_attack_origin.z)
        telegraph_marker.visible = true
        telegraph_material.albedo_color = Color(0.94, 0.12, 0.2, 0.38)
    if game_manager.hud != null:
        var warning := "الزعيم يهيّئ ضربة بوابة — اخرج من الدائرة أو صدّها!" if boss_phase == 1 else "توهج الرماد: دائرة واسعة على الأرض، تحرّك الآن!"
        game_manager.hud.show_message(warning, boss_state_timer)

func _execute_boss_strike() -> void:
    boss_state = BossState.STRIKE
    boss_state_timer = 0.32
    if telegraph_marker != null:
        telegraph_marker.visible = false
    var radius := 3.35 if boss_phase == 1 else 4.3
    var distance := player.global_position.distance_to(boss_attack_origin)
    if distance <= radius:
        player.take_damage(18.0 if boss_phase == 1 else 25.0)
        _notify_target_hit(player)
    if game_manager.hud != null:
        game_manager.hud.show_message("ارتطمت ضربة كاسر الختم بالأرض!", 1.1)

func _notify_target_hit(combat_target: CharacterBody3D) -> void:
    if game_manager.hud != null:
        var warning := "خد بالك — اتعرضت لهجوم!" if combat_target == player else "حارس Ashgate صدّ ضربة عنك."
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
    if game_manager != null:
        game_manager.register_enemy_killed(self, is_boss)
    queue_free()

func _apply_gravity(delta: float) -> void:
    if not is_on_floor():
        velocity.y -= 20.0 * delta
    elif velocity.y < 0.0:
        velocity.y = -0.5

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
