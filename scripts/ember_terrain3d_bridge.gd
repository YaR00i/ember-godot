@tool
extends Node
## One native terrain instance for a whole compact map. The native addon owns
## region persistence and edits; this adapter owns source coordinates, semantic
## material binding and handoff of floor queries/legacy collision.
const MapData=preload("res://scripts/ember_terrain3d_map_resource.gd")
const Heights=preload("res://scripts/ember_terrain3d_height_source.gd")
const Surface=preload("res://scripts/prototypes/ember_terrain_smooth_surface.gd")
const MaterialBridge=preload("res://scripts/ember_terrain3d_material_bridge.gd")
const Looks=preload("res://scripts/ember_terrain3d_looks.gd")
const SURFACE_RENDER_LAYERS:=1|(1<<18)|(1<<19)
static func surface_render_layers(node:Node3D)->int:
	return SURFACE_RENDER_LAYERS|(1<<(int(node.call("get_mouse_layer"))-1))
signal import_stage_changed(stage:String)
var terrain:Node3D
var provider:RefCounted
var projection:Node3D
var descriptor:Resource
var error:=""
var foliage: Node
var _owned_node:=false
var _camera_override:Camera3D
var _source_shader:Shader
var _source_uniforms:Array=[]
var _surface_values:Dictionary={}
var _overlay_source:ShaderMaterial
var _overlay_material:ShaderMaterial
var _overlay_uniforms:Array=[]
var _overlay_values:Dictionary={}
var material_sync_us:=0
var presentation:RefCounted
var mesh_material:ShaderMaterial
var _mesh_uniforms:Array=[]
var _mesh_values:Dictionary={}
var _looks_requested:=false
var _mesh_display:=false
var _render_look:=-99
var _render_generation:=-1
var _surface_clients:Dictionary={} # Weak transient materials; native Resources own their textures.

func bind_surface_material(material:ShaderMaterial)->void:
	if material==null or mesh_material==null:return
	_surface_clients[material.get_instance_id()]=weakref(material)
	_sync_surface_client(material,_mesh_values)

func _sync_surface_clients(changed:Dictionary)->void:
	if changed.is_empty():return
	for id:int in _surface_clients.keys():
		var material:ShaderMaterial=_surface_clients[id].get_ref()
		if material==null:_surface_clients.erase(id);continue
		_sync_surface_client(material,changed)

func _sync_surface_client(material:ShaderMaterial,changed:Dictionary)->void:
	var values:=changed
	if material.shader!=mesh_material.shader:
		material.shader=mesh_material.shader;values=_mesh_values
	for local_name:StringName in values:
		# These belong to the sphere's own geometry/light endpoint binding.
		if str(local_name).begins_with("ember_anomaly_") or local_name in [&"voxel_light_enabled",&"voxel_light_anomaly"]:continue
		var value:Variant=values[local_name]
		# ShaderMaterial's property enumeration normalizes sampler defaults and
		# drops bare GPU RIDs. These are borrowed native/bank textures, not new
		# serializable Texture Resources. Bind them through the server API.
		if value is RID:RenderingServer.material_set_param(material.get_rid(),local_name,value)
		else:material.set_shader_parameter(local_name,value)

func ensure_looks()->bool:
	if presentation!=null and presentation.ready:return true
	if presentation!=null and not presentation.busy and not _looks_requested:
		_looks_requested=true;_prepare_looks.call_deferred()
	return false

func _prepare_looks()->void:
	if not is_inside_tree():return
	if mesh_material==null:
		mesh_material=ShaderMaterial.new();mesh_material.shader=MaterialBridge.mesh_shader(projection._ground_material.shader)
		mesh_material.set_meta("native_surface_presentation",true)
		_mesh_uniforms=mesh_material.shader.get_shader_uniform_list()
	var success:bool=await presentation.prepare()
	_looks_requested=false
	if not is_inside_tree() or not success:return
	_sync_visual_materials(true)
	_render_generation=-1 # Even a hidden first detailed presentation needs its tile meshes assigned.
	projection.get_parent()._refresh_world_look()
	set_sphere_display(false)

func set_sphere_display(active:bool)->void:
	if presentation==null:return
	var look:int=projection.get_parent().world_look
	var sphere:bool=active and presentation.ready
	var display:bool=presentation.ready and (look>0 or sphere)
	if _mesh_display==display and _render_look==look and _render_generation==presentation._generation and presentation.sphere_active==sphere:return
	presentation.sphere_active=sphere;_mesh_display=display;_render_look=look;_render_generation=presentation._generation
	if presentation.ready:presentation.apply(look,mesh_material)
	terrain.material.set_shader_param("ember_native_suppressed",_mesh_display)
	_sync_surface_overlays()

func apply_world_look()->bool:
	var look:int=projection.get_parent().world_look
	if look>0 and not ensure_looks():return false
	set_sphere_display(false);return true

func _sync_visual_materials(force_mesh:=false)->void:
	if not is_instance_valid(terrain) or not is_instance_valid(projection):return
	if presentation!=null and not presentation.ready:
		if _mesh_display:set_sphere_display(false)
		if projection.get_parent().world_look>0:ensure_looks()
	var started:=Time.get_ticks_usec()
	var base:ShaderMaterial=projection._ground_material
	if base==null:return
	if _source_shader!=base.shader:
		_source_shader=base.shader
		_source_uniforms=base.shader.get_shader_uniform_list()
		_surface_values.clear()
		terrain.material.shader_override=MaterialBridge.shader_for(base.shader)
		terrain.material.set_shader_param("ember_native_suppressed",_mesh_display)
		if mesh_material!=null:
			mesh_material.shader=MaterialBridge.mesh_shader(base.shader);_mesh_uniforms=mesh_material.shader.get_shader_uniform_list();_mesh_values.clear()
	for parameter:Dictionary in _source_uniforms:
		var local_name:StringName=parameter.name;var value:Variant=base.get_shader_parameter(local_name)
		if not _surface_values.has(local_name) or _surface_values[local_name]!=value:
			terrain.material.set_shader_param(local_name,value);_surface_values[local_name]=value
	if mesh_material!=null and (force_mesh or _mesh_display):
		var changed:Dictionary={}
		for parameter:Dictionary in _mesh_uniforms:
			var local_name:StringName=parameter.name
			var value:Variant=RenderingServer.material_get_param(terrain.material.get_material_rid(),local_name)
			if str(local_name).begins_with("ember_anomaly_"):continue
			if local_name==&"smooth_surface_enabled":value=true
			if not _mesh_values.has(local_name) or _mesh_values[local_name]!=value:
				mesh_material.set_shader_parameter(local_name,value);_mesh_values[local_name]=value;changed[local_name]=value
		_sync_surface_clients(changed)
	if _overlay_material!=null and _overlay_source!=null:
		for parameter:Dictionary in _overlay_uniforms:
			var local_name:StringName=parameter.name
			var value:Variant=RenderingServer.material_get_param(terrain.material.get_material_rid(),local_name) if str(local_name).begins_with("_") else _overlay_source.get_shader_parameter(local_name)
			if local_name==&"ember_overlay_world_to_source":value=descriptor.source_frame.affine_inverse()
			if not _overlay_values.has(local_name) or _overlay_values[local_name]!=value:
				_overlay_material.set_shader_parameter(local_name,value);_overlay_values[local_name]=value
	material_sync_us=Time.get_ticks_usec()-started

func _sync_surface_overlays()->void:
	if presentation!=null:
		for key:Vector2i in presentation.tiles:
			var ground:MeshInstance3D=presentation.tiles[key].get_node("Ground")
			var overlay:Material=projection._editor_hover_overlay if projection._editor_hover_tiles.has(key) else null
			if projection._battle_grid_overlay!=null:
				var box:AABB=ground.global_transform*ground.get_aabb()
				if projection._battle_grid_bounds.intersects(Rect2(Vector2(box.position.x,box.position.z),Vector2(box.size.x,box.size.z)),true):overlay=projection._battle_grid_overlay
			ground.material_overlay=overlay
	var source:ShaderMaterial=projection._battle_grid_overlay as ShaderMaterial
	if source==null and not projection._editor_hover_tiles.is_empty():source=projection._editor_hover_overlay as ShaderMaterial
	if _mesh_display:source=null
	if source==_overlay_source:return
	RenderingServer.material_set_next_pass(terrain.material.get_material_rid(),RID())
	_overlay_source=null;_overlay_material=null;_overlay_uniforms.clear();_overlay_values.clear()
	if source==null:return
	var shader:=MaterialBridge.overlay_shader(source.shader)
	if shader==null:
		push_warning("Native terrain overlay needs the shared combat or terrain grid shader.");return
	_overlay_source=source;_overlay_material=ShaderMaterial.new();_overlay_material.shader=shader
	_overlay_material.render_priority=source.render_priority
	_overlay_uniforms=shader.get_shader_uniform_list()
	_sync_visual_materials()
	RenderingServer.material_set_next_pass(terrain.material.get_material_rid(),_overlay_material.get_rid())

func _sync_runtime_camera()->void:
	if not is_instance_valid(terrain):return
	var camera:=_camera_override if is_instance_valid(_camera_override) else get_viewport().get_camera_3d()
	if camera==null:return
	if terrain.get_camera()!=camera:terrain.set_camera(camera)
	if terrain.get_clipmap_target()==projection:terrain.set_clipmap_target(null)
	# Terrain3D 1.1 stops its physics tick if it enters without a camera.
	# set_camera() alone may leave snapping off after a late camera handoff.
	if not terrain.is_physics_processing():terrain.set_physics_process(true)

func _make_native(spacing:float,region_size:int,camera:Camera3D,directory:="")->bool:
	if not ClassDB.class_exists("Terrain3D"):
		error="Terrain3D 1.1 runtime is unavailable.";return false
	if not is_instance_valid(terrain):
		terrain=ClassDB.instantiate("Terrain3D");terrain.name="NativeTerrain"
		terrain.mesh_size=48;terrain.mesh_lods=7
	var layers:=surface_render_layers(terrain)
	if terrain.render_layers!=layers:
		terrain.render_layers=layers
		if terrain.is_inside_tree():
			# Terrain3D 1.1 Mesher.update() uses its initialization-time layer
			# mask. Old saved nodes already entered the world with another mask.
			# Reinitialize segments once, retaining the author's mesh settings.
			var size:int=terrain.mesh_size
			terrain.mesh_size=size+2 if size<256 else size-2
			terrain.mesh_size=size
	terrain.top_level=true
	terrain.vertex_spacing=spacing;terrain.region_size=region_size
	terrain.free_editor_textures=false
	terrain.save_16_bit=false
	_camera_override=camera
	if camera==null and (not Engine.is_editor_hint() or DisplayServer.get_name()=="headless") and terrain.get_clipmap_target()==null:
		terrain.set_clipmap_target(projection)
	if terrain.get_parent()==null and not directory.is_empty():terrain.data_directory=directory
	if terrain.get_parent()==null:add_child(terrain)
	terrain.global_transform=Transform3D.IDENTITY
	terrain.region_size=region_size
	terrain.collision.mode=0;terrain.material.world_background=0
	if camera!=null:terrain.set_camera(camera)
	if not Engine.is_editor_hint() and DisplayServer.get_name()!="headless":_sync_runtime_camera()
	return true

func import_map(target:Node3D,camera:Camera3D=null)->bool:
	if is_instance_valid(terrain):error="Detach the current native map before importing another.";return false
	error=""
	if target==null or target.get("document")==null:error="Expected an initialized compact projection.";return false
	projection=target
	var doc=projection.document
	var frame:=projection.global_transform
	var basis:=frame.basis
	if doc==null or doc.width<2 or doc.depth<2 or not doc.validation_errors().is_empty():
		error="Cannot import an invalid compact map.";return false
	if absf(basis.x.y)+absf(basis.z.y)+absf(basis.y.x)+absf(basis.y.z)>0.00001 or basis.y.y<=0:
		error="Terrain3D import supports upright map frames.";return false
	var spacing:=minf(basis.x.length(),basis.z.length())
	if spacing<0.25 or spacing>100.0:
		error="Map sampling scale is outside Terrain3D's supported spacing.";return false
	if not _make_native(spacing,512,camera):return false
	import_stage_changed.emit("canonical height field")
	var field_job=Surface.FieldJob.new(doc,Rect2i(0,0,doc.width,doc.depth))
	while not field_job.finished:
		field_job.step(5000);await get_tree().process_frame
	var field:Dictionary=field_job.result
	import_stage_changed.emit("semantic material weights")
	var weights:Dictionary=await MaterialBridge.weights_for(doc,self)
	if not weights.error.is_empty():error=weights.error;return false
	var weight_images:Array[Image]=[]
	for layer in weights.texture.get_layers():weight_images.append(weights.texture.get_layer_data(layer))
	var low:=Vector2.INF;var high:=-Vector2.INF
	for corner in [Vector2.ZERO,Vector2(doc.width-1,0),Vector2(0,doc.depth-1),Vector2(doc.width-1,doc.depth-1)]:
		var point:=frame*Vector3(corner.x,0,corner.y)
		low=low.min(Vector2(point.x,point.z));high=high.max(Vector2(point.x,point.z))
	var first:=Vector2i((low/(spacing*512.0)).floor())
	var last:=Vector2i((high/(spacing*512.0)).floor())
	if first.x < -16 or first.y < -16 or last.x>=16 or last.y>=16:
		error="Map lies outside the native region address range.";return false
	var inverse:=frame.affine_inverse()
	import_stage_changed.emit("native regions")
	for rz in range(first.y,last.y+1):
		for rx in range(first.x,last.x+1):
			var begin:=Vector2(rx,rz)*(spacing*512.0)
			var heights:=PackedByteArray();heights.resize(512*512*4)
			var controls:=PackedByteArray();controls.resize(heights.size())
			for i in 512*512:controls.encode_u32(i*4,4)
			var count:=0
			for z in 512:
				for x in 512:
					var world:=Vector3(begin.x+x*spacing,frame.origin.y,begin.y+z*spacing)
					var local:=inverse*world
					var cell:=Vector2i(floori(local.x+0.00001),floori(local.z+0.00001))
					if not doc.has_column(cell.x,cell.y) or doc.column_value("heights",doc.column_index(cell.x,cell.y))<=0:continue
					var height:=Surface.sample(field,Vector2(local.x,local.z))
					world=frame*Vector3(local.x,height,local.z)
					var index:=x+z*512;heights.encode_float(index*4,world.y)
					var first_id:=0;var second_id:=0;var first_weight:=0.0;var second_weight:=0.0
					for layer in weight_images.size():
						var color:=weight_images[layer].get_pixelv(cell)
						for c in 4:
							if layer*4+c>=weights.ids.size():break
							if color[c]>first_weight:
								second_id=first_id;second_weight=first_weight;first_id=layer*4+c;first_weight=color[c]
							elif color[c]>second_weight:second_id=layer*4+c;second_weight=color[c]
					var blend:=roundi(255.0*second_weight/maxf(0.00001,first_weight+second_weight))
					controls.encode_u32(index*4,(first_id<<27)|(second_id<<22)|(blend<<14));count+=1
				if z%32==0:await get_tree().process_frame
			if count==0:continue
			var images:Array[Image]=[Image.create_from_data(512,512,false,Image.FORMAT_RF,heights),Image.create_from_data(512,512,false,Image.FORMAT_RF,controls),null]
			terrain.data.import_images(images,Vector3(begin.x,0,begin.y))
	descriptor=MapData.new();descriptor.source_frame=frame;descriptor.extent=Vector2i(doc.width,doc.depth)
	descriptor.vertex_spacing=spacing;descriptor.semantic_source=doc.duplicate(true)
	descriptor.palette_ids=weights.ids
	for layer in weights.texture.get_layers():descriptor.palette_weights.append(weights.texture.get_layer_data(layer))
	return await _publish(weights)

func load_map(target:Node3D,data:Resource,camera:Camera3D=null,existing:Node3D=null)->bool:
	if is_instance_valid(terrain):error="Detach the current native map before loading another.";return false
	error=""
	if target==null or target.get("document")==null:error="Expected an initialized compact projection.";return false
	var load_begin:=Time.get_ticks_usec()
	projection=target;descriptor=data
	if data==null or data.schema_version!=1 or data.semantic_source==null or data.palette_weights.is_empty():
		error="Unsupported or incomplete native map descriptor.";return false
	if not projection.global_transform.is_equal_approx(data.source_frame):
		error="Native map coordinate frame differs from the saved descriptor.";return false
	if data.extent!=Vector2i(projection.document.width,projection.document.depth) or not projection.document.same_terrain_data(data.semantic_source):
		error="Native map's semantic snapshot differs from the target map. Reconcile source edits before loading.";return false
	terrain=existing;_owned_node=existing!=null
	if not _make_native(data.vertex_spacing,data.region_size,camera,data.data_directory):return false
	if terrain.data.get_region_locations().is_empty():terrain.data.load_directory(data.data_directory)
	var weights:=Texture2DArray.new()
	if weights.create_from_images(data.palette_weights)!=OK:error="Cannot load saved palette weights.";return false
	preload("res://scripts/ember_startup_diagnostics.gd").span("native_load_regions_validate",load_begin)
	return await _publish({"texture":weights,"ids":data.palette_ids})

func _publish(weights:Dictionary)->bool:
	import_stage_changed.emit("materials and physical handoff")
	if terrain.data.get_region_locations().is_empty():error="Native map has no regions.";return false
	# Current shared material banks remain owned by Ember. Do not serialize GPU
	# role-bank overrides; rebuild them through their existing owner after load.
	var base:ShaderMaterial=projection._ground_material
	var material_begin:=Time.get_ticks_usec()
	while not projection.Materials.prepare_terrain_features_step(base):await get_tree().process_frame
	preload("res://scripts/ember_startup_diagnostics.gd").span("native_material_features",material_begin)
	var bind_begin:=Time.get_ticks_usec()
	if not MaterialBridge.bind(terrain,base,descriptor.source_frame,descriptor.extent,weights):
		error="Cannot adapt the shared terrain material.";return false
	terrain.show_grey=false;terrain.show_checkered=false;terrain.show_colormap=false
	provider=Heights.new()
	if not provider.attach(projection,terrain):error=provider.error;return false
	provider.palette_ids=descriptor.palette_ids if descriptor.native_controls else PackedInt32Array()
	presentation=Looks.new();presentation.attach(self,provider);provider.presentation=presentation
	terrain.material.set_shader_param("ember_native_controls",descriptor.native_controls)
	if descriptor.native_controls:_bind_native_assets()
	preload("res://scripts/ember_startup_diagnostics.gd").span("native_material_bind_assets",bind_begin)
	# Whole-world shape supports all existing actors. Dynamic single-camera
	# collision is not a replacement for NPC/actor interests.
	var collision_begin:=Time.get_ticks_usec()
	terrain.collision.layer=1|(1<<19);terrain.collision.mode=3
	terrain.collision.update(Vector2i(2147483647,2147483647),true)
	preload("res://scripts/ember_startup_diagnostics.gd").span("native_collision",collision_begin)
	projection.set_height_source(provider)
	_source_shader=base.shader;_source_uniforms=base.shader.get_shader_uniform_list()
	projection.surface_overlays_changed.connect(_sync_surface_overlays)
	_sync_surface_overlays();_sync_visual_materials()
	if DisplayServer.get_name()!="headless":
		RenderingServer.frame_pre_draw.connect(_sync_visual_materials)
		if not Engine.is_editor_hint():RenderingServer.frame_pre_draw.connect(_sync_runtime_camera)
	terrain.data.maps_edited.connect(_on_maps_edited)
	terrain.show()
	if not Engine.is_editor_hint():
		foliage = preload("res://scripts/ember_terrain3d_foliage.gd").new()
		add_child(foliage)
		await foliage.load_prepared(self)
	return true

func _bind_native_assets()->void:
	for i in descriptor.palette_ids.size():
		var slot:int=descriptor.palette_ids[i]
		var asset=ClassDB.instantiate("Terrain3DTextureAsset")
		asset.id=i;asset.name=descriptor.semantic_source.material_id_for_palette(slot)
		if asset.name.is_empty():asset.name=descriptor.semantic_source.surface_role_for_palette(slot)
		var image:=Image.create_empty(32,32,false,Image.FORMAT_RGBA8)
		image.fill(descriptor.semantic_source.palette[slot])
		var pattern=MaterialBridge.Materials.load_compact_terrain_variant(descriptor.semantic_source.material_id_for_palette(slot))
		if pattern!=null:image=pattern.albedo_texture.get_image() if pattern.albedo_texture!=null else pattern.to_image()
		if image.is_compressed():image.decompress()
		image.convert(Image.FORMAT_RGBA8);image.resize(64,64,Image.INTERPOLATE_NEAREST);image.generate_mipmaps()
		asset.albedo_texture=ImageTexture.create_from_image(image)
		terrain.assets.set_texture_asset(i,asset)

func make_authoring_node(parent:Node3D,scene_owner:Node)->void:
	var node_script=load("res://scripts/ember_terrain3d_authoring_node.gd")
	terrain.reparent(parent);terrain.name="Terrain3D";terrain.set_script(node_script)
	terrain.owner=scene_owner;terrain.data_directory=descriptor.data_directory
	_owned_node=true

func save_current()->bool:
	if descriptor==null or descriptor.resource_path.is_empty():error="Save the native map descriptor first.";return false
	return save_map(descriptor.data_directory.get_base_dir())!=null

func _on_maps_edited(area:AABB)->void:
	if provider==null or not is_instance_valid(projection):return
	var low:=Vector2.INF;var high:=-Vector2.INF
	for point in [area.position,area.end,Vector3(area.position.x,area.position.y,area.end.z),Vector3(area.end.x,area.end.y,area.position.z)]:
		var local:=projection.to_local(point)
		low=low.min(Vector2(local.x,local.z));high=high.max(Vector2(local.x,local.z))
	provider.invalidate(Rect2i(Vector2i(low.floor()),Vector2i(high.ceil()-low.floor())+Vector2i.ONE))

func save_map(directory:String)->Resource:
	if descriptor==null or not is_instance_valid(terrain):return null
	if DirAccess.make_dir_recursive_absolute(directory.path_join("regions"))!=OK:error="Cannot create native region directory.";return null
	# Assign an empty destination before writing. Pointing a live Terrain3D at
	# a populated directory triggers a destructive data/collision reload.
	if terrain.data_directory.is_empty():terrain.data_directory=directory.path_join("regions")
	elif terrain.data_directory!=directory.path_join("regions"):
		error="Save As needs a separate native map copy; the active data directory was retained.";return null
	if is_instance_valid(foliage) and foliage.active:
		foliage.release("Saving authored terrain")
	terrain.data.save_directory(directory.path_join("regions"))
	descriptor.data_directory=directory.path_join("regions")
	if ResourceSaver.save(descriptor,directory.path_join("map.tres"),ResourceSaver.FLAG_CHANGE_PATH)!=OK:error="Cannot save native map descriptor.";return null
	descriptor.take_over_path(directory.path_join("map.tres"))
	return descriptor

func detach()->void:
	if is_instance_valid(foliage): foliage.release(); foliage.queue_free(); foliage = null
	if presentation!=null:presentation.dispose();presentation=null
	mesh_material=null;_mesh_values.clear();_surface_clients.clear()
	if RenderingServer.frame_pre_draw.is_connected(_sync_runtime_camera):RenderingServer.frame_pre_draw.disconnect(_sync_runtime_camera)
	_camera_override=null
	if RenderingServer.frame_pre_draw.is_connected(_sync_visual_materials):RenderingServer.frame_pre_draw.disconnect(_sync_visual_materials)
	if is_instance_valid(projection) and projection.surface_overlays_changed.is_connected(_sync_surface_overlays):projection.surface_overlays_changed.disconnect(_sync_surface_overlays)
	if is_instance_valid(terrain) and terrain.get("material")!=null:RenderingServer.material_set_next_pass(terrain.material.get_material_rid(),RID())
	_overlay_source=null;_overlay_material=null;_source_shader=null
	_overlay_values.clear();_surface_values.clear()
	if is_instance_valid(terrain) and terrain.get("data")!=null and terrain.data.maps_edited.is_connected(_on_maps_edited):terrain.data.maps_edited.disconnect(_on_maps_edited)
	if is_instance_valid(projection) and projection.height_source==provider:projection.set_height_source(null)
	if is_instance_valid(terrain) and not _owned_node:terrain.free()
	terrain=null;provider=null

func _exit_tree()->void:detach()
