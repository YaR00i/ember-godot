extends RefCounted
## Projects grid observations into the authored Circuit evaluator.

const Model = preload("res://scripts/ember_mechanism_graph.gd")
const Parameters = preload("res://scripts/ember_item_parameters.gd")
const Terrain = preload("res://scripts/prototypes/ember_combat_terrain.gd")
const CHARGE_PREFIX := "__mechanism_charge/"


static func advance(state: Dictionary, seconds: float, prime := false) -> void:
	if not state.has("mechanisms"):
		return
	var occupants := {}
	for unit: Dictionary in state.get("units", {}).values():
		if int(unit.get("hp", 0)) > 0 and unit.has("cell"):
			occupants[unit.cell] = unit
	var passages := {}
	for circuit: Dictionary in state.mechanisms.values():
		var sources: Dictionary = circuit.sources.duplicate()
		for node: Dictionary in circuit.document.nodes:
			if not circuit.cells.has(node.id):
				continue
			var occupant: Dictionary = occupants.get(circuit.cells[node.id], {})
			if node.kind == "plate":
				sources[node.id] = _plate_active(node, occupant, circuit.crates.get(node.id, ""))
			elif node.kind == "door":
				# A commanded door reaches its open position within the resolved turn.
				sources[node.id] = true
		var previous: Dictionary = circuit.get("open", {})
		var next := Model.advance(circuit.document, sources, circuit.timers, seconds,
			circuit.latches, circuit.counters, prime)
		var open := {}
		for node: Dictionary in circuit.document.nodes:
			if node.kind != "door" or not circuit.cells.has(node.id):
				continue
			var cell: Vector2i = circuit.cells[node.id]
			var keeps_open := bool(previous.get(node.id, false)) and occupants.has(cell)
			open[node.id] = bool(next.commands.get(node.id, false)) or keeps_open
			passages[cell] = bool(passages.get(cell, true)) and open[node.id]
		circuit.merge(next, true)
		circuit["open"] = open
	state["mechanismPassages"] = passages


static func _plate_active(node: Dictionary, occupant: Dictionary, crate_id: String) -> bool:
	if occupant.is_empty() or (not crate_id.is_empty() and occupant.get("worldItemId", "") != crate_id):
		return false
	var is_item := occupant.has("worldItemId")
	var has_weight: bool = is_item or occupant.get("team", "") in ["hero", "enemy"]
	var weight := float(occupant.get("worldItemMass", 0.0)) if is_item else float(node.character_weight)
	return Model.plate_weight_met(has_weight, weight, float(node.required_weight))


static func plate_cells(state: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for circuit: Dictionary in state.get("mechanisms", {}).values():
		for node: Dictionary in circuit.document.nodes:
			if node.kind == "plate" and circuit.cells.has(node.id):
				result.append(circuit.cells[node.id])
	return result


static func charge_commands(state: Dictionary, actor_id: String) -> Dictionary:
	var result := {}
	var units: Dictionary = state.get("units", {})
	var actor: Dictionary = units.get(actor_id, {})
	var item_id := str(state.get("holds", {}).get(actor_id, ""))
	var item: Dictionary = units.get(item_id, {})
	if not actor.has("cell") or not item.has("worldItemDefinition") or int(item.get("hp", 0)) <= 0:
		return result
	var origin: Vector2i = actor.cell
	for circuit_id in state.get("mechanisms", {}):
		var circuit: Dictionary = state.mechanisms[circuit_id]
		for node: Dictionary in circuit.document.nodes:
			if (node.kind != "property_charger" or not circuit.cells.has(node.id)
					or not circuit.values.get(node.id, false) or node.socket_item != item.worldItemDefinition):
				continue
			var cell: Vector2i = circuit.cells[node.id]
			var offset := (cell - origin).abs()
			if cell != origin and (offset.x + offset.y != 1 or not Terrain.can_step(state, origin, cell)):
				continue
			var id := CHARGE_PREFIX + str(circuit_id) + "/" + str(node.id)
			result[id] = {"id": id, "name": str(node.label), "element": "support",
				"target": "self", "effect": "mechanism_charge", "mpCost": 0,
				"delay": 100, "range": 0, "hint": Parameters.description(node.property_rule),
				"heldItemId": item_id, "propertyRule": node.property_rule}
	return result
