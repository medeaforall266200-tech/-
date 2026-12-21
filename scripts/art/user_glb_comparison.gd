extends Node3D

const MODELS := [
	{"file": "model_a_figure_1_rigged.glb", "title": "A-1 • صدى الرماد", "rigged": true},
	{"file": "model_a_figure_2_opt.glb", "title": "A-2 • ثابت", "rigged": false},
	{"file": "model_a_figure_3_opt.glb", "title": "A-3 • ثابت", "rigged": false},
	{"file": "model_b_guard_1_rigged.glb", "title": "B-1 • حارس الختم", "rigged": true},
	{"file": "model_b_guard_2_opt.glb", "title": "B-2 • ثابت", "rigged": false},
	{"file": "model_b_guard_3_rigged.glb", "title": "B-3 • حارس الختم", "rigged": true},
]

func _ready() -> void:
	name = "UserGLBSeparatedRigComparison"
	_build_lighting()
	_build_stage()
	_add_headers()
	_add_figures()
	_add_camera()
	if OS.get_environment("CAPTURE_USER_GLB_COMPARE") == "1":
		await get_tree().process_frame
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		image.save_png("res://screenshots/user_glb_rig_comparison.png")
		print("USER_GLB_COMPARISON_SCREENSHOT=res://screenshots/user_glb_rig_comparison.png")
		get_tree().quit()

func _build_lighting() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#121620")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#998f8c")
	env.ambient_light_energy = 0.78
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-36.0, -24.0, 0.0)
	sun.light_color = Color("#f4d1ad")
	sun.light_energy = 1.25
	add_child(sun)
	var rim := OmniLight3D.new()
	rim.position = Vector3(0.0, 3.7, -2.7)
	rim.light_color = Color("#ce7356")
	rim.light_energy = 4.0
	rim.omni_range = 12.0
	add_child(rim)

func _build_stage() -> void:
	var floor := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(15.0, 6.5)
	floor.mesh = plane
	floor.position = Vector3(0.0, -0.09, 0.0)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#262832")
	material.roughness = 0.94
	floor.material_override = material
	add_child(floor)

func _add_headers() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var title := Label.new()
	title.text = "USER GLB  •  SPLIT + OPTIMIZED  •  LOCAL RIG TEST"
	title.position = Vector2(22.0, 14.0)
	title.add_theme_font_size_override("font_size", 23)
	title.add_theme_color_override("font_color", Color("#f3e3d0"))
	layer.add_child(title)
	var note := Label.new()
	note.text = "RIGGED: A-1 / B-1 / B-3  •  20–21 joints  •  Idle_Breath + Walk (locally generated, approximate)     |     STATIC: A-2 / A-3 / B-2 (no source rig)"
	note.position = Vector2(22.0, 51.0)
	note.add_theme_font_size_override("font_size", 14)
	note.add_theme_color_override("font_color", Color("#d3a87d"))
	layer.add_child(note)

func _add_figures() -> void:
	var x_positions := [-5.0, -3.0, -1.0, 1.0, 3.0, 5.0]
	for index in range(MODELS.size()):
		var record: Dictionary = MODELS[index]
		var x: float = x_positions[index]
		var pedestal := CylinderMesh.new()
		pedestal.top_radius = 0.69
		pedestal.bottom_radius = 0.75
		pedestal.height = 0.13
		var plinth := MeshInstance3D.new()
		plinth.name = "ComparisonPlinth_%02d" % index
		plinth.mesh = pedestal
		plinth.position = Vector3(x, -0.01, 0.0)
		var plinth_mat := StandardMaterial3D.new()
		plinth_mat.albedo_color = Color("#343039")
		plinth_mat.roughness = 0.86
		plinth.material_override = plinth_mat
		add_child(plinth)
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.57
		torus.outer_radius = 0.60
		ring.mesh = torus
		ring.position = Vector3(x, 0.07, 0.0)
		ring.rotation.x = PI * 0.5
		var ring_mat := StandardMaterial3D.new()
		ring_mat.albedo_color = Color("#b2654c")
		ring_mat.emission_enabled = true
		ring_mat.emission = Color("#5e2527")
		ring_mat.emission_energy_multiplier = 0.35
		ring.material_override = ring_mat
		add_child(ring)
		var path := "res://assets/egypt_art/user_uploads/" + String(record["file"])
		var packed := ResourceLoader.load(path) as PackedScene
		if packed == null:
			push_error("User GLB failed to load: " + path)
			continue
		var model := packed.instantiate() as Node3D
		model.name = String(record["file"]).get_basename()
		model.position = Vector3(x, 0.08, 0.0)
		model.scale = Vector3.ONE * (2.55 if String(record["file"]).begins_with("model_a") else 2.35)
		add_child(model)
		if String(record["file"]).begins_with("model_a"):
			var spectral := StandardMaterial3D.new()
			spectral.albedo_color = Color("#766a7b")
			spectral.roughness = 0.82
			spectral.emission_enabled = true
			spectral.emission = Color("#211a2e")
			spectral.emission_energy_multiplier = 0.16
			for mesh_node in model.find_children("*", "MeshInstance3D", true, false):
				(mesh_node as MeshInstance3D).material_override = spectral
		if bool(record["rigged"]):
			var players := model.find_children("*", "AnimationPlayer", true, false)
			if players.is_empty():
				push_error("Expected locally rigged model has no AnimationPlayer: " + path)
			else:
				var player := players[0] as AnimationPlayer
				if player.has_animation("Idle_Breath"):
					player.play("Idle_Breath")
				elif player.has_animation("Walk"):
					player.play("Walk")
			_add_badge(x, "RIGGED  •  20–21 bones\nIdle_Breath + Walk", Color("#f0ba82"), 0.0)
		else:
			_add_badge(x, "STATIC  •  no source rig", Color("#b5b0ac"), 0.0)
		_add_nameplate(x, String(record["title"]))

func _add_badge(x: float, text_value: String, tint: Color, y: float) -> void:
	var badge := Label3D.new()
	badge.text = text_value
	badge.font_size = 20
	badge.pixel_size = 0.006
	badge.outline_size = 5
	badge.outline_modulate = Color("#080a10")
	badge.modulate = tint
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.no_depth_test = true
	badge.position = Vector3(x, 2.15 + y, 0.15)
	add_child(badge)

func _add_nameplate(x: float, text_value: String) -> void:
	var label := Label3D.new()
	label.text = text_value
	label.font_size = 24
	label.pixel_size = 0.007
	label.outline_size = 6
	label.outline_modulate = Color("#080a10")
	label.modulate = Color("#f1dfca")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = Vector3(x, 0.05, 0.8)
	add_child(label)

func _add_camera() -> void:
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 6.7
	camera.position = Vector3(0.0, 6.4, 13.2)
	camera.current = true
	add_child(camera)
	camera.look_at(Vector3(0.0, 1.05, 0.0), Vector3.UP)
