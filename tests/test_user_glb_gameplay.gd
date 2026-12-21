extends SceneTree

const MAIN_SCENE := preload("res://scenes/main.tscn")
const EXPECTED_ENEMY_FILES: Array[String] = [
    "model_a_figure_1_rigged.glb",
    "model_b_guard_1_rigged.glb",
    "model_a_figure_2_rigged.glb",
    "model_b_guard_2_rigged.glb",
]
const EXPECTED_ALLY_FILES: Array[String] = [
    "model_b_guard_3_rigged.glb",
    "model_a_figure_3_rigged.glb",
]
const EXPECTED_TARGET_HEIGHT := 1.72

var failures: Array[String] = []

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var game := MAIN_SCENE.instantiate() as Node3D
    if game == null:
        _fail("Main scene did not instantiate as Node3D")
        _finish()
        return
    root.add_child(game)
    await process_frame

    var enemies: Array = game.get("enemies")
    var companions: Array = game.get("companions")
    _expect(enemies.size() == 5, "Main game should retain four minions plus the original boss")
    _expect(companions.size() == 2, "Main game should retain its two guardians")

    for entity_value in enemies:
        var entity := entity_value as CharacterBody3D
        if entity != null:
            entity.set_physics_process(false)
    for entity_value in companions:
        var entity := entity_value as CharacterBody3D
        if entity != null:
            entity.set_physics_process(false)

    var used_variants: Dictionary = {}
    for index in range(mini(4, enemies.size())):
        var enemy := enemies[index] as CharacterBody3D
        _check_entity_variant(enemy, EXPECTED_ENEMY_FILES[index], "minion[%d]" % index, used_variants)
        if enemy != null:
            _expect(not bool(enemy.get("is_boss")), "Enemy slot %d unexpectedly became the boss" % index)
            _expect(is_equal_approx(float(enemy.get("health")), 118.0), "Minion health changed at slot %d" % index)
            _expect(is_equal_approx(float(enemy.get("max_health")), 118.0), "Minion max health changed at slot %d" % index)
            _expect(is_equal_approx(float(enemy.get("move_speed")), 3.25), "Minion move speed changed at slot %d" % index)
            _check_capsule(enemy, 0.42, 1.8, "minion[%d]" % index)

    for index in range(mini(2, companions.size())):
        var ally := companions[index] as CharacterBody3D
        _check_entity_variant(ally, EXPECTED_ALLY_FILES[index], "guardian[%d]" % index, used_variants)
        if ally != null:
            _expect(is_equal_approx(float(ally.get("health")), 155.0), "Guardian health changed at slot %d" % index)
            _check_capsule(ally, 0.38, 1.72, "guardian[%d]" % index)

    _expect(used_variants.size() == 6, "The six uploaded GLBs were not each used exactly once")
    for file_name in EXPECTED_ENEMY_FILES + EXPECTED_ALLY_FILES:
        _expect(int(used_variants.get(file_name, 0)) == 1, "Variant use count should be one: " + file_name)

    if enemies.size() >= 5:
        var boss := enemies[4] as CharacterBody3D
        if boss != null:
            _expect(bool(boss.get("is_boss")), "The fifth enemy must remain the original boss")
            _expect(not bool(boss.get("visual_root").get_meta("user_glb_visual_only", false)), "Uploaded GLB must not replace the boss")
            _expect(is_equal_approx(float(boss.get("health")), 520.0), "Boss health changed")
            _check_capsule(boss, 0.62, 2.45, "boss")

    if enemies.size() > 0:
        var sample_enemy := enemies[0] as CharacterBody3D
        var enemy_player := sample_enemy.get("animation_player") as AnimationPlayer
        if enemy_player != null:
            sample_enemy.call("_play_locomotion_animation")
            _expect(enemy_player.current_animation == "Run", "Moving minions should use the imported Run presentation clip")
            sample_enemy.call("_play_animation", "attack")
            _expect(enemy_player.current_animation == "Local_Approx_Attack_Slash", "Enemy attack hint should select the locally authored presentation clip")
            sample_enemy.call("_play_animation", "hit")
            _expect(enemy_player.current_animation == "Local_Approx_Hit_Recoil", "Enemy hit hint should select the locally authored recoil clip")
            sample_enemy.call("_play_animation", "fall")
            _expect(enemy_player.current_animation == "Local_Approx_Fall", "Enemy fall hint should select the locally authored fall pose")
    if companions.size() > 0:
        var sample_ally := companions[0] as CharacterBody3D
        var ally_player := sample_ally.get("animation_player") as AnimationPlayer
        if ally_player != null:
            sample_ally.call("_play_locomotion_animation")
            _expect(ally_player.current_animation == "Run", "Moving guardians should use the imported Run presentation clip")
            sample_ally.call("_play_animation", "slash")
            _expect(ally_player.current_animation == "Local_Approx_Attack_Slash", "Guardian slash hint should select the locally authored attack presentation clip")
            sample_ally.call("_play_animation", "guard")
            _expect(ally_player.current_animation == "Local_Approx_Guard", "Guardian guard hint should select the locally authored guard pose")

    game.queue_free()
    await process_frame
    _finish()

func _check_entity_variant(entity: CharacterBody3D, expected_file: String, label: String, used: Dictionary) -> void:
    if entity == null:
        _fail(label + " is not a CharacterBody3D")
        return
    var expected_visual_name := "UserGLBVariantVisual" if label.begins_with("minion") else "OathWarden_UserGLBVariant"
    var visual := entity.get_node_or_null(expected_visual_name) as Node3D
    if visual == null:
        _fail(label + " is missing its expected user GLB visual node")
        return
    var actual_file := str(visual.get_meta("user_glb_variant_file", ""))
    _expect(actual_file == expected_file, "%s loaded %s instead of %s" % [label, actual_file, expected_file])
    used[actual_file] = int(used.get(actual_file, 0)) + 1
    _expect(bool(visual.get_meta("user_glb_visual_only", false)), label + " GLB must remain marked visual-only")

    var raw_height := float(visual.get_meta("raw_mesh_height_m", 0.0))
    var scaled_height := raw_height * visual.scale.y
    _expect(raw_height > 0.0 and absf(scaled_height - EXPECTED_TARGET_HEIGHT) < 0.006, "%s target visual height should be about 1.72 m" % label)
    var measured_height := _measure_visual_height(visual)
    _expect(measured_height > 0.0 and absf(measured_height - EXPECTED_TARGET_HEIGHT) < 0.025, "%s imported mesh AABB should scale to about 1.72 m; got %.3f m" % [label, measured_height])
    _expect(absf(visual.scale.x - visual.scale.y) < 0.0001 and absf(visual.scale.z - visual.scale.y) < 0.0001, label + " visual scale must remain uniform")
    _expect(visual.global_basis.z.normalized().dot(entity.global_basis.z.normalized()) > 0.97, label + " visual root orientation must follow the gameplay body")

    var skeletons := visual.find_children("*", "Skeleton3D", true, false)
    if skeletons.size() != 1:
        _fail("%s should contain exactly one Skeleton3D, got %d" % [label, skeletons.size()])
    else:
        var skeleton := skeletons[0] as Skeleton3D
        _expect(skeleton.get_bone_count() == 20, "%s should have the verified 20-bone provisional rig" % label)

    var animation_players := visual.find_children("*", "AnimationPlayer", true, false)
    if animation_players.size() != 1:
        _fail("%s should contain exactly one AnimationPlayer, got %d" % [label, animation_players.size()])
    else:
        var animation_player := animation_players[0] as AnimationPlayer
        _expect(animation_player.has_animation("Idle_Breath"), label + " is missing its actual Idle_Breath clip")
        _expect(animation_player.has_animation("Walk"), label + " is missing its actual Walk clip")
        _expect(animation_player.has_animation("Run"), label + " is missing its actual Run clip")
        for clip_name in ["Local_Approx_Attack_Slash", "Local_Approx_Guard", "Local_Approx_Hit_Recoil", "Local_Approx_Fall"]:
            _expect(animation_player.has_animation(clip_name), label + " is missing local keyframed clip " + clip_name)
        _expect(animation_player.is_playing() and animation_player.current_animation == "Idle_Breath", label + " should start with the real imported Idle_Breath clip")

    _expect(visual.find_children("*", "MeshInstance3D", true, false).size() == 1, label + " should not contain the removed unweighted helper mesh")
    _expect(visual.find_children("*", "CollisionShape3D", true, false).is_empty(), label + " GLB visual must not add or replace colliders")

func _measure_visual_height(visual: Node3D) -> float:
    var mesh_nodes := visual.find_children("*", "MeshInstance3D", true, false)
    var min_y := INF
    var max_y := -INF
    var visual_inverse := visual.global_transform.affine_inverse()
    for mesh_value in mesh_nodes:
        var mesh_instance := mesh_value as MeshInstance3D
        if mesh_instance == null or mesh_instance.mesh == null:
            continue
        var mesh_bounds := mesh_instance.get_aabb()
        var mesh_to_visual := visual_inverse * mesh_instance.global_transform
        for corner_index in range(8):
            var point := mesh_to_visual * mesh_bounds.get_endpoint(corner_index)
            min_y = minf(min_y, point.y)
            max_y = maxf(max_y, point.y)
    if not is_finite(min_y) or not is_finite(max_y):
        return 0.0
    return (max_y - min_y) * visual.scale.y

func _check_capsule(entity: CharacterBody3D, expected_radius: float, expected_height: float, label: String) -> void:
    var collision_nodes := entity.find_children("*", "CollisionShape3D", false, false)
    if collision_nodes.size() != 1:
        _fail("%s should have exactly one direct CollisionShape3D, got %d" % [label, collision_nodes.size()])
        return
    var collision := collision_nodes[0] as CollisionShape3D
    var capsule := collision.shape as CapsuleShape3D
    if capsule == null:
        _fail(label + " collision shape is no longer a capsule")
        return
    _expect(is_equal_approx(capsule.radius, expected_radius), label + " capsule radius changed")
    _expect(is_equal_approx(capsule.height, expected_height), label + " capsule height changed")
    _expect(is_equal_approx(collision.position.y, expected_height * 0.5), label + " capsule vertical offset changed")

func _expect(condition: bool, message: String) -> void:
    if not condition:
        _fail(message)

func _fail(message: String) -> void:
    failures.append(message)

func _finish() -> void:
    if failures.is_empty():
        print("USER_GLB_GAMEPLAY_TESTS=PASS")
        quit(0)
        return
    for failure in failures:
        push_error(failure)
    print("USER_GLB_GAMEPLAY_TESTS=FAIL count=%d" % failures.size())
    quit(1)
