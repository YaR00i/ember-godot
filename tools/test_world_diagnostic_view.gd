extends SceneTree
const View=preload("res://scripts/ember_world_diagnostic_view.gd")
const Events=preload("res://scripts/ember_world_diagnostic_events.gd")
const LOD=preload("res://scripts/prototypes/ember_terrain_mesh_lod.gd")
const Palette=preload("res://scripts/ember_diagnostic_lod_mesh.gd")
class MapFixture extends Node3D:
	var _visual_surface_projection=null
var failures:Array=[]
func check(ok:bool,label:String)->void:
	if not ok:failures.append(label)
func _initialize()->void:run.call_deferred()
func until_applied(view:Node,visual:GeometryInstance3D)->void:
	var deadline=Time.get_ticks_msec()+15000
	while Time.get_ticks_msec()<deadline:
		await process_frame
		if view.records.has(visual.get_instance_id()) and view.records[visual.get_instance_id()].status=="native GPU colours":return
	check(false,"diagnostic preparation deadline "+str(visual.name))
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	root.size=Vector2i(640,480)
	var world=Node3D.new();root.add_child(world);current_scene=world
	var map=MapFixture.new();map.name="Map";world.add_child(map)
	var camera=Camera3D.new();world.add_child(camera);camera.position.z=12;camera.far=1000;camera.make_current()
	var sphere=SphereMesh.new();sphere.radius=2;sphere.height=4;sphere.radial_segments=64;sphere.rings=32
	var base=ArrayMesh.new();base.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,sphere.get_mesh_arrays())
	var source=LOD.object_mesh(base).mesh
	var before=source.get("_surfaces").duplicate(true)
	var material=StandardMaterial3D.new();material.albedo_color=Color.CORAL
	var mesh=MeshInstance3D.new();mesh.name="NativeLOD";mesh.mesh=source;mesh.material_override=material;world.add_child(mesh)
	var mm=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=source;mm.instance_count=2
	mm.set_instance_transform(0,Transform3D(Basis.IDENTITY,Vector3(5,0,0)))
	mm.set_instance_transform(1,Transform3D(Basis.IDENTITY,Vector3(-5,0,0)))
	var many=MultiMeshInstance3D.new();many.name="Scatter";many.multimesh=mm;world.add_child(many)
	var primitive=MeshInstance3D.new();primitive.name="Primitive";primitive.mesh=BoxMesh.new();world.add_child(primitive)
	var buffer=mm.buffer.duplicate()
	var view=View.new();view.mode=0;world.add_child(view);view.start(map,"user://ember-tests/diagnostic-session.jsonl")
	await process_frame
	await process_frame
	check(Events.active and view._environment_camera==null and not view.records[mesh.get_instance_id()].applied,"journal records normal view without renderer overrides")
	view.mode=3
	await until_applied(view,mesh);await until_applied(view,many);await until_applied(view,primitive)
	check(mesh.mesh==source and mesh.material_override==material,"owner mesh/material identity unchanged")
	check(many.multimesh==mm and mm.mesh==source and mm.buffer==buffer,"MultiMesh buffer and source unchanged")
	check(view.records[many.get_instance_id()].derived.buffer==buffer,"diagnostic MultiMesh keeps exact placement")
	check(source.get("_surfaces")==before,"source packed vertex/index/LOD data unchanged")
	var bounds=AABB(Vector3(-1,-1,-1),Vector3.ONE*2)
	Events.record(map,"ground","queued",{"local_id":"negative","generation":2,"required":true,"deadline_ms":1,"bounds":bounds})
	await create_timer(.02).timeout;view._validate_pending()
	var id=str(map.get_path())+":negative"
	check(view.errors.has(id) and view.errors[id].reason=="DEADLINE_MISSED","late required item turns red with a reason")
	Events.record(map,"ground","published",{"local_id":"negative","generation":1,"bounds":bounds})
	check(view.errors.has(id) and view.errors[id].reason=="STALE_PUBLISH","obsolete publication is detected")
	Events.record(map,"ground","published",{"local_id":"negative","generation":2,"bounds":bounds})
	check(not view.errors.has(id),"current publication clears the resolved error")
	Events.record(map,"ground","queued",{"local_id":"normal-prefetch","generation":1,"required":false,"deadline_ms":1,"bounds":bounds})
	await create_timer(.02).timeout;view._validate_pending()
	check(not view.errors.has(str(map.get_path())+":normal-prefetch"),"ordinary prefetch waiting is not falsely red")
	Events.record(map,"ground","queued",{"local_id":"fallback","generation":2})
	Events.record(map,"ground","published",{"local_id":"fallback","generation":1,"retained_fallback":true})
	check(not view.errors.has(str(map.get_path())+":fallback"),"old valid fallback is not a stale publish defect")
	var late=MeshInstance3D.new();late.name="StreamedAfterEnable";late.mesh=source;late.position=Vector3(0,4,0);world.add_child(late)
	await until_applied(view,late)
	check(view.records.has(late.get_instance_id()),"new streamed geometry joins the same observer")
	var absent=MeshInstance3D.new();absent.name="MissingFarLOD";absent.mesh=base;absent.position.z=-150;world.add_child(absent)
	var deadline=Time.get_ticks_msec()+10000
	while Time.get_ticks_msec()<deadline:
		await process_frame
		if view.records.has(absent.get_instance_id()) and view.records[absent.get_instance_id()].status=="MISSING_FAR_LOD":break
	check(view.records[absent.get_instance_id()].status=="MISSING_FAR_LOD","real dense distant mesh without index LOD gets a reason")
	view._refresh_boxes();check(view._boxes.get_surface_count()>0,"missing far LOD produces visible bounds")
	var builds=view._mesh_builds
	primitive.mesh.size=Vector3(2,3,4)
	await process_frame
	await until_applied(view,primitive)
	check(view._mesh_builds>builds,"in-place source change invalidates derived diagnostic mesh")
	world.remove_child(primitive)
	await process_frame
	check(not view._visible(primitive),"detached retained node is not inspected as visible geometry")
	primitive.free()
	var packed=PackedScene.new();map.owner=world;mesh.owner=world;many.owner=world
	check(packed.pack(world)==OK,"scene can be packed while debug is active")
	view.mode=4;view._refresh_boxes();view.mode=5
	view.mode=0
	for i in 5:await process_frame
	check(Events.active and view._environment_camera==null and not view.records[mesh.get_instance_id()].applied,"return to normal view retains journal and restores renderer")
	view.close();view.queue_free();await process_frame
	check(not Events.active,"observer hooks released")
	check(mesh.mesh==source and mesh.material_override==material and many.multimesh==mm and mm.buffer==buffer,"all owner identities/buffers retained after restore")
	var text=FileAccess.get_file_as_string("user://ember-tests/diagnostic-session.jsonl")
	check(text.contains("STALE_PUBLISH") and text.contains("DEADLINE_MISSED") and text.contains("session-end"),"state-change journal contains reasons and teardown")
	var rows:Array=[]
	for line in text.split("\n",false):
		var row:Variant=JSON.parse_string(line)
		if row is Dictionary:rows.append(row)
	var request:Dictionary={}
	var publication:Dictionary={}
	var evidence:Dictionary={}
	var sequence:=0
	for row:Dictionary in rows:
		check(int(row.sequence)==sequence+1 and row.has("elapsed_ms") and row.has("unix_ms"),"each event has session and wall-clock order")
		sequence=int(row.sequence)
		if row.get("event")=="geometry-state" and row.get("id")==str(mesh.get_path()) and row.candidate:evidence=row
		if row.get("id")!=id or row.get("event")!="owner-state" or row.generation!=2:continue
		if row.stage=="queued":request=row
		if row.stage=="published":publication=row
	check(not request.is_empty() and not publication.is_empty() and publication.age_ms>0 and publication.request_us==request.time_us,"publication retains request time and matching owner ID")
	check(is_equal_approx(float(request.get("camera_distance_m",-1)),12.0) and is_equal_approx(float(request.get("camera_nearest_m",-1)),11.0),"camera center and nearest distances measured separately")
	check(not evidence.is_empty() and evidence.get("available_index_lods",0)>0 and evidence.has("rendered_index_lod") and evidence.rendered_index_lod==null,"scene evidence distinguishes a real mesh and available indices from GPU readback")
	print("WORLD_DIAGNOSTIC_VIEW ",JSON.stringify({"pass":failures.is_empty(),"errors":failures,"log":"user://ember-tests/diagnostic-session.jsonl"}))
	world.free();quit(0 if failures.is_empty() else 1)
