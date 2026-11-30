extends SceneTree
const Catalog=preload("res://addons/animation_workshop/catalog.gd")
const ReviewSet = preload("res://addons/animation_workshop/review_set.gd")
const AnimalProfile = preload("res://scripts/ember_animal_profile.gd")
const FieldAnimal = preload("res://scripts/ember_field_animal.gd")
const CharacterOutlineControls = preload("res://tools/ember_character_outline_controls.gd")
var panel:Catalog
func _initialize():start.call_deferred()
func start():
 var args:=OS.get_cmdline_user_args()
 if "--actor-animation-review" in args:
  var index := args.find("--actor-animation-review")
  var actor := args[index + 1] if args.size() > index + 1 else "mira"
  var world := await open_review_world("actor-animation-review", actor)
  if world == null:
   quit(1)
  elif actor.begins_with("res://content/animals/"):
   spawn_review_animal(world, actor)
  return
 if "--mira-slots-review" in args:
  var world := await open_review_world("mira-slots-review")
  if world == null:
   push_error("Не удалось открыть остров для проверки слотов Миры.")
   quit(1)
  return
 if "--native-animation-review" in args:
  var index := args.find("--native-animation-review")
  if args.size() <= index + 2:
   push_error("Для игровой проверки нужны библиотека и облик.")
   quit(1)
   return
  var session := await open_native_review(args[index + 1], args[index + 2])
  if session.is_empty():
   push_error("Не удалось загрузить игровую проверку анимаций.")
   quit(1)
  else:
   show_native_review(session.player, args[index + 2])
  return
 if "--game" in args:
  var index := args.find("--game")
  var library := load(args[index + 1]) as AnimationLibrary if args.size() > index + 1 else null
  var session := await open_profile_review(library)
  if session.is_empty():
   push_error("Не удалось применить модель и библиотеку на игровой карте.")
   quit(1)
  else:
   show_profile_review(session.player, library)
  return
 root.size=Vector2i(1480,920);root.title="Анимации · общая мастерская"
 panel=Catalog.new();root.add_child(panel);panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 panel.game_requested.connect(func(library):
  var path:="user://animation-workshop/game-preview.tres";DirAccess.make_dir_recursive_absolute(path.get_base_dir());ResourceSaver.save(library,path)
  OS.create_process(OS.get_executable_path(), PackedStringArray(["--path", ProjectSettings.globalize_path("res://"), "--script", "res://tools/animation_workshop.gd", "--", "--animation-review", "--game", path])))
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

func open_native_review(set_path: String, model_id: String) -> Dictionary:
 var prepared := prepare_native_model(set_path, model_id)
 if prepared.is_empty(): return {}
 var world := await open_review_world("native-game-review")
 if world == null: return {}
 var player: CharacterBody3D = world.get("_player")
 if not is_instance_valid(player) or not player.install_mira_review_model(prepared.clips, prepared.model): return {}
 return {"player": player, "world": world}

func open_profile_review(library: AnimationLibrary) -> Dictionary:
 if library == null: return {}
 var model: String = preload("res://addons/animation_workshop/profile.gd").read(library).get("scene","")
 var record := preload("res://scripts/ember_character_library.gd").by_model(model)
 var hero: String = record.id if record.get("kind","") == "hero" else "mira"
 var world := await open_review_world("profile-game-review",hero)
 if world == null: return {}
 var player: CharacterBody3D = world.get("_player")
 if not is_instance_valid(player) or not player.apply_animation_profile(library): return {}
 return {"player": player, "world": world}

func open_review_world(folder: String, actor := "mira") -> Node:
 var progress := root.get_node_or_null("EmberExploreProgress") as EmberExploreState
 var lead := "protagonist" if actor == "protagonist" else "mira"
 if progress != null:
  progress.set_meta("world_canvas_storage_root", "user://animation-workshop".path_join(folder))
  progress.persistence_enabled = false
  progress.restore_enabled = false
  progress.set_active_hero_ids(["protagonist", "mira"], false)
  progress.set_exploration_leader(lead)
 var scene := load(ProjectSettings.get_setting("application/run/main_scene")) as PackedScene
 if scene == null: return null
 var world := scene.instantiate()
 root.add_child(world)
 current_scene = world
 var deadline := Time.get_ticks_msec() + 150000
 var map := world.get_node_or_null("Map") as EmberMapLoader
 while Time.get_ticks_msec() < deadline:
  await process_frame
  var prepared: bool = not world.has_method("is_world_preparation_complete") or world.is_world_preparation_complete()
  if prepared and is_instance_valid(world.get("_player")) and (map == null or not map._native_terrain_loading):
   # The map initializes its own starting party during loading.
   if progress != null:
    progress.set_active_hero_ids(["protagonist","mira"],false)
    if not progress.set_exploration_leader(lead):return null
    var preview_player=world.get("_player")
    if preview_player.controlled_hero_id!=lead:preview_player._on_exploration_leader_changed(lead)
   return world
 return null

func spawn_review_animal(world: Node, path: String) -> Node:
 var profile := load(path) as AnimalProfile if ResourceLoader.exists(path) else null
 if profile == null or profile.model == null: return null
 var player := world.get("_player") as EmberPlayer
 if player == null: return null
 var animal := FieldAnimal.new()
 animal.name = "AnimationReviewAnimal"
 animal.profile = profile
 var visual := Node3D.new()
 visual.name = "Visual"
 animal.add_child(visual)
 animal.position = player.global_position + player.interaction_forward() * player.tile_size * 1.6
 world.add_child(animal)
 return animal

func show_profile_review(player: CharacterBody3D, library: AnimationLibrary) -> void:
 var layer := CanvasLayer.new()
 root.add_child(layer)
 var box := VBoxContainer.new()
 box.position = Vector2(24, 88)
 layer.add_child(box)
 add_shader_controls(box, player)
 for id in library.get_animation_list():
  var data := Catalog.Action.settings(library.get_animation(id))
  if data.is_empty(): continue
  var button := Button.new()
  button.text = data.title
  button.focus_mode = Control.FOCUS_NONE
  button.pressed.connect(func():print(player.play_assigned_animation(id)))
  box.add_child(button)

func prepare_native_model(set_path: String, model_id: String) -> Dictionary:
 var review := load(set_path) as ReviewSet
 if review == null: return {}
 var model := review.load_model(model_id)
 var source := review.load_library()
 if source == null or model == null: return {}
 var rig := model.instantiate()
 var skeleton := ReviewSet.skeleton_in(rig)
 var player_node := rig.get_node_or_null("Motion") as AnimationPlayer
 var animation_root := player_node.get_node_or_null(player_node.root_node) if player_node != null else null
 var clips := review.library_for(model_id, source, skeleton, animation_root.get_path_to(skeleton)) if skeleton != null and animation_root != null else null
 rig.free()
 return {"model": model, "clips": clips} if clips != null else {}

func show_native_review(player: CharacterBody3D, model_id: String) -> void:
 root.title = "Проверка анимаций · " + model_id
 var layer := CanvasLayer.new()
 layer.layer = 15
 root.add_child(layer)
 var panel := PanelContainer.new()
 panel.position = Vector2(24, 88)
 layer.add_child(panel)
 var box := VBoxContainer.new()
 box.mouse_filter = Control.MOUSE_FILTER_PASS
 panel.add_child(box)
 var title := Label.new()
 title.text = model_id
 box.add_child(title)
 add_shader_controls(box, player)
 for control in [[true, "Достать посох"], [false, "Убрать посох"]]:
  var button := Button.new()
  button.text = control[1]
  button.focus_mode = Control.FOCUS_NONE
  button.pressed.connect(func():
   var visual: Node3D = player.get("_mira_visual")
   if is_instance_valid(visual): visual.review_staff_transition(control[0]))
  box.add_child(button)

func add_shader_controls(box: VBoxContainer, player: CharacterBody3D) -> void:
 var appearance := player.get("_hoshi_visual") as CharacterOutlineControls.Visual
 if is_instance_valid(appearance) and appearance.can_edit_character_outline():
  var controls := CharacterOutlineControls.new()
  controls.name = "CharacterShaderControls"
  box.add_child(controls)
  controls.setup(appearance)
