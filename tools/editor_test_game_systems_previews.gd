@tool
extends "res://tools/editor_test_mechanism_link.gd"

const Status := preload("res://scripts/prototypes/ember_combat_status_rules.gd")


func _ready() -> void:
	if ProjectSettings.globalize_path("res://").contains("/Temp/ember-") and OS.get_environment("EMBER_LIBRARY_PREVIEWS_QA") == "1":
		_run_previews.call_deferred()


func _run_previews() -> void:
	var importer := await _ready_importer()
	if not _check(importer != null, "the editor importer is ready"):
		_end()
		return
	importer._open_game_systems()
	await _frames(5)
	var graph: Control = importer._graph_workspace
	if graph._discard_draft_dialog.visible:
		graph._discard_draft_dialog.confirmed.emit()
		graph._discard_draft_dialog.hide()
		await _frames(5)
	var hub: Control = graph._game_systems_workspace
	if not _check(hub.is_visible_in_tree(), "show the real Game Systems library"):
		_end()
		return
	hub.select_module("item", "apple")
	await _frames(8)
	var stage := hub.find_child("LibraryModelViewport", true, false)
	_check(stage != null and stage._view.own_world_3d and stage._turntable.get_child_count() == 1, "the item card displays the existing world model")
	_check(hub.find_child("LibraryPreviewIcon", true, false) != null, "the item card retains its icon")
	await _capture("item")
	hub.select_module("unit", "mira")
	await _frames(10)
	var clips := hub.find_child("LibraryPreviewClips", true, false) as OptionButton
	_check(hub.find_child("LibraryModelViewport", true, false) != null, "Mira uses the linked ACT model")
	if _check(clips != null and clips.item_count > 1, "the unit preview exposes existing playable animations"):
		var index := (clips.selected + 1) % clips.item_count
		clips.select(index)
		clips.item_selected.emit(index)
		var panel := clips.get_parent().get_parent().get_parent()
		_check(panel._clip_player.current_animation == clips.get_item_metadata(index), "selecting a clip plays it on the preview rig")
		var mixer: AnimationPlayer = panel._clip_player
		var animation_root := mixer.get_node(mixer.root_node)
		for id in mixer.get_animation_list():
			var clip := mixer.get_animation(id)
			for track in clip.get_track_count():
				var path := clip.track_get_path(track)
				_check(path.get_name_count() == 0 or animation_root.has_node(NodePath(path.get_concatenated_names())),
					"clip uses only nodes present on the preview model")
	await _capture("unit")
	hub.select_module("effect", "apply_frozen")
	await _frames(8)
	_check(hub.find_child("LibraryModelViewport", true, false) == null, "moving to effects releases the model viewport")
	var preview: Control = hub.find_child("LibraryEffectPreview", true, false)
	if _check(preview != null, "show the effect cards"):
		var badge := str(Status.definition("frozen").name)
		_check(not _contains(preview._result.get_child(0), badge) and _contains(preview._result.get_child(1), badge),
			"the real effect rule places the Frozen badge only in the after card")
	await _capture("effect")
	if preview != null:
		var conditioned := preview._effect.duplicate() as EmberCombatEffectResource
		conditioned.target_required_status_ids = PackedStringArray(["wet"])
		preview._effect = conditioned
		preview.refresh()
		_check(preview._conditions.visible and _contains(preview._result.get_child(1), "Заморозка"), "prepared conditions allow the effect")
		preview._conditions.button_pressed = false
		_check("Эффект пропущен" in preview._note.text and not _contains(preview._result.get_child(1), "Заморозка"), "disabling conditions uses the existing skip rule")
	hub.select_module("effect", "restore_major_hp")
	var heal: Control = hub.find_child("LibraryEffectPreview", true, false)
	_check(heal != null and _contains(heal._result.get_child(0), "6 / 20 HP")
		and _contains(heal._result.get_child(1), "18 / 20 HP"), "the same preview shows actual healing")
	hub.select_module("effect", "push_medium")
	var push: Control = hub.find_child("LibraryEffectPreview", true, false)
	if _check(push != null, "show the push preview"):
		var before: Node = push._result.get_child(0).get_child(0).get_child(1)
		var after: Node = push._result.get_child(1).get_child(0).get_child(1)
		_check(before.get_child(5).text == "Цель" and after.get_child(6).text == "Цель", "the combat rule moves the target one cell")
	await _check_live_combat_drafts(hub)
	await _check_3d_combat_replay(hub)
	hub.select_module("parameter", "element")
	var edit := hub.find_child("GameSystemsEditDraft", true, false) as Button
	if _check(edit != null, "the parameter card still opens the existing draft"):
		edit.pressed.emit()
		await _frames(5)
		_check(hub.find_child("ParameterEffectViewport", true, false) != null, "the original parameter preview still renders")
	hub.discard_changes()
	hub.select_module("lab")
	EditorInterface.set_main_screen_editor("3D")
	await _frames(12)
	var deadline := Time.get_ticks_msec() + 25000
	while EditorInterface.get_resource_filesystem().is_scanning() and Time.get_ticks_msec() < deadline:
		await _frames(6)
	_end()


func _check_live_combat_drafts(hub: Control) -> void:
	hub.select_module("action", "frost_line")
	hub.begin_edit()
	await _frames(5)
	var stage := hub.find_child("DraftCombatPreview", true, false)
	if _check(stage != null and stage.is_visible_in_tree() and stage._trial.frames.size() == 3,
		"the native draft shows the live action preview"):
		var screen := (hub.get_parent().get_parent() as Control).get_global_rect()
		var panel: Rect2 = hub._draft_preview_scroll.get_global_rect()
		_check(panel.end.x <= screen.end.x + 2.0, "the entire preview column fits inside the editor: %s / %s" % [panel, screen])
		_check(panel.position.y > hub._draft_editor.global_position.y if hub._detail_split.vertical
			else panel.position.x > hub._draft_editor.global_position.x, "preview follows the actual editor width")
		var length := hub.find_child("DraftField_area_size", true, false) as SpinBox
		length.value = 5
		await _frames(3)
		_check(stage._trial.frames.front().zone.size() == 5 and hub.has_unsaved_changes(),
			"editing an unsaved value updates the actual combat plan")
		await _capture("live-action")
	hub.discard_changes()
	hub.select_module("effect", "apply_frozen")
	hub.begin_edit()
	await _frames(5)
	stage = hub.find_child("DraftCombatPreview", true, false)
	if _check(stage != null and stage._frame.state.units.target.statuses.has("frozen"),
			"the native effect draft uses the same live preview"):
		var duration := hub.find_child("DraftField_status_duration", true, false) as SpinBox
		duration.value = 4
		await _frames(3)
		stage._next.pressed.emit()
		_check(Status.remaining(stage._frame.state.units.target.statuses.get("frozen", 0)) == 3,
			"the status uses the draft duration and ticks in the native panel")
		await _capture("live-effect")
	hub.discard_changes()


func _check_3d_combat_replay(hub: Control) -> void:
	hub.select_module("effect", "push_medium")
	hub.begin_edit()
	await _frames(4)
	var preview := hub.find_child("DraftCombatPreview", true, false)
	if not _check(preview != null, "the push effect opens in the draft preview"): return
	var toggle := preview.find_child("CombatDraftToggle3D", true, false) as CheckButton
	toggle.button_pressed = true
	await _frames(4)
	var stage := preview.find_child("CombatDraftArena3D", true, false)
	if not _check(stage != null and stage._viewport.own_world_3d and stage._arena.authoring_replay,
		"the native combat arena uses an isolated viewport"): return
	var at_impact: Vector3 = stage._arena._unit_roots.target.position
	preview._play.pressed.emit()
	var at_start: Vector3 = stage._arena._unit_roots.target.position
	_check(at_start.distance_to(at_impact) > 0.9, "the 3D replay reset the pushed target")
	await get_tree().create_timer(1.35).timeout
	_check(stage._arena._unit_roots.target.position.distance_to(at_impact) < 0.02,
		"the 3D replay finishes the actual displacement")
	_check(stage._arena._unit_roots.target.has_node("CombatVisual"), "the preview uses the referenced combat model")
	await _capture("combat-3d")
	toggle.button_pressed = false
	_check(not stage.visible and preview._board.visible, "switching back shows the same 2D probe")
	hub.discard_changes()


func _contains(root: Node, fragment: String) -> bool:
	for label: Label in root.find_children("*", "Label", true, false):
		if fragment in label.text: return true
	return false


func _capture(label: String) -> void:
	var directory := OS.get_environment("EMBER_LIBRARY_PREVIEWS_CAPTURE")
	if directory.is_empty(): return
	await RenderingServer.frame_post_draw
	var image := EditorInterface.get_base_control().get_viewport().get_texture().get_image()
	if image != null: image.save_png(directory.path_join("library-preview-" + label + ".png"))


func _end() -> void:
	if _errors.is_empty(): print("LIBRARY_PREVIEWS PASS: item model and icon, Mira clips, Frozen, healing, push, live combat drafts and parameter stage")
	get_tree().quit(0 if _errors.is_empty() else 1)
