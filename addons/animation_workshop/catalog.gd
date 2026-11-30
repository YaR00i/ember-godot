@tool
extends Control
## One authoring surface. Libraries and assignment metadata are the only saved state.
const Profile=preload("profile.gd")
const Action=preload("action.gd")
const Preview=preload("preview.gd")
const SequencePreview = preload("sequence_preview.gd")
const PreviewSurface = preload("preview_surface.gd")
const Exchange=preload("exchange.gd")
const Import=preload("character_import.gd")
const Package=preload("package.gd")
const ItemImport=preload("item_import.gd")
signal game_requested(library:AnimationLibrary)
signal timeline_requested(motion:AnimationPlayer)
signal workshop_requested
var undo_history:EditorUndoRedoManager
var library:AnimationLibrary
var baseline:AnimationLibrary
var history:=UndoRedo.new()
var picked:=""
var preview_light:DirectionalLight3D
var stage:Preview
var sequence: SequencePreview
var preview_surface: PreviewSurface
var transition_mode: CheckBox
var _preview_pin: CheckBox
var _preview_ik: CheckBox
var _floor_height: SpinBox
var _floor_pitch: SpinBox
var _floor_roll: SpinBox
var camera:Camera3D
var _preview_center := Vector3.ZERO
var libraries:OptionButton
var clips:ItemList
var clip_filter:LineEdit
var caption:Label
var feedback:Label
var status:Label
var title_edit:LineEdit
var role:OptionButton
var slot:OptionButton
var weapon:OptionButton
var support_grip:OptionButton
var support_contact:OptionButton
var grip:OptionButton
var holster:OptionButton
var required_hands:Dictionary={}
var _socket_preview:MeshInstance3D
var _preview_binding:Dictionary={}
var next_stance:OptionButton
var base_assignment:OptionButton
var context:OptionButton
var stance:OptionButton
var fade_in:SpinBox
var fade_out:SpinBox
var priority:SpinBox
var masks:Dictionary={}
var contexts:Dictionary={}
var markers:Dictionary={}
var dirty:=false
var form_dirty:=false
var ui_scale:=1.0
var _content:VBoxContainer
var _body:Control
var _workspace_header:HBoxContainer
var _camera_commands:HFlowContainer
var _viewport_box:SubViewportContainer
var _columns:HSplitContainer
var _work_split:HSplitContainer
var _compact_tabs:TabContainer
var _clip_panel:ScrollContainer
var _preview_panel:VBoxContainer
var _library_commands:HFlowContainer
var _clip_commands:VBoxContainer
var _character_import_button:Button
var _profile_preview_controls:Array[Control]=[]
var _assignment_panel:VBoxContainer
var _form_status:Label
var _apply_button:Button
var _discard_fields_button:Button
var _save_button:Button
var _reload_library_button:Button
var _undo_button:Button
var _redo_button:Button
var _mutation_buttons:Array[Button]=[]
var _layout_queued:=false
var _compact:=false
var _navigation:ConfirmationDialog
var _continuation:Callable
var _form_only_navigation:=false
var library_file:=""
var _selection_origin:=""
var _prepared_source:Dictionary={}
var viewport:SubViewport
var file_dialog:FileDialog
var pending_file_action:=""
var paths:=PackedStringArray()
var yaw:=0.0
var distance:=3.8
var initializing:=false
var blender_executable:="C:/Program Files (x86)/Steam/steamapps/common/Blender/blender.exe"

func _notification(what:int)->void:
 if what!=NOTIFICATION_PREDELETE:return
 # The editor can detach and reparent a main-screen dock during layout restore.
 _release_prepared_source()
 if is_instance_valid(history):history.clear_history();history.free()

func label(parent:Node,text:String)->Label:
 var control:=Label.new();control.text=text
 if not parent is HFlowContainer and not parent is HBoxContainer:control.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 parent.add_child(control);return control
func button(parent:Node,text:String,call:Callable)->Button:
 var control:=Button.new();control.text=text;control.tooltip_text=text;control.clip_text=true;control.pressed.connect(call);parent.add_child(control)
 var text_width:=control.get_theme_font("font").get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,control.get_theme_font_size("font_size")).x
 control.custom_minimum_size.x=minf(260*ui_scale,text_width+24*ui_scale) if parent is HFlowContainer or parent is HBoxContainer else 100*ui_scale
 return control
func option(parent:Node,values:Array)->OptionButton:
 var control:=OptionButton.new();control.clip_text=true;control.custom_minimum_size.x=100;control.size_flags_horizontal=SIZE_EXPAND_FILL;parent.add_child(control)
 for value in values:control.add_item(value)
 return control
func spin(parent:Node,value:float,maximum:float,step:float=.05)->SpinBox:
 var control:=SpinBox.new();control.min_value=0;control.max_value=maximum;control.step=step;control.value=value;parent.add_child(control);return control
func row(parent:Node)->HBoxContainer:
 var box:=HBoxContainer.new();parent.add_child(box);return box
func flow(parent:Node)->HFlowContainer:
 var box:=HFlowContainer.new();parent.add_child(box);return box
func mutation_button(parent:Node,text:String,callback:Callable)->Button:
 var control:=button(parent,text,callback);_mutation_buttons.append(control);return control
func check(parent:Node,text:String)->CheckBox:
 var control:=CheckBox.new();control.text=text;parent.add_child(control);return control
func _ready():
 var tools_config:=ConfigFile.new()
 if tools_config.load(Profile.USER_DIR.path_join("tools.cfg"))==OK:blender_executable=tools_config.get_value("blender","executable",blender_executable)
 name="Animations";size_flags_horizontal=SIZE_EXPAND_FILL;size_flags_vertical=SIZE_EXPAND_FILL
 _content=VBoxContainer.new();add_child(_content);_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 _content.add_theme_constant_override("separation",10)
 var header:=row(_content);_workspace_header=header;label(header,"АНИМАЦИИ").add_theme_font_size_override("font_size",18)
 label(header,"Библиотека анимаций")
 libraries=option(header,[]);libraries.size_flags_horizontal=SIZE_EXPAND_FILL;libraries.item_selected.connect(_choose_library)
 _character_import_button=button(header,"Персонаж из редактора…",func():_file("character"))
 var commands:=flow(_content);_library_commands=commands
 _save_button=button(commands,"Сохранить библиотеку",save_library);_save_button.tooltip_text="Проверить и применить поля назначения, затем сохранить личную библиотеку на диск."
 _reload_library_button=button(commands,"Вернуть сохранённое…",reload_library)
 _undo_button=button(commands,"Отменить правку",undo_changes);_redo_button=button(commands,"Повторить правку",redo_changes)
 button(commands,"Проверить в игре",_preview_game)
 button(commands,"Перенести библиотеку…",func():_file("package"))
 button(commands,"Открыть пакет…",func():_file("open_package"))
 caption=label(_content,"");caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 _body=Control.new();_body.size_flags_vertical=SIZE_EXPAND_FILL;_content.add_child(_body)
 _columns=HSplitContainer.new();_body.add_child(_columns);_columns.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 _compact_tabs=TabContainer.new();_body.add_child(_compact_tabs);_compact_tabs.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);_compact_tabs.hide()
 _clip_panel=ScrollContainer.new();_clip_panel.name="Движения";_clip_panel.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;_columns.add_child(_clip_panel)
 var left:=VBoxContainer.new();left.size_flags_horizontal=SIZE_EXPAND_FILL;left.size_flags_vertical=SIZE_EXPAND_FILL;_clip_panel.add_child(left)
 _work_split=HSplitContainer.new();_work_split.size_flags_horizontal=SIZE_EXPAND_FILL;_columns.add_child(_work_split)
 label(left,"Движения библиотеки")
 clip_filter=LineEdit.new()
 clip_filter.placeholder_text="Фильтр клипов"
 clip_filter.clear_button_enabled=true
 clip_filter.text_changed.connect(func(_value:String):_refresh_clip_list())
 left.add_child(clip_filter)
 clips=ItemList.new();clips.size_flags_vertical=SIZE_EXPAND_FILL;clips.custom_minimum_size.y=180;left.add_child(clips);clips.item_selected.connect(_pick)
 _clip_commands=VBoxContainer.new();left.add_child(_clip_commands);left=_clip_commands
 mutation_button(left,"Новый клип…",func():_new_dialog(null))
 mutation_button(left,"Добавить GLB…",func():_file("add"))
 mutation_button(left,"Заменить выбранный GLB…",func():_file("replace"))
 button(left,"Путь к Blender…",func():_file("blender_path"))
 button(left,"Редактировать в Blender",open_blender)
 mutation_button(left,"Вернуть из Blender",return_blender)
 var center:=VBoxContainer.new();_preview_panel=center;center.name="Просмотр";center.size_flags_horizontal=SIZE_EXPAND_FILL;_work_split.add_child(center)
 var box:=SubViewportContainer.new();_viewport_box=box;box.stretch=true;box.custom_minimum_size=Vector2(240,180)*ui_scale;box.size_flags_vertical=SIZE_EXPAND_FILL;box.size_flags_horizontal=SIZE_EXPAND_FILL;center.add_child(box)
 viewport=SubViewport.new();viewport.size=Vector2i(800,650);viewport.own_world_3d=true;viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS;box.add_child(viewport)
 var world:=Node3D.new();viewport.add_child(world)
 var env:=WorldEnvironment.new();var environment:=Environment.new();environment.background_mode=Environment.BG_COLOR;environment.background_color=Color("252b3a");environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;environment.ambient_light_color=Color.WHITE;environment.ambient_light_energy=.35;environment.tonemap_mode=Environment.TONE_MAPPER_FILMIC;env.environment=environment;world.add_child(env)
 var light:=DirectionalLight3D.new();light.rotation_degrees=Vector3(-35,-35,0);light.light_energy=.65;world.add_child(light);preview_light=light
 preview_surface=PreviewSurface.new();world.add_child(preview_surface)
 stage=Preview.new();world.add_child(stage)
 camera=Camera3D.new();camera.current=true;camera.fov=35;world.add_child(camera);_camera()
 var cameras:=flow(center);_camera_commands=cameras
 for spec in [["Спереди",0.0],["Сбоку",PI/2],["Сзади",PI]]:button(cameras,spec[0],func():yaw=spec[1];_camera())
 button(cameras,"Ближе",func():distance=maxf(1.5,distance-.5);_camera());button(cameras,"Дальше",func():distance+=.5;_camera())
 transition_mode=check(cameras,"Переходы")
 sequence=SequencePreview.new();center.add_child(sequence);sequence.hide()
 transition_mode.toggled.connect(_show_transitions)
 sequence.add_requested.connect(_queue_selected_clip)
 sequence.replace_requested.connect(_queue_selected_clip.bind(true))
 clips.item_activated.connect(_activate_clip)
 sequence.play_requested.connect(_play_sequence)
 sequence.stop_requested.connect(_stop_sequence)
 var terrain_tools:=flow(sequence)
 _preview_pin=check(terrain_tools,"Закрепить")
 _preview_pin.tooltip_text="Компенсировать горизонтальное перемещение корня только для просмотра."
 _preview_ik=check(terrain_tools,"Опора на пол")
 _preview_ik.tooltip_text="Подстраивать высоту стоп к плоскости в предпросмотре."
 _floor_height=_floor_control(terrain_tools,"Пол, м",1.0,0.01)
 _floor_pitch=_floor_control(terrain_tools,"Наклон вперёд, °",30.0,1.0)
 _floor_roll=_floor_control(terrain_tools,"Наклон вбок, °",30.0,1.0)
 _preview_pin.toggled.connect(func(_value:bool):_update_preview_surface())
 _preview_ik.toggled.connect(func(_value:bool):_update_preview_surface())
 button(terrain_tools,"Ровный пол",func():_floor_height.value=0;_floor_pitch.value=0;_floor_roll.value=0)
 var base:=flow(center);_profile_preview_controls.append(base);label(base,"Основа")
 context=option(base,[]);context.item_selected.connect(func(index):_playback_stage().set_context(context.get_item_metadata(index)))
 label(base,"Стойка");stance=option(base,[]);stance.item_selected.connect(func(index):_feedback(_playback_stage().assignments.set_stance(stance.get_item_metadata(index))))
 var transport:=flow(center);_profile_preview_controls.append(transport);button(transport,"Воспроизвести назначение",play_selected);button(transport,"Прервать воспроизведение",func():_playback_stage().assignments.cancel())
 status=label(center,"");status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;status.visible=false
 var diagnostic_toggle:=check(center,"Показать диагностику");_profile_preview_controls.append(diagnostic_toggle);diagnostic_toggle.toggled.connect(func(on):status.visible=on)
 _assignment_panel=VBoxContainer.new();_assignment_panel.name="Назначение";_work_split.add_child(_assignment_panel)
 label(_assignment_panel,"Назначение выбранного движения")
 _form_status=label(_assignment_panel,"");_form_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 var scroll:=ScrollContainer.new();scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;scroll.size_flags_vertical=SIZE_EXPAND_FILL;_assignment_panel.add_child(scroll)
 var fields:=VBoxContainer.new();fields.size_flags_horizontal=SIZE_EXPAND_FILL;scroll.add_child(fields)
 label(fields,"Название движения")
 title_edit=LineEdit.new();fields.add_child(title_edit)
 label(fields,"Роль движения")
 role=option(fields,["Действие","Стойка"])
 label(fields,"Назначение действия")
 slot=option(fields,["Жест","Достать предмет","Убрать предмет","Каст","Удар","Защита","Действие всем телом"])
 for index in slot.item_count:slot.set_item_metadata(index,["gesture","equip","unequip","cast","strike","guard","full_body"][index])
 label(fields,"Части тела · можно объединять")
 for key in Profile.GROUP_TITLES:masks[key]=check(fields,Profile.GROUP_TITLES[key])
 label(fields,"Предмет · необязательно");weapon=option(fields,[])
 mutation_button(fields,"Импортировать предмет GLB…",func():_file("item"))
 label(fields,"Сохранённый хват");grip=option(fields,[])
 mutation_button(fields,"Настроить точку хвата…",func():_socket_dialog("grips"))
 label(fields,"Вторая рука");support_contact=option(fields,[])
 label(fields,"Ладонь второй руки");support_grip=option(fields,[])
 label(fields,"Крепление убранного предмета");holster=option(fields,[])
 mutation_button(fields,"Настроить крепление на теле…",func():_socket_dialog("holsters"))
 mutation_button(fields,"Подогнать предмет и ношение…",_item_dialog)
 label(fields,"Занимаемые руки · сверх маски костей")
 for side in ["left_arm","right_arm"]:required_hands[side]=check(fields,"Левая" if side=="left_arm" else "Правая")
 label(fields,"После действия → стойка");next_stance=option(fields,[])
 label(fields,"Допустимые основы")
 for key in ["stand","walk","swim","fall","seat","mount"]:contexts[key]=check(fields,{"stand":"Стоя","walk":"Ходьба","swim":"Плавание","fall":"В воздухе","seat":"Сидя","mount":"Верхом"}[key])
 label(fields,"Переходы, секунды")
 var fades:=row(fields);label(fades,"Вход");fade_in=spin(fades,.15,10);label(fades,"Выход");fade_out=spin(fades,.2,10)
 var priorities:=row(fields);label(priorities,"Приоритет");priority=spin(priorities,10,100,1)
 label(fields,"События клипа, секунды")
 for key in ["grip","release","impact","support_on","support_off"]:
  var event_row:=row(fields);markers[key]=[check(event_row,{"grip":"Взять","release":"Отпустить","impact":"Воздействие","support_on":"Касание второй рукой","support_off":"Отпустить второй рукой"}[key]),spin(event_row,0,60)]

 mutation_button(fields,"Крепление по маркеру «Взять»",func():
  var result:=Import.fit_holster(library,picked,stage.skeleton)
  if not result.error.is_empty():_feedback(result.error);return
  _commit(result.library,"Согласовать крепление с клипом");_feedback("Крепление предмета совпадает с ладонью на маркере. Проверь доставание и уборку."))
 mutation_button(fields,"Сделать основным действием в игре",func():
  var next:=library.duplicate(true) as AnimationLibrary;var profile:=Profile.read(next);profile["primary_action"]=picked;next.set_meta(Profile.META,profile);_commit(next,"Назначить основное действие"))
 mutation_button(fields,"Жест после успешного подбора",func():
  if form_dirty and not apply_fields():return
  var clip:=library.get_animation(picked);var data:=Action.settings(clip)
  if data.get("role")!="action" or not data.get("weapon","").is_empty() or clip.has_marker(&"impact") or clip.has_marker(&"grip") or clip.has_marker(&"release"):_feedback("Выбери жест без предмета и игровых маркеров.");return
  var next:=library.duplicate(true) as AnimationLibrary;var profile:=Profile.read(next);profile.pickup_action=picked;next.set_meta(Profile.META,profile);_commit(next,"Назначить жест подбора"))
 label(fields,"Назначить копию клипа основой")
 base_assignment=option(fields,["Стоя","Ходьба","Плавание","Воздух","Сидя","Верхом"])
 mutation_button(fields,"Использовать как основу",func():
  var key:String=["stand","walk","swim","fall","seat","mount"][base_assignment.selected]
  var next:=library.duplicate(true) as AnimationLibrary;var clip:=library.get_animation(picked).duplicate() as Animation
  clip.loop_mode=Animation.LOOP_LINEAR
  for meta in [Action.META,&"ember_action"]:
   if clip.has_meta(meta):clip.remove_meta(meta)
  var id:="base_"+key;next.add_animation(id,clip);var profile:=Profile.read(next);profile.contexts[key]=id;next.set_meta(Profile.META,profile);_commit(next,"Назначить основу движения"))
 label(fields,"Сидение и езда: просмотр и данные.\nИгровой контекст подключает проект.").autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 label(fields,"Опоры защищены: всё тело — стоя.\nВ движении используются свободные части тела.").autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 var form_actions:=flow(_assignment_panel)
 _apply_button=button(form_actions,"Применить назначение",apply_fields)
 _discard_fields_button=button(form_actions,"Сбросить поля",discard_fields)
 feedback=label(_content,"");feedback.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 file_dialog=FileDialog.new();file_dialog.access=FileDialog.ACCESS_FILESYSTEM;file_dialog.file_selected.connect(_file_selected);file_dialog.dir_selected.connect(_file_selected);add_child(file_dialog)
 title_edit.text_changed.connect(_form_changed)
 for control in [role,slot,weapon,grip,support_contact,support_grip,holster,next_stance]:control.item_selected.connect(_form_changed)
 for control in masks.values()+contexts.values()+required_hands.values():control.toggled.connect(_form_changed)
 for control in [fade_in,fade_out,priority]:
  control.value_changed.connect(_form_changed);control.get_line_edit().text_changed.connect(_form_changed)
 for pair in markers.values():
  pair[0].toggled.connect(_form_changed);pair[1].value_changed.connect(_form_changed);pair[1].get_line_edit().text_changed.connect(_form_changed)
 history.version_changed.connect(_update_state)
 _body.resized.connect(_queue_layout)
 resized.connect(_queue_layout)
 _update_state();_queue_layout()
 if is_visible_in_tree():refresh_libraries()

func has_unsaved_changes()->bool:return dirty or form_dirty
func unsaved_status()->String:
 if not has_unsaved_changes():return ""
 return "Анимации · "+str(Profile.read(library).get("title","библиотека"))+" · несохранённые правки"
func _form_changed(_value:Variant=null):
 if initializing or library==null:return
 form_dirty=true;_update_state()
func discard_fields():
 _fields();_feedback("Поля возвращены к назначению в библиотеке. Остальные правки библиотеки сохранены в черновике.")
func _update_state():
 if not is_instance_valid(_save_button):return
 _save_button.disabled=library==null or (not has_unsaved_changes() and not (library_file.is_empty() and not _selection_origin.is_empty()))
 _apply_button.disabled=not form_dirty
 _discard_fields_button.disabled=not form_dirty
 _form_status.text="Поля изменены · ещё не применены" if form_dirty else "Назначение в черновике библиотеки" if dirty else "Назначение сохранено"
 _undo_button.disabled=not form_dirty and not history.has_undo()
 _undo_button.tooltip_text="Сбросить неприменённые поля назначения." if form_dirty else "Отменить последнюю правку библиотеки."
 _redo_button.disabled=form_dirty or not history.has_redo()
 for control in _mutation_buttons:
  control.disabled=form_dirty or library==null
  control.tooltip_text="Сначала примените или сбросьте поля назначения." if form_dirty else control.text
 if library!=null:
  var profile:=Profile.read(library)
  var selected_source:=library_file.is_empty() and not _selection_origin.is_empty()
  caption.text="%s · %d движений · %s · %s"%[profile.get("title",""),library.get_animation_list().size(),"копия выбранного источника" if selected_source else "личная библиотека","есть неприменённые поля" if form_dirty else "не сохранено" if dirty else "без правок" if selected_source else "сохранено"]
  _reload_library_button.text="Вернуть источник…" if selected_source else "Вернуть сохранённое…"
  _reload_library_button.tooltip_text="Отбросить правки копии и вернуть снимок выбранного AnimationPlayer." if selected_source else "Перечитать сохранённую библиотеку с диска."
  libraries.tooltip_text=str(profile.get("title",""))+"\n"+(_selection_origin if library_file.is_empty() else library_file)
func undo_changes():
 if form_dirty:discard_fields()
 else:history.undo()
 _update_state()
func redo_changes():
 if not form_dirty:history.redo()
 _update_state()
func _preview_game():
 if form_dirty and not apply_fields():return
 if library!=null:game_requested.emit(library)
func _queue_layout():
 if _layout_queued:return
 _layout_queued=true;_update_layout.call_deferred()
func _update_layout():
 _layout_queued=false
 if not is_instance_valid(_columns) or size.x<=0:return
 # The host editor can allocate a workspace beyond the visible window edge.
 # This inner VBox is owned by our Control, not by the native dock container.
 var available:=maxf(0,minf(size.x,get_viewport_rect().end.x-global_position.x))
 var padding:=_workspace_padding()*ui_scale
 _content.position=Vector2.ONE*padding
 _content.size=Vector2(maxf(0,available-padding*2.0),maxf(0,minf(size.y,get_viewport_rect().end.y-global_position.y)-padding*2.0))
 var compact:=available-padding*2.0<_compact_threshold()*ui_scale
 if compact!=_compact:
  var tab:=_compact_tabs.current_tab
  for panel in [_clip_panel,_preview_panel,_assignment_panel]:
   var host:Node=_compact_tabs if compact else _columns if panel==_clip_panel else _work_split
   panel.reparent(host,false)
   if not compact:panel.show()
  if not compact:
   _columns.move_child(_clip_panel,0);_work_split.move_child(_preview_panel,0)
  _compact=compact
  if compact:_compact_tabs.current_tab=clampi(tab,0,2)
 _columns.visible=not compact;_compact_tabs.visible=compact
 _clip_panel.custom_minimum_size.x=0 if compact else 220*ui_scale
 _assignment_panel.custom_minimum_size.x=0 if compact else 310*ui_scale
 _apply_transition_layout()
func _workspace_padding() -> float:
 return 0.0
func _compact_threshold() -> float:
 return 1100.0
func _restore_choices():
 var index:=paths.find(library_file)
 if index>=0:libraries.select(index)
 for i in clips.item_count:
  if str(clips.get_item_metadata(i))==picked:clips.select(i);break
func _request_navigation(continuation:Callable,form_only:=false):
 if not (form_dirty if form_only else has_unsaved_changes()):continuation.call();return
 _restore_choices()
 if is_instance_valid(_navigation) and _navigation.visible:return
 _continuation=continuation;_form_only_navigation=form_only
 if not is_instance_valid(_navigation):
  _navigation=ConfirmationDialog.new();_navigation.name="AnimationUnsavedNavigation";_navigation.dialog_hide_on_ok=false;add_child(_navigation)
  _navigation.get_label().autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
  _navigation.add_button("Отбросить и перейти",false,"discard")
  _navigation.confirmed.connect(_save_and_continue)
  _navigation.custom_action.connect(func(action):
   if action=="discard":_discard_and_continue())
  _navigation.canceled.connect(_cancel_navigation)
 _navigation.title="Несохранённое назначение" if form_only else "Несохранённая библиотека"
 _navigation.dialog_text="Поля назначения изменены. Что сделать перед переходом?" if form_only else "В библиотеке есть несохранённые правки. Что сделать перед переходом?"
 _navigation.ok_button_text="Применить и перейти" if form_only else "Сохранить и перейти"
 _navigation.cancel_button_text="Остаться"
 _navigation.popup_centered_clamped(Vector2i(600,180),.9)
func _save_and_continue():
 var saved:=apply_fields() if _form_only_navigation else save_library()
 if saved:_continue_navigation()
 elif is_instance_valid(_navigation):_navigation.dialog_text="Не удалось сохранить правку. "+feedback.text+" Правки остаются открытыми."
func _discard_and_continue():
 if _form_only_navigation:discard_fields()
 else:_restore_baseline()
 _continue_navigation()
func _continue_navigation():
 var next:=_continuation;_continuation=Callable();_navigation.hide()
 if next.is_valid():next.call()
func _cancel_navigation():
 _release_prepared_source();_continuation=Callable();_navigation.hide();_restore_choices()
func _restore_baseline():
 history.clear_history();_set_library(baseline.duplicate(true));dirty=false;_update_state()
func _shortcut_input(event:InputEvent):
 if not is_visible_in_tree() or not event is InputEventKey or not event.pressed or event.echo or not event.is_command_or_control_pressed():return
 for child in get_children():
  if child is Window and child.visible:return
 var focus:=get_viewport().gui_get_focus_owner()
 if event.keycode!=KEY_S and (focus is LineEdit or focus is TextEdit):return
 if event.keycode==KEY_S:save_library()
 elif event.keycode==KEY_Z:
  if event.shift_pressed:redo_changes()
  else:undo_changes()
 elif event.keycode==KEY_Y:redo_changes()
 else:return
 get_viewport().set_input_as_handled()

func _camera():
 if not is_instance_valid(camera):return
 var height:=1.6
 if is_instance_valid(stage) and is_instance_valid(stage.avatar):height=stage.avatar.get_meta("character_height",1.6)
 _preview_center=preview_focus(_playback_stage())
 camera.position=_preview_center+Vector3(sin(yaw)*distance,height*.58,cos(yaw)*distance)
 camera.look_at(_preview_center+Vector3(0,height*.48,0))
func preview_focus(playback:Preview)->Vector3:
 if not is_instance_valid(playback) or not is_instance_valid(playback.motion) or is_instance_valid(_socket_preview):return Vector3.ZERO
 var motion_id:=playback.motion.assigned_animation
 if not playback.motion.has_animation(motion_id):return Vector3.ZERO
 var clip:=playback.motion.get_animation(motion_id)
 if transition_mode.button_pressed:
  return _horizontal_root(playback)+preview_surface.actor_offset(playback.avatar)
 return _horizontal_root(playback) if clip.get_meta(&"preview_follow_hips",false) else Vector3.ZERO

func _horizontal_root(playback:Preview)->Vector3:
 var skeleton:=playback.skeleton
 if not is_instance_valid(skeleton):return Vector3.ZERO
 var hip:=skeleton.find_bone(Profile.ROLES.hips)
 if hip<0:return Vector3.ZERO
 var offset:=skeleton.global_basis*(skeleton.get_bone_global_pose(hip).origin-skeleton.get_bone_global_rest(hip).origin)
 return Vector3(offset.x,0,offset.z)

func _floor_control(parent:Control,caption_text:String,bound:float,step:float)->SpinBox:
 label(parent,caption_text)
 var field:=spin(parent,0.0,bound,step)
 field.min_value=-bound
 field.value_changed.connect(func(_value:float):_update_preview_surface())
 return field

func _show_transitions(enabled:bool)->void:
 sequence.visible=enabled
 if not enabled:
  _stop_sequence()
  preview_surface.clear()
 _apply_transition_layout(true)
 _update_preview_surface()
 _camera()

func _apply_transition_layout(restore:=false)->void:
 if not is_instance_valid(transition_mode) or not is_instance_valid(_assignment_panel):return
 var open:=transition_mode.button_pressed
 if open or restore:
  for control in _profile_preview_controls:control.visible=not open
 if open:status.hide()
 if _compact:
  var index:=_compact_tabs.get_tab_idx_from_control(_assignment_panel)
  if index>=0:_compact_tabs.set_tab_hidden(index,open)
 elif open or restore:
  _assignment_panel.visible=not open

func _update_preview_surface()->void:
 if not is_instance_valid(_floor_roll):return
 preview_surface.pinned=_preview_pin.button_pressed
 preview_surface.align_feet=_preview_ik.button_pressed
 preview_surface.configure(transition_mode.button_pressed,_floor_pitch.value,_floor_roll.value,_floor_height.value)

func _feedback(message:String):feedback.text=message if not message.is_empty() else "Готово."
func has_source()->bool:return library!=null
func refresh_libraries():
 paths.clear();libraries.clear()
 for entry in Profile.library_entries():
  paths.append(entry.path)
  libraries.add_item(entry.title)
 if has_source():
  if library_file not in paths:
   paths.append(library_file);libraries.add_item(Profile.read(library).get("title",library_file.get_file())+(" · выбранный источник" if library_file.is_empty() else ""))
  _restore_choices();return
 if not paths.is_empty():_choose_library(0)
 else:_feedback("Открой переносимый пакет базовых движений, затем выбери свой экспорт персонажа.")
func _choose_library(index:int):
 if index<0 or index>=paths.size():return
 var path:=paths[index]
 if has_source() and path==library_file:_restore_choices();return
 _request_navigation(_load_library.bind(path))
func _load_library(path:String):
 var source:=Package.import_library(path) if path.ends_with(".json") else ResourceLoader.load(path,"AnimationLibrary",ResourceLoader.CACHE_MODE_IGNORE) as AnimationLibrary
 if source==null:_feedback("Не удалось открыть библиотеку. Текущая библиотека остаётся открытой.");_restore_choices();return
 library_file=path;_selection_origin="";baseline=Profile.migrate(source).library;history.clear_history();_set_library(baseline.duplicate(true));dirty=false;refresh_libraries();_update_state()
func open_library_resource(source:AnimationLibrary,origin:String,clip:="")->bool:
 if source==null:_feedback("Выбранная библиотека больше недоступна.");return false
 if is_instance_valid(_navigation) and _navigation.visible:_feedback("Сначала заверши открытый переход библиотеки.");return false
 var candidate:=Profile.migrate(source).library as AnimationLibrary
 _release_prepared_source();_prepared_source=stage.prepare_source(candidate)
 var error:=str(_prepared_source.get("error",""))
 if not error.is_empty():_feedback(error);return false
 _request_navigation(_adopt_library_resource.bind(candidate,origin,clip))
 return true
func _release_prepared_source():
 var model=_prepared_source.get("avatar")
 if is_instance_valid(model):model.free()
 _prepared_source={}
func _adopt_library_resource(candidate:AnimationLibrary,origin:String,clip:String):
 # Validate/open before replacing the current document or clearing its history.
 var prepared:=_prepared_source;_prepared_source={}
 var error:=stage.open(candidate,prepared)
 if not error.is_empty():
  if library!=null:stage.open(library)
  _feedback(error);_restore_choices();return
 library_file="";_selection_origin=origin;baseline=candidate;history.clear_history()
 picked=clip if candidate.has_animation(clip) else ""
 _set_library(baseline.duplicate(true));dirty=false;refresh_libraries();_update_state()
func _set_library(value:AnimationLibrary):
 if is_instance_valid(sequence): sequence.stop_playback()
 library=value;var error:=stage.open(library);_feedback(error);dirty=true
 if not error.is_empty():return
 stage.assignments.diagnostic.connect(_feedback)
 _refresh();_camera();_update_state()
func _refresh_motion_contexts(preview: Preview):
 context.clear()
 for value in Profile.supported(preview.library):context.add_item({"stand":"Стоя","walk":"Ходьба","run":"Бег","swim":"Плавание","fall":"Воздух","seat":"Сидя","mount":"Верхом"}.get(value,value));context.set_item_metadata(context.item_count-1,value)
 for index in context.item_count:
  if context.get_item_metadata(index)==preview.context:context.select(index)

func _refresh():
 var profile:=Profile.read(library);caption.text="%s · %d движений · изменения сохраняются в личной копии"%[profile.title,library.get_animation_list().size()];caption.tooltip_text="Костей: %d"%stage.skeleton.get_bone_count()
 if picked.is_empty() or not library.has_animation(picked):
  picked=String(library.get_animation_list()[0]) if library.get_animation_list().size()>0 else ""
 _refresh_clip_list()
 _refresh_motion_contexts(_playback_stage())
 stance.clear();stance.add_item("Без стойки");stance.set_item_metadata(0,"")
 for id in library.get_animation_list():
  var data:=Action.settings(library.get_animation(id))
  if data.get("role")=="stance":stance.add_item(data.title);stance.set_item_metadata(stance.item_count-1,id)
 _fields()
func _clip_matches(title:String,id:String)->bool:
 var query:=clip_filter.text.strip_edges().to_lower().replace("_"," ")
 return query.is_empty() or title.to_lower().contains(query) or id.to_lower().replace("_"," ").contains(query)

func _refresh_clip_list()->void:
 clips.clear()
 if library==null:return
 var bases:Dictionary=Profile.read(library).contexts
 for id in library.get_animation_list():
  var title:=clip_title(library.get_animation(id),id)
  if not _clip_matches(title,String(id)):continue
  clips.add_item(title+("  · основа" if id in bases.values() else ""))
  clips.set_item_metadata(clips.item_count-1,String(id))
  if id==picked:clips.select(clips.item_count-1)

func _pick(index:int):
 if index<0 or index>=clips.item_count:return
 var next:String=clips.get_item_metadata(index)
 if next==picked:return
 _request_navigation(_select_clip.bind(next),true)
func _select_clip(id:String):
 picked=id;_fields();_restore_choices()
func _fill(option_control:OptionButton,values:Dictionary,selected:String):
 option_control.clear()
 for key in values:option_control.add_item(str(values[key]));option_control.set_item_metadata(option_control.item_count-1,key)
 for index in option_control.item_count:
  if str(option_control.get_item_metadata(index))==selected:option_control.select(index)
func clip_title(clip:Animation,id:StringName)->String:
 return Action.settings(clip).get("title",String(id) if clip.resource_name.is_empty() else clip.resource_name)
func _fields():
 if library==null or picked.is_empty():return
 initializing=true
 var clip:=library.get_animation(picked);var data:=Action.settings(clip);var profile:=Profile.read(library)
 title_edit.text=clip_title(clip,picked);role.select(1 if data.get("role")=="stance" else 0)
 slot.select(maxi(0,["gesture","equip","unequip","cast","strike","guard","full_body"].find(data.get("slot","gesture"))))
 var mask:PackedStringArray=data.get("bones",profile.rig.groups.left_arm)
 for key in masks:masks[key].button_pressed=key in data.get("groups",[]) if data.has("groups") else mask==profile.rig.groups[key]
 var item_values:={"":"Без предмета"}
 for key in profile.items:item_values[key]=profile.items[key].title
 _fill(weapon,item_values,data.get("weapon",""))
 _fill(support_contact,{"off":"По ключам клипа","secondary":"Второй хват","draw":"Тетива"},data.get("support_contact","off"))
 var grip_values:={}
 for key in profile.grips:grip_values[key]=profile.grips[key].title
 var palms:={"":"Автоматически"};palms.merge(grip_values)
 _fill(support_grip,palms,data.get("support_grip",""))
 _fill(grip,grip_values,data.get("grip","right"))
 var holster_values:={}
 for key in profile.holsters:holster_values[key]=profile.holsters[key].get("title",key)
 _fill(holster,holster_values,data.get("holster","back"))
 for side in required_hands:required_hands[side].button_pressed=side in data.get("hands",PackedStringArray())
 var next_values:={"":"Вернуться в текущую стойку","@base":"Вернуться в основу"}
 for id in library.get_animation_list():
  var meta:=Action.settings(library.get_animation(id))
  if meta.get("role")=="stance":next_values[String(id)]=meta.title
 _fill(next_stance,next_values,data.get("next_stance",""))
 for key in contexts:contexts[key].disabled=key not in Profile.supported(library);contexts[key].button_pressed=key in data.get("contexts",PackedStringArray(["stand","walk"])) and not contexts[key].disabled
 fade_in.value=data.get("fade_in",.15);fade_out.value=data.get("fade_out",.2);priority.value=data.get("priority",10)
 for key in markers:markers[key][0].button_pressed=clip.has_marker(key);markers[key][1].value=clip.get_marker_time(key) if clip.has_marker(key) else 0
 initializing=false;form_dirty=false;_update_state()
func _commit(next:AnimationLibrary,description:String):
 history.create_action(description);history.add_do_method(_set_library.bind(next));history.add_undo_method(_set_library.bind(library));history.commit_action()
func apply_fields()->bool:
 if library==null:_feedback("Сначала открой библиотеку движений.");return false
 for control in [fade_in,fade_out,priority]:control.apply()
 for pair in markers.values():pair[1].apply()
 if not form_dirty:return true
 var profile:=Profile.read(library);var bones:=PackedStringArray();var allowed:=PackedStringArray();var selected_groups:=PackedStringArray()
 for key in masks:
  if masks[key].button_pressed:
   selected_groups.append(key)
   for bone in profile.rig.groups[key]:
    if bone not in bones:bones.append(bone)
 for key in contexts:
  if contexts[key].button_pressed:allowed.append(key)
 var hands:=PackedStringArray()
 for side in required_hands:
  if required_hands[side].button_pressed:hands.append(side)
 # Preserve extension metadata and non-form fields when editing a title/mask.
 var data:=Action.settings(library.get_animation(picked)).duplicate(true)
 data.merge({"title":title_edit.text,"role":"stance" if role.selected==1 else "action","slot":slot.get_item_metadata(slot.selected),"bones":bones,"groups":selected_groups,"contexts":allowed,
  "support_grip":support_grip.get_item_metadata(support_grip.selected),"support_contact":support_contact.get_item_metadata(support_contact.selected),"weapon":weapon.get_item_metadata(weapon.selected),"grip":grip.get_item_metadata(grip.selected) if grip.item_count>0 else "right","holster":holster.get_item_metadata(holster.selected) if holster.item_count>0 else "back","hands":hands,"next_stance":next_stance.get_item_metadata(next_stance.selected),"fade_in":fade_in.value,"fade_out":fade_out.value,"priority":int(priority.value)},true)
 var clip:=Action.configure_general(library.get_animation(picked),data)
 for key in markers:
  if clip.has_marker(key):clip.remove_marker(key)
  if markers[key][0].button_pressed:clip.add_marker(key,markers[key][1].value)
 var error:=Action.validate(clip,stage.skeleton)
 if not error.is_empty():_feedback(error);return false
 form_dirty=false
 var next:=library.duplicate(true) as AnimationLibrary;next.add_animation(picked,clip);_commit(next,"Назначить движение");_feedback("Назначение применено к черновику. Сохраните библиотеку для записи на диск.");return true
func _activate_clip(index: int) -> void:
 if not transition_mode.button_pressed: return
 _pick(index)
 if clips.get_item_metadata(index)==picked: _queue_selected_clip()

func _has_clip_selection() -> bool:
 return not clips.get_selected_items().is_empty()

func _queue_selected_clip(replace:=false) -> void:
 if library==null or not _has_clip_selection() or not library.has_animation(picked):
  _feedback("Выбери клип в библиотеке.")
  return
 var clip:=library.get_animation(picked)
 var root:=stage.motion.get_node(stage.motion.root_node)
 var profile:=Profile.read(library)
 var changed:=_put_sequence_clip(clip,clip_title(clip,picked),profile.scene,root.get_path_to(stage.skeleton),profile.title,replace)
 if not changed:_feedback("Выбери строку в очереди, которую нужно заменить.")

func _put_sequence_clip(clip:Animation,title:String,scene:String,path:NodePath,source:String,replace:bool)->bool:
 if replace:return sequence.replace_clip(clip,title,scene,path,source)
 sequence.append_clip(clip,title,scene,path,source)
 return true

func _stop_sequence()->void:
 var playback:=_playback_stage()
 var active:=is_instance_valid(playback) and is_instance_valid(playback.motion) and sequence.playing==playback.motion
 sequence.stop_playback()
 if active:playback.set_context(playback.context)

func _play_sequence(wait_for_release:=false,skip_selected:=false) -> void:
 var playback:=_playback_stage()
 if not is_instance_valid(playback) or not is_instance_valid(playback.assignments):return
 playback.assignments.cancel()
 var message:=sequence.play_on(playback.motion,playback.skeleton,Profile.read(playback.library).scene,wait_for_release,skip_selected)
 _feedback(message)

func play_selected():
 if is_instance_valid(sequence): sequence.stop_playback()
 if form_dirty and not apply_fields():return
 if library==null:_feedback("Сначала открой библиотеку движений.");return
 var playback:=_playback_stage()
 if Action.settings(library.get_animation(picked)).is_empty():
  var bases:Dictionary=Profile.read(library).contexts
  for key in bases:
   if bases[key]==picked:playback.set_context(key);return
  playback.motion.play(picked);return
 _feedback(playback.assignments.play(picked))

func _playback_stage()->Preview:
 return stage
func save_library()->bool:
 if library==null:_feedback("Сначала открой библиотеку движений.");return false
 if form_dirty and not apply_fields():return false
 if not _write_library(library):return false
 _mark_library_saved()
 _feedback("Сохранено в личной библиотеке: "+ProjectSettings.globalize_path(library_file))
 return true

func _write_library(revision:AnimationLibrary, skeleton:Skeleton3D=null)->bool:
 var error:=Profile.validate(revision,skeleton if skeleton!=null else stage.skeleton)
 if not error.is_empty():_feedback(error);return false
 if Profile.save(revision)!=OK:_feedback("Не удалось сохранить библиотеку. Правки остаются открытыми.");return false
 return true

func _mark_library_saved()->void:
 baseline=library.duplicate(true)
 dirty=false
 library_file=Profile.USER_DIR.path_join(Profile.read(library).id+".tres")
 _sync_library_choice()
 refresh_libraries()
 _update_state()
func _sync_library_choice():
 var profile:=Profile.read(library)
 for index in paths.size():
  if paths[index].get_file().get_basename()==profile.id:
   paths[index]=library_file;libraries.set_item_text(index,profile.title);libraries.select(index);return
 paths.append(library_file);libraries.add_item(profile.title);libraries.select(paths.size()-1)
func reload_library():
 if library==null:_feedback("Сначала открой библиотеку движений.");return
 var apply:=func():history.clear_history();_set_library((Package.import_library(library_file) if library_file.ends_with(".json") else ResourceLoader.load(library_file,"AnimationLibrary",ResourceLoader.CACHE_MODE_IGNORE).duplicate(true)) if FileAccess.file_exists(library_file) else baseline.duplicate(true));dirty=false;_update_state();_feedback("Возвращён снимок выбранного источника." if library_file.is_empty() else "Открыта сохранённая библиотека.")
 if not has_unsaved_changes():apply.call();return
 var confirm:=ConfirmationDialog.new();confirm.title="Вернуть выбранный источник" if library_file.is_empty() else "Вернуть сохранённую библиотеку";confirm.dialog_text="Отбросить неприменённые поля и несохранённые правки библиотеки?";confirm.ok_button_text="Отбросить и открыть";confirm.cancel_button_text="Остаться";add_child(confirm);confirm.get_label().autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;confirm.confirmed.connect(func():apply.call();confirm.queue_free());confirm.canceled.connect(confirm.queue_free);confirm.popup_centered_clamped(Vector2i(620,180),.9)
func _file(action:String):
 if has_unsaved_changes() and action in ["character","open_package"]:
  _request_navigation(_file.bind(action));return
 if form_dirty and action!="blender_path":
  _request_navigation(_file.bind(action),true);return
 pending_file_action=action;file_dialog.file_mode=FileDialog.FILE_MODE_OPEN_DIR if action=="package" else FileDialog.FILE_MODE_OPEN_FILE;file_dialog.filters=PackedStringArray(["*.json ; Пакет анимаций"]) if action=="open_package" else PackedStringArray(["*.glb ; GLB"]);
 if action=="blender_path":file_dialog.filters=PackedStringArray(["*.exe ; Blender"])
 file_dialog.popup_centered_ratio(.7)
func _file_selected(path:String):
 if pending_file_action=="blender_path":
  blender_executable=path;var config:=ConfigFile.new();config.set_value("blender","executable",path);DirAccess.make_dir_recursive_absolute(Profile.USER_DIR);config.save(Profile.USER_DIR.path_join("tools.cfg"));_feedback("Путь к Blender сохранён для этой мастерской.");return
 if pending_file_action=="character":_import_character(path);return
 if pending_file_action=="item":
  if library==null:_feedback("Сначала открой библиотеку.");return
  var result:=ItemImport.import_template(path)
  if not result.error.is_empty():_feedback(result.error);return
  var next:=library.duplicate(true) as AnimationLibrary;var profile:=Profile.read(next);profile.items[result.id]=result.item;next.set_meta(Profile.META,profile);_commit(next,"Добавить предмет из шаблона");_feedback("Предмет добавлен. Выбери его в назначении движения.");return
 if pending_file_action=="package":_feedback(Package.export_library(library,path));return
 if pending_file_action=="open_package":
  var imported:=Package.import_library(path)
  if imported==null:_feedback("Неверный пакет анимаций.");return
  var profile:=Profile.read(imported);var original_id:String=profile.id;var suffix:=2
  while FileAccess.file_exists(Profile.USER_DIR.path_join(profile.id+".tres")):
   profile.id=original_id+"_"+str(suffix);suffix+=1
  imported.set_meta(Profile.META,profile);baseline=imported.duplicate(true);library_file=path;history.clear_history();_set_library(imported)
  paths.append(path);libraries.add_item(profile.title+" · пакет");libraries.select(paths.size()-1);return
 var clip:=Exchange.import_new_clip(stage,path) if pending_file_action=="add" else Exchange.import_clip(stage,library.get_animation(picked),picked,path)
 if clip==null:_feedback("GLB не подходит: нужен один клип на этом скелете с теми же rest-позами. Старое движение сохранено.");return
 if pending_file_action=="add":_new_dialog(clip)
 else:
  var next:=library.duplicate(true) as AnimationLibrary;next.add_animation(picked,clip)
  var assignment:=Action.settings(clip).duplicate(true)
  var result:=Exchange.returned_item_profile(next,clip,stage.skeleton,path,library_file)
  if result.has("error"):_feedback(result.error);return
  if result.has("profile"):
   var profile:Dictionary=result.profile
   var returned:=Action.settings(clip)
   for key in ["grip","holster"]:
    if not returned.has(key):continue
    var fallback:="right" if key=="grip" else "back"
    _replace_item_socket(next,profile,returned.weapon,key,assignment.get(key,fallback),returned[key])
   next.set_meta(Profile.META,profile)
  var error:=Profile.validate(next,stage.skeleton)
  if not error.is_empty():_feedback(error);return
  _commit(next,"Заменить клип и сохранённый хват из Blender")

func _frame_fields(box:VBoxContainer,frame:Transform3D)->Array:
 var controls:=[]
 for part in ["Положение · метры","Поворот · градусы"]:
  label(box,part);var line:=row(box)
  var values:Vector3=frame.origin if controls.is_empty() else frame.basis.get_euler()*180.0/PI
  for axis in 3:
   label(line,["X","Y","Z"][axis]);var value:=spin(line,0,10000,.001 if controls.size()<3 else .1);value.min_value=-10000;value.value=values[axis];value.update_on_text_changed=true;controls.append(value)
 return controls

func _frame_value(controls:Array,flush_text:=false)->Transform3D:
 if flush_text:
  for control in controls:
   if control.get_line_edit().has_focus():control.apply()
 return Transform3D(Basis.from_euler(Vector3(controls[3].value,controls[4].value,controls[5].value)*PI/180.0),Vector3(controls[0].value,controls[1].value,controls[2].value))

func _replace_item_socket(next: AnimationLibrary, profile: Dictionary, id: String, field: String, former: String, replacement: String) -> void:
 if former == replacement or id.is_empty(): return
 var fallback := "right" if field == "grip" else "back"
 for key in next.get_animation_list():
  var clip := next.get_animation(key)
  var data := Action.settings(clip)
  if data.get("weapon","") != id or data.get(field,fallback) != former: continue
  var updated := data.duplicate(true)
  updated[field] = replacement
  next.add_animation(key, Action.configure_general(clip,updated))
 var carry: Dictionary = profile.get("loadout",{}).get(id,{})
 if not carry.is_empty() and carry.get(field,fallback) == former: carry[field] = replacement


func _socket_dialog(section:String):
 if library==null or (form_dirty and not apply_fields()):return
 var playback:=_playback_stage()
 var profile:=Profile.read(playback.library);var choice:OptionButton=grip if section=="grips" else holster
 var selected:String=choice.get_item_metadata(choice.selected) if choice.selected>=0 else "hand" if section=="grips" else "body"
 var default_bone:String=profile.rig.roles.get("rightHand" if section=="grips" else "hips",playback.skeleton.get_bone_name(0))
 var binding:Dictionary=profile[section].get(selected,{"title":selected,"bone":default_bone,"frame":Transform3D.IDENTITY})
 var dialog:=ConfirmationDialog.new();dialog.title="Точка хвата" if section=="grips" else "Крепление на теле";dialog.dialog_hide_on_ok=false;add_child(dialog);dialog.canceled.connect(dialog.queue_free)
 var box:=VBoxContainer.new();dialog.add_child(box)
 label(box,"Новый ID переносит действия этого предмета на новую точку. Прежний ID меняет общую точку.")
 var id_edit:=LineEdit.new();id_edit.text=selected;box.add_child(id_edit)
 label(box,"Название");var title:=LineEdit.new();title.text=binding.get("title",selected);box.add_child(title)
 label(box,"Кость персонажа");var bone:=option(box,[])
 for index in playback.skeleton.get_bone_count():bone.add_item(playback.skeleton.get_bone_name(index))
 bone.select(playback.skeleton.find_bone(binding.bone))
 var values:=_frame_fields(box,binding.frame)
 label(box,"Предпросмотр меняется сразу. Отмена возвращает сохранённую точку.")
 var item_id:String=weapon.get_item_metadata(weapon.selected)
 if not item_id.is_empty() and grip.selected>=0 and holster.selected>=0:playback.assignments.select_item(item_id,grip.get_item_metadata(grip.selected),holster.get_item_metadata(holster.selected))
 _socket_preview=MeshInstance3D.new();var sphere:=SphereMesh.new();sphere.radius=.008;sphere.height=.016;_socket_preview.mesh=sphere
 var mat:=StandardMaterial3D.new();mat.albedo_color=Color.ORANGE;mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;_socket_preview.material_override=mat;playback.add_child(_socket_preview)
 var preview:=func(_value:Variant=null):
  _preview_binding={"bone":bone.get_item_text(bone.selected),"frame":_frame_value(values)}
  playback.assignments.profile[section][selected]=_preview_binding
  playback.assignments._update_item()
 for control in values:control.value_changed.connect(preview)
 bone.item_selected.connect(preview);preview.call()
 dialog.canceled.connect(_finish_socket_preview)
 dialog.confirmed.connect(func():
  var id:=id_edit.text.strip_edges()
  if not id.is_valid_identifier():_feedback("ID точки: латинские буквы, цифры и подчёркивание.");return
  var next:=library.duplicate(true) as AnimationLibrary;var p:=Profile.read(next)
  p[section][id]={"authored":true,"title":title.text,"bone":bone.get_item_text(bone.selected),"frame":_frame_value(values,true)}
  p[section][id]=Import.adapt_binding(p[section][id],playback.skeleton,stage.skeleton)
  var field := "grip" if section=="grips" else "holster"
  _replace_item_socket(next,p,item_id,field,selected,id)
  next.set_meta(Profile.META,p)
  var error:=Profile.validate(next,stage.skeleton)
  if not error.is_empty():_feedback(error);return
  _finish_socket_preview();_commit(next,"Настроить именованную точку");dialog.queue_free())
 dialog.popup_centered_clamped(Vector2i(600,470),.9)

func _finish_socket_preview():
 if is_instance_valid(_socket_preview):_socket_preview.queue_free()
 _socket_preview=null;_preview_binding={}
 var playback:=_playback_stage()
 if is_instance_valid(playback) and is_instance_valid(playback.assignments):playback.assignments.profile=Profile.read(playback.library).duplicate(true);playback.assignments._update_item()

func _item_dialog():
 if library==null or (form_dirty and not apply_fields()):return
 var id:String=weapon.get_item_metadata(weapon.selected)
 if id.is_empty():_feedback("Выбери предмет в назначении.");return
 var profile:=Profile.read(library);var item:Dictionary=profile.items[id]
 var dialog:=ConfirmationDialog.new();dialog.title="Предмет · "+item.title;dialog.dialog_hide_on_ok=false;add_child(dialog);dialog.canceled.connect(dialog.queue_free)
 var scroll:=ScrollContainer.new();scroll.custom_minimum_size=Vector2(580,500);dialog.add_child(scroll);var box:=VBoxContainer.new();box.size_flags_horizontal=SIZE_EXPAND_FILL;scroll.add_child(box)
 var visible:=check(box,"Носить на теле вместе с другими предметами");visible.button_pressed=profile.get("loadout",{}).get(id,{}).get("visible",false)
 var pose:=option(box,["В ладони","На креплении"])
 pose.tooltip_text="Где показать предмет во время подгонки"
 label(box,"ID предмета игры · пусто для независимого просмотра")
 var equipment:=LineEdit.new();equipment.text=item.get("equipment_item","");box.add_child(equipment)
 label(box,"Grip.Primary · точка предмета в ладони")
 var primary:=_frame_fields(box,item.primary)
 label(box,"Stow.Primary · точка предмета на креплении")
 var stow:=_frame_fields(box,item.get("stow",item.primary))
 var runtime:=_playback_stage().assignments
 var refresh:=func(_value:Variant=null):
  if is_instance_valid(runtime):
   var issue:=runtime.preview_item_fit(id,grip.get_item_metadata(grip.selected),holster.get_item_metadata(holster.selected),pose.selected==0,_frame_value(primary),_frame_value(stow))
   if not issue.is_empty():_feedback(issue)
 for field in primary+stow:field.value_changed.connect(refresh)
 pose.item_selected.connect(refresh)
 refresh.call()
 var fit_owner:=weakref(runtime) as WeakRef
 dialog.tree_exiting.connect(func():
  var owner_runtime=fit_owner.get_ref()
  if owner_runtime:owner_runtime.end_item_fit())
 dialog.confirmed.connect(func():
  var next:=library.duplicate(true) as AnimationLibrary;var p:=Profile.read(next)
  p.items[id].primary=_frame_value(primary,true);p.items[id].stow=_frame_value(stow,true);p.items[id].equipment_item=equipment.text.strip_edges()
  if not p.has("loadout"):p.loadout={}
  var carry: Dictionary = p.loadout.get(id,{}).duplicate()
  var action := Action.settings(next.get_animation(picked))
  var hand: String = grip.get_item_metadata(grip.selected)
  var body_point: String = holster.get_item_metadata(holster.selected)
  _replace_item_socket(next,p,id,"grip",carry.get("grip",action.get("grip","right")),hand)
  _replace_item_socket(next,p,id,"holster",carry.get("holster",action.get("holster","back")),body_point)
  p.loadout[id]={"visible":visible.button_pressed,"grip":hand,"holster":body_point}
  next.set_meta(Profile.META,p)
  var error:=Profile.validate(next,stage.skeleton)
  if not error.is_empty():_feedback(error);return
  _commit(next,"Настроить точки и ношение предмета");dialog.queue_free())
 dialog.popup_centered_clamped(Vector2i(590,650),.9)
 dialog.position.x=get_window().position.x+maxi(0,get_window().size.x-dialog.size.x-20)
func _new_dialog(imported:Animation):
 if form_dirty:_request_navigation(_new_dialog.bind(imported),true);return
 if library==null:_feedback("Сначала открой библиотеку движений.");return
 var dialog:=ConfirmationDialog.new();dialog.title="Добавить движение · старые клипы сохраняются";dialog.dialog_hide_on_ok=false;add_child(dialog);dialog.canceled.connect(dialog.queue_free);var box:=VBoxContainer.new();dialog.add_child(box)
 var id_edit:=LineEdit.new();id_edit.placeholder_text="new_action";box.add_child(id_edit)
 dialog.confirmed.connect(func():
  var id:=id_edit.text.strip_edges()
  if not id.is_valid_identifier() or library.has_animation(id):_feedback("Нужен новый ID: латинские буквы, цифры и подчёркивание.");return
  var clip:=imported
  if clip==null:
   clip=Animation.new();clip.length=1.8
   for bone in stage.skeleton.get_bone_count():
    var track:=clip.add_track(Animation.TYPE_ROTATION_3D);clip.track_set_path(track,NodePath("%s:%s"%[stage.avatar.get_path_to(stage.skeleton),stage.skeleton.get_bone_name(bone)]));var rotation:=stage.skeleton.get_bone_rest(bone).basis.get_rotation_quaternion();clip.rotation_track_insert_key(track,0,rotation);clip.rotation_track_insert_key(track,clip.length,rotation)
  clip=Action.configure_general(clip,{"title":id,"slot":"gesture","bones":Profile.read(library).rig.groups.left_arm})
  var next:=library.duplicate(true) as AnimationLibrary;next.add_animation(id,clip);picked=id;_commit(next,"Добавить движение");dialog.queue_free())
 dialog.popup_centered(Vector2i(420,130))
func _import_character(path:String):
 if library==null:_feedback("Сначала открой пакет базовых движений для общего скелета.");return
 var id:=path.get_file().get_basename().to_snake_case().validate_node_name().replace(" ","_")
 if not id.is_valid_identifier():_feedback("Имя GLB должно быть латиницей для ID библиотеки.");return
 if FileAccess.file_exists(Profile.USER_DIR.path_join(id+".tres")):_feedback("Этот персонаж уже импортирован. Дай новому экспорту другое имя.");return
 var result:=Import.import_character(self,path,id,path.get_file().get_basename(),Profile.USER_DIR.path_join(id))
 if not result.error.is_empty():_feedback(result.error);return
 var next:=AnimationLibrary.new();var source_profile:=Profile.read(library);var profile:Dictionary=result.profile
 profile.contexts=source_profile.contexts.duplicate(true);profile.items=source_profile.items.duplicate(true)
 for clip_id in library.get_animation_list():
  var source:=library.get_animation(clip_id);var clip:=Import.adapt_common(source,stage.skeleton,result.skeleton,result.path)
  if not Action.settings(source).is_empty():
   var assignment:=Action.settings(source).duplicate(true);var groups:PackedStringArray=assignment.get("groups",PackedStringArray())
   if groups.is_empty():
    for group in source_profile.rig.groups:
     if assignment.bones==source_profile.rig.groups[group]:groups.append(group);break
   if not groups.is_empty():
    var bones:=PackedStringArray()
    for group in groups:
     for bone in profile.rig.groups[group]:
      if bone not in bones:bones.append(bone)
    assignment.bones=bones;assignment.groups=groups
   clip=Action.configure_general(clip,assignment)
  next.add_animation(clip_id,clip)
 Import.adapt_bindings(profile,source_profile,stage.skeleton,result.skeleton,next)
 next.set_meta(Profile.META,profile);result.character.queue_free();baseline=next.duplicate(true);library_file=Profile.USER_DIR.path_join(id+".tres");history.clear_history();_set_library(next);_sync_library_choice();_feedback("Персонаж принят. Проверь контакты при новых пропорциях и сохрани библиотеку.")
func _blender_dir()->String:
 var directory:=Profile.USER_DIR.path_join("blender/"+Profile.read(library).id+"/"+picked)
 return directory.path_join(Exchange.clip_revision(library.get_animation(picked),stage.skeleton,library))
func _clip_launch_args(source:String,blend:String,output:String)->PackedStringArray:
 return PackedStringArray([source,blend,output])

func open_blender():
 if form_dirty and not apply_fields():return
 if library==null:_feedback("Сначала открой библиотеку движений.");return
 var assignment:=Action.settings(library.get_animation(picked))
 if not assignment.get("weapon","").is_empty() and stage.assignments.item_id!=assignment.weapon:
  var error:=stage.assignments.select_action_item(assignment)
  if not error.is_empty():_feedback(error);return
 var directory:=_blender_dir();DirAccess.make_dir_recursive_absolute(directory)
 var source:=ProjectSettings.globalize_path(directory.path_join("source.glb"));var blend:=ProjectSettings.globalize_path(directory.path_join("clip.blend"));var output:=ProjectSettings.globalize_path(directory.path_join("return.glb"))
 if Exchange.export_clip(stage,library.get_animation(picked),picked,source)!=OK:_feedback("Не удалось подготовить клип.");return
 if not FileAccess.file_exists(blender_executable):_feedback("Выбери установленный Blender.");_file("blender_path");return
 var args:=PackedStringArray(["--python",ProjectSettings.globalize_path(Exchange.HELPER),"--"])
 args.append_array(_clip_launch_args(source,blend,output))
 if OS.create_process(blender_executable,args)<=0:_feedback("Не удалось запустить Blender.");return
 _feedback("Открыта рабочая копия. После правки нажми «Вернуть клип» в Blender.")
func return_blender():
 if form_dirty:_request_navigation(return_blender,true);return
 if library==null:_feedback("Сначала открой библиотеку движений.");return
 pending_file_action="replace";_file_selected(ProjectSettings.globalize_path(_blender_dir().path_join("return.glb")))
func _process(_dt):
 if not is_instance_valid(stage) or not is_instance_valid(stage.assignments):return
 var playback:=_playback_stage()
 if is_instance_valid(_socket_preview) and not _preview_binding.is_empty():
  _socket_preview.global_transform=playback.assignments._socket_world(playback.skeleton.find_bone(_preview_binding.bone))*_preview_binding.frame
 if transition_mode.button_pressed and is_instance_valid(playback.avatar):
  preview_surface.update_stage(playback.avatar,playback.skeleton,_horizontal_root(playback))
 if is_visible_in_tree() and not _preview_center.is_equal_approx(preview_focus(playback)):_camera()
 for index in context.item_count:
  if context.get_item_metadata(index)==playback.context:context.select(index)
 var current_stance:String=playback.assignments.stance.get("id","")
 for index in stance.item_count:
  if str(stance.get_item_metadata(index))==current_stance:stance.select(index)
 var motion_time:=playback.motion.current_animation_position if playback.motion.has_animation(playback.motion.assigned_animation) else 0.0
 status.text="%s · фаза %.2f с · предмет %s · %s\nКонтакт %.3f мм · передача %.2f мм"%[playback.context,motion_time,playback.assignments.item_id, "в руке" if playback.assignments.attached else "убран",playback.assignments.contact_error_mm,playback.assignments.handoff_error_mm]
