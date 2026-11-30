"""Headless round trip through the same helper used by the workshop; no GUI."""
import sys
from pathlib import Path
import importlib.util
import bpy

directory = Path(sys.argv[sys.argv.index("--") + 1])
helper = Path(__file__).resolve().parents[1] / "addons/animation_workshop/blender_exchange.py"
spec = importlib.util.spec_from_file_location("workshop_exchange", helper)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
source = directory / "contact-source.glb"
module.open_copy(source, directory / ("contact-edit-" + str(source.stat().st_mtime_ns) + ".blend"))
bpy.context.scene.frame_set(next(m.frame for m in bpy.context.scene.timeline_markers if m.name == "grip"))
module.capture_grip()
module.capture_grip("holster")
assert "FINISHED" in module.export_clip(directory / "contact-return.glb")
# Standard item template with two independent local anchors.
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.mesh.primitive_cube_add(size=.1)
item = bpy.context.object
item.name = "AnchorItem"
for name, position in [("Grip.Primary", (0, 0, 0)), ("Stow.Primary", (.04, .02, .01))]:
    obj = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = item
    obj.location = position
    obj["workshop_weapon_role"] = name
bpy.ops.export_scene.gltf(filepath=str(directory / "item-anchors.glb"), export_format="GLB", export_extras=True)
obj = next(obj for obj in item.children if obj.name == "Stow.Primary")
obj.name = "Stow.Back"
obj["workshop_weapon_role"] = "Stow.Back"
bpy.ops.export_scene.gltf(filepath=str(directory / "item-legacy-anchor.glb"), export_format="GLB", export_extras=True)
print("ATTACHMENT_BLENDER_PASS", flush=True)
