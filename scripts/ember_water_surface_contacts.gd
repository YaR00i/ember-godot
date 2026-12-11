extends RefCounted
## Packs the shared water shader contact uniforms for terrain and local surfaces.
const MAX_FOOTPRINTS := 8

var texture: ImageTexture
var _distance_image: Image
var _distance_ids := PackedInt64Array()


func update(contacts: Array[EmberWaterContact3D], units_per_metre: float, wave_field: bool,
		footprint_for: Callable, wakes_for: Callable, set_parameter: Callable) -> void:
	var footprints: Array[Dictionary] = []
	var wakes := PackedVector4Array()
	var wake_details := PackedVector4Array()
	wakes.resize(12)
	wake_details.resize(12)
	var wake_count := 0
	var visible_contacts := 0
	for contact in contacts:
		if is_instance_valid(contact) and is_instance_valid(contact.get_parent()) and contact.get_parent().is_visible_in_tree():
			visible_contacts += 1
	var wake_budget := maxi(1, int(12.0 / maxi(1, visible_contacts)))
	for contact in contacts:
		if not is_instance_valid(contact): continue
		if not is_instance_valid(contact.get_parent()) or not contact.get_parent().is_visible_in_tree(): continue
		if footprints.size() < MAX_FOOTPRINTS:
			var footprint: Dictionary = footprint_for.call(contact)
			if not footprint.is_empty():
				footprints.append(footprint)
		if not wakes_for.call(contact): continue
		# Reserve a share for every contact so a long leader trail cannot
		# consume all shader slots before the companions are visited.
		for sample in contact.surface_wake_samples(wake_budget):
			if wake_count >= 12: break
			var point: Vector3 = sample["position"]
			var forward: Vector2 = sample["forward"]
			wakes[wake_count] = Vector4(point.x / units_per_metre, point.z / units_per_metre, float(sample["age"]), float(sample.get("strength", 1.0)))
			wake_details[wake_count] = Vector4(forward.x, forward.y, float(sample["life"]), float(sample["radius"]))
			wake_count += 1
	update_footprints(footprints, units_per_metre, set_parameter)
	set_parameter.call("object_contact_available", 1.0 if visible_contacts > 0 else 0.0)
	set_parameter.call("object_wave_interaction", 1.0 if wave_field else 0.0)
	set_parameter.call("reaction_samples", wakes)
	set_parameter.call("reaction_details", wake_details)
	set_parameter.call("reaction_count", wake_count)


func update_footprints(footprints: Array[Dictionary], units_per_metre: float,
		set_parameter: Callable, bounds_padding := 0.0) -> void:
	var shapes := PackedVector4Array()
	var metadata := PackedVector2Array()
	var distance_images: Array[Image] = []
	var distance_ids := PackedInt64Array()
	shapes.resize(MAX_FOOTPRINTS)
	metadata.resize(MAX_FOOTPRINTS)
	distance_images.resize(MAX_FOOTPRINTS)
	distance_ids.resize(MAX_FOOTPRINTS)
	var count := mini(footprints.size(), MAX_FOOTPRINTS)
	var bounds := Rect2()
	for index in count:
		var footprint := footprints[index]
		var center: Vector2 = footprint["center"] / units_per_metre
		var half: Vector2 = footprint.get("half", Vector2.ONE * float(footprint.get("radius", 0.0))) / units_per_metre
		var kind := 1.0 if footprint["kind"] == "circle" else 0.0
		var angle := float(footprint.get("angle", 0.0))
		if bounds_padding > 0.0:
			# The actual section uses a padded atlas, but cull by its tighter local bounds.
			var axis := Vector2.from_angle(angle).abs()
			var extent := half * axis.x + Vector2(half.y, half.x) * axis.y
			var rect := Rect2(center - extent, extent * 2.0)
			bounds = rect if index == 0 else bounds.merge(rect)
		if footprint["kind"] == "mesh":
			kind = 2.0
			half = Vector2(footprint.distance_half) / units_per_metre
			distance_images[index] = footprint.distance
			distance_ids[index] = footprint.distance.get_instance_id()
		shapes[index] = Vector4(center.x, center.y, half.x, half.y)
		metadata[index] = Vector2(kind, angle)
	if texture == null or distance_ids != _distance_ids:
		_distance_ids = distance_ids
		if _distance_image == null:
			_distance_image = Image.create_empty(64, 64 * MAX_FOOTPRINTS, false, Image.FORMAT_RF)
		_distance_image.fill(Color(1000,0,0,1))
		for i in MAX_FOOTPRINTS:
			if distance_images[i] != null:
				_distance_image.blit_rect(distance_images[i], Rect2i(0,0,64,64), Vector2i(0,i*64))
		if texture == null: texture = ImageTexture.create_from_image(_distance_image)
		else: texture.update(_distance_image)
	set_parameter.call("object_contact_distance_map", texture)
	set_parameter.call("object_shapes", shapes)
	set_parameter.call("object_shape_meta", metadata)
	set_parameter.call("object_shape_count", count)
	if bounds_padding > 0.0:
		bounds = bounds.grow(bounds_padding)
		set_parameter.call("object_contact_bounds", Vector4(bounds.position.x, bounds.position.y, bounds.end.x, bounds.end.y))
