"""Prepare the known VRoid colour inputs for Blender's native glTF exporter."""

from contextlib import contextmanager

import bpy
import numpy as np


def _pixels(image, size):
    width, height = image.size
    rgba = np.empty(width * height * 4, dtype=np.float32)
    image.pixels.foreach_get(rgba)
    rgba = rgba.reshape(height, width, 4)
    if (width, height) == size:
        return rgba
    x = np.arange(size[0]) * width // size[0]
    y = np.arange(size[1]) * height // size[1]
    return rgba[y[:, None], x]


def _face_color(node, size):
    if node.type == 'TEX_IMAGE':
        return _pixels(node.image, size)
    below = _face_color(node.inputs['Below'].links[0].from_node, size)
    above = _face_color(node.inputs['Above'].links[0].from_node, size)
    visibility = node.inputs['Below alpha'].links[0].from_node
    if visibility.type == 'MATH' and visibility.operation == 'MULTIPLY':
        below[..., 3] *= visibility.inputs[1].default_value
    cover = above[..., 3:4]
    under = below[..., 3:4] * (1 - cover)
    alpha = under + cover
    color = below[..., :3] * under + above[..., :3] * cover
    np.divide(color, alpha, out=color, where=alpha > 0.0)
    return np.concatenate((color, alpha), axis=2)


def _export_material(material, images):
    if material is None or material.node_tree is None:
        return None
    original = bpy.data.materials.get(material.get('ce_orig', '')) or material
    if original.node_tree is None:
        return None
    nodes = original.node_tree.nodes
    base = next((node for node in nodes if node.type == 'TEX_IMAGE' and node.image and node.label == 'BASE COLOR'), None)
    result = next((node for node in nodes if node.name in ('ACT · VRoid · FaceSkin result', 'ACT · VRoid · FaceEyeline result')), None)
    if base is None or (result is None and any(node.type == 'BSDF_PRINCIPLED' for node in nodes)):
        return None

    image = base.image
    if result is not None:
        size = tuple(image.size)
        pixels = _face_color(result, size)
        image = bpy.data.images.new(original.name + ' · Ember Colour', *size, alpha=True)
        images.append(image)
        image.pixels.foreach_set(pixels.ravel())
        image.pack()

    export = bpy.data.materials.new(material.name + ' · Ember')
    export.use_nodes = True
    export.use_backface_culling = material.use_backface_culling
    shader = next(node for node in export.node_tree.nodes if node.type == 'BSDF_PRINCIPLED')
    shader.inputs['Metallic'].default_value = 0
    texture = export.node_tree.nodes.new('ShaderNodeTexImage')
    texture.image = image
    export.node_tree.links.new(texture.outputs['Color'], shader.inputs['Base Color'])
    if 'SKIN' not in original.name or material.surface_render_method == 'BLENDED':
        export.node_tree.links.new(texture.outputs['Alpha'], shader.inputs['Alpha'])
        export.surface_render_method = material.surface_render_method
    return export


@contextmanager
def gltf_materials(context, rig):
    """Use export materials on object slots only for the duration of the GLB write."""
    replacements = {}
    slots = []
    images = []
    try:
        descendants = set(rig.children_recursive)
        for obj in context.visible_objects:
            if obj.type != 'MESH' or obj.hide_render or (obj not in descendants and obj.find_armature() != rig):
                continue
            used = {face.material_index for face in obj.data.polygons}
            for index in used:
                if index >= len(obj.material_slots):
                    continue
                slot = obj.material_slots[index]
                material = slot.material
                if material not in replacements:
                    replacements[material] = _export_material(material, images)
                if replacements[material] is not None:
                    slots.append((slot, slot.link, material))
                    slot.link = 'OBJECT'
                    slot.material = replacements[material]
        yield
    finally:
        for slot, link, material in reversed(slots):
            slot.material = material
            slot.link = link
        for material in replacements.values():
            if material is not None:
                bpy.data.materials.remove(material)
        for image in images:
            bpy.data.images.remove(image)
