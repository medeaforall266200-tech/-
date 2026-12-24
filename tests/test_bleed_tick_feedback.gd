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
    var target: CharacterBody3D
    if player == null:
        _fail("Gameplay scene must provide Kain")
        game.queue_free()
        await process_frame
        _finish()
        return

    player.set_physics_process(false)
    for index in range(enemies.size()):
        var enemy := enemies[index] as CharacterBody3D
        if enemy == null:
            continue
        enemy.set_physics_process(false)
        enemy.global_position = Vector3(42.0 + float(index) * 3.0, 0.0, 42.0)
        if target == null and not bool(enemy.get("is_boss")):
            target = enemy
    for companion_value in game.get("companions"):
        var companion := companion_value as CharacterBody3D
        if companion != null:
            companion.set_physics_process(false)
            companion.global_position = Vector3(58.0, 0.0, 58.0)
    game.set_process(false)
    game.call("start_game")

    if target == null:
        _fail("Gameplay scene must provide a minion to test bleed ticks")
        game.queue_free()
        await process_frame
        _finish()
        return

    var player_z := 27.0
    var target_x := 1.25
    var target_z := 25.5
    player.global_position = Vector3(0.0, float(game.call("ground_height_at", 0.0, player_z)) + 0.1, player_z)
    target.global_position = Vector3(target_x, float(game.call("ground_height_at", target_x, target_z)) + 0.1, target_z)
    target.set("attack_timer", 12.0)
    player.call("set_selected_enemy", target)
    target.call("apply_bleed", 2, 4.0)

    var presentation := game.get("combat_presentation") as Node3D
    _expect(presentation != null, "Combat presentation should own the bleed tick popup")
    if presentation == null:
        game.queue_free()
        await process_frame
        _finish()
        return

    var health_before := float(target.get("health"))
    target.set_physics_process(true)
    var waited_frames := 0
    while waited_frames < 24 and presentation.get_node_or_null("CombatDamageNumber_001") == null:
        await physics_frame
        waited_frames += 1
    target.set_physics_process(false)

    var bleed_number := presentation.get_node_or_null("CombatDamageNumber_001") as Label3D
    _expect(bleed_number != null, "An active bleed tick should create a visible damage popup on its 20-frame tick boundary")
    _expect(is_equal_approx(health_before - float(target.get("health")), 0.9), "Two bleed stacks should keep dealing the existing 0.9 health per tick")
    _expect(bleed_number != null and bleed_number.text == "−0.9", "The popup should display the exact fractional bleed damage with a one-decimal value")
    _expect(int(target.get("bleed_stacks")) == 2, "Visual tick feedback must not change the active bleed stack count")
    _expect(float(target.get("bleed_time")) > 3.0, "Visual tick feedback must not expire or shorten the established bleed duration")
    if bleed_number != null:
        _expect(bleed_number.modulate.r > bleed_number.modulate.g, "Bleed tick numbers should use a distinct crimson tint")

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

func _expect(condition: bool, message: String) -> void:
    if not condition:
        _fail(message)

func _fail(message: String) -> void:
    failures.append(message)

func _finish() -> void:
    if failures.is_empty():
        print("BLEED_TICK_FEEDBACK_TESTS=PASS")
        quit(0)
        return
    for failure in failures:
        push_error(failure)
    print("BLEED_TICK_FEEDBACK_TESTS=FAIL count=%d" % failures.size())
    quit(1)
