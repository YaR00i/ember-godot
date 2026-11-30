extends SceneTree

const Placement := preload("res://addons/ember_import/ember_native_actor_placement.gd")
const UNLOCK := "test_civilian_passage_open"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var progress := root.get_node("EmberExploreProgress") as EmberExploreState
	progress.persistence_enabled = false
	progress.restore_enabled = false

	var map := EmberMapLoader.new()
	var terrain := Terrain3D.new()
	terrain.free_editor_textures = false
	map.authored_terrain3d = terrain
	map.add_child(terrain)
	var camera := Camera3D.new()
	camera.current = true
	map.add_child(camera)
	var props := Node3D.new()
	props.name = "Props"
	map.add_child(props)
	_add_box(props, Vector3(-1.5, 0.65, 0.0), Vector3(3.0, 0.1, 2.0))
	_add_box(props, Vector3(1.5, 0.79, 0.0), Vector3(3.0, 0.1, 2.0))

	var door := EmberInteract.new()
	door.position = Vector3(0.36, 0.84, -0.48)
	door.condition_flag_id = UNLOCK
	door.swing_open_seconds = 0.2
	props.add_child(door)
	var leaf := AnimatableBody3D.new()
	leaf.name = "SwingLeaf"
	leaf.sync_to_physics = false
	door.add_child(leaf)
	_box_shape(leaf, Vector3(0, 0.9, 0.48), Vector3(0.08, 1.8, 0.96))

	var actor := Placement.create({"name": "Житель"}) as CharacterBody3D
	actor.position = Vector3(-1.5, 0.70, 0.0)
	actor.stop_seconds = 0.4
	props.add_child(actor)
	var outside := Placement.marker(Vector3.ZERO)
	var inside := Placement.marker(Vector3(3, 0.14, 0))
	actor.add_child(outside)
	actor.add_child(inside)
	var route: Array[NodePath] = [NodePath(outside.name), NodePath(inside.name)]
	actor.route = route
	root.add_child(map)
	current_scene = map

	for tick in 180:
		await physics_frame
	if not _check(door.swing_is_closed() and absf(actor.position.x) < 0.15,
		"NPC should reach the locked door and stop at the sill"):
		return
	progress.set_flag(UNLOCK, true, false)
	for tick in 180:
		await physics_frame
		if actor.position.x > 1.43:
			break
	if not _check(not door.swing_is_closed() and actor.position.x > 1.43
		and absf(actor.position.y - 0.84) < 0.03, "NPC should open the door and reach the upper floor"):
		return
	for tick in 220:
		await physics_frame
		if actor.position.x < -1.43:
			break
	if not _check(actor.position.x < -1.43 and absf(actor.position.y - 0.70) < 0.03,
		"NPC should return over the sill at road height"):
		return
	print("PASS Civilian native passage: collidable floor, threshold, locked door, open and return")
	quit()


func _add_box(parent: Node3D, at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	parent.add_child(body)
	_box_shape(body, at, size)


func _box_shape(parent: CollisionObject3D, at: Vector3, size: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position = at
	parent.add_child(shape)


func _check(ok: bool, message: String) -> bool:
	if not ok:
		push_error(message)
		quit(1)
	return ok
