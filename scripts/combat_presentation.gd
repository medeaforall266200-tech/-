extends Node3D

const SWING_SOUND: AudioStream = preload("res://assets/audio/combat_swing.wav")
const IMPACT_SOUND: AudioStream = preload("res://assets/audio/combat_hit.wav")
const DARKNESS_SOUND: AudioStream = preload("res://assets/audio/spell_darkness.wav")
const TELEPORT_SOUND: AudioStream = preload("res://assets/audio/spell_teleport.wav")
const DAMAGE_FONT: Font = preload("res://assets/ui/NotoNaskhArabic-Bold.ttf")

const CETHIEL_FRAME_DIR := "res://assets/egypt_art/vfx/cethiel_classic"
const PVFX_EFFECTS := {
    "parry": {
        "frames_dir": "res://assets/egypt_art/vfx/pvfx/parry/frames",
        "manifest": "res://assets/egypt_art/vfx/pvfx/parry/manifest.json",
        "frame_count": 13,
        "frame_ms": 60.0,
    },
    "telegraph": {
        "frames_dir": "res://assets/egypt_art/vfx/pvfx/telegraph/frames",
        "manifest": "res://assets/egypt_art/vfx/pvfx/telegraph/manifest.json",
        "frame_count": 19,
        "frame_ms": 65.0,
    },
}

var _sprite_frames_cache: Dictionary = {}
var _damage_number_sequence := 0

func spawn_slash(world_position: Vector3, yaw: float = 0.0, size_scale: float = 1.0, tint: Color = Color("#ffbd83")) -> AnimatedSprite3D:
    var frames := _get_cethiel_frames()
    if frames == null:
        return null
    var sprite := AnimatedSprite3D.new()
    sprite.name = "Combat_CethielSlash_CC0"
    sprite.sprite_frames = frames
    sprite.animation = "slash"
    sprite.pixel_size = 0.012 * size_scale
    sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    sprite.no_depth_test = true
    sprite.modulate = tint
    add_child(sprite)
    sprite.global_position = world_position
    sprite.rotation.y = yaw
    sprite.animation_finished.connect(sprite.queue_free)
    sprite.play()
    return sprite

func spawn_parry(world_position: Vector3) -> AnimatedSprite3D:
    var frames := _get_pvfx_frames("parry")
    if frames == null:
        return null
    var sprite := AnimatedSprite3D.new()
    sprite.name = "Combat_PVFX_Parry_CC0"
    sprite.sprite_frames = frames
    sprite.animation = "effect"
    sprite.pixel_size = 0.036
    sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    sprite.no_depth_test = true
    sprite.modulate = Color("#f5d69e")
    add_child(sprite)
    sprite.global_position = world_position
    sprite.animation_finished.connect(sprite.queue_free)
    sprite.play()
    return sprite

func spawn_damage_number(amount: float, world_position: Vector3, tint: Color = Color("#ffe0a6"), prefix: String = "", show_decimal_amount: bool = false) -> Label3D:
    if amount <= 0.0:
        return null
    _damage_number_sequence += 1
    var label := Label3D.new()
    label.name = "CombatDamageNumber_%03d" % _damage_number_sequence
    label.text = ("%s%.1f" % [prefix, amount]) if show_decimal_amount else ("%s%d" % [prefix, roundi(amount)])
    label.font = DAMAGE_FONT
    label.font_size = 54
    label.pixel_size = 0.0055
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.no_depth_test = true
    label.shaded = false
    label.modulate = tint
    label.outline_size = 10
    label.outline_modulate = Color("#160b10")
    label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    add_child(label)
    label.global_position = world_position
    var rise := create_tween()
    rise.tween_property(label, "global_position", world_position + Vector3(0.0, 0.95, 0.0), 0.68).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
    var fade := create_tween()
    fade.tween_interval(0.28)
    fade.tween_property(label, "modulate:a", 0.0, 0.4)
    fade.tween_callback(label.queue_free)
    return label

func make_telegraph_sprite() -> AnimatedSprite3D:
    var frames := _get_pvfx_frames("telegraph")
    if frames == null:
        return null
    var sprite := AnimatedSprite3D.new()
    sprite.name = "Combat_PVFX_AOE_CircleWarn_CC0"
    sprite.sprite_frames = frames
    sprite.animation = "effect"
    sprite.pixel_size = 0.07
    sprite.billboard = BaseMaterial3D.BILLBOARD_DISABLED
    sprite.no_depth_test = false
    sprite.rotation.x = -PI * 0.5
    sprite.scale = Vector3(1.0, 1.5, 1.0)
    sprite.modulate = Color("#ffd080")
    return sprite

func make_ground_warning_ring(node_name: String, radius: float, tint: Color, emission_tint: Color) -> MeshInstance3D:
    var ring := MeshInstance3D.new()
    ring.name = node_name
    var warning_mesh := TorusMesh.new()
    warning_mesh.inner_radius = maxf(0.05, radius - 0.13)
    warning_mesh.outer_radius = maxf(0.2, radius)
    warning_mesh.rings = 48
    warning_mesh.ring_segments = 8
    ring.mesh = warning_mesh
    ring.visible = false
    ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var warning_material := StandardMaterial3D.new()
    warning_material.albedo_color = Color(tint.r, tint.g, tint.b, 0.92)
    warning_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    warning_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    warning_material.emission_enabled = true
    warning_material.emission = emission_tint
    warning_material.emission_energy_multiplier = 0.65
    ring.material_override = warning_material
    return ring

func set_ground_warning_ring(ring: MeshInstance3D, radius: float, tint: Color, emission_tint: Color) -> void:
    if ring == null or not is_instance_valid(ring):
        return
    var warning_mesh := ring.mesh as TorusMesh
    if warning_mesh != null:
        warning_mesh.inner_radius = maxf(0.05, radius - 0.13)
        warning_mesh.outer_radius = maxf(0.2, radius)
    var warning_material := ring.material_override as StandardMaterial3D
    if warning_material != null:
        warning_material.albedo_color = Color(tint.r, tint.g, tint.b, 0.92)
        warning_material.emission = emission_tint
        warning_material.emission_energy_multiplier = 0.65

func set_ground_warning_progress(ring: MeshInstance3D, progress: float) -> void:
    if ring == null or not is_instance_valid(ring):
        return
    var warning_material := ring.material_override as StandardMaterial3D
    if warning_material == null:
        return
    var progress_ratio := clampf(progress, 0.0, 1.0)
    warning_material.emission_energy_multiplier = lerpf(0.65, 1.8, progress_ratio)

func spawn_dash_afterimage(source_visual_root: Node3D, trail_direction: Vector3) -> Node3D:
    if source_visual_root == null or not is_instance_valid(source_visual_root):
        return null
    var ghost := source_visual_root.duplicate() as Node3D
    if ghost == null:
        return null
    ghost.name = "Kain_DashAfterimage_LocalPresentation"
    ghost.set_process(false)
    ghost.set_physics_process(false)
    for animation_node in ghost.find_children("*", "AnimationPlayer", true, false):
        var animation_player := animation_node as AnimationPlayer
        if animation_player != null:
            animation_player.stop()
            animation_player.autoplay = ""
    var ghost_material := StandardMaterial3D.new()
    ghost_material.albedo_color = Color(0.61, 0.43, 0.98, 0.4)
    ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    ghost_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    ghost_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
    ghost_material.emission_enabled = true
    ghost_material.emission = Color("#8056e6")
    ghost_material.emission_energy_multiplier = 0.65
    ghost_material.roughness = 1.0
    var mesh_nodes: Array[MeshInstance3D] = []
    if ghost is MeshInstance3D:
        mesh_nodes.append(ghost as MeshInstance3D)
    for mesh_node in ghost.find_children("*", "MeshInstance3D", true, false):
        mesh_nodes.append(mesh_node as MeshInstance3D)
    for mesh_instance in mesh_nodes:
        if mesh_instance == null:
            continue
        mesh_instance.material_override = ghost_material
        mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    if mesh_nodes.is_empty():
        ghost.free()
        return null
    var original_transform := source_visual_root.global_transform
    var trail_vector := trail_direction
    trail_vector.y = 0.0
    if trail_vector.length() < 0.01:
        trail_vector = -original_transform.basis.z
        trail_vector.y = 0.0
    add_child(ghost)
    ghost.global_transform = original_transform
    ghost.global_position -= trail_vector.normalized() * 0.6
    var fade := create_tween()
    fade.tween_property(ghost_material, "albedo_color:a", 0.0, 0.24)
    fade.tween_callback(ghost.queue_free)
    return ghost

func play_sound(sound_id: String, world_position: Vector3, volume_db: float = -4.0) -> AudioStreamPlayer3D:
    var stream: AudioStream
    match sound_id:
        "swing":
            stream = SWING_SOUND
        "impact", "block":
            stream = IMPACT_SOUND
        "darkness":
            stream = DARKNESS_SOUND
        "teleport":
            stream = TELEPORT_SOUND
        _:
            push_warning("Unknown combat sound id: " + sound_id)
            return null
    var audio_player := AudioStreamPlayer3D.new()
    audio_player.name = "CombatSFX_" + sound_id
    audio_player.stream = stream
    audio_player.volume_db = volume_db
    audio_player.unit_size = 6.0
    audio_player.max_distance = 42.0
    add_child(audio_player)
    audio_player.global_position = world_position
    audio_player.finished.connect(audio_player.queue_free)
    audio_player.play()
    return audio_player

func _get_cethiel_frames() -> SpriteFrames:
    if _sprite_frames_cache.has("slash"):
        return _sprite_frames_cache["slash"] as SpriteFrames
    var sprite_frames := SpriteFrames.new()
    sprite_frames.add_animation("slash")
    sprite_frames.set_animation_speed("slash", 20.0)
    sprite_frames.set_animation_loop("slash", false)
    for index in range(1, 13):
        var frame_path := "%s/frame_%02d.png" % [CETHIEL_FRAME_DIR, index]
        var texture := ResourceLoader.load(frame_path) as Texture2D
        if texture == null:
            push_warning("Cethiel slash frame is missing: " + frame_path)
            continue
        sprite_frames.add_frame("slash", texture)
    if sprite_frames.get_frame_count("slash") == 0:
        return null
    _sprite_frames_cache["slash"] = sprite_frames
    return sprite_frames

func _get_pvfx_frames(effect_id: String) -> SpriteFrames:
    if _sprite_frames_cache.has(effect_id):
        return _sprite_frames_cache[effect_id] as SpriteFrames
    if not PVFX_EFFECTS.has(effect_id):
        return null
    var spec: Dictionary = PVFX_EFFECTS[effect_id]
    var manifest_path := String(spec["manifest"])
    if not FileAccess.file_exists(manifest_path):
        push_warning("PVFX manifest is missing: " + manifest_path)
        return null
    var parsed = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
    if not parsed is Dictionary:
        push_warning("PVFX manifest is invalid: " + manifest_path)
        return null
    var manifest: Dictionary = parsed
    var source_size_value: Array = manifest.get("source_size", [])
    var frame_records: Array = manifest.get("frames", [])
    var frame_count := int(spec["frame_count"])
    if source_size_value.size() < 2 or frame_records.size() < frame_count:
        push_warning("PVFX manifest has incomplete frame metadata: " + manifest_path)
        return null
    var source_size := Vector2i(int(source_size_value[0]), int(source_size_value[1]))
    var sprite_frames := SpriteFrames.new()
    sprite_frames.add_animation("effect")
    sprite_frames.set_animation_speed("effect", 1000.0 / float(spec["frame_ms"]))
    sprite_frames.set_animation_loop("effect", false)
    for index in range(1, frame_count + 1):
        var frame_path := "%s/frame_%02d.png" % [String(spec["frames_dir"]), index]
        var frame_texture := ResourceLoader.load(frame_path) as Texture2D
        if frame_texture == null:
            push_warning("PVFX frame is missing: " + frame_path)
            continue
        var frame_image := frame_texture.get_image()
        if frame_image == null or frame_image.is_empty():
            push_warning("PVFX frame could not be read: " + frame_path)
            continue
        var record: Dictionary = frame_records[index - 1]
        var trim_bounds: Array = record.get("trim_bounds", [0, 0, frame_image.get_width(), frame_image.get_height()])
        if trim_bounds.size() < 4:
            push_warning("PVFX frame has invalid trim metadata: " + frame_path)
            continue
        var destination := Vector2i(int(trim_bounds[0]), int(trim_bounds[1]))
        destination.x = clampi(destination.x, 0, source_size.x - 1)
        destination.y = clampi(destination.y, 0, source_size.y - 1)
        var copy_width := mini(frame_image.get_width(), source_size.x - destination.x)
        var copy_height := mini(frame_image.get_height(), source_size.y - destination.y)
        var full_frame := Image.create(source_size.x, source_size.y, false, Image.FORMAT_RGBA8)
        full_frame.fill(Color(0.0, 0.0, 0.0, 0.0))
        if copy_width > 0 and copy_height > 0:
            full_frame.blend_rect(frame_image, Rect2i(0, 0, copy_width, copy_height), destination)
        sprite_frames.add_frame("effect", ImageTexture.create_from_image(full_frame))
    if sprite_frames.get_frame_count("effect") == 0:
        return null
    _sprite_frames_cache[effect_id] = sprite_frames
    return sprite_frames
