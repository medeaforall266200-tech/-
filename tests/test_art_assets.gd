extends SceneTree

const CHARACTER_MODELS: Array[String] = [
    "res://assets/models/characters/kain_sekht.glb",
    "res://assets/models/characters/human_male_npc.glb",
    "res://assets/models/characters/human_female_npc.glb",
    "res://assets/models/characters/human_female_robe.glb",
]
const RUIN_MODELS: Array[String] = [
    "res://assets/models/ruins/ruin_arch_01.glb",
    "res://assets/models/ruins/temple_ruin_01.glb",
    "res://assets/models/ruins/ruin_wall_segment_01.glb",
]
const SOCKET_NAMES: Array[String] = [
    "Socket_Weapon_L",
    "Socket_Weapon_R",
    "Socket_Gem_01",
    "Socket_Gem_02",
    "Socket_Gem_03",
]

var failures: Array[String] = []

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    _check_model_files(CHARACTER_MODELS, true)
    _check_model_files(RUIN_MODELS, false)
    _check_material("res://assets/egypt_art/materials/slate_floor_pbr.tres")
    _check_material("res://assets/egypt_art/materials/rock063_pbr.tres")
    _check_textures_and_audio()
    _check_data_contract()
    await _check_showcase_and_sockets()
    if failures.is_empty():
        print("ART_ASSET_TESTS=PASS")
        quit(0)
        return
    for failure in failures:
        push_error(failure)
    print("ART_ASSET_TESTS=FAIL count=%d" % failures.size())
    quit(1)

func _check_model_files(paths: Array[String], expect_animation: bool) -> void:
    for path in paths:
        if not ResourceLoader.exists(path):
            failures.append("Missing GLB resource: " + path)
            continue
        var packed := ResourceLoader.load(path) as PackedScene
        if packed == null:
            failures.append("GLB did not import as PackedScene: " + path)
            continue
        var model := packed.instantiate() as Node3D
        if model == null:
            failures.append("GLB root is not Node3D: " + path)
            continue
        var meshes := model.find_children("*", "MeshInstance3D", true, false)
        if meshes.is_empty():
            failures.append("GLB contains no MeshInstance3D: " + path)
        if expect_animation:
            var players := model.find_children("*", "AnimationPlayer", true, false)
            if players.is_empty():
                failures.append("Character GLB has no AnimationPlayer: " + path)
            else:
                var idle_name := "human_female_idle" if "female" in path else "human_male_idle"
                var found_idle := false
                for player_node in players:
                    var player := player_node as AnimationPlayer
                    if player != null and player.has_animation(idle_name):
                        found_idle = true
                if not found_idle:
                    failures.append("Character GLB missing idle animation %s: %s" % [idle_name, path])
        model.free()

func _check_material(path: String) -> void:
    if not ResourceLoader.exists(path):
        failures.append("Missing PBR material: " + path)
        return
    if ResourceLoader.load(path) is not StandardMaterial3D:
        failures.append("PBR material failed to load as StandardMaterial3D: " + path)

func _check_textures_and_audio() -> void:
    var paths := [
        "res://assets/vfx/slash_jab_big.png",
        "res://assets/vfx/slash_leap_big.png",
        "res://assets/audio/combat_swing.wav",
        "res://assets/audio/combat_hit.wav",
        "res://assets/audio/spell_darkness.wav",
        "res://assets/audio/spell_teleport.wav",
        "res://assets/audio/monster_witch.wav",
        "res://assets/audio/monster_animated_object.wav",
        "res://assets/audio/environment_water_wave.wav",
    ]
    for path in paths:
        if not ResourceLoader.exists(path) or ResourceLoader.load(path) == null:
            failures.append("Missing or unloadable art/audio asset: " + path)

func _check_data_contract() -> void:
    var npc_data := _read_json("res://data/lore_npcs.json")
    var enemy_data := _read_json("res://data/enemy_roster.json")
    var manifest := _read_json("res://assets/egypt_art/art_asset_manifest.json")
    var gear_data := _read_json("res://data/gear_and_gems.json")
    if npc_data.get("npcs", []).size() != 6:
        failures.append("NPC roster changed unexpectedly")
    if enemy_data.get("enemies", []).size() != 6:
        failures.append("Enemy roster changed unexpectedly")
    if gear_data.is_empty():
        failures.append("Gear/gem JSON failed to parse")
    if manifest.get("swap_contract", {}).get("socket_names", []).size() != 5:
        failures.append("Manifest does not declare all five visual sockets")

func _read_json(path: String) -> Dictionary:
    if not FileAccess.file_exists(path):
        failures.append("Missing JSON file: " + path)
        return {}
    var value = JSON.parse_string(FileAccess.get_file_as_string(path))
    if not value is Dictionary:
        failures.append("Invalid JSON document: " + path)
        return {}
    return value

func _check_showcase_and_sockets() -> void:
    var packed := ResourceLoader.load("res://scenes/art_showcase.tscn") as PackedScene
    if packed == null:
        failures.append("Showcase scene failed to load")
        return
    var showcase := packed.instantiate()
    root.add_child(showcase)
    await process_frame
    var kain := showcase.find_child("KainHeroShowcase_DecoupledVisualRoot", true, false) as Node3D
    if kain == null:
        failures.append("Kain visual root was not created")
        showcase.queue_free()
        return
    var slot := kain.get_node_or_null("GLB_Swap_Anchor")
    if slot == null:
        failures.append("Kain GLB_Swap_Anchor is missing")
        showcase.queue_free()
        return
    var sockets_before := _socket_name_set(slot)
    for socket_name in SOCKET_NAMES:
        if not sockets_before.has(socket_name):
            failures.append("Kain socket missing before replacement: " + socket_name)
    var replacement := ResourceLoader.load("res://assets/models/characters/human_male_npc.glb") as PackedScene
    if replacement == null or not slot.install_scene(replacement, 1.0):
        failures.append("Kain visual swap did not install imported GLB")
    else:
        var sockets_after := _socket_name_set(slot)
        for socket_name in SOCKET_NAMES:
            if not sockets_after.has(socket_name):
                failures.append("Kain socket missing after replacement: " + socket_name)
    showcase.queue_free()

func _socket_name_set(slot: Node) -> Dictionary:
    var result := {}
    for node in slot.find_children("Socket_*", "Node3D", true, false):
        result[node.name] = true
    return result
