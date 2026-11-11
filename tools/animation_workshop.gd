extends SceneTree
const Catalog=preload("res://addons/animation_workshop/catalog.gd")
var panel:Catalog
func _initialize():start.call_deferred()
func start():
 var args:=OS.get_cmdline_user_args()
 if "--game" in args:
  var index:=args.find("--game");var library:=load(args[index+1]) as AnimationLibrary
  var world:Node=(load("res://scenes/landscape_compact.tscn") as PackedScene).instantiate();root.add_child(world);current_scene=world
  while not world.get("_startup_complete"):
   await process_frame
  var players:=world.find_children("*","CharacterBody3D",true,false)
  for player in players:
   if player.has_method("apply_animation_profile"):
    var applied:bool=player.apply_animation_profile(library);print("WORKSHOP_GAME_APPLY ",applied)
    var layer:=CanvasLayer.new();root.add_child(layer);var box:=VBoxContainer.new();box.position=Vector2(24,65);layer.add_child(box)
    var title:=Label.new();title.text="Мастерская · игровой код анимаций / мир из checkpoint";box.add_child(title)
    for id in library.get_animation_list():
     var data:Dictionary=preload("res://addons/animation_workshop/action.gd").settings(library.get_animation(id))
     if data.is_empty():continue
     var button:=Button.new();button.text=data.title;button.pressed.connect(func():print(player.play_assigned_animation(id)));box.add_child(button)
    return
  push_error("Не найден действующий игрок Ember");return
 root.size=Vector2i(1480,920);root.title="Анимации · общая мастерская"
 panel=Catalog.new();root.add_child(panel);panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 panel.game_requested.connect(func(library):
  var path:="user://animation-workshop/game-preview.tres";DirAccess.make_dir_recursive_absolute(path.get_base_dir());ResourceSaver.save(library,path)
  OS.create_process("powershell.exe",PackedStringArray(["-NoProfile","-ExecutionPolicy","Bypass","-File",ProjectSettings.globalize_path("res://tools/animation_workshop_review.ps1"),"-Library",ProjectSettings.globalize_path(path)])))
 if "--shot" in args:
  await create_timer(3).timeout
  if "--character" in args:
   var wanted:=args[args.find("--character")+1]
   for index in panel.paths.size():
    if panel.paths[index].get_file().get_basename()==wanted:panel._choose_library(index)
  panel.picked="wave";panel._refresh();panel.stage.set_context(&"walk");panel.stage.assignments.play(&"staff_draw")
  await create_timer(1.4).timeout;panel.play_selected();await create_timer(.7).timeout
  await process_frame
  root.get_texture().get_image().save_png(args[args.find("--shot")+1]);quit()
