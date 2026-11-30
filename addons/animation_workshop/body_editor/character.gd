@tool
# Baked character from body_editor_lab (scripts/bake_character.py): the GLB plus its rig JSON.
# Puts the toon skin on face and body (body colour = face texture along the neck seam, details: <name>_skin_detail.png), builds a SpringBoneSimulator3D
# from the VRM spring data (hair, bust) with sphere colliders plus body capsules (rig "body_capsules"), the spring character
# from <name>_physics.json, and drives X_blink_hide_* from the blink keys.
## Reused body_editor_lab loader; source owner remains its character/character.gd.
extends Node3D

@export var glb_path := ""
@export var rig_path := ""
const SKIN_SHADER := preload("res://addons/animation_workshop/body_editor/mtoon_lite.gdshader")
const CLOTH_SHADER := preload("res://addons/animation_workshop/body_editor/mtoon_cloth.gdshader")   # the same toon code, both sides
const FACE_PART_SHADER := preload("res://addons/animation_workshop/body_editor/face_part.gdshader")
const BLINK_FROM := 0.85       # as in the rig JSON: hide the iris when a blink key is above 85 %
var model: Node3D
var skeleton: Skeleton3D
var face: MeshInstance3D
var body: MeshInstance3D
var pcor := []      # shoulder pose correctives: [mesh/index targets, elbow, shoulder, chest, target in chest rest frame, k]
var springs: SpringBoneSimulator3D
var rig := {}

func _ready() -> void:
	if rig_path.begins_with("./"):rig_path=scene_file_path.get_base_dir().path_join(rig_path.trim_prefix("./"))
	if glb_path.begins_with("./"):glb_path=scene_file_path.get_base_dir().path_join(glb_path.trim_prefix("./"))
	if has_node("Model"): model = get_node("Model")
	else:                    # a GLB outside the project (e.g. a private test character on another disk), loaded at run time
		var doc := GLTFDocument.new(); var st := GLTFState.new()
		assert(doc.append_from_file(glb_path, st) == OK, glb_path); model = doc.generate_scene(st)
	if model.get_parent()==null:
		model.name="Model";add_child(model)
	rig = JSON.parse_string(FileAccess.get_file_as_string(rig_path))
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	for n in model.find_children("*", "MeshInstance3D", true, false):
		if n.name == "Face": face = n
		if n.name == "SkinBaked": body = n
	_apply_skin()
	_build_springs()
	_setup_pose_correctives()
	skeleton.skeleton_updated.connect(_update_pose_correctives)

static func to_godot(v: Array) -> Vector3:      # rig JSON uses Blender axes (z up)
	return Vector3(v[0], v[2], -v[1])

func _skin_material(tex: Texture2D, color: Color, p: Dictionary, shader: Shader = SKIN_SHADER) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	if tex: m.set_shader_parameter("base_tex", tex)
	m.set_shader_parameter("lit_color", color)
	var f: Array = p["shade_factor"]
	m.set_shader_parameter("shade_factor", Vector3(f[0], f[1], f[2]))
	m.set_shader_parameter("shading_shift", p["shading_shift"])
	m.set_shader_parameter("shading_toony", p["shading_toony"])
	return m

# skin details from the rig JSON: slider values, colours and the body detail map (<name>_skin_detail.png next to the rig)
func _set_detail(m: ShaderMaterial, d: Dictionary, tex: Texture2D) -> void:
	m.set_shader_parameter("warm", d.get("warm", 0.0))
	if tex == null: return
	m.set_shader_parameter("detail_tex", tex)
	for k in ["joints", "creases", "nails"]: m.set_shader_parameter(k, d.get(k, 0.0))
	var nc: Array = d.get("nail_color_srgb", [1.0, 0.87, 0.86])
	m.set_shader_parameter("nail_color", Color(nc[0], nc[1], nc[2]))
	var cols: Dictionary = d.get("colors", {})
	for k in ["blush", "crease", "nail_rim", "warm_shade", "warm_band"]:
		if cols.has(k):
			var v: Array = cols[k]
			m.set_shader_parameter("nail_rim_mul" if k == "nail_rim" else (k if k.begins_with("warm") else k + "_mul"), Vector3(v[0], v[1], v[2]))

func _detail_texture(d: Dictionary) -> Texture2D:
	if not d.has("texture"): return null
	return _load_png(d["texture"])

func _load_png(file: String) -> Texture2D:          # a map written by the bake next to the rig JSON
	var path: String = rig_path.get_base_dir().path_join(file)
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null or img.is_empty(): return null
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _srgb(v: Array) -> Color:
	return Color(v[0], v[1], v[2])

# face makeup (rig skin.makeup): masks + slider values; layers2 on the body = the hair roots on the skull
func _set_makeup(m: ShaderMaterial, mk: Dictionary, layers: Texture2D, layers2: Texture2D) -> void:
	if mk.is_empty(): return
	var v: Dictionary = mk["values"]; var cs: Dictionary = mk["colors_srgb"]
	if layers: m.set_shader_parameter("layers_tex", layers)
	if layers2: m.set_shader_parameter("layers2_tex", layers2)
	for k in ["blush", "shadow", "lips", "freckles", "roots"]:
		m.set_shader_parameter("mk_" + k, v.get(k, 0.0) if (layers if k in ["blush", "shadow", "lips"] else layers2) else 0.0)
		m.set_shader_parameter("mk_" + k + "_color", _srgb(cs[k + "_color"]))
	var lay: Dictionary = mk.get("layout", {})
	if layers == null or lay.is_empty(): return
	# layout is in Blender UV (v up); glTF / Godot UV has v flipped: v' = 1 - v, so "up" offsets change sign
	var k: float = float(mk.get("move_range", 0.25)) * float(lay["D"])
	var ku: float = k * float(lay["ku"]); var kv: float = k * float(lay["kv"])
	var g := func(a: Array) -> Vector2: return Vector2(a[0], 1.0 - a[1])
	m.set_shader_parameter("u_mid", lay["u_mid"])
	m.set_shader_parameter("out_sign_l", 1.0 if float(lay["blush_L"][0]) > float(lay["u_mid"]) else -1.0)
	m.set_shader_parameter("blush_c_l", g.call(lay["blush_L"])); m.set_shader_parameter("blush_c_r", g.call(lay["blush_R"]))
	m.set_shader_parameter("blush_off", Vector2(v.get("blush_out", 0.0) * ku, -v.get("blush_up", 0.0) * kv))
	m.set_shader_parameter("blush_size", v.get("blush_size", 1.0)); m.set_shader_parameter("blush_edge", v.get("blush_edge", 0.0))
	if lay.has("shadow_L"):
		m.set_shader_parameter("shadow_c_l", g.call(lay["shadow_L"])); m.set_shader_parameter("shadow_c_r", g.call(lay["shadow_R"]))
	m.set_shader_parameter("shadow_off_v", -v.get("shadow_up", 0.0) * kv); m.set_shader_parameter("shadow_size", v.get("shadow_size", 1.0))
	m.set_shader_parameter("freckles_c", g.call(lay["freckles"]))
	m.set_shader_parameter("freckles_off_v", -v.get("freckles_up", 0.0) * kv)
	m.set_shader_parameter("freckles_size", v.get("freckles_size", 1.0)); m.set_shader_parameter("freckles_edge", v.get("freckles_edge", 0.0))

# eye / brow / lash materials: replaced only when the editor changed them (default = the VRoid look, untouched)
func _face_part_material(old: BaseMaterial3D, kind: String, mk: Dictionary) -> ShaderMaterial:
	var v: Dictionary = mk["values"]; var cs: Dictionary = mk["colors_srgb"]
	var recolor: float = v.get(kind, 0.0) if kind in ["iris", "brow", "lash"] else 0.0
	var dens: float = {"brow": v.get("brow_density", 1.0), "lash": v.get("lash_density", 1.0), "highlight": v.get("highlight", 1.0)}.get(kind, 1.0)
	if recolor == 0.0 and dens == 1.0: return null
	var m := ShaderMaterial.new(); m.shader = FACE_PART_SHADER
	m.set_shader_parameter("base_tex", old.albedo_texture if old.albedo_texture else old.emission_texture)
	m.set_shader_parameter("recolor", recolor); m.set_shader_parameter("alpha_mul", dens)
	m.set_shader_parameter("avg_luminance", mk["avg_luminance"].get(kind, 0.5))
	if kind == "iris":
		m.set_shader_parameter("iris_gradient", true); m.set_shader_parameter("hetero", v.get("hetero", 0.0))
		for k in ["top", "bottom"]:
			m.set_shader_parameter("color_" + k, _srgb(cs["iris_" + k])); m.set_shader_parameter("color2_" + k, _srgb(cs["iris2_" + k]))
	elif kind in ["brow", "lash"]:
		m.set_shader_parameter("color_top", _srgb(cs[kind + "_color"]))
	return m

func _apply_skin() -> void:
	var sk: Dictionary = rig["skin"]
	var c: Array = sk["body_color_srgb"]
	var d: Dictionary = sk.get("detail", {})
	var dtex := _detail_texture(d)
	var mk: Dictionary = sk.get("makeup", {})
	var mtex := {}
	for k in mk.get("textures", {}): mtex[k] = _load_png(mk["textures"][k])
	var cloth := {}          # wardrobe parts from the editor (rig "garments"): the same toon shading as the skin, in the part's colour,
	                         # over the part's own texture when it has one (<name>_cloth_<n>.png; alpha = see-through, dithered)
	for g in rig.get("garments", []): cloth[g["mesh"]] = g
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		for i in mi.mesh.get_surface_count():
			var old := mi.mesh.surface_get_material(i)
			if cloth.has(String(mi.name)):
				var g: Dictionary = cloth[String(mi.name)]
				var cm := _skin_material(_load_png(g["texture"]) if g.has("texture") else null, _srgb(g["color_srgb"]), sk["body"], CLOTH_SHADER)
				cm.set_shader_parameter("alpha_dither", g.get("alpha", false))
				mi.set_surface_override_material(i, cm)
			elif mi.name == "SkinBaked":
				var m := _skin_material(null, Color(c[0], c[1], c[2]), sk["body"])
				_set_detail(m, d, dtex)
				_set_makeup(m, mk, null, mtex.get("body_scalp"))
				m.set_shader_parameter("cover_on", sk.get("cover", false))
				mi.set_surface_override_material(i, m)
			elif mi.name == "Face" and old and old.resource_name.contains("Face_00_SKIN") and old is BaseMaterial3D:
				var tex: Texture2D = old.albedo_texture if old.albedo_texture else old.emission_texture
				var m := _skin_material(tex, Color.WHITE, sk["face"])
				_set_detail(m, d, null)
				_set_makeup(m, mk, mtex.get("face_layers"), mtex.get("face_layers2"))
				mi.set_surface_override_material(i, m)
			elif mi.name == "Face" and old is BaseMaterial3D and not mk.is_empty():
				for key in mk["parts"]:
					if old.resource_name.contains(key):
						var fm := _face_part_material(old, mk["parts"][key], mk)
						if fm: mi.set_surface_override_material(i, fm)

func _bone_pos(b: int) -> Vector3:
	return skeleton.get_bone_global_rest(b).origin

func _exit_tree() -> void:
	for c in body_capsules:
		if is_instance_valid(c) and c.get_parent() == null: c.free()

func _build_springs() -> void:
	springs = SpringBoneSimulator3D.new()
	springs.name = "Springs"
	skeleton.add_child(springs)
	var settings := []
	for s in rig["springs"]:
		var bones := []
		var end_name := ""
		for j in s["joints"]:
			if skeleton.find_bone(j["bone"]) >= 0: bones.append(j)
			else: end_name = j["bone"]                       # the VRoid "_end" tip node
		if bones.size() > 0: settings.append({"bones": bones, "end": end_name})
	springs.set_setting_count(settings.size())
	for i in settings.size():
		var bones: Array = settings[i]["bones"]
		var j0: Dictionary = bones[0]
		var last := skeleton.find_bone(bones[-1]["bone"])
		var tip := model.find_child(settings[i]["end"], true, false) as Node3D if settings[i]["end"] != "" else null
		var length := 0.05
		if tip: length = (skeleton.global_transform.affine_inverse() * tip.global_position).distance_to(_bone_pos(last))
		springs.set_root_bone_name(i, bones[0]["bone"])
		springs.set_end_bone_name(i, bones[-1]["bone"])
		springs.set_extend_end_bone(i, true)
		springs.set_end_bone_direction(i, SpringBoneSimulator3D.BONE_DIRECTION_FROM_PARENT)
		springs.set_end_bone_length(i, length)
		springs.set_gravity_direction(i, to_godot(j0["gravityDir"]))
		# the bust only bounces (VRM: no collider groups); hair collides with the VRM spheres and the body capsules
		var bust: bool = bones[0]["bone"].contains("Bust")
		springs.set_enable_all_child_collisions(i, not bust)
		spring_base.append({"kind": "bust" if bust else "hair", "radius": j0["hitRadius"], "stiffness": j0["stiffness"],
			"drag": j0["dragForce"], "gravity": j0["gravityPower"]})
	for c in rig["colliders"]:
		var b := skeleton.find_bone(c["bone"])
		if b < 0: continue
		var col := SpringBoneCollisionSphere3D.new()
		springs.add_child(col)
		col.set_bone_name(c["bone"])
		col.set_radius(c["radius"])
		col.set_position_offset(skeleton.get_bone_global_rest(b).basis.inverse() * to_godot(c["offset"]))
	for c in rig.get("body_capsules", []):
		var b := skeleton.find_bone(c["bone"])
		if b < 0: continue
		var rest := skeleton.get_bone_global_rest(b)
		var a := to_godot(c["a"]); var e := to_godot(c["b"])
		var col := SpringBoneCollisionCapsule3D.new()
		col.name = "Capsule_" + c["name"]
		springs.add_child(col)
		col.set_bone_name(c["bone"])
		col.set_radius(c["radius"])
		col.set_mid_height(a.distance_to(e))
		col.set_position_offset(rest.affine_inverse() * ((a + e) * 0.5))        # bone-local, like the spheres
		col.set_rotation_offset((rest.basis.inverse() * Basis(Quaternion(Vector3.UP, (e - a).normalized()))).get_rotation_quaternion())
		body_capsules.append(col)
	load_physics()

# ---------------- spring character (stiffness / drag / gravity per hair and bust, on top of the VRoid values) and the
# body capsules on / off. Saved next to the rig as <name>_physics.json; the live preview (preview/preview.tscn) edits it.
# defaults from tests/check_settle.gd: a little hair weight (VRoid has none: hair hung where a motion left it) settles the hair
# in ~1.3 s; more weight drops strands over the shoulders. Bust drag x2 calms it in ~0.5 s instead of ~0.8 s, same bounce.
const PHYS_DEFAULT := {"hair_stiffness": 1.0, "hair_drag": 1.0, "hair_gravity": 0.1, "hair_thickness": 0.01,
	"bust_stiffness": 1.0, "bust_drag": 2.0, "bust_gravity": 0.0, "body_capsules": true}
const PHYS_VROID := {"hair_stiffness": 1.0, "hair_drag": 1.0, "hair_gravity": 0.0, "hair_thickness": 0.0,
	"bust_stiffness": 1.0, "bust_drag": 1.0, "bust_gravity": 0.0, "body_capsules": false}
var physics := PHYS_DEFAULT.duplicate()
var spring_base := []
var body_capsules := []

func physics_path() -> String:
	return rig_path.get_basename().trim_suffix("_rig") + "_physics.json"

func load_physics() -> void:
	physics = PHYS_DEFAULT.duplicate()
	if FileAccess.file_exists(physics_path()):
		var d = JSON.parse_string(FileAccess.get_file_as_string(physics_path()))
		if d is Dictionary:
			for k in d: physics[k] = d[k]
	apply_physics()

func save_physics() -> void:
	var f := FileAccess.open(physics_path(), FileAccess.WRITE)
	f.store_string(JSON.stringify(physics, "\t"))

func apply_physics() -> void:
	# stiffness and drag: multipliers of the VRoid values; gravity: added (VRoid hair has none); hair thickness: the smallest
	# collision radius of a hair joint (some VRoid strands have 0, then the strand slides into the skin by its own thickness)
	for i in spring_base.size():
		var s: Dictionary = spring_base[i]; var k: String = s["kind"]
		springs.set_stiffness(i, s["stiffness"] * physics[k + "_stiffness"])
		springs.set_drag(i, clamp(s["drag"] * physics[k + "_drag"], 0.0, 1.0))
		springs.set_gravity(i, s["gravity"] + physics[k + "_gravity"])
		springs.set_radius(i, max(s["radius"], physics["hair_thickness"]) if k == "hair" else s["radius"])
	for c in body_capsules:        # off = taken out of the simulator (it collides with all its child collisions)
		var on: bool = physics["body_capsules"]
		if on and c.get_parent() == null: springs.add_child(c)
		elif not on and c.get_parent() == springs: springs.remove_child(c)

func _setup_pose_correctives() -> void:
	if body == null or not rig.has("pose_correctives"): return
	var meshes: Array[MeshInstance3D] = [body]
	for garment in rig.get("garments", []):
		var mesh := model.find_child(garment["mesh"], true, false) as MeshInstance3D
		if mesh != null: meshes.append(mesh)
	for key in rig["pose_correctives"]:
		var p: Dictionary = rig["pose_correctives"][key]
		var targets := []
		for mesh in meshes:
			var index := mesh.find_blend_shape_by_name(key)
			if index >= 0: targets.append([mesh, index])
		var chest := skeleton.find_bone(p["chest_bone"])
		var elbow := skeleton.find_bone(p["elbow_bone"])
		var upper := skeleton.find_bone(p["upper_bone"])
		if targets.is_empty() or chest < 0 or elbow < 0 or upper < 0: continue
		# target point in the chest bone's rest frame, so it rides along when the chest moves
		var t_local := skeleton.get_bone_global_rest(chest).affine_inverse() * to_godot(p["target_rest"])
		pcor.append([targets, elbow, upper, chest, t_local, float(p["k"])])

func _update_pose_correctives() -> void:
	for c in pcor:      # w = max(0, 1 - |elbow - target| / (k * |elbow - shoulder|)), as in the editor drivers
		var elbow := skeleton.get_bone_global_pose(c[1]).origin
		var shoulder := skeleton.get_bone_global_pose(c[2]).origin
		var target: Vector3 = skeleton.get_bone_global_pose(c[3]) * (c[4] as Vector3)
		var weight: float = maxf(0.0, 1.0 - elbow.distance_to(target) / (c[5] * elbow.distance_to(shoulder)))
		for binding in c[0]:
			(binding[0] as MeshInstance3D).set_blend_shape_value(binding[1], weight)

func _process(_delta: float) -> void:
	if face == null: return
	for key in rig["blink_hide"]:
		var m := 0.0
		for v in rig["blink_hide"][key]["vars"].values():
			var i := face.find_blend_shape_by_name(v)
			if i >= 0: m = max(m, face.get_blend_shape_value(i))
		var k := face.find_blend_shape_by_name(key)
		if k >= 0: face.set_blend_shape_value(k, clamp((m - BLINK_FROM) / (1.0 - BLINK_FROM), 0.0, 1.0))

