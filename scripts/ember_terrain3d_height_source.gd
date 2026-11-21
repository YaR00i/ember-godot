@tool
extends RefCounted
## Native float heights/holes in an Ember projection's coordinates. Semantic
## paint/water/IDs remain in the existing document. No second editable height grid.
const Storage=preload("res://scripts/prototypes/ember_derived_data_cache.gd")
var _terrain:WeakRef
var _projection:WeakRef
var _fields:Dictionary={}
var _revisions:Dictionary={}
var revision:=0
var error:=""
var palette_ids:=PackedInt32Array()
var presentation:RefCounted
const WaterSnapshot=preload("res://scripts/prototypes/ember_water_terrain_snapshot.gd")
const GeometryCache=preload("res://scripts/prototypes/ember_terrain_geometry_cache.gd")
var input_cache_directory:=GeometryCache.ROOT
var water_input_hits:=0
var _input_disk:RefCounted
var _input_stamp:=""
var _input_checked:=false
var _input_keys:=PackedStringArray()
var _water_parts:Dictionary={}
var _water_snapshot:EmberTerrainPilotResource
var _water_target:EmberTerrainPilotResource
var _water_revision:=-1
var _water_pending:Array=[]
var _water_part:EmberTerrainPilotResource
var _water_cursor:=0
var _water_has_geometry:=false
var _water_corner_cursor:=0
var water_sampled_cells:=0
var water_max_slice_us:=0

func water_snapshot(budget_us:=2500)->EmberTerrainPilotResource:
	if not active():return null
	var projection:Node3D=_projection.get_ref()
	var target_revision:int=projection.column_revision()
	if _water_revision!=target_revision:
		_input_checked=false;_input_stamp="";_input_keys=PackedStringArray()
		_water_revision=target_revision;_water_snapshot=null;_water_part=null;_water_cursor=0
		var semantic:EmberTerrainPilotResource=projection.document
		if not semantic.is_sectioned():semantic=semantic.sectioned_copy()
		_water_target=WaterSnapshot.from_document(semantic)
		_water_pending=semantic.sections.keys()
		_water_has_geometry=false
		for part:EmberTerrainPilotResource in semantic.sections.values():
			if part.water_materials.count(0)!=part.water_materials.size():_water_has_geometry=true;break
		# Persistent semantic parts and native edit bounds identify unchanged
		# snapshots; untouched regional fields retain their history and GPU data.
		for key:Vector2i in _water_pending.duplicate():
			var cached:Dictionary=_water_parts.get(key,{})
			if cached.get("semantic")==semantic.sections[key] and not cached.get("dirty",false) and (not cached.snapshot.floor_corners.is_empty())==_water_has_geometry:
				_water_target.sections[key]=cached.snapshot;_water_pending.erase(key)
	if _water_snapshot!=null:return _water_snapshot
	if not _input_checked:
		_input_checked=true
		var terrain:Node3D=_terrain.get_ref()
		var files:=Array(DirAccess.get_files_at(terrain.data_directory)) if not terrain.data_directory.is_empty() else [];files.sort()
		var stamps:=PackedStringArray()
		var modified:=false
		for region:Resource in terrain.data.get_regions_active():
			if region.modified:modified=true;break
		if revision==0 and not modified and not input_cache_directory.is_empty():
			for name:String in files:
				if name.begins_with("terrain3d") and name.ends_with(".res"):stamps.append(name+":"+FileAccess.get_sha256(terrain.data_directory.path_join(name)))
			if not stamps.is_empty():_input_stamp=Storage.digest(["native-water-input-v1",Engine.get_version_info().hex,terrain.version,stamps,projection.global_transform,terrain.vertex_spacing,Vector2i(projection.document.width,projection.document.depth),_water_has_geometry])
		_input_disk=GeometryCache.new().disk;_input_disk.directory=input_cache_directory
	var started:=Time.get_ticks_usec()
	while not _water_pending.is_empty():
		var key:Vector2i=_water_pending[0]
		if _water_part==null:
			_water_part=WaterSnapshot.from_document(_water_target.sections[key])
			var disk_key:=Storage.digest([_input_stamp,key]) if not _input_stamp.is_empty() and revision==0 else ""
			var saved:Dictionary=_input_disk.read(disk_key) if not disk_key.is_empty() else {}
			var cells:=_water_part.width*_water_part.depth
			var corners:=(_water_part.width+1)*(_water_part.depth+1) if _water_has_geometry else 0
			if saved.get("kind")=="native-water-input-v1" and saved.get("floors") is PackedFloat32Array and saved.get("present") is PackedByteArray and saved.get("corners") is PackedFloat32Array and saved.floors.size()==cells and saved.present.size()==cells and saved.corners.size()==corners:
				_water_part.floor_values=saved.floors;_water_part.floor_present=saved.present;_water_part.floor_corners=saved.corners
				_water_parts[key]={"semantic":_water_target.sections[key],"snapshot":_water_part};_water_target.sections[key]=_water_part
				_input_keys.append(disk_key);water_input_hits+=1;_water_part=null;_water_pending.pop_front()
				if Time.get_ticks_usec()-started>=budget_us:return null
				continue
			_water_part.floor_values.resize(_water_part.width*_water_part.depth)
			_water_part.floor_present.resize(_water_part.floor_values.size());_water_cursor=0
			_water_corner_cursor=0
			if _water_has_geometry:_water_part.floor_corners.resize((_water_part.width+1)*(_water_part.depth+1))
		while _water_cursor<_water_part.floor_values.size():
			var cell:=key*EmberTerrainPilotResource.Sections.CELLS+Vector2i(_water_cursor%_water_part.width,int(float(_water_cursor)/_water_part.width))
			# Pixel centres match the water RF field. Native APIs stay on the main
			# thread; workers only see frozen packed arrays, including holes.
			var point:=projection.to_global(Vector3(cell.x+0.5,0,cell.y+0.5))
			var height:float=_terrain.get_ref().data.get_surface_height(point)
			point.y=height
			_water_part.floor_values[_water_cursor]=projection.to_local(point).y-_water_part.origin_y if is_finite(height) else WaterSnapshot.NO_FLOOR
			_water_part.floor_present[_water_cursor]=1 if is_finite(height) else 0
			_water_cursor+=1;water_sampled_cells+=1
			if _water_cursor%64==0 and Time.get_ticks_usec()-started>=budget_us:
				water_max_slice_us=maxi(water_max_slice_us,Time.get_ticks_usec()-started);return null
		while _water_corner_cursor<_water_part.floor_corners.size():
			var cell:=key*EmberTerrainPilotResource.Sections.CELLS+Vector2i(_water_corner_cursor%(_water_part.width+1),int(float(_water_corner_cursor)/(_water_part.width+1)))
			var point:=projection.to_global(Vector3(cell.x,0,cell.y))
			var height:float=_terrain.get_ref().data.get_surface_height(point);point.y=height
			_water_part.floor_corners[_water_corner_cursor]=projection.to_local(point).y if is_finite(height) else WaterSnapshot.NO_FLOOR
			_water_corner_cursor+=1
			if _water_corner_cursor%64==0 and Time.get_ticks_usec()-started>=budget_us:
				water_max_slice_us=maxi(water_max_slice_us,Time.get_ticks_usec()-started);return null
		var previous:Dictionary=_water_parts.get(key,{})
		if previous.get("semantic")==_water_target.sections[key] and previous.snapshot.floor_values==_water_part.floor_values and previous.snapshot.floor_present==_water_part.floor_present and previous.snapshot.floor_corners==_water_part.floor_corners:
			_water_part=previous.snapshot # paint-only edit keeps wave history
		_water_parts[key]={"semantic":_water_target.sections[key],"snapshot":_water_part}
		if not _input_stamp.is_empty() and revision==0:
			var disk_key:=Storage.digest([_input_stamp,key])
			_input_disk.write(disk_key,{"kind":"native-water-input-v1","floors":_water_part.floor_values,"present":_water_part.floor_present,"corners":_water_part.floor_corners},func()->bool:return false)
			_input_keys.append(disk_key)
		_water_target.sections[key]=_water_part;_water_part=null;_water_pending.pop_front()
	water_max_slice_us=maxi(water_max_slice_us,Time.get_ticks_usec()-started)
	_water_snapshot=_water_target
	_water_snapshot.prepared_inputs=_input_keys
	return _water_snapshot

func material_weights(cell:Vector2i,_cache:Dictionary={})->Dictionary:
	var projection:Node3D=_projection.get_ref()
	var ids:Vector3=_terrain.get_ref().data.get_texture_id(projection.to_global(Vector3(cell.x,0,cell.y)))
	var result:Dictionary={}
	var base:int=palette_ids[clampi(int(ids.x),0,palette_ids.size()-1)]
	var over:int=palette_ids[clampi(int(ids.y),0,palette_ids.size()-1)]
	result[base]=1.0-ids.z;result[over]=float(result.get(over,0.0))+ids.z
	return result

func scatter_inputs(bounds:Rect2i)->Dictionary:
	var projection:Node3D=_projection.get_ref()
	var heights:=PackedFloat32Array();var tops:=PackedByteArray();var solid:=PackedByteArray()
	var voxel_heights:=PackedFloat32Array()
	heights.resize(bounds.size.x*bounds.size.y);tops.resize(heights.size());solid.resize(heights.size())
	voxel_heights.resize(heights.size())
	for z in bounds.size.y:
		for x in bounds.size.x:
			var cell:=bounds.position+Vector2i(x,z)
			var hit:=floor_sample(projection.to_global(Vector3(cell.x,0,cell.y)))
			var index:=x+z*bounds.size.x
			heights[index]=float(hit.height_voxel)+1.0 if hit.get("solid",false) else 0.0
			solid[index]=1 if hit.get("solid",false) else 0
			tops[index]=int(hit.get("palette_index",0))
			var center:=floor_sample(projection.to_global(Vector3(cell.x+0.5,0,cell.y+0.5)))
			voxel_heights[index]=roundf(projection.to_local(center.position).y) if center.get("solid",false) else NAN
	return {"heights":heights,"tops":tops,"solid":solid,"voxel_heights":voxel_heights}

func attach(projection:Node3D,terrain:Node3D)->bool:
	if projection==null or projection.get("document")==null or terrain==null or not terrain.is_class("Terrain3D"):
		error="Expected a compact projection and initialized Terrain3D.";return false
	if terrain.get("data")==null or terrain.data.get_region_locations().is_empty():
		error="Terrain3D has no loaded regions.";return false
	var basis:=projection.global_basis
	if absf(basis.x.y)+absf(basis.z.y)+absf(basis.y.x)+absf(basis.y.z)>0.00001 or basis.y.y<=0:
		error="Native height source requires an upright terrain frame.";return false
	_terrain=weakref(terrain);_projection=weakref(projection)
	if projection.get("runtime_geometry_cache_directory") is String:
		input_cache_directory=projection.runtime_geometry_cache_directory if projection.runtime_geometry_cache_enabled else ""
	_fields.clear();_revisions.clear();_water_parts.clear();_water_revision=-1;error="";return true

func active()->bool:
	return _terrain!=null and _terrain.get_ref()!=null and _projection!=null and _projection.get_ref()!=null

func floor_sample(world:Vector3)->Dictionary:
	if not active():return {"solid":false}
	var projection:Node3D=_projection.get_ref()
	var local:=projection.to_local(world)
	var doc=projection.document
	var cell:=Vector2i(floori(local.x),floori(local.z))
	if not doc.has_column(cell.x,cell.y):return {"solid":false,"cell":cell}
	var height:float=_terrain.get_ref().data.get_surface_height(world)
	if not is_finite(height):return {"solid":false,"cell":cell}
	world.y=height;local=projection.to_local(world)
	var palette:int=doc.column_value("top_materials",doc.column_index(cell.x,cell.y))
	if not palette_ids.is_empty():
		var weights:=material_weights(cell)
		for slot:int in weights:
			if float(weights[slot])>=0.5:palette=slot
	return {"solid":true,"physics_ready":true,"cell":cell,"height_voxel":local.y-doc.origin_y-1.0,
		"palette_index":palette,"material_role":doc.surface_role_for_palette(palette),"position":world}

# Aligned, upright frames can copy exact native vertex samples by rectangle.
# Unsupported frames and missing regions retain the ordinary Terrain3D query.
func _aligned_field(start: Vector2i, size: Vector2i, projection: Node3D, terrain: Node3D) -> Dictionary:
	var frame := projection.global_transform
	if frame.basis != Basis.IDENTITY or frame.origin.y != 0.0 or terrain.vertex_spacing != 1.0 or terrain.material.world_background != 0:
		return {}
	var origin := Vector2(frame.origin.x,frame.origin.z)
	if origin != origin.round():return {}
	var world := Rect2i(start+Vector2i(origin),size)
	var region_size: int = terrain.region_size
	var first := Vector2i((Vector2(world.position)/region_size).floor())
	var last := Vector2i((Vector2(world.end-Vector2i.ONE)/region_size).floor())
	var height_image := Image.create_empty(size.x,size.y,false,Image.FORMAT_RF)
	var control_image := Image.create_empty(size.x,size.y,false,Image.FORMAT_RF)
	for z in range(first.y,last.y+1):
		for x in range(first.x,last.x+1):
			var region_key := Vector2i(x,z)
			var region: Resource = terrain.data.get_region(region_key)
			if region==null or region.deleted:return {}
			var region_origin := region_key*region_size
			var overlap := world.intersection(Rect2i(region_origin,Vector2i.ONE*region_size))
			var image_rect := Rect2i(overlap.position-region_origin,overlap.size)
			var destination := overlap.position-world.position
			height_image.blit_rect(region.height_map,image_rect,destination)
			control_image.blit_rect(region.control_map,image_rect,destination)
	var heights := height_image.get_data().to_float32_array()
	var bits := control_image.get_data().to_int32_array()
	var controls := PackedInt64Array()
	if not palette_ids.is_empty():controls.resize(bits.size())
	for i in bits.size():
		if bits[i]&4:heights[i]=NAN
		if not controls.is_empty():controls[i]=int(bits[i])&0xFFFFFFFF
	var result := {"start":start,"size":size,"heights":heights}
	if not controls.is_empty():result["controls"]=controls
	return result


func field(key:Vector2i)->Dictionary:
	if not active():return {}
	if _fields.has(key):return _fields[key]
	var projection:Node3D=_projection.get_ref()
	var terrain:Node3D=_terrain.get_ref()
	var start:=key*64-Vector2i(11,11);var size:=Vector2i(87,87)
	var aligned := _aligned_field(start,size,projection,terrain)
	if not aligned.is_empty():
		if _fields.size()>=16:_fields.erase(_fields.keys()[0])
		_fields[key]=aligned
		return aligned
	var heights:=PackedFloat32Array();heights.resize(size.x*size.y)
	var controls:=PackedInt64Array()
	if not palette_ids.is_empty():controls.resize(heights.size())
	for z in size.y:
		for x in size.x:
			var point:=projection.to_global(Vector3(start.x+x,0,start.y+z))
			var h:float=terrain.data.get_surface_height(point)
			if not controls.is_empty():controls[x+z*size.x]=terrain.data.get_control(point)
			point.y=h
			heights[x+z*size.x]=projection.to_local(point).y if is_finite(h) else NAN
	var result:Dictionary={"start":start,"size":size,"heights":heights}
	if not controls.is_empty():result.controls=controls
	# Bounded query snapshots: a full world is persisted in native regions, not here.
	if _fields.size()>=16:_fields.erase(_fields.keys()[0])
	_fields[key]=result;return result

func tile_revision(key:Vector2i)->int:return int(_revisions.get(key,0))

func signature(key:Vector2i)->String:
	var sampled:=field(key)
	# v3: voxel roots quantize current native cell centres; finite detailed roots
	# remain the fallback when a remote coarse anchor is a hole. Legacy keys stay intact.
	return Storage.digest(["terrain3d-float-height-v3",sampled]) if not sampled.is_empty() else "missing-native-height"

func invalidate(bounds:Rect2i)->void:
	if not active():return
	revision+=1
	for key:Vector2i in _water_parts.keys():
		var part:EmberTerrainPilotResource=_water_parts[key].snapshot
		if bounds.grow(1).intersects(Rect2i(key*EmberTerrainPilotResource.Sections.CELLS,Vector2i(part.width,part.depth))):_water_parts[key].dirty=true
	if presentation!=null:presentation.invalidate()
	# Field interpolation and foliage footprints have an eleven-column halo.
	var changed:=bounds.grow(12)
	for z in range(floori(float(changed.position.y)/64),floori(float(changed.end.y)/64)+1):
		for x in range(floori(float(changed.position.x)/64),floori(float(changed.end.x)/64)+1):
			var key:=Vector2i(x,z);_fields.erase(key);_revisions[key]=revision
	var projection:Node3D=_projection.get_ref()
	projection._query_field.clear();projection._query_point.clear();projection._navigation_grid.clear()
	projection._column_revision+=1
	projection.invalidate_native_water(bounds)
