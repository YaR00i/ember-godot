@tool
extends Node3D
## Single boolean circuit owner. Scene nodes store bindings, flags store lever positions.
@export var circuit_id := ""
@export var links: Array[Dictionary] = []
## Opt in when the circuit's authored starting state can be restored during play.
@export var allow_reset := false
@export var reset_rope_paths: Array[NodePath] = []
## Stable IDs also identify crates carried away from this map.
@export var reset_pickup_ids: PackedStringArray
var progress_state: EmberExploreState
var values: Dictionary = {}
var diagnostics: Array[String] = []
var timer_remaining: Dictionary = {}
var counter_progress: Dictionary = {}
## A field encounter can supply a virtual plate while its world bodies are suspended.
var combat_plate_signal: Variant = null
var _components: Array[Node] = []
var _document: Dictionary = {}
var _frames := 0
const RESET_GROUP := &"ember_resettable_mechanisms"
const COMPANION_RECOVERY_GROUP := &"ember_companion_recovery"
const Model = preload("res://scripts/ember_mechanism_graph.gd")
const Notes = preload("res://scripts/ember_mechanism_notes.gd")
const Groups = preload("res://scripts/ember_mechanism_groups.gd")
const Component = preload("res://scripts/ember_mechanism_component.gd")
const Geometry = preload("res://scripts/ember_mechanism_role_geometry.gd")
func components() -> Array[Node]:
	var result: Array[Node] = []
	for child in get_children():
		if child.get_script() == Component: result.append(child)
	return result
func component(id: String) -> Node:
	for child in components():
		if child.component_id == id: return child
	return null
func can_read_output(id: String) -> bool:
	var block := component(id)
	return block != null and not block.has_meta("pending_binding") and (block.kind == "door" or Model.output(block.kind))

func output_active(id: String) -> bool:
	if not diagnostics.is_empty() or not values.has(id):
		return false
	var block := component(id)
	if block == null or block.has_meta("pending_binding"):
		return false
	return block.openness >= 0.98 if block.kind == "door" else Model.output(block.kind) and bool(values[id])

func snapshot() -> Dictionary:
	var nodes: Array[Dictionary] = []
	for child in components():
		var row := {"id": child.component_id, "kind": child.kind, "label": child.label, "target": "", "crate": "", "clearance": "", "position": child.get_meta("graph_position", Vector2.ZERO), "offset": child.open_offset, "seconds": child.move_seconds, "settle": child.settle_seconds}
		for pair in [["target", child.target_path], ["crate", child.crate_path], ["clearance", child.clearance_path], ["stop", child.stop_path]]:
			row[pair[0]] = _relative_binding(child, pair[1])
		if child.kind == "attract": row["pull_acceleration"] = child.pull_acceleration
		if child.kind == "drive":
			var points := PackedStringArray()
			for point in child.waypoint_paths:
				var marker: Node = child.binding(point)
				points.append(str(get_path_to(marker)) if marker != null else str(child.name).path_join(str(point)).simplify_path())
			row["waypoints"] = points
			row["return_on_off"] = child.return_on_off
		if child.has_meta("pending_binding"): row["pending_binding"] = true
		if child.has_meta("template_requirements"): row["template_requirements"] = child.get_meta("template_requirements").duplicate()
		if child.start_closed: row["start_closed"] = true
		if child.kind == "door" and child.ease_door_motion: row["ease_door_motion"] = true
		if child.kind == "socket": row["socket_item"] = child.socket_item_id
		row["hold_seconds"] = child.hold_seconds
		if child.kind == "presence": row["presence_tag"] = child.presence_tag
		if child.kind == "counter": row["pulse_count"] = child.pulse_count
		row["required_weight"] = child.required_weight
		row["character_weight"] = child.character_weight
		if not child.companion_hero_id.is_empty():
			row["companion_hero_id"] = child.companion_hero_id
			if not child.companion_latch_id.is_empty():
				row["companion_latch"] = child.companion_latch_id
			elif not child.companion_completion_flag.is_empty():
				row["companion_completion_flag"] = child.companion_completion_flag
			for pair in [["companion_recovery_area", child.companion_recovery_area_path],
					["companion_recovery_start", child.companion_recovery_start_path]]:
				if not pair[1].is_empty():
					row[pair[0]] = _relative_binding(child, pair[1])
		if child.has_meta("mechanism_world_position"): row["world_position"] = child.get_meta("mechanism_world_position")
		nodes.append(row)
	return _with_graph_layout({"nodes": nodes, "links": links.duplicate(true)})

func _relative_binding(child: Node, path: NodePath) -> String:
	if path.is_empty():
		return ""
	var target: Node = child.binding(path)
	return str(get_path_to(target)) if target != null else str(child.name).path_join(str(path)).simplify_path()

func _with_graph_layout(document: Dictionary) -> Dictionary:
	if has_meta("mechanism_groups"): document["groups"] = get_meta("mechanism_groups").duplicate(true)
	if has_meta("mechanism_notes"): document["notes"] = get_meta("mechanism_notes").duplicate(true)
	return document
func binding_scene() -> Node:
	if owner != null: return owner
	var scene: Node = self
	while scene.get_parent() != null and (not is_inside_tree() or scene.get_parent() != get_tree().root): scene = scene.get_parent()
	return scene
func owns_target(target: Node) -> bool:
	if target == null or target == self: return false
	var scene := binding_scene()
	if target == scene or not scene.is_ancestor_of(target): return false
	var parent := target.get_parent()
	while parent != null and parent != scene:
		if parent != self and parent.has_method("toggle_lever"): return false
		parent = parent.get_parent()
	return not target.has_method("toggle_lever")
func document_errors(document: Dictionary, include_editor_layout := true) -> Array[String]:
	var result := Model.errors(document)
	if include_editor_layout and result.is_empty():
		result.append_array(Groups.errors(document))
		if result.is_empty(): result.append_array(Notes.errors(document.get("notes", []), document.get("groups", [])))
	if not circuit_id.is_empty() and is_inside_tree():
		var scene: Node = self
		while scene.get_parent() != null and scene.get_parent() != get_tree().root: scene = scene.get_parent()
		for other in scene.find_children("*", "Node3D", true, false):
			if other != self and other.has_method("toggle_lever") and str(other.get("circuit_id")) == circuit_id:
				result.append("У наборов одинаковый ID. Удали ручную копию и создай независимый набор кнопкой редактора.")
				break
	var writers := {}
	for row in document.get("nodes", []):
		if row.get("pending_binding", false): continue
		var kind := str(row.get("kind", ""))
		var path := str(row.get("target", ""))
		var target := get_node_or_null(NodePath(path)) if not path.is_empty() else null
		if not Geometry.valid_destruction_target(kind, target):
			result.append("Привяжи разрушаемый объект или физическую верёвку с заданным флагом сохранения.")
		if kind == "impact":
			var body := get_node_or_null(NodePath(str(row.get("crate", "")))) as RigidBody3D if not str(row.get("crate", "")).is_empty() else null
			if not target is PhysicsBody3D or body == null or body == target or not owns_target(body) or not body.contact_monitor or body.max_contacts_reported < 1:
				result.append("Для контакта выбери два тела. У движущегося RigidBody3D включи Contact Monitor и Max Contacts Reported.")
		if kind == "camera" and (target == null or target.get_script() != preload("res://scripts/ember_camera_zone.gd")):
			result.append("Свяжи действие с зоной камеры.")
		if kind == "attract":
			var point_path := NodePath(str(row.get("stop", "")))
			var point := get_node_or_null(point_path) as Marker3D if not point_path.is_empty() else null
			if not target is RigidBody3D or not _owns_motion_marker(target, point):
				result.append("Для притяжения выбери физический груз и отдельный Marker3D.")
		if kind in ["drive", "stop"]:
			var stop_path := str(row.get("stop", ""))
			var stop := get_node_or_null(NodePath(stop_path)) as Marker3D if not stop_path.is_empty() else null
			if not Geometry.can_move_target(target) or not _owns_motion_marker(target, stop):
				result.append("Выбери подвижный объект и отдельный Marker3D конечной позиции.")
			var waypoints: Variant = row.get("waypoints", PackedStringArray())
			if kind == "drive" and (waypoints is PackedStringArray or waypoints is Array):
				for point in waypoints:
					var marker := get_node_or_null(NodePath(str(point))) as Marker3D if not str(point).is_empty() else null
					if not _owns_motion_marker(target, marker):
						result.append("Выбери промежуточные Marker3D вне перемещаемого объекта.")
						break
		if kind == "plate":
			var shape := target.get_node_or_null("Shape") as CollisionShape3D if target is Area3D else null
			if shape == null or not shape.shape is BoxShape3D: result.append("Для плиты выбери Area3D с BoxShape3D в дочернем Shape.")
		if kind == "plate":
			var crate_path := str(row.get("crate", ""))
			var crate := get_node_or_null(NodePath(crate_path)) if not crate_path.is_empty() else null
			if not crate_path.is_empty() and (not crate is RigidBody3D or not owns_target(crate) or Component.Rules.body_box(crate) == null):
				result.append("Для выбранного груза нужен RigidBody3D с прямоугольной коллизией.")
		if kind == "socket":
			if not target is Marker3D:
				result.append("Для гнезда выбери Marker3D внутри объекта.")
			if not Component.Socket.item_scene(str(row.get("socket_item", ""))) is PackedScene:
				result.append("Выбери ключевой предмет с моделью для гнезда.")
		if kind == "presence" and not Geometry.presence_zone_is_valid(target):
			result.append("Для датчика нужна зона Area3D с включённой формой, Monitoring и маской тел.")
		if kind == "shot_target" and (target == null or target.get_script() != Geometry.ShotTarget):
			result.append("Для мишени нужна зона попадания. Назначь роль объекту в 3D.")
		if kind == "lever":
			if not target is Node3D: result.append("Выбери объект рычага на карте.")
			_validate_companion_lever(row, document.nodes, result)
		if kind == "lamp" and not (target is MeshInstance3D or target is Light3D): result.append("Для лампы выбери меш или источник света.")
		if kind == "door":
			var helper := Geometry.helper_for(target, str(row.id)) if target is Node3D else null
			if not target is AnimatableBody3D and (helper == null or not helper.get_node_or_null("Body") is AnimatableBody3D): result.append("Двери нужно AnimatableBody3D или автоматически созданное тело.")
			var clear_path := str(row.get("clearance", ""))
			var clearance := get_node_or_null(NodePath(clear_path)) as Area3D if not clear_path.is_empty() else null
			var shape := clearance.get_node_or_null("Shape") as CollisionShape3D if clearance else null
			if shape == null or not shape.shape is BoxShape3D: result.append("Для двери нужна зона безопасности с BoxShape3D в дочернем Shape.")
			if clearance != null and clearance.get_parent().has_meta("mechanism_role_id") and clearance.get_parent().get_parent() != target:
				result.append("Для смены объекта автоматической двери сними роль и назначь её заново.")
		var breach := kind == "destroyed" and Geometry.is_wall_breach(target as Node3D)
		var binding_target := target
		if target is Node3D and kind not in ["socket", "drive", "stop", "impact"]: target = Geometry.object_for(target)
		if Model.needs_object(kind) and target != null and not owns_target(target): result.append("Выбери объект этой сцены, вне другого набора механизма.")
		if Model.needs_object(kind) and (kind != "stop" and not _camera_sensor(kind, target)) and target != null and is_inside_tree():
			for other in binding_scene().find_children("*", "Node3D", true, false):
				if other == self or not other.has_method("snapshot") or not other.has_method("toggle_lever"): continue
				for existing in other.snapshot().nodes:
					if existing.get("kind") == "stop" or str(existing.get("target", "")).is_empty(): continue
					var bound := other.get_node_or_null(NodePath(str(existing.target))) as Node3D
					if _camera_sensor(existing.kind, bound): continue
					if (bound if kind == "socket" else Geometry.object_for(bound)) == target:
						result.append("Этот объект уже имеет роль в другом механизме.")
						break
		if Model.needs_object(kind) and (kind != "stop" and not _camera_sensor(kind, target)) and not path.is_empty():
			var key: Variant = path
			if breach:
				key = binding_target.get_instance_id()
			elif target != null:
				key = target.get_instance_id()
			var host_key = (target.get_instance_id() as Variant) if target != null else path
			if writers.has(key) or (writers.has(host_key) and (not breach or not writers[host_key])):
				result.append("Один объект нельзя назначить двум компонентам одновременно.")
			writers[key] = breach
			writers[host_key] = breach
	return result
static func _camera_sensor(kind: String, target: Node) -> bool:
	return kind == "presence" and target != null and target.get_script() == preload("res://scripts/ember_camera_zone.gd")

func _owns_motion_marker(target: Node, marker: Marker3D) -> bool:
	return target != null and marker != null and target != marker and owns_target(marker) and not target.is_ancestor_of(marker)

func _validate_companion_lever(row: Dictionary, rows: Array, errors: Array[String]) -> void:
	var hero := str(row.get("companion_hero_id", ""))
	if hero.is_empty():
		return
	if hero not in EmberPartyState.HERO_IDS:
		errors.append("Выбери спутника из состава партии.")
	var latch := str(row.get("companion_latch", ""))
	if not latch.is_empty() and not rows.any(func(other): return other.id == latch and other.kind == "latch"):
		errors.append("Выбери существующий блок «Фиксация сигнала».")
	var area_path := NodePath(str(row.get("companion_recovery_area", "")))
	var start_path := NodePath(str(row.get("companion_recovery_start", "")))
	if area_path.is_empty() and start_path.is_empty():
		return
	var area := get_node_or_null(area_path) as Area3D if not area_path.is_empty() else null
	var start := get_node_or_null(start_path) as Marker3D if not start_path.is_empty() else null
	var shape := area.get_node_or_null("Shape") as CollisionShape3D if area != null else null
	if (not owns_target(area) or shape == null or not shape.shape is BoxShape3D
		or shape.disabled or not owns_target(start)):
		errors.append("Для восстановления выбери Area3D с прямоугольной Shape и отдельный Marker3D.")
	elif Component.Rules.in_companion_recovery_area(area, start.global_position):
		errors.append("Поставь безопасную точку снаружи зоны восстановления.")
	if latch.is_empty() and str(row.get("companion_completion_flag", "")).is_empty():
		errors.append("Для зоны восстановления выбери блок фиксации.")

func companion_recovery_position(point: Vector3, flags: Dictionary) -> Vector3:
	if not diagnostics.is_empty():
		return point
	for child in _components:
		if child.kind != "lever" or child.companion_hero_id.is_empty() or child.companion_recovery_area_path.is_empty():
			continue
		if bool(flags.get(child.companion_completion_key(), false)):
			continue
		var area := child.binding(child.companion_recovery_area_path) as Area3D
		var start := child.binding(child.companion_recovery_start_path) as Marker3D
		if start != null and Component.Rules.in_companion_recovery_area(area, point):
			return start.global_position
	return point

func _ready() -> void:
	set_physics_process(not Engine.is_editor_hint())
	if Engine.is_editor_hint(): return
	if progress_state == null: progress_state = get_node_or_null("/root/EmberExploreProgress")
	if allow_reset:
		add_to_group(RESET_GROUP)
	rebuild()
func release_runtime() -> void:
	for child in _components:
		if is_instance_valid(child): child.release()
	_components.clear()
func rebuild() -> void:
	release_runtime()
	timer_remaining.clear()
	counter_progress.clear()
	_components = components()
	_components = _components.filter(func(child): return not child.has_meta("pending_binding"))
	var authored := snapshot()
	_document = Model.without_pending_bindings(authored)
	diagnostics = document_errors(authored, false)
	_frames = 0
	var uses_recovery := _components.any(func(child): return child.kind == "lever" and not child.companion_recovery_area_path.is_empty())
	if uses_recovery:
		add_to_group(COMPANION_RECOVERY_GROUP)
	elif is_in_group(COMPANION_RECOVERY_GROUP):
		remove_from_group(COMPANION_RECOVERY_GROUP)
	for child in _components: child.prepare()
func _exit_tree() -> void:
	if not Engine.is_editor_hint(): release_runtime()
	request_ready()
func _physics_process(delta: float) -> void:
	if progress_state != null and progress_state.restore_enabled and progress_state.has_pending_spawn_restore():
		_frames = 0
		return # Never arm persistent memory from an outgoing/not-yet-restored world.
	_frames += 1
	if _frames < 3: return
	for child in _components:
		if is_instance_valid(child) and Model.needs_object(child.kind) and not is_instance_valid(child._target):
			diagnostics = ["Объект компонента исчез. Перепривяжи объект или загрузи набор заново."]
	for child in _components:
		if is_instance_valid(child) and child.kind in ["plate", "impact"] and not child.crate_path.is_empty() and child.binding(child.crate_path) == null:
			diagnostics = ["Связанное физическое тело исчезло."]
		if is_instance_valid(child) and ((child.kind == "drive" and not child.drive_path_available())
			or (child.kind in ["stop", "attract"] and child.binding(child.stop_path) == null)):
			diagnostics = ["Маркер перемещения исчез."]
	var inputs := {}
	var memory := {}
	for child in _components:
		if not is_instance_valid(child) or child.pending_binding: continue
		if child.kind == "plate" and combat_plate_signal != null:
			inputs[child.component_id] = bool(combat_plate_signal)
		else:
			inputs[child.component_id] = child.sense(delta, progress_state, circuit_id)
		if child.kind == "latch":
			if progress_state == null: diagnostics = ["Недоступно состояние сохранения фиксации сигнала."]
			else: memory[child.component_id] = bool(progress_state.flags.get(latch_flag_key(child.component_id), false))
	var next := Model.advance(_document, inputs, timer_remaining, delta, memory, counter_progress) if diagnostics.is_empty() else {"values": {}, "timers": {}, "latches": {}, "counters": {}, "commands": {}}
	values = next.values; timer_remaining = next.timers; counter_progress = next.counters
	var updates := {}
	for id in next.latches:
		if bool(memory.get(id, false)) != bool(next.latches[id]): updates[latch_flag_key(str(id))] = bool(next.latches[id])
	if not updates.is_empty() and progress_state != null: progress_state.set_flags_batch(updates)
	for child in _components:
		if is_instance_valid(child) and not child.pending_binding:
			var movement_step := float(child.move_seconds) if child.kind == "door" and combat_plate_signal != null else delta
			var active := bool(next.commands.get(child.component_id, false)) if child.kind in ["drive", "door"] else bool(values.get(child.component_id, false))
			child.apply(active, movement_step)
func latch_flag_key(id: String) -> String:
	return "mechanism_latch_%s_%s" % [circuit_id, id]

func lever_flag_key(id: String) -> String:
	return "mechanism_%s_%s" % [circuit_id, id]

func socket_flag_key(id: String) -> String:
	return "mechanism_socket_%s_%s" % [circuit_id, id]

func reset_flag_keys() -> PackedStringArray:
	var keys := PackedStringArray()
	for child in components():
		match child.kind:
			"lever": keys.append(lever_flag_key(child.component_id))
			"latch": keys.append(latch_flag_key(child.component_id))
			"socket": keys.append(socket_flag_key(child.component_id))
			"destroyed", "release_rope":
				var target: Node = child.binding(child.target_path)
				if target != null and target.has_method("reset_flag_keys"):
					keys.append_array(target.reset_flag_keys())
	for path in reset_rope_paths:
		var rope := get_node_or_null(path)
		if rope != null and rope.has_method("reset_flag_keys"):
			keys.append_array(rope.reset_flag_keys())
	return keys

func toggle_lever(id: String) -> String:
	var child := component(id)
	if child == null or child.kind != "lever" or progress_state == null or circuit_id.is_empty() or not diagnostics.is_empty(): return "Рычаг недоступен"
	var key := lever_flag_key(id)
	progress_state.set_flag(key, not bool(progress_state.flags.get(key, false)))
	return "Рычаг включён" if progress_state.flags[key] else "Рычаг выключен"
func status() -> String:
	if not diagnostics.is_empty(): return diagnostics[0]
	for child in _components:
		if child.kind == "door" and child.blocked and not child.value: return "Проход занят · дверь ждёт"
	var parts: Array[String] = []
	for child in _components:
		if child.kind == "door": parts.append(child.label + ": " + ("открыта" if child.openness > 0.99 else "закрыта" if child.openness < 0.01 else "движется"))
		elif child.kind == "lamp": parts.append(child.label + ": " + ("включена" if child.value else "выключена"))
		elif child.kind == "latch": parts.append(child.label + ": " + ("зафиксирован" if child.value else "сброшен"))
		elif child.kind == "hold" and float(timer_remaining.get(child.component_id, 0.0)) > 0:
			parts.append(child.label + ": %.1fс" % float(timer_remaining[child.component_id]))
		elif child.kind == "delay":
			parts.append(child.label + ": %.1f / %.1f с" % [timer_remaining.get(child.component_id, 0.0), child.hold_seconds])
		elif child.kind == "counter":
			var progress: Vector2i = counter_progress.get(child.component_id, Vector2i.ZERO)
			parts.append(child.label + ": %d / %d" % [progress.x, child.pulse_count])
	return " · ".join(parts)
# Compatibility accessors for the first playable trial and its checks.
var pressed: bool:
	get: return bool(values.get("plate", false))
var blocked: bool:
	get: return component("door").blocked if component("door") else false
var openness: float:
	get: return component("door").openness if component("door") else 0.0
var _closed: Vector3:
	get: return component("door")._closed if component("door") else Vector3.ZERO

static func make_component(row: Dictionary) -> Node:
	var child := Component.new()
	child.name = "Component_" + str(row.id)
	child.component_id = str(row.id)
	child.label = str(row.label)
	child.kind = str(row.kind)
	for pair in [["target_path", "target"], ["crate_path", "crate"], ["clearance_path", "clearance"], ["stop_path", "stop"],
			["companion_recovery_area_path", "companion_recovery_area"],
			["companion_recovery_start_path", "companion_recovery_start"]]:
		var path := str(row.get(pair[1], ""))
		child.set(pair[0], NodePath("../" + path) if not path.is_empty() else NodePath(""))
	if child.kind == "drive":
		for point in row.get("waypoints", []):
			child.waypoint_paths.append(NodePath("../" + str(point)))
		child.return_on_off = bool(row.get("return_on_off", true))
	child.pull_acceleration = float(row.get("pull_acceleration", 12.0))
	child.open_offset = row.get("offset", Vector3(0, 40, 0))
	child.move_seconds = float(row.get("seconds", 0.6))
	child.start_closed = bool(row.get("start_closed", false))
	child.ease_door_motion = bool(row.get("ease_door_motion", false))
	child.settle_seconds = float(row.get("settle", 0.35))
	child.hold_seconds = float(row.get("hold_seconds", 3.0))
	child.pulse_count = int(row.get("pulse_count", 3))
	child.presence_tag = str(row.get("presence_tag", "")).strip_edges()
	child.required_weight = float(row.get("required_weight", 0.0))
	child.character_weight = float(row.get("character_weight", 1.0))
	child.socket_item_id = str(row.get("socket_item", ""))
	child.companion_hero_id = str(row.get("companion_hero_id", ""))
	child.companion_completion_flag = str(row.get("companion_completion_flag", ""))
	child.companion_latch_id = str(row.get("companion_latch", ""))
	if row.get("pending_binding", false): child.set_meta("pending_binding", true)
	if row.has("template_requirements"): child.set_meta("template_requirements", row.template_requirements.duplicate())
	child.set_meta("graph_position", row.get("position", Vector2.ZERO))
	if row.has("world_position"): child.set_meta("mechanism_world_position", row.world_position)
	return child
