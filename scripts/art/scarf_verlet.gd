extends Node3D

## Small local Verlet cloth-chain placeholder for the tattered scarf tails.
var strips: Array[Dictionary] = []
var sim_time := 0.0

func _ready() -> void:
    _make_strip("ScarfTail_Left", Vector3(-0.08, 1.42, -0.12), 7, 0.24, 0.30, Color("#85283a"), 0.0)
    _make_strip("ScarfTail_Right", Vector3(0.08, 1.4, -0.16), 6, 0.26, 0.22, Color("#ad3446"), 1.7)

func _make_strip(strip_name: String, anchor: Vector3, segment_count: int, rest_length: float, width: float, color: Color, phase: float) -> void:
    var points := PackedVector3Array()
    var previous := PackedVector3Array()
    var pieces: Array[MeshInstance3D] = []
    var cloth_material := StandardMaterial3D.new()
    cloth_material.albedo_color = color
    cloth_material.roughness = 0.88
    cloth_material.emission_enabled = true
    cloth_material.emission = color.darkened(0.42)
    cloth_material.emission_energy_multiplier = 0.12
    for index in range(segment_count + 1):
        var point := anchor + Vector3(sin(phase + float(index) * 0.22) * 0.07, -float(index) * 0.035, -float(index) * rest_length)
        points.append(point)
        previous.append(point)
        if index >= segment_count:
            continue
        var panel := MeshInstance3D.new()
        panel.name = "%s_Panel_%02d" % [strip_name, index]
        var panel_mesh := BoxMesh.new()
        var taper := 1.0 - float(index) / float(segment_count) * 0.48
        var ragged := 0.82 if index == segment_count - 1 and phase > 1.0 else 1.0
        panel_mesh.size = Vector3(width * taper * ragged, 0.024, rest_length * 1.13)
        panel.mesh = panel_mesh
        panel.material_override = cloth_material
        add_child(panel)
        pieces.append(panel)
    strips.append({"name": strip_name, "anchor": anchor, "rest": rest_length, "points": points, "previous": previous, "pieces": pieces, "phase": phase})

func _physics_process(delta: float) -> void:
    sim_time += delta
    for strip_index in range(strips.size()):
        var strip: Dictionary = strips[strip_index]
        var points: PackedVector3Array = strip["points"]
        var previous: PackedVector3Array = strip["previous"]
        var rest_length: float = strip["rest"]
        var anchor: Vector3 = strip["anchor"]
        var phase: float = strip["phase"]
        var wind := Vector3(sin(sim_time * 1.7 + phase) * 1.6, cos(sim_time * 1.15 + phase) * 0.55, cos(sim_time * 1.4 + phase) * 1.1)
        for index in range(1, points.size()):
            var current := points[index]
            var velocity := (current - previous[index]) * 0.985
            previous[index] = current
            points[index] = current + velocity + (Vector3(0.0, -3.8, 0.0) + wind) * delta * delta
        for _iteration in range(5):
            points[0] = anchor
            for index in range(1, points.size()):
                var offset := points[index] - points[index - 1]
                var direction := offset.normalized() if offset.length_squared() > 0.000001 else Vector3(0.0, -0.2, -0.98)
                points[index] = points[index - 1] + direction * rest_length
        var pieces: Array = strip["pieces"]
        for index in range(pieces.size()):
            var panel: MeshInstance3D = pieces[index]
            var midpoint := (points[index] + points[index + 1]) * 0.5
            panel.global_position = to_global(midpoint)
            panel.look_at(to_global(points[index + 1]), Vector3.UP)
        strip["points"] = points
        strip["previous"] = previous
        strips[strip_index] = strip
