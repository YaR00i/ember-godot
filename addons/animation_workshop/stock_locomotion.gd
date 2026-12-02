@tool
extends RefCounted
## Fit legacy shared motion to the character's rest rig, then fit its grounded
## cycles to the visible soles. Cached clips add no work to a crowd's frame.
const Review = preload("review_set.gd")
const GROUNDED := [&"idle", &"idle_alt", &"walk", &"walk_adventure", &"jog", &"run"]
const SOLE_SLOPES := [-1.5, -0.6, 0.0, 0.6, 1.5]
static var _adapted := {}
static var _fits := {}

static func adapt(stock: AnimationLibrary, base_scene: PackedScene, target_scene: PackedScene, rig: Skeleton3D, path: NodePath) -> AnimationLibrary:
	if base_scene == target_scene: return stock
	# A PackedScene may be reloaded for every visual. Retargeting depends on
	# the destination rest rig, so those reloads can reuse the retargeted clips.
	var target_rest := []
	for bone in rig.get_bone_count():
		target_rest.append([rig.get_bone_name(bone), rig.get_bone_parent(bone), rig.get_bone_rest(bone)])
	var key := [stock.get_instance_id(), base_scene.get_instance_id(), target_scene.resource_path, path, target_rest]
	if _adapted.has(key): return _adapted[key]
	var model := base_scene.instantiate()
	var source := Review.skeleton_in(model)
	var player := model.get_node("Motion") as AnimationPlayer
	var from := player.get_node(player.root_node).get_path_to(source)
	var library := stock.duplicate() as AnimationLibrary
	for id in stock.get_animation_list():
		var clip := Review._adapt_clip(stock.get_animation(id), source, rig, from, path)
		if clip != null: library.add_animation(id, clip)
	model.free()
	_adapted[key] = library
	return library

# Retain extremal points of the skinned foot for several pitch angles.
# Bound shoes and bare feet share this path regardless of mesh or material name.
static func sole_points(model: Node3D, rig: Skeleton3D) -> Dictionary:
	var points := {}
	var bones := {}
	for side in ["L", "R"]:
		for part in ["Foot", "ToeBase"]:
			var index := rig.find_bone("J_Bip_%s_%s" % [side, part])
			if index >= 0: bones[index] = true
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not mesh.visible or mesh.mesh == null or mesh.skin == null or mesh.get_node_or_null(mesh.skeleton) != rig: continue
		var binds := PackedInt32Array()
		var has_foot := false
		for bind in mesh.skin.get_bind_count():
			var index := mesh.skin.get_bind_bone(bind)
			if index < 0: index = rig.find_bone(mesh.skin.get_bind_name(bind))
			binds.append(index)
			has_foot = has_foot or bones.has(index)
		if not has_foot: continue
		for surface in mesh.mesh.get_surface_count():
			var arrays := mesh.mesh.surface_get_arrays(surface)
			if arrays[Mesh.ARRAY_BONES] == null: continue
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var stride := joints.size() / vertices.size()
			for vertex in vertices.size():
				var best := vertex * stride
				for slot in range(best + 1, best + stride):
					if weights[slot] > weights[best]: best = slot
				var bind := joints[best]
				var bone := binds[bind]
				if not bones.has(bone): continue
				var local := mesh.skin.get_bind_pose(bind) * vertices[vertex]
				var rest := rig.get_bone_global_rest(bone) * local
				if not points.has(bone): points[bone] = {}
				var extrema: Dictionary = points[bone]
				for slope: float in SOLE_SLOPES:
					var depth := rest.y + slope * rest.z
					if not extrema.has(slope) or depth < extrema[slope][0]:
						extrema[slope] = [depth, local]
	return points

static func fit(avatar: Node3D, driver: Skeleton3D, visible_rig: Skeleton3D, source: Dictionary, path: NodePath, floor_y: float, identity: String, revision: String) -> Dictionary:
	var ids := []
	for id in source: ids.append(source[id].get_instance_id())
	var key := [identity, ids]
	if _fits.has(key) and _fits[key].revision == revision: return _fits[key]
	var points := sole_points(avatar, visible_rig)
	var clips := {}
	if not points.is_empty():
		var frame := Transform3D.IDENTITY
		var cursor: Node3D = visible_rig
		while cursor != avatar:
			frame = cursor.transform * frame
			cursor = cursor.get_parent_node_3d()
		var fitted_sources := {}
		for id in source:
			var airborne: bool = id in [&"run", &"jog"]
			var clip_key := [source[id].get_instance_id(), airborne]
			if not fitted_sources.has(clip_key):
				fitted_sources[clip_key] = _fit_clip(source[id], driver, visible_rig, points, frame, floor_y, path, airborne)
			clips[id] = fitted_sources[clip_key]
	_fits[key] = {"revision": revision, "clips": clips, "soles": points}
	return _fits[key]

static func _fit_clip(clip: Animation, driver: Skeleton3D, target: Skeleton3D, points: Dictionary, frame: Transform3D, floor_y: float, path: NodePath, running: bool) -> Animation:
	var hip := target.find_bone("J_Bip_C_Hips")
	var hip_track := clip.find_track(NodePath("%s:J_Bip_C_Hips" % path), Animation.TYPE_POSITION_3D)
	if hip < 0 or hip_track < 0: return clip
	var needed := {}
	for tip: int in points:
		var bone := tip
		while bone >= 0:
			needed[bone] = true
			bone = target.get_bone_parent(bone)
	var indices := needed.keys()
	indices.sort()
	var chain := []
	for bone: int in indices:
		var name := target.get_bone_name(bone)
		var src := driver.find_bone(name)
		if src < 0: return clip
		var node := NodePath("%s:%s" % [path, name])
		var rest := driver.get_bone_rest(src)
		chain.append([bone, target.get_bone_parent(bone), rest, target.get_bone_rest(bone) * rest.affine_inverse(),
			clip.find_track(node, Animation.TYPE_POSITION_3D), clip.find_track(node, Animation.TYPE_ROTATION_3D), clip.find_track(node, Animation.TYPE_SCALE_3D)])
	var count := maxi(1, ceili(clip.length * 60.0))
	var rises := PackedFloat32Array()
	var maximum := -INF
	for sample in count + 1:
		var time := clip.length * sample / count
		var poses := {}
		var vertical_gain := 1.0
		for link: Array in chain:
			var rest: Transform3D = link[2]
			var pos := clip.position_track_interpolate(link[4], time) if link[4] >= 0 else rest.origin
			var rot := clip.rotation_track_interpolate(link[5], time) if link[5] >= 0 else rest.basis.get_rotation_quaternion()
			var size := clip.scale_track_interpolate(link[6], time) if link[6] >= 0 else rest.basis.get_scale()
			var parent: Transform3D = poses.get(link[1], frame)
			var neutral: Transform3D = parent * link[3]
			poses[link[0]] = neutral * Transform3D(Basis(rot).scaled_local(size), pos)
			if link[0] == hip: vertical_gain = neutral.basis.y.y
		if vertical_gain < 0.001: return clip
		var low := INF
		for bone: int in points:
			for extreme: Array in points[bone].values():
				var p: Vector3 = poses[bone] * extreme[1]
				low = minf(low, p.y)
		var rise := (floor_y - low) / vertical_gain
		rises.append(rise)
		maximum = maxf(maximum, rise)
	var fitted := clip.duplicate() as Animation
	# Running has a flight phase. Shift the entire trajectory by its contact minimum.
	if running:
		for i in fitted.track_get_key_count(hip_track):
			var pos: Vector3 = fitted.track_get_key_value(hip_track, i)
			fitted.track_set_key_value(hip_track, i, pos + Vector3.UP * maximum)
	else:
		for i in range(fitted.track_get_key_count(hip_track) - 1, -1, -1):
			fitted.track_remove_key(hip_track, i)
		for sample in count + 1:
			var time := clip.length * sample / count
			var pos := clip.position_track_interpolate(hip_track, time)
			fitted.position_track_insert_key(hip_track, time, pos + Vector3.UP * rises[sample])
	return fitted
