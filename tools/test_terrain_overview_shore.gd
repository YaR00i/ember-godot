extends SceneTree
const Source = preload("res://scripts/prototypes/ember_terrain_pilot_resource.gd")
const Builder = preload("res://scripts/prototypes/ember_terrain_pilot_mesh.gd")
const Smooth = preload("res://scripts/prototypes/ember_terrain_smooth_surface.gd")
const Water = preload("res://scripts/prototypes/ember_terrain_smooth_water.gd")

func covers(points: PackedVector3Array, p: Vector2) -> bool:
	for index in range(0, points.size(), 3):
		var a := Vector2(points[index].x,points[index].z)
		var b := Vector2(points[index+1].x,points[index+1].z)
		var c := Vector2(points[index+2].x,points[index+2].z)
		var x := (b-a).cross(p-a)
		var y := (c-b).cross(p-b)
		var z := (a-c).cross(p-c)
		if minf(x,minf(y,z))>0.00001 or maxf(x,maxf(y,z)) < -0.00001:return true
	return false

func _source(all_wet: bool) -> Source:
	var source:=Source.new()
	source.width = 64
	source.depth = 64
	source.height_limit = 32
	source.palette=PackedColorArray([Color.TRANSPARENT,Color.BROWN,Color.SKY_BLUE])
	for channel in source.Sections.CHANNELS:
		var data=PackedInt32Array() if channel in ["heights","water_levels"] else PackedByteArray()
		data.resize(64*64)
		for z in 64:
			for x in 64:
				var wet := all_wet or (x>12 and x<52 and z>12 and z<x*0.5+24)
				var value:=0
				match channel:
					"heights":value=8 if wet else 16
					"water_levels":value=12 if wet else 0
					"water_materials":value=2 if wet else 0
					"top_materials","base_materials":value=1
				data[x+z*64]=value
		source.set(channel,data)
	return source

func _compare(source: Source, dense: Source, bounds: Rect2i) -> Dictionary:
	var overview:=Builder.OverviewJob.new(source,bounds)
	overview.run(func():return false)
	var coarse:PackedVector3Array=overview.result.water_arrays[Mesh.ARRAY_VERTEX]
	var fine:=Builder.Triangles.new()
	Water.append(dense,bounds,Smooth.field(dense,bounds),fine)
	var missing:=0
	var overshoot:=0
	for z in range(bounds.position.y,bounds.end.y,2):
		for x in range(bounds.position.x,bounds.end.x,2):
			var p:=Vector2(x+0.31,z+0.67)
			var expected:=covers(fine.vertices,p)
			var actual:=covers(coarse,p)
			if expected and not actual:missing+=1
			if actual and not expected:overshoot+=1
	var offset:=absf(coarse[0].y-fine.vertices[0].y) if not coarse.is_empty() else INF
	return {"pass": missing==0 and overshoot==0 and offset<0.00001,
		"missing_wet_samples": missing, "spill_samples": overshoot, "height_step": offset,
		"coarse_triangles": coarse.size()/3, "fine_triangles": fine.vertices.size()/3}

func _initialize() -> void:
	var source := _source(false)
	var dense := _compare(source, source, Rect2i(0,0,64,64))
	var sectioned := _compare(source.sectioned_copy(), source, Rect2i(16,16,32,32))
	var open_source := _source(true)
	var open_water := _compare(open_source.sectioned_copy(), open_source, Rect2i(16,16,32,32))
	var ok: bool = dense.pass and sectioned.pass and open_water.pass and open_water.coarse_triangles == 8
	print("SHORE_OVERVIEW ",JSON.stringify({"pass":ok,"dense":dense,"sectioned_window":sectioned,"open_water":open_water}))
	quit(0 if ok else 1)
