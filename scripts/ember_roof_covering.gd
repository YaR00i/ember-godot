extends RefCounted
## Derived roof tiles, perimeter and ridge. All layers share the atlas pixel grid.
const NEAR_DISTANCE_M := 50.0
const LOD_MARGIN_M := 5.0
const RIDGE_RADIUS_M := 0.10
const RIDGE_RISE_M := 0.075
const RIDGE_DROP_M := 0.025
const RIDGE_SEGMENTS := 6
const VALLEY_HALF_WIDTH_M := 0.13
const VALLEY_SURFACE_LIFT_M := 0.004
const DETAIL_NODES := {"ridge": "RidgeOrnament", "hip": "HipOrnament", "eave": "EaveOrnament"}

static func cap_outset(a: Vector3, b: Vector3) -> Vector2:
	var outward := (a+b).normalized()
	var across := a.cross(b).normalized().cross(outward).normalized()
	var result := Vector2.ZERO
	for index in RIDGE_SEGMENTS+1:
		var t := float(index)/RIDGE_SEGMENTS*PI
		var side := absf(cos(t))*RIDGE_RADIUS_M
		var height := sin(t)*RIDGE_RISE_M-RIDGE_DROP_M
		result.x=maxf(result.x,absf(across.x)*side+outward.x*height)
		result.y=maxf(result.y,absf(across.z)*side+outward.z*height)
	return result

static func tile_body(surface: SurfaceTool, polygon: PackedVector2Array, origin: Vector3,
		along: Vector3, down: Vector3, normal: Vector3, pixel: float, row: int, tip: float,
		internal: Array[PackedVector2Array] = []) -> void:
	if polygon.size()<3: return
	var indices := Geometry2D.triangulate_polygon(polygon)
	if indices.is_empty(): return
	var depth := pixel*6.4
	var head := (row*64.0-64.0)*pixel
	var length := (64.0+tip)*pixel
	var tilt_normal := (normal-down*depth/length/down.length_squared()).normalized()
	var top: Array[Vector3] = []; var back: Array[Vector3] = []
	var winding := 0.0
	for index in polygon.size(): winding += polygon[index].cross(polygon[(index+1)%polygon.size()])
	for point in polygon:
		var height := depth*(0.4+(point.y-head)/length)
		var vertex := origin+along*point.x+down*point.y+normal*height
		top.append(vertex); back.append(vertex-normal*depth*0.6)
	for offset in range(0,indices.size(),3):
		var a := indices[offset]; var b := indices[offset+1]; var c := indices[offset+2]
		emit(surface,[top[a],top[b],top[c]],[polygon[a],polygon[b],polygon[c]],tilt_normal)
		emit(surface,[back[a],back[b],back[c]],[polygon[a],polygon[b],polygon[c]],-tilt_normal)
	for index in polygon.size():
		var next := (index+1)%polygon.size()
		var skip := false
		for line in internal:
			var delta := line[1]-line[0]
			if delta.length_squared()<0.000001: continue
			if absf((polygon[index]-line[0]).cross(delta))/delta.length()<0.0002 and absf((polygon[next]-line[0]).cross(delta))/delta.length()<0.0002:
				skip = true; break
		if skip: continue
		var side := (top[next]-top[index]).cross(normal).normalized()*signf(winding)
		emit(surface,[top[index],back[index],top[next]],[polygon[index],polygon[index],polygon[next]],side)
		emit(surface,[top[next],back[index],back[next]],[polygon[next],polygon[index],polygon[next]],side)

static func rows(surface: SurfaceTool, faces: PackedVector3Array, edges: Dictionary,
		outline: PackedVector2Array, pixel: float, layouts: Dictionary) -> void:
	var start := outline[0].y
	var tip := 0.0
	for point in outline: tip = maxf(tip,point.y-start)
	for index in range(0,faces.size(),3):
		var normal := (faces[index+1]-faces[index]).cross(faces[index+2]-faces[index]).normalized()
		if normal.y<0: normal = -normal
		if normal.y<0.01: continue
		var frame: Dictionary = layouts[plane_key(faces[index],normal)]
		var origin: Vector3 = frame.origin
		var triangle := PackedVector2Array()
		var internal: Array[PackedVector2Array] = []
		for corner in 3:
			var p := faces[index+corner]; var q := faces[index+(corner+1)%3]
			triangle.append(fitted_uv(p,frame))
			var ka := key(p); var kb := key(q)
			var edge: Dictionary = edges[ka+"/"+kb if ka<kb else kb+"/"+ka]
			if edge.count==2 and not edge.crease: internal.append(PackedVector2Array([fitted_uv(p,frame),fitted_uv(q,frame)]))
		var bounds := Rect2(triangle[0],Vector2.ZERO)
		for point in triangle: bounds = bounds.expand(point)
		for row in range(floori(bounds.position.y/(64*pixel))-1,ceili(bounds.end.y/(64*pixel))+1):
			var shift := 0.0 # Atlas columns are aligned in all three tile profiles.
			for column in range(floori((bounds.position.x/pixel-shift)/64)-1,ceili((bounds.end.x/pixel-shift)/64)+1):
				var left := column*64.0+shift
				var polygon := PackedVector2Array([Vector2(left+outline[0].x,row*64.0-64.0)*pixel])
				for point in outline: polygon.append(Vector2(left+point.x,row*64.0+point.y-start)*pixel)
				polygon.append(Vector2(left+outline[-1].x,row*64.0-64.0)*pixel)
				for clipped in Geometry2D.intersect_polygons(polygon,triangle):
					tile_body(surface,clipped,origin,frame.along,frame.down,normal,pixel,row,tip,internal)

static func contour(kind: String) -> PackedVector2Array:
	if kind == "flat":
		return PackedVector2Array([Vector2(2,48),Vector2(6,58),Vector2(58,58),Vector2(64,48)])
	var points := PackedVector2Array()
	if kind == "round":
		for index in 9:
			var t := float(index) / 8.0
			points.append(Vector2(1,49).bezier_interpolate(Vector2(14,61),Vector2(54,61),Vector2(63,49),t))
	else:
		for index in 5:
			var t := float(index) / 4.0
			points.append(Vector2(1,40) * (1-t)*(1-t) + Vector2(1,60)*2*t*(1-t) + Vector2(32,61)*t*t)
		for index in range(1,5):
			var t := float(index) / 4.0
			points.append(Vector2(32,61)*(1-t)*(1-t) + Vector2(62,60)*2*t*(1-t) + Vector2(62,40)*t*t)
	return points

static func axes(normal: Vector3) -> Array[Vector3]:
	var down := Vector3.DOWN.slide(normal).normalized()
	var along := down.cross(normal).normalized()
	return [along,down]

static func plane_key(point: Vector3, normal: Vector3) -> String:
	return key(normal)+"/"+str(snappedf(point.dot(normal),0.001))

## One layout per complete plane, including both triangles and any dormer cutout.
## Eaves start a course; width and slope fit a whole number of tile pitches.
static func frames(faces: PackedVector3Array, pixel: float) -> Dictionary:
	var result := {}
	for index in range(0,faces.size(),3):
		var normal := (faces[index+1]-faces[index]).cross(faces[index+2]-faces[index]).normalized()
		if normal.y<0: normal = -normal
		if normal.y<0.01: continue
		var id := plane_key(faces[index],normal)
		if not result.has(id): result[id] = {"normal":normal,"low":INF,"points":[]}
		for corner in 3:
			var p := faces[index+corner]
			result[id].low = minf(result[id].low,p.y)
			result[id].points.append(p)
	for frame: Dictionary in result.values():
		var bounds := Rect2(uv(frame.points[0],frame.normal,frame.low),Vector2.ZERO)
		for p: Vector3 in frame.points: bounds = bounds.expand(uv(p,frame.normal,frame.low))
		frame.u_min = bounds.position.x
		frame.u_scale = maxf(1,roundf(bounds.size.x/(64*pixel)))*64*pixel/maxf(bounds.size.x,0.001)
		frame.v_scale = maxf(1,roundf(bounds.size.y/(64*pixel)))*64*pixel/maxf(bounds.size.y,0.001)
		var basis := axes(frame.normal)
		frame.along = basis[0]/frame.u_scale
		frame.down = basis[1]/frame.v_scale
		var tex := fitted_uv(frame.points[0],frame)
		frame.origin = frame.points[0]-frame.along*tex.x-frame.down*tex.y
	return result

static func fitted_uv(point: Vector3, frame: Dictionary) -> Vector2:
	var raw := uv(point,frame.normal,frame.low)
	return Vector2((raw.x-frame.u_min)*frame.u_scale,raw.y*frame.v_scale)

static func uv(point: Vector3, normal: Vector3, bottom: float) -> Vector2:
	var basis := axes(normal)
	return Vector2(point.dot(basis[0]), -(point.y-bottom) / maxf(0.001,-basis[1].y))

static func emit(surface: SurfaceTool, vertices: Array[Vector3], tex: Array[Vector2], normal: Vector3) -> void:
	var order := [0,1,2]
	if (vertices[1]-vertices[0]).cross(vertices[2]-vertices[0]).dot(normal) > 0: order = [0,2,1]
	for index in order:
		surface.set_normal(normal)
		surface.set_uv(tex[index])
		surface.add_vertex(vertices[index])

static func prism(surface: SurfaceTool, polygon: PackedVector2Array, origin: Vector3,
		along: Vector3, down: Vector3, normal: Vector3, depth: float, _bottom: float) -> void:
	var indices := Geometry2D.triangulate_polygon(polygon)
	var top: Array[Vector3] = []
	var back: Array[Vector3] = []
	var texcoords: Array[Vector2] = []
	var winding := 0.0
	for index in polygon.size(): winding += polygon[index].cross(polygon[(index+1)%polygon.size()])
	for point in polygon:
		var vertex := origin + along * point.x + down * point.y + normal * depth * 0.2
		top.append(vertex)
		back.append(vertex-normal*depth)
		texcoords.append(point)
	for offset in range(0,indices.size(),3):
		var a := indices[offset]; var b := indices[offset+1]; var c := indices[offset+2]
		emit(surface,[top[a],top[b],top[c]],[texcoords[a],texcoords[b],texcoords[c]],normal)
		emit(surface,[back[a],back[b],back[c]],[texcoords[a],texcoords[b],texcoords[c]],-normal)
	for index in polygon.size():
		var next := (index+1)%polygon.size()
		var side := (top[next]-top[index]).cross(normal).normalized() * signf(winding)
		var tex := [texcoords[index],texcoords[next]]
		emit(surface,[top[index],back[index],top[next]],[tex[0],tex[0],tex[1]],side)
		emit(surface,[top[next],back[index],back[next]],[tex[1],tex[0],tex[1]],side)

static func key(point: Vector3) -> String:
	return str(point.snapped(Vector3.ONE*0.0001))

## A dormer cut can subdivide only one side of a ridge. Match its subsegments,
## then join adjacent crease segments so the cap keeps one continuous UV layout.
static func seam_edges(source: Dictionary, eave_y := INF) -> Array[Dictionary]:
	var include_eaves := is_finite(eave_y)
	# Clipping can leave tiny triangles whose normals differ slightly along one trim run.
	var alignment := 0.9998 if include_eaves else 0.99999
	var points := {}
	for edge: Dictionary in source.values():
		points[key(edge.a)] = edge.a; points[key(edge.b)] = edge.b
	var segments := {}
	for edge: Dictionary in source.values():
		var delta: Vector3 = edge.b-edge.a
		var length := delta.length_squared()
		if length<0.000001: continue
		var cuts: Array[float] = [0,1]
		for p: Vector3 in points.values():
			var t: float = (p-edge.a).dot(delta)/length
			if t>0.00001 and t<0.99999 and p.distance_to(edge.a+delta*t)<0.001: cuts.append(t)
		cuts.sort()
		for i in cuts.size()-1:
			var a: Vector3 = edge.a+delta*cuts[i]; var b: Vector3 = edge.a+delta*cuts[i+1]
			if a.distance_to(b)<0.0001: continue
			var ka := key(a); var kb := key(b)
			var id := ka+"/"+kb if ka<kb else kb+"/"+ka
			if not segments.has(id):
				var segment := edge.duplicate(); segment.a=a; segment.b=b; segments[id]=segment
			else:
				segments[id].count += edge.count
				if segments[id].normal.dot(edge.normal)<0.99:
					segments[id].crease=true; segments[id].other=edge.normal
	var result: Array[Dictionary] = []
	var lines: Array[Array] = []
	for edge: Dictionary in segments.values():
		if not edge.crease and not _is_eave(edge, eave_y):
			result.append(edge); continue
		var along: Vector3 = (edge.b-edge.a).normalized()
		var joined: Array = []
		for line: Array in lines:
			var first: Dictionary = line[0]
			var tangent: Vector3 = first.along
			if absf(along.dot(tangent)) < alignment: continue
			var distance := tangent.cross(edge.a - first.a).length()
			if include_eaves: distance = minf(distance, tangent.cross(edge.b - first.a).length())
			if distance >= 0.001: continue
			if first.crease != edge.crease or not _same_crease_planes(first, edge, alignment) or is_valley(first) != is_valley(edge): continue
			joined = line
			along = tangent
			break
		var copy := edge.duplicate()
		if copy.a.dot(along)>copy.b.dot(along):
			var swap: Vector3=copy.a; copy.a=copy.b; copy.b=swap
		copy.along = along
		if joined.is_empty(): lines.append([copy])
		else: joined.append(copy)
	for line: Array in lines:
		line.sort_custom(func(a: Dictionary,b: Dictionary):return a.a.dot(a.along)<b.a.dot(b.along))
		var current: Dictionary = line[0]
		for i in range(1,line.size()):
			if current.b.distance_to(line[i].a)<0.001: current.b=line[i].b
			else: result.append(current); current=line[i]
		result.append(current)
	return result


static func _is_eave(edge: Dictionary, height: float) -> bool:
	return edge.count == 1 and absf(edge.a.y - height) < 0.001 and absf(edge.b.y - height) < 0.001


static func _same_crease_planes(a: Dictionary, b: Dictionary, alignment: float) -> bool:
	var first: Vector3 = a.normal
	var second: Vector3 = a.other
	return (first.dot(b.normal) > alignment and second.dot(b.other) > alignment) \
		or (first.dot(b.other) > alignment and second.dot(b.normal) > alignment)

static func is_valley(edge: Dictionary) -> bool:
	if not edge.crease or not edge.has("inside"): return false
	var other: Vector3 = edge.other
	# The current face lies above the extension of its neighbour at an inside fold.
	var along := Vector3(edge.a).direction_to(edge.b)
	var toward: Vector3 = edge.inside - edge.a
	return other.dot((toward - along * toward.dot(along)).normalized()) > 0.0001


static func _add_valley(surface: SurfaceTool, edge: Dictionary, unit: float) -> void:
	var a: Vector3 = edge.a
	var b: Vector3 = edge.b
	var along := a.direction_to(b)
	var first: Vector3 = edge.normal
	var second: Vector3 = edge.other
	var across := along.cross(first).normalized()
	if across.dot(edge.inside - a) < 0.0: across = -across
	var opposite := -along.cross(second).normalized() * signf(along.cross(first).dot(across))
	var length := a.distance_to(b)
	var width := minf(VALLEY_HALF_WIDTH_M * unit, length * 0.4)
	var taper := minf(width * 1.5, length * 0.25)
	var stations := PackedFloat32Array([0.0, taper, length - taper, length])
	var widths := PackedFloat32Array([0.0, width, width, 0.0])
	# Taper both ends so the lining meets a three-way junction or stops at the eave.
	var lift := Vector3.UP * VALLEY_SURFACE_LIFT_M * unit
	for side in [[across, first], [opposite, second]]:
		for i in stations.size() - 1:
			var start := a + along * stations[i] + lift
			var end := a + along * stations[i + 1] + lift
			var start_bank: Vector3 = start + side[0] * widths[i]
			var end_bank: Vector3 = end + side[0] * widths[i + 1]
			var uv_a := Vector2(0, stations[i])
			var uv_b := Vector2(0, stations[i + 1])
			if widths[i + 1] > 0.0:
				emit(surface, [start, end, end_bank], [uv_a, uv_b, uv_b + Vector2(widths[i + 1], 0)], side[1])
			if widths[i] > 0.0:
				emit(surface, [start, end_bank, start_bank], [uv_a, uv_b + Vector2(widths[i + 1], 0),
					uv_a + Vector2(widths[i], 0)], side[1])


static func _record_edge(edges: Dictionary, a: Vector3, b: Vector3, normal: Vector3,
		inside: Vector3, frame := {}) -> void:
	var ka := key(a)
	var kb := key(b)
	var id := ka + "/" + kb if ka < kb else kb + "/" + ka
	if not edges.has(id):
		edges[id] = {"a": a, "b": b, "normal": normal, "other": normal, "count": 1,
			"crease": false, "inside": inside, "frame": frame}
		return
	var edge: Dictionary = edges[id]
	edge.count += 1
	if edge.normal.dot(normal) < 0.99:
		edge.crease = true
		edge.other = normal


static func _weld_trim_vertices(faces: PackedVector3Array) -> PackedVector3Array:
	# Neighbouring slopes can reach the same seam with slightly different coordinates.
	const tolerance := 0.0002
	var buckets := {}
	var matches := {}
	var welded := PackedVector3Array()
	for point in faces:
		if not matches.has(point):
			var cell := Vector3i((point / tolerance).floor())
			var nearest := point
			var distance := tolerance * tolerance
			for x in range(-1, 2):
				for y in range(-1, 2):
					for z in range(-1, 2):
						for other: Vector3 in buckets.get(cell + Vector3i(x, y, z), []):
							var squared := point.distance_squared_to(other)
							if squared < distance:
								distance = squared
								nearest = other
			if nearest == point:
				if not buckets.has(cell): buckets[cell] = []
				buckets[cell].append(point)
			matches[point] = nearest
		welded.append(matches[point])
	return welded


static func roof_detail_paths(faces: PackedVector3Array) -> Dictionary:
	faces = _weld_trim_vertices(faces)
	var edges := {}
	var base := INF
	for point in faces: base = minf(base, point.y)
	for i in range(0, faces.size(), 3):
		var normal := (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i]).normalized()
		if normal.y < 0.0: normal = -normal
		# Vertical gables and horizontal plateau faces are not pitched slopes.
		if normal.y < 0.01 or normal.y > 0.9999: continue
		for j in 3:
			_record_edge(edges, faces[i+j], faces[i+(j+1)%3], normal, faces[i+(j+2)%3])
	var paths := {"ridge": [], "hip": [], "eave": []}
	for edge in seam_edges(edges, base):
		if _is_eave(edge, base):
			paths.eave.append(edge)
		elif edge.crease and edge.count == 2 and not is_valley(edge):
			var kind := "ridge" if absf(edge.a.y - edge.b.y) < 0.001 else "hip"
			paths[kind].append(edge)
	return paths


static func apply_roof_details(slopes: MeshInstance3D, details: Dictionary, cap_lift: float) -> void:
	if details.is_empty(): return
	var paths := roof_detail_paths(slopes.mesh.get_faces())
	var joints := {}
	for kind in details:
		for edge: Dictionary in paths[kind]:
			var a: Vector3 = edge.a
			var b: Vector3 = edge.b
			var direction := a.direction_to(b)
			var junction_prefix := "eave:" if kind == "eave" else "crest:"
			for end in [0, 1]:
				var id := junction_prefix + key(a if end == 0 else b)
				if not joints.has(id): joints[id] = []
				joints[id].append({"direction": direction if end == 0 else -direction,
					"width": details[kind].profile.width})
	for kind: String in details:
		var detail: Dictionary = details[kind]
		var placements: Array[Transform3D] = []
		var pitch: float = detail.profile.pitch
		var width: float = detail.profile.width
		var offset: float = detail.profile.start
		var junction_prefix := "eave:" if kind == "eave" else "crest:"
		for edge: Dictionary in paths[kind]:
			var start: Vector3 = edge.a
			var end: Vector3 = edge.b
			# Raised hip profiles face uphill. Eave profiles face the outside of the house.
			var direction := start.direction_to(end)
			var reverse := direction.y < 0.0 if kind == "hip" else \
				kind == "eave" and direction.cross(Vector3.UP).dot(edge.inside - start) > 0.0
			if reverse:
				start = edge.b
				end = edge.a
				direction = -direction
			var run := start.distance_to(end)
			var front := _detail_joint_margin(joints[junction_prefix + key(start)], direction, width)
			var back := _detail_joint_margin(joints[junction_prefix + key(end)], -direction, width)
			var length := run - front - back
			if length < pitch * 0.65: continue
			var up: Vector3 = Vector3.UP if kind == "eave" else (edge.normal + Vector3(edge.other)).normalized()
			var across := direction.cross(up).normalized()
			up = across.cross(direction).normalized()
			var count := maxi(1, roundi(length / pitch))
			var step := length / count
			var frame := Basis(direction * (step / pitch), up, across)
			var lift := 0.0 if kind == "eave" else cap_lift
			for i in count:
				var at := start + direction * (front + i * step) + up * lift - frame.x * offset
				placements.append(slopes.transform * Transform3D(frame, at) * detail.pose)
		if not placements.is_empty():
			_add_detail_batch(slopes, detail.mesh, DETAIL_NODES[kind], placements)


static func _detail_joint_margin(ends: Array, direction: Vector3, width: float) -> float:
	var margin := 0.0
	for edge: Dictionary in ends:
		var angle := direction.dot(edge.direction)
		if absf(angle) >= 0.999: continue
		# Leave the original roof covering visible through the joint between decorative runs.
		var miter := sqrt((1.0 + angle) / (1.0 - angle))
		margin = maxf(margin, maxf(width, edge.width) * 0.5 * miter)
	return margin


static func _add_detail_batch(slopes: MeshInstance3D, mesh: Mesh, name: String,
		placements: Array[Transform3D]) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = placements.size()
	var box := mesh.get_aabb()
	var bounds := placements[0] * box
	for i in placements.size():
		batch.set_instance_transform(i, placements[i])
		bounds = bounds.merge(placements[i] * box)
	batch.custom_aabb = bounds.grow(0.25)
	var ornament := MultiMeshInstance3D.new()
	ornament.name = name
	ornament.multimesh = batch
	slopes.get_parent().add_child(ornament)


static func apply(part: MeshInstance3D, material: StandardMaterial3D, kind: String, unit: float,
		solid := false, include_ridge := true, valley_material: Material = null) -> void:
	var parent := part.get_parent()
	var title := str(part.name)+"Covering"
	for suffix in ["Covering", "CoveringShape", "Tiles", "TilesShape", "Valleys"]:
		var old := parent.get_node_or_null(NodePath(str(part.name)+suffix))
		if old != null:
			parent.remove_child(old)
			old.free()
	if kind.is_empty() or material == null or material.uv1_scale.x <= 0 or not is_finite(material.uv1_scale.x) or unit <= 0: return
	var faces := part.mesh.get_faces()
	if faces.is_empty(): return
	var bottom := part.get_aabb().position.y
	var outline := contour(kind)
	var start := outline[0].y
	var pixel := 1.0 / material.uv1_scale.x / 256.0
	var layouts := frames(faces,pixel)
	var edges := {}
	var mapped := SurfaceTool.new()
	mapped.begin(Mesh.PRIMITIVE_TRIANGLES)
	mapped.set_material(part.mesh.surface_get_material(0))
	for index in range(0,faces.size(),3):
		var normal := (faces[index+1]-faces[index]).cross(faces[index+2]-faces[index]).normalized()
		if normal.y < 0: normal = -normal
		if normal.y < 0.01: continue
		var frame: Dictionary = layouts[plane_key(faces[index],normal)]
		for corner in 3:
			var a: Vector3 = faces[index+corner]
			var b: Vector3 = faces[index+(corner+1)%3]
			mapped.set_normal(normal)
			mapped.set_uv(fitted_uv(a,frame))
			mapped.add_vertex(a)
			_record_edge(edges, a, b, normal, faces[index+(corner+2)%3], frame)
	part.mesh = mapped.commit()
	material.uv1_triplanar = false
	material.uv1_world_triplanar = false
	material.uv1_offset = Vector3(0,start/256.0,0)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material)
	var detailed := SurfaceTool.new()
	detailed.begin(Mesh.PRIMITIVE_TRIANGLES)
	detailed.set_material(material)
	if solid: rows(detailed,faces,edges,outline,pixel,layouts)
	var caps := SurfaceTool.new()
	caps.begin(Mesh.PRIMITIVE_TRIANGLES)
	caps.set_material(material)
	var valleys := SurfaceTool.new()
	var has_valleys := false
	if valley_material != null:
		valleys.begin(Mesh.PRIMITIVE_TRIANGLES)
		valleys.set_material(valley_material)
	var depth := unit * 0.025
	for edge in seam_edges(edges):
		var a: Vector3 = edge.a; var b: Vector3 = edge.b; var normal: Vector3 = edge.normal
		if edge.count == 1 and absf(a.y-bottom)<unit*0.001 and absf(b.y-bottom)<unit*0.001:
			var frame: Dictionary = edge.frame
			var along: Vector3 = frame.along; var down: Vector3 = frame.down
			var lo := minf(fitted_uv(a,frame).x,fitted_uv(b,frame).x)
			var hi := maxf(fitted_uv(a,frame).x,fitted_uv(b,frame).x)
			var origin: Vector3 = frame.origin
			var clip := PackedVector2Array([Vector2(lo,-unit),Vector2(hi,-unit),Vector2(hi,unit),Vector2(lo,unit)])
			for cell in range(floori(lo/(64*pixel)),ceili(hi/(64*pixel))):
				var polygon := PackedVector2Array([Vector2((cell*64+outline[0].x)*pixel,-unit*0.02)])
				for point in outline: polygon.append(Vector2((cell*64+point.x)*pixel,(point.y-start)*pixel))
				polygon.append(Vector2((cell*64+outline[-1].x)*pixel,-unit*0.02))
				for clipped in Geometry2D.intersect_polygons(polygon,clip):
					prism(surface,clipped,origin,along,down,normal,depth,bottom)
				var near_clip := PackedVector2Array([Vector2(lo,0),Vector2(hi,0),Vector2(hi,unit),Vector2(lo,unit)])
				var tip := 0.0
				for point in outline: tip = maxf(tip,point.y-start)
				if solid:
					for clipped in Geometry2D.intersect_polygons(polygon,near_clip):
						tile_body(detailed,clipped,origin,along,down,normal,pixel,0,tip)
		elif edge.count == 1:
			var side := (b-a).cross(normal).normalized()
			var vertices: Array[Vector3] = [a+normal*depth*0.2,b+normal*depth*0.2,a-normal*depth,b-normal*depth]
			var ta := fitted_uv(a,edge.frame); var tb := fitted_uv(b,edge.frame)
			emit(caps,[vertices[0],vertices[2],vertices[1]],[ta,ta,tb],side)
			emit(caps,[vertices[1],vertices[2],vertices[3]],[tb,ta,tb],side)
		elif valley_material != null and is_valley(edge):
			_add_valley(valleys, edge, unit)
			has_valleys = true
		elif include_ridge and edge.crease and Vector2(normal.x,normal.z).normalized().dot(Vector2(edge.other.x,edge.other.z).normalized()) < 0.99:
			var along := (b-a).normalized()
			var outward := (normal + Vector3(edge.other)).normalized()
			var across := along.cross(outward).normalized()
			for segment in RIDGE_SEGMENTS:
				var t0 := float(segment)/RIDGE_SEGMENTS*PI
				var t1 := float(segment+1)/RIDGE_SEGMENTS*PI
				var offset0 := across*cos(t0)*unit*RIDGE_RADIUS_M + outward*(sin(t0)*RIDGE_RISE_M-RIDGE_DROP_M)*unit
				var offset1 := across*cos(t1)*unit*RIDGE_RADIUS_M + outward*(sin(t1)*RIDGE_RISE_M-RIDGE_DROP_M)*unit
				var cap_normal := (offset0+offset1+outward*unit*0.05).normalized()
				var va := a+offset0; var vb := b+offset0; var vc := b+offset1; var vd := a+offset1
				var pitches := maxf(1,roundf(a.distance_to(b)/(64*pixel)))
				var end_u := pitches*64*pixel
				# Across the cap sample the tile body, rather than its cut-off lower edge.
				var v0 := (8.0-start+float(segment)/RIDGE_SEGMENTS*32)*pixel
				var v1 := (8.0-start+float(segment+1)/RIDGE_SEGMENTS*32)*pixel
				emit(caps,[va,vb,vc],[Vector2(0,v0),Vector2(end_u,v0),Vector2(end_u,v1)],cap_normal)
				emit(caps,[va,vc,vd],[Vector2(0,v0),Vector2(end_u,v1),Vector2(0,v1)],cap_normal)
				emit(caps,[a-outward*depth,vd,va],[Vector2(0,v0),Vector2(0,v1),Vector2(0,v0)],-along)
				emit(caps,[b-outward*depth,vb,vc],[Vector2(end_u,v0),Vector2(end_u,v0),Vector2(end_u,v1)],along)
	var caps_mesh := caps.commit()
	if caps_mesh != null:
		surface.append_from(caps_mesh,0,Transform3D.IDENTITY)
		detailed.append_from(caps_mesh,0,Transform3D.IDENTITY)
	if has_valleys:
		valleys.index()
		var lining := MeshInstance3D.new()
		lining.name = str(part.name) + "Valleys"
		lining.mesh = valleys.commit()
		parent.add_child(lining)
		lining.owner = part.owner
	surface.index()
	detailed.index()
	var mesh := surface.commit()
	if mesh == null: return
	var visual := MeshInstance3D.new()
	visual.name = title
	visual.mesh = mesh
	parent.add_child(visual)
	visual.owner = part.owner
	if not solid:
		var collider := CollisionShape3D.new()
		collider.name = str(part.name)+"CoveringShape"
		collider.shape = mesh.create_trimesh_shape()
		parent.add_child(collider)
		collider.owner = part.owner
		return
	var near_mesh := detailed.commit()
	var near := MeshInstance3D.new()
	near.name = str(part.name)+"Tiles"
	near.mesh = near_mesh
	var common := mesh.get_aabb().merge(near_mesh.get_aabb())
	visual.custom_aabb = common
	near.custom_aabb = common
	visual.visibility_range_begin = unit*NEAR_DISTANCE_M
	visual.visibility_range_begin_margin = unit*LOD_MARGIN_M
	near.visibility_range_end = unit*NEAR_DISTANCE_M
	near.visibility_range_end_margin = unit*LOD_MARGIN_M
	parent.add_child(near)
	near.owner = part.owner
	var shape := CollisionShape3D.new()
	shape.name = str(part.name)+"TilesShape"
	shape.shape = near_mesh.create_trimesh_shape()
	parent.add_child(shape)
	shape.owner = part.owner
