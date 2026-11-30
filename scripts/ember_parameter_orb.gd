extends MeshInstance3D

const COLORS := {
	"neutral": Color("#c6c8d1"), "ice": Color("#6bdeff"), "fire": Color("#ff9855"),
	"water": Color("#5799ff"), "lightning": Color("#ecd266"),
}


func apply_item_parameters(properties: Dictionary) -> void:
	var element := str(properties.get("element", "neutral"))
	if material_override == null:
		material_override = StandardMaterial3D.new()
	material_override.albedo_color = COLORS.get(element, COLORS.neutral)
	material_override.emission_enabled = element != "neutral"
	material_override.emission = material_override.albedo_color
	material_override.emission_energy_multiplier = 0.35
