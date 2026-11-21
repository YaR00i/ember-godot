extends SceneTree
const Provider = preload("res://scripts/ember_terrain3d_height_source.gd")
const InputFrame = preload("res://scripts/prototypes/ember_water_terrain_snapshot.gd").PreparationFrame
const Terrain = preload("res://scripts/prototypes/ember_terrain_pilot_resource.gd")
const Storage = preload("res://scripts/prototypes/ember_derived_data_cache.gd")
var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var frame := InputFrame.new()
	frame.document = Terrain.new()
	root.add_child(frame)
	var native:Node3D = ClassDB.instantiate("Terrain3D")
	native.region_size = 256
	native.vertex_spacing = 1.0
	native.set_clipmap_target(frame)
	root.add_child(native)
	native.collision.mode = 0
	native.material.world_background = 0
	for rx in 2:
		var height := Image.create_empty(256,256,false,Image.FORMAT_RF)
		var control := Image.create_empty(256,256,false,Image.FORMAT_RF)
		var bytes := PackedByteArray()
		bytes.resize(256*256*4)
		for z in 256:
			for x in 256:
				height.set_pixel(x,z,Color(10.0+float(x+rx*256)*0.125-float(z)*0.25,0,0))
				var flag := 0x80420000 if x%19!=0 else 0x80420004
				bytes.encode_u32((x+z*256)*4,flag)
		control.set_data(256,256,false,Image.FORMAT_RF,bytes)
		var maps: Array[Image] = [height,control,null]
		native.data.import_images(maps,Vector3(rx*256,0,0))
	var source := Provider.new()
	source.palette_ids=PackedInt32Array([1,2])
	if not source.attach(frame,native):
		printerr(source.error);quit(2);return
	for key in [Vector2i(2,2),Vector2i(4,2)]:
		var actual:Dictionary = source.field(key)
		var expected := {"start":actual.start,"size":actual.size,"heights":PackedFloat32Array(),"controls":PackedInt64Array()}
		for z in actual.size.y:
			for x in actual.size.x:
				var v:Vector2i=actual.start+Vector2i(x,z)
				var point:=Vector3(v.x,0,v.y)
				var sampled:float=native.data.get_surface_height(point)
				expected.heights.append(sampled if is_finite(sampled) else NAN)
				expected.controls.append(native.data.get_control(point))
		if Storage.digest(actual) != Storage.digest(expected):
			errors.append("cache key parity at "+str(key))
	if not source._aligned_field(Vector2i(-1,-1),Vector2i(87,87),frame,native).is_empty():
		errors.append("missing region falls back to native query")
	native.free()
	frame.free()
	print("NATIVE_GRASS_FIELD ",JSON.stringify({"pass":errors.is_empty(),"errors":errors}))
	quit(0 if errors.is_empty() else 1)
