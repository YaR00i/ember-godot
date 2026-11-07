extends SceneTree
const Plot = preload("res://addons/ember_import/ember_plot_construction.gd")
func _init() -> void:
	var errors := []
	var maximum_gap := 0.0
	for angle in [PI*0.5,PI/3.0,PI*2.0/3.0]:
		for width in [0.1875,0.375]:
			var body := StaticBody3D.new()
			var a: Vector2 = Vector2.RIGHT*width
			var b: Vector2 = a.rotated(angle)
			Plot.add_corner(body,Vector3.ZERO,a,b,3.0,Plot.wall_material(Color.WHITE))
			var mesh := body.get_node("Corner") as MeshInstance3D
			var hull := (body.get_node("CornerShape") as CollisionShape3D).shape as ConvexPolygonShape3D
			if hull.points.size()!=8: errors.append("wall junction uses a complete miter rather than a diagonal bevel")
			if hull.points[0]!=Vector3.ZERO or mesh.mesh.get_faces()[0]!=Vector3.ZERO: errors.append("junction retains its original endpoint for wall shortening")
			if is_equal_approx(angle,PI*0.5):
				var arrays := mesh.mesh.surface_get_arrays(0)
				for normal: Vector3 in arrays[Mesh.ARRAY_NORMAL]:
					if absf(normal.y)<0.1 and absf(normal.x)>0.01 and absf(normal.z)>0.01:
						errors.append("right-angle corner has a diagonal face that catches different light")
			for point in mesh.mesh.get_faces():
				var gap := INF
				for corner in hull.points: gap = minf(gap,point.distance_to(corner))
				maximum_gap = maxf(maximum_gap,gap)
				# Convex physics data can quantize its input; allow 0.1 mm in this fixture.
				if gap>0.0001: errors.append("visible miter and collision use the same corner positions")
			body.free()
	# Oblique walls with different depths must retain a convex, non-crossing filler.
	for ratio in [0.5,2.0]:
		var body := StaticBody3D.new()
		var a := Vector2.RIGHT*0.375
		var b := a.rotated(PI/3.0)*float(ratio)
		Plot.add_corner(body,Vector3.ZERO,a,b,3.0,Plot.wall_material(Color.WHITE))
		var points: PackedVector3Array = body.get_node("CornerShape").shape.points
		var polygon := PackedVector2Array()
		for index in points.size()/2: polygon.append(Vector2(points[index].x,points[index].z))
		var winding := 0.0
		for index in polygon.size():
			var cross := (polygon[(index+1)%polygon.size()]-polygon[index]).cross(polygon[(index+2)%polygon.size()]-polygon[(index+1)%polygon.size()])
			if absf(cross)>0.000001:
				if winding!=0 and winding*cross<0: errors.append("unequal-depth miter has a crossing cap")
				winding=cross
		if polygon[0]!=Vector2.ZERO: errors.append("unequal-depth miter keeps the wall endpoint")
		body.free()
	print("WALL_CORNER_JOIN ",JSON.stringify({"pass":errors.is_empty(),"errors":errors,"maximum_collision_vertex_gap":maximum_gap}))
	quit(0 if errors.is_empty() else 1)
