extends RefCounted
## Assemble the selected island grass from the authored Terrain3D mesh slots.
const MALIDO := preload("res://world_look/upstream/malido_grass/material.tres")
const ISLAND_MALIDO := preload("res://world_look/upstream/malido_grass/island_grass.gdshader")
const STOCK_ISLAND_GRASS := preload("res://world_look/meadow/island_grass.gdshader")


static func install(terrain: Terrain3D) -> Dictionary:
	var prepared := prepare(terrain)
	terrain.set("grass_color_shader", ISLAND_MALIDO)
	terrain.assets = prepared.assets
	return prepared.materials


static func prepare(terrain: Terrain3D) -> Dictionary:
	var meadow_shader := terrain.get("grass_color_shader") as Shader
	var blades := _island_meadow_mesh()
	var materials := {}
	var assets := terrain.assets.duplicate() as Terrain3DAssets
	var slots := terrain.assets.get_mesh_list()
	for index in slots.size():
		var source: Terrain3DMeshAsset = slots[index]
		if source == null: continue
		var palette := source.material_override as ShaderMaterial
		if palette == null: continue
		if palette.shader == ISLAND_MALIDO:
			materials[source.id] = palette
			continue
		if palette.shader not in [meadow_shader, STOCK_ISLAND_GRASS]: continue
		var meadow_color: Color = palette.get_shader_parameter("grass_tint")
		var pigment: Variant = palette.get_shader_parameter("meadow_pigment_variation")
		var height: float = palette.get_shader_parameter("tuft_height")
		var spread: Vector2 = palette.get_shader_parameter("tuft_spread")
		var material := MALIDO.duplicate() as ShaderMaterial
		material.shader = ISLAND_MALIDO
		material.resource_local_to_scene = true
		material.set_shader_parameter("top_color", meadow_color.lerp(Color(0.64, 0.73, 0.34), 0.25))
		material.set_shader_parameter("bottom_color", meadow_color.darkened(0.23))
		material.set_shader_parameter("meadow_pigment_variation", float(pigment) if pigment != null else 0.60)
		material.set_shader_parameter("blade_height_scale", height / 0.31)
		material.set_shader_parameter("blade_width_scale", clampf(spread.length() * 0.59, 0.78, 1.38))
		var asset := source.duplicate() as Terrain3DMeshAsset
		asset.scene_file = blades
		asset.material_override = material
		asset.cast_shadows = RenderingServer.SHADOW_CASTING_SETTING_OFF
		# Terrain3D culls a whole cell. Distant reduction happens per authored
		# placement in Malido, finishing before any cell reaches its cull range.
		asset.last_lod = 0
		asset.lod0_range = 138.0
		asset.fade_margin = 0.0
		assets.set_mesh_asset(source.id, asset)
		materials[source.id] = material
	return {"assets": assets, "materials": materials}



static func _island_meadow_mesh() -> PackedScene:
	# Five separate tapered blades share a small footprint. The two faces
	# meet at the widest point and the point root cannot show a square edge.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade in 5:
		var azimuth: float = [0.20, 1.57, 2.83, 4.12, 5.37][blade]
		var heading := Vector3.RIGHT.rotated(Vector3.UP, azimuth)
		var width_axis := Vector3.UP.cross(heading)
		var root: Vector3 = heading * [0.018, 0.049, 0.040, 0.032, 0.055][blade] + Vector3.DOWN * 0.038
		var height: float = [0.42, 0.35, 0.39, 0.31, 0.34][blade]
		var half_width: float = [0.042, 0.034, 0.041, 0.034, 0.038][blade]
		var center := root + Vector3.UP * (height * 0.45) + heading * height * 0.18
		var tip := root + Vector3.UP * height + heading * height * 0.63
		var left := center - width_axis * half_width
		var right := center + width_axis * half_width
		var vertices := [root, left, right, left, tip, right]
		var uvs := [Vector2(0.5, 1), Vector2(0, 0.55), Vector2(1, 0.55),
			Vector2(0, 0.55), Vector2(0.5, 0), Vector2(1, 0.55)]
		for index in vertices.size():
			surface.set_normal(Vector3.UP)
			surface.set_uv(uvs[index])
			surface.add_vertex(vertices[index])
	var instance := MeshInstance3D.new()
	instance.name = "LOD0"
	instance.mesh = surface.commit()
	var packed := PackedScene.new()
	packed.pack(instance)
	instance.free()
	return packed
