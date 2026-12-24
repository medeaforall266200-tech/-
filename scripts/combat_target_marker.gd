extends Node3D

var target_actor: Node3D
var game_manager: Node
var ring: MeshInstance3D

func _ready() -> void:
    ring = MeshInstance3D.new()
    ring.name = "SelectedEnemyGroundRing"
    var mesh := TorusMesh.new()
    mesh.inner_radius = 0.56
    mesh.outer_radius = 0.7
    mesh.rings = 36
    mesh.ring_segments = 10
    ring.mesh = mesh
    ring.rotation.x = 0.0
    var material := StandardMaterial3D.new()
    material.albedo_color = Color(0.8, 0.29, 0.25, 0.9)
    material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.emission_enabled = true
    material.emission = Color("#ff795f")
    material.emission_energy_multiplier = 1.0
    ring.material_override = material
    add_child(ring)
    visible = false

func configure(manager: Node) -> void:
    game_manager = manager

func set_target(actor: Node3D) -> void:
    target_actor = actor
    visible = target_actor != null and is_instance_valid(target_actor)
    if visible:
        _place_over_target()

func _process(delta: float) -> void:
    if target_actor == null or not is_instance_valid(target_actor) or target_actor.is_queued_for_deletion():
        target_actor = null
        visible = false
        return
    _place_over_target()
    rotation.y += delta * 0.6

func _place_over_target() -> void:
    var ground_height := target_actor.global_position.y
    if game_manager != null and game_manager.has_method("ground_height_at"):
        ground_height = game_manager.ground_height_at(target_actor.global_position.x, target_actor.global_position.z)
    global_position = Vector3(target_actor.global_position.x, ground_height + 0.08, target_actor.global_position.z)
