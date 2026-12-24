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
    var hud := game.get("hud") as CanvasLayer
    var target: CharacterBody3D
    var unaffected_target: CharacterBody3D
    if player == null or hud == null or enemies.size() < 2:
        _fail("Main gameplay scene must provide Kain, a HUD, and at least two enemies")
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
        enemy.global_position = Vector3(40.0 + float(index) * 3.0, 0.0, 40.0)
        if not bool(enemy.get("is_boss")):
            if target == null:
                target = enemy
            elif unaffected_target == null:
                unaffected_target = enemy
    for companion_value in game.get("companions"):
        var companion := companion_value as CharacterBody3D
        if companion != null:
            companion.set_physics_process(false)
            companion.global_position = Vector3(58.0, 0.0, 58.0)
    game.set_process(false)
    game.call("start_game")

    if target == null or unaffected_target == null:
        _fail("The gameplay scene must provide two living minions for the status HUD test")
        game.queue_free()
        await process_frame
        _finish()
        return

    var player_z := 27.0
    var target_z := 25.5
    player.global_position = Vector3(0.0, float(game.call("ground_height_at", 0.0, player_z)) + 0.1, player_z)
    target.global_position = Vector3(0.0, float(game.call("ground_height_at", 0.0, target_z)) + 0.1, target_z)
    player.rotation.y = 0.0
    player.call("set_selected_enemy", target)
    hud.set("toast_time", 0.0)
    var toast := hud.get("toast_panel") as Control
    if toast != null:
        toast.visible = false

    var health_before := float(target.get("health"))
    player.call("_crescent_cleave")
    hud.call("_process", 0.0)

    var status_label := hud.get("target_status_label") as Label
    _expect(is_equal_approx(health_before - float(target.get("health")), 48.0), "Q must keep its established 48 damage in raid stance")
    _expect(int(target.get("bleed_stacks")) == 2, "Q must keep applying its two existing bleed stacks")
    _expect(is_equal_approx(float(target.get("bleed_time")), 4.0), "Q must keep its existing four-second bleed duration")
    _expect(status_label != null and status_label.visible, "The selected-target HUD should reveal the active bleed indicator")
    _expect(status_label != null and status_label.text.contains("نزف") and status_label.text.contains("2") and status_label.text.contains("4.0"), "The indicator should show the active stack count and remaining duration")
    _expect((hud.get("target_panel") as Control).size.y >= 100.0, "The target panel should provide room for the active status line")

    player.call("set_selected_enemy", unaffected_target)
    hud.call("_process", 0.0)
    _expect(status_label != null and not status_label.visible, "An unaffected newly selected target should not inherit another enemy's bleed display")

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
        print("BLEED_STATUS_HUD_TESTS=PASS")
        quit(0)
        return
    for failure in failures:
        push_error(failure)
    print("BLEED_STATUS_HUD_TESTS=FAIL count=%d" % failures.size())
    quit(1)
