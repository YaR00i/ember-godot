@tool
extends Resource
## A portable circuit document. Scene paths are supplied at the destination.
const Model = preload("res://scripts/ember_mechanism_graph.gd")
const Notes = preload("res://scripts/ember_mechanism_notes.gd")
const Groups = preload("res://scripts/ember_mechanism_groups.gd")
const BINDINGS := ["target", "crate", "clearance", "stop", "waypoints"]
const SETTINGS := ["id", "kind", "label", "position", "offset", "seconds", "settle",
	"return_on_off", "start_closed", "socket_item", "hold_seconds", "presence_tag",
	"pulse_count", "input_count", "active_required", "reset_on_wrong", "required_weight", "character_weight", "pull_acceleration",
	"companion_hero_id", "companion_completion_flag", "companion_latch", "property_rule", "quest_binding"]

@export var title := ""
@export var document: Dictionary = {}
@export var allow_reset := false

func capture(circuit: Node3D) -> void:
	title = str(circuit.name)
	allow_reset = circuit.allow_reset
	var snapshot: Dictionary = circuit.snapshot()
	var nodes: Array[Dictionary] = []
	for original in snapshot.nodes:
		var row := {}
		for key in SETTINGS:
			if original.has(key): row[key] = original[key]
		var requirements: Dictionary = original.get("template_requirements", {}).duplicate()
		for field in ["crate", "clearance", "stop"]:
			if not str(original.get(field, "")).is_empty(): requirements[field] = 1
		var count: int = original.get("waypoints", []).size()
		if count > 0: requirements["waypoints"] = count
		if not requirements.is_empty(): row["template_requirements"] = requirements
		if Model.needs_object(str(row.kind)):
			row["target"] = ""
			row["pending_binding"] = true
		nodes.append(row)
	document = {"nodes": nodes, "links": snapshot.links}
	if snapshot.has("groups"): document["groups"] = snapshot.groups
	if snapshot.has("notes"): document["notes"] = snapshot.notes

func instantiate_document() -> Dictionary:
	if title.strip_edges().is_empty() or not document.get("nodes") is Array or not document.get("links") is Array:
		return {}
	if document.nodes.is_empty(): return {}
	var nodes: Array[Dictionary] = []
	var source_nodes: Array[Dictionary] = []
	var ids := {}
	for source in document.nodes:
		if not source is Dictionary: return {}
		var key := str(source.get("id", ""))
		var kind := str(source.get("kind", ""))
		if key.is_empty() or ids.has(key) or not Model.LABELS.has(kind): return {}
		var row := {}
		for field in SETTINGS:
			if source.has(field): row[field] = source[field]
		if not row.get("position", Vector2.ZERO) is Vector2 or not row.get("offset", Vector3.ZERO) is Vector3:
			return {}
		var requirements: Variant = source.get("template_requirements", {})
		if not requirements is Dictionary: return {}
		for field in requirements:
			if field not in BINDINGS or field == "target" or not requirements[field] is int:
				return {}
			if requirements[field] < 1 or requirements[field] > (16 if field == "waypoints" else 1):
				return {}
		if not requirements.is_empty(): row["template_requirements"] = requirements.duplicate()
		source_nodes.append(row.duplicate(true))
		row["id"] = "node_" + Crypto.new().generate_random_bytes(8).hex_encode()
		ids[key] = row.id
		if Model.needs_object(kind):
			row["pending_binding"] = true
			row["target"] = ""
		nodes.append(row)
	for row in nodes:
		if row.has("companion_latch"):
			if not ids.has(str(row.companion_latch)): return {}
			row.companion_latch = ids[str(row.companion_latch)]
	var links: Array[Dictionary] = []
	for link in document.links:
		if not link is Dictionary or not ids.has(str(link.get("from", ""))) or not ids.has(str(link.get("to", ""))):
			return {}
		links.append({"from": ids[str(link.from)], "to": ids[str(link.to)], "port": int(link.get("port", -1))})
	var result := {"nodes": nodes, "links": links}
	if not Model.errors(result).is_empty(): return {}
	var groups: Variant = document.get("groups", [])
	if not Groups.errors({"nodes": source_nodes, "links": document.links, "groups": groups}).is_empty(): return {}
	var notes: Variant = document.get("notes", [])
	if not Notes.errors(notes, groups).is_empty(): return {}
	if not groups.is_empty(): result["groups"] = Groups.remap(groups, ids)
	if not notes.is_empty():
		var group_ids := {}
		for index in groups.size():
			group_ids[groups[index].id] = result.groups[index].id
		result["notes"] = notes.duplicate(true)
		for note in result.notes:
			note.id = "note_" + Crypto.new().generate_random_bytes(8).hex_encode()
			if not str(note.get("group", "")).is_empty(): note.group = group_ids[note.group]
	return result

static func missing_bindings(row: Dictionary, auto_clearance := false) -> PackedStringArray:
	var result := PackedStringArray()
	var requirements: Dictionary = row.get("template_requirements", {})
	for field in ["crate", "clearance", "stop"]:
		if field == "clearance" and auto_clearance: continue
		if requirements.has(field) and str(row.get(field, "")).is_empty():
			result.append({"crate": "груз", "clearance": "зона безопасности", "stop": "конечная точка"}[field])
	if row.get("waypoints", []).size() < int(requirements.get("waypoints", 0)):
		result.append("промежуточные точки (%d)" % int(requirements.waypoints))
	return result
