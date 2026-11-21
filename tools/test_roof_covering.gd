extends SceneTree
const Plot = preload("res://addons/ember_import/ember_plot_construction.gd")
var errors: Array[String] = []
var maximum_triangles := 0

func check(value: bool, message: String) -> void:
	if not value: errors.append(message)

func check_gable_corners() -> void:
	for spec: Vector3 in [Vector3(6.0, 2.2, 0.8), Vector3(3.5, 1.9, 0.6)]:
		var roof := Plot.make_roof(Vector2(spec.x, 4.5), Plot.BuildingLayout.ROOF_GABLE, spec.y,
			Color.WHITE, 1.0, {}, {"wall": Color.WHITE, "timber": Color.BLACK, "trim": true, "thickness": 0.25},
			Plot.ROOF_OVERHANG, false, Vector2(spec.z, 0.55))
		var fixture := Node3D.new()
		Plot.attach(fixture, fixture, roof)
		var packed := PackedScene.new()
		var path := "user://gable-corners-fixture.tscn"
		if packed.pack(fixture) != OK or ResourceSaver.save(packed, path) != OK:
			check(false, "gable corner geometry saves")
			fixture.free()
			continue
		fixture.free()
		var reopened := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
		if reopened == null:
			check(false, "gable corner geometry reopens")
			continue
		var house := reopened.instantiate()
		for side: String in ["Front", "Rear"]:
			var timber := house.get_node("PlotRoof/Roof/Gable%sTimber" % side) as MeshInstance3D
			var tie := house.get_node("PlotRoof/Roof/Gable%sTie" % side) as MeshInstance3D
			var tie_bounds: AABB = tie.transform * tie.get_aabb()
			var faces := timber.mesh.get_faces()
			for x: float in [tie_bounds.position.x + 0.01, tie_bounds.end.x - 0.01]:
				var point := Vector2(x, tie_bounds.end.y + 0.01)
				var covered := false
				for i in range(0, faces.size(), 3):
					var triangle := PackedVector2Array()
					for j in range(3):
						triangle.append(Vector2(faces[i + j].x, faces[i + j].y))
					if Geometry2D.is_point_in_polygon(point, triangle):
						covered = true
						break
				check(covered, "gable %s leaves a gap above the tie at x=%.3f" % [side, x])
		house.free()

func _init() -> void:
	if "--gable-corners-only" in OS.get_cmdline_user_args():
		check_gable_corners()
		print("GABLE_CORNERS ", JSON.stringify({"pass": errors.is_empty(), "errors": errors}))
		quit(0 if errors.is_empty() else 1)
		return
	var split := {}
	var left := Vector3(1,1,0).normalized(); var right := Vector3(-1,1,0).normalized()
	for spec in [[0.0,2.0,left],[0.0,1.0,right],[1.0,2.0,right]]:
		split[split.size()]={"a":Vector3(0,1,spec[0]),"b":Vector3(0,1,spec[1]),"normal":spec[2],"other":spec[2],"count":1,"crease":false}
	var seams := Plot.RoofCovering.seam_edges(split)
	check(seams.size()==1 and seams[0].crease and seams[0].count==2 and is_equal_approx(seams[0].a.distance_to(seams[0].b),2.0),"dormer T-junctions form one continuous ridge instead of exposed side strips")
	var hip_start := Vector3(52.5, 60.0, 52.5)
	var hip_end := Vector3(55.25, 58.0, 55.25)
	var rounding := Vector3(0.00008, 0.00006, 0)
	var trim_paths := Plot.RoofCovering.roof_detail_paths(PackedVector3Array([
		hip_start, hip_end, Vector3(55.25, 58.0, 49.75),
		hip_end + rounding, hip_start + rounding, Vector3(49.75, 58.0, 55.25)]))
	check(trim_paths.hip.size() == 1 and trim_paths.hip[0].a.distance_to(trim_paths.hip[0].b) > 4.0,
		"inclined decorative seam welds nearly coincident edges between two roof planes")
	if "--seams-only" in OS.get_cmdline_user_args():
		print("ROOF_SEAMS ",JSON.stringify({"pass":errors.is_empty(),"errors":errors}))
		quit(0 if errors.is_empty() else 1)
		return
	check_gable_corners()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	Plot.RoofCovering.prism(surface,PackedVector2Array([Vector2(-1,-1),Vector2(-1,1),Vector2(1,1),Vector2(1,-1)]),
		Vector3.ZERO,Vector3.RIGHT,Vector3.FORWARD,Vector3.UP,0.025,0.0)
	var arrays := surface.commit().surface_get_arrays(0)
	for i in range(0,arrays[Mesh.ARRAY_VERTEX].size(),3):
		var normal: Vector3 = arrays[Mesh.ARRAY_NORMAL][i]
		var center: Vector3 = (arrays[Mesh.ARRAY_VERTEX][i]+arrays[Mesh.ARRAY_VERTEX][i+1]+arrays[Mesh.ARRAY_VERTEX][i+2])/3.0
		if absf(normal.y)<0.1: check(normal.dot(center)>0,"tile prism side faces point outwards for either polygon winding")
	for width in [3.0,5.5]:
		for shape in [Plot.BuildingLayout.ROOF_GABLE,Plot.BuildingLayout.ROOF_HIP,Plot.ROOF_MANSARD]:
			for finish in [8,9,13]:
				var roof := Plot.make_roof(Vector2(width,3.0),shape,1.75,Color("886044"),16.0,{},
					{"wall":Color.WHITE,"timber":Color("4c4035"),"trim":true,"dormer":1},Plot.ROOF_OVERHANG,true)
				var source := roof.get_node("Roof/Slopes") as MeshInstance3D
				if shape == Plot.BuildingLayout.ROOF_GABLE:
					var tie := roof.get_node("Roof/GableFrontTie") as MeshInstance3D
					var tie_bounds: AABB = tie.transform * tie.get_aabb()
					check(tie_bounds.position.x <= -0.21875*16.0 and tie_bounds.end.x >= (width+0.21875)*16.0,
						"gable tie reaches both outer corner posts")
					check(tie_bounds.position.z <= -0.21875*16.0,"gable tie covers the corner post face")
				var faces := source.mesh.get_faces()
				var bounds := source.get_aabb()
				var counts := []
				for scale_factor in [0.5,1.0,2.0]:
					var material := Plot.wall_finish(Color.WHITE,finish,16.0)
					material.uv1_scale *= scale_factor
					Plot.set_piece_finish(roof,material)
					check(source.mesh.get_faces() == faces,"base roof faces and dormer hole stay unchanged")
					var cover := roof.get_node_or_null("Roof/SlopesCovering") as MeshInstance3D
					check(cover != null,"tile finish creates a shared physical perimeter")
					if cover == null: continue
					check(Plot.finish_pick_parts(roof).has(cover) and not Plot.finish_parts(roof).has(cover),"derived rim is pickable without becoming a separate material owner")
					var tiles := roof.get_node("Roof/SlopesTiles") as MeshInstance3D
					var collider := roof.get_node("Roof/SlopesTilesShape") as CollisionShape3D
					check((collider.shape as ConcavePolygonShape3D).get_faces() == tiles.mesh.get_faces(),"visible solid tiles and physics share faces")
					check(tiles.mesh.get_faces().size()>cover.mesh.get_faces().size()*2,"solid rows cover the whole roof, not only its perimeter")
					check(tiles.visibility_range_end==cover.visibility_range_begin and tiles.custom_aabb==cover.custom_aabb,"native near/far models share the same switch distance and bounds")
					if is_equal_approx(scale_factor,1.0):
						var parameters := {"width_m":width,"depth_m":3.0,"floors":1,"roof_height_m":1.75,"roof_shape":shape,"overhang_m":Plot.ROOF_OVERHANG,"editable_finish":{"roof_finish":finish,"roof_solid_tiles":true}}
						var envelope := Plot.editable_house_envelope(parameters)
						var actual := tiles.get_aabb()
						check(envelope.position.x<=(actual.position.x/16.0-width*0.5)+0.001 and envelope.end.x>=(actual.end.x/16.0-width*0.5)-0.001,
							"house preview includes the real tile overhang")
						check(envelope.end.y>=Plot.HOUSE_PLINTH_HEIGHT+Plot.WALL_HEIGHT_M+actual.end.y/16.0-0.001,"house preview includes ridge tile height")
					check(Plot.finish_pick_parts(roof).has(tiles) and not Plot.finish_parts(roof).has(tiles),"solid tiles select the existing roof finish owner")
					check(cover.get_aabb().end.y > bounds.end.y,"ridge has a physical cap")
					check(cover.get_aabb().position.x < bounds.position.x - 0.01 or cover.get_aabb().position.z < bounds.position.z - 0.01,
						"eave tiles extend beyond their wooden support")
					var count := tiles.mesh.get_faces().size()/3
					maximum_triangles = maxi(maximum_triangles,count)
					counts.append(count)
					check(source.material_override.uv1_triplanar == false,"atlas and perimeter use the same local UV grid")
					var pixel: float = 1.0/source.material_override.uv1_scale.x/256.0
					for frame: Dictionary in Plot.RoofCovering.frames(source.mesh.get_faces(),pixel).values():
						var layout := Rect2(Plot.RoofCovering.fitted_uv(frame.points[0],frame),Vector2.ZERO)
						for p: Vector3 in frame.points: layout=layout.expand(Plot.RoofCovering.fitted_uv(p,frame))
						check(absf(layout.position.x)<0.0001 and absf(layout.end.y)<0.0001,"each complete plane starts at its own eave, including dormer cutouts")
						var pitches: Vector2 = layout.size/(64*pixel)
						check(pitches.distance_to(pitches.round())<0.001,"tile layout fits whole columns and courses on every slope")
				check(counts.size()==3 and counts[0]<counts[2],"tile edge density follows texture scale")
				if roof.has_node("Roof/Dormer/DormerRoof/Slopes"):
					check(roof.has_node("Roof/Dormer/DormerRoof/SlopesCovering"),"dormer roof uses the same perimeter builder")
				var scene := Node3D.new()
				scene.name = "RoofFixture"
				Plot.attach(scene,scene,roof)
				var packed := PackedScene.new()
				check(packed.pack(scene)==OK,"roof edge geometry packs")
				check(ResourceSaver.save(packed,"user://roof-covering-fixture.tscn")==OK,"roof edge saves")
				var reopened: Node = ResourceLoader.load("user://roof-covering-fixture.tscn","",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
				check(reopened.has_node("PlotRoof/Roof/SlopesTilesShape"),"solid roof reopens with collision")
				reopened.free()
				roof.get_meta(Plot.ROOF_META).solid_tiles = false
				Plot.set_piece_finish(roof,Plot.wall_finish(Color.WHITE,finish,16.0))
				for part in Plot.finish_parts(roof):
					var parent := part.get_parent()
					check(not parent.has_node(str(part.name)+"Tiles") and not parent.has_node(str(part.name)+"TilesShape"),"turning solid rows off removes their geometry and physics")
					var cover := parent.get_node(str(part.name)+"Covering") as MeshInstance3D
					check(cover.visibility_range_begin==0,"cheap covering remains visible at every distance")
					check(parent.get_node(str(part.name)+"CoveringShape").shape.get_faces()==cover.mesh.get_faces(),"cheap covering has matching physics")
				Plot.set_piece_finish(roof,Plot.wall_material(Color.GRAY))
				check(not roof.has_node("Roof/SlopesCovering") and not roof.has_node("Roof/SlopesTiles") and not roof.has_node("Roof/SlopesTilesShape"),"plain finish removes both derived tile models and collision")
				scene.free()
	var default_roof := Plot.make_roof(Vector2(3,3),Plot.BuildingLayout.ROOF_GABLE,1.75,Color.WHITE,16)
	Plot.set_piece_finish(default_roof,Plot.wall_finish(Color.WHITE,9,16))
	check(not default_roof.has_node("Roof/SlopesTiles") and not default_roof.get_meta(Plot.ROOF_META).get("solid_tiles",false),"new roofs use the cheap covering by default")
	default_roof.free()
	var joined := Plot.make_roof(Vector2(5.5,3),Plot.BuildingLayout.ROOF_GABLE,1.875,Color.WHITE,16,{},
		{"wall":Color.WHITE,"timber":Color.BROWN,"trim":true,"thickness":0.25,"trim_width":0.16,"chimney":true})
	for title in ["GableFrontTimber","GableRearTimber"]:
		check(joined.get_node("Roof/"+title).get_aabb().position.y>=-0.0001,"raking gable timber never protrudes below its horizontal tie")
	for part in joined.get_node("Roof").get_children():
		if not part is MeshInstance3D or not str(part.name).begins_with("Chimney"): continue
		check(not part.get_active_material(0).uv1_triplanar,"chimney masonry uses fitted face UVs")
		var data: Array = part.mesh.surface_get_arrays(0)
		for t in range(0,data[Mesh.ARRAY_VERTEX].size(),3):
			var face := Rect2(data[Mesh.ARRAY_TEX_UV][t],Vector2.ZERO)
			for corner in 3: face=face.expand(data[Mesh.ARRAY_TEX_UV][t+corner])
			check(absf(face.size.x*2-roundf(face.size.x*2))<0.001 and absf(face.size.y*3-roundf(face.size.y*3))<0.001,"each chimney face fits whole masonry cells")
	joined.free()
	check(maximum_triangles < 120000,"solid geometry stays bounded on the wider roof at double texture scale")
	print("ROOF_COVERING ",JSON.stringify({"pass":errors.is_empty(),"errors":errors,"maximum_triangles":maximum_triangles}))
	quit(0 if errors.is_empty() else 1)
