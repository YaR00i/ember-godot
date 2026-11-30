"""In a disposable Blender window run --factory-startup working.blend --python this_file."""
import os
import sys
import traceback
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "addons/animation_workshop"))
import blender_exchange as bridge


def exercise():
    scene = bpy.context.scene
    rig = next(obj for obj in scene.objects if obj.type == 'ARMATURE' and 'J_Bip_R_Hand' in obj.pose.bones)
    module = bridge.install_body_controls(Path(bridge.__file__).with_name('pose_controls.py'), rig)
    bridge.install_clip_playback(scene)
    scene.frame_set((scene.frame_start + scene.frame_end) // 3)
    action = bpy.ops.workshop_body.action
    action('EXEC_DEFAULT', True, operation='BEGIN')
    for key in ('Pelvis', 'Neck', 'LHand', 'LElbow'):
        action('EXEC_DEFAULT', True, operation='PIN_' + key)

    def current():
        session = module['begin'].__globals__['SESSION']
        assert session, "Undo left pose editing"
        assert {'Pelvis', 'Neck', 'LHand', 'LElbow'} <= session.pin_positions.keys()
        rig = bpy.context.scene.workshop_body_rig
        return {key: np.array(rig.matrix_world @ rig.pose.bones[name].matrix)
                for key, name in module['PIN_BONES'].items()} | {
                name: np.array(rig.matrix_world @ rig.pose.bones[name].matrix)
                for name in session.names}

    def drag(offset):
        bpy.ops.transform.translate('EXEC_DEFAULT', True, value=offset)
        yield

    def matches(expected):
        pose = current()
        for key, matrix in expected.items():
            assert np.allclose(pose[key], matrix, atol=.0001), key

    base = current()
    yield
    yield from drag((.04, -.02, .015))
    first = current()
    assert np.linalg.norm(first['RHand'][:3, 3]-base['RHand'][:3, 3]) > .01
    yield from drag((.015, -.02, .03))
    second = current()
    assert np.linalg.norm(second['RHand'][:3, 3]-first['RHand'][:3, 3]) > .002
    for pose in (first, second):
        for key in ('Pelvis', 'Neck', 'LHand', 'LElbow'):
            assert np.allclose(pose[key][:3, 3], base[key][:3, 3], atol=.00007), key
    for expected, redo in ((first, False), (base, False), (first, True), (second, True), (first, False)):
        operation = bpy.ops.ed.redo if redo else bpy.ops.ed.undo
        assert operation() == {'FINISHED'}
        yield
        matches(expected)
    yield from drag((.02, 0, .01))
    assert np.linalg.norm(current()['RHand'][:3, 3]-first['RHand'][:3, 3]) > .002

    # Use Blender's native R operator on the elbow cube. An unlocked proxy
    # that rotates independently of the rig must also fail this check.
    session = module['begin'].__globals__['SESSION']
    for obj in bpy.context.selected_objects: obj.select_set(False)
    pole = session.elbows['R']
    pole.select_set(True)
    bpy.context.view_layer.objects.active = pole
    assert not any(pole.lock_rotation)
    bpy.ops.ed.undo_push(message="Selected elbow")
    origin = current()
    bpy.ops.transform.rotate('EXEC_DEFAULT', True, value=.35, orient_axis='Y')
    yield
    turned = current()
    assert np.linalg.norm(turned['RElbow'][:3,3]-origin['RElbow'][:3,3]) > .005
    assert np.linalg.norm(turned['RHand'][:3,3]-origin['RHand'][:3,3]) < .0005
    for operation, expected in ((bpy.ops.ed.undo, origin), (bpy.ops.ed.redo, turned)):
        assert operation() == {'FINISHED'}
        yield
        matches(expected)


    origin = current()
    bpy.ops.transform.rotate('EXEC_DEFAULT', True, value=.22, orient_axis='Z')
    yield
    sideways = current()
    assert np.allclose(sideways['RElbow'][:3,3], origin['RElbow'][:3,3], atol=.0001)
    assert np.linalg.norm(sideways['RHand'][:3,3] - origin['RHand'][:3,3]) > .001
    for operation, expected in ((bpy.ops.ed.undo, origin), (bpy.ops.ed.redo, sideways)):
        assert operation() == {'FINISHED'}
        yield
        matches(expected)

    session = module['begin'].__globals__['SESSION']
    for obj in bpy.context.selected_objects:
        obj.select_set(False)
    shoulder = session.shoulders['R']
    shoulder.select_set(True)
    bpy.context.view_layer.objects.active = shoulder
    bpy.ops.ed.undo_push(message='Selected shoulder')
    bpy.ops.transform.rotate('EXEC_DEFAULT', True, value=.13, orient_axis='X')
    yield
    pivoted = current()
    assert np.allclose(pivoted['J_Bip_R_Shoulder'], sideways['J_Bip_R_Shoulder'], atol=.0001)
    assert np.linalg.norm(pivoted['RElbow'][:3,3] - sideways['RElbow'][:3,3]) > .001
    yield from drag((0, 0, .012))
    raised = current()
    assert raised['J_Bip_R_UpperArm'][2,3] - pivoted['J_Bip_R_UpperArm'][2,3] > .005
    for operation, expected in ((bpy.ops.ed.undo, pivoted), (bpy.ops.ed.redo, raised)):
        assert operation() == {'FINISHED'}
        yield
        matches(expected)


steps = exercise()


def advance():
    window = bpy.context.window_manager.windows[0]
    view = next(area for area in window.screen.areas if area.type == 'VIEW_3D')
    region = next(region for region in view.regions if region.type == 'WINDOW')
    with bpy.context.temp_override(window=window, area=view, region=region):
        try:
            next(steps)
        except StopIteration:
            print("ACT_POSE_HISTORY_PASS", flush=True)
            bpy.ops.wm.quit_blender()
            return None
        except Exception:
            traceback.print_exc()
            sys.stderr.flush()
            os._exit(1)
    return .35


bpy.app.timers.register(advance, first_interval=.8)

