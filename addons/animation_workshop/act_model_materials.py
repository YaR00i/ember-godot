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


def _linked_node(socket):
    return socket.links[0].from_node if socket.is_linked else None


def _cloth_detail(material, images, names, detail_uvs):
    """Flatten a printed colour or a trim gradient into its opaque cloth surface."""
    nodes = material.node_tree.nodes
    out = next((n for n in nodes if n.type == 'OUTPUT_MATERIAL' and n.is_active_output), None)
    shader = _linked_node(out.inputs['Surface']) if out else None
    if not shader or shader.type != 'BSDF_PRINCIPLED' or any(s.is_linked for s in shader.inputs if s.name != 'Base Color'):
        return None
    if shader.inputs['Alpha'].default_value != 1:
        return None
    color = _linked_node(shader.inputs['Base Color'])
    if not color:
        return None
    if color.type == 'MIX_RGB' and color.blend_type == 'MIX' and not color.inputs[1].is_linked:
        mask, ink = color.inputs[0].links, color.inputs[2].links
        if not mask or not ink or ink[0].from_node.type != 'TEX_IMAGE' or mask[0].from_node != ink[0].from_node:
            return None
        if mask[0].from_socket.name != 'Alpha' or ink[0].from_socket.name != 'Color':
            return None
        texture = ink[0].from_node
        uv = _linked_node(texture.inputs['Vector'])
        if not uv or uv.type != 'UVMAP' or not texture.image:
            return None
        size = tuple(texture.image.size)
        source = _pixels(texture.image, size)
        rgb = source[..., :3]
        if not texture.image.is_float and texture.image.colorspace_settings.name == 'sRGB':
            rgb = np.where(rgb <= .04045, rgb / 12.92, ((rgb + .055) / 1.055) ** 2.4)
        alpha = source[..., 3:4]
        base = np.array(color.inputs[1].default_value[:3], dtype=np.float32)
        linear = base * (1 - alpha) + rgb * alpha
        extension = texture.extension
    elif color.type == 'VALTORGB':
        axis = color.inputs['Fac'].links
        if not axis or axis[0].from_node.type != 'SEPXYZ' or axis[0].from_socket.name != 'X':
            return None
        uv = _linked_node(axis[0].from_node.inputs[0])
        if not uv or uv.type != 'UVMAP':
            return None
        size = (512, 1)
        linear = np.array([color.color_ramp.evaluate(i / 511)[:3] for i in range(512)], dtype=np.float32)
        extension = 'EXTEND'
    else:
        return None
    if not uv.uv_map:
        return None
    rgba = np.ones((size[1], size[0], 4), dtype=np.float32)
    linear = linear.clip(0, 1)
    rgba[..., :3] = np.where(linear <= .0031308, 12.92 * linear, 1.055 * linear ** (1 / 2.4) - .055)
    image = bpy.data.images.new(material.name + ' · Colour', *size, alpha=False)
    images.append(image)
    image.pixels.foreach_set(rgba.ravel())
    image.pack()
    export = material.copy()
    tree = export.node_tree
    tex = tree.nodes.new('ShaderNodeTexImage')
    tex.image, tex.extension = image, extension
    tree.links.new(tex.outputs['Color'], tree.nodes[shader.name].inputs['Base Color'])
    names[material] = material.name
    detail_uvs[material] = uv.uv_map
    return export


def _woven_color(material, images, weave_names):
    """Bake a UV-tiled, ramp-coloured weave into a glTF base-colour tile."""
    nodes = material.node_tree.nodes
    shader = next((n for n in nodes if n.type == 'BSDF_PRINCIPLED'), None)
    ramp = _linked_node(shader.inputs['Base Color']) if shader else None
    if not ramp or ramp.type != 'VALTORGB':
        return None
    tile = _linked_node(ramp.inputs['Fac'])
    if not tile or tile.type != 'TEX_IMAGE' or not tile.image:
        return None
    scale = _linked_node(tile.inputs['Vector'])
    if not scale or scale.type != 'VECT_MATH' or scale.operation != 'MULTIPLY' or scale.inputs[1].is_linked:
        return None
    uv = scale.inputs[0].links
    if not uv or uv[0].from_node.type != 'TEX_COORD' or uv[0].from_socket.name != 'UV':
        return None
    size = tuple(tile.image.size)
    if not all(size):
        raise RuntimeError("Недоступна текстура ткани: " + tile.image.name)
    pixels = _pixels(tile.image, size)
    values = pixels[..., :3] @ np.array([.2126, .7152, .0722], dtype=np.float32)
    samples = np.array([ramp.color_ramp.evaluate(i / 1023) for i in range(1024)], dtype=np.float32)
    colors = samples[np.rint(values.clip(0, 1) * 1023).astype(np.int32)]
    # Byte image buffers store sRGB values. Ramp outputs are scene-linear.
    rgb = colors[..., :3].clip(0, 1)
    colors[..., :3] = np.where(rgb <= .0031308, rgb * 12.92, 1.055 * rgb ** (1 / 2.4) - .055)
    image = bpy.data.images.new(material.name + ' · Colour', *size, alpha=True)
    images.append(image)
    image.pixels.foreach_set(colors.ravel())
    image.pack()

    export = material.copy()
    tree = export.node_tree
    texture = tree.nodes[tile.name]
    texture.image = image
    mapping = tree.nodes.new('ShaderNodeMapping')
    mapping.inputs['Scale'].default_value = scale.inputs[1].default_value
    tree.links.new(tree.nodes[uv[0].from_node.name].outputs['UV'], mapping.inputs['Vector'])
    tree.links.new(mapping.outputs['Vector'], texture.inputs['Vector'])
    surface = tree.nodes[shader.name]
    tree.links.new(texture.outputs['Color'], surface.inputs['Base Color'])
    output = next(n for n in tree.nodes if n.type == 'OUTPUT_MATERIAL' and n.is_active_output)
    tree.links.new(surface.outputs['BSDF'], output.inputs['Surface'])
    weave_names[material] = material.name
    return export


def _export_material(material, images, weave_names, detail_uvs):
    if material is None or material.node_tree is None:
        return None
    detail = _cloth_detail(material, images, weave_names, detail_uvs)
    if detail is not None:
        return detail
    weave = _woven_color(material, images, weave_names)
    if weave is not None:
        return weave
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
    weave_names = {}
    slots = []
    images = []
    detail_uvs = {}
    mesh_copies = []
    try:
        descendants = set(rig.children_recursive)
        for obj in context.visible_objects:
            if obj.type != 'MESH' or obj.hide_render or (obj not in descendants and obj.find_armature() != rig):
                continue
            used = {face.material_index for face in obj.data.polygons}
            uv_by_slot = {}
            for index in used:
                if index >= len(obj.material_slots):
                    continue
                slot = obj.material_slots[index]
                material = slot.material
                if material not in replacements:
                    replacements[material] = _export_material(material, images, weave_names, detail_uvs)
                if material in detail_uvs:
                    uv_by_slot[index] = detail_uvs[material]
            if uv_by_slot:
                original = obj.data
                copy = original.copy()
                mesh_copies.append((obj, original, copy))
                obj.data = copy
                primary = next((uv for uv in copy.uv_layers if uv.active_render), None)
                for face in copy.polygons:
                    if face.material_index not in uv_by_slot:
                        continue
                    source = copy.uv_layers.get(uv_by_slot[face.material_index])
                    if source and primary and source != primary:
                        for loop in face.loop_indices:
                            primary.uv[loop].vector = source.uv[loop].vector
            for index in used:
                if index >= len(obj.material_slots):
                    continue
                slot = obj.material_slots[index]
                material = slot.material
                if replacements[material] is not None:
                    slots.append((slot, slot.link, material))
                    slot.link = 'OBJECT'
                    slot.material = replacements[material]
        # Godot keys clothing overrides by the original material slot name.
        for original, label in weave_names.items():
            original.name = "Ember · временный источник ткани"
            replacements[original].name = label
        yield
    finally:
        for slot, link, material in reversed(slots):
            slot.material = material
            slot.link = link
        for obj, original, copy in reversed(mesh_copies):
            obj.data = original
            bpy.data.meshes.remove(copy)
        for material in replacements.values():
            if material is not None:
                bpy.data.materials.remove(material)
        for original, label in weave_names.items():
            original.name = label
        for image in images:
            bpy.data.images.remove(image)
