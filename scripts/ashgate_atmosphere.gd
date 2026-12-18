extends Node3D

# Modular WorldEnvironment and warm gate lighting for the offline GL Compatibility build.
var world: Node

func configure(world_root: Node) -> void:
    world = world_root
    _build_environment()
    _build_gate_lights()

func _build_environment() -> void:
    var world_environment := WorldEnvironment.new()
    world_environment.name = "AshSlateWorldEnvironment"
    var environment := Environment.new()
    environment.background_mode = Environment.BG_SKY
    var sky := Sky.new()
    var sky_material := ProceduralSkyMaterial.new()
    sky_material.sky_top_color = Color("#090d14")
    sky_material.sky_horizon_color = Color("#25232b")
    sky_material.ground_bottom_color = Color("#0b0e13")
    sky_material.ground_horizon_color = Color("#211d22")
    sky_material.sun_angle_max = 18.0
    sky.sky_material = sky_material
    environment.sky = sky
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = Color("#69727f")
    environment.ambient_light_energy = 0.29
    environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    environment.fog_enabled = true
    environment.fog_mode = Environment.FOG_MODE_DEPTH
    environment.fog_light_color = Color("#29272d")
    environment.fog_light_energy = 0.72
    environment.fog_density = 0.008
    environment.fog_depth_begin = 18.0
    environment.fog_depth_end = 132.0
    environment.fog_depth_curve = 1.25
    environment.glow_enabled = true
    environment.glow_intensity = 0.38
    world_environment.environment = environment
    add_child(world_environment)

    var key_light := DirectionalLight3D.new()
    key_light.name = "AshfallCopperKey"
    key_light.rotation_degrees = Vector3(-48.0, -31.0, 0.0)
    key_light.light_color = Color("#c68b79")
    key_light.light_energy = 0.76
    key_light.shadow_enabled = true
    key_light.directional_shadow_max_distance = 92.0
    add_child(key_light)

    var cool_fill := DirectionalLight3D.new()
    cool_fill.name = "SlateBlueFill"
    cool_fill.rotation_degrees = Vector3(28.0, 142.0, 0.0)
    cool_fill.light_color = Color("#8595ad")
    cool_fill.light_energy = 0.11
    add_child(cool_fill)

func _build_gate_lights() -> void:
    var ground_y := 0.0
    if world != null and world.has_method("ground_height_at"):
        ground_y = world.ground_height_at(0.0, -32.0)
    for side in [-1.0, 1.0]:
        var lamp := OmniLight3D.new()
        lamp.name = "GateCopperRimLight"
        lamp.position = Vector3(side * 7.0, ground_y + 5.5, -31.2)
        lamp.light_color = Color("#e56e58") if side < 0.0 else Color("#d18a59")
        lamp.light_energy = 1.65
        lamp.omni_range = 12.5
        lamp.shadow_enabled = false
        add_child(lamp)

        var brazier_core := MeshInstance3D.new()
        brazier_core.name = "GateEmberCore"
        var core_mesh := SphereMesh.new()
        core_mesh.radius = 0.22
        core_mesh.height = 0.44
        brazier_core.mesh = core_mesh
        brazier_core.position = lamp.position
        var core_material := StandardMaterial3D.new()
        core_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        core_material.albedo_color = Color("#ff9b66")
        core_material.emission_enabled = true
        core_material.emission = Color("#f24e46")
        core_material.emission_energy_multiplier = 1.7
        brazier_core.material_override = core_material
        add_child(brazier_core)
