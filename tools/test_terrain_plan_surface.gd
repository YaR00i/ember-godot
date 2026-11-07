extends SceneTree
const Overlay = preload("res://addons/ember_import/ember_terrain_plan_surface.gd")
const Plan = preload("res://scripts/ember_terrain_plan_resource.gd")
const Terrain = preload("res://scripts/prototypes/ember_terrain_pilot_resource.gd")
const Editor = preload("res://addons/ember_import/ember_world_editor.gd")
class Surface extends Node3D:
	var _tiles := {}
	var _overviews := {}
	var document: Resource
	var revision := 0
	func column_revision() -> int: return revision
var errors: Array[String] = []
func check(ok: bool, label: String) -> void:
	if not ok: errors.append(label); push_error(label)
func tile(surface: Surface, key: Vector2i) -> MeshInstance3D:
	var node := Node3D.new(); surface.add_child(node)
	var ground := MeshInstance3D.new(); ground.name = "Ground"
	var mesh := PlaneMesh.new(); mesh.size = Vector2(64,64)
	ground.mesh = mesh; node.add_child(ground); surface._tiles[key] = node
	return ground
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var surface := Surface.new(); root.add_child(surface)
	var ground := tile(surface, Vector2i.ZERO)
	var original_mesh := ground.mesh; var original_count := surface.get_child_count(true)
	var previous := StandardMaterial3D.new(); ground.material_overlay = previous
	var plan := Plan.new()
	plan.regions.append({"id":"area","kind":"plateau","bounds":Rect2i(-1,-1,2,2)})
	plan.regions.append({"id":"coast","kind":"coast","points_m":PackedVector2Array([Vector2(-2,0),Vector2.ZERO,Vector2(2,1)])})
	var data := plan.data()
	var overlay := Overlay.new(); root.add_child(overlay)
	overlay.configure(surface, plan.regions, "area", PackedVector2Array(), {})
	check(ground.material_overlay is ShaderMaterial, "area is rendered on the physical mesh")
	check(ground.mesh == original_mesh and surface.get_child_count(true) == original_count, "no replacement or floating geometry")
	var material := ground.material_overlay as ShaderMaterial
	check(material.next_pass == previous, "prior overlay is preserved")
	var rebuilds := overlay.rebuilds
	for frame in 8: overlay.configure(surface, plan.regions, "area", PackedVector2Array(), {}); overlay.refresh()
	check(overlay.rebuilds == rebuilds and ground.material_overlay == material, "stationary plan reuses mask/material")
	overlay.set_cursor(Vector2(.25,.5),true)
	check(overlay.rebuilds==rebuilds and material.get_shader_parameter("detail_grid_enabled")==true, "quarter-metre cursor grid does not rebuild the plan")
	overlay.set_cursor(Vector2.ZERO,false)
	surface.transform = Transform3D(Basis(Vector3.UP,.4).scaled(Vector3(2,1,3)),Vector3(10,4,20))
	overlay.refresh()
	check(material.get_shader_parameter("world_to_plan") == surface.global_transform.affine_inverse(), "rotation and nonuniform scale use surface coordinates")
	var brush := ShaderMaterial.new()
	ground.material_overlay = brush; overlay.refresh()
	check(ground.material_overlay != brush and ground.material_overlay.next_pass == brush, "brush can change while the plan stays visible")
	var replacement := PlaneMesh.new(); replacement.size = Vector2(80,80); ground.mesh = replacement
	overlay.refresh(); check(ground.mesh == replacement and ground.material_overlay is ShaderMaterial, "terrain rebuild keeps its own mesh")
	var late := tile(surface,Vector2i.ONE); overlay.refresh()
	check(late.material_overlay is ShaderMaterial, "late resident tile inherits guides")
	var late_node := late.get_parent(); surface._tiles.erase(Vector2i.ONE); late_node.free(); overlay.refresh()
	check(plan.data() == data, "overlay never writes authoring data")
	overlay.clear(); check(ground.material_overlay == brush, "clear restores the latest brush")
	overlay.configure(surface, plan.regions, "area", PackedVector2Array(), {})
	var effect := ShaderMaterial.new(); effect.next_pass=ground.material_overlay; ground.material_overlay=effect
	overlay.refresh()
	check(ground.material_overlay.next_pass==effect and effect.next_pass==brush, "newer effect does not retain a duplicate plan pass")
	overlay.clear(); check(ground.material_overlay==effect and effect.next_pass==brush, "clear preserves newer effect without ghost guides")
	ground.material_overlay=brush
	var terrain := Terrain.new(); terrain.width=64; terrain.depth=64
	terrain.palette=PackedColorArray([Color.TRANSPARENT,Color.GREEN])
	for key in ["heights","water_levels"]:
		var values := PackedInt32Array(); values.resize(4096); values.fill(4 if key=="heights" else 0); terrain.set(key,values)
	for key in ["top_materials","base_materials","cap_depths","water_materials"]:
		var values := PackedByteArray(); values.resize(4096); values.fill(1); terrain.set(key,values)
	for z in 64:
		for x in range(16,64): terrain.water_levels[x+z*64]=8
	surface.document=terrain
	var water := MeshInstance3D.new(); water.name="Water"; water.mesh=original_mesh; water.position.y=8; ground.get_parent().add_child(water)
	overlay.configure(surface, plan.regions, "area", PackedVector2Array(), {})
	var mask_material := ground.material_overlay as ShaderMaterial
	check(mask_material.get_shader_parameter("water_cut_enabled")==true, "ground guide below transparent water is masked")
	check(water.material_overlay is ShaderMaterial and water.material_overlay.get_shader_parameter("water_cut_enabled")!=true, "water gets one surface guide")
	var mask_image: Image=(mask_material.get_shader_parameter("water_cut") as ImageTexture).get_image()
	check(mask_image.get_pixel(24,1).r>.9 and mask_image.get_pixel(1,1).r<.1, "water mask follows columns, not a broad water bounding box")
	var levels:=terrain.water_levels; levels.fill(0); terrain.water_levels=levels; surface.revision+=1
	overlay.refresh()
	var dry_image:Image=(ground.material_overlay.get_shader_parameter("water_cut") as ImageTexture).get_image()
	check(dry_image.get_pixel(24,1).r<.1, "water edits update guides without replacing the render mesh")
	overlay.clear()
	overlay.configure(surface, plan.regions, "area", PackedVector2Array(), {})
	root.remove_child(overlay); check(ground.material_overlay == brush, "leaving the scene restores receivers")
	overlay.free()
	var prop := Node3D.new(); root.add_child(prop)
	var prop_mesh := MeshInstance3D.new(); prop_mesh.name="Mesh"; prop_mesh.mesh=original_mesh; prop.add_child(prop_mesh)
	var support_overlay := Overlay.new(); root.add_child(support_overlay)
	var road := {"id":"deck","kind":"road","support_placement_id":"support","points_m":PackedVector2Array([Vector2.ZERO,Vector2.ONE])}
	support_overlay.configure(surface, [road], "deck", PackedVector2Array(), {"support":prop})
	check(prop_mesh.material_overlay is ShaderMaterial and ground.material_overlay == brush, "surface road decorates its support instead of the ground below")
	var host:=Editor.new(); root.add_child(host); host._plan_surface_overlay=support_overlay
	host.prepare_plan_surface_save()
	prop_mesh.owner=prop
	var packed:=PackedScene.new();check(packed.pack(prop)==OK,"pack temporary support")
	var fresh:=packed.instantiate()
	check(fresh.get_node("Mesh").material_overlay==null,"scene save never serializes editor guides")
	fresh.free();host._plan_surface_overlay=null;host.free()
	support_overlay.free(); check(prop_mesh.material_overlay == null, "support cleanup restores material")
	prop.free(); surface.free(); plan=null
	print("PLAN_SURFACE ", JSON.stringify({"errors":errors,"pass":errors.is_empty()}))
	quit(0 if errors.is_empty() else 1)
