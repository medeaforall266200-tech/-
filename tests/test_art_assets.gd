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
const USER_GLB_MOTION_PROFILES := {
    "model_a_figure_1_rigged.glb": {"walk_frames": 28, "run_frames": 12, "run_stance": 0.412},
    "model_a_figure_2_rigged.glb": {"walk_frames": 26, "run_frames": 12, "run_stance": 0.416},
    "model_a_figure_3_rigged.glb": {"walk_frames": 20, "run_frames": 8, "run_stance": 0.345},
    "model_b_guard_1_rigged.glb": {"walk_frames": 32, "run_frames": 12, "run_stance": 0.425},
    "model_b_guard_2_rigged.glb": {"walk_frames": 34, "run_frames": 12, "run_stance": 0.425},
    "model_b_guard_3_rigged.glb": {"walk_frames": 24, "run_frames": 8, "run_stance": 0.351},
}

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
    await _check_user_upload_assets()
    _check_credits_coverage()
    await _check_showcase_and_sockets()
    await process_frame
    await _check_combat_presentation_integration()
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

func _check_user_upload_assets() -> void:
    var base := "res://assets/egypt_art/user_uploads/"
    var expected_triangles := {
        "model_a_figure_1_rigged.glb": 32942,
        "model_a_figure_2_rigged.glb": 32320,
        "model_a_figure_3_rigged.glb": 18492,
        "model_b_guard_1_rigged.glb": 30290,
        "model_b_guard_2_rigged.glb": 44360,
        "model_b_guard_3_rigged.glb": 38906,
    }
    var host := Node3D.new()
    root.add_child(host)
    for file_name_value in expected_triangles.keys():
        var file_name := String(file_name_value)
        var model := _load_model(base + file_name)
        if model == null:
            continue
        host.add_child(model)
        var skeletons := model.find_children("*", "Skeleton3D", true, false)
        var players := model.find_children("*", "AnimationPlayer", true, false)
        if skeletons.is_empty() or players.is_empty():
            failures.append("User GLB is missing its provisional local rig or clips: " + file_name)
            model.queue_free()
            await process_frame
            continue
        var skeleton := skeletons[0] as Skeleton3D
        var player := players[0] as AnimationPlayer
        var motion_profile: Dictionary = USER_GLB_MOTION_PROFILES[file_name]
        if skeleton.get_bone_count() != 20:
            failures.append("User GLB should import exactly 20 local bones: %s (%d)" % [file_name, skeleton.get_bone_count()])
        for clip_name in ["Idle_Breath", "Walk", "Run"]:
            if not player.has_animation(clip_name):
                failures.append("User GLB is missing provisional local clip %s: %s" % [clip_name, file_name])
        if player.has_animation("Walk"):
            var expected_walk_length := float(motion_profile["walk_frames"]) / 24.0
            if absf(player.get_animation("Walk").length - expected_walk_length) > 0.015:
                failures.append("User GLB role-specific Walk duration changed: %s expected %.3fs, got %.3fs" % [file_name, expected_walk_length, player.get_animation("Walk").length])
        if player.has_animation("Run"):
            var expected_run_length := float(motion_profile["run_frames"]) / 24.0
            if absf(player.get_animation("Run").length - expected_run_length) > 0.015 or player.get_animation("Run").get_track_count() == 0:
                failures.append("User GLB role-specific Run duration/tracks changed: %s expected %.3fs, got %.3fs" % [file_name, expected_run_length, player.get_animation("Run").length])
        for clip_name in ["Local_Approx_Attack_Slash", "Local_Approx_Guard", "Local_Approx_Hit_Recoil", "Local_Approx_Fall"]:
            if not player.has_animation(clip_name):
                failures.append("User GLB is missing locally authored keyframed clip %s: %s" % [clip_name, file_name])
                continue
            var clip := player.get_animation(clip_name)
            if clip.length < 0.5 or clip.get_track_count() == 0:
                failures.append("User GLB local action clip has no useful duration/tracks: %s / %s" % [file_name, clip_name])
                continue
            player.play("Idle_Breath")
            player.seek(0.0, true)
            player.pause()
            await process_frame
            var rest_poses: Array[Transform3D] = []
            for bone_index in skeleton.get_bone_count():
                rest_poses.append(skeleton.get_bone_pose(bone_index))
            player.play(clip_name)
            player.seek(clip.length * 0.55, true)
            player.pause()
            await process_frame
            var max_joint_delta := 0.0
            for bone_index in skeleton.get_bone_count():
                var rest_pose := rest_poses[bone_index]
                var animated_pose := skeleton.get_bone_pose(bone_index)
                var joint_delta := rad_to_deg(rest_pose.basis.get_rotation_quaternion().angle_to(animated_pose.basis.get_rotation_quaternion()))
                max_joint_delta = maxf(max_joint_delta, joint_delta)
            print("USER_GLB_ACTION_METRIC model=%s clip=%s max_joint_rotation_degrees=%.1f" % [file_name, clip_name, max_joint_delta])
            if max_joint_delta < 8.0:
                failures.append("User GLB local clip has no measurable joint movement: %s / %s (%.1f°)" % [file_name, clip_name, max_joint_delta])
        var imported_meshes := model.find_children("*", "MeshInstance3D", true, false)
        if imported_meshes.size() != 1:
            failures.append("User GLB should contain only its weighted character mesh after helper cleanup: %s (%d meshes)" % [file_name, imported_meshes.size()])
        if player.has_animation("Walk"):
            var thigh := skeleton.find_bone("thigh.L")
            var shin := skeleton.find_bone("shin.L")
            if thigh < 0 or shin < 0:
                failures.append("User GLB walk rig is missing expected leg bones: " + file_name)
            else:
                player.play("Walk")
                player.pause()
                player.seek(0.0, true)
                await process_frame
                var thigh_start := skeleton.get_bone_pose(thigh).basis.get_rotation_quaternion()
                var shin_start := skeleton.get_bone_pose(shin).basis.get_rotation_quaternion()
                var thigh_range := 0.0
                var shin_range := 0.0
                for sample_index in range(1, 25):
                    player.seek(player.get_animation("Walk").length * float(sample_index) / 24.0, true)
                    await process_frame
                    thigh_range = maxf(thigh_range, rad_to_deg(thigh_start.angle_to(skeleton.get_bone_pose(thigh).basis.get_rotation_quaternion())))
                    shin_range = maxf(shin_range, rad_to_deg(shin_start.angle_to(skeleton.get_bone_pose(shin).basis.get_rotation_quaternion())))
                print("USER_GLB_LOCOMOTION_METRIC model=%s clip=Walk max_thigh=%.1f° max_shin=%.1f°" % [file_name, thigh_range, shin_range])
                if thigh_range < 8.0 or shin_range < 4.0:
                    failures.append("User GLB Walk clip has insufficient full-cycle leg motion: %s (thigh %.1f°, shin %.1f°)" % [file_name, thigh_range, shin_range])
        var run_thigh := skeleton.find_bone("thigh.L")
        var run_shin := skeleton.find_bone("shin.L")
        if player.has_animation("Run") and run_thigh >= 0 and run_shin >= 0:
            player.play("Run")
            player.pause()
            player.seek(0.0, true)
            await process_frame
            var run_thigh_start := skeleton.get_bone_pose(run_thigh).basis.get_rotation_quaternion()
            var run_shin_start := skeleton.get_bone_pose(run_shin).basis.get_rotation_quaternion()
            var run_thigh_range := 0.0
            var run_shin_range := 0.0
            for sample_index in range(1, 25):
                player.seek(player.get_animation("Run").length * float(sample_index) / 24.0, true)
                await process_frame
                run_thigh_range = maxf(run_thigh_range, rad_to_deg(run_thigh_start.angle_to(skeleton.get_bone_pose(run_thigh).basis.get_rotation_quaternion())))
                run_shin_range = maxf(run_shin_range, rad_to_deg(run_shin_start.angle_to(skeleton.get_bone_pose(run_shin).basis.get_rotation_quaternion())))
            print("USER_GLB_LOCOMOTION_METRIC model=%s clip=Run max_thigh=%.1f° max_shin=%.1f°" % [file_name, run_thigh_range, run_shin_range])
            if run_thigh_range < 8.0 or run_shin_range < 4.0:
                failures.append("User GLB Run clip has insufficient full-cycle leg motion: %s (thigh %.1f°, shin %.1f°)" % [file_name, run_thigh_range, run_shin_range])
        model.queue_free()
        await process_frame

    var blade := _load_model(base + "model_a_blade_prop.glb")
    if blade != null:
        if not blade.find_children("*", "Skeleton3D", true, false).is_empty():
            failures.append("Separated blade prop should remain static")
        if not blade.find_children("*", "AnimationPlayer", true, false).is_empty():
            failures.append("Separated blade prop unexpectedly contains animation")
        blade.free()
    for retired_file in ["model_a_figure_2_opt.glb", "model_a_figure_3_opt.glb", "model_b_guard_2_opt.glb"]:
        if FileAccess.file_exists(base + retired_file):
            failures.append("Superseded static user GLB remains in the project: " + retired_file)
    var comparison_scene := ResourceLoader.load("res://scenes/user_glb_comparison.tscn") as PackedScene
    if comparison_scene == null:
        failures.append("User GLB comparison scene failed to load")
    else:
        var comparison := comparison_scene.instantiate()
        host.add_child(comparison)
        await process_frame
        for file_name_value in expected_triangles.keys():
            var file_name := String(file_name_value)
            var base_name := file_name.get_basename()
            for clip_name in ["Walk", "Run"]:
                var displayed_model := comparison.find_child(base_name + "_" + clip_name, true, false) as Node3D
                if displayed_model == null:
                    failures.append("Comparison scene is missing %s pose for %s" % [clip_name, file_name])
                    continue
                var displayed_players := displayed_model.find_children("*", "AnimationPlayer", true, false)
                if displayed_players.is_empty():
                    failures.append("Comparison model has no AnimationPlayer: " + file_name)
                else:
                    var displayed_player := displayed_players[0] as AnimationPlayer
                    if not displayed_player.is_playing() or displayed_player.current_animation != clip_name:
                        failures.append("Comparison model is not playing %s: %s" % [clip_name, file_name])
        comparison.queue_free()
        await process_frame
    host.queue_free()
    await process_frame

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
    var combat_presentation: Dictionary = manifest.get("combat_presentation", {})
    if str(combat_presentation.get("script", "")) != "res://scripts/combat_presentation.gd" or str(combat_presentation.get("mode", "")) != "visual_and_audio_only":
        failures.append("Manifest is missing the presentation-only combat layer contract")
    var expected_combat_events := ["basic_attack_and_q", "basic_attack_and_q_hit", "ward_parry_and_successful_block", "phantom_dash", "boss_aoe_telegraph", "twin_tempest_ultimate_start"]
    var wired_combat_events := {}
    for integration_value in combat_presentation.get("integrations", []):
        if not integration_value is Dictionary:
            continue
        var integration: Dictionary = integration_value
        var event_name := str(integration.get("event", ""))
        wired_combat_events[event_name] = true
        if not bool(integration.get("visual_only", false)):
            failures.append("Combat manifest integration is not marked visual-only: " + event_name)
    for event_name in expected_combat_events:
        if not wired_combat_events.has(event_name):
            failures.append("Combat manifest event is missing: " + event_name)
    var combat_asset_licenses := {}
    var external_manifest_paths := {}
    for asset_value in manifest.get("assets", []):
        if not asset_value is Dictionary:
            continue
        var asset: Dictionary = asset_value
        combat_asset_licenses[str(asset.get("id", ""))] = str(asset.get("license", ""))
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
    var required_combat_licenses := {
        "cethiel_combat_slash": "CC0",
        "pvfx_parry": "CC0 1.0",
        "pvfx_aoe_telegraph": "CC0 1.0",
        "combat_swing": "CC-BY 3.0",
        "combat_hit": "CC-BY 3.0",
        "darkness_spell": "CC-BY 3.0",
        "teleport_spell": "CC-BY 3.0",
    }
    for asset_id in required_combat_licenses:
        if str(combat_asset_licenses.get(asset_id, "")) != str(required_combat_licenses[asset_id]):
            failures.append("Combat asset source/license is missing or changed in manifest: " + asset_id)
    _check_character_model_audit(manifest)
    var user_audit: Dictionary = manifest.get("user_upload_audit", {})
    var processing: Dictionary = user_audit.get("processing", {})
    var helper_cleanup: Dictionary = processing.get("unweighted_helper_cleanup", {})
    if str(helper_cleanup.get("removed_object", "")) != "Icosphere" or int(helper_cleanup.get("per_model_vertices", 0)) != 42 or int(helper_cleanup.get("per_model_triangles", 0)) != 80:
        failures.append("User GLB unweighted-helper cleanup is missing its measured mesh details")
    var gameplay_variants: Dictionary = processing.get("gameplay_visual_variants", {})
    var required_user_action_clips := ["Local_Approx_Attack_Slash", "Local_Approx_Guard", "Local_Approx_Hit_Recoil", "Local_Approx_Fall"]
    for clip_name in required_user_action_clips:
        if not gameplay_variants.get("additional_action_clips_present", []).has(clip_name):
            failures.append("User GLB action clip is missing from the manifest: " + clip_name)
    if not bool(gameplay_variants.get("attack_animation_clips_present", false)):
        failures.append("Manifest incorrectly reports that local attack presentation clips are absent")
    var rigged_model_count := 0
    for model_value in user_audit.get("models", []):
        if not model_value is Dictionary or int(model_value.get("joints", 0)) != 20:
            continue
        rigged_model_count += 1
        for clip_name in ["Idle_Breath", "Walk", "Run"] + required_user_action_clips:
            if not model_value.get("clips", []).has(clip_name):
                failures.append("User GLB manifest entry is missing %s: %s" % [clip_name, str(model_value.get("path", ""))])
    if rigged_model_count != 6:
        failures.append("Manifest should document exactly six 20-bone user GLBs")
    var basecolor_tuning: Dictionary = processing.get("basecolor_tuning", {})
    var before_rgb: Array = basecolor_tuning.get("visible_rgb_mean_before", [])
    var after_rgb: Array = basecolor_tuning.get("visible_rgb_mean_after", [])
    if not is_equal_approx(float(basecolor_tuning.get("gamma", 0.0)), 0.75):
        failures.append("User GLB B base-color gamma adjustment is missing from the manifest")
    if before_rgb.size() != 3 or after_rgb.size() != 3:
        failures.append("User GLB B base-color RGB measurements are missing")
    else:
        for channel in range(3):
            if float(after_rgb[channel]) <= float(before_rgb[channel]):
                failures.append("User GLB B base-color channel did not brighten")
    if not bool(basecolor_tuning.get("alpha_preserved", false)) or bool(basecolor_tuning.get("metallic_roughness_texture_changed", true)):
        failures.append("User GLB B texture adjustment must preserve alpha and leave metal/roughness unchanged")
    var run_preview := str(gameplay_variants.get("runtime_preview", ""))
    if run_preview != "res://screenshots/user_glb_run_gameplay.png" or not ResourceLoader.exists(run_preview):
        failures.append("Manifest is missing the latest Godot gameplay Run preview")
    var walk_run_preview := str(processing.get("comparison_preview", ""))
    if walk_run_preview != "res://screenshots/user_glb_walk_run_project_scene.png" or not ResourceLoader.exists(walk_run_preview):
        failures.append("Manifest is missing the current Walk/Run project-scene comparison")
    var brightened_preview := str(processing.get("combat_clip_preview", ""))
    if brightened_preview != "res://screenshots/user_glb_combat_clips_brightened.png" or not ResourceLoader.exists(brightened_preview):
        failures.append("Manifest must preserve the prior brighter combat-clip preview")

func _check_character_model_audit(manifest: Dictionary) -> void:
    var audit_value = manifest.get("character_model_audit", {})
    if not audit_value is Dictionary:
        failures.append("Character model audit record is missing or malformed")
        return
    var audit: Dictionary = audit_value
    if str(audit.get("status", "")) != "no_replacements_accepted":
        failures.append("Character audit must state that no replacement was accepted")
    if str(audit.get("engine", "")) != "Godot 4.7.2":
        failures.append("Character audit did not record the verified Godot version")

    var expected_paths := {
        "kain_visual": "res://assets/models/characters/kain_sekht.glb",
        "sen_amon": EXTERNAL_DIR + "egyptian_pharaoh.glb",
        "ka_double": EXTERNAL_DIR + "anubis_warrior.glb",
        "nile_bride": EXTERNAL_DIR + "egyptian_queen_statue.glb",
    }
    var actual_assets := {}
    for asset_value in manifest.get("assets", []):
        if asset_value is Dictionary:
            var asset: Dictionary = asset_value
            actual_assets[str(asset.get("id", ""))] = asset
    var audited_roles := {}
    for role_value in audit.get("roles", []):
        if role_value is Dictionary:
            var role: Dictionary = role_value
            audited_roles[str(role.get("id", ""))] = role
    for role_id in expected_paths.keys():
        if not actual_assets.has(role_id):
            failures.append("Character role disappeared from the manifest: " + str(role_id))
            continue
        if str(actual_assets[role_id].get("model_path", "")) != str(expected_paths[role_id]):
            failures.append("Character assignment changed despite no accepted replacement: " + str(role_id))
        if not audited_roles.has(role_id):
            failures.append("Character audit is missing role: " + str(role_id))
            continue
        var role_record: Dictionary = audited_roles[role_id]
        if str(role_record.get("status", "")) != "kept_existing":
            failures.append("Character audit does not mark the existing role as retained: " + str(role_id))
        if str(role_record.get("model_path", "")) != str(expected_paths[role_id]):
            failures.append("Character audit path disagrees with the manifest assignment: " + str(role_id))

    var rejected_candidates := {}
    for candidate_value in audit.get("rejected_candidates", []):
        if candidate_value is Dictionary:
            var candidate: Dictionary = candidate_value
            rejected_candidates[str(candidate.get("id", ""))] = candidate
    var bride_candidate: Dictionary = rejected_candidates.get("hooded_horror_woman", {})
    if bride_candidate.is_empty():
        failures.append("Character audit is missing the inspected Nile Bride candidate")
    else:
        if str(bride_candidate.get("license", "")) != "CC BY 4.0":
            failures.append("Hooded Horror Woman's exact license is missing from the audit")
        if int(bride_candidate.get("mesh_count", 0)) != 1 or int(bride_candidate.get("material_count", 0)) != 1:
            failures.append("Hooded Horror Woman's downloaded mesh/material structure is not recorded")
        if int(bride_candidate.get("embedded_texture_count", 0)) != 1 or str(bride_candidate.get("embedded_texture_format", "")) != "WebP":
            failures.append("Hooded Horror Woman's embedded texture structure is not recorded")
        if int(bride_candidate.get("joint_count", 0)) != 25:
            failures.append("Hooded Horror Woman's downloaded rig structure is not recorded")
        if bride_candidate.get("actual_animation_clips", []) != ["Run"]:
            failures.append("Hooded Horror Woman's actual embedded animation clips are not recorded")
        if str(bride_candidate.get("godot_import_status", "")) != "failed":
            failures.append("Hooded Horror Woman's failed Godot import is not recorded")
    var failed_candidate_path := EXTERNAL_DIR + "hooded_horror_woman_candidate.glb"
    if ResourceLoader.exists(failed_candidate_path):
        failures.append("The rejected, non-importable Hooded Horror Woman candidate must not be packaged")
    for asset_value in manifest.get("assets", []):
        if not asset_value is Dictionary:
            continue
        var asset: Dictionary = asset_value
        if str(asset.get("model_path", "")) == failed_candidate_path:
            failures.append("A rejected candidate was added to the shipped asset manifest")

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

func _check_combat_presentation_integration() -> void:
    var main_scene := ResourceLoader.load("res://scenes/main.tscn") as PackedScene
    if main_scene == null:
        failures.append("Main scene failed to load for combat-presentation integration")
        return
    var game = main_scene.instantiate()
    root.add_child(game)
    await process_frame
    var presentation := game.get_node_or_null("CombatPresentation") as Node3D
    if presentation == null:
        failures.append("Main game is missing the presentation-only combat layer")
        game.queue_free()
        return
    var player = game.player
    if player == null:
        failures.append("Main game is missing its player for combat-presentation integration")
        game.queue_free()
        return

    var practice_target: Node3D = null
    for candidate in game.enemies:
        if not bool(candidate.get("is_boss")):
            practice_target = candidate
            break
    if practice_target == null:
        failures.append("Main game is missing a minion for combat damage checks")
        game.queue_free()
        return
    practice_target.global_position = player.global_position + Vector3(0.0, 0.0, -2.0)

    var health_before_attack := float(practice_target.get("health"))
    player._basic_attack()
    if not is_equal_approx(player.attack_cooldown, 0.48) or int(player.combat_state) != 3:
        failures.append("Presentation wiring changed the basic-attack cooldown or ATTACK state")
    if not is_equal_approx(float(practice_target.get("health")), health_before_attack - 30.0):
        failures.append("Presentation wiring changed the existing basic-attack damage")
    var slash := presentation.find_child("Combat_CethielSlash_CC0", true, false) as AnimatedSprite3D
    if slash == null or slash.sprite_frames.get_frame_count("slash") != 12:
        failures.append("Basic attack is not wired to the 12-frame Cethiel slash animation")
    if presentation.find_child("CombatSFX_swing", true, false) == null:
        failures.append("Basic attack is not wired to its licensed swing sound")

    practice_target.set("health", 118.0)
    player._crescent_cleave()
    if not is_equal_approx(player.q_cooldown, 5.0) or int(player.combat_state) != 3:
        failures.append("Presentation wiring changed Crescent Cleave's cooldown or ATTACK state")
    if not is_equal_approx(float(practice_target.get("health")), 70.0):
        failures.append("Presentation wiring changed the existing 48-point raid Q damage")
    if int(practice_target.get("bleed_stacks")) != 2:
        failures.append("Presentation wiring changed Crescent Cleave's existing bleed application")

    player._ward_parry()
    if not is_equal_approx(player.w_cooldown, 3.6) or not is_equal_approx(player.parry_time, 0.55) or int(player.combat_state) != 4:
        failures.append("Presentation wiring changed Ward cooldown, parry-window duration, or PARRY state")
    var parry := presentation.find_child("Combat_PVFX_Parry_CC0", true, false) as AnimatedSprite3D
    if parry == null or parry.sprite_frames.get_frame_count("effect") != 13:
        failures.append("Ward Parry is not wired to the 13-frame PVFX effect")
    var health_before_parry: float = player.health
    player.take_damage(5.0)
    if not is_equal_approx(player.health, health_before_parry) or player.parry_time != 0.0:
        failures.append("Parry presentation changed the existing successful-parry damage/state outcome")
    if not is_equal_approx(float(practice_target.get("health")), 63.0):
        failures.append("Presentation wiring changed the existing 1.4x parry reflection damage")
    if presentation.find_child("CombatSFX_block", true, false) == null:
        failures.append("Successful parry is not wired to its licensed block sound")

    player._phantom_dash(Vector3.RIGHT)
    if not is_equal_approx(player.e_cooldown, 5.0) or not is_equal_approx(player.dash_time, 0.24) or int(player.combat_state) != 5:
        failures.append("Presentation wiring changed Phantom Dash cooldown, duration, or DASH state")
    var afterimage := presentation.find_child("Kain_DashAfterimage_LocalPresentation", true, false) as Node3D
    if afterimage == null:
        failures.append("Phantom Dash is missing its local translucent afterimage")
    elif not is_equal_approx(afterimage.global_position.distance_to(player.visual_root.global_position), 0.6):
        failures.append("Phantom Dash afterimage is not offset behind the unchanged dash direction")
    if presentation.find_child("CombatSFX_teleport", true, false) == null:
        failures.append("Phantom Dash is not wired to its licensed teleport sound")

    player._twin_tempest()
    if not is_equal_approx(player.r_cooldown, 18.0) or player.ultimate_hits_left != 5 or int(player.combat_state) != 6:
        failures.append("Presentation wiring changed Twin Tempest cooldown, hit count, or ULTIMATE state")

    var boss = null
    for enemy in game.enemies:
        if bool(enemy.get("is_boss")):
            boss = enemy
            break
    if boss == null:
        failures.append("Main game is missing the boss for AoE-telegraph integration")
    else:
        boss._begin_boss_telegraph()
        if not is_equal_approx(boss.boss_state_timer, 1.05):
            failures.append("AoE presentation changed the boss telegraph duration")
        var telegraph := boss.get_node_or_null("SekhtBossAttackTelegraph") as AnimatedSprite3D
        if telegraph == null or telegraph.sprite_frames.get_frame_count("effect") != 19 or not telegraph.visible:
            failures.append("Boss telegraph is not wired to the 19-frame PVFX AoE warning")
        if presentation.find_child("CombatSFX_darkness", true, false) == null:
            failures.append("Boss telegraph is not wired to its licensed warning sound")
    game.queue_free()
    await process_frame

func _socket_name_set(slot: Node) -> Dictionary:
    var result := {}
    for node in slot.find_children("Socket_*", "Node3D", true, false):
        result[node.name] = true
    return result
