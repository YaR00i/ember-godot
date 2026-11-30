extends SceneTree
const Item = preload("res://addons/animation_workshop/returned_item_template.gd")

var failures: Array[String] = []
func check(v:bool,s:String):
	if not v: failures.append(s)
func run():
	var original := {"scene":"res://content/animation_workshop/sword.tscn"}
	var base=load(original.scene).instantiate()
	var target:MeshInstance3D=base.find_children("*","MeshInstance3D",true,false)[0]
	var nodepath:=String(base.get_path_to(target))
	var mat:=target.mesh.surface_get_material(0)
	base.free()
	var sample:=Node3D.new()
	var geo:=MeshInstance3D.new()
	geo.name="FitMesh0"
	var box:=BoxMesh.new()
	box.size=Vector3(0.1,1.3,.2)
	geo.mesh=box
	sample.add_child(geo)
	geo.owner=sample
	var directory := "user://animation-workshop/tests/returned-item-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(directory)
	var output := directory.path_join("return.glb")
	var library_file := directory.path_join("library.tres")
	var path:=Item.mesh_path(output)
	var document:=GLTFDocument.new()
	var state:=GLTFState.new()
	check(document.append_from_scene(sample,state)==OK and document.write_to_filesystem(state,path)==OK,"source fixture")
	sample.free()
	var identity:=[[1.,0.,0.,0.],[0.,1.,0.,0.],[0.,0.,1.,0.],[0.,0.,0.,1.]]
	var hash:="sword fixture".sha256_text()
	var meta:={"item_id":"sword","item_fit_source_hash":hash,"item_fit":{"version":1,"scale":0.84,"meshes":[{"path":nodepath,"node":"FitMesh0"}],"mesh_sha256":FileAccess.get_sha256(path),"transforms":{},"primary":identity,"stow":identity,"source_hash":hash,"socket_scale":{}}}
	var recovery:=Item.apply(original,"sword",meta,output,library_file)
	if recovery.has("error"):
		printerr(recovery)
		quit(1)
		return
	var fitted: Dictionary = recovery.item
	var missing := meta.duplicate(true)
	missing.item_fit.meshes[0].node = "MissingMesh"
	check("MissingMesh" in Item.apply(original,"sword",missing,output,library_file).get("error",""),"unknown GLB node")
	missing.item_fit.meshes[0] = {"path":"MissingPart","node":"FitMesh0"}
	check("MissingPart" in Item.apply(original,"sword",missing,output,library_file).get("error",""),"unknown template part")
	var actual=load(fitted.scene).instantiate()
	var mesh:=actual.get_node(NodePath(nodepath)) as MeshInstance3D
	check(mesh.mesh.get_aabb().size.is_equal_approx(box.size),"geometry")
	check(mesh.mesh.surface_get_material(0)!=null and mesh.mesh.surface_get_material(0).resource_name==mat.resource_name,"material")
	check(actual.get_child(0).scale.is_equal_approx(Vector3.ONE*.84),"scale")
	check(FileAccess.get_file_as_string(fitted.scene).find("[ext_resource")<0,"self-contained")
	actual.free()
	check(Item.apply(fitted,"sword",meta,output,library_file).item==fitted,"retry")
	var back:=meta.duplicate()
	back.erase("item_fit")
	check(Item.apply(fitted,"sword",back,output,library_file).item==original,"revert")
	var replaced := fitted.duplicate(true)
	replaced.scene = original.scene
	check(Item.apply(replaced,"sword",meta,output,library_file).has("error"),"manually replaced fitted scene")
	var source_file := FileAccess.open(directory.path_join("source.glb.json"),FileAccess.WRITE)
	source_file.store_string(JSON.stringify({"item_scene":original.scene,"item_scene_sha256":"old revision"}))
	source_file.close()
	check(Item.apply(original,"sword",meta,output,library_file).has("error"),"concurrent template edit")
	DirAccess.remove_absolute(directory.path_join("source.glb.json"))
	meta.item_fit.mesh_sha256="broken"
	check(Item.apply(original,"sword",meta,output,library_file).has("error"),"sha")
	DirAccess.remove_absolute(fitted.scene)
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(directory.path_join("items"))
	DirAccess.remove_absolute(directory)
	for msg in failures: push_error(msg)
	print("RETURNED_ITEM_TEMPLATE ", "PASS" if failures.is_empty() else "FAIL")
	quit(0 if failures.is_empty() else 1)
func _initialize(): run.call_deferred()

