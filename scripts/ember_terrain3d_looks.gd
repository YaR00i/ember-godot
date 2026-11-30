@tool
extends RefCounted
## Disposable presentations of the current native surface. Never writes author data.
const Smooth=preload("res://scripts/prototypes/ember_terrain_smooth_surface.gd")
const Bake=preload("res://scripts/prototypes/ember_terrain_look_bake.gd")
const Meshes=preload("res://scripts/prototypes/ember_terrain_pilot_mesh.gd")
const Storage=preload("res://scripts/prototypes/ember_derived_data_cache.gd")
var document:EmberTerrainPilotResource
var meshes:Dictionary={}
var fields:Dictionary={}
var tiles:Dictionary={}
var root:Node3D
var ready:=false
var busy:=false
var sphere_active:=false
var state:="Облики не подготовлены"
var _provider:WeakRef
var _owner:WeakRef
var _task:=-1
var _job:TileJob
var _generation:=0
var hits:=0
var builds:=0
class TileJob extends RefCounted:
	var source:EmberTerrainPilotResource
	var bounds:Rect2i
	var field:Dictionary
	var result:Dictionary={}
	func run()->void:
		# Sphere carriers retain the fine correspondence, not the unrelated legacy
		# renderer's automatic index LODs. Avoid baking those unused indices.
		var data:=Smooth.build_arrays(source,bounds,false,false,field,false,Callable(),1,false)
		var arrays:Array=data.arrays
		# Native detailed terrain has no skirts into the empty background.
		var top:=arrays.duplicate()
		for channel in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]:top[channel]=arrays[channel].slice(0,0)
		for i in range(0,arrays[Mesh.ARRAY_VERTEX].size(),3):
			if arrays[Mesh.ARRAY_NORMAL][i].y<=0.0:continue
			for channel in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]:
				for j in 3:top[channel].append(arrays[channel][i+j])
		var low:=top.duplicate(true)
		for i in top[Mesh.ARRAY_VERTEX].size():
			var p:Vector3=top[Mesh.ARRAY_VERTEX][i]
			var flat:=Bake.plane(field,Vector2(p.x,p.z))
			low[Mesh.ARRAY_VERTEX][i]=Vector3(p.x,flat.height,p.z)
		for i in range(0,low[Mesh.ARRAY_VERTEX].size(),3):
			var center:Vector3=(low[Mesh.ARRAY_VERTEX][i]+low[Mesh.ARRAY_VERTEX][i+1]+low[Mesh.ARRAY_VERTEX][i+2])/3.0
			var normal:Vector3=Bake.plane(field,Vector2(center.x,center.z)).normal
			for j in 3:low[Mesh.ARRAY_NORMAL][i+j]=normal
		var vox:=Meshes.Triangles.new();vox.coalesce_sides=true
		Meshes._build_top_rectangles(source,vox,bounds.position.x,bounds.position.y,bounds.end.x,bounds.end.y)
		for z in range(bounds.position.y,bounds.end.y):
			for x in range(bounds.position.x,bounds.end.x):
				var height:int=source.heights[x+z*source.width]
				if height<=0:continue
				for side in 4:
					var next:Vector2i=Vector2i(x,z)+[Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN][side]
					var other:int=source.heights[next.x+next.y*source.width] if source.has_column(next.x,next.y) else 0
					if height>other:Meshes._add_side(source,vox,x,z,height,other,side)
		result={0:_index(top),1:_index(low),2:_index(vox.arrays())}
	static func _index(arrays:Array)->Array:
		if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX].is_empty():return []
		var tool:=SurfaceTool.new();tool.create_from_arrays(arrays);tool.index();return tool.commit_to_arrays()

func attach(owner:Node,provider:RefCounted)->void:
	_owner=weakref(owner);_provider=weakref(provider)
	root=Node3D.new();root.name="DerivedNativeLooks";root.top_level=true
	owner.add_child(root,false,Node.INTERNAL_MODE_BACK);root.global_transform=owner.descriptor.source_frame;root.hide()

static func finite_field(input:Dictionary)->Dictionary:
	var result:=input.duplicate();var h:PackedFloat32Array=input.heights.duplicate();var queue:=PackedInt32Array()
	for i in h.size():
		if is_finite(h[i]):queue.append(i)
	var cursor:=0;var width:int=input.size.x
	while cursor<queue.size():
		var i:=queue[cursor];cursor+=1
		for step in [-1,1,-width,width]:
			var next:int=i+step
			if next<0 or next>=h.size() or (abs(step)==1 and int(float(next)/width)!=int(float(i)/width)) or is_finite(h[next]):continue
			h[next]=h[i];queue.append(next)
	if queue.is_empty():h.fill(0.0)
	result.heights=h;return result

func prepare()->bool:
	if busy:return false
	busy=true;ready=false;hits=0;builds=0
	var token:=_generation
	var owner:Node=_owner.get_ref();var provider:RefCounted=_provider.get_ref()
	var tree:=owner.get_tree()
	var projection:Node3D=owner.projection
	var revision:int=provider.revision
	var original:EmberTerrainPilotResource=owner.descriptor.semantic_source
	document=original.dense_window(Rect2i(0,0,original.width,original.depth))
	var absolute:=PackedInt32Array();absolute.resize(original.width*original.depth)
	var solid:=PackedByteArray();solid.resize(absolute.size())
	var tops:=document.top_materials.duplicate()
	var minimum:=original.origin_y;var maximum:=original.origin_y+1
	var began:=Time.get_ticks_usec()
	state="Облики · считываем детальную поверхность"
	for z in document.depth:
		for x in document.width:
			if token!=_generation or provider.revision!=revision:busy=false;return false
			var point:=projection.to_global(Vector3(x+0.5,0,z+0.5))
			var hit:Dictionary=provider.floor_sample(point)
			var index:=x+z*document.width
			if hit.get("solid",false):
				var height:=roundi(projection.to_local(hit.position).y)
				absolute[index]=height;solid[index]=1;tops[index]=int(hit.palette_index)
				minimum=mini(minimum,height-1);maximum=maxi(maximum,height)
			else:tops[index]=0
			if x%64==0 and Time.get_ticks_usec()-began>5000:
				await tree.process_frame;began=Time.get_ticks_usec()
		state="Облики · поверхность %d%%"%roundi(100.0*(z+1)/document.depth)
	document.origin_y=minimum;document.height_limit=maximum-minimum+1
	for i in absolute.size():absolute[i]=absolute[i]-minimum if solid[i] else 0
	document.heights=absolute;document.top_materials=tops
	document.surface_rules={};document.column_material_overrides={}
	var storage:=Storage.new();storage.directory="user://ember-native-looks-cache";storage.max_bytes=128*1024*1024
	var keys:=original.tile_keys(64)
	for key:Vector2i in keys:
		if token!=_generation or provider.revision!=revision:busy=false;return false
		var bounds:=Rect2i(key*64,Vector2i(64,64)).intersection(Rect2i(0,0,document.width,document.depth))
		var sampled:Dictionary=provider.field(key)
		var field:=finite_field(sampled);fields[key]=field
		var part:=document.dense_window(bounds.grow(1).intersection(Rect2i(0,0,document.width,document.depth)))
		var cache_key:=Storage.digest(["native-derived-looks-v1",Engine.get_version_info().hex,key,field,part.heights,part.top_materials,document.origin_y])
		var stored:Dictionary=storage.read(cache_key)
		var arrays:Dictionary=stored.get("looks",{})
		if arrays.size()!=3:
			_job=TileJob.new();_job.source=document;_job.bounds=bounds;_job.field=field
			_task=WorkerThreadPool.add_task(_job.run,false,"Native derived looks")
			while _task>=0 and not WorkerThreadPool.is_task_completed(_task):await tree.process_frame
			if _task>=0:WorkerThreadPool.wait_for_task_completion(_task);_task=-1
			if token!=_generation:busy=false;return false
			arrays=_job.result;_job=null;builds+=1
			if token!=_generation or provider.revision!=revision:busy=false;return false
			storage.write(cache_key,{"looks":arrays},func()->bool:return token!=_generation)
		else:hits+=1
		var variants:Dictionary={}
		for look in 3:
			var mesh:=ArrayMesh.new()
			if not arrays[look].is_empty():mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays[look])
			variants[look]=mesh
		meshes[key]=variants
		if not tiles.has(key):
			var tile:=Node3D.new();tile.name="NativeLook_%d_%d"%[key.x,key.y];root.add_child(tile)
			var ground:=MeshInstance3D.new();ground.name="Ground";ground.layers=1|(1<<18)|(1<<19);tile.add_child(ground)
			tiles[key]=tile
		state="Облики · меши %d/%d"%[meshes.size(),keys.size()]
		await tree.process_frame
	storage.trim()
	ready=true;busy=false;state="Облики готовы"
	return true

func apply(look:int,material:ShaderMaterial)->void:
	if not ready:return
	for key:Vector2i in tiles:
		var ground:MeshInstance3D=tiles[key].get_node("Ground")
		ground.mesh=meshes[key][maxi(0,look)];ground.material_override=material
	root.visible=look>0 or sphere_active

func invalidate()->void:
	_generation+=1;ready=false;sphere_active=false
	if is_instance_valid(root):root.hide()
	for variants:Dictionary in meshes.values():variants.erase("anomaly")

func dispose()->void:
	_generation+=1
	if _task>=0:WorkerThreadPool.wait_for_task_completion(_task);_task=-1
	if is_instance_valid(root):root.queue_free()
	meshes.clear();tiles.clear();fields.clear();document=null
