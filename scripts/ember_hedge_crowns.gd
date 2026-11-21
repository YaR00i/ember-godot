@tool
extends Node3D
## The placed modules own the transforms. Each connected path derives one
## unsaved crown while its member meshes remain available as standalone parts.

const Snap = preload("res://addons/ember_import/ember_hedge_snap.gd")
const Volume = preload("res://scripts/ember_shrub_foliage_volume.gd")

var _crowns := {}
var _suppressed: Array[MeshInstance3D] = []


func rebuild(props: Node3D) -> void:
	var ports := Snap.scene_ports(props, {})
	var parts := _describe_parts(ports)
	var links := _connections(ports, parts)
	var visited := {}
	var active := {}
	var hidden: Array[MeshInstance3D] = []
	var starts := PackedInt32Array()
	for index in ports.size():
		var port: Dictionary = ports[index]
		if links[index] < 0 or int(port.profile.x) == Volume.CAP:
			starts.append(index)
	# A closed loop has no free end.
	for index in ports.size():
		starts.append(index)
	for first in starts:
		if not parts.has(ports[first].node) or visited.has(ports[first].node):
			continue
		var chain := _walk(first, ports, parts, links, visited)
		if chain.parts.size() > 1 and _show_chain(chain, active):
			for part: Dictionary in chain.parts:
				hidden.append(part.visual)
	for key in _crowns:
		if not active.has(key):
			_crowns[key].node.free()
	_crowns = active
	_update_visibility(hidden)


func _describe_parts(ports: Array[Dictionary]) -> Dictionary:
	var parts := {}
	for index in ports.size():
		var port: Dictionary = ports[index]
		if parts.has(port.node):
			parts[port.node].indices.append(index)
			continue
		var visual: MeshInstance3D = port.visual
		var material := visual.get_active_material(0) as ShaderMaterial
		if material == null or material.shader == null:
			continue
		var appearance := Snap.crown_settings(port.node, visual.mesh)
		var shader_path := material.shader.resource_path
		var style := [appearance, shader_path, visual.layers, visual.cast_shadow, material.render_priority]
		for property in material.get_property_list():
			var parameter := str(property.name)
			if not parameter.begins_with("shader_parameter/"):
				continue
			# The leaf card shaders sample the leaf atlas. Their per-prefab
			# solid foliage texture is only used by the non-card shader.
			if parameter == "shader_parameter/painted_foliage_albedo" and shader_path in [
					"res://shaders/ember_tree_leaf_cards.gdshader", "res://shaders/ember_tree_forked_leaf_cards.gdshader"]:
				continue
			var value: Variant = material.get(property.name)
			style.append(value.resource_path if value is Texture2D and not value.resource_path.is_empty() else value)
		parts[port.node] = {"indices": [index], "visual": visual, "pose": port.pose, "profile": port.profile,
			"node": port.node, "size": port.size, "material": material, "appearance": appearance, "style": style}
	return parts


func _connections(ports: Array[Dictionary], parts: Dictionary) -> PackedInt32Array:
	var links := PackedInt32Array()
	links.resize(ports.size())
	links.fill(-1)
	for index in ports.size():
		var port: Dictionary = ports[index]
		if links[index] >= 0 or not parts.has(port.node):
			continue
		for candidate in range(index + 1, ports.size()):
			var other: Dictionary = ports[candidate]
			if links[candidate] >= 0 or not parts.has(other.node) or not Snap.joined(port, other):
				continue
			if not Vector2(port.size).is_equal_approx(other.size) or parts[port.node].style != parts[other.node].style:
				continue
			links[index] = candidate
			links[candidate] = index
			break
	return links


func _walk(first: int, ports: Array[Dictionary], parts: Dictionary, links: PackedInt32Array,
		visited: Dictionary) -> Dictionary:
	var current := first
	var path := PackedVector3Array()
	var members: Array[Dictionary] = []
	var start_cap := false
	var end_cap := false
	while current >= 0 and not visited.has(ports[current].node):
		var port: Dictionary = ports[current]
		var part: Dictionary = parts[port.node]
		var cap := int(part.profile.x) == Volume.CAP
		var from_cap_tip := cap and current == first and links[current] >= 0
		var points := Volume.module_path(part.profile, 1.0 / part.node.voxels_per_block)
		if from_cap_tip or port.index == 1:
			points.reverse()
		var pose: Transform3D = part.pose
		for index in points.size():
			if index > 0 or path.is_empty():
				path.append(pose * points[index])
		start_cap = start_cap or from_cap_tip
		end_cap = cap and not from_cap_tip
		visited[port.node] = true
		members.append(part)
		if end_cap:
			current = -1
		else:
			var exit: int = current if from_cap_tip else part.indices[1 - int(port.index)]
			current = links[exit]
	var closed := current == first
	if closed:
		path[-1] = path[0]
	return {"parts": members, "path": path, "start_cap": start_cap, "end_cap": end_cap, "closed": closed}


func _show_chain(chain: Dictionary, active: Dictionary) -> bool:
	var ids := PackedStringArray()
	var signature := []
	for part: Dictionary in chain.parts:
		ids.append(str(part.node.get_instance_id()))
		signature.append_array([part.pose, part.profile])
	var key := ",".join(ids)
	var first: Dictionary = chain.parts[0]
	signature.append(first.style)
	var existing: Dictionary = _crowns.get(key, {})
	if not existing.is_empty() and existing.signature == signature:
		active[key] = existing
		return true
	var path: PackedVector3Array = chain.path
	var origin := path[0]
	for index in path.size():
		path[index] -= origin
	var size: Vector2 = first.size
	var mesh := Volume.connected_mesh(path, size.x, size.y, chain.start_cap, chain.end_cap, chain.closed, first.appearance)
	if mesh == null or mesh.get_surface_count() == 0:
		return false
	var visual := MeshInstance3D.new()
	visual.name = "ConnectedHedge"
	visual.mesh = mesh
	visual.material_override = first.material
	visual.layers = first.visual.layers
	visual.cast_shadow = first.visual.cast_shadow
	add_child(visual, true, Node.INTERNAL_MODE_BACK)
	visual.global_transform = Transform3D(Basis.IDENTITY, origin)
	if not existing.is_empty():
		existing.node.free()
	active[key] = {"signature": signature, "node": visual}
	return true


func _update_visibility(hidden: Array[MeshInstance3D]) -> void:
	# Change only the render instances. Godot still saves the authored visibility
	# and meshes, and detached modules can display their own crown immediately.
	for visual in _suppressed:
		if is_instance_valid(visual) and visual.is_inside_tree() and visual not in hidden:
			RenderingServer.instance_set_visible(visual.get_instance(), visual.is_visible_in_tree())
	for visual in hidden:
		RenderingServer.instance_set_visible(visual.get_instance(), false)
	_suppressed = hidden


func _exit_tree() -> void:
	_update_visibility([])

