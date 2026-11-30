@tool
extends "res://scripts/ember_interact.gd"
## Routes the existing action owner from the existing quest projection.
@export var display_name := "Собеседник"
@export var objective_scripts: Dictionary = {}
@export var completed_script_id := ""
@export var available_script_id := ""
@export var active_fallback_script_id := ""
@export var model_preset: PackedScene:
	set(value):
		model_preset = value
		if is_inside_tree(): _refresh_model.call_deferred()

var _preset_visual: Node3D


func quest_conversation_settings() -> Dictionary:
	return {
		"quest_id": quest_id,
		"objective_scripts": objective_scripts.duplicate(true),
		"available_script_id": available_script_id,
		"active_fallback_script_id": active_fallback_script_id,
		"completed_script_id": completed_script_id,
		"condition_flag_id": condition_flag_id,
		"condition_expected": condition_expected,
		"condition_value": condition_value,
		"fallback_script_id": fallback_script_id,
		"one_shot": one_shot,
		"completion_flag_id": completion_flag_id,
	}


func _ready() -> void:
	super._ready()
	_refresh_model.call_deferred()


func _refresh_model() -> void:
	var parent := get_parent()
	if not is_inside_tree() or parent == null:
		return
	var original := get_node_or_null("Visual") as Node3D
	if original == null:
		original = parent.get_node_or_null("Visual") as Node3D
	if original == null:
		return
	var visual_parent := original.get_parent()
	if model_preset == null and not is_instance_valid(_preset_visual):
		return
	if is_instance_valid(_preset_visual):
		_preset_visual.get_parent().remove_child(_preset_visual)
		_preset_visual.queue_free()
		_preset_visual = null
	if model_preset != null and model_preset.resource_path != original.scene_file_path:
		var model := model_preset.instantiate()
		if model is Node3D:
			_preset_visual = model
			visual_parent.add_child(_preset_visual, false, Node.INTERNAL_MODE_BACK)
			_preset_visual.transform = original.transform
		elif model != null:
			model.free()
	original.visible = _preset_visual == null

func prompt() -> String:
	if not interaction_prompt.is_empty(): return super.prompt()
	return "Поговорить: "+display_name

func runtime_route(flags_override: Variant = null) -> Dictionary:
	var progress := _progress()
	var flags: Dictionary = flags_override if flags_override is Dictionary else (progress.flags if progress != null else {})
	var gate := super.runtime_route(flags)
	if not gate.available or not gate.primary:
		return gate
	var definition := EmberQuestCatalog.definition(quest_id)
	if definition.is_empty():
		gate["available"] = not str(gate.scriptId).is_empty()
		return gate
	var projected := EmberQuestCatalog.projection(definition, flags)
	var script_id_to_run := ""
	match projected.status:
		"done":
			script_id_to_run = completed_script_id
		"available":
			script_id_to_run = available_script_id
	if script_id_to_run.is_empty():
		for objective in projected.objectives:
			if not objective.available:
				continue
			script_id_to_run = str(objective_scripts.get(str(objective.id), ""))
			if not script_id_to_run.is_empty() or active_fallback_script_id.is_empty():
				break
	if script_id_to_run.is_empty() and projected.status == "active":
		script_id_to_run = active_fallback_script_id
	return {"available": not script_id_to_run.is_empty(), "scriptId": script_id_to_run, "primary": true, "reason": ""}
