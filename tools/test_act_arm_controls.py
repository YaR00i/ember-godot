"""Exercise FK shoulder and lateral elbow edits on a disposable ACT clip in Blender."""
from pathlib import Path
from math import radians
import sys

import bpy
import numpy as np
from mathutils import Quaternion, Vector

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'addons/animation_workshop'))
import blender_exchange as bridge
from pose_trajectory import action_points

scene = bpy.context.scene
rig = next(o for o in scene.objects if o.type == 'ARMATURE' and 'J_Bip_R_UpperArm' in o.data.bones)
controls = bridge.install_body_controls(Path(bridge.__file__).with_name('pose_controls.py'),rig)
bridge.install_clip_playback(scene)
scene.frame_set(21)
scene.workshop_body_single_frame = False
start_action = rig.animation_data.action

def select(obj):
    for other in bpy.context.selected_objects:
        other.select_set(False)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj

def near(a,b):
    return np.allclose(np.array(a),np.array(b),atol=.00005,rtol=0)

for side in ('L','R'):
    session = controls['begin'](bpy.context)
    marker = session.shoulders[side]
    select(marker)
    collar,upper,lower,hand = [rig.pose.bones[f'J_Bip_{side}_{part}'] for part in ('Shoulder','UpperArm','LowerArm','Hand')]
    fixed_collar, old_upper = collar.matrix.copy(), upper.matrix.copy()
    wrist_local = hand.matrix_basis.copy()
    other = rig.pose.bones['J_Bip_C_Chest']
    spine = other.matrix.copy()
    marker.rotation_quaternion = Quaternion((0,0,1),radians(8)) @ marker.rotation_quaternion
    bpy.context.view_layer.update()
    session.solve(scene)
    assert near(upper.head,old_upper.translation) and near(collar.matrix,fixed_collar)
    assert not near(upper.matrix, old_upper) and near(hand.matrix_basis,wrist_local)
    socket = upper.head.copy()
    upper_local = upper.matrix_basis.copy()
    marker.location.z += .015
    bpy.context.view_layer.update()
    session.solve(scene)
    raise_mm = ((rig.matrix_world @ upper.head)-(rig.matrix_world @ socket)).z*1000
    assert raise_mm > 2 and near(upper.matrix_basis,upper_local), (side,raise_mm)
    assert near(other.matrix,spine)
    assert near(marker.matrix_world.translation,rig.matrix_world @ upper.head)

    cube = session.elbows[side]
    select(cube)
    wrist = rig.matrix_world @ hand.head
    elbow = rig.matrix_world @ lower.head
    old_upper, fixed_collar = upper.matrix.copy(), collar.matrix.copy()
    up = (rig.matrix_world.to_3x3() @ (rig.pose.bones['J_Bip_C_Neck'].head-rig.pose.bones['J_Bip_C_Hips'].head)).normalized()
    roll_before = controls['forearm_roll'](session,side+'Hand')[2]
    cube.rotation_quaternion = Quaternion((0,0,1),radians(10)) @ cube.rotation_quaternion
    bpy.context.view_layer.update()
    session.solve(scene)
    expected = elbow + Quaternion(up,radians(10)) @ (wrist-elbow)
    actual = rig.matrix_world @ hand.head
    assert near(elbow,rig.matrix_world @ lower.head) and near(actual,expected), (side,(actual-expected).length)
    assert near(collar.matrix,fixed_collar) and near(upper.matrix,old_upper) and near(hand.matrix_basis,wrist_local)
    assert abs(controls['forearm_roll'](session,side+'Hand')[2]-roll_before) < .01
    assert near(session.points[side+'Hand'].matrix_world.translation,actual)
    assert bpy.ops.workshop_body.action(operation='YAW_MINUS') == {'FINISHED'}
    assert near(elbow + Quaternion(up,radians(5)) @ (wrist-elbow),rig.matrix_world @ hand.head)
    session.toggle_pin(scene, side+'Hand')
    before = lower.matrix_basis.copy()
    session.elbow_yaw(scene,side,radians(5))
    assert near(before,lower.matrix_basis)
    session.toggle_pin(scene,side+'Hand')
    print('MEASURE',side,'shoulder lift mm',round(raise_mm,2),'elbow drift mm',round((rig.matrix_world @ lower.head-elbow).length*1000,4),
          'wrist shift mm',round((actual-wrist).length*1000,2),'forearm axial change',round(controls['forearm_roll'](session,side+'Hand')[2]-roll_before,3))
    if side=='L':
        controls['cancel'](bpy.context)
        assert scene.frame_current == 21 and rig.animation_data.action == start_action
    else:
        saved = lower.matrix_basis.copy()
        clip = controls['commit'](bpy.context)
        assert 21 in action_points(clip)[lower.name]['rotation']
        scene.frame_set(20)
        scene.frame_set(21)
        assert near(lower.matrix_basis,saved) and marker.hide_get()
print('ACT_ARM_CONTROLS_PASS')
