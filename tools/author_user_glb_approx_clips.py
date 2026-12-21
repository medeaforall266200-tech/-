"""Add temporary keyframed presentation clips to the six user-authorized GLBs.

Run offline from the project root:
  blender -b --python tools/author_user_glb_approx_clips.py -- assets/egypt_art/user_uploads

This never touches the two original uploads. It preserves the main mesh, rig,
materials, source Idle/Walk actions, and existing skin weights. It removes only
the verified unweighted, material-free 42-vertex helper named Icosphere found
at the origin in these processed exports, then adds four clearly-labelled
local pose approximations. These are not motion-captured or professional clips.
"""
import bpy
import math
import os
import sys
from mathutils import Euler, Quaternion

FILES = [
    "model_a_figure_1_rigged.glb",
    "model_a_figure_2_rigged.glb",
    "model_a_figure_3_rigged.glb",
    "model_b_guard_1_rigged.glb",
    "model_b_guard_2_rigged.glb",
    "model_b_guard_3_rigged.glb",
]

# Keyed local Euler values (radians) are converted to quaternions on the
# existing 20-bone provisional biped. Frames are pose beats, not mocap.
CLIPS = {
    "Local_Approx_Attack_Slash": {
        "frames": {
            1: {},
            5: {"spine": (0.00, -0.10, 0.00), "chest": (0.00, -0.18, 0.00),
                "upper_arm.R": (0.20, 0.00, 0.78), "forearm.R": (0.35, 0.00, 0.50),
                "upper_arm.L": (-0.08, 0.00, -0.22)},
            10: {"spine": (0.00, 0.16, 0.00), "chest": (0.00, 0.24, 0.00),
                 "upper_arm.R": (-0.50, 0.00, -0.88), "forearm.R": (-0.35, 0.00, -0.72),
                 "hand.R": (0.00, 0.00, 0.30), "upper_arm.L": (0.10, 0.00, 0.28),
                 "forearm.L": (0.18, 0.00, 0.18)},
            16: {"spine": (0.00, 0.08, 0.00), "chest": (0.00, 0.10, 0.00),
                 "upper_arm.R": (-0.18, 0.00, -0.40), "forearm.R": (-0.12, 0.00, -0.20),
                 "upper_arm.L": (0.04, 0.00, 0.10)},
            24: {},
        },
        "duration": 24,
    },
    "Local_Approx_Guard": {
        "frames": {
            1: {},
            6: {"spine": (0.08, 0.00, 0.00), "chest": (0.10, 0.00, 0.00),
                "upper_arm.L": (0.30, 0.00, 0.58), "forearm.L": (0.42, 0.00, 0.38),
                "upper_arm.R": (-0.30, 0.00, -0.58), "forearm.R": (-0.42, 0.00, -0.38),
                "thigh.L": (0.10, 0.00, 0.00), "thigh.R": (0.10, 0.00, 0.00)},
            12: {"spine": (0.10, 0.00, 0.00), "chest": (0.12, 0.00, 0.00),
                 "upper_arm.L": (0.35, 0.00, 0.82), "forearm.L": (0.68, 0.00, 0.55),
                 "upper_arm.R": (-0.35, 0.00, -0.82), "forearm.R": (-0.68, 0.00, -0.55),
                 "hand.L": (0.00, 0.00, -0.16), "hand.R": (0.00, 0.00, 0.16),
                 "thigh.L": (0.12, 0.00, 0.00), "thigh.R": (0.12, 0.00, 0.00)},
            24: {"spine": (0.10, 0.00, 0.00), "chest": (0.12, 0.00, 0.00),
                 "upper_arm.L": (0.35, 0.00, 0.82), "forearm.L": (0.68, 0.00, 0.55),
                 "upper_arm.R": (-0.35, 0.00, -0.82), "forearm.R": (-0.68, 0.00, -0.55),
                 "hand.L": (0.00, 0.00, -0.16), "hand.R": (0.00, 0.00, 0.16),
                 "thigh.L": (0.12, 0.00, 0.00), "thigh.R": (0.12, 0.00, 0.00)},
            30: {},
        },
        "duration": 30,
    },
    "Local_Approx_Hit_Recoil": {
        "frames": {
            1: {},
            3: {},
            7: {"spine": (-0.15, 0.00, 0.00), "chest": (-0.45, 0.00, 0.00),
                "neck": (0.08, 0.00, 0.00), "head": (0.10, 0.00, 0.00),
                "upper_arm.L": (0.28, 0.00, 0.40), "forearm.L": (0.22, 0.00, 0.18),
                "upper_arm.R": (-0.28, 0.00, -0.40), "forearm.R": (-0.22, 0.00, -0.18)},
            11: {"spine": (-0.10, 0.00, 0.00), "chest": (-0.28, 0.00, 0.00),
                 "neck": (0.04, 0.00, 0.00), "head": (0.04, 0.00, 0.00),
                 "upper_arm.L": (0.15, 0.00, 0.22), "upper_arm.R": (-0.15, 0.00, -0.22)},
            18: {},
        },
        "duration": 18,
    },
    "Local_Approx_Fall": {
        "frames": {
            1: {},
            7: {"spine": (0.10, 0.00, 0.00), "chest": (0.18, 0.00, 0.00),
                "upper_arm.L": (0.35, 0.00, 0.45), "upper_arm.R": (-0.35, 0.00, -0.45),
                "thigh.L": (0.35, 0.00, 0.00), "thigh.R": (0.28, 0.00, 0.00),
                "shin.L": (-0.48, 0.00, 0.00), "shin.R": (-0.42, 0.00, 0.00)},
            15: {"pelvis": (0.00, 0.00, 0.00), "spine": (0.34, 0.00, 0.00),
                 "chest": (0.45, 0.00, 0.00), "neck": (-0.10, 0.00, 0.00),
                 "upper_arm.L": (0.65, 0.00, 0.55), "forearm.L": (0.38, 0.00, 0.20),
                 "upper_arm.R": (-0.65, 0.00, -0.55), "forearm.R": (-0.38, 0.00, -0.20),
                 "thigh.L": (0.85, 0.00, 0.00), "thigh.R": (0.72, 0.00, 0.00),
                 "shin.L": (-1.10, 0.00, 0.00), "shin.R": (-0.95, 0.00, 0.00)},
            24: {"pelvis": (0.00, -0.065, 0.00), "spine": (0.38, 0.00, 0.00),
                 "chest": (0.50, 0.00, 0.00), "neck": (-0.12, 0.00, 0.00),
                 "upper_arm.L": (0.70, 0.00, 0.58), "forearm.L": (0.42, 0.00, 0.22),
                 "upper_arm.R": (-0.70, 0.00, -0.58), "forearm.R": (-0.42, 0.00, -0.22),
                 "thigh.L": (0.98, 0.00, 0.00), "thigh.R": (0.82, 0.00, 0.00),
                 "shin.L": (-1.28, 0.00, 0.00), "shin.R": (-1.14, 0.00, 0.00)},
            32: {"pelvis": (0.00, -0.065, 0.00), "spine": (0.38, 0.00, 0.00),
                 "chest": (0.50, 0.00, 0.00), "neck": (-0.12, 0.00, 0.00),
                 "upper_arm.L": (0.70, 0.00, 0.58), "forearm.L": (0.42, 0.00, 0.22),
                 "upper_arm.R": (-0.70, 0.00, -0.58), "forearm.R": (-0.42, 0.00, -0.22),
                 "thigh.L": (0.98, 0.00, 0.00), "thigh.R": (0.82, 0.00, 0.00),
                 "shin.L": (-1.28, 0.00, 0.00), "shin.R": (-1.14, 0.00, 0.00)},
            36: {},
        },
        "duration": 36,
    },
}


def pose_key(armature, frame, pose):
    bpy.context.scene.frame_set(frame)
    for bone in armature.pose.bones:
        bone.rotation_mode = "QUATERNION"
        bone.rotation_quaternion = Euler(pose.get(bone.name, (0.0, 0.0, 0.0)), "XYZ").to_quaternion()
        bone.location = (0.0, 0.0, 0.0)
        if bone.name == "pelvis":
            bone.location = pose.get("pelvis_location", (0.0, 0.0, 0.0))
        bone.keyframe_insert(data_path="rotation_quaternion", frame=frame, group=bone.name)
        if bone.name == "pelvis":
            bone.keyframe_insert(data_path="location", frame=frame, group=bone.name)


def add_clips(armature):
    if armature.animation_data is None:
        armature.animation_data_create()
    for action in list(bpy.data.actions):
        if action.name.startswith("Local_Approx_"):
            bpy.data.actions.remove(action)
    for action_name, spec in CLIPS.items():
        action = bpy.data.actions.new(action_name)
        armature.animation_data.action = action
        for frame, pose in spec["frames"].items():
            pose_key(armature, frame, pose)
        action.frame_start = min(spec["frames"].keys())
        action.frame_end = max(spec["frames"].keys())
        for curve in action.fcurves:
            for point in curve.keyframe_points:
                point.interpolation = "BEZIER"
                point.handle_left_type = "AUTO_CLAMPED"
                point.handle_right_type = "AUTO_CLAMPED"
    armature.animation_data.action = bpy.data.actions.get("Idle_Breath")
    return [action.name for action in bpy.data.actions if action.name.startswith("Local_Approx_")]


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


def process_file(directory, file_name):
    path = os.path.abspath(os.path.join(directory, file_name))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    armatures = [obj for obj in bpy.data.objects if obj.type == "ARMATURE"]
    if len(armatures) != 1 or len(armatures[0].data.bones) != 20:
        raise RuntimeError(f"Expected one 20-bone armature in {file_name}; found {len(armatures)}")
    armature = armatures[0]
    mesh_objects = [obj for obj in bpy.data.objects if obj.type == "MESH"]
    if not mesh_objects:
        raise RuntimeError(f"No meshes in {file_name}")
    weighted_meshes = [obj for obj in mesh_objects if any(v.groups for v in obj.data.vertices)]
    if not weighted_meshes:
        raise RuntimeError(f"No weighted character mesh in {file_name}")

    # Verify normalized weights and influence ceiling before leaving them intact.
    total_vertices = 0
    for obj in weighted_meshes:
        for vertex in obj.data.vertices:
            total = sum(group.weight for group in vertex.groups)
            if not vertex.groups or len(vertex.groups) > 4 or abs(total - 1.0) > 0.002:
                raise RuntimeError(f"Unexpected skin weights in {file_name}/{obj.name}/vertex {vertex.index}: {total}")
            total_vertices += 1

    removed = remove_verified_helper_meshes()
    clips = add_clips(armature)
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="DESELECT")
    armature.select_set(True)
    for obj in [obj for obj in bpy.data.objects if obj.type == "MESH"]:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = armature

    bpy.ops.export_scene.gltf(
        filepath=path,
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
    print(f"USER_GLB_AUTHORED file={file_name} bones=20 weighted_vertices={total_vertices} removed={removed} clips={clips}")


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if len(args) != 1:
        raise SystemExit("Pass the user_uploads directory as the only argument")
    directory = os.path.abspath(args[0])
    for file_name in FILES:
        process_file(directory, file_name)


if __name__ == "__main__":
    main()
