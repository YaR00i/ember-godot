extends SceneTree
const Plot = preload("res://addons/ember_import/ember_plot_construction.gd")
const Generator = preload("res://addons/ember_import/ember_voxel_building_generator.gd")
var errors: Array[String] = []
var checked := 0

func check(value: bool, label: String) -> void:
	if not value: errors.append(label)

func decorate(piece: Node3D, group := Plot.FINISH_SURFACE) -> void:
	var parts := Plot.finish_parts(piece,group)
	var before := {}
	for part in parts: before[part] = part.mesh.get_faces()
	Plot.set_piece_finish(piece,Plot.wall_finish(Color("79543b"),14,16),group)
	for part in parts:
		check(part.mesh.get_faces()==before[part],"wood UVs preserve geometry and triangle count")
		check(not part.get_active_material(0).uv1_triplanar,"wood uses local metric grain coordinates")
		var first: PackedVector2Array = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
		Plot.apply_grain_uv(part)
		var again: PackedVector2Array = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
		var drift := 0.0
		for i in first.size(): drift=maxf(drift,first[i].distance_to(again[i]))
		check(drift<0.001,"reapplying wood preserves its UV layout within packed-normal precision: "+str(part.name)+" "+str(drift))
		checked+=1

func _init() -> void:
	var fixture := Node3D.new(); fixture.name="GrainFixture"
	var surface := func(p: Vector2) -> Vector3:return Vector3(p.x,0,p.y)*16
	var post := Plot.make_column(Vector3.ZERO,0,16,Color.BROWN,0.12)
	decorate(post)
	var data := Plot.finish_parts(post)[0].mesh.surface_get_arrays(0)
	for i in range(0,data[Mesh.ARRAY_VERTEX].size(),3):
		if absf(data[Mesh.ARRAY_NORMAL][i].y)>0.1:continue
		check(absf((data[Mesh.ARRAY_TEX_UV][i+1].y-data[Mesh.ARRAY_TEX_UV][i].y)-(data[Mesh.ARRAY_VERTEX][i+1].y-data[Mesh.ARRAY_VERTEX][i].y))<0.001,"post grain follows its vertical axis at metric scale")
	Plot.attach(fixture,fixture,post)
	var band := Plot.make_cornice(Vector3.ZERO,Vector3(64,0,0),44,16,0.16,Color.BROWN)
	band.set_meta(Plot.META,"grain-fixture")
	decorate(band)
	var resized := Plot.resize_trim(band,0.1,16)
	decorate(resized)
	check(absf(Plot.finish_parts(resized)[0].mesh.get_aabb().size.x-Plot.finish_parts(band)[0].mesh.get_aabb().size.x)<0.001,"textured band keeps its length when its width changes")
	resized.free(); Plot.attach(fixture,fixture,band)
	var wall := Plot.make_wall(Vector2.ZERO,Vector2(4,0),Plot.WALL_SOLID,surface,16,0,false,[])
	decorate(wall)
	var cut := Plot.shorten_solid_wall(wall,true,4,16)
	var visual := cut.get_node("Wall/Plaster") as MeshInstance3D
	check(absf(visual.get_aabb().size.x-cut.get_node("Wall/PlasterShape").shape.size.x)<0.001,"a wood-finished wall still shortens with matching physics")
	cut.free();wall.free()
	for width in [3.0,5.5]:
		var roof := Plot.make_roof(Vector2(width,3),Plot.BuildingLayout.ROOF_GABLE,1.875,Color.BROWN,16,{},
			{"wall":Color.WHITE,"timber":Color.BROWN,"trim":true,"braces":true,"dormer":1,"thickness":0.25})
		Plot.set_piece_finish(roof,Plot.wall_finish(Color.WHITE,9,16))
		var covering: Mesh = roof.get_node("Roof/SlopesCovering").mesh
		decorate(roof,Plot.FINISH_FRAME)
		check(roof.get_node("Roof/SlopesCovering").mesh==covering,"wood finish leaves the roof covering intact")
		for part in Plot.finish_parts(roof,Plot.FINISH_FRAME):
			check(Plot.finish_pick_parts(roof,Plot.FINISH_FRAME).has(part),"every visible roof timber selects the existing frame finish group")
			if not str(part.name).ends_with("Timber"):continue
			var arrays: Array = part.mesh.surface_get_arrays(0)
			var directions := {false:false,true:false}
			for i in range(0,arrays[Mesh.ARRAY_VERTEX].size(),3):
				if absf(arrays[Mesh.ARRAY_NORMAL][i].z)<0.99:continue
				var center: Vector3 = (arrays[Mesh.ARRAY_VERTEX][i]+arrays[Mesh.ARRAY_VERTEX][i+1]+arrays[Mesh.ARRAY_VERTEX][i+2])/3
				var layout: Dictionary = part.get_meta(Plot.GRAIN_META)
				var axis: Vector3 = layout.axis.normalized()
				var right: bool = center.x>float(layout.mirror_x)
				if right: axis.x=-axis.x
				directions[right]=true
				var delta: Vector3 = arrays[Mesh.ARRAY_VERTEX][i+1]-arrays[Mesh.ARRAY_VERTEX][i]
				check(absf(arrays[Mesh.ARRAY_TEX_UV][i+1].y-arrays[Mesh.ARRAY_TEX_UV][i].y-delta.dot(axis))<0.001,"both gable arms follow their own diagonal grain")
			check(directions[false] and directions[true],"both arms of the gable use the common wood material")
		Plot.set_piece_finish(roof,Plot.wall_finish(Color.WHITE,13,16))
		check(Plot.piece_finish(roof,16,Plot.FINISH_FRAME).finish==14,"changing roof tiles preserves the chosen wood")
		Plot.attach(fixture,fixture,roof)
	var parameters := Generator.normalize({"width_m":5.5,"depth_m":3,"floors":2,"corner_posts":true,
		"editable_finish":{"timber_finish":14,"roof_finish":9,"braces":true}})
	var pieces := Plot.make_editable_house(parameters,Plot.BuildingLayout.defaults(2,5.5),Transform2D.IDENTITY,surface,0,16)
	check(not pieces.is_empty(),"generator builds the same editable wood components")
	for piece in pieces:
		if piece.has_node("Column") or piece.has_node("Cornice"):
			check(Plot.piece_finish(piece,16).finish==14,"recipe supplies the shared wood finish to posts and bands")
		elif piece.has_node("Roof"):
			check(Plot.piece_finish(piece,16,Plot.FINISH_FRAME).finish==14,"recipe supplies the same finish to gable wood")
		piece.free()
	var packed := PackedScene.new()
	check(packed.pack(fixture)==OK and ResourceSaver.save(packed,"user://building-grain.tscn")==OK,"wood saves in the ordinary scene")
	var reopened: Node = ResourceLoader.load("user://building-grain.tscn","",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	check(Plot.piece_finish(reopened.get_node("PlotRoof"),16,Plot.FINISH_FRAME).finish==14,"wood material and grain layout reopen")
	reopened.free();fixture.free()
	print("BUILDING_GRAIN ",JSON.stringify({"pass":errors.is_empty(),"errors":errors,"checked_meshes":checked}))
	quit(0 if errors.is_empty() else 1)
