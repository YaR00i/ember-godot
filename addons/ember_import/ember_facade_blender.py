"""Build and export editable facade templates with Blender's built-in glTF exporter."""
import bpy
import math
import json
import sys
from pathlib import Path
from mathutils import Quaternion, Vector


def make_mesh(name, vertices, faces, collection, material=None, edges=()):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, edges, faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    if material is not None:
        obj.data.materials.append(material)
    return obj


def make_collection(name):
    collection = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(collection)
    return collection


def make_material(name, color, roughness, metallic=0.0):
    material = bpy.data.materials.new(name)
    material.diffuse_color = color
    material.use_nodes = True
    shader = material.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = color
    shader.inputs["Alpha"].default_value = color[3]
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic
    return material


def box(name, center, size, collection, material=None):
    x, y, z = center
    w, d, h = (value * 0.5 for value in size)
    vertices = [(x + a*w, y + b*d, z + c*h) for a, b, c in
                [(-1,-1,-1),(1,-1,-1),(1,1,-1),(-1,1,-1),
                 (-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)]]
    faces = [(3,2,1,0),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7),(4,5,6,7)]
    return make_mesh(name, vertices, faces, collection, material)


def outline(width, height, shape):
    if shape == "round":
        return [(width * 0.5 * math.cos(i * math.tau / 40),
                 height * 0.5 * (1 + math.sin(i * math.tau / 40))) for i in range(40)]
    return [(-width/2, 0), (width/2, 0), (width/2, height), (-width/2, height)]


def window_model(points, width, height, depth, collection):
    timber = make_material("Дерево", (0.25, 0.12, 0.061, 1), 0.59)
    glass = make_material("Стекло", (0.40, 0.66, 0.71, 0.47), 0.14)
    n = len(points)
    center = height * 0.5
    margin = min(0.08, min(width, height) * 0.12)
    vertices = []
    for y, offset in [(-depth * 0.34, margin), (-depth * 0.34, -margin),
                      (depth * 0.34, margin), (depth * 0.34, -margin)]:
        for x, z in points:
            vertices.append((x * (1 + offset * 2 / width), y,
                             center + (z - center) * (1 + offset * 2 / height)))
    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces.extend([(i, j, n+j, n+i), (i+2*n, i+3*n, j+3*n, j+2*n),
                      (i, i+2*n, j+2*n, j), (i+n, j+n, j+3*n, i+3*n)])
    make_mesh("Frame", vertices, faces, collection, timber)
    # The visible pane sits in a window whose collision will be built from Cutout.
    make_mesh("Glass", [(x * (1 - margin / width), 0, center + (z - center) * (1 - margin / height))
                       for x, z in points], [tuple(range(n))], collection, glass)
    box("Mullion", (0, -depth * 0.06, center), (margin * 0.63, 0.055, height - margin), collection, timber)


def door_model(width, height, collection):
    wood = make_material("Полотно", (0.30, 0.139, 0.065, 1), 0.58)
    raised = make_material("Филёнки", (0.215, 0.089, 0.036, 1), 0.62)
    metal = make_material("Латунь", (0.64, 0.40, 0.115, 1), 0.34, 0.7)
    box("Leaf", (0, 0, height/2), (width - 0.018, 0.067, height - 0.018), collection, wood)
    for index in range(2):
        z = height * (0.28 + index * 0.45)
        box(f"Panel{index}", (0, -0.039, z), (width * 0.71, 0.02, height * 0.33), collection, raised)
    for name, y in [("Outside", -0.068), ("Inside", 0.068)]:
        box("Handle" + name, (-width * 0.31, y, height * 0.48), (0.13, 0.065, 0.037), collection, metal)


def fence_model(width, height, depth, model, guides):
    wood = make_material("Дерево ограды", (0.24, 0.13, 0.072, 1), 0.72)
    for x in (-width/2 + 0.06, width/2 - 0.06):
        box("Post", (x, 0, height/2), (0.12, depth, height), model, wood)
    for z in (height * 0.30, height * 0.72):
        box("Rail", (0, 0.01, z), (width, depth * 0.45, 0.085), model, wood)
    count = max(3, round(width / 0.24))
    for i in range(1, count):
        x = width * (i / count - 0.5)
        box("Picket", (x, -depth * 0.17, height/2), (0.061, depth * 0.36, height * 0.87), model, wood)
    for name, x in [("SpanStart", -width/2), ("SpanEnd", width/2)]:
        marker = bpy.data.objects.new(name, None)
        marker.empty_display_type = "PLAIN_AXES"
        marker.empty_display_size = 0.14
        marker.show_in_front = True
        marker.show_name = True
        marker.location.x = x
        guides.objects.link(marker)


def display_beam(name, a, b, z, height, depth, collection, material):
    x, y = b[0] - a[0], b[1] - a[1]
    part = box(name, (0, 0, 0), (math.hypot(x, y), depth, height), collection, material)
    part.location = ((a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5, z)
    part.rotation_euler.z = math.atan2(y, x)


def display_plinth(width, height, face, stations, bay, collection, timber):
    left, right = (-width*0.5, face), (width*0.5, face)
    outline = [left, *stations, right] if bay else [left, right]
    for a, b in zip(outline, outline[1:]):
        display_beam("Цоколь", a, b, height*0.082, 0.16, 0.08, collection, timber)


def display_wall_model(width, height, depth, bay, collection):
    plaster = make_material("Тёплая штукатурка", (0.61, 0.48, 0.30, 1), 0.84)
    oak = make_material("Морёный дуб", (0.125, 0.063, 0.027, 1), 0.76)
    boards = make_material("Доски витрины", (0.34, 0.172, 0.071, 1), 0.81)
    shadow = make_material("Задник витрины", (0.085, 0.043, 0.027, 1), 0.89)
    face = -depth * 0.5
    box("Стена и задняя опора", (0, depth*0.055, height/2), (width, depth*0.89, height), collection, plaster)
    box("Деревянный задник", (0, face + depth*0.085, height*0.57),
        (width*0.81, 0.055, height*0.64), collection, shadow)
    outward = min(0.42, width*0.11) if bay else 0
    stations = [(-width*0.405, face), (-width*0.24, face-outward),
                (width*0.24, face-outward), (width*0.405, face)]
    for a, b in zip(stations, stations[1:]):
        panel_bottom = height*0.082 + 0.07
        panel_top = height*0.495
        display_beam("Деревянный филёнчатый низ", a, b, (panel_top+panel_bottom)*0.5,
                     panel_top-panel_bottom, 0.095, collection, boards)
        display_beam("Нижняя полка", a, b, height*0.50, 0.080, 0.24, collection, oak)
        display_beam("Верхняя полка", a, b, height*0.68, 0.055, 0.18, collection, boards)
        display_beam("Карниз витрины", a, b, height*0.875, 0.14, 0.23, collection, oak)
        display_beam("Накладка филёнки", a, b, height*0.345, 0.044, 0.12, collection, oak)
    for x, y in stations:
        box("Стойка витрины", (x, y, height*0.55), (0.095, 0.16, height*0.69), collection, oak)
    display_plinth(width, height, face, stations, bay, collection, oak)


def wall_guides(width, height, depth, guides):
    x = width * 0.5
    for name, at in [("SpanStart", (-x, 0, 0)), ("SpanEnd", (x, 0, 0)),
                     ("WallTop", (0, 0, height)), ("WallFace", (0, -depth/2, 0))]:
        marker = bpy.data.objects.new(name, None)
        marker.empty_display_size = 0.14
        marker.show_name = True
        marker.show_in_front = True
        marker.location = at
        guides.objects.link(marker)


def wall_model(width, height, depth, shape, model, guides):
    wall_guides(width, height, depth, guides)
    if shape in {"display", "bay_display"}:
        display_wall_model(width, height, depth, shape == "bay_display", model)
        return
    plaster = make_material("Известковая стена", (0.58, 0.46, 0.31, 1), 0.83)
    timber = make_material("Дубовые тяги", (0.14, 0.068, 0.033, 1), 0.68)
    x = width * 0.5
    cutout = []
    if shape == "arch":
        half = width * 0.24
        spring = height * 0.51
        rise = height * 0.27
        cutout = [(-half, 0)]
        cutout.extend((half * math.cos(math.pi * (1 - i/18)),
                       spring + rise * math.sin(math.pi * (1 - i/18))) for i in range(19))
        cutout.append((half, 0))
    face = [(-x, 0), *cutout, (x, 0), (x, height), (-x, height)]
    count = len(face)
    vertices = [(px, y, z) for y in (-depth/2, depth/2) for px, z in face]
    faces = [tuple(range(count)), tuple(reversed(range(count, 2*count)))]
    for i in range(count):
        j = (i + 1) % count
        faces.append((i, i+count, j+count, j))
    make_mesh("WallSkin", vertices, faces, model, plaster)
    for y in (-depth/2 - 0.019, depth/2 + 0.019):
        box("TopBeam", (0, y, height - 0.12), (width, 0.07, 0.17), model, timber)
        for sign in (-1, 1):
            box("SideBeam", (sign*(x - 0.075), y, height/2), (0.15, 0.07, height), model, timber)
            if shape == "arch":
                span = x - abs(cutout[0][0])
                mid = (x + abs(cutout[0][0])) * 0.5
            else:
                span = width * 0.5
                mid = x * 0.5
            box("SillBeam", (mid * sign, y, height * 0.19), (span, 0.07, 0.12), model, timber)
    if cutout:
        cut = make_mesh("Cutout", [(px, 0, z) for px, z in cutout], [], guides,
                        edges=[(i, (i+1) % len(cutout)) for i in range(len(cutout))])
        cut.show_in_front = True
        cut.show_name = True


def ridge_model(width, height, depth, model, guides):
    clay = make_material("Обожжённая глина", (0.32, 0.10, 0.044, 1), 0.69)
    highlight = make_material("Светлая кромка", (0.48, 0.19, 0.083, 1), 0.65)
    box("Подошва", (0, 0, 0.0), (width, depth, 0.046), model, clay)
    outline = [(-width*0.39, 0.017), (-width*0.29, height*0.56),
               (-width*0.15, height*0.66), (0, height), (width*0.15, height*0.66),
               (width*0.29, height*0.56), (width*0.39, 0.017)]
    half = depth * 0.17
    count = len(outline)
    vertices = [(x, y, z) for y in (-half, half) for x, z in outline]
    faces = [tuple(reversed(range(count))), tuple(range(count, 2*count))]
    for i in range(count):
        j = (i + 1) % count
        faces.append((j, j + count, i + count, i))
    make_mesh("Фигурный гребень", vertices, faces, model, clay)
    for y in (-depth*0.36, depth*0.36):
        box("Кромка", (0, y, 0.025), (width, depth*0.16, 0.014), model, highlight)
    for name, x in [("SpanStart", -width*0.5), ("SpanEnd", width*0.5)]:
        marker = bpy.data.objects.new(name, None)
        marker.empty_display_size = 0.07
        marker.show_in_front = True
        marker.show_name = True
        marker.location.x = x
        guides.objects.link(marker)
    for sign in (-1, 1):
        plane = box("Скат · ориентир", (0, sign*depth*0.65, -0.058),
                    (width*1.2, depth*1.6, 0.01), guides)
        plane.rotation_euler.x = sign * math.radians(-35)
        plane.display_type = 'WIRE'
        plane.hide_select = True


def eave_model(width, height, depth, model, guides):
    timber = make_material("Обожжённый дуб", (0.18, 0.08, 0.034, 1), 0.72)
    trim = make_material("Медная кромка", (0.42, 0.17, 0.07, 1), 0.46, 0.48)
    box("Карниз", (0, -depth*0.17, -height*0.47), (width, depth*0.52, height), model, timber)
    box("Капельник", (0, -depth*0.37, -height*0.10), (width, depth*0.18, height*0.20), model, trim)
    for sign in (-1, 1):
        box("Зубец", (sign*width*0.21, -depth*0.33, -height*0.78),
            (width*0.25, depth*0.32, height*0.57), model, timber)
    for name, x in [("SpanStart", -width*0.5), ("SpanEnd", width*0.5)]:
        marker = bpy.data.objects.new(name, None)
        marker.empty_display_size = 0.07
        marker.show_in_front = True
        marker.show_name = True
        marker.location.x = x
        guides.objects.link(marker)
    support = box("Свес · ориентир", (0, depth*0.75, 0), (width*1.25, depth*1.5, 0.014), guides)
    support.rotation_euler.x = math.radians(35)
    support.display_type = 'WIRE'
    support.hide_select = True


def create(blend, slot, width, height, depth, shape):
    if blend.exists():
        return
    bpy.ops.wm.read_factory_settings(use_empty=True)
    model = make_collection("Model")
    guides = make_collection("Guide")
    if slot == "lot_fence":
        fence_model(width, height, depth, model, guides)
    elif slot == "wall":
        wall_model(width, height, depth, shape, model, guides)
    elif slot == "roof_ridge":
        ridge_model(width, height, depth, model, guides)
    elif slot == "roof_eave":
        eave_model(width, height, depth, model, guides)
    else:
        points = outline(width, height, shape)
        cut = make_mesh("Cutout", [(x, 0, z) for x, z in points], [], guides,
                        edges=[(i, (i + 1) % len(points)) for i in range(len(points))])
        cut.show_in_front = True
        cut.show_name = True
        for side in [-1, 1]:
            wall = box("Wall sample", (side * (width/2 + 0.18), 0, height/2),
                       (0.36, depth, height + 0.25), guides)
            wall.display_type = 'WIRE'
            wall.hide_select = True
        origin = bpy.data.objects.new("Mount", None)
        origin.empty_display_type = "PLAIN_AXES"
        origin.empty_display_size = 0.16
        origin.hide_select = True
        guides.objects.link(origin)
    if slot == "door":
        door_model(width, height, model)
        hinge = bpy.data.objects.new("Hinge", None)
        hinge.empty_display_type = 'ARROWS'
        hinge.empty_display_size = 0.20
        hinge.show_in_front = True
        hinge.show_name = True
        hinge.location = (width/2 - 0.009, 0.034, 0)
        guides.objects.link(hinge)
    elif slot == "window":
        window_model(points, width, height, depth, model)
    text = bpy.data.texts.new("Как подготовить ассет")
    text.write("Model — видимые меши. Guide — опоры и подсказки, скрытые в игре.\n")
    if slot == "lot_fence":
        text.write("SpanStart и SpanEnd — начало и конец одной секции на уровне земли.\n"
                   "Они направлены вдоль X. Godot повторяет одну секцию по линии ограды.\n")
    elif slot == "wall":
        text.write("SpanStart и SpanEnd — края секции. WallTop — верх, WallFace — лицевая плоскость.\n"
                   "Опциональный Cutout задаёт открытый проход от пола. Форму меша вокруг проёма правь в Model.\n"
                   "У деревянной витрины полки и задник — часть секции стены, лицевая сторона по минус Y.\n")
    elif slot == "roof_ridge":
        text.write("SpanStart и SpanEnd задают шаг секции вдоль конька (ось X).\n"
                   "Нулевая высота — линия конька. В Model оставь только декоративную деталь.\n")
    elif slot == "roof_eave":
        text.write("SpanStart и SpanEnd задают шаг карниза вдоль X. Наружная сторона — минус Y.\n"
                   "Нулевая высота — верх края кровли. На углах секции подрезаются по длине.\n")
    else:
        text.write("Cutout — один замкнутый контур в плоскости XZ. Можно править в Edit Mode.\n"
                   "У двери всё в Model движется с петлёй Hinge. Прямоугольный проём начинается от пола.\n")
    text.write("Сохрани .blend. В Godot проверь результат и нажми «Опубликовать».\n")
    bpy.context.scene.unit_settings.system = 'METRIC'
    first = next(iter(model.objects))
    first.select_set(True)
    bpy.context.view_layer.objects.active = first
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == 'VIEW_3D':
                view = area.spaces.active.region_3d
                view.view_perspective = "ORTHO"
                view.view_rotation = Quaternion((1, 0, 0), math.pi/2)
                view.view_location = (0, 0, height/2)
                view.view_distance = max(width, height) * 2.45
    blend.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(blend))


def cutout_vertices():
    cut = bpy.data.objects.get("Cutout")
    if cut is None or cut.type != 'MESH':
        raise ValueError("В Guide нужен контур Cutout.")
    links = [[] for _ in cut.data.vertices]
    for edge in cut.data.edges:
        a, b = edge.vertices
        links[a].append(b)
        links[b].append(a)
    if not 3 <= len(links) <= 96 or any(len(item) != 2 for item in links):
        raise ValueError("Cutout должен состоять из одного замкнутого контура из 3–96 точек.")
    order = [0]
    current = links[0][0]
    while current != 0 and len(order) < len(links):
        previous = order[-1]
        order.append(current)
        current = next(item for item in links[current] if item != previous)
    if current != 0 or len(order) != len(links):
        raise ValueError("В Cutout должен быть один связный контур.")
    points = [cut.matrix_world @ cut.data.vertices[i].co for i in order]
    if any(abs(point.y) > 0.002 for point in points):
        raise ValueError("Поставь Cutout в плоскость XZ, глубина Y = 0.")
    return [[point.x, point.z] for point in points]


def fence_profile(meshes):
    mounts = []
    for name in ("SpanStart", "SpanEnd"):
        node = bpy.data.objects.get(name)
        if node is None or node.type != 'EMPTY':
            raise ValueError("В Guide нужны точки SpanStart и SpanEnd.")
        at = node.matrix_world.translation
        mounts.append([at.x, at.z, -at.y])
    depsgraph = bpy.context.evaluated_depsgraph_get()
    bounds = []
    for obj in meshes:
        evaluated = obj.evaluated_get(depsgraph)
        for corner in evaluated.bound_box:
            at = evaluated.matrix_world @ Vector(corner)
            bounds.append((at.x, at.z, -at.y))
    return {"mounts": mounts, "minimum": list(map(min, zip(*bounds))),
            "maximum": list(map(max, zip(*bounds)))}


def wall_profile(meshes):
    profile = fence_profile(meshes)
    top = bpy.data.objects.get("WallTop")
    face = bpy.data.objects.get("WallFace")
    if top is None or face is None or top.type != 'EMPTY' or face.type != 'EMPTY':
        raise ValueError("В Guide нужны точки WallTop и WallFace.")
    profile["height"] = top.matrix_world.translation.z
    profile["half_depth"] = -face.matrix_world.translation.y
    if bpy.data.objects.get("Cutout") is not None:
        profile["outline"] = cutout_vertices()
    return profile


def merge_section_meshes(meshes, name):
    # Export one mesh for repeatable sections. The edited blend stays intact.
    depsgraph = bpy.context.evaluated_depsgraph_get()
    pieces = []
    for original in meshes:
        evaluated = original.evaluated_get(depsgraph)
        mesh = bpy.data.meshes.new_from_object(evaluated, preserve_all_data_layers=True,
                                               depsgraph=depsgraph)
        mesh.transform(evaluated.matrix_world)
        if evaluated.matrix_world.to_3x3().determinant() < 0:
            mesh.flip_normals()
        obj = bpy.data.objects.new("FenceExport", mesh)
        bpy.context.scene.collection.objects.link(obj)
        pieces.append(obj)
    bpy.ops.object.select_all(action='DESELECT')
    for obj in pieces:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = pieces[0]
    if len(pieces) > 1:
        bpy.ops.object.join()
    bpy.context.view_layer.objects.active.name = name


def export(folder, kind):
    model = bpy.data.collections.get("Model")
    if model is None:
        raise ValueError("Нужна коллекция Model с видимыми мешами.")
    bpy.ops.object.select_all(action='DESELECT')
    meshes = [obj for obj in model.all_objects if obj.type == 'MESH']
    if not meshes:
        raise ValueError("В Model нет меша.")
    for obj in meshes:
        if not obj.visible_get():
            raise ValueError("Сделай все меши в Model видимыми.")
        obj.select_set(True)
    names = {"lot_fence": "EmberFenceSection", "roof_ridge": "EmberRidgeSection", "roof_eave": "EmberEaveSection"}
    if kind in names:
        profile = fence_profile(meshes)
        merge_section_meshes(meshes, names[kind])
    elif kind == "wall":
        profile = wall_profile(meshes)
    else:
        profile = {"outline": cutout_vertices()}
    if kind == "door":
        hinge = bpy.data.objects.get("Hinge")
        if hinge is None or hinge.type != 'EMPTY':
            raise ValueError("В Guide нужна точка петли Hinge.")
        at = hinge.matrix_world.translation
        profile["hinge"] = [at.x, at.z, -at.y]
    result = bpy.ops.export_scene.gltf(filepath=str(folder / "source.glb"), export_format="GLB",
                                       use_selection=True, export_animations=False)
    if 'FINISHED' not in result:
        raise ValueError("Blender не экспортировал GLB.")
    (folder / "profile.json").write_text(json.dumps(profile), encoding="utf-8")


def create_part(blend, source):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if 'FINISHED' not in bpy.ops.import_scene.gltf(filepath=str(source)):
        raise ValueError("Не удалось открыть исходный меш Godot.")
    scene = bpy.context.scene
    objects = [obj for obj in scene.objects if obj.type == 'MESH']
    if not objects:
        raise ValueError("Меш Godot не содержит геометрии.")
    model = bpy.data.collections.new("Model")
    scene.collection.children.link(model)
    for obj in objects:
        world = obj.matrix_world.copy()
        obj.parent = None
        obj.matrix_world = world
        for collection in list(obj.users_collection):
            collection.objects.unlink(obj)
        model.objects.link(obj)
    for obj in list(scene.objects):
        if obj.type != 'MESH':
            bpy.data.objects.remove(obj, do_unlink=True)
    bpy.ops.object.select_all(action='SELECT')
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=str(blend))


def export_part(folder):
    model = bpy.data.collections.get("Model")
    if model is None:
        raise ValueError("Нужна коллекция Model с мешами детали.")
    meshes = [obj for obj in model.all_objects if obj.type == 'MESH' and obj.visible_get()]
    if not meshes:
        raise ValueError("В Model нет видимых мешей.")
    merge_section_meshes(meshes, "Detail")
    result = bpy.ops.export_scene.gltf(filepath=str(folder / "source.glb"), export_format="GLB",
                                       use_selection=True, export_animations=False)
    if 'FINISHED' not in result:
        raise ValueError("Blender не экспортировал меш детали.")


def main():
    op, path, slot, *args = sys.argv[sys.argv.index("--") + 1:]
    path = Path(path)
    if op == "create":
        width, height, depth = map(float, args[:3])
        create(path, slot, width, height, depth, args[3])
    elif op == "export":
        export(path, slot)
    elif op == "create_part":
        create_part(path, Path(slot))
    elif op == "export_part":
        export_part(path)
    else:
        raise ValueError("Неизвестная команда.")


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        destination = Path(sys.argv[sys.argv.index("--") + 2])
        folder = destination if destination.is_dir() else destination.parent
        (folder / "error.txt").write_text(str(error), encoding="utf-8")
        raise