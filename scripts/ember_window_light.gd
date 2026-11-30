@tool
extends Node3D

const LINK := "window_light_id"

@export var link: String


func _ready() -> void:
	if link.is_empty(): return
	var wall := get_parent().get_parent()
	var entrance := wall.get_parent().get_node_or_null("ДверьВИнтерьер") as EmberInteract
	var energy := room_spill(entrance.target_map_id, link) if entrance != null else 0.0
	var spot := get_node("Луч") as SpotLight3D
	spot.light_energy = energy
	spot.visible = energy > 0.0
	if energy <= 0.0: return
	for pane: MeshInstance3D in get_parent().find_children("*", "MeshInstance3D", true, false):
		var title := str(pane.name).to_lower()
		if not ("pane" in title or "glass" in title or "glazing" in title): continue
		var source := pane.get_active_material(0) as StandardMaterial3D
		if source == null: continue
		var glass := source.duplicate() as StandardMaterial3D
		glass.emission_enabled = true
		glass.emission = Color("ffbc79")
		glass.emission_energy_multiplier = minf(energy * 0.30, 1.5)
		pane.material_override = glass


static func room_spill(map_id: String, id: String) -> float:
	if map_id.is_empty(): return 0.0
	var path := EmberMapTransition.scene_path(map_id)
	if not ResourceLoader.exists(path, "PackedScene"): return 0.0
	var state := (load(path) as PackedScene).get_state()
	for index in state.get_node_count():
		if str(state.get_node_path(index)).trim_prefix("./") != "Map/Props/Комнаты": continue
		for property in state.get_node_property_count(index):
			if state.get_node_property_name(index, property) != &"metadata/_ember_room_plan": continue
			for room: Dictionary in state.get_node_property_value(index, property):
				for window: Dictionary in room.get("windows", []):
					var profile: Dictionary = window.opening.get("daylight", {})
					if profile.get("peer", "") != id: continue
					var lamps: Array = room.get("wall_items", []) + room.get("items", [])
					if lamps.any(_lamp_on): return profile.get("spill", 0.0)
			return 0.0
	return 0.0


static func _lamp_on(item: Dictionary) -> bool:
	var energy: float = item.get("light", {}).get("energy", 1.0)
	if energy <= 0.0: return false
	if item.tool == "pendant": return true
	if item.tool != "room_decor": return false
	var model := load(item.asset) as PackedScene if ResourceLoader.exists(item.asset, "PackedScene") else null
	if model == null: return false
	var node := model.instantiate()
	var lights := node.find_children("*", "Light3D", true, false)
	var enabled := lights.any(func(light: Light3D):
		return (light is OmniLight3D or light is SpotLight3D) and light.visible and (light.light_energy > 0.0 or item.has("light")))
	node.free()
	return enabled


static func beam(options: Dictionary, side: float, tilt: float, yaw: float, energy: float, tint: Color, setback: float) -> SpotLight3D:
	var pitch := deg_to_rad(tilt)
	var turn := deg_to_rad(yaw)
	var direction := Vector3(sin(turn) * cos(pitch), -sin(pitch), side * cos(turn) * cos(pitch))
	var aperture := Vector3(options.center, float(options.bottom) + float(options.height) * 0.5, 0)
	var spot := SpotLight3D.new()
	spot.name = "Луч"
	spot.transform = Transform3D(Basis.looking_at(direction), aperture - direction * setback)
	spot.light_color = tint
	spot.light_energy = energy
	spot.spot_range = setback + 6.0
	spot.spot_angle = 34.0
	spot.spot_angle_attenuation = 0.65
	spot.shadow_enabled = true
	spot.shadow_bias = 0.045
	spot.shadow_normal_bias = 0.2
	return spot
