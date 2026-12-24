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
    var minion: CharacterBody3D
    for enemy_value in enemies:
        var candidate := enemy_value as CharacterBody3D
        if candidate != null and not bool(candidate.get("is_boss")):
            minion = candidate
            break
    if player == null or minion == null:
        _fail("The gameplay scene must provide the player and at least one minion")
        game.queue_free()
        await process_frame
        _finish()
        return

    player.set_physics_process(false)
    for enemy_value in enemies:
        var enemy := enemy_value as CharacterBody3D
        if enemy != null:
            enemy.set_physics_process(false)
    var companion_index := 0
    for companion_value in game.get("companions"):
        var companion := companion_value as CharacterBody3D
        if companion != null:
            companion.set_physics_process(false)
            companion.global_position = Vector3(55.0 + float(companion_index) * 4.0, 0.0, 55.0)
            companion_index += 1
    game.set_process(false)
    game.call("start_game")

    var player_x := 0.0
    var player_z := 27.0
    player.global_position = Vector3(player_x, float(game.call("ground_height_at", player_x, player_z)) + 0.1, player_z)
    var minion_x := 1.75
    var minion_z := 27.0
    minion.global_position = Vector3(minion_x, float(game.call("ground_height_at", minion_x, minion_z)) + 0.1, minion_z)
    minion.set("attack_timer", 0.0)
    minion.set_physics_process(true)

    var marker := minion.get("telegraph_marker") as AnimatedSprite3D
    _expect(marker != null, "Minions should receive the shared combat telegraph sprite")
    if marker == null:
        game.queue_free()
        await process_frame
        _finish()
        return
    var warning_ring := minion.get("minion_warning_ring") as MeshInstance3D
    _expect(warning_ring != null, "A minion warning should include a clear strike-radius outline")
    if warning_ring == null:
        game.queue_free()
        await process_frame
        _finish()
        return
    _expect(warning_ring.get_parent() == game, "The warning outline should remain stable at its world-space target position")
    _expect(not bool(minion.get("is_boss")), "The test actor must be a regular minion")
    _expect(await _wait_for_marker(minion, true, 45), "A minion in melee range should show its warning circle")
    _expect(warning_ring.visible, "The red strike-radius outline should appear with the animated warning")
    var warning_mesh := warning_ring.mesh as TorusMesh
    _expect(warning_mesh != null and absf(warning_ring.rotation.x) < 0.001 and is_equal_approx(warning_mesh.outer_radius, 1.25), "The outline should lie flat at the one-and-a-quarter-meter strike radius")
    _expect(is_equal_approx(float(player.get("health")), 100.0), "The warning windup must not deal damage before impact")
    _expect(marker.animation == "effect" and marker.pixel_size > 0.02 and marker.modulate.r > marker.modulate.g, "The warning should use the red ground telegraph animation")
    var marked_position := Vector2(marker.global_position.x, marker.global_position.z)
    var player_position := Vector2(player.global_position.x, player.global_position.z)
    _expect(marked_position.distance_to(player_position) < 0.02, "The warning circle should mark the target's ground position")
    var warning_material := warning_ring.material_override as StandardMaterial3D
    var initial_glow := warning_material.emission_energy_multiplier if warning_material != null else 0.0
    for frame_index in range(4):
        await physics_frame
    _expect(warning_material != null and warning_material.emission_energy_multiplier > initial_glow, "The minion boundary should brighten as its existing windup advances")
    _expect(warning_mesh != null and is_equal_approx(warning_mesh.outer_radius, 1.25), "Progressive glow should not change the minion strike radius")
    _expect(is_equal_approx(float(player.get("health")), 100.0), "The brighter warning should still precede the existing impact window")

    player.global_position = Vector3(player_x, float(game.call("ground_height_at", player_x, player_z + 2.0)) + 0.1, player_z + 2.0)
    _expect(await _wait_for_marker(minion, false, 50), "The warning circle should clear when the strike resolves")
    _expect(not warning_ring.visible, "The strike-radius outline should clear when the warning resolves")
    _expect(is_equal_approx(float(player.get("health")), 100.0), "Moving out of the marked area before impact should evade the minion strike")

    player.global_position = Vector3(player_x, float(game.call("ground_height_at", player_x, player_z)) + 0.1, player_z)
    minion.set("attack_timer", 0.0)
    _expect(await _wait_for_marker(minion, true, 45), "A ready minion should telegraph its next attack")
    for frame_index in range(4):
        await physics_frame
    _expect(is_equal_approx(float(player.get("health")), 100.0), "A second strike should still wait for its telegraph window")
    _expect(await _wait_for_marker(minion, false, 50), "The second attack warning should resolve after its windup")
    _expect(is_equal_approx(float(player.get("health")), 92.0), "A target that remains in range should take the existing eight damage")
    _expect(float(minion.get("attack_timer")) > 1.1, "The post-strike cooldown should preserve the established 1.9-second cycle with the windup")
    _expect(not warning_ring.visible, "The warning outline should disappear after a successful strike")

    game.queue_free()
    await process_frame
    _finish()

func _wait_for_marker(enemy: CharacterBody3D, expected_visible: bool, max_frames: int) -> bool:
    for frame_index in range(max_frames):
        var marker := enemy.get("telegraph_marker") as AnimatedSprite3D
        if marker != null and marker.visible == expected_visible:
            return true
        await physics_frame
    var final_marker := enemy.get("telegraph_marker") as AnimatedSprite3D
    return final_marker != null and final_marker.visible == expected_visible

func _expect(condition: bool, message: String) -> void:
    if not condition:
        _fail(message)

func _fail(message: String) -> void:
    failures.append(message)

func _finish() -> void:
    if failures.is_empty():
        print("MINION_TELEGRAPH_TESTS=PASS")
        quit(0)
        return
    for failure in failures:
        push_error(failure)
    print("MINION_TELEGRAPH_TESTS=FAIL count=%d" % failures.size())
    quit(1)
