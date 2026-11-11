extends SceneTree
const Plot=preload("res://addons/ember_import/ember_plot_construction.gd")
var errors: Array[String]=[]
var combinations:=0
func check(value: bool,label: String) -> void:
	if not value:errors.append(label)
func _init() -> void:
	for scale: float in [1.0,16.0]:
		for depth: float in [0.25,0.375,0.8]:
			for width: float in [0.75,1.25,2.0]:
				for shape: int in [0,Plot.TOP_ARCH,Plot.TOP_TRIANGLE]:
					for casing: bool in [false,true]:
						for mode: int in [1,2]:
							for gap: float in [Plot.SHUTTER_CLEARANCE,0.15]:
								var options: Dictionary={"width":width,"height":1.25,"bottom":0.875,"top_shape":shape,"grid":4,
									"shutters":mode,"shutter_gap":gap,"casing":casing,"sill":true,
									"glass_tint":Color("a8c7d0"),"glass_opacity":0.65,"glass_roughness":0.2}
								var wall:=Plot.make_wall(Vector2.ZERO,Vector2(5,0),Plot.WALL_WINDOW,
									func(p: Vector2) -> Vector3:return Vector3(p.x,0,p.y)*scale,scale,0,false,[],options,Color.WHITE,0,depth)
								check(wall!=null,"supported window combination builds")
								if wall==null:continue
								var body:=wall.get_node("Wall")
								var front:=depth*0.5+(Plot.CASING_HALF_DEPTH*2-Plot.CASING_INSET if casing else 0.0)
								for part in Plot.finish_parts(wall,Plot.FINISH_SHUTTERS):
									var bounds: AABB=part.transform*part.get_aabb()
									check(bounds.position.z/scale >= front+gap-0.0002,"mounted leaf and brace clear the frame outer surface")
									var arrays: Array = part.mesh.surface_get_arrays(0)
									var low := INF; var high := -INF
									for i in arrays[Mesh.ARRAY_VERTEX].size():
										if arrays[Mesh.ARRAY_NORMAL][i].z>0.9:
											low=minf(low,arrays[Mesh.ARRAY_TEX_UV][i].x);high=maxf(high,arrays[Mesh.ARRAY_TEX_UV][i].x)
									var boards: float=(high-low)*part.get_active_material(0).uv1_scale.x*6
									check(absf(boards-roundf(boards))<0.001,"painted panels fit whole boards across their width")
								check(body.has_node("WindowHinges"),"shutters include their physical mounting hardware")
								var hardware:=body.get_node("WindowHinges") as MeshInstance3D
								var iron:=hardware.get_active_material(0) as StandardMaterial3D
								check(iron!=null and iron.metallic>0.5,"hardware keeps its own metal material")
								check(hardware.mesh.get_faces().size()/3<=400,"four hinges stay one bounded draw mesh per window")
								for side in 2:
									var leaf := body.get_node("ShutterLeft" if side==0 else "ShutterRight") as MeshInstance3D
									var opening := Rect2(2.5-width*0.5,0.875,width,1.25)
									var pivot := Plot.shutter_pivot(opening,depth*0.5,casing,gap,side)
									var axis := leaf.transform*(Vector3(pivot.x,1.0,0.025)*scale)
									check(axis.distance_to(Vector3(pivot.x,1.0,pivot.z)*scale)<0.001,"open and closed leaves share the hinge axis")

								check(Plot.piece_finish(wall,scale,Plot.FINISH_FRAME).finish==14,"manual windows use shared wood")
								check(Plot.piece_finish(wall,scale,Plot.FINISH_SHUTTERS).finish==15,"manual shutters use shared painted boards")
								var pane:=body.get_node("WindowPane") as MeshInstance3D
								var glass:=pane.get_active_material(0) as StandardMaterial3D
								check(glass.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA and is_equal_approx(glass.albedo_color.a,0.65) and is_equal_approx(glass.roughness,0.2),"window glass uses the lightweight shared role values and author settings")
								check(absf(pane.position.z)+pane.get_aabb().size.z*0.5 < depth*0.5*scale,"glass stays inset in the wall")
								wall.free();combinations+=1
	var options:=Plot.opening_defaults(Plot.WALL_WINDOW).merged({"shutter_gap":NAN})
	check(not Plot.opening_fits(options),"invalid shutter gap is rejected")
	options=Plot.opening_defaults(Plot.WALL_WINDOW).merged({"glass_roughness":INF})
	check(not Plot.opening_fits(options),"invalid glass parameters are rejected")
	var settings:=Plot.opening_defaults(Plot.WALL_WINDOW).merged({"top_shape":Plot.TOP_ARCH,"casing":true,"shutters":1,"shutter_gap":0.1,"glass_opacity":0.7})
	var scene:=Node3D.new();scene.name="WindowFixture"
	var window:=Plot.make_wall(Vector2.ZERO,Vector2(3,0),Plot.WALL_WINDOW,func(p: Vector2):return Vector3(p.x,0,p.y),1,0,false,[],settings)
	Plot.attach(scene,scene,window)
	var packed:=PackedScene.new()
	check(packed.pack(scene)==OK and ResourceSaver.save(packed,"user://window-finish.tscn")==OK,"window settings and materials save")
	var restored: Node=ResourceLoader.load("user://window-finish.tscn","",ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var reopened:=restored.get_node("PlotWall")
	check(is_equal_approx(float(reopened.get_meta(Plot.OPENING_META).shutter_gap),0.1),"manual gap reopens")
	check(is_equal_approx(reopened.get_node("Wall/WindowPane").get_active_material(0).albedo_color.a,0.7),"glass material reopens")
	check(reopened.get_node("Wall/CrownFrame").has_meta(Plot.GRAIN_META),"curved frame grain input reopens")
	var crown:=reopened.get_node("Wall/CrownFrame") as MeshInstance3D
	var path: PackedVector2Array=crown.get_meta(Plot.GRAIN_META).path
	var length:=0.0
	for i in path.size()-1:length+=path[i].distance_to(path[i+1])
	var data: Array=crown.mesh.surface_get_arrays(0)
	var high:=0.0
	for uv: Vector2 in data[Mesh.ARRAY_TEX_UV]:high=maxf(high,uv.y)
	check(absf(high-length)<0.001,"wood grain follows the full arched frame contour")
	check(not Plot.opening_position_fits({"width":2.0,"center":1.5,"shutters":1,"casing":true},3.0),"fit validation includes the unfolded leaves")
	check(Plot.opening_position_fits({"width":1.125,"center":1.25,"shutters":1,"casing":true},2.75),"existing quarter window fits with its real leaf widths and center gap")
	var optical_options:=settings.merged({"center":1.5,"glass_optics":true,"glass_opacity":0.08,"glass_roughness":0.27,"flower_box":true},true)
	var optical:=Plot.make_wall(Vector2.ZERO,Vector2(3,0),Plot.WALL_WINDOW,func(p: Vector2):return Vector3(p.x,0,p.y),1,0,false,[],optical_options)
	optical.set_meta(Plot.META,"window-fixture");optical.set_meta(Plot.LEVEL_META,0)
	var glass:=optical.get_node("Wall/WindowPane") as MeshInstance3D
	var material:=glass.get_active_material(0) as ShaderMaterial
	check(material!=null and material.shader.resource_path=="res://shaders/ember_voxel_refractive.gdshader","optical variation reuses the existing crystal shader")
	check(material.get_meta("optics_parameters").finish=="crystal_rough" and material.get_meta("optics_role")=="glass","optical variation reuses the accepted profile and glass role")
	check(bool(glass.mesh.surface_get_format(0)&Mesh.ARRAY_FORMAT_CUSTOM0),"optical pane has the common semantic material stream")
	check(Plot.finish_parts(optical,Plot.FINISH_PLANTER).size()==5,"flower box wood is a separate existing finish group")
	var soil:=optical.get_node("Wall/WindowFlowerBox/Soil") as MeshInstance3D
	var soil_material:=soil.get_active_material(0)
	Plot.set_piece_finish(optical,Plot.wall_finish(Color.WHITE,12,1),Plot.FINISH_PLANTER)
	check(soil.get_active_material(0)==soil_material,"finishing planter wood preserves soil and plants")
	var light_options:=optical_options.merged({"glass_optics":false},true)
	var light:=Plot.remake_opening_wall(optical,light_options,Color.WHITE,0,1)
	check(light.get_node("Wall/WindowPane").get_active_material(0) is StandardMaterial3D,"switching back removes the expensive optical material")
	check(Plot.piece_finish(light,1,Plot.FINISH_PLANTER).finish==12,"rebuilding the window preserves custom planter wood")
	light.free();optical.free()
	var scaled:=Plot.make_wall(Vector2.ZERO,Vector2(3,0),Plot.WALL_WINDOW,func(p: Vector2):return Vector3(p.x,0,p.y)*16,16,0,false,[],optical_options)
	var scaled_pane:=scaled.get_node("Wall/WindowPane") as MeshInstance3D
	var optical_bounds:=scaled_pane.transform*scaled_pane.get_aabb()
	Plot.apply_glass_uv(scaled_pane,Rect2(0.875,0.875,1.25,1.25),16,{"glass_optics":false})
	var light_bounds:=scaled_pane.transform*scaled_pane.get_aabb()
	check(optical_bounds.position.distance_to(light_bounds.position)<0.001 and optical_bounds.size.distance_to(light_bounds.size)<0.001,"optical unit adapter preserves glass geometry at the main map scale")
	scaled.free()
	var recipe:=load("res://content/editor/voxel_generators/vox_quarter_house_2.tres")
	var parameters: Dictionary=recipe.parameters.duplicate(true)
	parameters.editable_finish.window_shutters=1
	parameters.editable_finish.window_boxes=true
	parameters.editable_finish.planter_finish=12
	var layout:=Plot.BuildingLayout.defaults(parameters.floors,parameters.width_m)
	var generated:=Plot.make_editable_house(parameters,layout,Transform2D.IDENTITY,func(p: Vector2):return Vector3(p.x,0,p.y)*16,0,16)
	var mounted:=0;var planters:=0
	check(not generated.is_empty(),"recipe builds through the shared construction path")
	for piece in generated:
		if Plot.placed_opening_kind(piece)==Plot.WALL_WINDOW:
			var opening:=Plot.placed_opening_options(piece,16)
			if opening.get("shutters",0)==1:
				mounted+=1
				check(Plot.opening_position_fits(opening,Plot.wall_end(piece)/16),"generated open shutters fit the same authoring bounds")
				check(piece.has_node("Wall/WindowHinges"),"recipe uses the same mounted shutters")
			if not Plot.finish_parts(piece,Plot.FINISH_PLANTER).is_empty():
				planters+=1
				check(Plot.piece_finish(piece,16,Plot.FINISH_PLANTER).finish==12,"recipe applies the independent planter finish")
		piece.free()
	check(mounted>0 and planters>0,"recipe exercises mounted shutters and planter materials")
	restored.free();scene.free()
	print("WINDOW_FINISH ",JSON.stringify({"pass":errors.is_empty(),"errors":errors,"combinations":combinations}))
	quit(0 if errors.is_empty() else 1)
