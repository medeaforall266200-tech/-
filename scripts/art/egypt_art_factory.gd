extends RefCounted
class_name EgyptArtFactory

const OBSIDIAN: StandardMaterial3D = preload("res://assets/egypt_art/materials/obsidian.tres")
const COPPER: StandardMaterial3D = preload("res://assets/egypt_art/materials/sun_copper.tres")
const SHARD: StandardMaterial3D = preload("res://assets/egypt_art/materials/sun_shard.tres")
const CRIMSON: StandardMaterial3D = preload("res://assets/egypt_art/materials/crimson_cloth.tres")
const LINEN: StandardMaterial3D = preload("res://assets/egypt_art/materials/linen.tres")
const LAPIS: StandardMaterial3D = preload("res://assets/egypt_art/materials/lapis.tres")
const SWAP_SLOT_SCRIPT = preload("res://scripts/art/visual_swap_slot.gd")
const SCARF_SCRIPT = preload("res://scripts/art/scarf_verlet.gd")

static func build_kain() -> Node3D:
    var root := Node3D.new()
    root.name = "VisualRoot_Kain_GLB_SWAP"
    root.set_meta("asset_id", "kain_visual")
    var slot := _make_swap_slot(root)
    var rig := Node3D.new()
    rig.name = "ProceduralRigPlaceholder"
    slot.add_child(rig)
    _human_base(rig, Color("#22242b"), Color("#46323a"), Color("#9f7058"), "res://assets/models/characters/kain_sekht.glb")

    _box(rig, "ChestSegment_Upper", Vector3(0.62, 0.52, 0.2), Vector3(0.0, 1.26, 0.25), COPPER)
    _box(rig, "ChestSegment_Lower", Vector3(0.5, 0.23, 0.22), Vector3(0.0, 0.91, 0.25), OBSIDIAN)
    _box(rig, "RibArmor_Left", Vector3(0.16, 0.49, 0.12), Vector3(-0.34, 1.18, 0.26), OBSIDIAN)
    _box(rig, "RibArmor_Right", Vector3(0.16, 0.49, 0.12), Vector3(0.34, 1.18, 0.26), OBSIDIAN)
    for side in [-1.0, 1.0]:
        var shoulder := SphereMesh.new()
        shoulder.radius = 0.29
        shoulder.height = 0.28
        var armor := _mesh(rig, "SegmentedShoulder", shoulder, Vector3(side * 0.43, 1.48, 0.04), COPPER)
        armor.scale = Vector3(1.28, 0.78, 1.05)
        _box(rig, "ForearmBracer", Vector3(0.19, 0.39, 0.24), Vector3(side * 0.51, 0.94, 0.1), OBSIDIAN)
        _box(rig, "LoinGuard", Vector3(0.24, 0.48, 0.09), Vector3(side * 0.22, 0.62, 0.28), COPPER)
        _gem(rig, "ArmorSocket_Gem", Vector3(side * 0.34, 1.48, 0.235), LAPIS, 0.11)
        var boot := BoxMesh.new()
        boot.size = Vector3(0.28, 0.2, 0.42)
        var boot_node := _mesh(rig, "AshBoot", boot, Vector3(side * 0.18, 0.11, 0.08), OBSIDIAN)
        boot_node.rotation.x = -0.08

    var head_wrap := CylinderMesh.new()
    head_wrap.top_radius = 0.31
    head_wrap.bottom_radius = 0.36
    head_wrap.height = 0.32
    head_wrap.radial_segments = 8
    _mesh(rig, "SekhtHeadWrap", head_wrap, Vector3(0.0, 1.98, -0.015), CRIMSON)
    _box(rig, "BrowShadow", Vector3(0.34, 0.075, 0.32), Vector3(0.0, 1.82, 0.22), OBSIDIAN)
    for side in [-1.0, 1.0]:
        _gem(rig, "ShardEye", Vector3(side * 0.085, 1.81, 0.385), SHARD, 0.045)

    var chest_shard := PrismMesh.new()
    chest_shard.size = Vector3(0.26, 0.39, 0.14)
    _mesh(rig, "SunSealShard_Inlaid", chest_shard, Vector3(0.0, 1.18, 0.38), SHARD)
    _box(rig, "ShardCrack_North", Vector3(0.035, 0.24, 0.025), Vector3(-0.19, 1.32, 0.365), SHARD).rotation.z = -0.28
    _box(rig, "ShardCrack_South", Vector3(0.035, 0.18, 0.025), Vector3(0.18, 1.06, 0.37), SHARD).rotation.z = 0.36

    _add_khopesh(rig, "Khopesh_Left", Vector3(-0.67, 0.89, 0.32), true)
    _add_khopesh(rig, "Khopesh_Right", Vector3(0.67, 0.89, 0.32), false)
    _add_socket(rig, "Socket_Weapon_L", Vector3(-0.66, 0.9, 0.31))
    _add_socket(rig, "Socket_Weapon_R", Vector3(0.66, 0.9, 0.31))
    for socket_index in range(3):
        _add_socket(rig, "Socket_Gem_%02d" % (socket_index + 1), Vector3(-0.28 + float(socket_index) * 0.28, 1.18, 0.42))

    var scarf := Node3D.new()
    scarf.name = "PhysicsDrivenTatteredCrimsonScarf_Verlet"
    scarf.set_script(SCARF_SCRIPT)
    rig.add_child(scarf)
    root.set_meta("swap_anchor", "GLB_Swap_Anchor")
    return root

static func build_npc(profile: Dictionary) -> Node3D:
    var npc_id := str(profile.get("id", "camp_npc"))
    var art_profile := str(profile.get("art_profile", "scribe_papyrus"))
    var palette: Dictionary = profile.get("palette", {})
    var cloth := Color(str(palette.get("cloth", "#393840")))
    var accent := Color(str(palette.get("accent", "#bd8d56")))
    var skin := Color(str(palette.get("skin", "#9b7058")))
    var root := Node3D.new()
    root.name = "VisualRoot_NPC_%s" % npc_id
    root.set_meta("asset_id", npc_id)
    var slot := _make_swap_slot(root)
    var rig := Node3D.new()
    rig.name = "ProceduralRigPlaceholder"
    slot.add_child(rig)

    if art_profile == "broken_basalt_sphinx":
        _build_sphinx(rig)
        return root

    var character_model := "res://assets/models/characters/human_male_npc.glb"
    if art_profile in ["scribe_papyrus", "oasis_gem_merchant", "balance_priestess"]:
        character_model = "res://assets/models/characters/human_female_npc.glb"
    _human_base(rig, cloth, accent, skin, character_model)
    _box(rig, "RoleBelt", Vector3(0.65, 0.13, 0.34), Vector3(0.0, 0.78, 0.05), COPPER)
    var hood := CylinderMesh.new()
    hood.top_radius = 0.28
    hood.bottom_radius = 0.4
    hood.height = 0.35
    hood.radial_segments = 8
    _mesh(rig, "RoleHeadwear", hood, Vector3(0.0, 1.96, 0.0), _material_from_color(cloth.darkened(0.12), 0.82))
    for side in [-1.0, 1.0]:
        _gem(rig, "RoleCollarGem", Vector3(side * 0.22, 1.4, 0.22), _material_from_color(accent, 0.36, 0.38), 0.075)

    match art_profile:
        "scribe_papyrus":
            _box(rig, "PapyrusCase", Vector3(0.26, 0.55, 0.18), Vector3(-0.42, 1.0, -0.02), COPPER)
            _add_scroll(rig, Vector3(0.52, 0.95, 0.34))
            _box(rig, "ScribeShoulderMantle", Vector3(0.78, 0.12, 0.36), Vector3(0.0, 1.5, 0.0), LAPIS)
        "blind_forge_smith":
            _box(rig, "ForgeApron", Vector3(0.55, 0.68, 0.14), Vector3(0.0, 1.05, 0.28), OBSIDIAN)
            _box(rig, "Blindfold", Vector3(0.48, 0.09, 0.38), Vector3(0.0, 1.82, 0.16), CRIMSON)
            _add_hammer(rig, Vector3(0.57, 0.95, 0.38))
            _gem(rig, "AnvilResonance", Vector3(0.0, 1.18, 0.4), SHARD, 0.09)
        "oasis_gem_merchant":
            _box(rig, "GemSatchel", Vector3(0.45, 0.5, 0.32), Vector3(-0.42, 1.02, -0.05), COPPER)
            for index in range(4):
                var gem_mat: Material = [SHARD, LAPIS, COPPER, _material_from_color(Color("#39836f"), 0.28)][index]
                _gem(rig, "TradeGem", Vector3(-0.3 + float(index % 2) * 0.2, 1.03 + float(index / 2) * 0.18, 0.22), gem_mat, 0.06)
            _add_scroll(rig, Vector3(0.54, 0.9, 0.35))
        "ghost_caravan_navigator":
            _box(rig, "NavigatorCloak", Vector3(0.66, 1.0, 0.18), Vector3(0.0, 1.0, -0.18), LAPIS)
            _add_staff(rig, Vector3(0.58, 1.0, 0.28), SHARD, true)
        "balance_priestess":
            _box(rig, "PriestessMantle", Vector3(0.82, 0.18, 0.42), Vector3(0.0, 1.48, 0.0), LINEN)
            _add_staff(rig, Vector3(0.58, 1.0, 0.28), LAPIS, true)
            _gem(rig, "BalanceAmulet", Vector3(0.0, 1.33, 0.31), SHARD, 0.08)
        _:
            _add_scroll(rig, Vector3(0.5, 1.0, 0.3))
    return root

static func build_enemy(profile: Dictionary) -> Node3D:
    var enemy_id := str(profile.get("id", profile.get("art_profile", "enemy")))
    var art_profile := str(profile.get("art_profile", "ba_ghoul"))
    var root := Node3D.new()
    root.name = "VisualRoot_Enemy_%s" % enemy_id
    root.set_meta("asset_id", enemy_id)
    var slot := _make_swap_slot(root)
    var rig := Node3D.new()
    rig.name = "ProceduralRigPlaceholder"
    slot.add_child(rig)

    match art_profile:
        "ba_ghoul":
            _human_base(rig, Color("#211e23"), Color("#3a252c"), Color("#665149"))
            _box(rig, "GhoulSpinePlate", Vector3(0.28, 0.7, 0.17), Vector3(0.0, 1.0, -0.25), OBSIDIAN)
            for side in [-1.0, 1.0]:
                _gem(rig, "AshRedEye", Vector3(side * 0.085, 1.8, 0.37), SHARD, 0.05)
                _box(rig, "HookClaw", Vector3(0.09, 0.36, 0.13), Vector3(side * 0.56, 0.65, 0.26), COPPER).rotation.z = side * -0.35
            _box(rig, "TornSash", Vector3(0.72, 0.22, 0.1), Vector3(0.0, 1.1, -0.28), CRIMSON)
        "seal_warden":
            _build_warden_body(rig)
        "shadow_double":
            _human_base(rig, Color("#181b22"), Color("#33323a"), Color("#25232e"))
            for side in [-1.0, 1.0]:
                _add_khopesh(rig, "ShadowBlade", Vector3(side * 0.62, 0.93, 0.28), side < 0.0, _material_from_color(Color("#563145"), 0.3, 0.35))
            _box(rig, "SplitEchoCore", Vector3(0.22, 0.5, 0.1), Vector3(0.0, 1.22, 0.28), _material_from_color(Color("#623956"), 0.24, 0.55))
            _gem(rig, "KaEye", Vector3(0.0, 1.82, 0.37), SHARD, 0.055)
        "nile_bride":
            _human_base(rig, Color("#324344"), Color("#78938c"), Color("#70827a"), "res://assets/models/characters/human_female_robe.glb")
            var water_robe := CylinderMesh.new()
            water_robe.top_radius = 0.29
            water_robe.bottom_radius = 0.58
            water_robe.height = 1.2
            water_robe.radial_segments = 9
            _mesh(rig, "DrownedVeilRobe", water_robe, Vector3(0.0, 0.66, 0.0), _material_from_color(Color("#416b72"), 0.42, 0.12))
            _box(rig, "NileVeil", Vector3(0.52, 0.62, 0.035), Vector3(0.0, 1.72, -0.2), _material_from_color(Color("#87a8a1"), 0.58, 0.05))
            _gem(rig, "FloodHeart", Vector3(0.0, 1.22, 0.37), _material_from_color(Color("#4b9d9a"), 0.25, 0.5), 0.13)
            _add_staff(rig, Vector3(0.56, 0.92, 0.15), SHARD, false)
        "sun_throne_usurper":
            _human_base(rig, Color("#30292b"), Color("#a37942"), Color("#825848"))
            _box(rig, "UsurperSunplate", Vector3(0.92, 0.82, 0.3), Vector3(0.0, 1.24, 0.22), COPPER)
            _box(rig, "SplitSunCore", Vector3(0.26, 0.62, 0.12), Vector3(0.0, 1.25, 0.4), SHARD)
            for side in [-1.0, 1.0]:
                var crown_spike := PrismMesh.new()
                crown_spike.size = Vector3(0.24, 0.92, 0.22)
                var spike := _mesh(rig, "SplitSunCrown", crown_spike, Vector3(side * 0.33, 2.23, 0.0), COPPER)
                spike.rotation.z = side * -0.18
                _add_khopesh(rig, "UsurperSunBlade", Vector3(side * 0.66, 0.88, 0.3), side < 0.0, SHARD)
            var eclipse_ring := TorusMesh.new()
            eclipse_ring.inner_radius = 0.62
            eclipse_ring.outer_radius = 0.7
            eclipse_ring.rings = 28
            eclipse_ring.ring_segments = 8
            var halo := _mesh(rig, "BrokenSunEclipseCrown", eclipse_ring, Vector3(0.0, 2.05, -0.18), SHARD)
            halo.rotation.x = PI * 0.5
        _:
            _build_warden_body(rig)
    return root

static func build_boss(profile: Dictionary = {}) -> Node3D:
    var merged := {"id": "gatebreaker_warden", "art_profile": "seal_warden"}
    for key in profile.keys():
        merged[key] = profile[key]
    var root := build_enemy(merged)
    root.name = "VisualRoot_Boss_Gatebreaker"
    root.set_meta("asset_id", "ash_gate_boss")
    var slot := root.get_node("GLB_Swap_Anchor") as Node3D
    var rig := slot.get_node("ProceduralRigPlaceholder") as Node3D
    for side in [-1.0, 1.0]:
        var horn := PrismMesh.new()
        horn.size = Vector3(0.38, 0.9, 0.3)
        var horn_node := _mesh(rig, "CrownBrokenSunHorn", horn, Vector3(side * 0.43, 2.31, 0.02), COPPER)
        horn_node.rotation.z = side * -0.18
        _box(rig, "ShoulderShard", Vector3(0.26, 0.58, 0.28), Vector3(side * 0.62, 1.55, -0.02), OBSIDIAN).rotation.z = side * 0.16
    _gem(rig, "BossSealEye", Vector3(0.0, 2.04, 0.43), SHARD, 0.12)
    _box(rig, "GatebreakerMaul", Vector3(0.3, 0.95, 0.3), Vector3(0.76, 0.7, 0.15), COPPER).rotation.z = -0.25
    return root

static func build_gate_prop() -> Node3D:
    var prop := Node3D.new()
    prop.name = "VisualProp_SekhtSealPillar"
    _box(prop, "ObsidianSealPlinth", Vector3(1.25, 0.7, 1.1), Vector3(0.0, 0.35, 0.0), OBSIDIAN)
    var shaft := CylinderMesh.new()
    shaft.top_radius = 0.32
    shaft.bottom_radius = 0.58
    shaft.height = 4.8
    shaft.radial_segments = 7
    _mesh(prop, "BrokenSekhtPylon", shaft, Vector3(0.0, 2.65, 0.0), OBSIDIAN)
    var cap := PrismMesh.new()
    cap.size = Vector3(0.95, 0.76, 0.9)
    _mesh(prop, "SunCopperPylonCap", cap, Vector3(0.0, 5.08, 0.0), COPPER)
    for level in range(4):
        _box(prop, "SealCrack_%02d" % level, Vector3(0.08, 0.4, 0.045), Vector3(0.0, 1.0 + float(level) * 0.83, 0.42), SHARD).rotation.z = 0.16 if level % 2 == 0 else -0.16
    return prop

static func _build_warden_body(parent: Node3D) -> void:
    _human_base(parent, Color("#302b2d"), Color("#66513e"), Color("#80604f"))
    _box(parent, "MummifiedSealChest", Vector3(0.78, 0.82, 0.27), Vector3(0.0, 1.22, 0.24), OBSIDIAN)
    for band in range(4):
        _box(parent, "LinenBinding_%02d" % band, Vector3(0.84, 0.07, 0.31), Vector3(0.0, 0.93 + float(band) * 0.19, 0.28), LINEN)
    var crown := CylinderMesh.new()
    crown.top_radius = 0.32
    crown.bottom_radius = 0.42
    crown.height = 0.42
    crown.radial_segments = 6
    _mesh(parent, "MummifiedCrown", crown, Vector3(0.0, 2.12, 0.0), COPPER)
    _gem(parent, "SealSigil", Vector3(0.0, 1.34, 0.42), SHARD, 0.11)
    _box(parent, "StoneShield", Vector3(0.5, 0.9, 0.14), Vector3(-0.62, 0.9, 0.18), OBSIDIAN)
    _box(parent, "ShieldSeal", Vector3(0.22, 0.35, 0.04), Vector3(-0.62, 0.94, 0.28), COPPER)

static func _build_sphinx(parent: Node3D) -> void:
    var base := CylinderMesh.new()
    base.top_radius = 0.62
    base.bottom_radius = 0.76
    base.height = 0.55
    base.radial_segments = 7
    _mesh(parent, "SphinxBrokenPedestal", base, Vector3(0.0, 0.28, 0.0), OBSIDIAN)
    var bust := SphereMesh.new()
    bust.radius = 0.53
    bust.height = 0.72
    var bust_node := _mesh(parent, "BrokenBasaltSphinxBust", bust, Vector3(0.0, 0.88, 0.0), OBSIDIAN)
    bust_node.scale = Vector3(1.12, 1.08, 0.78)
    var head := SphereMesh.new()
    head.radius = 0.4
    head.height = 0.72
    var head_node := _mesh(parent, "SphinxLionHead", head, Vector3(0.0, 1.54, 0.1), _material_from_color(Color("#454347"), 0.9, 0.08))
    head_node.scale = Vector3(0.95, 1.15, 0.88)
    _box(parent, "SphinxNemysHeaddress", Vector3(0.96, 0.28, 0.58), Vector3(0.0, 1.77, -0.02), COPPER)
    _box(parent, "BrokenCrownLeft", Vector3(0.16, 0.55, 0.18), Vector3(-0.42, 2.02, 0.0), OBSIDIAN).rotation.z = -0.24
    for side in [-1.0, 1.0]:
        _gem(parent, "SphinxEmberEye", Vector3(side * 0.14, 1.57, 0.44), SHARD, 0.055)
    _box(parent, "StoneJaw", Vector3(0.4, 0.14, 0.36), Vector3(0.0, 1.28, 0.28), COPPER)

static func _human_base(parent: Node3D, cloth: Color, armor: Color, skin: Color, model_path: String = "res://assets/models/characters/human_male_npc.glb") -> void:
    if ResourceLoader.exists(model_path):
        var packed_model := ResourceLoader.load(model_path) as PackedScene
        if packed_model != null:
            var imported_model := packed_model.instantiate() as Node3D
            if imported_model != null:
                imported_model.name = "RiggedCharacter_CC0_GLTF"
                imported_model.set_meta("source_model", model_path)
                var idle_animation := "human_female_idle" if "female" in model_path else "human_male_idle"
                for found_player in imported_model.find_children("*", "AnimationPlayer", true, false):
                    var animation_player := found_player as AnimationPlayer
                    if animation_player != null and animation_player.has_animation(idle_animation):
                        animation_player.autoplay = idle_animation
                parent.add_child(imported_model)
                return

    var body_mat := _material_from_color(cloth, 0.84, 0.02)
    var skin_mat := _material_from_color(skin, 0.9, 0.0)
    var armor_mat := _material_from_color(armor, 0.53, 0.42)
    var body := CapsuleMesh.new()
    body.radius = 0.32
    body.height = 1.18
    _mesh(parent, "BodyRig_Tunic", body, Vector3(0.0, 1.0, 0.0), body_mat)
    var head := SphereMesh.new()
    head.radius = 0.23
    head.height = 0.48
    _mesh(parent, "HeadRig", head, Vector3(0.0, 1.78, 0.02), skin_mat)
    for side in [-1.0, 1.0]:
        var leg := CapsuleMesh.new()
        leg.radius = 0.13
        leg.height = 0.76
        var leg_node := _mesh(parent, "LegRig", leg, Vector3(side * 0.18, 0.38, 0.0), body_mat)
        leg_node.rotation.z = side * -0.04
        var arm := CapsuleMesh.new()
        arm.radius = 0.115
        arm.height = 0.72
        var arm_node := _mesh(parent, "ArmRig", arm, Vector3(side * 0.43, 1.1, 0.0), body_mat)
        arm_node.rotation.z = side * -0.24
        _box(parent, "ForearmGuard", Vector3(0.18, 0.3, 0.2), Vector3(side * 0.48, 0.83, 0.12), armor_mat)
        _box(parent, "BootRig", Vector3(0.29, 0.18, 0.4), Vector3(side * 0.18, 0.1, 0.07), armor_mat)
    var waist := CylinderMesh.new()
    waist.top_radius = 0.37
    waist.bottom_radius = 0.38
    waist.height = 0.16
    waist.radial_segments = 8
    _mesh(parent, "WaistRig_Belt", waist, Vector3(0.0, 0.68, 0.0), armor_mat)
    _box(parent, "ChestStrap", Vector3(0.13, 0.76, 0.07), Vector3(0.18, 1.18, 0.25), armor_mat).rotation.z = -0.38

static func _make_swap_slot(root: Node3D) -> Node3D:
    var slot := Node3D.new()
    slot.name = "GLB_Swap_Anchor"
    slot.set_script(SWAP_SLOT_SCRIPT)
    root.add_child(slot)
    return slot

static func _add_socket(parent: Node3D, socket_name: String, position_value: Vector3) -> Node3D:
    var socket := Node3D.new()
    socket.name = socket_name
    socket.position = position_value
    socket.set_meta("socket_role", socket_name)
    parent.add_child(socket)
    return socket

static func _add_khopesh(parent: Node3D, node_name: String, position_value: Vector3, mirror: bool, blade_material: Material = COPPER) -> void:
    var handle := CylinderMesh.new()
    handle.top_radius = 0.045
    handle.bottom_radius = 0.055
    handle.height = 0.32
    handle.radial_segments = 8
    _mesh(parent, node_name + "_Grip", handle, position_value + Vector3(0.0, -0.12, 0.0), OBSIDIAN)
    var guard := TorusMesh.new()
    guard.inner_radius = 0.055
    guard.outer_radius = 0.083
    guard.rings = 12
    guard.ring_segments = 6
    var guard_node := _mesh(parent, node_name + "_Guard", guard, position_value + Vector3(0.0, 0.04, 0.0), COPPER)
    guard_node.rotation.x = PI * 0.5
    var blade_node := _mesh(parent, node_name + "_CurvedBlade", _khopesh_mesh(), position_value + Vector3(0.0, 0.26, 0.0), blade_material)
    blade_node.scale.x = -1.0 if mirror else 1.0
    _box(parent, node_name + "_ShardSeam", Vector3(0.035, 0.32, 0.03), position_value + Vector3(0.18 if not mirror else -0.18, 0.82, 0.04), SHARD).rotation.z = -0.35 if not mirror else 0.35

static func _khopesh_mesh() -> Mesh:
    var outline := PackedVector2Array([
        Vector2(-0.06, -0.12), Vector2(-0.075, 0.22), Vector2(-0.12, 0.47),
        Vector2(0.02, 0.69), Vector2(0.29, 0.84), Vector2(0.55, 0.79),
        Vector2(0.62, 0.68), Vector2(0.43, 0.63), Vector2(0.25, 0.67),
        Vector2(0.12, 0.48), Vector2(0.10, 0.2), Vector2(0.07, -0.12)
    ])
    var triangles := Geometry2D.triangulate_polygon(outline)
    var tool := SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    for index in range(0, triangles.size(), 3):
        for vertex_index in range(3):
            var point: Vector2 = outline[triangles[index + vertex_index]]
            tool.add_vertex(Vector3(point.x, point.y, 0.06))
        for vertex_index in [2, 1, 0]:
            var point: Vector2 = outline[triangles[index + vertex_index]]
            tool.add_vertex(Vector3(point.x, point.y, -0.06))
    for index in range(outline.size()):
        var a := outline[index]
        var b := outline[(index + 1) % outline.size()]
        var a_front := Vector3(a.x, a.y, 0.06)
        var b_front := Vector3(b.x, b.y, 0.06)
        var a_back := Vector3(a.x, a.y, -0.06)
        var b_back := Vector3(b.x, b.y, -0.06)
        tool.add_vertex(a_front)
        tool.add_vertex(b_front)
        tool.add_vertex(b_back)
        tool.add_vertex(a_front)
        tool.add_vertex(b_back)
        tool.add_vertex(a_back)
    tool.generate_normals()
    var mesh := tool.commit()
    return mesh

static func _add_scroll(parent: Node3D, position_value: Vector3) -> void:
    var parchment := BoxMesh.new()
    parchment.size = Vector3(0.36, 0.42, 0.08)
    _mesh(parent, "ScrollParchment", parchment, position_value, LINEN)
    var roll := CylinderMesh.new()
    roll.top_radius = 0.055
    roll.bottom_radius = 0.055
    roll.height = 0.44
    roll.radial_segments = 8
    var roll_node := _mesh(parent, "ScrollWoodRoll", roll, position_value + Vector3(0.0, 0.0, 0.07), COPPER)
    roll_node.rotation.z = PI * 0.5

static func _add_hammer(parent: Node3D, position_value: Vector3) -> void:
    var handle := CylinderMesh.new()
    handle.top_radius = 0.045
    handle.bottom_radius = 0.055
    handle.height = 0.72
    _mesh(parent, "ForgeHammerHandle", handle, position_value, OBSIDIAN)
    _box(parent, "ForgeHammerHead", Vector3(0.42, 0.24, 0.27), position_value + Vector3(0.0, 0.4, 0.0), COPPER)

static func _add_staff(parent: Node3D, position_value: Vector3, gem_material: Material, scale_ring: bool) -> void:
    var staff := CylinderMesh.new()
    staff.top_radius = 0.045
    staff.bottom_radius = 0.07
    staff.height = 1.75
    _mesh(parent, "RitualStaff", staff, position_value + Vector3(0.0, 0.1, 0.0), COPPER)
    _gem(parent, "StaffSunGem", position_value + Vector3(0.0, 1.0, 0.0), gem_material, 0.13)
    if scale_ring:
        var ring := TorusMesh.new()
        ring.inner_radius = 0.18
        ring.outer_radius = 0.22
        ring.rings = 18
        ring.ring_segments = 8
        var ring_node := _mesh(parent, "RitualBalanceRing", ring, position_value + Vector3(0.0, 1.1, 0.0), COPPER)
        ring_node.rotation.x = PI * 0.5

static func _gem(parent: Node3D, node_name: String, position_value: Vector3, material: Material, size_value: float) -> MeshInstance3D:
    var gem := PrismMesh.new()
    gem.size = Vector3(size_value * 1.6, size_value * 2.0, size_value)
    return _mesh(parent, node_name, gem, position_value, material)

static func _box(parent: Node3D, node_name: String, dimensions: Vector3, position_value: Vector3, material: Material) -> MeshInstance3D:
    var mesh := BoxMesh.new()
    mesh.size = dimensions
    return _mesh(parent, node_name, mesh, position_value, material)

static func _mesh(parent: Node3D, node_name: String, mesh: Mesh, position_value: Vector3, material: Material) -> MeshInstance3D:
    var instance := MeshInstance3D.new()
    instance.name = node_name
    instance.mesh = mesh
    instance.position = position_value
    instance.material_override = material
    parent.add_child(instance)
    return instance

static func _material_from_color(color: Color, roughness: float = 0.72, metallic: float = 0.0) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = roughness
    material.metallic = metallic
    return material
