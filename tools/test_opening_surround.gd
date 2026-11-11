extends SceneTree

const Plot = preload("res://addons/ember_import/ember_plot_construction.gd")
var errors: Array[String] = []

func check(value: bool, message: String) -> void:
	if not value: errors.append(message)

func visible_part(body: Node3D, point: Vector3, direction := Vector3.FORWARD) -> String:
	var nearest := INF
	var title := ""
	for part in body.get_children():
		if not part is MeshInstance3D: continue
		var faces: PackedVector3Array = part.mesh.get_faces()
		for index in range(0, faces.size(), 3):
			var hit = Geometry3D.ray_intersects_triangle(point, direction,
				part.transform * faces[index], part.transform * faces[index + 1], part.transform * faces[index + 2])
			if hit != null and point.distance_squared_to(hit) < nearest:
				nearest = point.distance_squared_to(hit)
				title = str(part.name)
	return title

func _init() -> void:
	for shape in 3:
		for depth in [0.375, 0.75]:
			for shutters in [0, 1]:
				var options := Plot.opening_defaults(Plot.WALL_WINDOW)
				options.merge({"width": 1.125, "height": 1.0, "top_shape": shape,
					"casing": true, "sill": true, "flower_box": true, "shutters": shutters}, true)
				var wall := Plot.make_wall(Vector2.ZERO, Vector2(3.0, 0), Plot.WALL_WINDOW,
					func(p: Vector2): return Vector3(p.x, 0, p.y), 1.0, 0.0, false, [], options, Color.WHITE, 0, depth)
				var body := wall.get_node("Wall") as Node3D
				var left := 1.5 - float(options.width) * 0.5
				var right := 1.5 + float(options.width) * 0.5
				var bottom := float(options.bottom)
				var mid := bottom + 0.3
				for x in [left + 0.00075, right - 0.00075]:
					var part := visible_part(body, Vector3(x, mid, 2.0))
					check(part.begins_with("Frame") or part.begins_with("Casing"),
						"wooden side seam, shape=%d depth=%s shutters=%d: %s" % [shape, depth, shutters, part])
				var below := visible_part(body, Vector3(1.5, bottom - 0.025, 2.0))
				check(below == "CasingSill", "flower box retains a wooden lower surround: " + below)
				var top := bottom + float(options.height)
				var cap := PackedVector2Array([Vector2(left, top), Vector2(right, top)])
				if shape != 0:
					var rise := minf(float(options.width) * 0.5, float(options.height) * 0.45)
					cap = Plot.opening_cap(1.5, top - rise, float(options.width) * 0.5, rise, shape)
				for index in cap.size() - 1:
					var point := cap[index].lerp(cap[index + 1], 0.5) - Vector2(0, 0.00075)
					var above := visible_part(body, Vector3(point.x, point.y, 2.0))
					check(above.begins_with("Casing") or above.begins_with("Frame") or above == "CrownFrame",
						"wooden upper seam for straight and shaped heads: " + above)
				var planter := body.get_node("WindowFlowerBox") as Node3D
				var base := planter.get_node("Bottom") as MeshInstance3D
				var box_center := planter.transform * base.transform * base.get_aabb().get_center()
				check(planter.basis.is_equal_approx(Basis.IDENTITY) and is_equal_approx(box_center.x, 1.5),
					"planter is level and centered beneath the opening")
				wall.free()
	for error in errors: printerr(error)
	print("OPENING_SURROUND ", JSON.stringify({"pass": errors.is_empty(), "errors": errors}))
	quit(0 if errors.is_empty() else 1)
