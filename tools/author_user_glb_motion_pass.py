"""Offline motion refinement for the six user-authorized, derived GLBs.

Usage: blender -b --python author_user_glb_motion_pass.py -- INPUT_DIR OUTPUT_DIR [FILENAMES...]
Writes only to OUTPUT_DIR; refuses in-place processing. Rigs and clips remain
explicitly approximate and are not motion-captured or production-final.
"""
import bpy
import math
import os
import sys
from mathutils import Euler, Matrix, Vector

FILES = [
    "model_a_figure_1_rigged.glb",
    "model_a_figure_2_rigged.glb",
    "model_a_figure_3_rigged.glb",
    "model_b_guard_1_rigged.glb",
    "model_b_guard_2_rigged.glb",
    "model_b_guard_3_rigged.glb",
]
# Role-level cadence, stride, amplitude, and action timing. Local GLB height is
# ~0.58 m; the in-game visual root scales these meshes to ~1.72 m.
PROFILES = {
    "model_a_figure_1_rigged.glb": {"role":"agile_duelist", "family":"A", "walk_frames":28, "stride":0.074, "lift":0.021, "stance":0.60, "phase":0.00, "bob":0.0028, "arm_swing":0.30, "twist":0.075, "attack_frames":24, "guard_frames":24, "recoil_frames":18, "fall_frames":36},
    "model_a_figure_2_rigged.glb": {"role":"raider_skirmisher", "family":"A", "walk_frames":26, "stride":0.082, "lift":0.024, "stance":0.58, "phase":0.09, "bob":0.0032, "arm_swing":0.34, "twist":0.095, "attack_frames":22, "guard_frames":24, "recoil_frames":16, "fall_frames":34},
    "model_a_figure_3_rigged.glb": {"role":"swift_guardian", "family":"A", "walk_frames":20, "stride":0.090, "lift":0.027, "stance":0.56, "phase":0.17, "bob":0.0035, "arm_swing":0.32, "twist":0.085, "attack_frames":22, "guard_frames":24, "recoil_frames":16, "fall_frames":34},
    "model_b_guard_1_rigged.glb": {"role":"armored_sentinel", "family":"B", "walk_frames":32, "stride":0.063, "lift":0.014, "stance":0.68, "phase":0.12, "bob":0.0018, "arm_swing":0.20, "twist":0.045, "attack_frames":30, "guard_frames":36, "recoil_frames":24, "fall_frames":42},
    "model_b_guard_2_rigged.glb": {"role":"heavy_warden", "family":"B", "walk_frames":34, "stride":0.060, "lift":0.013, "stance":0.70, "phase":0.24, "bob":0.0015, "arm_swing":0.18, "twist":0.035, "attack_frames":34, "guard_frames":40, "recoil_frames":26, "fall_frames":44},
    "model_b_guard_3_rigged.glb": {"role":"oath_guardian", "family":"B", "walk_frames":24, "stride":0.078, "lift":0.017, "stance":0.64, "phase":0.31, "bob":0.0020, "arm_swing":0.23, "twist":0.055, "attack_frames":28, "guard_frames":34, "recoil_frames":22, "fall_frames":40},
}
RUN_PROFILES = {
    "model_a_figure_1_rigged.glb": {"frames":12, "stride":0.230, "lift":0.045, "stance":0.412, "phase":0.00, "bob":0.0012, "arm_swing":0.52, "twist":0.12, "lean":-0.10},
    "model_a_figure_2_rigged.glb": {"frames":12, "stride":0.230, "lift":0.046, "stance":0.416, "phase":0.09, "bob":0.0035, "arm_swing":0.58, "twist":0.14, "lean":-0.11},
    "model_a_figure_3_rigged.glb": {"frames":8, "stride":0.240, "lift":0.050, "stance":0.345, "phase":0.17, "bob":0.0012, "arm_swing":0.56, "twist":0.12, "lean":-0.12},
    "model_b_guard_1_rigged.glb": {"frames":12, "stride":0.230, "lift":0.036, "stance":0.425, "phase":0.12, "bob":0.0020, "arm_swing":0.38, "twist":0.07, "lean":-0.14},
    "model_b_guard_2_rigged.glb": {"frames":12, "stride":0.230, "lift":0.034, "stance":0.425, "phase":0.24, "bob":0.0020, "arm_swing":0.32, "twist":0.055, "lean":-0.16},
    "model_b_guard_3_rigged.glb": {"frames":8, "stride":0.240, "lift":0.039, "stance":0.351, "phase":0.31, "bob":0.0010, "arm_swing":0.42, "twist":0.08, "lean":-0.13},
}
FPS = 24
ACTION_NAMES = ["Local_Approx_Attack_Slash", "Local_Approx_Guard", "Local_Approx_Hit_Recoil", "Local_Approx_Fall"]


def remove_verified_helper_meshes():
    removed = []
    for obj in list(bpy.data.objects):
        if obj.type != "MESH" or obj.name != "Icosphere":
            continue
        vertex_count = len(obj.data.vertices)
        weighted_vertices = sum(1 for vertex in obj.data.vertices if vertex.groups)
        has_material = any(material is not None for material in obj.data.materials)
        max_dimension = max(obj.dimensions)
        if vertex_count == 42 and weighted_vertices == 0 and not has_material and max_dimension >= 1.9:
            removed.append(obj.name)
            bpy.data.objects.remove(obj, do_unlink=True)
        else:
            raise RuntimeError(f"Refusing to remove unverified helper mesh: {obj.name}")
    return removed


def make_target(armature, name, location):
    obj = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(obj)
    obj.parent = armature
    obj.matrix_parent_inverse = Matrix.Identity(4)
    obj.empty_display_type = "SPHERE"
    obj.empty_display_size = 0.01
    obj.location = Vector(location)
    return obj


def add_leg_ik(armature, tag):
    targets, poles, constraints = {}, {}, []
    for side in ("L", "R"):
        shin = armature.pose.bones.get("shin." + side)
        thigh_data = armature.data.bones.get("thigh." + side)
        foot_data = armature.data.bones.get("foot." + side)
        if shin is None or thigh_data is None or foot_data is None:
            raise RuntimeError(f"Missing thigh/shin/foot chain {side}")
        x = foot_data.head_local.x
        y = foot_data.head_local.y
        # Place the ankle so the foot-bone endpoint begins at ground level.
        ground_ankle_z = foot_data.head_local.z - foot_data.tail_local.z
        target = make_target(armature, f"{tag}_IK_Foot_{side}", (x, y, ground_ankle_z))
        pole = make_target(armature, f"{tag}_IK_KneePole_{side}", (x * 1.6, y + 0.24, max(0.16, thigh_data.head_local.z * 0.68)))
        orientation_target = make_target(armature, f"{tag}_FootOrientation_{side}", (0.0, 0.0, 0.0))
        orientation_target.rotation_mode = "QUATERNION"
        orientation_target.rotation_quaternion = foot_data.matrix_local.to_quaternion()
        foot_rotation = armature.pose.bones["foot." + side].constraints.new("COPY_ROTATION")
        foot_rotation.name = f"{tag}_PlantFootRotation_{side}"
        foot_rotation.target = orientation_target
        foot_rotation.owner_space = "WORLD"
        foot_rotation.target_space = "WORLD"
        foot_rotation.mix_mode = "REPLACE"
        constraint = shin.constraints.new("IK")
        constraint.name = f"{tag}_FootLock_{side}"
        constraint.target = target
        constraint.pole_target = pole
        constraint.chain_count = 2
        constraint.use_tail = True
        constraint.pole_angle = 0.0
        targets[side], poles[side] = target, pole
        poles[f"ORIENT_{side}"] = orientation_target
        constraints.extend([constraint, foot_rotation])
    return targets, poles, constraints


def ankle_ground_data(armature, side):
    foot = armature.data.bones["foot." + side]
    return foot.head_local.x, foot.head_local.y, foot.head_local.z - foot.tail_local.z


def profile_pose_walk(armature, profile, t):
    amp = profile["arm_swing"]
    freq = 2.0 * math.pi * t
    double = 2.0 * freq
    bob = profile["bob"] * (0.5 - 0.5 * math.cos(double))
    poses = {
        "pelvis": (profile.get("pelvis_sway", 0.018) * math.sin(freq), 0.0, profile.get("pelvis_twist", 0.010) * math.sin(freq)),
        "spine": (profile.get("lean", -0.035) + 0.014 * math.sin(freq + 0.5), 0.0, -profile["twist"] * math.sin(freq)),
        "chest": (0.012 * math.sin(freq + 0.5), 0.0, profile["twist"] * 0.65 * math.sin(freq + 0.35)),
        "neck": (-0.006 * math.sin(freq), 0.0, 0.0),
        "head": (-0.008 * math.sin(freq + 0.3), 0.0, profile["twist"] * 0.18 * math.sin(freq + 0.35)),
        "upper_arm.L": (amp * math.sin(freq + math.pi), 0.0, 0.0),
        "upper_arm.R": (amp * math.sin(freq), 0.0, 0.0),
        "forearm.L": (0.10 + 0.06 * max(0.0, math.sin(freq)), 0.0, 0.0),
        "forearm.R": (0.10 + 0.06 * max(0.0, math.sin(freq + math.pi)), 0.0, 0.0),
    }
    return poses, bob


def smoothstep(a, b, x):
    if x <= a:
        return 0.0
    if x >= b:
        return 1.0
    t = (x - a) / (b - a)
    return t * t * (3.0 - 2.0 * t)


def blend_pose(keys, t):
    # keys: ordered [(normalized_time, {bone: EulerTuple, "pelvis.location": tuple})]
    for i in range(len(keys) - 1):
        t0, p0 = keys[i]
        t1, p1 = keys[i + 1]
        if t <= t1:
            s = smoothstep(t0, t1, t)
            names = set(p0) | set(p1)
            result = {}
            for name in names:
                a = p0.get(name, (0.0, 0.0, 0.0))
                b = p1.get(name, (0.0, 0.0, 0.0))
                result[name] = tuple(float(a[j]) + (float(b[j]) - float(a[j])) * s for j in range(3))
            return result
    return dict(keys[-1][1])


def action_key_sets(profile):
    agile = profile["family"] == "A"
    # Clear anticipation -> contact -> follow-through -> recovery. Keys are
    # angular body poses, not inferred gameplay attacks or motion capture.
    if agile:
        attack = [
            (0.00, {}),
            (0.18, {"spine":(0.03,0.0,-0.10),"chest":(0.04,0.0,-0.14),"upper_arm.R":(0.18,0.0,0.72),"forearm.R":(0.18,0.0,0.40),"upper_arm.L":(-0.08,0.0,-0.18)}),
            (0.38, {"spine":(-0.04,0.0,0.16),"chest":(-0.03,0.0,0.24),"upper_arm.R":(-0.45,0.0,-0.95),"forearm.R":(-0.32,0.0,-0.58),"upper_arm.L":(0.10,0.0,0.24),"forearm.L":(0.12,0.0,0.12),"thigh.L":(0.10,0.0,0.0)}),
            (0.54, {"spine":(-0.02,0.0,0.10),"chest":(0.02,0.0,0.18),"upper_arm.R":(-0.22,0.0,-0.54),"forearm.R":(-0.10,0.0,-0.28),"upper_arm.L":(0.03,0.0,0.08)}),
            (0.76, {"spine":(0.0,0.0,0.0),"chest":(0.0,0.0,0.0),"upper_arm.R":(0.04,0.0,0.12),"forearm.R":(0.05,0.0,0.08),"upper_arm.L":(0.0,0.0,0.0)}),
            (1.00, {}),
        ]
        guard = [
            (0.00, {}),
            (0.18, {"spine":(0.05,0.0,0.06),"chest":(0.07,0.0,0.08),"upper_arm.L":(0.22,0.0,0.50),"forearm.L":(0.35,0.0,0.32),"upper_arm.R":(-0.18,0.0,-0.34),"forearm.R":(-0.28,0.0,-0.26)}),
            (0.34, {"spine":(0.07,0.0,0.08),"chest":(0.09,0.0,0.10),"upper_arm.L":(0.30,0.0,0.64),"forearm.L":(0.52,0.0,0.42),"upper_arm.R":(-0.25,0.0,-0.48),"forearm.R":(-0.44,0.0,-0.38)}),
            (0.72, {"spine":(0.07,0.0,0.08),"chest":(0.09,0.0,0.10),"upper_arm.L":(0.30,0.0,0.64),"forearm.L":(0.52,0.0,0.42),"upper_arm.R":(-0.25,0.0,-0.48),"forearm.R":(-0.44,0.0,-0.38)}),
            (0.88, {"spine":(0.03,0.0,0.02),"chest":(0.03,0.0,0.03),"upper_arm.L":(0.12,0.0,0.25),"forearm.L":(0.18,0.0,0.12),"upper_arm.R":(-0.08,0.0,-0.16),"forearm.R":(-0.14,0.0,-0.10)}),
            (1.00, {}),
        ]
        recoil = [
            (0.00, {}), (0.16, {}),
            (0.36, {"spine":(-0.12,0.0,0.0),"chest":(-0.38,0.0,0.03),"neck":(0.08,0.0,0.0),"head":(0.10,0.0,0.0),"upper_arm.L":(0.24,0.0,0.34),"forearm.L":(0.18,0.0,0.16),"upper_arm.R":(-0.24,0.0,-0.34),"forearm.R":(-0.18,0.0,-0.16)}),
            (0.62, {"spine":(-0.08,0.0,0.0),"chest":(-0.18,0.0,0.0),"upper_arm.L":(0.10,0.0,0.14),"upper_arm.R":(-0.10,0.0,-0.14)}),
            (1.00, {}),
        ]
        fall = [
            (0.00, {}), (0.16, {"spine":(0.10,0.0,0.0),"chest":(0.18,0.0,0.0),"upper_arm.L":(0.30,0.0,0.38),"upper_arm.R":(-0.28,0.0,-0.35),"thigh.L":(0.25,0.0,0.0),"thigh.R":(0.18,0.0,0.0)}),
            (0.46, {"pelvis.location":(0.0,0.0,-0.045),"spine":(0.24,0.0,0.0),"chest":(0.45,0.0,0.0),"neck":(-0.08,0.0,0.0),"upper_arm.L":(0.58,0.0,0.50),"forearm.L":(0.32,0.0,0.16),"upper_arm.R":(-0.60,0.0,-0.48),"forearm.R":(-0.34,0.0,-0.18),"thigh.L":(0.78,0.0,0.0),"thigh.R":(0.68,0.0,0.0),"shin.L":(-0.95,0.0,0.0),"shin.R":(-0.84,0.0,0.0)}),
            (0.74, {"pelvis.location":(0.0,0.0,-0.070),"spine":(0.32,0.0,0.0),"chest":(0.48,0.0,0.0),"neck":(-0.10,0.0,0.0),"upper_arm.L":(0.62,0.0,0.52),"forearm.L":(0.36,0.0,0.18),"upper_arm.R":(-0.64,0.0,-0.50),"forearm.R":(-0.38,0.0,-0.20),"thigh.L":(0.88,0.0,0.0),"thigh.R":(0.74,0.0,0.0),"shin.L":(-1.08,0.0,0.0),"shin.R":(-0.96,0.0,0.0)}),
            (1.00, {}),
        ]
    else:
        attack = [
            (0.00, {}),
            (0.20, {"spine":(0.10,0.0,-0.08),"chest":(0.12,0.0,-0.12),"upper_arm.R":(0.38,0.0,0.92),"forearm.R":(0.20,0.0,0.42),"upper_arm.L":(-0.12,0.0,-0.22),"thigh.R":(0.08,0.0,0.0)}),
            (0.46, {"spine":(-0.04,0.0,0.10),"chest":(0.06,0.0,0.18),"upper_arm.R":(-0.68,0.0,-1.05),"forearm.R":(-0.42,0.0,-0.66),"upper_arm.L":(0.16,0.0,0.30),"forearm.L":(0.20,0.0,0.18),"thigh.L":(0.14,0.0,0.0),"thigh.R":(0.12,0.0,0.0)}),
            (0.62, {"spine":(0.02,0.0,0.04),"chest":(0.10,0.0,0.12),"upper_arm.R":(-0.34,0.0,-0.64),"forearm.R":(-0.18,0.0,-0.34),"upper_arm.L":(0.06,0.0,0.12)}),
            (0.84, {"spine":(0.04,0.0,0.02),"chest":(0.06,0.0,0.02),"upper_arm.R":(0.04,0.0,0.12),"forearm.R":(0.04,0.0,0.08)}),
            (1.00, {}),
        ]
        guard = [
            (0.00, {}),
            (0.18, {"spine":(0.08,0.0,0.02),"chest":(0.10,0.0,0.04),"upper_arm.L":(0.32,0.0,0.62),"forearm.L":(0.50,0.0,0.45),"upper_arm.R":(-0.28,0.0,-0.58),"forearm.R":(-0.48,0.0,-0.40),"thigh.L":(0.13,0.0,0.0),"thigh.R":(0.13,0.0,0.0)}),
            (0.34, {"spine":(0.12,0.0,0.03),"chest":(0.14,0.0,0.06),"upper_arm.L":(0.40,0.0,0.80),"forearm.L":(0.68,0.0,0.58),"upper_arm.R":(-0.36,0.0,-0.76),"forearm.R":(-0.64,0.0,-0.52),"thigh.L":(0.17,0.0,0.0),"thigh.R":(0.17,0.0,0.0)}),
            (0.78, {"spine":(0.12,0.0,0.03),"chest":(0.14,0.0,0.06),"upper_arm.L":(0.40,0.0,0.80),"forearm.L":(0.68,0.0,0.58),"upper_arm.R":(-0.36,0.0,-0.76),"forearm.R":(-0.64,0.0,-0.52),"thigh.L":(0.17,0.0,0.0),"thigh.R":(0.17,0.0,0.0)}),
            (0.90, {"spine":(0.05,0.0,0.01),"chest":(0.06,0.0,0.02),"upper_arm.L":(0.16,0.0,0.28),"forearm.L":(0.24,0.0,0.18),"upper_arm.R":(-0.12,0.0,-0.24),"forearm.R":(-0.22,0.0,-0.16)}),
            (1.00, {}),
        ]
        recoil = [
            (0.00, {}), (0.18, {}),
            (0.42, {"spine":(-0.20,0.0,0.0),"chest":(-0.50,0.0,0.02),"neck":(0.10,0.0,0.0),"head":(0.12,0.0,0.0),"upper_arm.L":(0.34,0.0,0.42),"forearm.L":(0.24,0.0,0.20),"upper_arm.R":(-0.34,0.0,-0.42),"forearm.R":(-0.24,0.0,-0.20),"thigh.L":(0.10,0.0,0.0),"thigh.R":(0.10,0.0,0.0)}),
            (0.70, {"spine":(-0.12,0.0,0.0),"chest":(-0.30,0.0,0.0),"upper_arm.L":(0.18,0.0,0.20),"upper_arm.R":(-0.18,0.0,-0.20)}),
            (1.00, {}),
        ]
        fall = [
            (0.00, {}), (0.14, {"spine":(0.12,0.0,0.0),"chest":(0.22,0.0,0.0),"upper_arm.L":(0.36,0.0,0.42),"upper_arm.R":(-0.36,0.0,-0.42),"thigh.L":(0.30,0.0,0.0),"thigh.R":(0.26,0.0,0.0)}),
            (0.44, {"pelvis.location":(0.0,0.0,-0.045),"spine":(0.32,0.0,0.0),"chest":(0.54,0.0,0.0),"neck":(-0.12,0.0,0.0),"upper_arm.L":(0.72,0.0,0.58),"forearm.L":(0.42,0.0,0.22),"upper_arm.R":(-0.72,0.0,-0.58),"forearm.R":(-0.42,0.0,-0.22),"thigh.L":(0.92,0.0,0.0),"thigh.R":(0.82,0.0,0.0),"shin.L":(-1.20,0.0,0.0),"shin.R":(-1.10,0.0,0.0)}),
            (0.76, {"pelvis.location":(0.0,0.0,-0.075),"spine":(0.38,0.0,0.0),"chest":(0.60,0.0,0.0),"neck":(-0.14,0.0,0.0),"upper_arm.L":(0.76,0.0,0.60),"forearm.L":(0.46,0.0,0.24),"upper_arm.R":(-0.76,0.0,-0.60),"forearm.R":(-0.46,0.0,-0.24),"thigh.L":(1.00,0.0,0.0),"thigh.R":(0.90,0.0,0.0),"shin.L":(-1.30,0.0,0.0),"shin.R":(-1.22,0.0,0.0)}),
            (1.00, {}),
        ]
    return {
        "Local_Approx_Attack_Slash": (profile["attack_frames"], attack),
        "Local_Approx_Guard": (profile["guard_frames"], guard),
        "Local_Approx_Hit_Recoil": (profile["recoil_frames"], recoil),
        "Local_Approx_Fall": (profile["fall_frames"], fall),
    }


def apply_pose(armature, pose, pelvis_bob=0.0):
    for bone in armature.pose.bones:
        bone.rotation_mode = "QUATERNION"
        euler = pose.get(bone.name, (0.0, 0.0, 0.0))
        bone.rotation_quaternion = Euler(euler, "XYZ").to_quaternion()
        bone.location = (0.0, 0.0, 0.0)
        bone.scale = (1.0, 1.0, 1.0)
    pelvis = armature.pose.bones["pelvis"]
    pelvis.location = pose.get("pelvis.location", (0.0, 0.0, pelvis_bob))


def set_fixed_foot_targets(armature, targets, spread=0.028):
    for side in ("L", "R"):
        x, y, z = ankle_ground_data(armature, side)
        offset = spread if side == "L" else -spread
        targets[side].location = Vector((x, y + offset, z))


def set_walk_target_keys(armature, targets, profile, frames):
    scene = bpy.context.scene
    scene.frame_set(0)
    for frame in range(frames + 1):
        t = frame / frames
        for side in ("L", "R"):
            phase = (t + profile["phase"] + (0.0 if side == "L" else 0.5)) % 1.0
            if phase < profile["stance"]:
                u = phase / profile["stance"]
                stride = 0.5 - u
                lift = 0.0
            else:
                u = (phase - profile["stance"]) / (1.0 - profile["stance"])
                stride = -0.5 + u
                lift = profile["lift"] * math.sin(math.pi * u)
            x, y, z = ankle_ground_data(armature, side)
            targets[side].location = Vector((x, y + stride * profile["stride"], z + lift))
            targets[side].keyframe_insert(data_path="location", frame=frame, group=f"foot_{side}")
    for target in targets.values():
        if target.animation_data and target.animation_data.action:
            for fc in target.animation_data.action.fcurves:
                for point in fc.keyframe_points:
                    point.interpolation = "LINEAR"


def bake_action(armature, action, targets, profile, keyframes, is_walk=False):
    # Targets are animated in the scene and the IK constraints are evaluated
    # into the currently assigned action. Blender removes constraints on bake.
    for target in targets.values():
        target.animation_data_clear()
    if is_walk:
        set_walk_target_keys(armature, targets, profile, keyframes)
    else:
        set_fixed_foot_targets(armature, targets)
        for target in targets.values():
            target.keyframe_insert(data_path="location", frame=0)
            target.keyframe_insert(data_path="location", frame=keyframes)
    bpy.context.scene.frame_set(0)
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="DESELECT")
    armature.select_set(True)
    bpy.context.view_layer.objects.active = armature
    result = bpy.ops.nla.bake(
        frame_start=0,
        frame_end=keyframes,
        step=1,
        only_selected=False,
        visual_keying=True,
        clear_constraints=True,
        clear_parents=False,
        use_current_action=True,
        clean_curves=False,
        bake_types={"POSE"},
    )
    if "FINISHED" not in result:
        raise RuntimeError(f"Pose bake failed: {result}")
    # Constraints are cleared by the operator; assert no temporary constraints remain.
    for side in ("L", "R"):
        for bone_name in ("shin." + side, "foot." + side):
            for constraint in list(armature.pose.bones[bone_name].constraints):
                armature.pose.bones[bone_name].constraints.remove(constraint)
    # Bake resampling curves linearly so the foot path cannot overshoot between frames.
    for curve in action.fcurves:
        for point in curve.keyframe_points:
            point.interpolation = "LINEAR"


def new_action(armature, name):
    if armature.animation_data is None:
        armature.animation_data_create()
    old = bpy.data.actions.get(name)
    if old is not None:
        bpy.data.actions.remove(old)
    action = bpy.data.actions.new(name)
    armature.animation_data.action = action
    return action


def build_walk(armature, profile, targets, action_name="Walk_Cycle"):
    frames = int(profile["walk_frames"])
    action = new_action(armature, action_name)
    for frame in range(frames + 1):
        t = frame / frames
        poses, bob = profile_pose_walk(armature, profile, t)
        # Repeat exact endpoint pose; this keeps the loop closed.
        if frame == frames:
            poses, bob = profile_pose_walk(armature, profile, 0.0)
        apply_pose(armature, poses, bob)
        for bone in armature.pose.bones:
            bone.keyframe_insert(data_path="rotation_quaternion", frame=frame, group=bone.name)
            if bone.name == "pelvis":
                bone.keyframe_insert(data_path="location", frame=frame, group=bone.name)
    bake_action(armature, action, targets, profile, frames, is_walk=True)
    action.frame_start = 0
    action.frame_end = frames
    return action


def build_action_clips(armature, profile):
    made = []
    for name, (frames, keysets) in action_key_sets(profile).items():
        action = new_action(armature, name)
        targets, poles, constraints = add_leg_ik(armature, name)
        for frame in range(frames + 1):
            t = frame / frames
            pose = blend_pose(keysets, t)
            apply_pose(armature, pose)
            set_fixed_foot_targets(armature, targets)
            for bone in armature.pose.bones:
                bone.keyframe_insert(data_path="rotation_quaternion", frame=frame, group=bone.name)
                if bone.name == "pelvis":
                    bone.keyframe_insert(data_path="location", frame=frame, group=bone.name)
        bake_action(armature, action, targets, profile, frames, is_walk=False)
        action.frame_start = 0
        action.frame_end = frames
        made.append(name)
        for obj in list(targets.values()) + list(poles.values()):
            bpy.data.objects.remove(obj, do_unlink=True)
    return made


def measure_walk(armature, action, profile):
    armature.animation_data.action = action
    bpy.context.scene.frame_set(0)
    bpy.context.view_layer.update()
    stance_samples = {"L": [], "R": []}
    max_target_residual = 0.0
    idealized_root_drift = {"L": [], "R": []}
    frames = int(profile["walk_frames"])
    for frame in range(frames + 1):
        t = frame / frames
        bpy.context.scene.frame_set(frame)
        bpy.context.view_layer.update()
        for side in ("L", "R"):
            phase = (t + profile["phase"] + (0.0 if side == "L" else 0.5)) % 1.0
            shin = armature.pose.bones["shin." + side]
            foot = armature.pose.bones["foot." + side]
            ankle = shin.tail.copy()
            toe = foot.tail.copy()
            if phase < profile["stance"]:
                u = phase / profile["stance"]
                target_y = ankle_ground_data(armature, side)[1] + (0.5 - u) * profile["stride"]
                target_z = ankle_ground_data(armature, side)[2]
                residual = (ankle - Vector((ankle_ground_data(armature, side)[0], target_y, target_z))).length
                max_target_residual = max(max_target_residual, residual)
                stance_samples[side].append((frame, ankle.z, toe.z))
                # Character-root travel that exactly matches this local stance path.
                idealized_root_drift[side].append((target_y + profile["stride"] * u, ankle.z))
    def span(values, index):
        return max(v[index] for v in values) - min(v[index] for v in values) if values else 0.0
    metrics = {
        "walk_duration_seconds": round(frames / FPS, 6),
        "stance_ratio": profile["stance"],
        "stride_local_m": profile["stride"],
        "swing_lift_local_m": profile["lift"],
        "max_ik_ankle_residual_local_m": round(max_target_residual, 6),
        "left_stance_ankle_vertical_range_local_m": round(span(stance_samples["L"], 1), 6),
        "right_stance_ankle_vertical_range_local_m": round(span(stance_samples["R"], 1), 6),
        "left_stance_toe_vertical_range_local_m": round(span(stance_samples["L"], 2), 6),
        "right_stance_toe_vertical_range_local_m": round(span(stance_samples["R"], 2), 6),
        "idealized_root_contact_drift_local_m": round(max(span(idealized_root_drift["L"], 0), span(idealized_root_drift["R"], 0)), 6),
    }
    return metrics


def process_file(input_dir, output_dir, file_name):
    in_path = os.path.abspath(os.path.join(input_dir, file_name))
    out_path = os.path.abspath(os.path.join(output_dir, file_name))
    if not os.path.isfile(in_path):
        raise RuntimeError(f"Missing input: {in_path}")
    if os.path.realpath(input_dir) == os.path.realpath(output_dir):
        raise RuntimeError("Refusing in-place rewrite; INPUT_DIR and OUTPUT_DIR must differ")
    os.makedirs(output_dir, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=in_path)
    armatures = [obj for obj in bpy.data.objects if obj.type == "ARMATURE"]
    if len(armatures) != 1 or len(armatures[0].data.bones) != 20:
        raise RuntimeError(f"Expected exactly one 20-bone armature in {file_name}; found {len(armatures)}")
    armature = armatures[0]
    weighted_meshes = [obj for obj in bpy.data.objects if obj.type == "MESH" and any(v.groups for v in obj.data.vertices)]
    if len(weighted_meshes) != 1:
        raise RuntimeError(f"Expected one weighted character mesh in {file_name}; found {len(weighted_meshes)}")
    for obj in weighted_meshes:
        for vertex in obj.data.vertices:
            total = sum(group.weight for group in vertex.groups)
            if not vertex.groups or len(vertex.groups) > 4 or abs(total - 1.0) > 0.002:
                raise RuntimeError(f"Unexpected skin weights {file_name}/{obj.name}/{vertex.index}: {total}")
    removed = remove_verified_helper_meshes()
    profile = PROFILES[file_name]
    targets, poles, constraints = add_leg_ik(armature, "Walk")
    walk_action = build_walk(armature, profile, targets)
    for obj in list(targets.values()) + list(poles.values()):
        bpy.data.objects.remove(obj, do_unlink=True)
    run_profile = dict(profile)
    run_profile.update(RUN_PROFILES[file_name])
    run_profile["pelvis_sway"] = 0.0
    run_profile["pelvis_twist"] = 0.0
    run_profile["bob"] = 0.0
    run_profile["walk_frames"] = run_profile["frames"]
    run_targets, run_poles, run_constraints = add_leg_ik(armature, "Run")
    run_action = build_walk(armature, run_profile, run_targets, "Run_Cycle")
    for obj in list(run_targets.values()) + list(run_poles.values()):
        bpy.data.objects.remove(obj, do_unlink=True)
    action_names = build_action_clips(armature, profile)
    metrics = measure_walk(armature, walk_action, profile)
    run_metrics = measure_walk(armature, run_action, run_profile)
    if metrics["max_ik_ankle_residual_local_m"] > 0.003:
        raise RuntimeError(f"IK ankle residual too high for {file_name}: {metrics}")
    if run_metrics["max_ik_ankle_residual_local_m"] > 0.003:
        raise RuntimeError(f"Run IK ankle residual too high for {file_name}: {run_metrics}")
    if max(metrics["left_stance_ankle_vertical_range_local_m"], metrics["right_stance_ankle_vertical_range_local_m"], run_metrics["left_stance_ankle_vertical_range_local_m"], run_metrics["right_stance_ankle_vertical_range_local_m"]) > 0.005:
        raise RuntimeError(f"Foot vertical stability failed for {file_name}: walk={metrics} run={run_metrics}")

    idle = bpy.data.actions.get("Idle_Breath")
    if idle is None:
        raise RuntimeError(f"Missing preserved Idle_Breath action in {file_name}")
    armature.animation_data.action = idle
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="DESELECT")
    armature.select_set(True)
    for obj in [o for o in bpy.data.objects if o.type == "MESH"]:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = armature
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_skins=True,
        export_animations=True,
        export_animation_mode="ACTIONS",
        export_image_format="AUTO",
        export_materials="EXPORT",
        export_cameras=False,
        export_lights=False,
        export_copyright="User-provided; modification and publication permission confirmed",
    )
    print(f"MOTION_PASS file={file_name} role={profile['role']} rig_bones=20 weighted_meshes=1 removed={removed} clips=['Idle_Breath','Walk_Cycle','Run_Cycle',{','.join(action_names)}] walk_metrics={metrics} run_metrics={run_metrics}")


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if len(args) < 2:
        raise SystemExit("Pass INPUT_DIR OUTPUT_DIR [FILENAMES...]")
    input_dir, output_dir = args[:2]
    files = args[2:] or FILES
    for file_name in files:
        if file_name not in PROFILES:
            raise SystemExit(f"Unrecognized model filename: {file_name}")
        process_file(input_dir, output_dir, file_name)


if __name__ == "__main__":
    main()
