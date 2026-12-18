extends Node3D

var ring_material: StandardMaterial3D
var arrow_material: StandardMaterial3D
var arrow_nodes: Array[MeshInstance3D] = []

func _ready() -> void:
    name = "KainFacingVectorIndicator"
    position.y = 0.09
    var ring := MeshInstance3D.new()
    ring.name = "FacingRing"
    var torus := TorusMesh.new()
    torus.inner_radius = 1.02
    torus.outer_radius = 1.14
    torus.rings = 36
    torus.ring_segments = 8
    ring.mesh = torus
    ring.rotation.x = PI * 0.5
    ring_material = _make_material(Color("#b08a69"), Color("#e3a36c"), 0.48)
    ring.material_override = ring_material
    add_child(ring)

    arrow_material = _make_material(Color("#c49a6d"), Color("#f0b779"), 0.58)
    _add_flat_piece("VectorShaft", Vector3(0.095, 0.04, 0.55), Vector3(0.0, 0.04, -1.18), 0.0)
    _add_flat_piece("VectorHeadLeft", Vector3(0.085, 0.04, 0.28), Vector3(-0.12, 0.04, -1.03), -0.52)
    _add_flat_piece("VectorHeadRight", Vector3(0.085, 0.04, 0.28), Vector3(0.12, 0.04, -1.03), 0.52)

func set_dash_active(active: bool) -> void:
    var tint := Color("#d65b79") if active else Color("#9a7861")
    var glow := Color("#f46e87") if active else Color("#d99165")
    ring_material.albedo_color = Color(tint.r, tint.g, tint.b, 0.78 if active else 0.62)
    ring_material.emission = glow
    ring_material.emission_energy_multiplier = 0.9 if active else 0.48
    arrow_material.albedo_color = Color(tint.r, tint.g, tint.b, 0.9 if active else 0.68)
    arrow_material.emission = glow
    arrow_material.emission_energy_multiplier = 1.1 if active else 0.66

func _add_flat_piece(node_name: String, dimensions: Vector3, local_position: Vector3, yaw: float) -> void:
    var piece := MeshInstance3D.new()
    piece.name = node_name
    var box := BoxMesh.new()
    box.size = dimensions
    piece.mesh = box
    piece.position = local_position
    piece.rotation.y = yaw
    piece.material_override = arrow_material
    add_child(piece)
    arrow_nodes.append(piece)

func _make_material(base: Color, glow: Color, energy: float) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = Color(base.r, base.g, base.b, 0.5)
    material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.emission_enabled = true
    material.emission = glow
    material.emission_energy_multiplier = energy
    return material
