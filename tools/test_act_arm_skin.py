"""Run with Blender -b <ACT working copy> --python-exit-code 1 --python <this file>."""
from pathlib import Path
import sys
import math

import bpy
import numpy as np
from mathutils import Matrix, Quaternion

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "addons/animation_workshop"))
from arm_skin import install

scene = bpy.context.scene
rig = next(o for o in scene.objects if o.type == "ARMATURE" and "J_Bip_R_Hand" in o.pose.bones)
rig.animation_data_clear()  # This test never saves its working scene.
for bone in rig.pose.bones:
    bone.matrix_basis = Matrix.Identity(4)
bpy.context.view_layer.update()
install(rig)
meshes = [obj for obj in scene.objects if obj.type == "MESH" and obj.find_armature() == rig]
body = next(obj for obj in meshes if obj.name in {"Body", "SkinBaked"} and "EmberSkin_R_LowerArm" in obj.vertex_groups)


def surface():
    evaluated = body.evaluated_get(bpy.context.evaluated_depsgraph_get())
    return np.array([evaluated.matrix_world @ vertex.co for vertex in evaluated.data.vertices])


neutral = surface()
install(rig)
assert np.allclose(neutral, surface(), atol=1e-6, rtol=0)
for side in ("R", "L"):
    lower = rig.pose.bones[f"J_Bip_{side}_LowerArm"]
    hand = rig.pose.bones[f"J_Bip_{side}_Hand"]
    pivot = rig.matrix_world @ lower.head
    wrist = rig.matrix_world @ hand.head
    direction = (wrist-pivot).normalized()
    axis = np.array(direction)
    offsets = neutral - np.array(pivot)
    along = offsets @ axis / (wrist-pivot).length
    prefix = f"EmberSkin_{side}_LowerArm"
    groups = {g.index for g in body.vertex_groups if g.name in (lower.name, prefix) or g.name.startswith(prefix+"_")}
    weights = np.array([sum(g.weight for g in v.groups if g.group in groups) for v in body.data.vertices])
    rest_axis = (lower.bone.matrix_local.inverted() @ hand.bone.head_local).normalized()
    lower.matrix_basis = Quaternion(rest_axis, math.radians(60)).to_matrix().to_4x4()
    bpy.context.view_layer.update()
    assert (rig.matrix_world @ hand.head - wrist).length < .0001
    deformed = surface() - np.array(pivot)
    radial = offsets - np.outer(offsets @ axis, axis)
    rotated = deformed - np.outer(deformed @ axis, axis)
    angles = np.degrees(np.arctan2(np.cross(radial, rotated) @ axis, (radial*rotated).sum(axis=1)))
    near_elbow, near_wrist = [np.median(angles[(along > start) & (along < end) & (weights > .6)])
                              for start, end in ((.06, .38), (.68, .97))]
    assert abs(near_elbow) < 20 and 40 < near_wrist < 65, (side, near_elbow, near_wrist)
    # Large authored twists used to collapse the middle ring to a thin tube.
    for part, child in (("LowerArm","Hand"), ("UpperArm","LowerArm")):
        lower.matrix_basis = Matrix.Identity(4)
        joint = rig.pose.bones[f"J_Bip_{side}_{part}"]
        tip = rig.pose.bones[f"J_Bip_{side}_{child}"]
        axis_local = (joint.bone.matrix_local.inverted() @ tip.bone.head_local).normalized()
        joint.matrix_basis = Quaternion(axis_local, math.radians(105)).to_matrix().to_4x4()
        bpy.context.view_layer.update()
        axis = np.array((rig.matrix_world.to_3x3() @ (tip.bone.head_local-joint.bone.head_local)).normalized())
        pivot = np.array(rig.matrix_world @ joint.bone.head_local)
        offsets = neutral - pivot
        along = offsets @ axis / (tip.bone.head_local-joint.bone.head_local).length
        prefix = f"EmberSkin_{side}_{part}"
        groups = {g.index for g in body.vertex_groups if g.name in (joint.name,prefix) or g.name.startswith(prefix+"_")}
        mask = np.array([sum(g.weight for g in v.groups if g.group in groups) for v in body.data.vertices]) > .8
        mask &= (along > .38) & (along < .62)
        assert mask.any(), (side,part)
        def radius(vertices):
            return np.sqrt(np.mean((vertices-np.outer(vertices @ axis,axis))**2))
        ratio = radius((surface()-pivot)[mask]) / radius(offsets[mask])
        assert .91 < ratio < 1.05, (side,part,ratio)
        joint.matrix_basis = Matrix.Identity(4)
        bpy.context.view_layer.update()
    lower.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()
print("ACT_ARM_SKIN_PASS", body.name)
