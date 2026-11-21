"""ACT's view of the Ember project catalogue and its existing model exporter."""

import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from contextlib import contextmanager
from pathlib import Path
from uuid import uuid4

import bpy
from bpy.props import EnumProperty, StringProperty


PROJECT = Path(__file__).resolve().parents[2]
LIBRARY = PROJECT / 'content' / 'characters' / 'act'
SCENE_ID = 'ember_character_id'
_PENDING = set()
_NATIVE_ROWS = None
_NATIVE_REQUEST = False
CLIP_SESSION = False


def record_for(character_id):
    try:
        if not re.fullmatch(r'[a-z0-9_]{1,64}', character_id):
            return None
        record = json.loads((LIBRARY / character_id / 'character.json').read_text(encoding='utf-8'))
        if record['id'] != character_id or record['version'] != 1 or record['rig'] not in ('vroid', 'native'):
            return None
        return record if isinstance(record['name'], str) and record['name'].strip() else None
    except (OSError, ValueError, TypeError, KeyError):
        return None


def source_path(character_id):
    record = record_for(character_id)
    if record and record.get('source'):
        return (PROJECT / record['source']).resolve()
    return LIBRARY / character_id / 'source' / 'character.blend'


def current_record(context):
    character_id = context.scene.get(SCENE_ID, '')
    record = record_for(character_id)
    if record and Path(bpy.data.filepath).resolve() == source_path(character_id).resolve():
        return record
    if bpy.data.filepath and LIBRARY.is_dir():
        opened = Path(bpy.data.filepath).resolve()
        for folder in LIBRARY.iterdir():
            record = record_for(folder.name)
            if record and record.get('source') and source_path(folder.name) == opened:
                return record
    return None


def create_character(context, name, base):
    from anime_character_toolkit.character_workspace import _open_base

    name = name.strip()
    if not name:
        raise ValueError('Введи имя персонажа.')
    character_id = uuid4().hex
    path = source_path(character_id)
    directory = path.parent.parent
    _open_base(context, base)
    context.scene[SCENE_ID] = character_id
    path.parent.mkdir(parents=True, exist_ok=False)
    try:
        (path.parent / '.gdignore').touch()
        if bpy.ops.wm.save_as_mainfile(filepath=str(path)) != {'FINISHED'}:
            raise RuntimeError('Blender не смог сохранить исходник.')
        record = {'version': 1, 'id': character_id, 'name': name, 'rig': 'vroid', 'base': base}
        pending = directory / 'character.pending'
        pending.write_text(json.dumps(record, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
        pending.replace(directory / 'character.json')
    except Exception:
        context.scene.pop(SCENE_ID, None)
        # Keep the editable file recoverable if Blender saved it before an I/O failure.
        if not path.is_file():
            shutil.rmtree(directory)
        raise
    return character_id


def open_character(character_id):
    from blender_exchange import open_act_source

    global CLIP_SESSION
    record = record_for(character_id)
    path = source_path(character_id)
    if record is None:
        raise FileNotFoundError('Авторский файл персонажа не найден.')
    if path.is_file():
        open_act_source(path)
    elif record['rig'] == 'native':
        seed = path.with_name('opening.glb')
        if not seed.is_file():
            raise FileNotFoundError('Подготовь исходную модель через каталог Ember.')
        bpy.ops.wm.read_homefile(use_empty=True, load_ui=False)
        open_act_source(reset=False)
        if bpy.ops.import_scene.gltf(filepath=str(seed)) != {'FINISHED'}:
            raise RuntimeError('Blender не смог открыть игровую модель.')
        meshes = [obj for obj in bpy.context.scene.objects if obj.type == 'MESH']
        rigs = {obj.find_armature() for obj in meshes if obj.find_armature() is not None}
        if len(rigs) != 1:
            raise RuntimeError('В исходной модели должен быть один скелет с привязанными мешами.')
        bpy.context.scene[SCENE_ID] = character_id
        if bpy.ops.wm.save_as_mainfile(filepath=str(path)) != {'FINISHED'}:
            raise RuntimeError('Blender не смог сохранить модель в библиотеке.')
        seed.unlink(missing_ok=True)
    else:
        raise FileNotFoundError('Авторский файл персонажа не найден.')
    CLIP_SESSION = False


def godot_executable():
    configured = os.environ.get('EMBER_GODOT_EXECUTABLE')
    if configured and Path(configured).is_file():
        return Path(configured)
    features = (PROJECT / 'project.godot').read_text(encoding='utf-8')
    version = '4.8' if '"4.8", "Forward Plus"' in features else '4.7'
    executables = sorted((PROJECT / 'tools' / 'godot').glob(f'Godot_v{version}*_console.exe'))
    if not executables:
        raise FileNotFoundError('Не найден Godot для публикации в Ember.')
    return executables[-1]


def open_native_actor(actor_id):
    with tempfile.TemporaryDirectory(prefix='ember-native-seed-') as directory:
        work = Path(directory)
        result = work / 'source.json'
        process = subprocess.run([
            str(godot_executable()), '--headless', '--path', str(PROJECT), '--log-file', str(work / 'godot.log'),
            '--script', 'res://addons/ember_animation/publish_act_character.gd', '--', '--native-source', actor_id, str(result),
        ], env=dict(os.environ, APPDATA=str(work), XDG_DATA_HOME=str(work)),
            creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if not result.is_file():
            raise RuntimeError('Godot не смог подготовить модель из общей библиотеки.')
        data = json.loads(result.read_text(encoding='utf-8'))
        if process.returncode != 0:
            raise RuntimeError('Не удалось подготовить модель с игровым скелетом: ' + data['error'])
        open_character(data['id'])


@contextmanager
def _omit_unused_authoring_shapes(context, rig):
    changed = []
    try:
        descendants = set(rig.children_recursive)
        for obj in context.visible_objects:
            if obj.type != 'MESH' or obj.data.shape_keys is None:
                continue
            if obj not in descendants and obj.find_armature() != rig:
                continue
            for key in obj.data.shape_keys.key_blocks:
                if key.name.startswith(('B_', 'F_', 'C_', 'S_')) and not key.mute and abs(key.value) < 0.000001:
                    key.mute = True
                    changed.append(key)
        yield
    finally:
        for key in changed:
            key.mute = False


def _export_parts(context, parts, candidate):
    meshes = []
    for label, name in parts.items():
        mesh = context.scene.objects.get(name)
        if mesh is None or mesh.type != 'MESH' or mesh.find_armature() is None:
            raise ValueError(f'В Blender отсутствует меш «{name}» для детали «{label}».')
        meshes.append((label, mesh))
    rigs = {mesh.find_armature() for _, mesh in meshes}
    if len(rigs) != 1:
        raise ValueError('Детали внешности должны использовать один скелет.')
    rig = rigs.pop()
    selected = list(context.selected_objects)
    active = context.view_layer.objects.active
    previous = [(mesh, mesh.get('ember_appearance_part')) for _, mesh in meshes]
    try:
        bpy.ops.object.select_all(action='DESELECT')
        rig.select_set(True)
        context.view_layer.objects.active = rig
        for label, mesh in meshes:
            if not mesh.visible_get() or mesh.hide_render:
                raise ValueError(f'Открой видимость детали «{mesh.name}» перед публикацией.')
            mesh['ember_appearance_part'] = label
            mesh.select_set(True)
        return bpy.ops.export_scene.gltf(filepath=str(candidate), export_format='GLB', use_selection=True,
                                         use_active_scene=True, export_skins=True, export_morph=True,
                                         export_extras=True, export_animations=False)
    finally:
        for mesh, label in previous:
            if label is None and 'ember_appearance_part' in mesh:
                del mesh['ember_appearance_part']
            elif label is not None:
                mesh['ember_appearance_part'] = label
        bpy.ops.object.select_all(action='DESELECT')
        for obj in selected:
            obj.select_set(True)
        context.view_layer.objects.active = active


def begin_publish(context, work, *, save_source=True):
    from anime_character_toolkit.character_workspace import EDITOR_ROOT, _joint_body
    from act_model_materials import gltf_materials
    from blender_exchange import act_hair_for_export

    if CLIP_SESSION:
        raise ValueError('Для правки модели открой персонажа из библиотеки Ember в отдельном окне.')
    record = current_record(context)
    if record is None:
        raise ValueError('Открой персонажа из библиотеки Ember.')
    if context.mode != 'OBJECT':
        raise ValueError('Для публикации переключись в режим объекта.')
    parts = record.get('appearance_parts', {})
    native = record['rig'] == 'native'
    body = _joint_body(context) if not native and not parts else None
    rig = body.find_armature() if body is not None else None
    if parts:
        sample = context.scene.objects.get(next(iter(parts.values())))
        rig = sample.find_armature() if sample is not None else None
    if rig is None and not native:
        raise ValueError('В авторском файле отсутствует скелет персонажа.')
    godot = godot_executable()
    if not native and not parts and bpy.ops.act.character_joint_correctives() != {'FINISHED'}:
        raise RuntimeError('Не удалось подготовить суставы.')
    if save_source and bpy.ops.wm.save_mainfile() != {'FINISHED'}:
        raise RuntimeError('Не удалось сохранить изменения в Blender.')
    with source_path(record['id']).open('rb') as source:
        source_hash = hashlib.file_digest(source, 'sha256').hexdigest()
    candidate = work / 'appearance.glb'
    if native:
        exported = bpy.ops.export_scene.gltf(filepath=str(candidate), export_format='GLB', use_active_scene=True,
                                              export_skins=True, export_morph=True, export_extras=True,
                                              export_animations=False, use_renderable=True)
    else:
        with (act_hair_for_export(context, rig, EDITOR_ROOT / 'scripts'), gltf_materials(context, rig),
              _omit_unused_authoring_shapes(context, rig)):
            exported = _export_parts(context, parts, candidate) if parts else bpy.ops.act.export_joint_glb(filepath=str(candidate))
    if exported != {'FINISHED'}:
        raise RuntimeError('Не удалось выгрузить модель из Blender.')
    result = work / 'result.json'
    worker_env = dict(os.environ, APPDATA=str(work), XDG_DATA_HOME=str(work))
    return subprocess.Popen([
        str(godot), '--headless', '--path', str(PROJECT), '--log-file', str(work / 'godot.log'),
        '--script', 'res://addons/ember_animation/publish_act_character.gd', '--',
        record['id'], str(candidate), source_hash, str(result),
    ], env=worker_env, creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0),
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def publish_error(work):
    result = work / 'result.json'
    if result.is_file():
        return json.loads(result.read_text(encoding='utf-8'))['error']
    return f'Godot завершился до проверки модели. Журнал: {work / "godot.log"}'


def _base_items():
    from anime_character_toolkit.character_workspace import BASES

    return [(key, label, '') for key, label, _ in BASES]


class ACT_OT_ember_create_character(bpy.types.Operator):
    bl_idname = 'act.ember_create_character'
    bl_label = 'Создать персонажа для Ember'

    character_name: StringProperty(name='Имя персонажа')
    base: EnumProperty(name='Основа VRoid', items=lambda _self, _context: _base_items())

    def invoke(self, context, _event):
        from anime_character_toolkit.character_workspace import editor_body

        if editor_body(context) is not None:
            try:
                subprocess.Popen([bpy.app.binary_path, '--python', str(Path(__file__).with_name('blender_exchange.py')),
                                  '--', 'act-library-create'])
            except OSError as error:
                self.report({'ERROR'}, str(error))
                return {'CANCELLED'}
            return {'FINISHED'}
        return context.window_manager.invoke_props_dialog(self)

    def execute(self, context):
        try:
            create_character(context, self.character_name, self.base)
        except (OSError, RuntimeError, ValueError) as error:
            self.report({'ERROR'}, str(error))
            return {'CANCELLED'}
        self.report({'INFO'}, 'Черновик сохранён в библиотеке Ember.')
        return {'FINISHED'}


class ACT_OT_ember_open_character(bpy.types.Operator):
    bl_idname = 'act.ember_open_character'
    bl_label = 'Открыть персонажа из Ember'

    character_id: StringProperty()
    native_actor: StringProperty()

    def invoke(self, context, _event):
        if self.native_actor:
            return self.execute(context)
        if bpy.data.is_dirty:
            return context.window_manager.invoke_confirm(self, _event, message='Открыть другого персонажа? Несохранённые изменения будут потеряны.')
        return self.execute(context)

    def execute(self, _context):
        try:
            if self.native_actor:
                subprocess.Popen([bpy.app.binary_path, '--python', str(Path(__file__).with_name('blender_exchange.py')),
                                  '--', 'act-library-native', self.native_actor])
            else:
                open_character(self.character_id)
        except (OSError, RuntimeError, ValueError) as error:
            self.report({'ERROR'}, str(error))
            return {'CANCELLED'}
        return {'FINISHED'}


class ACT_OT_ember_publish_character(bpy.types.Operator):
    bl_idname = 'act.ember_publish_character'
    bl_label = 'Опубликовать в Ember'

    def execute(self, context):
        record = current_record(context)
        if record is None or record['id'] in _PENDING:
            return {'CANCELLED'}
        character_id = record['id']
        work = Path(tempfile.mkdtemp(prefix='ember-act-'))
        try:
            process = begin_publish(context, work)
        except (OSError, RuntimeError, ValueError) as error:
            shutil.rmtree(work, ignore_errors=True)
            self.report({'ERROR'}, str(error))
            return {'CANCELLED'}
        _PENDING.add(character_id)

        def finish():
            if process.poll() is None:
                return 0.3
            _PENDING.discard(character_id)
            error = publish_error(work)
            if not error:
                shutil.rmtree(work, ignore_errors=True)
            text = error or f'Внешность «{record["name"]}» обновлена в Ember.'
            for window in bpy.context.window_manager.windows:
                for area in window.screen.areas:
                    if area.type == 'VIEW_3D':
                        area.tag_redraw()
            bpy.context.window_manager.popup_menu(lambda menu, _context: menu.layout.label(text=text),
                                                 title='Ember', icon='ERROR' if error else 'CHECKMARK')
            return None

        bpy.app.timers.register(finish, first_interval=0.3, persistent=True)
        self.report({'INFO'}, 'Godot проверяет опубликованную модель…')
        return {'FINISHED'}


class ACT_OT_ember_refresh_roster(bpy.types.Operator):
    bl_idname = 'act.ember_refresh_roster'
    bl_label = 'Обновить список существ Ember'

    def execute(self, _context):
        global _NATIVE_REQUEST
        if _NATIVE_REQUEST:
            return {'CANCELLED'}
        work = Path(tempfile.mkdtemp(prefix='ember-roster-'))
        output = work / 'catalog.json'
        try:
            godot = godot_executable()
            process = subprocess.Popen([
                str(godot), '--headless', '--path', str(PROJECT), '--log-file', str(work / 'godot.log'),
                '--script', 'res://addons/ember_animation/publish_act_character.gd', '--', '--catalog', str(output),
            ], env=dict(os.environ, APPDATA=str(work), XDG_DATA_HOME=str(work)),
                creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        except OSError as error:
            shutil.rmtree(work, ignore_errors=True)
            self.report({'ERROR'}, str(error))
            return {'CANCELLED'}
        _NATIVE_REQUEST = True

        def finish():
            global _NATIVE_REQUEST, _NATIVE_ROWS
            if process.poll() is None:
                return 0.3
            _NATIVE_REQUEST = False
            try:
                data = json.loads(output.read_text(encoding='utf-8'))
                _NATIVE_ROWS = [row for row in data if not row.get('act_id')]
                shutil.rmtree(work, ignore_errors=True)
            except (OSError, ValueError, TypeError, KeyError):
                _NATIVE_ROWS = []
                print(f'Не удалось прочитать каталог Ember: {work / "godot.log"}')
            for window in bpy.context.window_manager.windows:
                for area in window.screen.areas:
                    if area.type == 'VIEW_3D':
                        area.tag_redraw()
            return None

        bpy.app.timers.register(finish, first_interval=0.3, persistent=True)
        return {'FINISHED'}


class ACT_PT_ember_characters(bpy.types.Panel):
    bl_label = 'Персонажи Ember'
    bl_space_type = 'VIEW_3D'
    bl_region_type = 'UI'
    bl_category = 'ACT'
    bl_parent_id = 'ACT_PT_character_create'

    def draw(self, context):
        layout = self.layout
        record = current_record(context)
        if record and not CLIP_SESSION:
            folder = LIBRARY / record['id']
            card = PROJECT / 'content' / 'characters' / 'civilians' / (record['id'] + '.tres')
            published = record.get('kind') == 'hero' or (
                (folder / 'appearance.scn').is_file() and (record['rig'] == 'native' or card.is_file()))
            layout.label(text=record['name'] + (' · в игре' if published else ' · черновик'))
            layout.operator('wm.save_mainfile', text='Сохранить персонажа', icon='FILE_TICK')
            publish = layout.row()
            publish.enabled = record['id'] not in _PENDING
            publish.operator(ACT_OT_ember_publish_character.bl_idname,
                             text='Проверяется…' if not publish.enabled else 'Опубликовать в Ember', icon='EXPORT')
        layout.operator(ACT_OT_ember_create_character.bl_idname, icon='ADD')
        if LIBRARY.is_dir():
            entries = [record_for(folder.name) for folder in LIBRARY.iterdir() if folder.is_dir()]
            for entry in sorted(filter(None, entries), key=lambda item: item['name'].casefold()):
                if record is None or entry['id'] != record['id']:
                    layout.operator(ACT_OT_ember_open_character.bl_idname, text=entry['name'],
                                    icon='FILE_FOLDER').character_id = entry['id']
        header, native = layout.panel('ember_game_roster', default_closed=True)
        header.label(text='Существа в Godot')
        if native:
            action = native.row()
            action.enabled = not _NATIVE_REQUEST
            action.operator(ACT_OT_ember_refresh_roster.bl_idname,
                            text='Обновляется…' if _NATIVE_REQUEST else 'Загрузить список из Ember', icon='FILE_REFRESH')
            for entry in _NATIVE_ROWS or ():
                if entry.get('native_id'):
                    native.operator(ACT_OT_ember_open_character.bl_idname, text=entry['name'],
                                    icon='FILE_FOLDER').native_actor = entry['id']
                else:
                    native.label(text=entry['name'])


CLASSES = (ACT_OT_ember_create_character, ACT_OT_ember_open_character,
           ACT_OT_ember_publish_character, ACT_OT_ember_refresh_roster, ACT_PT_ember_characters)


def register():
    if not hasattr(bpy.types, ACT_PT_ember_characters.__name__):
        for cls in CLASSES:
            bpy.utils.register_class(cls)


def unregister():
    if hasattr(bpy.types, ACT_PT_ember_characters.__name__):
        for cls in reversed(CLASSES):
            bpy.utils.unregister_class(cls)
