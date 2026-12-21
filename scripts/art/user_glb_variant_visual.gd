extends RefCounted
class_name UserGLBVariantVisual

const BASE_PATH := "res://assets/egypt_art/user_uploads/"
const TARGET_HEIGHT_M := 1.72
const RAW_MESH_HEIGHTS := {
    "model_a_figure_1_rigged.glb": 0.590159,
    "model_a_figure_2_rigged.glb": 0.585195,
    "model_a_figure_3_rigged.glb": 0.588724,
    "model_b_guard_1_rigged.glb": 0.573398,
    "model_b_guard_2_rigged.glb": 0.572941,
    "model_b_guard_3_rigged.glb": 0.579174,
}
const ENEMY_VARIANTS: Array[String] = [
    "model_a_figure_1_rigged.glb",
    "model_b_guard_1_rigged.glb",
    "model_a_figure_2_rigged.glb",
    "model_b_guard_2_rigged.glb",
]
const ALLY_VARIANTS: Array[String] = [
    "model_b_guard_3_rigged.glb",
    "model_a_figure_3_rigged.glb",
]

static func enemy_file(variant_index: int) -> String:
    return ENEMY_VARIANTS[posmod(variant_index, ENEMY_VARIANTS.size())]

static func ally_file(formation_slot: int) -> String:
    return ALLY_VARIANTS[posmod(formation_slot, ALLY_VARIANTS.size())]

static func instantiate_variant(file_name: String, instance_name: String = "UserGLBVariantVisual") -> Node3D:
    if not RAW_MESH_HEIGHTS.has(file_name):
        push_error("Unknown user GLB visual variant: " + file_name)
        return null
    var path: String = BASE_PATH + file_name
    if not ResourceLoader.exists(path):
        push_error("User GLB visual variant is missing: " + path)
        return null
    var packed := ResourceLoader.load(path) as PackedScene
    if packed == null:
        push_error("User GLB visual variant did not import as PackedScene: " + path)
        return null
    var visual := packed.instantiate() as Node3D
    if visual == null:
        push_error("User GLB visual variant root is not Node3D: " + path)
        return null
    var raw_height := float(RAW_MESH_HEIGHTS[file_name])
    visual.name = instance_name
    visual.scale = Vector3.ONE * (TARGET_HEIGHT_M / raw_height)
    visual.set_meta("user_glb_variant_file", file_name)
    visual.set_meta("user_glb_visual_only", true)
    visual.set_meta("raw_mesh_height_m", raw_height)
    visual.set_meta("target_visual_height_m", TARGET_HEIGHT_M)
    return visual

static func find_animation_player(visual: Node3D) -> AnimationPlayer:
    if visual == null:
        return null
    var players := visual.find_children("*", "AnimationPlayer", true, false)
    return players[0] as AnimationPlayer if not players.is_empty() else null
