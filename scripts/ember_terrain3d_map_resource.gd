@tool
extends Resource
## Saved native height owner plus the coordinate/semantic contract for Ember.
## Legacy height arrays are an import snapshot, not a second editable native grid.
@export var schema_version:=1
@export_dir var data_directory:=""
@export var source_frame:=Transform3D.IDENTITY
@export var extent:=Vector2i.ZERO
@export var vertex_spacing:=1.0
@export var region_size:=512
@export var semantic_source:EmberTerrainPilotResource
@export var palette_ids:=PackedInt32Array()
@export var palette_weights:Array[Image]=[]
## Native control maps, rather than an independent paint field, own new edits.
@export var native_controls:=false

func region_stamp()->String:
	var files:=Array(DirAccess.get_files_at(data_directory));files.sort()
	var hashes:=PackedStringArray()
	for name:String in files:
		if name.begins_with("terrain3d") and name.ends_with(".res"):
			hashes.append(name+":"+FileAccess.get_sha256(data_directory.path_join(name)))
	return "\n".join(hashes).sha256_text()
