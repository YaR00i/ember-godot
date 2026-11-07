@tool
extends VBoxContainer
## One authoring surface. Libraries and assignment metadata are the only saved state.
const Profile=preload("profile.gd")
const Action=preload("action.gd")
const Preview=preload("preview.gd")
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
var stage:Preview
var camera:Camera3D
var libraries:OptionButton
var clips:ItemList
var caption:Label
var feedback:Label
var status:Label
var title_edit:LineEdit
var role:OptionButton
var slot:OptionButton
var weapon:OptionButton
var grip:OptionButton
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
var library_file:=""
var viewport:SubViewport
var file_dialog:FileDialog
var pending_file_action:=""
var paths:=PackedStringArray()
var yaw:=0.0
var distance:=3.8
var initializing:=false
var blender_executable:="C:/Program Files (x86)/Steam/steamapps/common/Blender/blender.exe"

func _exit_tree():
 if is_instance_valid(history):history.clear_history();history.free()

func label(parent:Node,text:String)->Label:
 var control:=Label.new();control.text=text;parent.add_child(control);return control
func button(parent:Node,text:String,call:Callable)->Button:
 var control:=Button.new();control.text=text;control.pressed.connect(call);parent.add_child(control);return control
func option(parent:Node,values:Array)->OptionButton:
 var control:=OptionButton.new();parent.add_child(control)
 for value in values:control.add_item(value)
 return control
func spin(parent:Node,value:float,maximum:float,step:float=.05)->SpinBox:
 var control:=SpinBox.new();control.min_value=0;control.max_value=maximum;control.step=step;control.value=value;parent.add_child(control);return control
func row(parent:Node)->HBoxContainer:
 var box:=HBoxContainer.new();parent.add_child(box);return box
func check(parent:Node,text:String)->CheckBox:
 var control:=CheckBox.new();control.text=text;parent.add_child(control);return control
func _ready():
 var tools_config:=ConfigFile.new()
 if tools_config.load(Profile.USER_DIR.path_join("tools.cfg"))==OK:blender_executable=tools_config.get_value("blender","executable",blender_executable)
 name="Animations";size_flags_horizontal=SIZE_EXPAND_FILL;size_flags_vertical=SIZE_EXPAND_FILL
 add_theme_constant_override("separation",10)
 var header:=row(self);label(header,"АНИМАЦИИ  /  персонаж → движение → игра").add_theme_font_size_override("font_size",23)
 libraries=option(header,[]);libraries.size_flags_horizontal=SIZE_EXPAND_FILL;libraries.item_selected.connect(_choose_library)
 button(header,"Персонаж из редактора…",func():_file("character"))
 var commands:=row(self)
 button(commands,"Сохранить",save_library);button(commands,"Открыть сохранённое",reload_library)
 button(commands,"Отменить",func():history.undo());button(commands,"Повторить",func():history.redo())
 button(commands,"Проверить в игре",func():game_requested.emit(library))
 button(commands,"Перенести библиотеку…",func():_file("package"))
 button(commands,"Открыть пакет…",func():_file("open_package"))
 caption=label(self,"")
 var columns:=HSplitContainer.new();columns.size_flags_vertical=SIZE_EXPAND_FILL;add_child(columns)
 var left:=VBoxContainer.new();left.custom_minimum_size.x=240;columns.add_child(left)
 label(left,"Движения библиотеки")
 clips=ItemList.new();clips.size_flags_vertical=SIZE_EXPAND_FILL;clips.custom_minimum_size.y=220;left.add_child(clips);clips.item_selected.connect(_pick)
 button(left,"Новый клип…",func():_new_dialog(null))
 button(left,"Добавить GLB…",func():_file("add"))
 button(left,"Заменить выбранный GLB…",func():_file("replace"))
 button(left,"Путь к Blender…",func():_file("blender_path"))
 button(left,"Редактировать в Blender",open_blender)
 button(left,"Вернуть из Blender",return_blender)
 var center:=VBoxContainer.new();center.size_flags_horizontal=SIZE_EXPAND_FILL;columns.add_child(center)
 var box:=SubViewportContainer.new();box.stretch=true;box.custom_minimum_size=Vector2(470,400);box.size_flags_vertical=SIZE_EXPAND_FILL;box.size_flags_horizontal=SIZE_EXPAND_FILL;center.add_child(box)
 viewport=SubViewport.new();viewport.size=Vector2i(800,650);viewport.own_world_3d=true;viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS;box.add_child(viewport)
 var world:=Node3D.new();viewport.add_child(world)
 var env:=WorldEnvironment.new();var environment:=Environment.new();environment.background_mode=Environment.BG_COLOR;environment.background_color=Color("252b3a");environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;environment.ambient_light_color=Color.WHITE;environment.ambient_light_energy=.35;environment.tonemap_mode=Environment.TONE_MAPPER_FILMIC;env.environment=environment;world.add_child(env)
 var light:=DirectionalLight3D.new();light.rotation_degrees=Vector3(-35,-35,0);light.light_energy=.65;world.add_child(light)
 var floor_mesh:=MeshInstance3D.new();var plane:=PlaneMesh.new();plane.size=Vector2(5,5);floor_mesh.mesh=plane;var material:=StandardMaterial3D.new();material.albedo_color=Color("384152");floor_mesh.material_override=material;world.add_child(floor_mesh)
 stage=Preview.new();world.add_child(stage)
 camera=Camera3D.new();camera.current=true;camera.fov=35;world.add_child(camera);_camera()
 var cameras:=row(center)
 for spec in [["Спереди",0.0],["Сбоку",PI/2],["Сзади",PI]]:button(cameras,spec[0],func():yaw=spec[1];_camera())
 button(cameras,"Ближе",func():distance=maxf(1.5,distance-.5);_camera());button(cameras,"Дальше",func():distance+=.5;_camera())
 var base:=row(center);label(base,"Основа")
 context=option(base,[]);context.item_selected.connect(func(index):stage.set_context(context.get_item_metadata(index)))
 label(base,"Стойка");stance=option(base,[]);stance.item_selected.connect(func(index):_feedback(stage.assignments.set_stance(stance.get_item_metadata(index))))
 var transport:=row(center);button(transport,"Воспроизвести выбранное",play_selected);button(transport,"Отмена действия",func():stage.assignments.cancel())
 status=label(center,"");status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;status.visible=false
 var diagnostic_toggle:=check(center,"Показать диагностику");diagnostic_toggle.toggled.connect(func(on):status.visible=on)
 var scroll:=ScrollContainer.new();scroll.custom_minimum_size.x=310;columns.add_child(scroll)
 var fields:=VBoxContainer.new();fields.custom_minimum_size.x=290;scroll.add_child(fields)
 label(fields,"Назначение выбранного движения")
 title_edit=LineEdit.new();fields.add_child(title_edit)
 role=option(fields,["Действие","Стойка"])
 slot=option(fields,["Жест","Достать предмет","Убрать предмет","Каст","Удар","Защита","Действие всем телом"])
 for index in slot.item_count:slot.set_item_metadata(index,["gesture","equip","unequip","cast","strike","guard","full_body"][index])
 label(fields,"Части тела · можно объединять")
 for key in Profile.GROUP_TITLES:masks[key]=check(fields,Profile.GROUP_TITLES[key])
 label(fields,"Предмет · необязательно");weapon=option(fields,[])
 button(fields,"Предмет из Blender-шаблона…",func():_file("item"))
 label(fields,"Сохранённый хват");grip=option(fields,[])
 label(fields,"После действия → стойка");next_stance=option(fields,[])
 label(fields,"Допустимые основы")
 for key in ["stand","walk","swim","fall","seat","mount"]:contexts[key]=check(fields,{"stand":"Стоя","walk":"Ходьба","swim":"Плавание","fall":"В воздухе","seat":"Сидя","mount":"Верхом"}[key])
 label(fields,"Переходы, секунды")
 var fades:=row(fields);fade_in=spin(fades,.15,10);fade_out=spin(fades,.2,10)
 var priorities:=row(fields);label(priorities,"Приоритет");priority=spin(priorities,10,100,1)
 label(fields,"События клипа, секунды")
 for key in ["grip","release","impact"]:
  var event_row:=row(fields);markers[key]=[check(event_row,{"grip":"Взять","release":"Отпустить","impact":"Воздействие"}[key]),spin(event_row,0,60)]
 button(fields,"Применить назначение",apply_fields)
 button(fields,"Крепление по маркеру «Взять»",func():
  var result:=Import.fit_holster(library,picked,stage.skeleton)
  if not result.error.is_empty():_feedback(result.error);return
  _commit(result.library,"Согласовать крепление с клипом");_feedback("Крепление предмета совпадает с ладонью на маркере. Проверь доставание и уборку."))
 button(fields,"Сделать основным действием в игре",func():
  var next:=library.duplicate(true) as AnimationLibrary;var profile:=Profile.read(next);profile["primary_action"]=picked;next.set_meta(Profile.META,profile);_commit(next,"Назначить основное действие"))
 label(fields,"Назначить копию клипа основой")
 base_assignment=option(fields,["Стоя","Ходьба","Плавание","Воздух","Сидя","Верхом"])
 button(fields,"Использовать как основу",func():
  var key:String=["stand","walk","swim","fall","seat","mount"][base_assignment.selected]
  var next:=library.duplicate(true) as AnimationLibrary;var clip:=library.get_animation(picked).duplicate() as Animation
  clip.loop_mode=Animation.LOOP_LINEAR
  for meta in [Action.META,&"ember_action"]:
   if clip.has_meta(meta):clip.remove_meta(meta)
  var id:="base_"+key;next.add_animation(id,clip);var profile:=Profile.read(next);profile.contexts[key]=id;next.set_meta(Profile.META,profile);_commit(next,"Назначить основу движения"))
 label(fields,"Сидение и езда: просмотр и данные.\nИгровой контекст подключает проект.").autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 label(fields,"Опоры защищены: всё тело — стоя.\nВ движении используются свободные части тела.").autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 feedback=label(self,"");feedback.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 file_dialog=FileDialog.new();file_dialog.access=FileDialog.ACCESS_FILESYSTEM;file_dialog.file_selected.connect(_file_selected);file_dialog.dir_selected.connect(_file_selected);add_child(file_dialog)
 if is_visible_in_tree():refresh_libraries()

func _camera():
 if not is_instance_valid(camera):return
 var height:=1.6
 if is_instance_valid(stage) and is_instance_valid(stage.avatar):height=stage.avatar.get_meta("character_height",1.6)
 camera.position=Vector3(sin(yaw)*distance,height*.58,cos(yaw)*distance);camera.look_at(Vector3(0,height*.48,0))
func _feedback(message:String):feedback.text=message if not message.is_empty() else "Готово."
func has_source()->bool:return library!=null
func refresh_libraries():
 paths=Profile.library_paths();libraries.clear()
 for path in paths:
  var resource:=load(path) as AnimationLibrary
  libraries.add_item(Profile.read(resource).get("title",path.get_file()))
 if not paths.is_empty():_choose_library(0)
 else:_feedback("Открой переносимый пакет базовых движений, затем выбери свой экспорт персонажа.")
func _choose_library(index:int):
 if dirty:
  var confirm:=ConfirmationDialog.new();confirm.dialog_text="Сначала сохранить изменения? Отмена сохраняет открытую библиотеку.";confirm.ok_button_text="Сохранить и перейти";add_child(confirm)
  confirm.confirmed.connect(func():save_library();dirty=false;_choose_library(index);confirm.queue_free());confirm.popup_centered();return
 library_file=paths[index];baseline=Profile.migrate(Package.import_library(library_file) if library_file.ends_with(".json") else load(library_file)).library;history.clear_history();_set_library(baseline.duplicate(true));dirty=false
func _set_library(value:AnimationLibrary):
 library=value;var error:=stage.open(library);_feedback(error);dirty=true
 if not error.is_empty():return
 stage.assignments.diagnostic.connect(_feedback)
 _refresh();_camera()
func _refresh():
 var profile:=Profile.read(library);caption.text="%s · %d движений · изменения сохраняются в личной копии"%[profile.title,library.get_animation_list().size()];caption.tooltip_text="Костей: %d"%stage.skeleton.get_bone_count()
 clips.clear()
 for id in library.get_animation_list():
  var data:=Action.settings(library.get_animation(id));clips.add_item(data.get("title",String(id))+ ("  · основа" if data.is_empty() else ""));clips.set_item_metadata(clips.item_count-1,String(id))
  if id==picked:clips.select(clips.item_count-1)
 if picked.is_empty() or not library.has_animation(picked):picked=String(library.get_animation_list()[0]);clips.select(0)
 context.clear()
 for value in Profile.supported(library):context.add_item({"stand":"Стоя","walk":"Ходьба","swim":"Плавание","fall":"Воздух","seat":"Сидя","mount":"Верхом"}.get(value,value));context.set_item_metadata(context.item_count-1,value)
 stance.clear();stance.add_item("Без стойки");stance.set_item_metadata(0,"")
 for id in library.get_animation_list():
  var data:=Action.settings(library.get_animation(id))
  if data.get("role")=="stance":stance.add_item(data.title);stance.set_item_metadata(stance.item_count-1,id)
 _fields()
func _pick(index:int):picked=clips.get_item_metadata(index);_fields()
func _fill(option_control:OptionButton,values:Dictionary,selected:String):
 option_control.clear()
 for key in values:option_control.add_item(str(values[key]));option_control.set_item_metadata(option_control.item_count-1,key)
 for index in option_control.item_count:
  if str(option_control.get_item_metadata(index))==selected:option_control.select(index)
func _fields():
 if library==null or picked.is_empty():return
 var clip:=library.get_animation(picked);var data:=Action.settings(clip);var profile:=Profile.read(library)
 title_edit.text=data.get("title",picked);role.select(1 if data.get("role")=="stance" else 0)
 slot.select(maxi(0,["gesture","equip","unequip","cast","strike","guard","full_body"].find(data.get("slot","gesture"))))
 var mask:PackedStringArray=data.get("bones",profile.rig.groups.left_arm)
 for key in masks:masks[key].button_pressed=key in data.get("groups",[]) if data.has("groups") else mask==profile.rig.groups[key]
 var item_values:={"":"Без предмета"}
 for key in profile.items:item_values[key]=profile.items[key].title
 _fill(weapon,item_values,data.get("weapon",""))
 var grip_values:={}
 for key in profile.grips:grip_values[key]=profile.grips[key].title
 _fill(grip,grip_values,data.get("grip","right"))
 var next_values:={"":"Вернуться в текущую стойку","@base":"Вернуться в основу"}
 for id in library.get_animation_list():
  var meta:=Action.settings(library.get_animation(id))
  if meta.get("role")=="stance":next_values[String(id)]=meta.title
 _fill(next_stance,next_values,data.get("next_stance",""))
 for key in contexts:contexts[key].disabled=key not in Profile.supported(library);contexts[key].button_pressed=key in data.get("contexts",PackedStringArray(["stand","walk"])) and not contexts[key].disabled
 fade_in.value=data.get("fade_in",.15);fade_out.value=data.get("fade_out",.2);priority.value=data.get("priority",10)
 for key in markers:markers[key][0].button_pressed=clip.has_marker(key);markers[key][1].value=clip.get_marker_time(key) if clip.has_marker(key) else 0
func _commit(next:AnimationLibrary,description:String):
 history.create_action(description);history.add_do_method(_set_library.bind(next));history.add_undo_method(_set_library.bind(library));history.commit_action()
func apply_fields():
 if library==null:_feedback("Сначала открой библиотеку движений.");return
 var profile:=Profile.read(library);var bones:=PackedStringArray();var allowed:=PackedStringArray();var selected_groups:=PackedStringArray()
 for key in masks:
  if masks[key].button_pressed:
   selected_groups.append(key)
   for bone in profile.rig.groups[key]:
    if bone not in bones:bones.append(bone)
 for key in contexts:
  if contexts[key].button_pressed:allowed.append(key)
 var data:={"title":title_edit.text,"role":"stance" if role.selected==1 else "action","slot":slot.get_item_metadata(slot.selected),"bones":bones,"groups":selected_groups,"contexts":allowed,
  "weapon":weapon.get_item_metadata(weapon.selected),"grip":grip.get_item_metadata(grip.selected) if grip.item_count>0 else "right","next_stance":next_stance.get_item_metadata(next_stance.selected),"fade_in":fade_in.value,"fade_out":fade_out.value,"priority":int(priority.value)}
 var clip:=Action.configure_general(library.get_animation(picked),data)
 for key in markers:
  if clip.has_marker(key):clip.remove_marker(key)
  if markers[key][0].button_pressed:clip.add_marker(key,markers[key][1].value)
 var error:=Action.validate(clip,stage.skeleton)
 if not error.is_empty():_feedback(error);return
 var next:=library.duplicate(true) as AnimationLibrary;next.add_animation(picked,clip);_commit(next,"Назначить движение");_feedback("Назначение применено. Можно отменить или сохранить.")
func play_selected():
 if library==null:_feedback("Сначала открой библиотеку движений.");return
 if Action.settings(library.get_animation(picked)).is_empty():
  var bases:Dictionary=Profile.read(library).contexts
  for key in bases:
   if bases[key]==picked:stage.set_context(key);return
  stage.motion.play(picked);return
 _feedback(stage.assignments.play(picked))
func save_library():
 if library==null:_feedback("Сначала открой библиотеку движений.");return
 var error:=Profile.validate(library,stage.skeleton)
 if not error.is_empty():_feedback(error);return
 if Profile.save(library)!=OK:_feedback("Не удалось сохранить библиотеку.");return
 baseline=library.duplicate(true);dirty=false;library_file=Profile.USER_DIR.path_join(Profile.read(library).id+".tres");_sync_library_choice();_feedback("Сохранено в личной библиотеке: "+ProjectSettings.globalize_path(library_file))
func _sync_library_choice():
 var profile:=Profile.read(library)
 for index in paths.size():
  if paths[index].get_file().get_basename()==profile.id:
   paths[index]=library_file;libraries.set_item_text(index,profile.title);libraries.select(index);return
 paths.append(library_file);libraries.add_item(profile.title);libraries.select(paths.size()-1)
func reload_library():
 if library==null:_feedback("Сначала открой библиотеку движений.");return
 var apply:=func():history.clear_history();_set_library((Package.import_library(library_file) if library_file.ends_with(".json") else ResourceLoader.load(library_file,"AnimationLibrary",ResourceLoader.CACHE_MODE_IGNORE).duplicate(true)) if FileAccess.file_exists(library_file) else baseline.duplicate(true));dirty=false
 if not dirty:apply.call();return
 var confirm:=ConfirmationDialog.new();confirm.dialog_text="Отбросить несохранённые изменения и открыть сохранённое?";add_child(confirm);confirm.confirmed.connect(func():apply.call();confirm.queue_free());confirm.popup_centered()
func _file(action:String):
 if dirty and action in ["character","open_package"]:
  var confirm:=ConfirmationDialog.new();confirm.dialog_text="Сохранить текущую библиотеку перед открытием другой?";confirm.ok_button_text="Сохранить и продолжить";add_child(confirm)
  confirm.confirmed.connect(func():
   save_library();confirm.queue_free()
   if not dirty:_file(action))
  confirm.popup_centered();return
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
  var saved_grip:=Exchange.sidecar_grip(path,stage.skeleton)
  if not saved_grip.is_empty():
   var profile:=Profile.read(next);var selected:Dictionary=Action.settings(clip)
   var grip_id:String=selected.get("weapon","")+"_"+("left" if saved_grip.bone==profile.rig.roles.get("leftHand","") else "right")
   profile.grips[grip_id]=saved_grip
   for name in next.get_animation_list():
    var other:=next.get_animation(name);var assignment:=Action.settings(other)
    if not selected.get("weapon","").is_empty() and assignment.get("weapon","")==selected.weapon:
     assignment=assignment.duplicate(true);assignment.grip=grip_id;next.add_animation(name,Action.configure_general(other,assignment))
   next.set_meta(Profile.META,profile)
  var error:=Profile.validate(next,stage.skeleton)
  if not error.is_empty():_feedback(error);return
  _commit(next,"Заменить клип и сохранённый хват из Blender")
func _new_dialog(imported:Animation):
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
func _blender_dir()->String:return Profile.USER_DIR.path_join("blender/"+Profile.read(library).id+"/"+picked)
func open_blender():
 if library==null:_feedback("Сначала открой библиотеку движений.");return
 var assignment:=Action.settings(library.get_animation(picked))
 if not assignment.get("weapon","").is_empty() and stage.assignments.item_id!=assignment.weapon:
  var error:=stage.assignments.select_item(assignment.weapon,assignment.get("grip","right"),assignment.get("holster","back"))
  if not error.is_empty():_feedback(error);return
 var directory:=_blender_dir();DirAccess.make_dir_recursive_absolute(directory)
 var source:=ProjectSettings.globalize_path(directory.path_join("source.glb"));var blend:=ProjectSettings.globalize_path(directory.path_join("clip.blend"));var output:=ProjectSettings.globalize_path(directory.path_join("return.glb"))
 if Exchange.export_clip(stage,library.get_animation(picked),picked,source)!=OK:_feedback("Не удалось подготовить клип.");return
 if not FileAccess.file_exists(blender_executable):_feedback("Выбери установленный Blender.");_file("blender_path");return
 OS.create_process(blender_executable,PackedStringArray(["--python",ProjectSettings.globalize_path(Exchange.HELPER),"--",source,blend,output]));_feedback("Открыта отдельная рабочая копия. В Blender: Animation Workshop → Вернуть клип.")
func return_blender():
 if library==null:_feedback("Сначала открой библиотеку движений.");return
 pending_file_action="replace";_file_selected(ProjectSettings.globalize_path(_blender_dir().path_join("return.glb")))
func _process(_dt):
 if not is_instance_valid(stage) or not is_instance_valid(stage.assignments):return
 for index in context.item_count:
  if context.get_item_metadata(index)==stage.context:context.select(index)
 var current_stance:String=stage.assignments.stance.get("id","")
 for index in stance.item_count:
  if str(stance.get_item_metadata(index))==current_stance:stance.select(index)
 status.text="%s · фаза %.2f с · предмет %s · %s\nКонтакт %.3f мм · передача %.2f мм"%[stage.context,stage.motion.current_animation_position,stage.assignments.item_id, "в руке" if stage.assignments.attached else "убран",stage.assignments.contact_error_mm,stage.assignments.handoff_error_mm]
