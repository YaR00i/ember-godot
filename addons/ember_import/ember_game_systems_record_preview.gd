@tool
extends PanelContainer
## Presents the actual model and icon already linked to a library record.

const Stage := preload("res://addons/ember_import/ember_item_effect_preview.gd")
const Palette := preload("res://addons/ember_import/ember_voxel_workshop_theme.gd")
const Icons := preload("res://scripts/ember_item_visuals.gd")
const Characters := preload("res://scripts/ember_character_library.gd")
const Animations := preload("res://scripts/ember_actor_animations.gd")
const Appearance := preload("res://addons/ember_animation/act_preview_bridge.gd")
const FieldHost := preload("res://scripts/ember_field_encounter.gd")
const Definition := preload("res://scripts/ember_item_parameter_resource.gd")

var _clip_player: AnimationPlayer
var _stage: Control


func setup_item(data: Dictionary) -> void:
	if not is_inside_tree(): return
	var body := _body(Icons.icon_texture(str(data.get("iconId", ""))))
	var path := str(data.get("worldScene", ""))
	var model := _instance(path)
	if model == null:
		_message(body, "У предмета пока нет 3D-модели.")
		return
	_show_model(body, model)


func setup_unit(unit: EmberCombatUnitResource, scene: Node) -> void:
	if not is_inside_tree(): return
	var body := _body(unit.portrait)
	var entry := Characters.read(unit.unit_id)
	var path := str(entry.get("model", ""))
	if path.is_empty(): path = _placed_model(scene, unit.unit_id)
	var model := _instance(path)
	if model == null:
		_message(body, "3D-модель появится здесь, когда у бойца будет облик в каталоге персонажей или в открытой сцене встречи.")
		return
	if path == entry.get("model", ""):
		var appearance := Appearance.load_visual(Characters.appearance_path(unit.unit_id))
		if appearance != null and not Appearance.attach(model, appearance, null, [], entry.get("appearance_parts", {}).keys()):
			appearance.free()
	else:
		Appearance.apply_native(model, path)
	_show_model(body, model)
	_clip_player = Animations.player_in(model)
	if _clip_player == null: return
	if path == entry.get("model", ""):
		var stock := Animations.library_for({"library": entry.get("stock", "")}) if not str(entry.get("stock", "")).is_empty() else null
		if stock != null:
			var skeletons := model.find_children("*", "Skeleton3D", true, false)
			if not skeletons.is_empty(): stock = Animations.apply_human(stock, _clip_player, skeletons[0], unit.unit_id)
			if _clip_player.has_animation_library(&""): _clip_player.remove_animation_library(&"")
			_clip_player.add_animation_library(&"", stock)
	_prepare_preview_clips()
	_add_clips(body)


func _body(icon: Texture2D) -> VBoxContainer:
	add_theme_stylebox_override("panel", Palette._box(Palette.SURFACE, Palette.BORDER, 8))
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	add_child(body)
	if icon != null:
		var row := HBoxContainer.new()
		body.add_child(row)
		var image := TextureRect.new()
		image.name = "LibraryPreviewIcon"
		image.texture = icon
		image.custom_minimum_size = Vector2(56, 56)
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(image)
		var caption := Label.new()
		caption.text = "Внешний вид"
		caption.add_theme_font_size_override("font_size", 18)
		row.add_child(caption)
	return body


func _instance(path: String) -> Node3D:
	if path.is_empty() or not ResourceLoader.exists(path, "PackedScene"): return null
	var packed := load(path) as PackedScene
	return packed.instantiate() as Node3D if packed != null and Definition._scene_is_3d(packed) else null


func _show_model(body: VBoxContainer, model: Node3D) -> void:
	_stage = Stage.new()
	_stage.sample_sphere = false
	body.add_child(_stage)
	_stage.name = "LibraryModelViewport"
	_stage.show_model(model)
	_message(body, "Перетаскивание поворачивает модель · колесо меняет масштаб")


func _placed_model(scene: Node, unit_id: String) -> String:
	if scene == null: return ""
	for host in scene.find_children("*", "Node3D", true, false):
		if host.get_script() != FieldHost: continue
		var model := host.unit_visual_scenes.get(unit_id) as PackedScene
		if model != null: return model.resource_path
	return ""


func _prepare_preview_clips() -> void:
	var root := _clip_player.get_node_or_null(_clip_player.root_node)
	if root == null: return
	_clip_player.stop()
	for library_id in _clip_player.get_animation_library_list():
		var original := _clip_player.get_animation_library(library_id)
		var preview := AnimationLibrary.new()
		for id in original.get_animation_list():
			var source := original.get_animation(id)
			var clip := source
			for index in range(source.get_track_count() - 1, -1, -1):
				var path := source.track_get_path(index)
				var target := root if path.get_name_count() == 0 else root.get_node_or_null(NodePath(path.get_concatenated_names()))
				if target != null and source.track_get_type(index) != Animation.TYPE_METHOD: continue
				if clip == source: clip = source.duplicate() as Animation
				clip.remove_track(index)
			if clip.get_track_count() > 0: preview.add_animation(id, clip)
		_clip_player.remove_animation_library(library_id)
		_clip_player.add_animation_library(library_id, preview)


func _add_clips(body: VBoxContainer) -> void:
	var controls := HFlowContainer.new()
	body.add_child(controls)
	var clips := OptionButton.new()
	clips.name = "LibraryPreviewClips"
	clips.fit_to_longest_item = false
	clips.custom_minimum_size.x = 175
	var neutral := 0
	for id in _clip_player.get_animation_list():
		if id.get_file() == "RESET": continue
		if id.get_file() == "idle": neutral = clips.item_count
		clips.add_item(id.get_file().replace("_", " "))
		clips.set_item_metadata(clips.item_count - 1, id)
	if clips.item_count == 0:
		controls.queue_free()
		return
	controls.add_child(clips)
	var restart := Button.new()
	restart.text = "Проиграть"
	restart.name = "LibraryPreviewPlayClip"
	controls.add_child(restart)
	var play := func(index: int):
		_clip_player.stop()
		_clip_player.play(clips.get_item_metadata(index))
	clips.item_selected.connect(play)
	restart.pressed.connect(func(): play.call(clips.selected))
	clips.select(neutral)
	play.call(neutral)


func _message(body: VBoxContainer, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", Palette.MUTED)
	body.add_child(label)
