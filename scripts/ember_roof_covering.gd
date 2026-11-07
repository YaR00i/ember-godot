extends RefCounted
## Derived roof tiles, perimeter and ridge. All layers share the atlas pixel grid.
const NEAR_DISTANCE_M := 50.0
const LOD_MARGIN_M := 5.0
const RIDGE_RADIUS_M := 0.10
const RIDGE_RISE_M := 0.075
const RIDGE_DROP_M := 0.025
const RIDGE_SEGMENTS := 6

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
		var a := faces[index]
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
		along: Vector3, down: Vector3, normal: Vector3, depth: float, bottom: float) -> void:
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
static func seam_edges(source: Dictionary) -> Array[Dictionary]:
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
	var lines := {}
	for edge: Dictionary in segments.values():
		if not edge.crease:
			result.append(edge); continue
		var along: Vector3 = (edge.b-edge.a).normalized()
		if along.dot(Vector3(1,2,3))<0: along=-along
		var a := key(edge.normal); var b := key(edge.other)
		var id := (a+"/"+b if a<b else b+"/"+a)+key(along)+key(edge.a-along*edge.a.dot(along))
		if not lines.has(id): lines[id]=[]
		var copy := edge.duplicate()
		if copy.a.dot(along)>copy.b.dot(along):
			var swap: Vector3=copy.a; copy.a=copy.b; copy.b=swap
		copy.along=along; lines[id].append(copy)
	for line: Array in lines.values():
		line.sort_custom(func(a: Dictionary,b: Dictionary):return a.a.dot(a.along)<b.a.dot(b.along))
		var current: Dictionary = line[0]
		for i in range(1,line.size()):
			if current.b.distance_to(line[i].a)<0.001: current.b=line[i].b
			else: result.append(current); current=line[i]
		result.append(current)
	return result

static func apply(part: MeshInstance3D, material: StandardMaterial3D, kind: String, unit: float, solid := false) -> void:
	var parent := part.get_parent()
	var title := str(part.name)+"Covering"
	for suffix in ["Covering","CoveringShape","Tiles","TilesShape"]:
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
			var ka := key(a); var kb := key(b)
			var id := ka+"/"+kb if ka < kb else kb+"/"+ka
			if edges.has(id):
				edges[id].count += 1
				edges[id].crease = edges[id].normal.dot(normal) < 0.99
				edges[id].other = normal
			else: edges[id] = {"a":a,"b":b,"normal":normal,"other":normal,"count":1,"crease":false,"frame":frame}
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
		elif edge.crease and Vector2(normal.x,normal.z).normalized().dot(Vector2(edge.other.x,edge.other.z).normalized()) < 0.99:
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
