extends SceneTree

const MAIN_SCENE := preload("res://scenes/main.tscn")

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
    await physics_frame

    var player := game.get("player") as CharacterBody3D
    var enemies: Array = game.get("enemies")
    var boss: CharacterBody3D
    for enemy_value in enemies:
        var candidate := enemy_value as CharacterBody3D
        if candidate != null and bool(candidate.get("is_boss")):
            boss = candidate
            break
    if player == null or boss == null:
        _fail("The gameplay scene must provide Kain and the seal-breaker boss")
        game.queue_free()
        await process_frame
        _finish()
        return

    player.set_physics_process(false)
    for enemy_value in enemies:
        var enemy := enemy_value as CharacterBody3D
        if enemy != null:
            enemy.set_physics_process(false)
    for companion_value in game.get("companions"):
        var companion := companion_value as CharacterBody3D
        if companion != null:
            companion.set_physics_process(false)
            companion.global_position = Vector3(55.0, 0.0, 55.0)
    game.set_process(false)
    game.call("start_game")

    player.global_position = _ground_position(game, 0.0, 27.0)
    boss.global_position = _ground_position(game, 0.0, -24.0)
    var ring := boss.get("boss_warning_ring") as MeshInstance3D
    var marker := boss.get("telegraph_marker") as AnimatedSprite3D
    _expect(ring != null, "The boss should have a distinct world-space strike-radius ring")
    if ring == null:
        game.queue_free()
        await process_frame
        _finish()
        return
    _expect(ring.get_parent() == game, "The boss ring should remain at its targeted world-space location")
    _expect(marker != null, "The existing animated boss telegraph should remain available")

    boss.set("boss_phase", 1)
    boss.call("_begin_boss_telegraph")
    var ring_mesh := ring.mesh as TorusMesh
    _expect(ring.visible and marker != null and marker.visible, "The ground boundary should appear together with the animated telegraph")
    _expect(ring_mesh != null and is_equal_approx(ring_mesh.outer_radius, 3.35), "Phase one should show the established 3.35 m strike radius")
    _expect(ring_mesh != null and is_equal_approx(ring_mesh.inner_radius, 3.22), "The phase-one ring should remain a narrow readable outline")
    var origin: Vector3 = boss.get("boss_attack_origin")
    _expect(Vector2(ring.global_position.x, ring.global_position.z).distance_to(Vector2(origin.x, origin.z)) < 0.01, "The circle should be centered on the actual captured attack origin")
    var first_phase_material := ring.material_override as StandardMaterial3D
    _expect(first_phase_material != null and first_phase_material.emission.is_equal_approx(Color("#ffd080")), "Phase one should use the warm gate-slam warning tint")
    var phase_one_initial_glow := first_phase_material.emission_energy_multiplier if first_phase_material != null else 0.0
    boss.call("_physics_process", 0.35)
    _expect(first_phase_material != null and first_phase_material.emission_energy_multiplier > phase_one_initial_glow, "The phase-one boundary should brighten during its existing windup")
    _expect(ring.visible and ring_mesh != null and is_equal_approx(ring_mesh.outer_radius, 3.35), "The phase-one glow should not alter the established strike radius")

    player.global_position = origin + Vector3(3.6, 0.0, 0.0)
    boss.call("_execute_boss_strike")
    _expect(is_equal_approx(float(player.get("health")), 100.0), "Moving beyond the visible phase-one ring should evade the strike")
    _expect(not ring.visible, "The ground boundary should clear when the boss strike resolves")

    player.global_position = _ground_position(game, 0.0, 27.0)
    boss.set("boss_phase", 2)
    boss.call("_begin_boss_telegraph")
    ring_mesh = ring.mesh as TorusMesh
    var second_phase_material := ring.material_override as StandardMaterial3D
    _expect(ring.visible and ring_mesh != null and is_equal_approx(ring_mesh.outer_radius, 4.3), "Later phases should show the established 4.3 m strike radius")
    _expect(ring_mesh != null and is_equal_approx(ring_mesh.inner_radius, 4.17), "The expanded ring should remain a narrow outline")
    _expect(second_phase_material != null and second_phase_material.emission.is_equal_approx(Color("#ff8a69")), "Later phases should use the distinct ember-sweep warning tint")
    var later_phase_initial_glow := second_phase_material.emission_energy_multiplier if second_phase_material != null else 0.0
    boss.call("_physics_process", 0.2)
    _expect(second_phase_material != null and second_phase_material.emission_energy_multiplier > later_phase_initial_glow, "The later-phase boundary should brighten during its existing windup")
    _expect(ring.visible and ring_mesh != null and is_equal_approx(ring_mesh.outer_radius, 4.3), "The later-phase glow should preserve the established strike radius")
    var second_origin: Vector3 = boss.get("boss_attack_origin")
    player.global_position = second_origin + Vector3(4.0, 0.0, 0.0)
    boss.call("_execute_boss_strike")
    _expect(is_equal_approx(float(player.get("health")), 75.0), "A target still inside the visible later-phase radius should take the existing 25 damage")
    _expect(not ring.visible, "The expanded boundary should also clear after impact")

    boss.set("boss_phase", 1)
    boss.call("_begin_boss_telegraph")
    boss.set("stagger_time", 1.0)
    boss.set_physics_process(true)
    await physics_frame
    boss.set_physics_process(false)
    _expect(not ring.visible, "Entering stagger should cancel and hide the boss ground warning")

    for audio_value in game.find_children("*", "AudioStreamPlayer3D", true, false):
        var audio_player := audio_value as AudioStreamPlayer3D
        if audio_player != null:
            audio_player.stop()
            audio_player.queue_free()
    for frame_index in range(90):
        await process_frame
    game.queue_free()
    await process_frame
    _finish()

func _ground_position(game: Node3D, x: float, z: float) -> Vector3:
    return Vector3(x, float(game.call("ground_height_at", x, z)) + 0.1, z)

func _expect(condition: bool, message: String) -> void:
    if not condition:
        _fail(message)

func _fail(message: String) -> void:
    failures.append(message)

func _finish() -> void:
    if failures.is_empty():
        print("BOSS_TELEGRAPH_RING_TESTS=PASS")
        quit(0)
        return
    for failure in failures:
        push_error(failure)
    print("BOSS_TELEGRAPH_RING_TESTS=FAIL count=%d" % failures.size())
    quit(1)
