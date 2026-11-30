"""Blender background check. Pass an ACT .blend, fixture directory and held/draw/equip."""
import json
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "addons/animation_workshop"))
import blender_exchange as bridge

model, directory, case = sys.argv[sys.argv.index("--")+1:]
folder = Path(directory)
source = folder / (case+".glb")
output = folder / (case+"-return.glb")
bridge.open_act_clip(Path(model), None, source, output, Path(bridge.__file__).with_name("pose_controls.py"), .10)
scene = bpy.context.scene
rig = scene.workshop_body_rig
prop = next(o for o in scene.objects if o.get("workshop_clip_item"))
assert Path(bpy.data.filepath).resolve() != Path(model).resolve()

if case == "held":
    bone = rig.pose.bones[scene["workshop_grip_bone"]]
    def offset():
        return (rig.matrix_world @ bone.matrix).inverted() @ prop.matrix_world
    before = offset().copy()
    initial = prop.matrix_world.translation.copy()
    controls = bridge._pose_module
    edit = controls["begin"](bpy.context)
    assert len(edit.points) == 8
    edit.points["RHand"].location += Vector((0,-.045,.025))
    bpy.context.view_layer.update()
    edit.solve(scene,80)
    controls["commit"](bpy.context)
    bpy.context.view_layer.update()
    assert (prop.matrix_world.translation-initial).length > .003
    assert (before.translation-offset().translation).length < .001
    bridge.capture_grip()
elif case == "draw":
    scene.frame_set(scene.frame_start+9)
    assert bpy.ops.object.workshop_select_string() == {"FINISHED"}
    draw = bpy.context.object
    rest = Vector(draw["workshop_draw_rest"])
    assert (draw.location-rest-Vector((0,.12,0))).length < .001
    draw.location = rest+Vector((.025,.22,.015))
    draw.keyframe_insert("location", frame=scene.frame_current)
    bpy.context.view_layer.update()
    goal = scene["workshop_target_draw"]
    shoulder = rig.matrix_world @ rig.pose.bones["J_Bip_R_UpperArm"].head
    wrist = rig.pose.bones["J_Bip_R_Hand"]
    reachable = shoulder.lerp(rig.matrix_world @ wrist.head,.8)+Vector((0,-.025,.02))
    moved = draw.matrix_world.copy()
    moved.translation += reachable-goal.matrix_world.translation
    draw.matrix_world = moved
    bpy.context.view_layer.update()
    error = (rig.matrix_world @ wrist.head-goal.matrix_world.translation).length
    print("Live wrist error (mm)", error*1000)
    assert error < .001
    assert bpy.ops.pose.workshop_set_support(contact="off") == {"FINISHED"}
    assert wrist.constraints["Ember · контакт"].influence == 0
    assert bpy.ops.pose.workshop_set_support(contact="draw") == {"FINISHED"}
    scene.frame_set(scene.frame_current)
    pole = scene["workshop_elbow_target"]
    pole.location += Vector((0,.035,.015))
    bpy.context.view_layer.update()
elif case == "equip":
    for name, binding in (("grip","grip_bone"),("release","holster_bone")):
        scene.frame_set(scene.timeline_markers[name].frame)
        active = [c for c in prop.constraints if c.influence>.99]
        assert len(active)==1 and active[0].target.get("workshop_mount_edit")==binding
        bridge.capture_grip("grip" if binding=="grip_bone" else "holster")
else:
    raise ValueError(case)
assert bpy.ops.export_scene.workshop_clip() == {"FINISHED"}
assert output.is_file()
if case == "draw":
    channels = json.loads(Path(str(output)+".json").read_text(encoding="utf-8"))["pose_channels"]
    assert all("rotation" in channels["J_Bip_R_"+part] for part in ("UpperArm","LowerArm"))
print("ACT exchange verified",case,output)
