@tool
extends Node3D
## Contact cues for the projected battle. It never queries physics or applies damage.

const StaffBolt := preload("res://scripts/ember_staff_projectile.gd")
const COLORS := {
	"melee": Color("ffdfa2"), "shot": Color("ffcc78"), "water": Color("55dfff"),
	"fire": Color("ff692f"), "frost": Color("bbedff"), "lightning": Color("fff184"),
	"heal": Color("8affab"), "guard": Color("89bfff"), "utility": Color("d3bdff"),
	"miss": Color("b6bccb"), "immune": Color("d2c8ff"),
}
var _materials: Dictionary = {}


static func style_for(action: Dictionary, resolved: Dictionary) -> String:
	var explicit := str(action.get("presentation", "auto"))
	if explicit in COLORS:
		return explicit
	if str(action.get("effect", "")) in ["guard", "defend", "held_guard"]:
		return "guard"
	if not resolved.get("restoreHp", {}).is_empty() or not resolved.get("restoreMp", {}).is_empty():
		return "heal"
	match str(action.get("element", "")):
		"water": return "water"
		"fire": return "fire"
		"cold": return "frost"
		"lightning": return "lightning"
	if str(action.get("scaling", "")) == "strength" and int(action.get("power", 0)) > 0:
		return "melee"
	return "utility"


func launch(style: String, from: Vector3, to: Vector3, rate: float) -> Tween:
	if from.distance_squared_to(to) < 0.04:
		return null
	var color: Color = COLORS[style]
	var bolt := MeshInstance3D.new()
	bolt.name = "BattleProjectile_" + style
	if style == "water":
		StaffBolt.style_bolt(bolt, 1.22, color)
	elif style == "shot":
		var arrow := PrismMesh.new()
		arrow.size = Vector3(0.10, 0.62, 0.10)
		arrow.material = _material(color)
		bolt.mesh = arrow
	else:
		var orb := SphereMesh.new()
		orb.radius = 0.16
		orb.height = 0.38
		orb.radial_segments = 8
		orb.rings = 4
		orb.material = _material(color)
		bolt.mesh = orb
	bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bolt.position = from
	bolt.quaternion = Quaternion(Vector3.UP, (to - from).normalized())
	add_child(bolt)
	var flight := bolt.create_tween().set_speed_scale(rate)
	flight.tween_property(bolt, "position", to, clampf(from.distance_to(to) / 10.0, 0.12, 0.43))
	flight.tween_callback(bolt.queue_free)
	return flight


func cue(style: String, at: Vector3, rate: float, scale_factor := 1.0, burst := true) -> void:
	var color: Color = COLORS[style]
	var ring := TorusMesh.new()
	ring.inner_radius = (0.28 if style != "guard" else 0.36) * scale_factor
	ring.outer_radius = 0.45 * scale_factor
	ring.rings = 20
	ring.ring_segments = 5
	var mark := _mesh("BattleCue_" + style, ring, color, at)
	if style == "guard" or style == "immune":
		mark.rotation.x = PI * 0.5
	mark.scale = Vector3.ONE * 0.45
	var pulse := mark.create_tween().set_speed_scale(rate)
	pulse.tween_property(mark, "scale", Vector3.ONE * 1.25, 0.13)
	pulse.tween_property(mark, "scale", Vector3(1.43, 0.06, 1.43), 0.19)
	pulse.tween_callback(mark.queue_free)
	if burst and style in ["water", "fire", "frost", "heal"]:
		_burst(style, at, rate)


func _burst(style: String, at: Vector3, rate: float) -> void:
	var mesh := PrismMesh.new()
	mesh.size = Vector3(0.12, 0.35 if style == "frost" else 0.23, 0.12)
	var color: Color = COLORS[style]
	for index in 5:
		var radial := Vector3.RIGHT.rotated(Vector3.UP, TAU * index / 5.0)
		var spark := _mesh("BattleSpark_" + style, mesh, color, at + radial * 0.1)
		spark.quaternion = Quaternion(Vector3.UP, (radial * 0.52 + Vector3.UP).normalized())
		var tween := spark.create_tween().set_speed_scale(rate).set_parallel()
		tween.tween_property(spark, "position", at + radial * 0.47 + Vector3.UP * 0.4, 0.29)
		tween.tween_property(spark, "scale", Vector3.ONE * 0.05, 0.29)
		tween.chain().tween_callback(spark.queue_free)


func trace(style: String, from: Vector3, to: Vector3, rate: float) -> void:
	var distance := from.distance_to(to)
	if distance <= 0.02:
		return
	var beam := CylinderMesh.new()
	beam.height = distance
	beam.top_radius = 0.028 if style == "lightning" else 0.043
	beam.bottom_radius = beam.top_radius
	beam.radial_segments = 5
	var mark := _mesh("BattleTrace_" + style, beam, COLORS[style], (from + to) * 0.5)
	mark.quaternion = Quaternion(Vector3.UP, (to - from).normalized())
	var tween := mark.create_tween().set_speed_scale(rate)
	tween.tween_property(mark, "scale", Vector3(0.08, 1.0, 0.08), 0.23)
	tween.tween_callback(mark.queue_free)


func caption(text: String, style: String, at: Vector3, rate: float) -> void:
	var label := Label3D.new()
	label.name = "BattleOutcome"
	label.text = text
	label.modulate = COLORS[style]
	label.outline_size = 9
	label.font_size = 39
	label.pixel_size = 0.005
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = at
	add_child(label)
	var tween := label.create_tween().set_speed_scale(rate).set_parallel()
	tween.tween_property(label, "position:y", at.y + 0.45, 0.70)
	tween.tween_property(label, "modulate:a", 0.0, 0.35).set_delay(0.35)
	tween.tween_property(label, "outline_modulate:a", 0.0, 0.35).set_delay(0.35)
	tween.chain().tween_callback(label.queue_free)


func clear_cues() -> void:
	for node in get_children():
		remove_child(node)
		node.queue_free()


func _mesh(label: String, shape: PrimitiveMesh, color: Color, at: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = shape
	node.material_override = _material(color)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = at
	add_child(node)
	return node


func _material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = color
		_materials[color] = material
	return _materials[color]
