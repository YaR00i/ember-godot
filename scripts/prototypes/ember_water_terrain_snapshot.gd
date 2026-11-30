@tool
extends "res://scripts/prototypes/ember_terrain_pilot_resource.gd"
## Transient immutable input to the existing water worker. Never saved as map
## data: native regions own ground, the semantic document owns water intent.
const NO_FLOOR := -1048576.0 # finite abyss for RF depth; never a dry bank
var floor_values := PackedFloat32Array()
var floor_present := PackedByteArray()
var floor_corners := PackedFloat32Array() # native vertices, only when water exists
var prepared_inputs:=PackedStringArray() # existing geometry-store keys for bundles

class PreparationFrame extends Node3D:
	var document:EmberTerrainPilotResource
	func column_revision()->int:return 0

## Saved-scene preparation uses the same native sampler, without entering the
## author scene, running gameplay or publishing geometry. No native data writes.
static func load_native(document:EmberTerrainPilotResource,descriptor:Resource,tree:SceneTree,cache_directory:="user://ember-terrain-geometry-cache")->EmberTerrainPilotResource:
	if descriptor==null:return document
	if descriptor.schema_version!=1 or descriptor.semantic_source==null or descriptor.extent!=Vector2i(document.width,document.depth) or not document.same_terrain_data(descriptor.semantic_source):
		push_error("Native water input: saved semantic/native map contract differs.");return null
	var frame:=PreparationFrame.new();frame.document=document
	tree.root.add_child(frame);frame.global_transform=descriptor.source_frame
	var terrain:Node3D=ClassDB.instantiate("Terrain3D")
	terrain.vertex_spacing=descriptor.vertex_spacing;terrain.region_size=descriptor.region_size
	terrain.visible=false;terrain.free_editor_textures=false
	terrain.data_directory=descriptor.data_directory;terrain.set_clipmap_target(frame)
	tree.root.add_child(terrain)
	terrain.collision.mode=0;terrain.material.world_background=0
	var provider=load("res://scripts/ember_terrain3d_height_source.gd").new()
	provider.input_cache_directory=cache_directory
	var result:EmberTerrainPilotResource = null
	if provider.attach(frame,terrain):
		var deadline:=Time.get_ticks_msec()+600000
		while result==null and Time.get_ticks_msec()<deadline:
			result=provider.water_snapshot(5000)
			if result==null:await tree.process_frame
	else:push_error("Native water input: "+provider.error)
	terrain.free();frame.free()
	return result

static func from_document(document: EmberTerrainPilotResource) -> EmberTerrainPilotResource:
	var result = load("res://scripts/prototypes/ember_water_terrain_snapshot.gd").new()
	for property in document.get_property_list():
		if property.usage & PROPERTY_USAGE_STORAGE and property.name not in ["script", "resource_path"]:
			result.set(property.name, document.get(property.name))
	result.sections = document.sections.duplicate()
	return result

func working_copy() -> EmberTerrainPilotResource:
	var result := super.working_copy()
	result.floor_values = floor_values.duplicate()
	result.floor_present = floor_present.duplicate()
	result.floor_corners = floor_corners.duplicate()
	result.prepared_inputs=prepared_inputs.duplicate()
	return result

# Copy row spans with PackedArray code; no per-cell Resource/dictionary lookups.
static func _window_channel(bounds:Rect2i,spans:Array,channel:String,absent:float)->Variant:
	var values:Variant=(PackedByteArray() as Variant) if channel=="floor_present" else PackedFloat32Array()
	for z in range(bounds.position.y,bounds.end.y):
		var cursor:=bounds.position.x
		for span:Dictionary in spans:
			var overlap:Rect2i=span.overlap
			if z<overlap.position.y or z>=overlap.end.y or overlap.end.x<=cursor:continue
			var begin:=maxi(cursor,overlap.position.x)
			if begin>cursor:
				var gap:Variant=(PackedByteArray() as Variant) if channel=="floor_present" else PackedFloat32Array()
				gap.resize(begin-cursor);gap.fill(absent);values.append_array(gap)
			var first:int=begin-span.start.x+(z-span.start.y)*span.stride
			var data:Variant=span.part.get(channel)
			values.append_array(data.slice(first,first+overlap.end.x-begin));cursor=overlap.end.x
		if cursor<bounds.end.x:
			var gap:Variant=(PackedByteArray() as Variant) if channel=="floor_present" else PackedFloat32Array()
			gap.resize(bounds.end.x-cursor);gap.fill(absent);values.append_array(gap)
	return values

func corner_field(bounds:Rect2i)->Dictionary:
	var spans:Array=[]
	for key:Vector2i in Sections.overlapping_sections(self,bounds.grow(1)):
		var part:EmberTerrainPilotResource=sections[key]
		if part.floor_corners.is_empty():continue
		var start:=key*Sections.CELLS
		var overlap:=bounds.intersection(Rect2i(start,Vector2i(part.width+1,part.depth+1)))
		if overlap.has_area():spans.append({"part":part,"start":start,"overlap":overlap,"stride":part.width+1})
	spans.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return a.overlap.position.x<b.overlap.position.x)
	return {"start":bounds.position,"size":bounds.size,"heights":_window_channel(bounds,spans,"floor_corners",NO_FLOOR)}

func water_floor_values() -> Variant:
	return floor_values

func water_floor_value(index: int) -> float:
	if not water_floor_present(index): return NO_FLOOR
	if not is_sectioned(): return floor_values[index]
	var cell := Vector2i(index % width, int(float(index) / width))
	var part: EmberTerrainPilotResource = sections[Vector2i(Vector2(cell) / float(Sections.CELLS))]
	return part.water_floor_value(cell.x % Sections.CELLS + (cell.y % Sections.CELLS) * part.width)

func water_floor_present(index: int) -> bool:
	if not super.water_floor_present(index): return false
	if not is_sectioned(): return floor_present[index] != 0
	var cell := Vector2i(index % width, int(float(index) / width))
	var part: EmberTerrainPilotResource = sections[Vector2i(Vector2(cell) / float(Sections.CELLS))]
	return part.water_floor_present(cell.x % Sections.CELLS + (cell.y % Sections.CELLS) * part.width)

func dense_window(bounds: Rect2i) -> EmberTerrainPilotResource:
	var result := super.dense_window(bounds)
	var spans:Array=[]
	for key:Vector2i in Sections.overlapping_sections(self,bounds):
		var part:EmberTerrainPilotResource=sections[key] if is_sectioned() else self
		var start:=key*Sections.CELLS if is_sectioned() else Vector2i.ZERO
		var overlap:=bounds.intersection(Rect2i(start,Vector2i(part.width,part.depth)))
		if overlap.has_area():spans.append({"part":part,"start":start,"overlap":overlap,"stride":part.width})
	spans.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return a.overlap.position.x<b.overlap.position.x)
	result.floor_values=_window_channel(bounds,spans,"floor_values",NO_FLOOR)
	result.floor_present=_window_channel(bounds,spans,"floor_present",0)
	return result
