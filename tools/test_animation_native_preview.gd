extends SceneTree

const Catalog := preload("res://addons/ember_animation/ember_animation_catalog.gd")
const SET := "res://content/animation_workshop/review/mira.tres"
const HOSHI := "res://content/animation_workshop/hoshi.tres"
const MANA := "res://content/animation_workshop/mana.tres"
const WITCH := "res://assets/local_characters/hoshi/mira_witch_avatar.scn"

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var panel := Catalog.new()
	root.add_child(panel)
	panel._set_actor_mode(false)
	var dock := Control.new()
	root.add_child(dock)
	panel.reparent(dock)
	if not is_instance_valid(panel.history):
		fail("Restoring the editor dock released the library history")
		return
	var index := panel.paths.find(SET)
	if index < 0:
		fail("Missing local Mira review set")
		return
	var portable := panel.library
	var witch := model_index(panel, WITCH)
	if witch < 0 or panel._review != null or not panel._review_models.visible:
		fail("The model selector depends on the native library")
		return
	# Model first: select the witch in the portable library, then choose the
	# native source. The selected model stays in place.
	panel._select_model(witch)
	if panel._portable_preview == null:
		fail("Portable library did not play on a registered game model: " + panel.feedback.text)
		return
	panel._choose_library(index)
	if panel._review == null or panel._review_model_id != "Хоши · ведьмочка":
		fail(panel.feedback.text)
		return
	var original_sha := FileAccess.get_sha256(panel._review.library_path)
	var requests := []
	panel.review_requested.connect(func(path, model): requests.append([path, model]))
	for clip_id in [&"walk_adventure_stowed", &"staff_draw_transition"]:
		for i in panel.clips.item_count:
			if panel.clips.get_item_metadata(i).id == clip_id and panel.clips.get_item_metadata(i).path == SET:
				panel._pick(i)
				break
		var at := panel._timeline.duration * 0.37
		panel._seek_clip(at)
		panel.yaw = PI / 2
		panel._camera()
		var orbit := Vector3(panel.yaw, panel._orbit_pitch, panel.distance)
		var pan := panel._camera_pan
		var source := panel._review_source.get_animation(clip_id)
		var compatible := PackedInt32Array()
		for scene in panel._review.model_catalog.entries.values():
			compatible.append(model_index(panel, scene))
		for i in compatible:
			panel._select_model(i)
			await process_frame
			var motion: AnimationPlayer = panel._review_motion
			var clip := motion.get_animation(clip_id)
			var model_id: String = panel._review.model_catalog.title_for(panel._review_models.get_item_metadata(i))
			if panel._review_models.get_item_metadata(i) == Catalog.ActorAnimations.MIRA_MODEL:
				var volume := panel._review_skeleton.get_node_or_null("MiraWristVolume")
				if volume == null or volume.get_script() != Catalog.WristVolume:
					fail("Mira's animation preview did not load the gameplay wrist modifier")
					return
			if motion.assigned_animation != clip_id or not is_equal_approx(motion.current_animation_position, at) or motion.is_playing() or Vector3(panel.yaw, panel._orbit_pitch, panel.distance) != orbit or panel._camera_pan != pan or panel._review_model_id != model_id:
				fail("Model switch lost clip, time, playback or camera: " + model_id)
				return
			if clip.get_track_count() != source.get_track_count() or clip.get_marker_names() != source.get_marker_names():
				fail("Model switch changed the partial animation mask or lost markers")
				return
			panel._preview_game()
			if requests.back() != [SET, model_id]:
				fail("Game preview received a different model")
				return
			print("NATIVE_PREVIEW ", model_id, " ", clip_id, " ", motion.current_animation_position)
		panel._toggle_transport()
		panel._select_model(compatible[0])
		if not panel._review_motion.is_playing() or not is_equal_approx(panel._review_motion.current_animation_position, at):
			fail("Switch during playback did not resume the same frame")
			return
	if FileAccess.get_sha256(panel._review.library_path) != original_sha:
		fail("Live source changed during review")
		return
	panel._choose_library(panel.paths.find(HOSHI))
	if panel._review != null or panel.library != portable or panel._portable_preview == null:
		fail("Returning from game clips lost the portable library")
		return
	# Library first: retain the source and active layer when swapping two
	# portable character profiles, then test the same model in a second library.
	panel._select_model(0)
	panel.picked = "wave"
	panel.play_selected()
	panel.stage.assignments.actions[0].seconds = 0.19
	var mana_scene: String = panel.Profile.read(load(MANA) as AnimationLibrary).scene
	panel._select_model(model_index(panel, mana_scene))
	var preview := panel._portable_preview
	if preview == null or panel.library != portable or panel.picked != "wave" or not is_equal_approx(preview.assignments.actions[0].seconds, 0.19):
		fail("Portable model switch did not preserve the source and partial action")
		return
	var games: Array[String] = []
	panel.game_requested.connect(func(source): games.append(panel.Profile.read(source).scene))
	panel._preview_game()
	if games != [mana_scene] or panel.Profile.read(panel.library).scene == mana_scene:
		fail("Game did not receive the adapted model independently of the source")
		return
	panel._choose_library(panel.paths.find(MANA))
	if panel._model_choice != mana_scene or panel._portable_preview != null or panel.Profile.read(panel.library).scene != mana_scene:
		fail("Choosing Mana's library did not keep the independently selected Mana model")
		return
	panel._choose_library(panel.paths.find(SET))
	if panel._review == null or panel._review_motion != null or panel._model_choice != mana_scene or panel._preview_error.is_empty():
		fail("Unsupported native/model pair silently changed the selected model")
		return
	print("ANIMATION_NATIVE_PREVIEW_PASS")
	quit()

func model_index(panel: Catalog, path: String) -> int:
	for index in panel._review_models.item_count:
		if panel._review_models.get_item_metadata(index) == path: return index
	return -1

func fail(message: String) -> void:
	push_error(message)
	quit(1)
