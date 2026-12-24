extends SceneTree

const MAIN_SCENE := preload("res://scenes/main.tscn")
const STORE_SCRIPT := preload("res://scripts/checkpoint_store.gd")
const TEST_SAVE_PATH := "user://shattered_duat_guardian_revival_test.json"

var failures: Array[String] = []

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    _cleanup_test_files()
    var game := MAIN_SCENE.instantiate() as Node3D
    if game == null:
        _fail("Main scene did not instantiate as Node3D")
        _finish()
        return
    root.add_child(game)
    await process_frame
    await physics_frame

    var player := game.get("player") as CharacterBody3D
    var hud := game.get("hud") as CanvasLayer
    var original_companions: Array = game.get("companions").duplicate()
    if player == null or hud == null or original_companions.size() != 2:
        _fail("Gameplay scene must provide Kain, HUD, and two guardians")
        game.queue_free()
        await process_frame
        _finish()
        return

    player.set_physics_process(false)
    game.set_process(false)
    for enemy_value in game.get("enemies"):
        var enemy := enemy_value as CharacterBody3D
        if enemy != null:
            enemy.set_physics_process(false)
    var fallen_slots: Array[int] = []
    for companion_value in original_companions:
        var companion := companion_value as CharacterBody3D
        if companion != null:
            companion.set_physics_process(false)
            fallen_slots.append(int(companion.get("formation_slot")))
    fallen_slots.sort()

    game.set("checkpoint_store", STORE_SCRIPT.new(TEST_SAVE_PATH))
    game.call("start_game")
    player.global_position = _shrine_position(game)
    player.health = 60.0
    game.set("ash_shard_count", 1)
    hud.call("_process", 0.0)
    var guardian_health_bars: Array = hud.get("guardian_health_bars")
    var guardian_health_values: Array = hud.get("guardian_health_values")
    _expect(guardian_health_bars.size() == 2 and guardian_health_values.size() == 2, "The HUD should provide one health bar and value for each formation slot")
    if guardian_health_bars.size() == 2 and guardian_health_values.size() == 2:
        _expect(is_equal_approx(float((guardian_health_bars[0] as ProgressBar).value), 155.0) and str((guardian_health_values[0] as Label).text) == "155 / 155", "A living guardian should initially show full health")
    var wounded_guardian := _guardian_for_slot(original_companions, 0)
    _expect(wounded_guardian != null, "The first formation slot should have a living guardian")
    if wounded_guardian != null:
        wounded_guardian.call("take_damage", 42.0)
    hud.call("_process", 0.0)
    if guardian_health_bars.size() == 2 and guardian_health_values.size() == 2:
        _expect(is_equal_approx(float((guardian_health_bars[0] as ProgressBar).value), 113.0) and str((guardian_health_values[0] as Label).text) == "113 / 155", "Guardian health damage should update its matching HUD bar and value")
        _expect(is_equal_approx(float((guardian_health_bars[1] as ProgressBar).value), 155.0), "Damage to one guardian should not alter the other guardian's HUD health")
    for companion_value in original_companions:
        var companion := companion_value as CharacterBody3D
        if companion != null:
            companion.call("take_damage", 500.0)
    await process_frame
    hud.call("_process", 0.0)

    _expect(InputMap.has_action("revive_guardian"), "The G revival action should be registered in the input map")
    _expect(int(game.call("get_fallen_companion_count")) == 2, "Both defeated formation slots should be recorded for recovery")
    _expect(game.get("companions").is_empty(), "Defeated guardians should leave the live companion list")
    var downed_payload: Dictionary = STORE_SCRIPT.new(TEST_SAVE_PATH).call("load_payload")
    var saved_downed_slots: Array = downed_payload.get("fallen_companion_slots", [])
    var saved_living_companions: Array = downed_payload.get("companions", [])
    _expect(bool(game.call("_is_valid_checkpoint_data", downed_payload)), "A guardian defeat should write a valid local checkpoint")
    var saved_slots_match := saved_downed_slots.size() == fallen_slots.size()
    for slot_index in range(mini(saved_downed_slots.size(), fallen_slots.size())):
        if int(saved_downed_slots[slot_index]) != fallen_slots[slot_index]:
            saved_slots_match = false
    _expect(saved_slots_match and saved_living_companions.is_empty(), "The downed checkpoint should preserve both original formation slots")
    if guardian_health_bars.size() == 2 and guardian_health_values.size() == 2:
        _expect(is_equal_approx(float((guardian_health_bars[0] as ProgressBar).value), 0.0) and is_equal_approx(float((guardian_health_bars[1] as ProgressBar).value), 0.0), "Both guardian HUD bars should empty after their guardians fall")
        _expect(str((guardian_health_values[0] as Label).text) == "ساقط" and str((guardian_health_values[1] as Label).text) == "ساقط", "Each fallen guardian slot should be explicitly marked as downed")
    var hint := str(game.call("get_ash_shrine_hint"))
    _expect(hint.contains("F:") and hint.contains("G:") and hint.contains("2"), "The shrine prompt should show separate heal and revive actions with costs")

    game.call("revive_guardian_at_shrine")
    _expect(int(game.get("ash_shard_count")) == 1 and game.get("companions").is_empty(), "Insufficient shards must not spend or revive")

    game.set("ash_shard_count", 4)
    player.global_position = Vector3(0.0, float(game.call("ground_height_at", 0.0, 27.0)) + 0.1, 27.0)
    game.call("revive_guardian_at_shrine")
    _expect(int(game.get("ash_shard_count")) == 4 and int(game.call("get_fallen_companion_count")) == 2, "Revival must not work outside shrine range")
    var after_rejected_revivals: Dictionary = STORE_SCRIPT.new(TEST_SAVE_PATH).call("load_payload")
    _expect(after_rejected_revivals == downed_payload, "Rejected revival attempts must leave the guardian-down checkpoint unchanged")

    player.global_position = _shrine_position(game)
    game.call("revive_guardian_at_shrine")
    await process_frame
    hud.call("_process", 0.0)
    var companions_after_first: Array = game.get("companions")
    _expect(int(game.get("ash_shard_count")) == 2, "Reviving one guardian should cost exactly two shards")
    _expect(companions_after_first.size() == 1 and int(game.call("get_fallen_companion_count")) == 1, "One revival should restore exactly one guardian and leave one slot fallen")
    var first_payload: Dictionary = STORE_SCRIPT.new(TEST_SAVE_PATH).call("load_payload")
    var first_saved_companions: Array = first_payload.get("companions", [])
    var first_saved_fallen: Array = first_payload.get("fallen_companion_slots", [])
    _expect(int(first_payload.get("ash_shard_count", -1)) == 2 and first_saved_companions.size() == 1 and first_saved_fallen.size() == 1, "The first successful G revival should automatically save its shard cost and roster state")
    if companions_after_first.size() == 1:
        var first_revived := companions_after_first[0] as CharacterBody3D
        first_revived.set_physics_process(false)
        _expect(int(first_revived.get("formation_slot")) == fallen_slots[0], "The first revival should restore the lowest fallen formation slot")
        _expect(is_equal_approx(float(first_revived.get("health")), 155.0), "A revived guardian should return at full guardian health")
    if guardian_health_bars.size() == 2 and guardian_health_values.size() == 2:
        _expect(is_equal_approx(float((guardian_health_bars[0] as ProgressBar).value), 155.0) and str((guardian_health_values[0] as Label).text) == "155 / 155", "The revived guardian's HUD slot should return to full health")
        _expect(is_equal_approx(float((guardian_health_bars[1] as ProgressBar).value), 0.0) and str((guardian_health_values[1] as Label).text) == "ساقط", "The other fallen slot should remain downed after a single revival")

    game.call("revive_guardian_at_shrine")
    await process_frame
    hud.call("_process", 0.0)
    var companions_after_second: Array = game.get("companions")
    _expect(int(game.get("ash_shard_count")) == 0, "Reviving both guardians should spend four shards total")
    _expect(companions_after_second.size() == 2 and int(game.call("get_fallen_companion_count")) == 0, "Both original formation slots should be restored")
    var second_payload: Dictionary = STORE_SCRIPT.new(TEST_SAVE_PATH).call("load_payload")
    var second_saved_companions: Array = second_payload.get("companions", [])
    var second_saved_fallen: Array = second_payload.get("fallen_companion_slots", [])
    _expect(int(second_payload.get("ash_shard_count", -1)) == 0 and second_saved_companions.size() == 2 and second_saved_fallen.is_empty(), "The second successful G revival should save the complete restored roster and remaining shards")
    _expect(is_equal_approx(player.health, 60.0), "Guardian revival must not heal or damage Kain")
    if companions_after_second.size() == 2:
        for companion_value in companions_after_second:
            var companion := companion_value as CharacterBody3D
            if companion != null:
                companion.set_physics_process(false)
        _expect(int((companions_after_second[0] as CharacterBody3D).get("formation_slot")) != int((companions_after_second[1] as CharacterBody3D).get("formation_slot")), "Restored companions must retain distinct formation slots")

    hud.call("_process", 0.0)
    var squad_label := hud.get("squad_status_label") as Label
    _expect(squad_label != null and squad_label.text.contains("2 حي") and squad_label.text.contains("0 ساقط"), "The HUD should show two living guardians and no fallen slots after recovery")
    game.call("revive_guardian_at_shrine")
    _expect(int(game.get("ash_shard_count")) == 0, "Pressing G with no fallen guardian should not spend shards")
    if guardian_health_bars.size() == 2 and guardian_health_values.size() == 2:
        _expect(is_equal_approx(float((guardian_health_bars[0] as ProgressBar).value), 155.0) and is_equal_approx(float((guardian_health_bars[1] as ProgressBar).value), 155.0), "Both guardian HUD bars should be full after both revivals")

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

func _shrine_position(game: Node3D) -> Vector3:
    return Vector3(-6.0, float(game.call("ground_height_at", -6.0, 27.0)) + 0.1, 27.0)

func _guardian_for_slot(companions: Array, slot: int) -> CharacterBody3D:
    for companion_value in companions:
        var companion := companion_value as CharacterBody3D
        if companion != null and int(companion.get("formation_slot")) == slot:
            return companion
    return null

func _expect(condition: bool, message: String) -> void:
    if not condition:
        _fail(message)

func _fail(message: String) -> void:
    failures.append(message)

func _finish() -> void:
    _cleanup_test_files()
    if failures.is_empty():
        print("GUARDIAN_SHRINE_REVIVAL_TESTS=PASS")
        quit(0)
        return
    for failure in failures:
        push_error(failure)
    print("GUARDIAN_SHRINE_REVIVAL_TESTS=FAIL count=%d" % failures.size())
    quit(1)

func _cleanup_test_files() -> void:
    for suffix in ["", ".tmp", ".bak"]:
        var absolute_path := ProjectSettings.globalize_path(TEST_SAVE_PATH + suffix)
        if FileAccess.file_exists(absolute_path):
            DirAccess.remove_absolute(absolute_path)
