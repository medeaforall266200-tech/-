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
const EXTERNAL_DIR := "res://assets/egypt_art/external/"
const RIGGED_EXPECTATIONS := {
    "golem": {"minimum_bones": 50, "clips": ["idle", "smash", "walk"]},
    "animated_woman": {"minimum_bones": 50, "clips": ["idle", "walk", "run"]},
    "desert_queen": {"minimum_bones": 20, "clips": ["walk", "run"]},
    "cozy_villager_blacksmith": {"minimum_bones": 19, "clips": ["idle", "walk", "run", "wave", "jump"]},
}
const STATIC_MODELS: Array[String] = ["anubis_warrior", "egyptian_queen_statue", "egyptian_pharaoh", "sphinx"]
const MANDATORY_CREDITS_FILES: Array[String] = [
    "golem.glb", "ghost.glb", "animated_woman.glb", "desert_queen.glb",
    "egyptian_queen_statue.glb", "egyptian_pharaoh.glb", "anubis_warrior.glb",
    "sphinx.glb", "mummy_case.glb", "mummy.glb", "mudeater.glb", "monk.glb", "bartender.glb",
    "cozy_villager_blacksmith.glb",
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
    _check_external_model_quality()
    _check_external_assignments()
    _check_credits_coverage()
    await _check_showcase_and_sockets()
    await process_frame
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
        var model := _load_model(path)
        if model == null:
            continue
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

func _load_model(path: String) -> Node3D:
    if not ResourceLoader.exists(path):
        failures.append("Missing GLB resource: " + path)
        return null
    var packed := ResourceLoader.load(path) as PackedScene
    if packed == null:
        failures.append("GLB did not import as PackedScene: " + path)
        return null
    var model := packed.instantiate() as Node3D
    if model == null:
        failures.append("GLB root is not Node3D: " + path)
        return null
    if model.find_children("*", "MeshInstance3D", true, false).is_empty():
        failures.append("GLB contains no MeshInstance3D: " + path)
    return model

func _check_rigged_external(asset_name: String, minimum_bones: int, required_clips: Array) -> void:
    var path := EXTERNAL_DIR + asset_name + ".glb"
    var model := _load_model(path)
    if model == null:
        return
    var skeletons := model.find_children("*", "Skeleton3D", true, false)
    var bone_count := 0
    for skeleton_node in skeletons:
        bone_count = maxi(bone_count, (skeleton_node as Skeleton3D).get_bone_count())
    if bone_count < minimum_bones:
        failures.append("Rigged GLB has %d bones; expected at least %d: %s" % [bone_count, minimum_bones, path])
    var available_clips: Array[String] = []
    for player_node in model.find_children("*", "AnimationPlayer", true, false):
        var player := player_node as AnimationPlayer
        if player == null:
            continue
        for animation_name in player.get_animation_list():
            available_clips.append(String(animation_name).to_lower())
    for required_clip in required_clips:
        var found := false
        for available_clip in available_clips:
            if String(required_clip).to_lower() in available_clip:
                found = true
                break
        if not found:
            failures.append("Rigged GLB is missing animation '%s': %s" % [required_clip, path])
    model.free()

func _check_static_external(asset_name: String) -> void:
    var path := EXTERNAL_DIR + asset_name + ".glb"
    var model := _load_model(path)
    if model == null:
        return
    if not model.find_children("*", "Skeleton3D", true, false).is_empty():
        failures.append("Static Mint model unexpectedly contains a skeleton: " + path)
    if not model.find_children("*", "AnimationPlayer", true, false).is_empty():
        failures.append("Static Mint model unexpectedly contains animation tracks: " + path)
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
        "res://assets/egypt_art/icons/basic_attack.png",
        "res://assets/egypt_art/icons/q_blade.png",
        "res://assets/egypt_art/icons/w_shield.png",
        "res://assets/egypt_art/icons/e_dash.png",
        "res://assets/egypt_art/icons/r_storm.png",
        "res://assets/egypt_art/icons/t_squad.png",
        "res://assets/egypt_art/vfx/cethiel_classic/frame_01.png",
        "res://assets/egypt_art/vfx/pvfx/telegraph/frames/frame_01.png",
        "res://assets/egypt_art/vfx/pvfx/parry/frames/frame_01.png",
        "res://assets/egypt_art/vfx/kenney/star_01.png",
        "res://assets/egypt_art/vfx/kenney/smoke_03.png",
        "res://assets/egypt_art/vfx/kenney/star_01_alpha.png",
        "res://assets/egypt_art/vfx/kenney/smoke_03_alpha.png",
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
    var external_manifest_paths := {}
    for asset_value in manifest.get("assets", []):
        if not asset_value is Dictionary:
            continue
        var asset: Dictionary = asset_value
        var path := str(asset.get("model_path", ""))
        if not path.begins_with(EXTERNAL_DIR):
            continue
        external_manifest_paths[path.get_file()] = true
        if str(asset.get("source", "")).is_empty() or str(asset.get("source_url", "")).is_empty():
            failures.append("External manifest asset lacks creator/source URL: " + path)
        if str(asset.get("license", "")) not in ["CC0", "CC0 1.0", "CC-BY 3.0"]:
            failures.append("External manifest asset does not declare CC0/CC-BY: " + path)
    for file_name in MANDATORY_CREDITS_FILES:
        if not external_manifest_paths.has(file_name):
            failures.append("External model is missing a manifest source/license entry: " + file_name)

func _check_external_model_quality() -> void:
    for asset_name in RIGGED_EXPECTATIONS.keys():
        var expectations: Dictionary = RIGGED_EXPECTATIONS[asset_name]
        _check_rigged_external(String(asset_name), int(expectations["minimum_bones"]), expectations["clips"])
    for asset_name in STATIC_MODELS:
        _check_static_external(asset_name)

    var sphinx_model := _load_model(EXTERNAL_DIR + "sphinx.glb")
    if sphinx_model != null:
        var sphinx_meshes := sphinx_model.find_children("*", "MeshInstance3D", true, false)
        if sphinx_meshes.size() != 1:
            failures.append("Mint Sphinx must remain one textured mesh, got %d: %s" % [sphinx_meshes.size(), EXTERNAL_DIR + "sphinx.glb"])
        else:
            var sphinx_mesh := sphinx_meshes[0] as MeshInstance3D
            if sphinx_mesh.mesh == null or sphinx_mesh.mesh.get_surface_count() != 1:
                failures.append("Mint Sphinx mesh no longer has one imported surface")
            else:
                var triangle_count := sphinx_mesh.mesh.get_faces().size() / 3
                if triangle_count != 19786:
                    failures.append("Mint Sphinx triangle count changed: expected 19786, got %d" % triangle_count)
                var sphinx_material := sphinx_mesh.get_active_material(0) as StandardMaterial3D
                if sphinx_material == null or sphinx_material.albedo_texture == null:
                    failures.append("Mint Sphinx material is missing its imported albedo texture")
        sphinx_model.free()

    var ghost := _load_model(EXTERNAL_DIR + "ghost.glb")
    if ghost != null:
        if ghost.find_children("*", "Skeleton3D", true, false).is_empty():
            failures.append("Ghost source GLB no longer has its skinned Skeleton3D")
        if not ghost.find_children("*", "AnimationPlayer", true, false).is_empty():
            failures.append("Ghost is documented as a static pose but has unexpected animation tracks")
        ghost.free()

    for asset_name in ["sphinx", "mummy_case", "mummy", "mudeater", "monk", "bartender", "cozy_villager_blacksmith"]:
        var model := _load_model(EXTERNAL_DIR + asset_name + ".glb")
        if model != null:
            model.free()
    for excluded_name in ["witch.glb", "worker.glb", "egyptian_soldier.glb", "ancient_egyptian_soldier.glb"]:
        if ResourceLoader.exists(EXTERNAL_DIR + excluded_name):
            failures.append("Unselected model should not be packaged: " + excluded_name)

func _check_external_assignments() -> void:
    var sphinx := EgyptArtFactory.build_npc({"id": "broken_sphinx", "art_profile": "broken_basalt_sphinx"})
    var sphinx_rig := sphinx.get_node_or_null("GLB_Swap_Anchor/ProceduralRigPlaceholder")
    if sphinx_rig == null or sphinx_rig.find_child("CC0_Sphinx", true, false) == null:
        failures.append("Broken Sphinx does not use its licensed external model")
    if sphinx_rig != null and sphinx_rig.find_child("BrokenBasaltSphinxBust", true, false) != null:
        failures.append("Procedural Sphinx bust remains alongside the imported model")
    sphinx.free()

    var scribe := EgyptArtFactory.build_npc({"id": "merit", "art_profile": "scribe_papyrus", "palette": {}})
    if scribe.find_child("CC0_Bartender", true, false) == null:
        failures.append("Merit does not use the inspected Bartender GLB")
    scribe.free()
    var smith := EgyptArtFactory.build_npc({"id": "horus_aa", "art_profile": "blind_forge_smith", "palette": {}})
    if smith.find_child("CC0_CozyBlacksmith", true, false) == null:
        failures.append("Horus-Aa does not use the inspected Grab3D Blacksmith GLB")
    if smith.find_child("CC0_Monk", true, false) != null:
        failures.append("Generic Monk remains alongside the Horus-Aa blacksmith GLB")
    if smith.find_child("Blindfold", true, false) == null:
        failures.append("Horus-Aa blacksmith is missing its locally authored blindfold")
    if smith.find_child("ForgeApron", true, false) != null:
        failures.append("Procedural apron duplicates the blacksmith's source apron")
    smith.free()

    var merchant := EgyptArtFactory.build_npc({"id": "nefret", "art_profile": "oasis_gem_merchant", "palette": {}})
    if merchant.find_child("CC0_AnimatedWoman", true, false) == null:
        failures.append("Nefert-Im-Het does not use the inspected rigged Animated Woman GLB")
    if merchant.find_child("BodyRig_Tunic", true, false) != null or merchant.find_child("HeadRig", true, false) != null:
        failures.append("Generic human body remains alongside the gem trader GLB")
    if merchant.find_child("MerchantBroadCollar", true, false) == null or merchant.find_child("MerchantGoldHeadband", true, false) == null:
        failures.append("Gem trader is missing authored Egyptian visual styling")
    merchant.free()

    var seba := EgyptArtFactory.build_npc({"id": "seba", "art_profile": "ghost_caravan_navigator", "palette": {}})
    if seba.get_node_or_null("GLB_Swap_Anchor/ProceduralRigPlaceholder") == null:
        failures.append("NPC factory dropped the visual swap placeholder contract")
    if seba.find_child("CC0_Ghost", true, false) == null:
        failures.append("Ghost model was not assigned to the caravan navigator")
    seba.free()

    var priestess := EgyptArtFactory.build_npc({"id": "izi_mut", "art_profile": "balance_priestess", "palette": {}})
    if priestess.find_child("CC0_DesertQueen", true, false) == null:
        failures.append("Izi-Mut does not use the inspected rigged Desert Queen")
    if priestess.find_child("BodyRig_Tunic", true, false) != null or priestess.find_child("HeadRig", true, false) != null:
        failures.append("Generic human body remains alongside the priestess GLB")
    priestess.free()

    var ghoul := EgyptArtFactory.build_enemy({"id": "ba_ghoul", "art_profile": "ba_ghoul"})
    if ghoul.find_child("CC0_Mudeater", true, false) == null:
        failures.append("Mudeater model was not assigned to the ghoul")
    ghoul.free()
    var warden := EgyptArtFactory.build_enemy({"id": "mummified_seal_warden", "art_profile": "seal_warden"})
    if warden.find_child("CC0_Mummy", true, false) == null:
        failures.append("Mummy model was not assigned to the seal warden")
    warden.free()

    var ka_double := EgyptArtFactory.build_enemy({"id": "ka_double", "art_profile": "shadow_double"})
    if ka_double.find_child("CC0_AnubisWarrior", true, false) == null:
        failures.append("Ka-Double does not use the inspected static Anubis Warrior GLB")
    ka_double.free()
    var nile_bride := EgyptArtFactory.build_enemy({"id": "nile_bride", "art_profile": "nile_bride"})
    if nile_bride.find_child("CC0_NileBrideQueen", true, false) == null:
        failures.append("Nile Bride does not use the inspected Egyptian Queen mesh")
    if nile_bride.find_child("DrownedVeilRobe", true, false) == null or nile_bride.find_child("NileVeil", true, false) == null:
        failures.append("Nile Bride is missing its locally authored water veil/robe")
    nile_bride.free()
    var sen_amon := EgyptArtFactory.build_enemy({"id": "sen_amon", "art_profile": "sun_throne_usurper"})
    if sen_amon.find_child("CC0_EgyptianPharaoh", true, false) == null:
        failures.append("Sen-Amon does not use the inspected Egyptian Pharaoh mesh")
    sen_amon.free()

    var boss := EgyptArtFactory.build_boss({"id": "gatebreaker_warden", "art_profile": "ash_gate_boss"})
    if boss.find_child("CC0_Golem", true, false) == null:
        failures.append("Golem model was not assigned to the gatebreaker")
    boss.free()

func _check_credits_coverage() -> void:
    var credits_path := "res://assets/CREDITS.md"
    if not FileAccess.file_exists(credits_path):
        failures.append("Asset credits file is missing")
        return
    var credits := FileAccess.get_file_as_string(credits_path)
    var external_dir := DirAccess.open(EXTERNAL_DIR)
    if external_dir == null:
        failures.append("External asset directory is missing")
        return
    for file_name in external_dir.get_files():
        if file_name.to_lower().ends_with(".glb") and not credits.contains(file_name):
            failures.append("Bundled GLB has no matching credit entry: " + file_name)
    for file_name in MANDATORY_CREDITS_FILES:
        if not credits.contains(file_name):
            failures.append("Required asset is missing from credits: " + file_name)
    if not credits.contains("CC0 1.0") or not credits.contains("CC-BY 3.0"):
        failures.append("Credits do not retain the required open license labels")
    if not credits.contains("الذكاء الاصطناعي") or not credits.contains("بلا AnimationPlayer"):
        failures.append("Credits omit model origin or static-animation disclosures")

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
    for effect_name in ["CethielClassicSlash_CC0_Animated", "PVFX_AOE_CircleWarn_Amber", "PVFX_Parry_Lit"]:
        var effect := showcase.find_child(effect_name, true, false) as AnimatedSprite3D
        if effect == null or effect.sprite_frames == null or effect.sprite_frames.get_frame_count(effect.animation) == 0:
            failures.append("Showcase VFX is missing animation frames: " + effect_name)
    for particle_name in ["Kenney_CC0_AshEmbers", "Kenney_CC0_AshSmoke"]:
        var particles := showcase.find_child(particle_name, true, false) as GPUParticles3D
        if particles == null or not particles.emitting or particles.draw_pass_1 == null:
            failures.append("Showcase is missing the Kenney CC0 particle system: " + particle_name)
            continue
        var quad := particles.draw_pass_1 as QuadMesh
        var material := quad.material as StandardMaterial3D if quad != null else null
        if material == null or material.albedo_texture == null:
            failures.append("Kenney particle draw pass is missing its source texture: " + particle_name)
    for model_name in ["CC0_Golem", "CC0_AnimatedWoman", "CC0_DesertQueen", "CC0_AnubisWarrior", "CC0_NileBrideQueen", "CC0_EgyptianPharaoh", "CC0_Sphinx", "CC0_CozyBlacksmith"]:
        if showcase.find_child(model_name, true, false) == null:
            failures.append("Showcase is missing selected external model: " + model_name)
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
