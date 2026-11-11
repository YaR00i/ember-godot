extends SceneTree
const DebugMesh=preload("res://scripts/ember_diagnostic_lod_mesh.gd")
const LOD=preload("res://scripts/prototypes/ember_terrain_mesh_lod.gd")
var failures:Array=[]
func check(ok:bool,label:String)->void:
	if not ok:failures.append(label)
func _initialize()->void:run.call_deferred()
func sample()->Dictionary:
	for i in 12:await process_frame
	await RenderingServer.frame_post_draw
	var picture=root.get_texture().get_image()
	var pixel=picture.get_pixel(picture.get_width()/2,picture.get_height()/2)
	var best=0;var error=1000.
	for i in DebugMesh.PALETTE.size():
		var shade:Color=DebugMesh.PALETTE[i]
		var delta=Vector3(pixel.r,pixel.g,pixel.b).distance_to(Vector3(shade.r,shade.g,shade.b))
		if delta<error:error=delta;best=i
	return {"triangles":root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),"colour_level":best,"colour_error":error,"pixel":str(pixel)}
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	root.size=Vector2i(512,512);root.mesh_lod_threshold=1.
	var stage=Node3D.new();root.add_child(stage)
	var camera=Camera3D.new();stage.add_child(camera);camera.far=2000;camera.position.z=8;camera.make_current()
	var sphere=SphereMesh.new();sphere.radius=2;sphere.height=4;sphere.radial_segments=96;sphere.rings=64
	var source=ArrayMesh.new();source.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,sphere.get_mesh_arrays())
	var native=LOD.object_mesh(source).mesh
	var saved=native.get("_surfaces").duplicate(true)
	var job=DebugMesh.snapshot(native);job.run();var coloured=DebugMesh.publish(job)
	check(coloured!=null,"diagnostic mesh prepared")
	if coloured==null:print(job.error);quit(1);return
	var visual=MeshInstance3D.new();visual.mesh=native;stage.add_child(visual)
	var material=ShaderMaterial.new();material.shader=preload("res://shaders/ember_diagnostic_lod.gdshader")
	RenderingServer.instance_geometry_set_material_override(visual.get_instance(),material.get_rid())
	var observations=[]
	for distance in [8.,120.]:
		camera.position.z=distance
		RenderingServer.instance_set_base(visual.get_instance(),native.get_rid());var before=await sample()
		RenderingServer.instance_set_base(visual.get_instance(),coloured.get_rid());var after=await sample()
		check(before.triangles==after.triangles,"same native selection/triangles at "+str(distance))
		check(after.colour_error<0.08,"GPU colour matches level palette")
		observations.append(after)
	check(observations[1].colour_level>observations[0].colour_level,"colour follows actual lower geometry")
	root.mesh_lod_threshold=0.
	var full=await sample()
	check(full.colour_level==0 and full.triangles>observations[1].triangles,"LOD disabled draws full green geometry")
	check(visual.mesh==native and native.get("_surfaces")==saved,"node/source identity and buffers remain exact")
	# Vertex remapping must retain skin channels and blend-shape correspondence.
	var skinned=ArrayMesh.new();skinned.add_blend_shape("Expression")
	var arrays:Array=source.surface_get_arrays(0).duplicate(true)
	var count=arrays[Mesh.ARRAY_VERTEX].size()
	var bones=PackedInt32Array();bones.resize(count*4)
	var weights=PackedFloat32Array();weights.resize(count*4)
	for i in count:weights[i*4]=1.
	arrays[Mesh.ARRAY_BONES]=bones;arrays[Mesh.ARRAY_WEIGHTS]=weights
	var shape:Array=[];shape.resize(Mesh.ARRAY_MAX)
	shape[Mesh.ARRAY_VERTEX]=arrays[Mesh.ARRAY_VERTEX].duplicate()
	shape[Mesh.ARRAY_NORMAL]=arrays[Mesh.ARRAY_NORMAL].duplicate()
	shape[Mesh.ARRAY_TANGENT]=arrays[Mesh.ARRAY_TANGENT].duplicate()
	for i in count:shape[Mesh.ARRAY_VERTEX][i]+=Vector3(.2,0,0)
	skinned.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[shape])
	var skin_job=DebugMesh.snapshot(skinned);skin_job.run();var skin_copy=DebugMesh.publish(skin_job)
	check(skin_copy!=null and skin_copy.get_blend_shape_count()==1,"blend shape names/count retained")
	if skin_copy!=null:
		var copied=skin_copy.surface_get_arrays(0);var copied_shape=skin_copy.surface_get_blend_shape_arrays(0)[0]
		var source_indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
		var next_indices:PackedInt32Array=copied[Mesh.ARRAY_INDEX]
		for i in source_indices.size():
			var old=source_indices[i];var next=next_indices[i]
			check(copied[Mesh.ARRAY_VERTEX][next]==arrays[Mesh.ARRAY_VERTEX][old],"skin positions exact")
			check(copied_shape[Mesh.ARRAY_VERTEX][next]==shape[Mesh.ARRAY_VERTEX][old],"shape positions follow remap")
			check(is_equal_approx(copied[Mesh.ARRAY_WEIGHTS][next*4],1.) and copied[Mesh.ARRAY_BONES][next*4]==0,"skin weights/bones retained")
	RenderingServer.instance_set_base(visual.get_instance(),native.get_rid())
	RenderingServer.instance_geometry_set_material_override(visual.get_instance(),RID())
	print("DIAGNOSTIC_LOD_MESH ",JSON.stringify({"pass":failures.is_empty(),"errors":failures,"observations":observations,"full":full}))
	stage.free();quit(0 if failures.is_empty() else 1)
