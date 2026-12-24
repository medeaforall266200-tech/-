extends Node3D

const MAGNET_RADIUS := 2.8
const COLLECT_RADIUS := 0.95
const MAGNET_SPEED := 7.0

var game_manager: Node
var amount := 1
var base_height := 0.0
var elapsed := 0.0
var collected := false

func configure(manager: Node, reward_amount: int, spawn_position: Vector3) -> void:
    game_manager = manager
    amount = maxi(1, reward_amount)
    position = spawn_position
    var size_scale := 1.0 + minf(float(amount - 1), 4.0) * 0.07
    scale = Vector3.ONE * size_scale

func _ready() -> void:
    base_height = global_position.y
    _build_visual()

func _build_visual() -> void:
    var crystal_material := StandardMaterial3D.new()
    crystal_material.albedo_color = Color("#c77a4a")
    crystal_material.metallic = 0.46
    crystal_material.roughness = 0.24
    crystal_material.emission_enabled = true
    crystal_material.emission = Color("#ff8a4d")
    crystal_material.emission_energy_multiplier = 1.35

    var crystal_mesh := CylinderMesh.new()
    crystal_mesh.top_radius = 0.015
    crystal_mesh.bottom_radius = 0.22
    crystal_mesh.height = 0.58
    crystal_mesh.radial_segments = 6
    var crystal := MeshInstance3D.new()
    crystal.name = "FloatingAshCrystal"
    crystal.mesh = crystal_mesh
    crystal.position.y = 0.48
    crystal.rotation = Vector3(0.18, 0.28, 0.12)
    crystal.material_override = crystal_material
    crystal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(crystal)

    var core_mesh := SphereMesh.new()
    core_mesh.radius = 0.085
    core_mesh.height = 0.17
    core_mesh.radial_segments = 8
    core_mesh.rings = 4
    var core := MeshInstance3D.new()
    core.name = "ShardCoreGlow"
    core.mesh = core_mesh
    core.position = Vector3(0.0, 0.48, 0.0)
    core.material_override = crystal_material
    core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(core)

    var ring_mesh := TorusMesh.new()
    ring_mesh.inner_radius = 0.25
    ring_mesh.outer_radius = 0.31
    ring_mesh.rings = 20
    ring_mesh.ring_segments = 8
    var ring := MeshInstance3D.new()
    ring.name = "AshShardGroundRing"
    ring.mesh = ring_mesh
    ring.position.y = 0.055
    var ring_material := StandardMaterial3D.new()
    ring_material.albedo_color = Color("#e3a05a")
    ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    ring_material.emission_enabled = true
    ring_material.emission = Color("#ee9a56")
    ring_material.emission_energy_multiplier = 0.7
    ring.material_override = ring_material
    ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(ring)

    var glow := OmniLight3D.new()
    glow.name = "AshShardGlow"
    glow.light_color = Color("#ed8a53")
    glow.light_energy = 0.45
    glow.omni_range = 2.8
    glow.shadow_enabled = false
    glow.position.y = 0.55
    add_child(glow)

func _process(delta: float) -> void:
    if collected or game_manager == null or not is_instance_valid(game_manager):
        return
    var player := game_manager.get("player") as Node3D
    if player == null or not is_instance_valid(player) or player.is_queued_for_deletion():
        return

    elapsed += delta
    rotation.y += delta * 1.65
    global_position.y = base_height + sin(elapsed * 3.2) * 0.055

    var horizontal_to_player := Vector2(player.global_position.x - global_position.x, player.global_position.z - global_position.z)
    if horizontal_to_player.length() <= COLLECT_RADIUS:
        _collect()
        return
    if horizontal_to_player.length() <= MAGNET_RADIUS and delta > 0.0:
        var target_position := player.global_position + Vector3(0.0, 0.55, 0.0)
        var offset := target_position - global_position
        var distance := offset.length()
        if distance > 0.001:
            global_position += offset.normalized() * minf(distance, MAGNET_SPEED * delta)
        var remaining := Vector2(player.global_position.x - global_position.x, player.global_position.z - global_position.z)
        if remaining.length() <= COLLECT_RADIUS:
            _collect()

func _collect() -> void:
    if collected:
        return
    collected = true
    if game_manager != null and is_instance_valid(game_manager) and game_manager.has_method("collect_ash_shard"):
        game_manager.call("collect_ash_shard", self)
    queue_free()
