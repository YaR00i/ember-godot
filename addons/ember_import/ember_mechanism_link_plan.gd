extends RefCounted
## Plans links for the existing Circuit. Preparing a link never touches the scene.

const Model := preload("res://scripts/ember_mechanism_graph.gd")
const Groups := preload("res://scripts/ember_mechanism_groups.gd")
const Geometry := preload("res://scripts/ember_mechanism_role_geometry.gd")
const Circuit := preload("res://scripts/ember_mechanism_circuit.gd")

const Catalog := Model.Catalog
const CONDITIONS := {"": "Без условия", "all": "Все сигналы", "any": "Любой сигнал", "counter": "Счётчик срабатываний"}


static func bindings(scene: Node3D) -> Dictionary:
	var result := {}
	for node in scene.find_children("*", "Node3D", true, false):
		if node.get_script() != Circuit or node.binding_scene() != scene: continue
		for component in node.components():
			var bound := Geometry.object_for(component.binding(component.target_path) as Node3D)
			if is_instance_valid(bound):
				if not result.has(bound): result[bound] = {}
				result[bound][component.kind] = {"circuit": node, "id": component.component_id}
	return result


static func options(scene: Node3D, object: Node3D, source: bool, bound: Dictionary) -> Array:
	if not is_instance_valid(object) or not scene.is_ancestor_of(object) or object.has_method("snapshot"):
		return []
	if bound.has(object):
		return bound[object].keys().filter(func(kind): return (Catalog.EVENTS if source else Catalog.ACTIONS).has(kind))
	if object.owner != scene or _inside_circuit(scene, object) or object is Marker3D:
		return []
	if Catalog.is_tray(object): return ["elemental_tray"]
	if source:
		if object is Light3D or object is CollisionObject3D and not object is StaticBody3D: return []
		var result := ["lever"]
		if Geometry.generated_body_error(scene, object).is_empty(): result.append("plate")
		return result
	var result: Array = []
	if object is Light3D or object is MeshInstance3D and object.mesh != null: result.append("lamp")
	if object is MeshInstance3D and object.mesh != null: result.append("light_receiver")
	if Geometry.generated_body_error(scene, object).is_empty(): result.append("door")
	if Geometry.can_move_target(object) and not object is Light3D: result.append("drive")
	return result


static func action_ports(kind: String, source: Dictionary, condition: String) -> Array[int]:
	var result: Array[int] = []
	var source_kind := str(source.get("kind", "")) if condition.is_empty() else condition
	for port in Catalog.actions(kind).size():
		if not Catalog.input_error(source_kind, kind, port).is_empty(): continue
		if not Catalog.bound_input_error(kind, port, source.get("object")).is_empty(): continue
		result.append(port)
	return result


static func prepare(scene: Node3D, sources: Array[Dictionary], target: Dictionary, condition: String,
		count: int, destination: Vector3) -> Dictionary:
	if not is_instance_valid(scene) or not CONDITIONS.has(condition):
		return {"error": "Выбери механизм открытой сцены."}
	var needed := 2 if condition in ["all", "any"] else 1
	if sources.size() != needed or target.is_empty():
		return {"error": "Выбери источники и действие."}
	var port := int(target.get("port", 0))
	if not port in action_ports(str(target.kind), sources[0], condition):
		return {"error": "Этот сигнал нельзя подать на выбранное действие."}
	var bound := bindings(scene)
	var circuit: Node3D
	var objects: Array = sources.duplicate()
	objects.append(target)
	var selected := {}
	for index in objects.size():
		var item: Dictionary = objects[index]
		var object := item.get("object") as Node3D
		var kind := str(item.get("kind"))
		var is_source := index < sources.size()
		if not kind in options(scene, object, is_source, bound):
			return {"error": "Объект или выбранная роль изменились. Выбери их снова."}
		if selected.has(object): return {"error": "Для каждого конца выбери свой объект."}
		selected[object] = true
		var role: Dictionary = bound.get(object, {}).get(kind, {})
		if role.is_empty(): continue
		if circuit != null and circuit != role.circuit:
			return {"error": "Объекты уже принадлежат разным механизмам. Выбери объекты из одного механизма."}
		circuit = role.circuit
	var document: Dictionary = circuit.snapshot() if circuit != null else {"nodes": [], "links": []}
	if circuit != null:
		var errors: Array[String] = circuit.document_errors(document)
		if not errors.is_empty(): return {"error": errors[0]}
	var result := {"circuit": circuit, "document": document, "new_roles": [], "sources": PackedStringArray()}
	var marker := ""
	if target.kind == "drive" and not bound.has(target.object):
		if not destination.is_finite(): return {"error": "Укажи конечную точку движения."}
		marker = "КонецДвижения_" + _token()
		result.marker = marker
		result.destination = destination
	for source in sources:
		result.sources.append(_endpoint(scene, source, bound, result, marker))
	result.target = _endpoint(scene, target, bound, result, marker)
	var output: String = result.sources[0]
	if not condition.is_empty():
		var logic := _token()
		var row := _row(document, logic, condition, CONDITIONS[condition])
		if condition == "counter": row.pulse_count = count
		document.nodes.append(row)
		for index in result.sources.size():
			Groups.add_wire(document, {"from": result.sources[index], "to": logic, "port": index})
		result.logic = logic
		output = logic
	Groups.add_wire(document, {"from": output, "to": result.target, "port": port})
	var errors := Model.errors(document)
	if not errors.is_empty(): return {"error": errors[0]}
	return result


static func _endpoint(scene: Node3D, item: Dictionary, bound: Dictionary, result: Dictionary, marker: String) -> String:
	var record: Dictionary = bound.get(item.object, {}).get(item.kind, {})
	if not record.is_empty(): return record.id
	var object: Node3D = item.object
	var id := _token()
	var circuit: Node3D = result.circuit
	var row := _row(result.document, id, item.kind, str(object.name))
	var path := "../" + str(scene.get_path_to(object)) if circuit == null else str(circuit.get_path_to(object))
	row.target = path
	var helper := "MechanismRole_" + id
	if item.kind == "plate": row.target = path.path_join(helper).path_join("PlateZone")
	if item.kind == "door":
		row.clearance = path.path_join(helper).path_join("Clearance")
		row.offset = Vector3(0, Geometry.bounds(object).size.y + 0.25, 0)
	if item.kind == "drive":
		row.stop = (".." if circuit == null else str(circuit.get_path_to(scene))).path_join(marker)
		row.return_on_off = false
	result.document.nodes.append(row)
	result.new_roles.append({"id": id, "object": object, "kind": item.kind})
	return id


static func _row(document: Dictionary, id: String, kind: String, label: String) -> Dictionary:
	return {"id": id, "kind": kind, "label": label, "position": Vector2(40 + document.nodes.size() * 310, 40)}


static func _inside_circuit(scene: Node3D, object: Node3D) -> bool:
	var ancestor := object.get_parent()
	while ancestor != null and ancestor != scene:
		if ancestor.has_method("toggle_lever"): return true
		ancestor = ancestor.get_parent()
	return false


static func _token() -> String:
	return "link_" + Crypto.new().generate_random_bytes(8).hex_encode()
