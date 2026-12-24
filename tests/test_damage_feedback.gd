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
    var boss: CharacterBody3D
    for enemy_value in enemies:
        var candidate := enemy_value as CharacterBody3D
        if candidate == null:
            continue
        if bool(candidate.get("is_boss")):
            boss = candidate
        elif minion == null:
            minion = candidate
    if player == null or minion == null or boss == null:
        _fail("The gameplay scene must provide Kain, a minion, and the boss")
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
    game.call("start_game")

    var player_x := 0.0
    var player_z := 27.0
    player.global_position = Vector3(player_x, float(game.call("ground_height_at", player_x, player_z)) + 0.1, player_z)
    minion.global_position = Vector3(1.75, float(game.call("ground_height_at", 1.75, player_z)) + 0.1, player_z)
    var presentation := game.get("combat_presentation") as Node3D
    _expect(presentation != null, "Combat presentation should own transient damage labels")
    if presentation == null:
        game.queue_free()
        await process_frame
        _finish()
        return

    player.call("_damage_target", minion, 30.0, 0.0)
    _expect(is_equal_approx(float(minion.get("health")), 88.0), "A basic hit should still deal its established 30 damage")
    _expect(_number_text(presentation, 1) == "30", "The popup should show the actual 30 damage dealt to a minion")

    player.call("_damage_target", boss, 30.0, 0.0)
    _expect(is_equal_approx(float(boss.get("health")), 496.0), "Boss armor should still mitigate the 30-point input to 24 health damage")
    _expect(_number_text(presentation, 2) == "24", "The popup should show post-armor damage rather than the raw attack amount")

    player.call("take_damage", 8.0)
    _expect(is_equal_approx(float(player.get("health")), 92.0), "An incoming strike should still reduce Kain's health by eight")
    _expect(_number_text(presentation, 3) == "-8", "Incoming damage should be marked with a minus sign")
    var hud := game.get("hud") as CanvasLayer
    var damage_vignette: ColorRect
    var vignette_material: ShaderMaterial
    if hud != null:
        damage_vignette = hud.get("damage_vignette") as ColorRect
        if damage_vignette != null:
            vignette_material = damage_vignette.material as ShaderMaterial
    var strength_after_damage := float(vignette_material.get_shader_parameter("strength")) if vignette_material != null else 0.0
    var remaining_after_damage := float(hud.get("damage_vignette_remaining")) if hud != null else 0.0
    _expect(vignette_material != null and strength_after_damage > 0.0 and remaining_after_damage > 0.0, "Actual incoming health loss should trigger a timed screen-edge warning")

    player.set("parry_time", 0.55)
    player.call("take_damage", 8.0)
    _expect(is_equal_approx(float(player.get("health")), 92.0), "A successful parry should continue to prevent incoming damage")
    _expect(hud != null and vignette_material != null and is_equal_approx(float(hud.get("damage_vignette_remaining")), remaining_after_damage), "A successful parry should not refresh the incoming-damage warning")
    _expect(is_equal_approx(float(minion.get("health")), 76.8), "The existing 1.4x parry reflection should still apply unchanged")
    _expect(_number_text(presentation, 4) == "11", "The reflected-hit popup should show rounded actual damage")

    if hud != null and vignette_material != null:
        hud.call("_process", 0.2)
        var fading_strength := float(vignette_material.get_shader_parameter("strength"))
        _expect(fading_strength > 0.0 and fading_strength < strength_after_damage, "The damage warning should fade instead of remaining on screen")
        hud.call("_process", 1.0)
        _expect(is_zero_approx(float(vignette_material.get_shader_parameter("strength"))), "The damage warning should fully clear after its short duration")
    player.set("respawn_protection_time", 0.8)
    player.call("take_damage", 8.0)
    _expect(is_equal_approx(float(player.get("health")), 92.0), "Respawn protection should continue to prevent health loss")
    _expect(hud != null and is_zero_approx(float(hud.get("damage_vignette_remaining"))), "Respawn protection should not activate the incoming-damage warning")

    var first_number := _number(presentation, 1)
    _expect(first_number != null and first_number.no_depth_test and first_number.billboard == BaseMaterial3D.BILLBOARD_ENABLED, "Damage labels should face the camera and remain readable through scene geometry")
    _expect(first_number != null and first_number.font_size >= 48 and first_number.outline_size > 0, "Damage labels should use a readable outlined font")

    for audio_value in presentation.find_children("*", "AudioStreamPlayer3D", true, false):
        var audio_player := audio_value as AudioStreamPlayer3D
        if audio_player != null:
            audio_player.stop()
            audio_player.queue_free()
    for frame_index in range(90):
        await process_frame
    game.queue_free()
    await process_frame
    _finish()

func _number(presentation: Node3D, index: int) -> Label3D:
    return presentation.get_node_or_null("CombatDamageNumber_%03d" % index) as Label3D

func _number_text(presentation: Node3D, index: int) -> String:
    var label := _number(presentation, index)
    return label.text if label != null else ""

func _expect(condition: bool, message: String) -> void:
    if not condition:
        _fail(message)

func _fail(message: String) -> void:
    failures.append(message)

func _finish() -> void:
    if failures.is_empty():
        print("DAMAGE_FEEDBACK_TESTS=PASS")
        quit(0)
        return
    for failure in failures:
        push_error(failure)
    print("DAMAGE_FEEDBACK_TESTS=FAIL count=%d" % failures.size())
    quit(1)
