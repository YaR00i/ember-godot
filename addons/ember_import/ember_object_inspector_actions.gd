@tool
class_name EmberObjectInspectorActions
extends RefCounted
## The single mutation path for scene-owned EmberInteract nodes. Editor actions
## use EditorUndoRedoManager; headless tests exercise the same methods with UndoRedo.

const ActionScriptStore = preload("res://addons/ember_import/ember_action_script_store.gd")
const DialogueStore = preload("res://addons/ember_import/ember_dialogue_store.gd")
const ShopStore = preload("res://addons/ember_import/ember_shop_store.gd")
const ItemStore = preload("res://addons/ember_import/ember_item_store.gd")
const QuestStore = preload("res://addons/ember_import/ember_quest_store.gd")
const StoryAuthoring = preload("res://addons/ember_import/ember_story_authoring.gd")
const VoxelModelStore = preload("res://addons/ember_import/ember_voxel_model_store.gd")

signal scene_binding_changed
const MechanismWire := preload("res://addons/ember_import/ember_mechanism_wire_geometry.gd")
signal voxel_model_changed(model_id: String)

var _undo_redo: Object


func configure(undo_redo: Object) -> void:
	_undo_redo = undo_redo


func create_story_scene(root: Node3D, values: Dictionary) -> Dictionary:
	if _undo_redo == null:
		return {"ok": false, "error": "История редактора не подключена"}
	var built := StoryAuthoring.build(root, values)
	if not built.ok:
		return built
	var assembly: Node = built.node
	# Capture only authored nodes before ready() builds transient dialogue controls.
	var authored: Array[Node] = [assembly]
	authored.append_array(assembly.find_children("*", "Node", true, false))
	_create_action("Создать сценку «%s»" % str(values.get("title", "")), root)
	_add_do_method("_attach_story_scene", [root, assembly, authored])
	_add_do_reference(assembly)
	_add_undo_method("_detach_story_scene", [assembly])
	_commit_action()
	return built


func _attach_story_scene(root: Node, assembly: Node, authored: Array[Node]) -> void:
	root.add_child(assembly)
	for node in authored:
		node.owner = root
	scene_binding_changed.emit()


func _detach_story_scene(assembly: Node) -> void:
	if assembly.get_parent() != null:
		assembly.get_parent().remove_child(assembly)
	scene_binding_changed.emit()


func save(prop: EmberVoxelProp, values: Dictionary, root_override: Node = null) -> bool:
	var root := root_override if root_override != null else EditorInterface.get_edited_scene_root()
	if not _valid_target(root, prop) or _undo_redo == null:
		return false
	var normalized := EmberSceneAuthoring.normalized_interact_values(values)
	var interact := prop.get_node_or_null("Interact") as EmberInteract
	if interact == null:
		return _add(root, prop, normalized)
	return _edit(root, prop, interact, normalized)


func remove(prop: EmberVoxelProp, root_override: Node = null) -> bool:
	var root := root_override if root_override != null else EditorInterface.get_edited_scene_root()
	if not _valid_target(root, prop) or _undo_redo == null:
		return false
	var interact := prop.get_node_or_null("Interact") as EmberInteract
	if interact == null:
		return false
	_create_action("Удалить Ember Interact", root)
	_add_do_method("_detach", [prop, interact])
	_add_undo_method("_attach", [root, prop, interact])
	_add_undo_reference(interact)
	_commit_action()
	return true


func save_chain(
	prop: EmberVoxelProp,
	document: Dictionary,
	root_override: Node = null,
	quest_document: Dictionary = {},
) -> bool:
	var root := root_override if root_override != null else EditorInterface.get_edited_scene_root()
	if not _valid_target(root, prop) or _undo_redo == null:
		return false
	var requested_quest_id := str(document.get("_editorQuestId", "")).strip_edges()
	var quest_to_write: Dictionary = {}
	var previous_quest_snapshot: Dictionary = {}
	if not quest_document.is_empty():
		quest_to_write = QuestStore.normalized_document(quest_document)
		if (
			not QuestStore.validation_errors(quest_to_write).is_empty()
			or str(quest_to_write.get("id", "")) != requested_quest_id
		):
			return false
		previous_quest_snapshot = QuestStore.snapshot(requested_quest_id)
	var persisted_document := document.duplicate(true)
	persisted_document.erase("_editorQuestId")
	var normalized_document := ActionScriptStore.normalized_document(persisted_document)
	if not ActionScriptStore.validation_errors(normalized_document).is_empty():
		return false
	var script_id := str(normalized_document.get("id", ""))
	var previous_snapshot := ActionScriptStore.snapshot(script_id)
	var interact := prop.get_node_or_null("Interact") as EmberInteract
	if interact == null:
		var map := _map_owner(prop)
		var tile_size := map.imported_tile_size if map != null and map.imported_tile_size > 0.0 else 16.0
		interact = EmberSceneAuthoring.make_interact({
			"kind": "quest_marker" if not requested_quest_id.is_empty() else "trigger",
			"script_id": script_id,
			"quest_id": requested_quest_id,
			"note": "Godot action-chain trigger",
		}, tile_size)
		_create_action("Создать Ember триггер с цепочкой", root)
		_add_optional_quest_do(quest_to_write)
		_add_do_method("_write_chain", [normalized_document])
		_add_do_method("_attach", [root, prop, interact])
		_add_do_reference(interact)
		_add_undo_method("_detach", [prop, interact])
		_add_undo_method("_restore_chain", [previous_snapshot])
		_add_optional_quest_undo(previous_quest_snapshot)
		_add_undo_reference(interact)
		_commit_action()
		return true
	if interact.kind not in ["talk", "shop", "trigger", "custom", "quest_marker"]:
		return false
	var previous_values := EmberSceneAuthoring.interact_values(interact)
	var next_values := previous_values.duplicate(true)
	if interact.kind == "quest_marker":
		if not requested_quest_id.is_empty() and not QuestStore.document(requested_quest_id).is_empty():
			next_values["quest_id"] = requested_quest_id
		elif str(next_values.get("quest_id", "")).is_empty():
			var legacy_quest := QuestStore.document_for_status_flag(interact.script_id)
			if not legacy_quest.is_empty():
				next_values["quest_id"] = str(legacy_quest.get("id", ""))
	next_values["script_id"] = script_id
	next_values = EmberSceneAuthoring.normalized_interact_values(next_values)
	_create_action("Сохранить Ember цепочку", root)
	_add_optional_quest_do(quest_to_write)
	_add_do_method("_write_chain", [normalized_document])
	for field in EmberSceneAuthoring.INTERACT_FIELDS:
		_add_do_property(interact, field, next_values.get(field, ""))
	for field in EmberSceneAuthoring.INTERACT_FIELDS:
		_add_undo_property(interact, field, previous_values.get(field, ""))
	_add_undo_method("_restore_chain", [previous_snapshot])
	_add_optional_quest_undo(previous_quest_snapshot)
	_add_do_method("_refresh", [prop])
	_add_undo_method("_refresh", [prop])
	_commit_action()
	return true


func bind_quest_event(
	target: Node,
	event_token: String,
	root_override: Node = null,
	quest_document: Dictionary = {},
) -> bool:
	## Guided Quest Flow binding. The editor-only event token is compiled into
	## the existing set_flag runtime action, then saved through save_chain() or
	## save_standalone_chain() so scene fields + Resource share one Undo action.
	var root := root_override if root_override != null else EditorInterface.get_edited_scene_root()
	if root == null or _undo_redo == null or not is_instance_valid(target):
		return false
	if EmberObjectInspectorModel.quest_conversation_target(target) != null:
		return false
	var quest_id := QuestStore.quest_id_for_event(event_token)
	var event_step := (
		QuestStore.action_for_event_in_document(event_token, quest_document)
		if not quest_document.is_empty()
		else QuestStore.action_for_event(event_token)
	)
	if event_step.is_empty() or quest_id.is_empty():
		return false
	if (
		not quest_document.is_empty()
		and not QuestStore.validation_errors(quest_document).is_empty()
	):
		return false
	var prop := target as EmberVoxelProp
	var interact := target as EmberInteract
	if prop == null and interact != null:
		prop = EmberObjectInspectorModel.voxel_owner(interact)
	if prop != null:
		if not _valid_target(root, prop):
			return false
		interact = prop.get_node_or_null("Interact") as EmberInteract
	elif not _valid_standalone(root, interact):
		return false
	var existing_id := interact.resolved_action_script_id().strip_edges() if interact != null else ""
	var document := ActionScriptStore.document(existing_id)
	if document.is_empty():
		var source_id := _quest_binding_source_id(prop if prop != null else interact)
		var script_id := _available_action_id(ActionScriptStore.suggested_id(source_id))
		document = {
			"id": script_id,
			"nameRu": "События задания · %s" % _quest_binding_label(prop if prop != null else interact),
			"steps": [],
		}
	else:
		document = ActionScriptStore.normalized_document(document)
	var steps: Array = document.get("steps", []).duplicate(true)
	if not _contains_action_step(steps, event_step):
		var insert_at := steps.size()
		if not steps.is_empty() and str((steps[-1] as Dictionary).get("type", "")) == "change_map":
			insert_at -= 1
		steps.insert(insert_at, event_step.duplicate(true))
	document["steps"] = steps
	document["_editorQuestId"] = quest_id
	return (
		save_chain(prop, document, root, quest_document)
		if prop != null
		else save_standalone_chain(interact, document, root, quest_document)
	)


func transfer_quest_conversation(root: Node, source: Node, target: Node, quest_id: String) -> bool:
	if root == null or _undo_redo == null or not is_instance_valid(source) or not is_instance_valid(target):
		return false
	if EmberQuestCatalog.definition(quest_id).is_empty():
		return false
	var from := EmberObjectInspectorModel.quest_conversation_target(source)
	var to := EmberObjectInspectorModel.quest_conversation_target(target)
	if from == null or to == null or from == to or not root.is_ancestor_of(from) or not root.is_ancestor_of(to):
		return false
	if from.quest_id != quest_id or not to.quest_id.is_empty():
		return false
	var settings: Dictionary = from.quest_conversation_settings()
	if from not in EmberObjectInspectorModel.quest_conversation_sources(root, quest_id, to):
		return false
	for key: String in ["available_script_id", "active_fallback_script_id", "completed_script_id", "fallback_script_id"]:
		if not str(settings[key]).is_empty() and not EmberActionScript.queue_for(settings[key]).ok:
			return false
	for route: String in settings.objective_scripts.values():
		if not EmberActionScript.queue_for(route).ok:
			return false
	_create_action("Перенести задание другому NPC", root)
	for property: String in settings:
		_add_undo_property(to, property, to.get(property))
		_add_do_property(to, property, settings[property])
	for property: String in ["quest_id", "objective_scripts", "available_script_id", "active_fallback_script_id", "completed_script_id",
			"condition_flag_id", "condition_value", "fallback_script_id", "one_shot", "completion_flag_id"]:
		_add_undo_property(from, property, settings[property])
		var empty_value: Variant = ""
		match property:
			"objective_scripts": empty_value = {}
			"condition_value": empty_value = null
			"one_shot": empty_value = false
		_add_do_property(from, property, empty_value)
	for area in [from, to]:
		_add_do_method("_refresh_quest_interact", [area])
		_add_undo_method("_refresh_quest_interact", [area])
	_commit_action()
	return true


func bind_quest_conversation(
	target: Node, event_token: String, dialogue_id: String,
	root_override: Node = null, quest_document: Dictionary = {},
	created_npc: Node3D = null, created_position: Vector3 = Vector3.ZERO,
	handover_costs: Dictionary = {},
	choice_outcome: Dictionary = {},
	conversation_options: Dictionary = {},
) -> bool:
	var root := root_override if root_override != null else EditorInterface.get_edited_scene_root()
	if root == null or _undo_redo == null or not is_instance_valid(target):
		return false
	var interact := EmberObjectInspectorModel.quest_conversation_target(target)
	var creating := created_npc != null and created_npc == target and created_npc.get_parent() == null
	if interact == null or (not creating and not root.is_ancestor_of(interact)):
		return false
	var quest_id := QuestStore.quest_id_for_event(event_token)
	var quest := quest_document if not quest_document.is_empty() else QuestStore.document(quest_id)
	if not QuestStore.validation_errors(quest).is_empty() or str(quest.get("id", "")) != quest_id:
		return false
	if not interact.quest_id.is_empty() and interact.quest_id != quest_id:
		return false
	var objective_id := ""
	var objective_text := ""
	for objective in quest.get("objectives", []):
		if QuestStore.event_token(quest_id, "objective", str(objective.id)) == event_token:
			if str(objective.get("progressMode", "flag")) not in ["flag", "handover"]:
				return false
			objective_id = str(objective.id)
			objective_text = str(objective.get("textRu", objective_id))
	var inline_reply := conversation_options.has("text")
	var after_completion := bool(conversation_options.get("after_completion", false))
	if objective_id.is_empty() or (not inline_reply and not DialogueStore.exists(dialogue_id)):
		return false
	var private_dialogue: Dictionary = {}
	var previous_dialogue: Dictionary = {}
	if inline_reply:
		var text := str(conversation_options.text).strip_edges()
		if text.is_empty() or not choice_outcome.is_empty():
			return false
		var base := DialogueStore.suggested_id("%s_%s_%s_line" % [quest_id, "complete" if after_completion else objective_id, _quest_binding_source_id(target)])
		var source := DialogueStore.document(dialogue_id)
		# Reapplying an unchanged generated line does not create extra Resources.
		if not dialogue_id.begins_with(base) or DialogueStore.GraphModel.short_reply_text(source) != text:
			var copy_id := base
			var serial := 2
			while DialogueStore.exists(copy_id):
				copy_id = "%s_%d" % [base, serial]
				serial += 1
			var title := "После задания · %s" % str(interact.get("display_name")) if after_completion else "Реплика · %s · %s" % [quest.get("titleRu", quest_id), objective_text]
			private_dialogue = DialogueStore.GraphModel.short_reply_document(copy_id, title, text)
			if not DialogueStore.graph_validation_errors(private_dialogue).is_empty():
				return false
			previous_dialogue = DialogueStore.snapshot(copy_id)
			dialogue_id = copy_id
	var event_step := QuestStore.action_for_event_in_document(event_token, quest)
	var steps := [{"type": "talk", "dialogueId": dialogue_id}, event_step]
	var goal_handover := str(event_step.get("type", "")) == "handover_quest_items"
	var reminder := bool(conversation_options.get("reminder", false))
	var rewards: Dictionary = conversation_options.get("rewards", {})
	if (reminder or after_completion) and (not rewards.is_empty() or not handover_costs.is_empty() or not choice_outcome.is_empty()):
		return false
	if reminder or after_completion:
		var quest_flags := [str(quest.get("statusFlagId", ""))]
		for objective in quest.get("objectives", []):
			quest_flags.append(str(objective.get("flagId", "")))
		# A reminder must not accidentally complete the goal from inside Dialogue.
		var passive_dialogue := private_dialogue if not private_dialogue.is_empty() else DialogueStore.document(dialogue_id)
		for step in passive_dialogue.get("steps", []):
			if str(step.get("type", "")) == "grant_cinders":
				return false
			if str(step.get("type", "")) == "set_flag" and str(step.get("flag", step.get("flagId", ""))) in quest_flags:
				return false
			for option in step.get("options", []):
				for flag in option.get("setFlags", {}):
					if str(flag) in quest_flags:
						return false
		steps = [{"type": "talk", "dialogueId": dialogue_id}]
	if not choice_outcome.is_empty():
		if goal_handover or not handover_costs.is_empty() or not rewards.is_empty():
			return false
		var source := DialogueStore.document(dialogue_id)
		private_dialogue = DialogueStore.GraphModel.with_quest_choice_outcome(source, choice_outcome, str(event_step.get("flag", "")))
		if private_dialogue.is_empty() or not DialogueStore.GraphModel.validation_errors(private_dialogue).is_empty():
			return false
		if private_dialogue == source:
			private_dialogue = {}
		else:
			var base := DialogueStore.suggested_id("%s_%s_reply" % [_quest_binding_source_id(target), objective_id])
			var copy_id := base
			var serial := 2
			while DialogueStore.exists(copy_id):
				copy_id = "%s_%d" % [base, serial]
				serial += 1
			private_dialogue["id"] = copy_id
			private_dialogue["nameRu"] = "Ответ · %s" % str(interact.get("display_name"))
			previous_dialogue = DialogueStore.snapshot(copy_id)
		steps = [{"type": "talk", "dialogueId": dialogue_id}]
		if not private_dialogue.is_empty():
			steps[0]["dialogueId"] = str(private_dialogue.id)
	if goal_handover and not reminder and not after_completion:
		event_step["rewards"] = rewards.duplicate()
	elif not handover_costs.is_empty() or not rewards.is_empty():
		steps.insert(1, {"type": "exchange_items", "costs": handover_costs.duplicate(), "rewards": rewards.duplicate()})
	var old_routes: Dictionary = interact.get("objective_scripts").duplicate(true)
	var existing := ActionScriptStore.document(str(interact.get("completed_script_id")) if after_completion else str(old_routes.get(objective_id, "")))
	# Reuse an identical route; changed conversations get a private chain so other
	# scene consumers and authored exchange/reward actions are never overwritten.
	var script_id := str(existing.get("id", "")) if existing.get("steps", []) == steps else ""
	if script_id.is_empty():
		script_id = _available_action_id(ActionScriptStore.suggested_id(
			"%s_%s" % [_quest_binding_source_id(target), objective_id]
		))
	var document := ActionScriptStore.normalized_document({
		"id": script_id, "nameRu": "Разговор · %s" % _quest_binding_label(target), "steps": steps,
	})
	var pending_dialogues: Array[String] = []
	if not private_dialogue.is_empty():
		pending_dialogues.append(str(private_dialogue.id))
	if not ActionScriptStore.validation_errors(document, pending_dialogues, quest).is_empty():
		return false
	var next_routes := old_routes.duplicate(true)
	next_routes[objective_id] = script_id
	var previous_chain := ActionScriptStore.snapshot(script_id)
	var previous_quest := QuestStore.snapshot(quest_id)
	_create_action("Создать собеседника цели" if creating else "Назначить разговор цели задания", root)
	if creating:
		_add_do_method("_attach_quest_npc", [root, created_npc, created_position])
		_add_do_reference(created_npc)
	_add_do_method("_write_quest", [QuestStore.normalized_document(quest)])
	if not private_dialogue.is_empty():
		_add_do_method("_write_dialogue_graph", [private_dialogue])
	_add_do_method("_write_chain", [document])
	_add_do_property(interact, "quest_id", quest_id)
	if after_completion:
		_add_do_property(interact, "completed_script_id", script_id)
		_add_undo_property(interact, "completed_script_id", interact.get("completed_script_id"))
	else:
		_add_do_property(interact, "objective_scripts", next_routes)
		_add_undo_property(interact, "objective_scripts", old_routes)
	_add_undo_property(interact, "quest_id", interact.quest_id)
	_add_undo_method("_restore_chain", [previous_chain])
	if not previous_dialogue.is_empty():
		_add_undo_method("_restore_dialogue", [previous_dialogue])
	_add_undo_method("_restore_quest", [previous_quest])
	_add_do_method("_refresh_quest_interact", [interact])
	_add_undo_method("_refresh_quest_interact", [interact])
	if creating:
		_add_undo_method("_detach_quest_npc", [created_npc])
	_commit_action()
	return true


func create_quest_conversation(
	root: Node, world_position: Vector3, display_name: String,
	event_token: String, dialogue_id: String, quest_document: Dictionary,
	handover_costs: Dictionary = {},
	choice_outcome: Dictionary = {},
	conversation_options: Dictionary = {},
) -> Node3D:
	if root == null or _undo_redo == null or display_name.strip_edges().is_empty():
		return null
	var packed := load("res://prefabs/items/shore_keeper.tscn") as PackedScene
	if packed == null:
		return null
	# A local copy of the existing placeholder. No fields on the original keeper
	# or his accepted mission are changed; new routes belong to this scene node.
	var npc := packed.instantiate() as Node3D
	var giver := EmberObjectInspectorModel.quest_conversation_target(npc)
	if giver == null:
		npc.free()
		return null
	var serial := 1
	while root.has_node("QuestNPC_%d" % serial):
		serial += 1
	npc.name = "QuestNPC_%d" % serial
	npc.scene_file_path = ""
	giver.quest_id = ""
	giver.script_id = ""
	giver.set("objective_scripts", {})
	giver.set("completed_script_id", "")
	giver.set("display_name", display_name.strip_edges())
	var map := root as EmberMapLoader
	if map == null:
		map = root.get_node_or_null("Map") as EmberMapLoader
	if map == null:
		var ancestor := root.get_parent()
		while ancestor != null and map == null:
			map = ancestor as EmberMapLoader
			ancestor = ancestor.get_parent()
	if "model_preset" in giver:
		var model := map.default_npc_model if map != null else null
		if model == null:
			model = EmberMapLoader.WorldPresets.default_npc_model
		giver.set("model_preset", model)
	if not bind_quest_conversation(npc, event_token, dialogue_id, root, quest_document, npc, world_position, handover_costs, choice_outcome, conversation_options):
		npc.free()
		return null
	return npc


func _attach_quest_npc(root: Node, npc: Node3D, world_position: Vector3) -> void:
	root.add_child(npc)
	if npc.is_inside_tree():
		npc.global_position = world_position
	else:
		npc.position = (root as Node3D).transform.affine_inverse() * world_position if root is Node3D else world_position
	# Preserve nested visual PackedScene ownership; only authored nodes are local.
	for child in npc.get_children():
		_own_quest_npc_branch(root, child)
	npc.owner = root

func create_quest_reach_zone(root: Node, world_position: Vector3, objective_id: String, quest_document: Dictionary) -> EmberInteract:
	if root == null or _undo_redo == null or not QuestStore.validation_errors(quest_document).is_empty():
		return null
	var quest := QuestStore.normalized_document(quest_document)
	var objective: Dictionary = {}
	for candidate in quest.objectives:
		if str(candidate.id) == objective_id and str(candidate.get("progressMode", "flag")) == "flag":
			objective = candidate
	if objective.is_empty() or EmberObjectInspectorModel.quest_reach_zone(root, str(objective.flagId)) != null:
		return null
	if str(objective.textRu) in ["Выполнить цель", "Новая цель"]:
		objective.textRu = "Дойти до отмеченного места"
	var script_id := _available_action_id(ActionScriptStore.suggested_id("%s_%s_reach" % [quest.id, objective_id]))
	var steps: Array = []
	if (objective.get("requiresObjectiveIds", []) as Array).is_empty():
		steps.append(QuestStore.action_for_event_in_document(QuestStore.event_token(str(quest.id), "start"), quest))
	steps.append(QuestStore.action_for_event_in_document(QuestStore.event_token(str(quest.id), "objective", objective_id), quest))
	var chain := {"id": script_id, "nameRu": "Место · %s" % objective.textRu, "steps": steps}
	if not ActionScriptStore.validation_errors(chain).is_empty():
		return null
	var map := root as EmberMapLoader if root is EmberMapLoader else root.find_child("Map", true, false) as EmberMapLoader
	var tile_size := map.imported_tile_size if map != null and map.imported_tile_size > 0.0 else 16.0
	var parent := root.get_node_or_null(EmberSceneAuthoring.STANDALONE_TRIGGER_CONTAINER) as Node3D
	var created_parent := parent == null
	if parent == null:
		parent = Node3D.new()
		parent.name = EmberSceneAuthoring.STANDALONE_TRIGGER_CONTAINER
	var zone := EmberSceneAuthoring.make_standalone_trigger(tile_size)
	zone.name = EmberSceneAuthoring.next_standalone_trigger_name(root)
	zone.activation_mode = "enter"
	zone.script_id = script_id
	zone.condition_flag_id = str(objective.flagId)
	zone.condition_value = false
	zone.condition_expected = false
	zone.note = "Дойти до места · %s" % objective.textRu
	_create_action("Создать место цели квеста", root)
	_add_do_method("_write_quest", [quest])
	_add_do_method("_write_chain", [chain])
	_add_do_method("_attach_standalone", [root, parent, zone, world_position])
	if created_parent:
		_add_do_reference(parent)
	_add_do_reference(zone)
	_add_undo_method("_detach_standalone", [root, parent, zone, created_parent])
	_add_undo_method("_restore_chain", [ActionScriptStore.snapshot(script_id)])
	_add_undo_method("_restore_quest", [QuestStore.snapshot(str(quest.id))])
	_commit_action()
	return zone


func create_empty_mechanism(scene: Node3D) -> Node3D:
	if _undo_redo == null or not is_instance_valid(scene): return null
	var circuit := preload("res://scripts/ember_mechanism_circuit.gd").new()
	var serial := 1
	while scene.has_node("Mechanism_%d" % serial): serial += 1
	circuit.name = "Mechanism_%d" % serial
	circuit.circuit_id = "circuit_" + Crypto.new().generate_random_bytes(8).hex_encode()
	_create_action("Создать пустой механизм", scene)
	_add_do_method("_attach_quest_placement", [scene, circuit, Vector3.ZERO])
	_add_do_method("_notify_scene_binding_changed", [])
	_add_do_reference(circuit)
	_add_undo_method("_detach_quest_npc", [circuit])
	_add_undo_method("_notify_scene_binding_changed", [])
	_commit_action()
	return circuit


func connect_mechanism_objects(scene: Node3D, sources: Array[Dictionary], target: Dictionary,
		condition: String, count: int, destination: Vector3) -> Dictionary:
	if _undo_redo == null: return {"error": "История редактора недоступна."}
	var planner := preload("res://addons/ember_import/ember_mechanism_link_plan.gd")
	var plan := planner.prepare(scene, sources, target, condition, count, destination)
	if plan.has("error"): return plan
	var circuit: Node3D = plan.circuit
	var created := circuit == null
	if created:
		circuit = planner.Circuit.new()
		circuit.name = "Механизм_" + str(sources[0].object.name)
		circuit.name = str(circuit.name).validate_node_name()
		circuit.circuit_id = "circuit_" + Crypto.new().generate_random_bytes(8).hex_encode()
	var before: Array[Node] = circuit.components()
	var after := before.duplicate()
	var old_links: Array = circuit.links.duplicate(true)
	var old_layout := _mechanism_layout(circuit.snapshot())
	var helpers: Array[Node] = []
	for row in plan.document.nodes.slice(before.size()):
		var child := planner.Circuit.make_component(row)
		if row.kind in ["plate", "door"]:
			for role in plan.new_roles:
				if role.id != row.id: continue
				var helper := planner.Geometry.build(role.object, role.kind, role.id)
				child.authored_helper = helper
				child.authored_parent = role.object
				helpers.append(helper)
		after.append(child)
	var marker: Marker3D
	if plan.has("marker"):
		marker = Marker3D.new()
		marker.name = plan.marker
	_create_action("Связать объекты механизма", scene)
	if marker != null:
		_add_do_method("_attach_quest_placement", [scene, marker, plan.destination])
		_add_do_reference(marker)
	_add_do_method("_assign_generated_role", [scene, circuit, created, after, plan.document.links, str(circuit.circuit_id)])
	_add_do_method("_apply_mechanism_layout", [circuit, _mechanism_layout(plan.document)])
	for child in after.slice(before.size()): _add_do_reference(child)
	for helper in helpers: _add_do_reference(helper)
	if created: _add_do_reference(circuit)
	_add_undo_method("_apply_mechanism_layout", [circuit, old_layout])
	_add_undo_method("_unassign_generated_role", [circuit, created, before, old_links, str(circuit.circuit_id)])
	if marker != null: _add_undo_method("_detach_quest_npc", [marker])
	_commit_action()
	return {"circuit": circuit, "target": plan.target, "document": circuit.snapshot()}


func insert_mechanism_template(scene: Node3D, template: Resource) -> Node3D:
	if _undo_redo == null or not is_instance_valid(scene) or template == null: return null
	var document: Dictionary = template.instantiate_document()
	if document.is_empty(): return null
	var script := preload("res://scripts/ember_mechanism_circuit.gd")
	var circuit := script.new()
	var base := str(template.title).strip_edges().validate_node_name()
	if base.is_empty(): base = "Механизм"
	circuit.name = base
	var serial := 2
	while scene.has_node(NodePath(str(circuit.name))):
		circuit.name = "%s %d" % [base, serial]
		serial += 1
	circuit.circuit_id = "circuit_" + Crypto.new().generate_random_bytes(8).hex_encode()
	circuit.allow_reset = template.allow_reset
	circuit.links.assign(document.links)
	_set_mechanism_layout(circuit, _mechanism_layout(document))
	circuit.set_meta("mechanism_template_instance", true)
	for row in document.nodes:
		circuit.add_child(script.make_component(row))
	_create_action("Вставить заготовку механизма", scene)
	_add_do_method("_attach_quest_placement", [scene, circuit, Vector3.ZERO])
	_add_do_method("_notify_scene_binding_changed", [])
	_add_do_reference(circuit)
	_add_undo_method("_detach_quest_npc", [circuit])
	_add_undo_method("_notify_scene_binding_changed", [])
	_commit_action()
	return circuit

func assign_mechanism_role(scene: Node3D, target: Node3D, kind: String, circuit: Node3D = null, socket_item := "", component_id := "", wall_outline := PackedVector2Array(), wall_bake := {}) -> Dictionary:
	var failure := {"ok": false, "error": "Выдели один объект открытой сцены.", "circuit": null, "id": ""}
	if _undo_redo == null or not is_instance_valid(scene) or not is_instance_valid(target) or target == scene or not scene.is_ancestor_of(target): return failure
	var model := preload("res://scripts/ember_mechanism_graph.gd")
	if not model.needs_object(kind): return failure
	var existing: Node = circuit.component(component_id) if circuit != null and not component_id.is_empty() else null
	if not component_id.is_empty() and (existing == null or existing.kind != kind):
		failure.error = "Карточка больше недоступна."; return failure
	var geometry := preload("res://scripts/ember_mechanism_role_geometry.gd")
	if existing != null and geometry.object_for(existing.binding(existing.target_path)) == target and kind != "socket" and wall_outline.is_empty():
		return {"ok": true, "error": "", "circuit": circuit, "id": component_id}
	var allow_direct := circuit != null and circuit.has_meta("mechanism_template_instance") and existing != null
	var direct_role: bool = allow_direct and ((kind == "door" and target is AnimatableBody3D)
		or (kind == "plate" and target is Area3D) or (kind == "shot_target" and target.get_script() == geometry.ShotTarget))
	if kind in ["door", "plate"] and not direct_role:
		failure.error = geometry.generated_body_error(scene, target)
		if not failure.error.is_empty(): return failure
	if kind == "socket":
		if not target is Marker3D or target.owner != scene or target.get_parent() == scene:
			failure.error = "Выбери сохраняемый Marker3D, вложенный в объект с отверстием."; return failure
		if not preload("res://scripts/ember_mechanism_socket.gd").item_scene(socket_item) is PackedScene:
			failure.error = "Выбери ключевой предмет с моделью."; return failure
	if kind == "presence":
		if target.owner == null or target is EmberInteract:
			failure.error = "Выбери сохраняемый объект или отдельную зону Area3D."; return failure
		if target is Area3D and not geometry.presence_zone_is_valid(target):
			failure.error = "Включи Monitoring, задай форму и маску тел для Area3D."; return failure
	if kind == "shot_target" and not direct_role:
		var size: Vector3 = geometry.bounds(target).size
		if target.owner == null or size.length_squared() < 0.01:
			failure.error = "Для мишени выбери сохраняемый объект с видимой геометрией."; return failure
	var is_wall_opening := kind == "destroyed" and not wall_outline.is_empty()
	if is_wall_opening:
		if geometry.wall_box(target).is_empty():
			failure.error = "Для выделения нужна цельная стена с согласованной коллизией."; return failure
		var outlines := geometry.wall_openings(target, component_id)
		if geometry.opening_overlaps(wall_outline, outlines):
			failure.error = "Участки проломов должны быть раздельными."; return failure
		outlines[component_id] = wall_outline
		var plugs: Dictionary = wall_bake.get("plugs", {})
		if component_id.is_empty() or outlines.size() != plugs.size() or not outlines.keys().all(func(id): return plugs.has(id)):
			failure.error = "Состав участков изменился. Примени выделение ещё раз."; return failure
	var generate_breakable := kind == "destroyed" and not geometry.valid_destruction_target(kind, target)
	if generate_breakable and not is_wall_opening and not geometry.can_author_breakable_section(target):
		failure.error = "Выбери отдельную неподвижную секцию стены с геометрией и коллизией."; return failure
	if kind == "camera" and target.get_script() != preload("res://scripts/ember_camera_zone.gd"):
		failure.error = "Выбери зону камеры."; return failure
	if kind == "release_rope" and not geometry.valid_destruction_target(kind, target):
		failure.error = "Выбери физическую верёвку с заданным флагом сохранения."; return failure
	if kind == "attract" and not target is RigidBody3D:
		failure.error = "Для притяжения выбери RigidBody3D."; return failure
	if kind == "impact" and not target is PhysicsBody3D:
		failure.error = "Для контакта выбери физическое тело."; return failure
	if kind in ["drive", "stop"] and not geometry.can_move_target(target):
		failure.error = "Выбери декорацию без коллизии или AnimatableBody3D с выключенным Sync to Physics."; return failure
	if kind == "lamp" and not (target is MeshInstance3D or target is Light3D):
		failure.error = "Для лампы выдели MeshInstance3D или источник света."; return failure
	var binding_error := model.Catalog.special_binding_error(kind, target)
	if not binding_error.is_empty():
		failure.error = binding_error; return failure
	if target.has_method("toggle_lever"):
		failure.error = "Выбери сам предмет, а не корень механизма."; return failure
	if circuit != null and (not scene.is_ancestor_of(circuit) or circuit.binding_scene() != scene): return failure
	for other in scene.find_children("*", "Node3D", true, false):
		if not other.has_method("toggle_lever") or not other.has_method("snapshot"): continue
		for row in other.snapshot().nodes:
			if kind == "stop" or row.get("kind") == "stop" or str(row.get("target", "")).is_empty() or (other == circuit and str(row.id) == component_id): continue
			var bound := other.get_node_or_null(NodePath(str(row.target))) as Node3D
			if geometry.object_for(bound) == target:
				if target.get_script() == preload("res://scripts/ember_camera_zone.gd") and (kind == "presence" or row.get("kind") == "presence"):
					continue
				if is_wall_opening and other == circuit and geometry.is_wall_breach(bound): continue
				if other != circuit:
					failure.error = "Объект уже назначен другому механизму. Выбери его в списке."; return failure
				failure.error = "У объекта уже есть роль. Изменить или снять её можно в свойствах компонента."; return failure
	var script := preload("res://scripts/ember_mechanism_circuit.gd")
	var created := circuit == null
	if created:
		circuit = script.new()
		var serial := 1
		while scene.has_node("Mechanism_%d" % serial): serial += 1
		circuit.name = "Mechanism_%d" % serial
		circuit.circuit_id = "circuit_" + Crypto.new().generate_random_bytes(8).hex_encode()
		# A new controller references the existing sibling; it never adopts the object.
	var path := "../" + str(scene.get_path_to(target)) if created else str(circuit.get_path_to(target))
	var id := component_id if not component_id.is_empty() else "node_" + Crypto.new().generate_random_bytes(8).hex_encode()
	var document: Dictionary = circuit.snapshot()
	var row := {"id": id, "kind": kind, "label": str(target.name), "position": Vector2(40 + document.nodes.size() * 310, 40)}
	var index: int = document.nodes.find_custom(func(candidate): return str(candidate.id) == id)
	if index >= 0:
		row = document.nodes[index].duplicate(true)
	else:
		index = document.nodes.size()
		document.nodes.append({})
	var from_template := row.has("template_requirements") or (circuit.has_meta("mechanism_template_instance") and existing != null)
	var reuse_role := false
	if from_template:
		match kind:
			"door": reuse_role = target is AnimatableBody3D
			"plate": reuse_role = target is Area3D
			"shot_target": reuse_role = target.get_script() == geometry.ShotTarget
	var missing := preload("res://addons/ember_import/ember_mechanism_template.gd").missing_bindings(row, kind == "door" and not reuse_role)
	if not missing.is_empty():
		if created: circuit.free()
		failure.error = "Сначала назначь и примени: " + ", ".join(missing)
		return failure
	row.erase("pending_binding")
	row.target = path
	if kind == "door" and not reuse_role: row.clearance = ""
	if kind == "socket": row.socket_item = socket_item
	document.nodes[index] = row
	if not reuse_role and (generate_breakable or kind in ["door", "plate", "shot_target"] or (kind == "presence" and not target is Area3D)):
		var parent := target.get_parent()
		while parent != null and parent != scene:
			if parent.has_method("toggle_lever") and parent != circuit:
				if created: circuit.free()
				failure.error = "Предмет находится внутри другого механизма."; return failure
			parent = parent.get_parent()
		if not created:
			var unrelated := circuit.snapshot() as Dictionary
			unrelated.nodes = unrelated.nodes.filter(func(candidate): return str(candidate.id) != id)
			unrelated.links = unrelated.links.filter(func(link): return str(link.from) != id and str(link.to) != id)
			preload("res://scripts/ember_mechanism_groups.gd").remove_members(unrelated.get("groups", []), [StringName(id)])
			preload("res://scripts/ember_mechanism_notes.gd").release_from_removed_groups(unrelated)
			var problems: Array[String] = circuit.document_errors(unrelated)
			if not problems.is_empty():
				failure.error = problems[0]; return failure
		var helper: Node3D
		var partition: Node3D
		if is_wall_opening:
			helper = geometry.build_wall_opening(target, id, wall_outline)
			partition = geometry.build_wall_partition(target, wall_bake)
			if helper == null or partition == null:
				if helper != null: helper.free()
				if partition != null: partition.free()
				if created: circuit.free()
				failure.error = "Не удалось собрать геометрию и коллизию пролома."; return failure
			var prefix := str(helper.name)
			var serial := 1
			while target.has_node(NodePath(str(helper.name))):
				helper.name = "%s_%d" % [prefix, serial]
				serial += 1
		else:
			helper = geometry.build(target, kind, id)
		if generate_breakable: row.target = path + "/" + str(helper.name) + "/BreakableSection"
		elif kind == "plate": row.target = path + "/" + str(helper.name) + "/PlateZone"
		elif kind == "shot_target": row.target = path + "/" + str(helper.name) + "/ShotZone"
		elif kind == "presence": row.target = path + "/" + str(helper.name) + "/PresenceZone"
		else:
			row.clearance = path + "/" + str(helper.name) + "/Clearance"
			if not from_template and (existing == null or existing.has_meta("pending_binding")):
				row.offset = Vector3(0, geometry.bounds(target).size.y + 4, 0)
		document.nodes[index] = row
		var child: Node = script.make_component(row)
		child.authored_helper = helper; child.authored_parent = target
		var before: Array = circuit.components()
		var after := before.duplicate()
		if existing != null:
			after[after.find(existing)] = child
			var old_helper: Node3D = geometry.helper_for(existing.binding(existing.target_path), id)
			if old_helper != null: _preserve_mechanism_helper(existing, old_helper)
		else:
			after.append(child)
		_create_action("Привязать объект к механизму", scene if created else circuit)
		_add_do_method("_assign_generated_role", [scene, circuit, created, after, document.links, str(circuit.circuit_id)])
		_add_do_reference(child); _add_do_reference(helper)
		if existing != null:
			_undo_redo.add_undo_reference(existing)
			if is_instance_valid(existing.authored_helper): _undo_redo.add_undo_reference(existing.authored_helper)
		if created: _add_do_reference(circuit)
		_add_undo_method("_unassign_generated_role", [circuit, created, before, circuit.links.duplicate(true), str(circuit.circuit_id)])
		if partition != null:
			var previous := target.get_node_or_null("WallPartition") as Node3D
			_add_do_method("_swap_wall_partition", [target, previous, partition, scene])
			_add_undo_method("_swap_wall_partition", [target, partition, previous, scene])
			_add_do_reference(partition)
			if previous != null: _add_undo_reference(previous)
		_commit_action()
		return {"ok": true, "error": "", "circuit": circuit, "id": id}
	if created:
		# Structural/type/scope checks above happen before the first scene mutation.
		var parent := target.get_parent()
		while parent != null and parent != scene:
			if parent.has_method("toggle_lever"):
				circuit.free(); failure.error = "Предмет находится внутри другого набора механизма."; return failure
			parent = parent.get_parent()
		circuit.add_child(script.make_component(row))
		_create_action("Назначить роль и создать механизм", scene)
		_add_do_method("_attach_quest_placement", [scene, circuit, Vector3.ZERO])
		_add_do_reference(circuit)
		_add_undo_method("_detach_quest_npc", [circuit])
		_commit_action()
	else:
		var answer := apply_mechanism_document(circuit, document)
		if not answer.ok: failure.error = answer.error; return failure
	return {"ok": true, "error": "", "circuit": circuit, "id": id}

func _swap_wall_partition(target: Node3D, remove: Node3D, add: Node3D, scene: Node) -> void:
	if is_instance_valid(remove) and remove.get_parent() == target:
		target.remove_child(remove)
	if is_instance_valid(add):
		target.add_child(add)
		add.owner = scene
		for node in add.find_children("*", "Node", true, false): node.owner = scene

func _preserve_mechanism_helper(component: Node, helper: Node3D) -> void:
	component.authored_helper = helper
	component.authored_parent = helper.get_parent()

func _assign_generated_role(scene: Node3D, circuit: Node3D, created: bool, children: Array, links_value: Array, id: String) -> void:
	if created: _attach_quest_placement(scene, circuit, Vector3.ZERO)
	_replace_mechanism(circuit, circuit.get_script(), children, links_value, id, {})

func _unassign_generated_role(circuit: Node3D, created: bool, children: Array, links_value: Array, id: String) -> void:
	_replace_mechanism(circuit, circuit.get_script(), children, links_value, id, {})
	if created: _detach_quest_npc(circuit)

func set_mechanism_wire_route(circuit: Node3D, link: Dictionary, route: Array) -> bool:
	if _undo_redo == null or not is_instance_valid(circuit) or not MechanismWire.valid_route(route):
		return false
	var id := MechanismWire.key(link)
	if not circuit.links.any(func(existing: Dictionary): return MechanismWire.key(existing) == id):
		return false
	var scene: Node = circuit.binding_scene()
	for point in route:
		var host := circuit.get_node_or_null(point.host) as Node3D
		if host == null or (host != scene and not scene.is_ancestor_of(host)):
			return false
	var before: Dictionary = circuit.get_meta(MechanismWire.METADATA, {})
	var after := before.duplicate(true)
	if route.is_empty(): after.erase(id)
	else: after[id] = route.duplicate(true)
	if before == after: return true
	_create_action("Проложить провод", circuit)
	_add_do_method("_apply_mechanism_layout", [circuit, {"wire_routes": after}])
	_add_undo_method("_apply_mechanism_layout", [circuit, {"wire_routes": before.duplicate(true)}])
	_commit_action()
	return true


func apply_mechanism_document(circuit: Node3D, document: Dictionary) -> Dictionary:
	var errors: Array[String] = circuit.document_errors(document)
	if not errors.is_empty(): return {"ok": false, "error": errors[0]}
	var old_document: Dictionary = circuit.snapshot()
	var previous_logic := old_document.duplicate(true)
	var next_logic := document.duplicate(true)
	var old_layout := _mechanism_layout(previous_logic)
	var next_layout := _mechanism_layout(next_logic)
	var routes: Dictionary = circuit.get_meta(MechanismWire.METADATA, {})
	if not routes.is_empty():
		old_layout.wire_routes = routes.duplicate(true)
		next_layout.wire_routes = {}
		for link in next_logic.links:
			var key := MechanismWire.key(link)
			if routes.has(key): next_layout.wire_routes[key] = routes[key].duplicate(true)
	for key in old_layout:
		previous_logic.erase(key)
		next_logic.erase(key)
	var old_positions := {}; var next_positions := {}
	var old_world := {}; var next_world := {}
	for row in previous_logic.nodes:
		old_positions[str(row.id)] = row.get("position", Vector2.ZERO)
		row.erase("position")
		if row.has("world_position"): old_world[str(row.id)] = row.world_position; row.erase("world_position")
	for row in next_logic.nodes:
		next_positions[str(row.id)] = row.get("position", Vector2.ZERO)
		row.erase("position")
		if row.has("world_position"): next_world[str(row.id)] = row.world_position; row.erase("world_position")
	if previous_logic == next_logic and old_layout.groups == next_layout.groups and old_layout.notes != next_layout.notes and old_positions == next_positions and old_world == next_world:
		_create_action("Изменить заметки схемы", circuit)
		_add_do_method("_apply_mechanism_layout", [circuit, next_layout])
		_add_undo_method("_apply_mechanism_layout", [circuit, old_layout])
		_commit_action()
		return {"ok": true, "error": ""}
	if previous_logic == next_logic and not circuit.has_method("_legacy_document"):
		var action := "Расположить карточки механизма"
		if old_layout.groups != next_layout.groups: action = "Изменить группу схемы"
		if old_layout.notes != next_layout.notes: action = "Изменить заметки схемы"
		_create_action(action, circuit)
		_add_do_method("_set_mechanism_positions", [circuit, next_positions, next_world, next_layout])
		_add_undo_method("_set_mechanism_positions", [circuit, old_positions, old_world, old_layout])
		_commit_action()
		return {"ok": true, "error": ""}
	var script := preload("res://scripts/ember_mechanism_circuit.gd")
	var before: Array[Node] = circuit.components()
	var after: Array[Node] = []
	for row in document.nodes: after.append(script.make_component(row))
	var legacy := {}
	if circuit.has_method("_legacy_document"):
		for key in ["crate_path", "plate_path", "gate_path", "clearance_path", "open_offset", "settle_seconds", "move_seconds"]: legacy[key] = circuit.get(key)
	var old_script := circuit.get_script()
	var old_links: Array = circuit.links.duplicate(true)
	var circuit_id := str(circuit.circuit_id)
	if circuit_id.is_empty(): circuit_id = "circuit_" + Crypto.new().generate_random_bytes(8).hex_encode()
	_create_action("Изменить схему механизма", circuit)
	_add_do_method("_replace_mechanism", [circuit, script, after, document.links.duplicate(true), circuit_id, {}, next_layout])
	for child in after: _add_do_reference(child)
	_add_undo_method("_replace_mechanism", [circuit, old_script, before, old_links, str(circuit.circuit_id), legacy, old_layout])
	for child in before: _undo_redo.add_undo_reference(child)
	for child in before:
		var helper: Node3D = preload("res://scripts/ember_mechanism_role_geometry.gd").helper_for(child.binding(child.target_path), str(child.component_id))
		if helper != null: _undo_redo.add_undo_reference(helper)
	_commit_action()
	return {"ok": true, "error": ""}

func _set_mechanism_positions(circuit: Node3D, positions: Dictionary, world_positions: Dictionary, layout: Dictionary) -> void:
	for child in circuit.components():
		child.set_meta("graph_position", positions.get(child.component_id, Vector2.ZERO))
		if world_positions.has(child.component_id): child.set_meta("mechanism_world_position", world_positions[child.component_id])
		elif child.has_meta("mechanism_world_position"): child.remove_meta("mechanism_world_position")
	_apply_mechanism_layout(circuit, layout)

func _apply_mechanism_layout(circuit: Node3D, layout: Dictionary) -> void:
	_set_mechanism_layout(circuit, layout)
	_notify_scene_binding_changed()

func _mechanism_layout(document: Dictionary) -> Dictionary:
	return {"groups": document.get("groups", []), "notes": document.get("notes", [])}

func _set_mechanism_layout(circuit: Node3D, layout: Dictionary) -> void:
	for key in layout:
		var metadata := "mechanism_" + str(key)
		if layout[key].is_empty():
			circuit.remove_meta(metadata)
		else:
			circuit.set_meta(metadata, layout[key].duplicate(true))

func _replace_mechanism(circuit: Node3D, script: Script, children: Array, links_value: Array, id: String, legacy: Dictionary, layout: Dictionary = {}) -> void:
	var state: EmberExploreState = circuit.progress_state
	var affected_walls := {}
	for previous in circuit.components():
		for next in children:
			if next.component_id == previous.component_id and next.kind == previous.kind and next.target_path == previous.target_path:
				next._disabled_shapes = previous._disabled_shapes.duplicate()
	if not Engine.is_editor_hint(): circuit.release_runtime()
	for previous in circuit.components():
		var helper: Node3D = preload("res://scripts/ember_mechanism_role_geometry.gd").helper_for(previous.binding(previous.target_path), str(previous.component_id))
		if helper == null: continue
		previous.authored_helper = helper; previous.authored_parent = helper.get_parent()
		var retained := false
		for next in children:
			if next.component_id == previous.component_id and next.kind == previous.kind and next.target_path == previous.target_path:
				next.authored_helper = helper; next.authored_parent = helper.get_parent(); retained = true
		if not retained:
			var parent := helper.get_parent()
			if helper.has_meta("wall_outline") or helper.has_meta("wall_opening"): affected_walls[parent] = true
			parent.remove_child(helper)
	for child in circuit.components(): circuit.remove_child(child)
	if circuit.get_script() != script: circuit.set_script(script)
	circuit.progress_state = state
	circuit.circuit_id = id
	circuit.links.assign(links_value)
	if not layout.is_empty(): _set_mechanism_layout(circuit, layout)
	for key in legacy: circuit.set(key, legacy[key])
	var owner := circuit.owner if circuit.owner != null else circuit
	for child in children:
		if is_instance_valid(child.authored_helper) and child.authored_helper.get_parent() == null and is_instance_valid(child.authored_parent):
			child.authored_parent.add_child(child.authored_helper)
			child.authored_helper.owner = owner
			for node in child.authored_helper.find_children("*", "Node", true, false): node.owner = owner
			if child.authored_helper.has_meta("wall_outline") or child.authored_helper.has_meta("wall_opening"):
				affected_walls[child.authored_parent] = true
		circuit.add_child(child)
		child.owner = owner
	if not Engine.is_editor_hint():
		for parent in affected_walls:
			var wall: Node = parent.get_node_or_null("WallPartition")
			if wall != null and wall.has_method("refresh_roles"): wall.refresh_roles()
		circuit.rebuild()
	_notify_scene_binding_changed()

func place_mechanism_detail(scene: Node3D, at: Vector3, kind: String, item_id := "", height := 0.0) -> Node3D:
	if _undo_redo == null or not is_instance_valid(scene) or not scene.is_inside_tree() or not at.is_finite():
		return null
	var map := scene.get_node_or_null("Map") as EmberMapLoader
	var props := map.get_node_or_null("Props") as Node3D if map != null else null
	if props == null or map.map_id.is_empty():
		return null
	var detail: Node3D
	var title: String
	match kind:
		"chest":
			var chest := preload("res://prefabs/items/treasure_chest.tscn").instantiate() as EmberRegion
			chest.map_id = map.map_id
			chest.region_id = "chest_" + Crypto.new().generate_random_bytes(12).hex_encode()
			detail = chest
			title = "Поставить сундук"
		"interest":
			var marker := preload("res://scripts/ember_party_interest.gd").new()
			marker.name = "PartyInterest"
			marker.gizmo_extents = 0.4
			marker.add_to_group(EmberPartyFollowers.INTEREST_GROUP, true)
			detail = marker
			title = "Поставить точку интереса"
		"fruit_tree":
			var tree := preload("res://addons/ember_import/ember_plot_construction.gd").make_apple_tree(Vector3.ZERO)
			tree.block_size = clampf(map.imported_tile_size, 1.0, 16.0)
			detail = tree
			title = "Поставить яблоню"
		"camera_zone":
			detail = _new_camera_zone(map.imported_tile_size)
			title = "Поставить зону камеры"
		"elemental_tray":
			detail = preload("res://prefabs/items/elemental_tray.tscn").instantiate()
			title = "Поставить лоток для воды"
		"property_station":
			detail = preload("res://prefabs/items/parameter_station.tscn").instantiate()
			at += Vector3.UP * 0.66
			title = "Поставить станцию шара"
		"route_cable", "route_vine", "route_pipe", "route_ice":
			detail = _new_traversal_route(map, at, kind)
			title = "Поставить маршрут"
		"item":
			var item := EmberItemCatalog.definition(item_id)
			var path := str(item.get("worldScene", ""))
			var packed := load(path) as PackedScene if not path.is_empty() and ResourceLoader.exists(path, "PackedScene") else null
			if packed == null or not is_finite(height):
				return null
			var body := preload("res://scripts/ember_world_item_3d.gd").new()
			body.name = "Pickup_" + item_id.validate_node_name()
			body.pickup_id = "mechanism_item_" + Crypto.new().generate_random_bytes(12).hex_encode()
			body.item_id = item_id
			body.map_id = map.map_id
			body.visual_size = maxf(1.0, map.imported_tile_size)
			body.carryable = bool(item.get("worldCarryable", false))
			body.freeze = true
			body.set_meta("mechanism_item_placement", true)
			var visual := packed.instantiate() as Node3D
			if visual == null:
				body.free()
				return null
			visual.name = "ItemVisual"
			visual.scale = Vector3.ONE * body.visual_size
			body.add_child(visual)
			detail = body
			var lift := 0.18 * body.visual_size if height == 0.0 else height
			at += Vector3.UP * lift
			title = "Разместить предмет"
		_:
			return null
	_create_action(title, scene)
	_add_do_method("_attach_mechanism_detail", [scene, props, detail, at])
	_add_do_method("_notify_scene_binding_changed", [])
	_add_do_reference(detail)
	_add_undo_method("_detach_quest_npc", [detail])
	_add_undo_method("_notify_scene_binding_changed", [])
	_commit_action()
	return detail


func apply_camera_tuning(scene: Node3D, path: NodePath, values: Dictionary) -> bool:
	const CameraZone = preload("res://scripts/ember_camera_zone.gd")
	var zone := scene.get_node_or_null(path)
	if _undo_redo == null or zone == null or zone.owner != scene or zone.get_script() != CameraZone or not CameraZone.valid_tuning(values):
		return false
	if values.keys().all(func(key): return zone.get(key) == values[key]):
		return true
	_create_action("Настроить камеру зоны", scene)
	for key in values:
		_add_undo_property(zone, key, zone.get(key))
		_add_do_property(zone, key, values[key])
	_commit_action()
	return true



func _new_camera_zone(unit: float) -> Area3D:
	var zone := Area3D.new()
	zone.name = "CameraZone"
	zone.set_script(preload("res://scripts/ember_camera_zone.gd"))
	zone.collision_layer = 0
	zone.collision_mask = 2
	zone.monitorable = false
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	var box := BoxShape3D.new()
	box.size = Vector3(5, 4, 5) * maxf(1.0, unit)
	shape.shape = box
	shape.position.y = box.size.y * 0.5
	zone.add_child(shape)
	return zone



func place_traversal_path(scene: Node3D, kind: String, points: PackedVector3Array) -> Node3D:
	var map := scene.get_node_or_null("Map") as EmberMapLoader
	if _undo_redo == null or map == null or not map.has_node("Props") or points.size() < 2 or kind not in ["route_cable", "route_vine", "route_pipe", "route_ice"]:
		return null
	for index in points.size():
		if not points[index].is_finite() or (index > 0 and points[index].distance_to(points[index - 1]) < 1.0):
			return null
	var route := _new_traversal_route(map, points[0], kind)
	var path := route.get_node("RoutePath") as Path3D
	path.curve = traversal_curve(points, points[0])
	_create_action("Проложить трассу", scene)
	_add_do_method("_attach_mechanism_detail", [scene, map.get_node("Props"), route, points[0]])
	_add_do_reference(route)
	_add_undo_method("_detach_quest_npc", [route])
	_commit_action()
	return route



func replace_traversal_curve(scene: Node3D, path: Path3D, curve: Curve3D, widths := PackedFloat32Array()) -> bool:
	if _undo_redo == null or not is_instance_valid(path) or not scene.is_ancestor_of(path) or curve.point_count < 2:
		return false
	var route := path.get_parent()
	if not widths.is_empty():
		if widths.size() != curve.point_count or route.get_script() != preload("res://scripts/ember_traversal_route.gd"): return false
		for width in widths:
			if not is_finite(width) or width < 0.0: return false
	for index in curve.point_count:
		var point := curve.get_point_position(index)
		if not point.is_finite() or (index > 0 and point.distance_to(curve.get_point_position(index - 1)) < 1.0):
			return false
	_create_action("Изменить точки трассы", scene)
	_add_do_property(path, &"curve", curve)
	_add_undo_property(path, &"curve", path.curve)
	if not widths.is_empty():
		_add_do_property(route, &"point_widths", widths)
		_add_undo_property(route, &"point_widths", route.point_widths)
	_commit_action()
	return true


static func traversal_control_points(first: Vector3, last: Vector3) -> PackedVector3Array:
	var result := PackedVector3Array()
	var length := first.distance_to(last)
	if not length >= 1.0 or not is_finite(length): return result
	var segments := mini(9, mini(floori(length), maxi(2, ceili(length / 4.0))))
	for i in range(segments + 1):
		result.append(first.lerp(last, float(i) / segments))
	return result


static func traversal_curve(points: PackedVector3Array, origin: Vector3) -> Curve3D:
	var curve := Curve3D.new()
	curve.resource_local_to_scene = true
	for index in points.size():
		var before := points[maxi(0, index - 1)]
		var after := points[mini(points.size() - 1, index + 1)]
		var handle := (after - before) / 6.0
		curve.add_point(points[index] - origin,
			-handle if index > 0 else Vector3.ZERO, handle if index + 1 < points.size() else Vector3.ZERO)
	return curve



func _new_traversal_route(map: EmberMapLoader, start: Vector3, kind: String) -> Node3D:
	const Route = preload("res://scripts/ember_traversal_route.gd")
	var route := Route.new()
	route.kind = "custom"
	route.collision_layer = 0
	route.collision_mask = 0
	route.monitoring = false
	route.monitorable = false
	match kind:
		"route_cable":
			route.name = "CableRoute"
			route.route_mode = Route.Mode.CABLE
		"route_vine":
			route.name = "VineRoute"
			route.route_mode = Route.Mode.VINE
		"route_pipe":
			route.name = "PipeRoute"
			route.route_mode = Route.Mode.PIPE
			route.speed = 64.0
		"route_ice":
			route.name = "IceDescent"
			route.route_mode = Route.Mode.ICE
			route.speed = 100.0
	var length := maxf(12.0, map.imported_tile_size * 5.0)
	var end := start + Vector3.RIGHT * length
	var floor_sample := map.surface_floor_sample(end)
	if floor_sample.get("solid", false):
		end.y = floor_sample.position.y
	var path := Path3D.new()
	path.name = "RoutePath"
	path.curve = Curve3D.new()
	path.curve.resource_local_to_scene = true
	path.curve.add_point(Vector3.ZERO)
	path.curve.add_point(end - start)
	route.add_child(path)
	return route


func _attach_mechanism_detail(scene: Node3D, props: Node3D, detail: Node3D, at: Vector3) -> void:
	props.add_child(detail, true)
	detail.owner = scene
	var authored_child := detail.get_node_or_null("ItemVisual")
	if authored_child == null:
		authored_child = detail.get_node_or_null("RoutePath")
	if authored_child == null and detail.get_script() == preload("res://scripts/ember_camera_zone.gd"):
		authored_child = detail.get_node("Shape")
	if authored_child != null:
		authored_child.owner = scene
	detail.global_transform = Transform3D(Basis.IDENTITY, at)


func set_fruit_tree_offset(scene: Node3D, tree: Node3D, offset: Vector3) -> bool:
	if _undo_redo == null or not is_instance_valid(tree) or tree.owner != scene:
		return false
	if tree.get_script() != preload("res://scripts/ember_fruit_tree.gd") or not offset.is_finite():
		return false
	if offset.is_equal_approx(tree.fruit_offset_blocks):
		return true
	_create_action("Изменить положение яблока", scene)
	_add_do_property(tree, "fruit_offset_blocks", offset)
	_add_undo_property(tree, "fruit_offset_blocks", tree.fruit_offset_blocks)
	_add_do_method("_notify_scene_binding_changed", [])
	_add_undo_method("_notify_scene_binding_changed", [])
	_commit_action()
	return true


func chest_settings(chest: EmberRegion) -> Dictionary:
	if not chest.chest_gate_path.is_empty():
		var door := chest.get_node_or_null(chest.chest_gate_path)
		var circuit := door.get_parent() if door != null else null
		if circuit != null and circuit.get_script() == EmberRegion.MechanismCircuit and door.get("kind") == "door":
			return {"path": chest.get_path_to(circuit), "id": str(door.component_id)}
		return {"path": chest.chest_gate_path, "id": ""}
	return {"path": chest.chest_circuit_path, "id": chest.chest_component_id}


func set_mechanism_chest(scene: Node3D, chest: EmberRegion, loot: Array[String], path: NodePath, id: String) -> String:
	if _undo_redo == null or not is_instance_valid(scene) or not is_instance_valid(chest) or chest.owner != scene or chest.kind != "chest":
		return "Выбери сундук этой карты."
	for item in loot:
		if EmberItemCatalog.definition(item).is_empty():
			return "Предмет «%s» отсутствует в библиотеке." % item
	if not path.is_empty() or not id.is_empty():
		var circuit := chest.get_node_or_null(path) if not path.is_empty() else null
		if circuit == null or circuit.get_script() != EmberRegion.MechanismCircuit or circuit.binding_scene() != scene:
			return "Выбери схему этой карты."
		if not circuit.can_read_output(id):
			return "Выбранный блок удалён или ещё не настроен."
		if not circuit.document_errors(circuit.snapshot()).is_empty():
			return "Сначала исправь ошибки в выбранной схеме."
	var before := chest_settings(chest)
	if loot == chest.loot_ids and path == before.path and id == before.id:
		return ""
	_create_action("Настроить сундук", scene)
	for field in [["loot_ids", chest.loot_ids.duplicate(), loot.duplicate()],
			["chest_gate_path", chest.chest_gate_path, NodePath("")],
			["chest_circuit_path", chest.chest_circuit_path, path],
			["chest_component_id", chest.chest_component_id, id]]:
		_add_do_property(chest, field[0], field[2])
		_add_undo_property(chest, field[0], field[1])
	_add_do_method("_notify_scene_binding_changed", [])
	_add_undo_method("_notify_scene_binding_changed", [])
	_commit_action()
	return ""


func set_mechanism_condition(scene: Node3D, target: Node3D, path: NodePath, id: String, chest_path := NodePath("")) -> String:
	if not is_instance_valid(target) or target.owner != scene or _undo_redo == null:
		return "Выбери деталь этой карты."
	var is_interest := target is Marker3D and target.is_in_group(EmberPartyFollowers.INTEREST_GROUP)
	var is_item := target is RigidBody3D and target.has_meta("mechanism_item_placement")
	if not is_interest and not is_item:
		return "Выбери точку интереса или размещённый предмет."
	if not path.is_empty() or not id.is_empty():
		var circuit := target.get_node_or_null(path) if not path.is_empty() else null
		if circuit == null or circuit.get_script() != EmberRegion.MechanismCircuit or circuit.binding_scene() != scene:
			return "Выбери схему этой карты."
		if not circuit.can_read_output(id) or not circuit.document_errors(circuit.snapshot()).is_empty():
			return "Выбери настроенный блок в исправной схеме."
	if not chest_path.is_empty():
		var chest := target.get_node_or_null(chest_path) as EmberRegion
		if not is_interest or chest == null or chest.owner != scene or chest.kind != "chest" or chest.region_id.is_empty():
			return "Выбери сундук этой карты с заданным ID."

	var original_script: Script = target.get_script()
	var interest_script := preload("res://scripts/ember_party_interest.gd")
	if is_interest and original_script != null and original_script != interest_script:
		return "У этой точки уже есть собственный скрипт."
	var needs_script := is_interest and original_script == null
	var properties := {"circuit_path": path, "component_id": id, "chest_path": chest_path} if is_interest else {
		"spawn_circuit_path": path, "spawn_component_id": id,
	}
	if not needs_script and properties.keys().all(func(key): return target.get(key) == properties[key]):
		return ""
	_create_action("Настроить точку интереса" if is_interest else "Настроить появление предмета", scene)
	if needs_script:
		_add_do_method("_set_detail_script", [target, interest_script])
	for field in properties:
		_add_do_property(target, field, properties[field])
		if not needs_script:
			_add_undo_property(target, field, target.get(field))
	if needs_script:
		_add_undo_method("_set_detail_script", [target, original_script])
	_add_do_method("_notify_scene_binding_changed", [])
	_add_undo_method("_notify_scene_binding_changed", [])
	_commit_action()
	return ""


func _set_detail_script(target: Node, script: Script) -> void:
	target.set_script(script)


func add_socket_marker(scene: Node3D, host: Node3D, unit: float) -> Marker3D:
	if _undo_redo == null or not is_instance_valid(host) or host.owner != scene or host is Marker3D:
		return null
	var marker := Marker3D.new()
	marker.name = "SocketSeat"
	marker.gizmo_extents = unit * 0.18
	var bounds := preload("res://scripts/ember_mechanism_role_geometry.gd").bounds(host)
	marker.position = bounds.get_center()
	marker.position.z = bounds.end.z
	if bounds.size.is_zero_approx():
		marker.position.y = unit
	_create_action("Добавить точку гнезда", scene)
	_add_do_method("_attach_socket_marker", [scene, host, marker])
	_add_do_reference(marker)
	_add_undo_method("_detach_quest_npc", [marker])
	_commit_action()
	return marker


func _attach_socket_marker(scene: Node3D, host: Node3D, marker: Marker3D) -> void:
	host.add_child(marker, true)
	marker.owner = scene


func place_shot_target(scene: Node3D, at: Vector3, unit: float, circuit: Node3D = null, component_id := "") -> Dictionary:
	return place_mechanism_object(scene, at, unit, circuit, "shot_target", component_id)

func place_mechanism_object(scene: Node3D, at: Vector3, unit: float, circuit: Node3D, kind: String, component_id := "") -> Dictionary:
	if scene == null or not scene.is_inside_tree() or _undo_redo == null or not at.is_finite() or not is_finite(unit) or unit <= 0.0:
		return {}
	if circuit != null and (circuit.binding_scene() != scene or not circuit.document_errors(circuit.snapshot()).is_empty()):
		return {}
	var existing: Node = circuit.component(component_id) if circuit != null and not component_id.is_empty() else null
	if not component_id.is_empty() and (existing == null or existing.kind != kind):
		return {}
	var geometry := preload("res://scripts/ember_mechanism_role_geometry.gd")
	var target: Node3D
	match kind:
		"shot_target":
			var prefab := load("res://prefabs/items/mechanism_shot_target.tscn") as PackedScene
			if prefab == null: return {}
			target = prefab.instantiate() as Node3D
		"presence": target = geometry.make_presence_zone(Vector3(2, 2, 2) * unit, Vector3.UP * unit)
		"lever":
			var holder := Node3D.new()
			var builder := preload("res://addons/ember_import/ember_pressure_gate_builder.gd")
			target = builder.box(holder, "Lever", Vector3.ZERO, Vector3(0.45, 0.22, 0.45) * unit, Color("654b36"))
			var visual := target.get_node("Visual") as MeshInstance3D
			visual.position.y = unit * 0.11
			builder.box(visual, "Handle", Vector3(0, 0.34, 0) * unit, Vector3(0.11, 0.56, 0.11) * unit, Color("caa26a"))
			holder.remove_child(target)
			holder.free()
		"lamp":
			var lamp := OmniLight3D.new()
			lamp.omni_range = unit * 4.0
			at.y += unit
			target = lamp
		_: return {}
	var serial := 1
	var prefix: String = {"shot_target": "ShotTarget", "presence": "PresenceZone", "lamp": "SignalLight", "lever": "Lever"}[kind]
	while scene.has_node("%s_%d" % [prefix, serial]) or scene.has_node("TargetCircuit_%d" % serial):
		serial += 1
	target.name = "%s_%d" % [prefix, serial]
	var circuit_script := preload("res://scripts/ember_mechanism_circuit.gd")
	var created := circuit == null
	if created:
		circuit = circuit_script.new()
		circuit.name = "TargetCircuit_%d" % serial
		circuit.circuit_id = "circuit_" + Crypto.new().generate_random_bytes(8).hex_encode()
	var id := component_id if existing != null else "node_" + Crypto.new().generate_random_bytes(8).hex_encode()
	var helper: Node3D
	var base := ".." if created else str(circuit.get_path_to(scene))
	var path := base.path_join(str(target.name))
	if kind == "shot_target":
		helper = geometry.build(target, kind, id)
		target.add_child(helper)
		path = path.path_join(str(helper.name)).path_join("ShotZone")
	var model := preload("res://scripts/ember_mechanism_graph.gd")
	var row := {"id": id, "kind": kind, "label": model.LABELS[kind], "position": Vector2(40 + circuit.components().size() * 310, 40)}
	if existing != null:
		for candidate in circuit.snapshot().nodes:
			if str(candidate.id) == id: row = candidate; break
	row.erase("pending_binding")
	row.target = path
	var component: Node = circuit_script.make_component(row)
	component.authored_helper = helper
	component.authored_parent = target
	var before: Array = circuit.components()
	var after := before.duplicate()
	if existing != null: after[after.find(existing)] = component
	else: after.append(component)
	var links: Array = circuit.links.duplicate(true)
	var circuit_id := str(circuit.circuit_id)
	_create_action("Разместить объект механизма", scene)
	_add_do_method("_attach_mechanism_object", [scene, target, helper, at, unit])
	_add_do_method("_assign_generated_role", [scene, circuit, created, after, links, circuit_id])
	_add_do_reference(target)
	_add_do_reference(component)
	if existing != null:
		_undo_redo.add_undo_reference(existing)
		var old_helper: Node3D = geometry.helper_for(existing.binding(existing.target_path), id)
		if old_helper != null:
			_preserve_mechanism_helper(existing, old_helper)
			_undo_redo.add_undo_reference(old_helper)
	if created: _add_do_reference(circuit)
	_add_undo_method("_unassign_generated_role", [circuit, created, before, links, circuit_id])
	_add_undo_method("_detach_quest_npc", [target])
	_add_undo_method("_notify_scene_binding_changed", [])
	_commit_action()
	return {"target": target, "circuit": circuit, "id": id}


func _attach_mechanism_object(scene: Node3D, target: Node3D, helper: Node3D, at: Vector3, unit: float) -> void:
	var basis := Basis.from_scale(Vector3.ONE * unit) if helper != null else Basis.IDENTITY
	target.transform = scene.global_transform.affine_inverse() * Transform3D(basis, at)
	scene.add_child(target)
	target.owner = scene
	if helper != null:
		if helper.get_parent() == null: target.add_child(helper)
		helper.owner = scene
		for node in helper.find_children("*", "Node", true, false): node.owner = scene
	else:
		for child in target.find_children("*", "Node", true, false): child.owner = scene


func create_pressure_gate(root: Node3D, at: Vector3, workshop := false) -> Node3D:
	if root == null or _undo_redo == null: return null
	var map := root as EmberMapLoader if root is EmberMapLoader else root.find_child("Map", true, false) as EmberMapLoader
	var builder := preload("res://addons/ember_import/ember_pressure_gate_builder.gd")
	var map_id := map.map_id if map != null else EmberMapTransition.DEFAULT_MAP_ID
	var kit := builder.build_workshop(map_id) if workshop else builder.build(map_id)
	var serial := 1
	while root.has_node("PressureGate_%d" % serial): serial += 1
	kit.name = "PressureGate_%d" % serial
	_create_action("Создать ящик, плиту и проход", root)
	_add_do_method("_attach_quest_placement", [root, kit, at])
	_add_do_reference(kit)
	_add_undo_method("_detach_quest_npc", [kit])
	_commit_action()
	return kit


func create_quest_object_placement(root: Node, crate_at: Vector3, zone_at: Vector3, objective_id: String, quest_document: Dictionary) -> Node3D:
	if root == null or _undo_redo == null or not QuestStore.validation_errors(quest_document).is_empty():
		return null
	var quest := QuestStore.normalized_document(quest_document)
	var quest_id := str(quest.id)
	if EmberObjectInspectorModel.quest_object_zone(root, quest_id, objective_id) != null:
		return null
	var found := false
	var first_goal := false
	for objective in quest.objectives:
		if str(objective.id) == objective_id and str(objective.get("progressMode", "flag")) == "flag":
			found = true
			first_goal = (objective.get("requiresObjectiveIds", []) as Array).is_empty()
			if str(objective.get("textRu", "")) in ["Выполнить цель", "Новая цель"]:
				objective["textRu"] = "Поставить ящик в отмеченную зону"
	if not found:
		return null
	var compound := Node3D.new()
	var serial := 1
	while root.has_node("QuestPlacement_%d" % serial):
		serial += 1
	compound.name = "QuestPlacement_%d" % serial
	var crate := load("res://scripts/ember_world_item_3d.gd").new() as RigidBody3D
	crate.name = "Crate"
	crate.set("pickup_id", "%s_%s_%s" % [quest_id, objective_id, Crypto.new().generate_random_bytes(6).hex_encode()])
	crate.set("item_id", "quest_crate")
	crate.set("carryable", true)
	crate.set("pushable", true)
	crate.set("return_radius", 320.0)
	crate.set("start_quest_id", quest_id if first_goal else "")
	var map := root as EmberMapLoader if root is EmberMapLoader else root.find_child("Map", true, false) as EmberMapLoader
	crate.set("map_id", map.map_id if map != null else EmberMapTransition.DEFAULT_MAP_ID)
	var visual := (load("res://prefabs/items/quest_crate.tscn") as PackedScene).instantiate() as Node3D
	visual.name = "ItemVisual"
	visual.scale = Vector3.ONE * 16.0
	crate.add_child(visual)
	var body_shape := CollisionShape3D.new()
	body_shape.name = "BodyShape"
	body_shape.shape = BoxShape3D.new()
	(body_shape.shape as BoxShape3D).size = Vector3(16, 16, 16)
	body_shape.position.y = 8.0
	crate.add_child(body_shape)
	compound.add_child(crate)
	var zone := load("res://scripts/ember_quest_object_zone.gd").new() as Area3D
	zone.name = "TargetZone"
	zone.set("quest_id", quest_id)
	zone.set("objective_id", objective_id)
	zone.set("target_pickup_id", crate.get("pickup_id"))
	zone.position = zone_at - crate_at
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(40, 28, 40)
	shape.position.y = 14.0
	zone.add_child(shape)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(1.0, 0.78, 0.24)
	for side in 4:
		var bar := MeshInstance3D.new()
		bar.name = "Edge%d" % side
		bar.mesh = BoxMesh.new()
		(bar.mesh as BoxMesh).size = Vector3(40, 0.2, 0.5) if side < 2 else Vector3(0.5, 0.2, 40)
		bar.position = Vector3(0, 0.2, -20 if side == 0 else 20) if side < 2 else Vector3(-20 if side == 2 else 20, 0.2, 0)
		bar.material_override = material
		zone.add_child(bar)
	compound.add_child(zone)
	var previous := QuestStore.snapshot(quest_id)
	_create_action("Создать ящик и зону цели", root)
	_add_do_method("_write_quest", [quest])
	_add_do_method("_attach_quest_placement", [root, compound, crate_at])
	_add_do_reference(compound)
	_add_undo_method("_detach_quest_npc", [compound])
	_add_undo_method("_restore_quest", [previous])
	_commit_action()
	return compound

func _attach_quest_placement(root: Node, compound: Node3D, position: Vector3) -> void:
	var authored: Array[Node] = [compound]
	for node in compound.find_children("*", "Node", true, false):
		var path := compound.get_path_to(node)
		if path.get_name_count() > 1 and path.get_name(0) in ["Crate", "Find"] and path.get_name(1) == "Pickup":
			continue
		if node.owner == null or node.owner == compound:
			authored.append(node)
	compound.transform = root.global_transform.affine_inverse() * Transform3D(Basis.IDENTITY, position) if root is Node3D and root.is_inside_tree() else Transform3D(Basis.IDENTITY, position)
	root.add_child(compound)
	for node in authored:
		node.owner = root


func _own_quest_npc_branch(root: Node, node: Node) -> void:
	node.owner = root
	if not node.scene_file_path.is_empty():
		return
	for child in node.get_children():
		_own_quest_npc_branch(root, child)


func _detach_quest_npc(npc: Node3D) -> void:
	if npc.get_parent() != null:
		npc.get_parent().remove_child(npc)


func unbind_quest_event(
	target: Node,
	event_entry: Dictionary,
	root_override: Node = null,
) -> Dictionary:
	## Removes one projected quest writer from the selected scene object's
	## action chain. Shared chains use copy-on-write so other scene objects keep
	## their behavior. Dialogue writers are intentionally edited in Dialogue
	## Graph because changing one branch could affect many callers.
	var root := root_override if root_override != null else EditorInterface.get_edited_scene_root()
	if root == null or _undo_redo == null or not is_instance_valid(target):
		return _unbind_result(false, "Объект сцены больше недоступен.")
	if str(event_entry.get("documentKind", "")) != "action":
		return _unbind_result(
			false,
			"Событие записано внутри диалога. Откройте его фиолетовую ноду и измените ветку в Dialogue Graph.",
		)
	var conversation := EmberObjectInspectorModel.quest_conversation_target(target)
	if conversation != null:
		if not root.is_ancestor_of(conversation):
			return _unbind_result(false, "Собеседник не принадлежит открытой сцене.")
		var objective_id := str(event_entry.get("targetId", ""))
		var routes: Dictionary = conversation.get("objective_scripts").duplicate(true)
		if not routes.has(objective_id) or str(routes[objective_id]) != str(event_entry.get("documentId", "")):
			return _unbind_result(false, "Этот разговор больше не назначен цели.")
		var remaining := routes.duplicate(true)
		remaining.erase(objective_id)
		_create_action("Отвязать разговор цели", root)
		_add_do_property(conversation, "objective_scripts", remaining)
		_add_undo_property(conversation, "objective_scripts", routes)
		_add_do_method("_refresh_quest_interact", [conversation])
		_add_undo_method("_refresh_quest_interact", [conversation])
		_commit_action()
		return _unbind_result(true, "Разговор цели отвязан; сама цепочка сохранена.")
	var prop := target as EmberVoxelProp
	var interact := target as EmberInteract
	if prop == null and interact != null:
		prop = EmberObjectInspectorModel.voxel_owner(interact)
	if prop != null:
		if not _valid_target(root, prop):
			return _unbind_result(false, "Выбранный объект не принадлежит открытой сцене.")
		interact = prop.get_node_or_null("Interact") as EmberInteract
	elif not _valid_standalone(root, interact):
		return _unbind_result(false, "Выберите объект или самостоятельную зону открытой сцены.")
	if interact == null:
		return _unbind_result(false, "У выбранного объекта нет Ember Interact.")
	var script_id := interact.resolved_action_script_id().strip_edges()
	if script_id.is_empty() or script_id != str(event_entry.get("documentId", "")).strip_edges():
		return _unbind_result(false, "Выбранный объект больше не запускает эту цепочку.")
	var document := ActionScriptStore.document(script_id)
	if document.is_empty():
		return _unbind_result(false, "Цепочка %s не найдена." % script_id)
	document = ActionScriptStore.normalized_document(document)
	var steps: Array = document.get("steps", []).duplicate(true)
	var remove_index := _event_step_index(steps, event_entry)
	if remove_index < 0:
		return _unbind_result(false, "Шаг события уже отсутствует в цепочке %s." % script_id)
	steps.remove_at(remove_index)
	var previous_values := EmberSceneAuthoring.interact_values(interact)
	var next_values := previous_values.duplicate(true)
	var previous_snapshot := ActionScriptStore.snapshot(script_id)
	var reference_count := _action_scene_reference_count(root, script_id)
	var shared := reference_count > 1
	var next_document := document.duplicate(true)
	next_document["steps"] = steps
	var next_id := script_id
	var next_snapshot: Dictionary = {}
	if steps.is_empty():
		next_values["script_id"] = ""
	elif shared:
		next_id = _available_action_id(ActionScriptStore.suggested_id(
			_quest_binding_source_id(prop if prop != null else interact)
		))
		next_snapshot = ActionScriptStore.snapshot(next_id)
		next_document["id"] = next_id
		next_document["nameRu"] = "%s · %s" % [
			str(document.get("nameRu", script_id)),
			_quest_binding_label(prop if prop != null else interact),
		]
		next_values["script_id"] = next_id
	if not steps.is_empty() and not ActionScriptStore.validation_errors(next_document).is_empty():
		return _unbind_result(false, "После отвязки цепочка стала некорректной.")
	next_values = EmberSceneAuthoring.normalized_interact_values(next_values)
	_create_action("Отвязать событие задания", root)
	if steps.is_empty():
		if not shared:
			_add_do_method("_restore_chain", [{"id": script_id, "native": {}, "legacy": {}}])
	elif shared:
		_add_do_method("_write_chain", [next_document])
	else:
		_add_do_method("_write_chain", [next_document])
	for field in EmberSceneAuthoring.INTERACT_FIELDS:
		_add_do_property(interact, field, next_values.get(field, ""))
	for field in EmberSceneAuthoring.INTERACT_FIELDS:
		_add_undo_property(interact, field, previous_values.get(field, ""))
	if shared:
		if not steps.is_empty():
			_add_undo_method("_restore_chain", [next_snapshot])
	else:
		_add_undo_method("_restore_chain", [previous_snapshot])
	_add_do_method("_refresh_quest_interact", [interact])
	_add_undo_method("_refresh_quest_interact", [interact])
	_commit_action()
	var detail := "Событие отвязано от %s" % _quest_binding_label(prop if prop != null else interact)
	if shared and not steps.is_empty():
		detail += " · общая цепочка сохранена, создана %s" % next_id
	elif shared:
		detail += " · общая цепочка сохранена"
	return _unbind_result(true, detail)


func remove_unbound_quest_event(
	event_entry: Dictionary,
	root_override: Node = null,
) -> Dictionary:
	## Removes one orphaned quest writer directly from its canonical action
	## document. This is deliberately unavailable while the open scene still
	## references that document: an author must then select the object and use
	## unbind_quest_event(), which protects shared chains through copy-on-write.
	var root := root_override if root_override != null else EditorInterface.get_edited_scene_root()
	if _undo_redo == null:
		return _unbind_result(false, "История Undo/Redo редактора недоступна.")
	if str(event_entry.get("documentKind", "")) != "action":
		return _unbind_result(
			false,
			"Событие находится в диалоге. Откройте его ноду и удалите запись в Dialogue Graph.",
		)
	var script_id := str(event_entry.get("documentId", "")).strip_edges()
	if script_id.is_empty():
		return _unbind_result(false, "У события нет исходной цепочки.")
	if root != null and _action_scene_reference_count(root, script_id) > 0:
		return _unbind_result(
			false,
			"Цепочка %s всё ещё назначена объекту открытой сцены. Выберите объект и отвяжите событие." % script_id,
		)
	var document := ActionScriptStore.document(script_id)
	if document.is_empty():
		return _unbind_result(false, "Цепочка %s уже удалена." % script_id)
	document = ActionScriptStore.normalized_document(document)
	var steps: Array = document.get("steps", []).duplicate(true)
	var remove_index := _event_step_index(steps, event_entry)
	if remove_index < 0:
		return _unbind_result(false, "Событие уже отсутствует в цепочке %s." % script_id)
	steps.remove_at(remove_index)
	var previous_snapshot := ActionScriptStore.snapshot(script_id)
	var next_document := document.duplicate(true)
	next_document["steps"] = steps
	if not steps.is_empty() and not ActionScriptStore.validation_errors(next_document).is_empty():
		return _unbind_result(false, "После удаления цепочка стала некорректной.")
	_create_action("Удалить лишнее событие задания", root if root != null else self)
	if steps.is_empty():
		_add_do_method("_restore_chain", [{"id": script_id, "native": {}, "legacy": {}}])
	else:
		_add_do_method("_write_chain", [next_document])
	_add_do_method("_notify_scene_binding_changed", [])
	_add_undo_method("_restore_chain", [previous_snapshot])
	_add_undo_method("_notify_scene_binding_changed", [])
	_commit_action()
	return _unbind_result(
		true,
		(
			"Лишняя цепочка %s удалена" % script_id
			if steps.is_empty()
			else "Событие удалено из цепочки %s" % script_id
		),
	)


func remove_chain(prop: EmberVoxelProp, root_override: Node = null) -> bool:
	var root := root_override if root_override != null else EditorInterface.get_edited_scene_root()
	if not _valid_target(root, prop) or _undo_redo == null:
		return false
	var interact := prop.get_node_or_null("Interact") as EmberInteract
	if interact == null:
		return false
	var script_id := interact.resolved_action_script_id().strip_edges()
	if interact.kind == "quest_marker" and interact.quest_id.is_empty():
		# Legacy quest markers store the status flag in script_id. It is not an
		# action-chain owner and must never be deleted from this button.
		return false
	var previous_snapshot := ActionScriptStore.snapshot(script_id)
	if ActionScriptStore.document(script_id).is_empty():
		return false
	_create_action("Удалить Ember цепочку", root)
	_add_do_property(interact, "script_id", "")
	_add_do_method("_restore_chain", [{"id": script_id, "native": {}, "legacy": {}}])
	_add_do_method("_refresh", [prop])
	_add_undo_method("_restore_chain", [previous_snapshot])
	_add_undo_property(interact, "script_id", script_id)
	_add_undo_method("_refresh", [prop])
	_commit_action()
	return true


func save_dialogue(document: Dictionary, root_override: Node = null) -> bool:
	var root := root_override if root_override != null else EditorInterface.get_edited_scene_root()
	if root == null or _undo_redo == null:
		return false
	if not DialogueStore.validation_errors(document).is_empty():
		return false
	var dialogue_id := str(document.get("id", ""))
	var previous_snapshot := DialogueStore.snapshot(dialogue_id)
	_create_action("Сохранить Ember диалог", root)
	_add_do_method("_write_dialogue", [document.duplicate(true)])
	_add_undo_method("_restore_dialogue", [previous_snapshot])
	_commit_action()
	return true


func save_quest_document(document: Dictionary, root_override: Node = null) -> bool:
	var root := root_override if root_override != null else EditorInterface.get_edited_scene_root()
	if root == null or _undo_redo == null or not QuestStore.validation_errors(document).is_empty():
		return false
	var normalized := QuestStore.normalized_document(document)
	var quest_id := str(normalized.get("id", ""))
	var previous_snapshot := QuestStore.snapshot(quest_id)
	_create_action("Сохранить Ember задание", root)
	_add_do_method("_write_quest", [normalized])
	_add_undo_method("_restore_quest", [previous_snapshot])
	_commit_action()
	return true


func save_dialogue_graph(document: Dictionary, root_override: Node = null) -> bool:
	var root := root_override if root_override != null else EditorInterface.get_edited_scene_root()
	if root == null or _undo_redo == null:
		return false
	if not DialogueStore.graph_validation_errors(document).is_empty():
		return false
	var dialogue_id := str(document.get("id", ""))
	var previous_snapshot := DialogueStore.snapshot(dialogue_id)
	_create_action("Сохранить Ember dialogue graph", root)
	_add_do_method("_write_dialogue_graph", [document.duplicate(true)])
	_add_undo_method("_restore_dialogue", [previous_snapshot])
	_commit_action()
	return true


func save_action_script(document: Dictionary, root_override: Node = null) -> bool:
	var root := root_override if root_override != null else EditorInterface.get_edited_scene_root()
	if root == null or _undo_redo == null:
		return false
	var persisted_document := document.duplicate(true)
	persisted_document.erase("_editorQuestId")
	var normalized_document := ActionScriptStore.normalized_document(persisted_document)
	if not ActionScriptStore.validation_errors(normalized_document).is_empty():
		return false
	var script_id := str(normalized_document.get("id", ""))
	var previous_snapshot := ActionScriptStore.snapshot(script_id)
	_create_action("Сохранить Ember цепочку", root)
	_add_do_method("_write_chain", [normalized_document])
	_add_undo_method("_restore_chain", [previous_snapshot])
	_commit_action()
	return true


func save_shop(document: Dictionary, root_override: Node = null) -> bool:
	var root := root_override if root_override != null else EditorInterface.get_edited_scene_root()
	if root == null or _undo_redo == null or not ShopStore.validation_errors(document).is_empty():
		return false
	var shop_id := str(document.get("id", ""))
	var previous_snapshot := ShopStore.snapshot(shop_id)
	_create_action("Сохранить Ember магазин", root)
	_add_do_method("_write_shop", [document.duplicate(true)])
	_add_undo_method("_restore_shop", [previous_snapshot])
	_commit_action()
	return true


func save_item(document: Dictionary, root_override: Node = null) -> bool:
	var root := root_override if root_override != null else EditorInterface.get_edited_scene_root()
	if root == null or _undo_redo == null or not ItemStore.validation_errors(document).is_empty():
		return false
	var item_id := str(document.get("id", ""))
	var previous_snapshot := ItemStore.snapshot(item_id)
	_create_action("Сохранить Ember предмет", root)
	_add_do_method("_write_item", [document.duplicate(true)])
	_add_undo_method("_restore_item", [previous_snapshot])
	_commit_action()
	return true


func migrate_voxel_model(model_id: String, root_override: Node = null) -> bool:
	var root := root_override if root_override != null else EditorInterface.get_edited_scene_root()
	if root == null or _undo_redo == null or not VoxelModelStore.can_import_legacy(model_id):
		return false
	var previous_snapshot := VoxelModelStore.snapshot(model_id)
	_create_action("Перенести Ember voxel-модель в Godot Resource", root)
	_add_do_method("_migrate_voxel_model", [model_id])
	_add_undo_method("_restore_voxel_model", [previous_snapshot])
	_commit_action()
	return true


func migrate_voxel_models(model_ids: Array[String], root_override: Node = null) -> bool:
	var root := root_override if root_override != null else EditorInterface.get_edited_scene_root()
	if root == null or _undo_redo == null or model_ids.is_empty():
		return false
	var snapshots: Array[Dictionary] = []
	for model_id in model_ids:
		if not VoxelModelStore.can_import_legacy(model_id):
			return false
		snapshots.append(VoxelModelStore.snapshot(model_id))
	_create_action("Перенести %d Ember voxel-моделей в Godot Resources" % model_ids.size(), root)
	_add_do_method("_migrate_voxel_models", [model_ids.duplicate()])
	_add_undo_method("_restore_voxel_models", [snapshots])
	_commit_action()
	return true


func save_quest_for_interact(
	interact: EmberInteract,
	document: Dictionary,
	root_override: Node = null,
) -> bool:
	var root := root_override if root_override != null else EditorInterface.get_edited_scene_root()
	if (
		root == null
		or _undo_redo == null
		or not is_instance_valid(interact)
		or not root.is_ancestor_of(interact)
		or interact.kind != "quest_marker"
		or not QuestStore.validation_errors(document).is_empty()
	):
		return false
	var normalized := QuestStore.normalized_document(document)
	var quest_id := str(normalized.get("id", ""))
	var previous_snapshot := QuestStore.snapshot(quest_id)
	var previous_quest_id := interact.quest_id
	var previous_script_id := interact.script_id
	var next_script_id := previous_script_id
	if not QuestStore.document_for_progress_flag(previous_script_id).is_empty():
		next_script_id = ""
	_create_action("Сохранить Ember задание", root)
	_add_do_method("_write_quest", [normalized])
	_add_do_property(interact, "quest_id", quest_id)
	_add_do_property(interact, "script_id", next_script_id)
	_add_do_method("_refresh_quest_interact", [interact])
	_add_undo_method("_restore_quest", [previous_snapshot])
	_add_undo_property(interact, "quest_id", previous_quest_id)
	_add_undo_property(interact, "script_id", previous_script_id)
	_add_undo_method("_refresh_quest_interact", [interact])
	_commit_action()
	return true


func create_standalone_trigger(root: Node, world_position: Vector3) -> EmberInteract:
	if root == null or _undo_redo == null:
		return null
	var map := root.find_child("Map", true, false) as EmberMapLoader
	var tile_size := map.imported_tile_size if map != null and map.imported_tile_size > 0.0 else 16.0
	var parent := root.get_node_or_null(EmberSceneAuthoring.STANDALONE_TRIGGER_CONTAINER) as Node3D
	var created_parent := parent == null
	if parent == null:
		parent = Node3D.new()
		parent.name = EmberSceneAuthoring.STANDALONE_TRIGGER_CONTAINER
	var interact := EmberSceneAuthoring.make_standalone_trigger(tile_size)
	interact.name = EmberSceneAuthoring.next_standalone_trigger_name(root)
	_create_action("Создать самостоятельную Ember зону", root)
	_add_do_method("_attach_standalone", [root, parent, interact, world_position])
	_add_do_reference(parent)
	_add_do_reference(interact)
	_add_undo_method("_detach_standalone", [root, parent, interact, created_parent])
	_add_undo_reference(parent)
	_add_undo_reference(interact)
	_commit_action()
	return interact


func save_standalone(interact: EmberInteract, values: Dictionary, root_override: Node = null) -> bool:
	var root := root_override if root_override != null else EditorInterface.get_edited_scene_root()
	if not _valid_standalone(root, interact) or _undo_redo == null:
		return false
	var normalized := EmberSceneAuthoring.normalized_interact_values(values)
	var previous := EmberSceneAuthoring.interact_values(interact)
	if previous == normalized:
		_refresh_standalone(interact)
		return true
	_create_action("Изменить самостоятельный Ember Interact", root)
	for field in EmberSceneAuthoring.INTERACT_FIELDS:
		_add_do_property(interact, field, normalized.get(field, ""))
	for field in EmberSceneAuthoring.INTERACT_FIELDS:
		_add_undo_property(interact, field, previous.get(field, ""))
	_add_do_method("_refresh_standalone", [interact])
	_add_undo_method("_refresh_standalone", [interact])
	_commit_action()
	return true


func save_standalone_chain(
	interact: EmberInteract,
	document: Dictionary,
	root_override: Node = null,
	quest_document: Dictionary = {},
) -> bool:
	var root := root_override if root_override != null else EditorInterface.get_edited_scene_root()
	if not _valid_standalone(root, interact) or _undo_redo == null:
		return false
	var requested_quest_id := str(document.get("_editorQuestId", "")).strip_edges()
	var quest_to_write: Dictionary = {}
	var previous_quest_snapshot: Dictionary = {}
	if not quest_document.is_empty():
		quest_to_write = QuestStore.normalized_document(quest_document)
		if (
			not QuestStore.validation_errors(quest_to_write).is_empty()
			or str(quest_to_write.get("id", "")) != requested_quest_id
		):
			return false
		previous_quest_snapshot = QuestStore.snapshot(requested_quest_id)
	var persisted_document := document.duplicate(true)
	persisted_document.erase("_editorQuestId")
	var normalized_document := ActionScriptStore.normalized_document(persisted_document)
	if not ActionScriptStore.validation_errors(normalized_document).is_empty():
		return false
	var script_id := str(normalized_document.get("id", ""))
	var previous_snapshot := ActionScriptStore.snapshot(script_id)
	var previous_values := EmberSceneAuthoring.interact_values(interact)
	var next_values := previous_values.duplicate(true)
	if interact.kind == "quest_marker" and not requested_quest_id.is_empty():
		next_values["quest_id"] = requested_quest_id
	next_values["script_id"] = script_id
	next_values = EmberSceneAuthoring.normalized_interact_values(next_values)
	_create_action("Сохранить цепочку самостоятельной зоны", root)
	_add_optional_quest_do(quest_to_write)
	_add_do_method("_write_chain", [normalized_document])
	for field in EmberSceneAuthoring.INTERACT_FIELDS:
		_add_do_property(interact, field, next_values.get(field, ""))
	for field in EmberSceneAuthoring.INTERACT_FIELDS:
		_add_undo_property(interact, field, previous_values.get(field, ""))
	_add_undo_method("_restore_chain", [previous_snapshot])
	_add_optional_quest_undo(previous_quest_snapshot)
	_add_do_method("_refresh_standalone", [interact])
	_add_undo_method("_refresh_standalone", [interact])
	_commit_action()
	return true


func remove_standalone_chain(interact: EmberInteract, root_override: Node = null) -> bool:
	var root := root_override if root_override != null else EditorInterface.get_edited_scene_root()
	if not _valid_standalone(root, interact) or _undo_redo == null:
		return false
	var script_id := interact.script_id.strip_edges()
	var previous_snapshot := ActionScriptStore.snapshot(script_id)
	if ActionScriptStore.document(script_id).is_empty():
		return false
	_create_action("Удалить цепочку самостоятельной зоны", root)
	_add_do_property(interact, "script_id", "")
	_add_do_method("_restore_chain", [{"id": script_id, "native": {}, "legacy": {}}])
	_add_do_method("_refresh_standalone", [interact])
	_add_undo_method("_restore_chain", [previous_snapshot])
	_add_undo_property(interact, "script_id", script_id)
	_add_undo_method("_refresh_standalone", [interact])
	_commit_action()
	return true


func save_standalone_bounds(
	interact: EmberInteract,
	size: Vector3,
	root_override: Node = null,
) -> bool:
	var root := root_override if root_override != null else EditorInterface.get_edited_scene_root()
	if not _valid_standalone(root, interact) or _undo_redo == null:
		return false
	var shape_node := interact.get_node_or_null("Shape") as CollisionShape3D
	var box := shape_node.shape as BoxShape3D if shape_node != null else null
	if box == null:
		return false
	var next := Vector3(maxf(1.0, size.x), maxf(1.0, size.y), maxf(1.0, size.z))
	if box.size.is_equal_approx(next):
		return true
	_create_action("Изменить размер Ember зоны", root)
	_add_do_property(box, "size", next)
	_add_undo_property(box, "size", box.size)
	_add_do_method("_refresh_standalone", [interact])
	_add_undo_method("_refresh_standalone", [interact])
	_commit_action()
	return true


func remove_standalone(interact: EmberInteract, root_override: Node = null) -> bool:
	var root := root_override if root_override != null else EditorInterface.get_edited_scene_root()
	if not _valid_standalone(root, interact) or _undo_redo == null:
		return false
	var parent := interact.get_parent()
	var local_transform := interact.transform
	_create_action("Удалить самостоятельную Ember зону", root)
	_add_do_method("_detach_standalone", [root, parent, interact, false])
	_add_undo_method("_reattach_standalone", [root, parent, interact, local_transform])
	_add_undo_reference(interact)
	_commit_action()
	return true


func _add(root: Node, prop: EmberVoxelProp, values: Dictionary) -> bool:
	var map := _map_owner(prop)
	var tile_size := map.imported_tile_size if map != null and map.imported_tile_size > 0.0 else 16.0
	var interact := EmberSceneAuthoring.make_interact(values, tile_size)
	_create_action("Добавить Ember Interact", root)
	_add_do_method("_attach", [root, prop, interact])
	_add_do_reference(interact)
	_add_undo_method("_detach", [prop, interact])
	_commit_action()
	return true


func _edit(root: Node, prop: EmberVoxelProp, interact: EmberInteract, values: Dictionary) -> bool:
	var previous := EmberSceneAuthoring.interact_values(interact)
	if previous == values:
		_refresh(prop)
		return true
	_create_action("Изменить Ember Interact", root)
	for field in EmberSceneAuthoring.INTERACT_FIELDS:
		_add_do_property(interact, field, values.get(field, ""))
	for field in EmberSceneAuthoring.INTERACT_FIELDS:
		_add_undo_property(interact, field, previous.get(field, ""))
	_add_do_method("_refresh", [prop])
	_add_undo_method("_refresh", [prop])
	_commit_action()
	return true


func _attach(root: Node, prop: EmberVoxelProp, interact: EmberInteract) -> void:
	EmberSceneAuthoring.attach_interact(root, prop, interact)
	_refresh(prop)


func _detach(prop: EmberVoxelProp, interact: EmberInteract) -> void:
	EmberSceneAuthoring.detach_interact(prop, interact)
	_refresh(prop)


func _attach_standalone(root: Node, parent: Node3D, interact: EmberInteract, world_position: Vector3) -> void:
	if parent.get_parent() != root:
		root.add_child(parent)
	parent.owner = root
	if interact.get_parent() != parent:
		parent.add_child(interact)
	# Editor scenes are normally inside the SceneTree, but the same authoring
	# contract is exercised on detached GEN_EDIT_STATE instances in tests.
	# AuthoredTriggers itself deliberately has an identity transform.
	if parent.is_inside_tree():
		interact.global_position = world_position
	else:
		interact.position = world_position
	_own_subtree(root, interact)
	_refresh_standalone(interact)


func _reattach_standalone(root: Node, parent: Node, interact: EmberInteract, local_transform: Transform3D) -> void:
	if parent.get_parent() != root:
		root.add_child(parent)
	parent.owner = root
	if interact.get_parent() != parent:
		parent.add_child(interact)
	interact.transform = local_transform
	_own_subtree(root, interact)
	_refresh_standalone(interact)


func _detach_standalone(root: Node, parent: Node, interact: EmberInteract, remove_empty_parent: bool) -> void:
	if interact.get_parent() == parent:
		_own_subtree(null, interact)
		parent.remove_child(interact)
	if remove_empty_parent and parent.get_parent() == root and parent.get_child_count() == 0:
		parent.owner = null
		root.remove_child(parent)


func _write_chain(document: Dictionary) -> void:
	var error := ActionScriptStore.write_document(document)
	if error != OK:
		push_error("Ember Inspector: action-chain write failed (%s)." % error)
		return
	_refresh_filesystem()


func _restore_chain(previous_snapshot: Dictionary) -> void:
	var error := ActionScriptStore.restore_snapshot(previous_snapshot)
	if error != OK:
		push_error("Ember Inspector: action-chain undo failed (%s)." % error)
		return
	_refresh_filesystem()


func _write_shop(document: Dictionary) -> void:
	var error := ShopStore.write_document(document)
	if error != OK:
		push_error("Ember Inspector: shop write failed (%s)." % error)
		return
	_refresh_filesystem()


func _restore_shop(previous_snapshot: Dictionary) -> void:
	var error := ShopStore.restore_snapshot(previous_snapshot)
	if error != OK:
		push_error("Ember Inspector: shop undo failed (%s)." % error)
		return
	_refresh_filesystem()


func _write_item(document: Dictionary) -> void:
	var error := ItemStore.write_document(document)
	if error != OK:
		push_error("Ember Inspector: item write failed (%s)." % error)
		return
	_refresh_filesystem()


func _restore_item(previous_snapshot: Dictionary) -> void:
	var error := ItemStore.restore_snapshot(previous_snapshot)
	if error != OK:
		push_error("Ember Inspector: item undo failed (%s)." % error)
		return
	_refresh_filesystem()


func _migrate_voxel_model(model_id: String) -> void:
	var error := VoxelModelStore.migrate_to_native(model_id)
	if error != OK:
		push_error("Ember Inspector: voxel migration failed (%s)." % error)
		return
	_refresh_filesystem()
	voxel_model_changed.emit(model_id)


func _migrate_voxel_models(model_ids: Array[String]) -> void:
	var error := VoxelModelStore.migrate_batch_to_native(model_ids)
	if error != OK:
		push_error("Ember Inspector: voxel batch migration failed (%s)." % error)
		return
	_refresh_filesystem()
	for model_id in model_ids:
		voxel_model_changed.emit(model_id)


func _restore_voxel_model(previous_snapshot: Dictionary) -> void:
	var error := VoxelModelStore.restore_snapshot(previous_snapshot)
	if error != OK:
		push_error("Ember Inspector: voxel migration undo failed (%s)." % error)
		return
	_refresh_filesystem()
	voxel_model_changed.emit(str(previous_snapshot.get("modelId", "")))


func _restore_voxel_models(previous_snapshots: Array[Dictionary]) -> void:
	var error := VoxelModelStore.restore_snapshots(previous_snapshots)
	if error != OK:
		push_error("Ember Inspector: voxel batch migration undo failed (%s)." % error)
		return
	_refresh_filesystem()
	for snapshot_value in previous_snapshots:
		voxel_model_changed.emit(str(snapshot_value.get("modelId", "")))


func _write_quest(document: Dictionary) -> void:
	var error := QuestStore.write_document(document)
	if error != OK:
		push_error("Ember Inspector: quest write failed (%s)." % error)
		return
	_refresh_filesystem()


func _restore_quest(previous_snapshot: Dictionary) -> void:
	var error := QuestStore.restore_snapshot(previous_snapshot)
	if error != OK:
		push_error("Ember Inspector: quest undo failed (%s)." % error)
		return
	_refresh_filesystem()


func _write_dialogue(document: Dictionary) -> void:
	var error := DialogueStore.write_document(document)
	if error != OK:
		push_error("Ember Inspector: dialogue write failed (%s)." % error)
		return
	_refresh_filesystem()


func _write_dialogue_graph(document: Dictionary) -> void:
	var error := DialogueStore.write_graph_document(document)
	if error != OK:
		push_error("Ember Inspector: dialogue graph write failed (%s)." % error)
		return
	_refresh_filesystem()


func _restore_dialogue(previous_snapshot: Dictionary) -> void:
	var error := DialogueStore.restore_snapshot(previous_snapshot)
	if error != OK:
		push_error("Ember Inspector: dialogue undo failed (%s)." % error)
		return
	_refresh_filesystem()


func _refresh_filesystem() -> void:
	if Engine.is_editor_hint():
		preload("res://addons/ember_import/ember_editor_filesystem.gd").request(null, true)


func _refresh(prop: EmberVoxelProp) -> void:
	if not is_instance_valid(prop):
		return
	prop.notify_property_list_changed()
	scene_binding_changed.emit()
	if Engine.is_editor_hint():
		call_deferred("_refresh_editor_inspector", prop)


func _refresh_standalone(interact: EmberInteract) -> void:
	if not is_instance_valid(interact):
		return
	interact.refresh_runtime_binding()
	interact.notify_property_list_changed()
	interact.update_gizmos()
	scene_binding_changed.emit()
	if Engine.is_editor_hint():
		call_deferred("_refresh_editor_standalone", interact)


func _refresh_quest_interact(interact: EmberInteract) -> void:
	if not is_instance_valid(interact):
		return
	var prop := EmberObjectInspectorModel.voxel_owner(interact)
	if prop != null:
		_refresh(prop)
	else:
		_refresh_standalone(interact)


func _notify_scene_binding_changed() -> void:
	scene_binding_changed.emit()


func _refresh_editor_standalone(interact: EmberInteract) -> void:
	if is_instance_valid(interact) and EditorInterface.get_inspector().get_edited_object() == interact:
		EditorInterface.inspect_object(interact)


func _refresh_editor_inspector(prop: EmberVoxelProp) -> void:
	if not is_instance_valid(prop):
		return
	var edited := EditorInterface.get_inspector().get_edited_object()
	var node := edited as Node
	while node != null:
		if node == prop:
			EditorInterface.inspect_object(prop)
			return
		node = node.get_parent()


func _valid_target(root: Node, prop: EmberVoxelProp) -> bool:
	return root != null and is_instance_valid(prop) and (prop == root or root.is_ancestor_of(prop))


func _valid_standalone(root: Node, interact: EmberInteract) -> bool:
	return (
		root != null
		and is_instance_valid(interact)
		and root.is_ancestor_of(interact)
		and EmberObjectInspectorModel.voxel_owner(interact) == null
	)


func _quest_binding_source_id(target: Node) -> String:
	if target is EmberVoxelProp:
		var prop := target as EmberVoxelProp
		if not prop.placement_id.strip_edges().is_empty():
			return prop.placement_id
	return str(target.name) if target != null else "quest_object"


func _quest_binding_label(target: Node) -> String:
	var source := _quest_binding_source_id(target).strip_edges()
	return source if not source.is_empty() else "объект"


func _available_action_id(suggested: String) -> String:
	var base := suggested if ActionScriptStore.valid_id(suggested) else "quest_object_actions"
	var candidate := base
	var suffix := 2
	while ActionScriptStore.exists(candidate):
		candidate = "%s_%d" % [base, suffix]
		suffix += 1
	return candidate


func _contains_action_step(steps: Array, expected: Dictionary) -> bool:
	for raw_step in steps:
		if typeof(raw_step) != TYPE_DICTIONARY:
			continue
		var step: Dictionary = raw_step
		if (
			str(step.get("type", "")) == str(expected.get("type", ""))
			and str(step.get("flag", "")) == str(expected.get("flag", ""))
			and step.get("value", true) == expected.get("value", true)
		):
			return true
	return false


func _event_step_index(steps: Array, event_entry: Dictionary) -> int:
	var writer_index := int(event_entry.get("writerIndex", -1))
	if writer_index >= 0 and writer_index < steps.size():
		var indexed: Variant = steps[writer_index]
		if typeof(indexed) == TYPE_DICTIONARY and _event_step_matches(indexed, event_entry):
			return writer_index
	for index in steps.size():
		var raw_step: Variant = steps[index]
		if typeof(raw_step) == TYPE_DICTIONARY and _event_step_matches(raw_step, event_entry):
			return index
	return -1


func _event_step_matches(step: Dictionary, event_entry: Dictionary) -> bool:
	return (
		str(step.get("type", "")) == "set_flag"
		and str(step.get("flag", "")) == str(event_entry.get("flag", ""))
		and step.get("value", true) == event_entry.get("value", true)
	)


func _action_scene_reference_count(root: Node, script_id: String) -> int:
	if root == null or script_id.is_empty():
		return 0
	var count := 0
	if root is EmberInteract and (root as EmberInteract).resolved_action_script_id() == script_id:
		count += 1
	if root is EmberInteract and EmberObjectInspectorModel.quest_conversation_target(root) != null:
		var routes := (root.get("objective_scripts") as Dictionary).values()
		for property in ["available_script_id", "active_fallback_script_id", "completed_script_id"]:
			routes.append(root.get(property))
		for routed_id in routes:
			if str(routed_id) == script_id:
				count += 1
	for child in root.get_children():
		count += _action_scene_reference_count(child, script_id)
	return count


func _unbind_result(ok: bool, message: String) -> Dictionary:
	return {"ok": ok, "message": message}


func _add_optional_quest_do(quest_document: Dictionary) -> void:
	if not quest_document.is_empty():
		_add_do_method("_write_quest", [quest_document])


func _add_optional_quest_undo(previous_snapshot: Dictionary) -> void:
	if not previous_snapshot.is_empty():
		_add_undo_method("_restore_quest", [previous_snapshot])


func _own_subtree(root: Node, node: Node) -> void:
	node.owner = root
	for child in node.get_children():
		_own_subtree(root, child)


func _map_owner(node: Node) -> EmberMapLoader:
	var current := node
	while current != null:
		if current is EmberMapLoader:
			return current as EmberMapLoader
		current = current.get_parent()
	return null


func _create_action(title: String, context: Object) -> void:
	if _undo_redo is EditorUndoRedoManager:
		(_undo_redo as EditorUndoRedoManager).create_action(title, UndoRedo.MERGE_DISABLE, context)
	else:
		(_undo_redo as UndoRedo).create_action(title, UndoRedo.MERGE_DISABLE)


func _add_do_method(method: StringName, arguments: Array) -> void:
	if _undo_redo is EditorUndoRedoManager:
		Callable(_undo_redo, "add_do_method").callv([self, method] + arguments)
	else:
		(_undo_redo as UndoRedo).add_do_method(Callable(self, method).bindv(arguments))


func _add_undo_method(method: StringName, arguments: Array) -> void:
	if _undo_redo is EditorUndoRedoManager:
		Callable(_undo_redo, "add_undo_method").callv([self, method] + arguments)
	else:
		(_undo_redo as UndoRedo).add_undo_method(Callable(self, method).bindv(arguments))


func _add_do_property(object: Object, property: StringName, value: Variant) -> void:
	if _undo_redo is EditorUndoRedoManager:
		(_undo_redo as EditorUndoRedoManager).add_do_property(object, property, value)
	else:
		(_undo_redo as UndoRedo).add_do_property(object, property, value)


func _add_undo_property(object: Object, property: StringName, value: Variant) -> void:
	if _undo_redo is EditorUndoRedoManager:
		(_undo_redo as EditorUndoRedoManager).add_undo_property(object, property, value)
	else:
		(_undo_redo as UndoRedo).add_undo_property(object, property, value)


func _add_do_reference(object: Object) -> void:
	if _undo_redo is EditorUndoRedoManager:
		(_undo_redo as EditorUndoRedoManager).add_do_reference(object)
	else:
		(_undo_redo as UndoRedo).add_do_reference(object)


func _add_undo_reference(object: Object) -> void:
	if _undo_redo is EditorUndoRedoManager:
		(_undo_redo as EditorUndoRedoManager).add_undo_reference(object)
	else:
		(_undo_redo as UndoRedo).add_undo_reference(object)


func _commit_action() -> void:
	if _undo_redo is EditorUndoRedoManager:
		(_undo_redo as EditorUndoRedoManager).commit_action()
	else:
		(_undo_redo as UndoRedo).commit_action()
