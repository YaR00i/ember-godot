class_name EmberActionScript
extends RefCounted
## Read-only action-list queue builder over the existing JOI scripts/scenes.
## Runtime side effects stay in EmberExploreState and EmberInteractionUi.

const MAX_DEPTH := 8


static func queue_for(ref_id: String, require_complete := false) -> Dictionary:
	var clean_id := ref_id.strip_edges()
	if clean_id.is_empty():
		return {"ok": false, "steps": [], "error": "Пустой scriptId"}
	var steps: Array[Dictionary] = []
	var found := _append_ref(clean_id, steps, {}, 0, require_complete)
	return {
		"ok": found,
		"steps": steps,
		"error": "" if found else "Сценарий не найден: %s" % clean_id,
	}


static func victory_plan(ref_id: String) -> Dictionary:
	var result := {"ok": true, "effects": [], "presentation": []}
	if ref_id.is_empty():
		return result
	var built := queue_for(ref_id, true)
	if not built.ok:
		return built
	for step: Dictionary in built.steps:
		match str(step.type):
			"give_item", "set_flag", "set_active_party", "exchange_items", "handover_quest_items":
				result.effects.append(step)
			"wait":
				result.presentation.append(step)
			"talk":
				if not _is_presentation_dialogue(str(step.dialogueId)):
					return {"ok": false, "error": "Диалог победы должен показывать текст без изменения флагов: %s" % step.dialogueId}
				result.presentation.append(step)
			_:
				return {"ok": false, "error": "Действие %s нельзя завершить при сохранении победы." % step.type}
	return result


static func _is_presentation_dialogue(id: String) -> bool:
	var dialogue := EmberInteractionContent.dialogue_for_id(id)
	var steps: Variant = dialogue.get("steps")
	if not steps is Array or steps.is_empty():
		return false
	for step in steps:
		if not step is Dictionary or str(step.get("type", "")) == "set_flag":
			return false
		var options: Variant = step.get("options", [])
		if not options is Array:
			return false
		for option in options:
			if not option is Dictionary:
				return false
			var flags: Variant = option.get("setFlags", {})
			if not flags is Dictionary or not flags.is_empty():
				return false
	return true


static func _append_ref(
	ref_id: String,
	result: Array[Dictionary],
	visiting: Dictionary,
	depth: int,
	require_complete: bool,
) -> bool:
	if depth > MAX_DEPTH or visiting.has(ref_id):
		return false
	var resolved := EmberInteractionContent.resolve_script_ref(ref_id)
	if resolved.is_empty():
		return false
	if str(resolved.get("kind", "")) == "scene":
		result.append({"type": "talk", "dialogueId": ref_id})
		return true
	var data: Dictionary = resolved.get("data", {})
	var raw_steps: Variant = data.get("steps", [])
	if typeof(raw_steps) != TYPE_ARRAY:
		return not require_complete
	var nested_visiting := visiting.duplicate()
	nested_visiting[ref_id] = true
	for raw_step in raw_steps:
		if typeof(raw_step) != TYPE_DICTIONARY:
			if require_complete:
				return false
			continue
		var step: Dictionary = raw_step
		if str(step.get("type", "")) == "run_script":
			var nested_id := str(step.get("scriptId", "")).strip_edges()
			if not _append_ref(nested_id, result, nested_visiting, depth + 1, require_complete) and require_complete:
				return false
			continue
		var normalized := _normalize_step(step)
		if not normalized.is_empty():
			result.append(normalized)
		elif require_complete:
			return false
	return true


static func _normalize_step(step: Dictionary) -> Dictionary:
	match str(step.get("type", "")):
		"play_cutscene":
			var id := str(step.get("presentationId", "")).strip_edges()
			# A broken binding must abort at runtime, never disappear before a reward.
			return {"type": "play_cutscene", "presentationId": id}
		"talk":
			var dialogue_id := str(step.get("dialogueId", "")).strip_edges()
			return {"type": "talk", "dialogueId": dialogue_id} if not dialogue_id.is_empty() else {}
		"give_item":
			var item_id := str(step.get("itemId", "")).strip_edges()
			if item_id.is_empty():
				return {}
			var count := maxi(1, roundi(float(step.get("count", 1))))
			return {"type": "give_item", "itemId": item_id, "count": count}
		"set_flag":
			var flag_id := str(step.get("flag", "")).strip_edges()
			var value: Variant = step.get("value", null)
			if flag_id.is_empty() or not _is_flag_value(value):
				return {}
			return {"type": "set_flag", "flag": flag_id, "value": value}
		"set_active_party":
			var hero_ids: Variant = step.get("heroIds", [])
			# Keep malformed author data in the queue so playback fails visibly.
			return {"type": "set_active_party", "heroIds": hero_ids}
		"handover_quest_items":
			return {"type": "handover_quest_items", "questId": str(step.get("questId", "")), "objectiveId": str(step.get("objectiveId", "")), "rewards": step.get("rewards", {}).duplicate()}
		"exchange_items":
			if not step.get("costs",{}) is Dictionary or not step.get("rewards",{}) is Dictionary: return {}
			return {"type":"exchange_items","costs":step.get("costs",{}).duplicate(),"rewards":step.get("rewards",{}).duplicate()}
		"wait":
			# Normalization preserves authored timing. EmberInteractionUi owns the
			# asynchronous pause so the resolver remains a pure content boundary.
			return {"type": "wait", "sec": maxf(0.0, float(step.get("sec", 0.0)))}
		"open_shop":
			var shop_id := str(step.get("shopId", "")).strip_edges()
			return {"type": "open_shop", "shopId": shop_id} if not shop_id.is_empty() else {}
		"change_map":
			var target_map_id := str(step.get("targetMapId", "")).strip_edges()
			if target_map_id.is_empty():
				return {}
			var result := {"type": "change_map", "targetMapId": target_map_id}
			var target_region_id := str(step.get("targetRegionId", "")).strip_edges()
			if not target_region_id.is_empty():
				result["targetRegionId"] = target_region_id
			return result
		"start_battle":
			var encounter_id := str(step.get("encounterId", "")).strip_edges()
			return {"type": "start_battle", "encounterId": encounter_id} if not encounter_id.is_empty() else {}
	return {}


static func _is_flag_value(value: Variant) -> bool:
	return (
		typeof(value) == TYPE_BOOL
		or typeof(value) == TYPE_STRING
		or typeof(value) == TYPE_INT
		or (typeof(value) == TYPE_FLOAT and is_finite(float(value)))
	)
