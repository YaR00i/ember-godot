@tool
extends Node3D

const OVERRIDE_LIGHT := &"_ConstructionLight"

@export var light_settings: Dictionary = {}


func _enter_tree() -> void:
	if light_settings.is_empty(): return
	var source := find_light(self, false)
	if source == null: return
	var spot := wants_spot(source, light_settings)
	if not spot and source is OmniLight3D:
		if light_settings.has("kind"): source.show()
		apply_light(source, light_settings)
		return
	if not light_settings.has("kind") and source is SpotLight3D:
		apply_light(source, light_settings)
		return

	# The asset's original light stays in the instance. This child is recreated
	# from the saved mount settings and has no scene owner.
	var light := get_node_or_null(NodePath(OVERRIDE_LIGHT)) as Light3D
	if light == null:
		light = make_light(source, spot)
		light.name = OVERRIDE_LIGHT
		var pose := source.transform
		var parent := source.get_parent()
		while parent != self:
			if parent is Node3D: pose = parent.transform * pose
			parent = parent.get_parent()
		light.transform = pose
		add_child(light, false, Node.INTERNAL_MODE_BACK)
	source.hide()
	apply_light(light, light_settings)


static func find_light(mount: Node3D, include_override := true) -> Light3D:
	if include_override:
		var override := mount.get_node_or_null(NodePath(OVERRIDE_LIGHT)) as Light3D
		if override != null: return override
	var fallback: Light3D = null
	for light: Light3D in mount.find_children("*", "Light3D", true, false):
		if not (light is OmniLight3D or light is SpotLight3D): continue
		if not include_override or light.visible: return light
		if fallback == null: fallback = light
	return fallback


static func wants_spot(source: Light3D, settings: Dictionary) -> bool:
	return settings.get("kind", "spot" if source is SpotLight3D else "point") == "spot"


static func light_range(light: Light3D) -> float:
	return light.spot_range if light is SpotLight3D else light.omni_range


static func make_light(source: Light3D, spot: bool) -> Light3D:
	var light: Light3D = (SpotLight3D.new() as Light3D) if spot else OmniLight3D.new()
	light.light_color = source.light_color
	light.light_energy = source.light_energy
	light.shadow_enabled = source.shadow_enabled
	light.light_cull_mask = source.light_cull_mask
	light.shadow_caster_mask = source.shadow_caster_mask
	light.shadow_bias = source.shadow_bias
	light.shadow_normal_bias = source.shadow_normal_bias
	light.shadow_blur = source.shadow_blur
	apply_light(light, {"range": light_range(source)})
	return light


static func apply_light(light: Light3D, settings: Dictionary) -> void:
	light.light_color = settings.get("color", light.light_color)
	light.light_energy = settings.get("energy", light.light_energy)
	light.shadow_enabled = settings.get("shadows", light.shadow_enabled)
	light.set_meta(&"ember_keep_light_settings", true)
	if settings.has("shadows"): light.set_meta(&"ember_keep_light_shadows", true)
	if light is SpotLight3D:
		light.spot_range = settings.get("range", light.spot_range)
		light.spot_angle = settings.get("angle", light.spot_angle)
		if settings.has("tilt"):
			light.rotation_degrees = Vector3(-float(settings.tilt), float(settings.get("azimuth", 0.0)) + 180.0, 0.0)
	else:
		light.omni_range = settings.get("range", light.omni_range)
