@tool
extends RefCounted

const Plot = preload("res://addons/ember_import/ember_plot_construction.gd")
const PAVING_SCALE_MIN := 0.25
const PAVING_SCALE_MAX := 4.0
const PAVING_FINISHES := {
	"paving": {"title": "Брусчатка"},
	"stone": {"title": "Камень"},
	"fine_setts": {"title": "Мелкий камень", "repeat_m": 1.35, "texture": "paving_fine_setts.svg"},
	"rectangular_setts": {"title": "Прямоугольная брусчатка", "repeat_m": 1.0, "texture": "dressed_limestone.svg"},
	"brick_paving": {"title": "Кирпич", "repeat_m": 0.6, "texture": "red_brick.svg"},
	"round_setts": {"title": "Округлые камни", "repeat_m": 1.3, "texture": "paving_rounded_stone.svg"},
	"flagstones": {"title": "Каменные плиты", "repeat_m": 2.15, "texture": "paving_flagstones.svg"},
}

const DEFAULT := {"paving": "paving", "paving_scale": 1.0, "paving_angle_deg": 0.0}


static func paving_material(finish: String, scale: float) -> StandardMaterial3D:
	var spec: Dictionary = PAVING_FINISHES.get(finish, {})
	var material: StandardMaterial3D
	if spec.has("texture"):
		material = Plot.wall_material(Color.WHITE)
		material.albedo_texture = load("res://content/building_materials/".path_join(spec.texture)) as Texture2D
		material.uv1_scale = Vector3.ONE / float(spec.repeat_m)
	else:
		material = Plot._street_bridge_deck_material(finish, 1.0)
	material.uv1_scale /= clampf(scale if is_finite(scale) else 1.0, PAVING_SCALE_MIN, PAVING_SCALE_MAX)
	return material
