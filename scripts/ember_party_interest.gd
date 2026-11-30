@tool
extends Marker3D
## The map owns the point and its bindings. ExploreState owns completion.

@export_node_path("Node3D") var circuit_path: NodePath
@export var component_id := ""
@export_node_path("Area3D") var chest_path: NodePath


func can_visit(state: EmberExploreState) -> bool:
	if not chest_path.is_empty():
		var chest := get_node_or_null(chest_path) as EmberRegion
		if chest == null or chest.kind != "chest" or state == null:
			return false
		if chest.opened or state.chest_is_opened(chest.map_id, chest.region_id):
			return false
	if circuit_path.is_empty() and component_id.is_empty():
		return true
	var circuit := get_node_or_null(circuit_path) if not circuit_path.is_empty() else null
	if circuit == null or circuit.get_script() != EmberRegion.MechanismCircuit or not circuit.can_read_output(component_id):
		return false
	return not circuit.output_active(component_id)
