extends SceneTree

const MODELS := [
    {"file":"model_a_figure_1_rigged.glb","height":0.590159,"frames":12,"stance":0.412,"phase":0.00,"stride":0.230,"speed":3.25},
    {"file":"model_a_figure_2_rigged.glb","height":0.585195,"frames":12,"stance":0.416,"phase":0.09,"stride":0.230,"speed":3.25},
    {"file":"model_a_figure_3_rigged.glb","height":0.588724,"frames":8,"stance":0.345,"phase":0.17,"stride":0.240,"speed":6.10},
    {"file":"model_b_guard_1_rigged.glb","height":0.573398,"frames":12,"stance":0.425,"phase":0.12,"stride":0.230,"speed":3.25},
    {"file":"model_b_guard_2_rigged.glb","height":0.572941,"frames":12,"stance":0.425,"phase":0.24,"stride":0.230,"speed":3.25},
    {"file":"model_b_guard_3_rigged.glb","height":0.579174,"frames":8,"stance":0.351,"phase":0.31,"stride":0.240,"speed":6.10},
]
const MAX_LOCAL_STANCE_VERTICAL_RANGE := 0.006 # Godot-imported ankle motion; root-space sliding is checked independently.

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var failures: Array[String] = []
    for model_spec_value in MODELS:
        var spec: Dictionary = model_spec_value
        var file_name := String(spec["file"])
        var packed := load("res://assets/egypt_art/user_uploads/" + file_name) as PackedScene
        if packed == null:
            failures.append("Could not load " + file_name)
            continue
        var model := packed.instantiate() as Node3D
        root.add_child(model)
        model.scale = Vector3.ONE * (1.72 / float(spec["height"]))
        await process_frame
        var skeletons := model.find_children("*", "Skeleton3D", true, false)
        var players := model.find_children("*", "AnimationPlayer", true, false)
        if skeletons.is_empty() or players.is_empty():
            failures.append("Missing skeleton/player " + file_name)
            model.queue_free()
            await process_frame
            continue
        var skeleton := skeletons[0] as Skeleton3D
        var player := players[0] as AnimationPlayer
        var left_bone := skeleton.find_bone("foot.L")
        var right_bone := skeleton.find_bone("foot.R")
        if left_bone < 0 or right_bone < 0 or not player.has_animation("Run"):
            failures.append("Missing run clip/ankle bones " + file_name)
            model.queue_free()
            await process_frame
            continue
        var duration := float(spec["frames"]) / 24.0
        var sample_count := int(spec["frames"]) * 4
        player.play("Run")
        player.speed_scale = 1.0
        player.pause()
        var left_segments: Array = []
        var right_segments: Array = []
        var left_current: Array[Vector3] = []
        var right_current: Array[Vector3] = []
        var left_support_heights: Array[float] = []
        var right_support_heights: Array[float] = []
        for sample in range(sample_count + 1):
            var elapsed: float = 2.0 * duration * float(sample) / float(sample_count)
            var clip_time := fmod(elapsed, duration)
            model.position = Vector3(0.0, 0.0, -float(spec["speed"]) * elapsed)
            player.seek(clip_time, true)
            await process_frame
            var cycle := elapsed / duration
            var left_phase := fposmod(cycle + float(spec["phase"]), 1.0)
            var right_phase := fposmod(cycle + float(spec["phase"]) + 0.5, 1.0)
            var left_point := skeleton.global_transform * skeleton.get_bone_global_pose(left_bone).origin
            var right_point := skeleton.global_transform * skeleton.get_bone_global_pose(right_bone).origin
            if left_phase < float(spec["stance"]):
                left_current.append(left_point)
                var left_height: float = skeleton.get_bone_global_pose(left_bone).origin.y
                left_support_heights.append(left_height)
            elif not left_current.is_empty():
                left_segments.append(left_current.duplicate())
                left_current.clear()
            if right_phase < float(spec["stance"]):
                right_current.append(right_point)
                var right_height: float = skeleton.get_bone_global_pose(right_bone).origin.y
                right_support_heights.append(right_height)
            elif not right_current.is_empty():
                right_segments.append(right_current.duplicate())
                right_current.clear()
        if not left_current.is_empty(): left_segments.append(left_current.duplicate())
        if not right_current.is_empty(): right_segments.append(right_current.duplicate())
        var left_slide := _max_forward_range(left_segments)
        var right_slide := _max_forward_range(right_segments)
        var left_vertical_range := _float_range(left_support_heights)
        var right_vertical_range := _float_range(right_support_heights)
        var local_vertical_range := maxf(left_vertical_range, right_vertical_range)
        var imported := player.get_animation("Run")
        print("RUN_CYCLE_RUNTIME model=%s duration=%.3fs speed=%.2f stance=%.3f step_world=%.3fm measured_slide_L=%.3fm_R=%.3fm local_stance_vertical_L=%.3fmm_R=%.3fmm" % [file_name, imported.length, float(spec["speed"]), float(spec["stance"]), float(spec["stride"]) * model.scale.x, left_slide, right_slide, left_vertical_range * 1000.0, right_vertical_range * 1000.0])
        if maxf(left_slide, right_slide) > 0.10:
            failures.append("Run cycle root/foot sync exceeded 0.10m during stance: %s L=%.3f R=%.3f" % [file_name, left_slide, right_slide])
        if local_vertical_range > MAX_LOCAL_STANCE_VERTICAL_RANGE:
            failures.append("Run cycle support-foot vertical motion exceeded 6mm locally: %s range=%.3fmm" % [file_name, local_vertical_range * 1000.0])
        model.queue_free()
        await process_frame
    if failures.is_empty():
        print("RUN_CYCLE_RUNTIME_SYNC=PASS")
        quit(0)
        return
    for failure in failures: push_error(failure)
    quit(1)

func _max_forward_range(segments: Array) -> float:
    var result := 0.0
    for segment_value in segments:
        var segment: Array = segment_value
        if segment.size() < 2: continue
        var low := INF
        var high := -INF
        for point_value in segment:
            var point: Vector3 = point_value
            low = minf(low, point.z)
            high = maxf(high, point.z)
        result = maxf(result, high - low)
    return result

func _float_range(values: Array[float]) -> float:
    if values.is_empty():
        return 0.0
    return float(values.max()) - float(values.min())
