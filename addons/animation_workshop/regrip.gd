@tool
extends RefCounted

# Seconds, parent space, XYZ and XYZ Euler angles (Blender Z-up), uniform scale.
# Keep Euler angles unwrapped so a complete spin is an authored motion.
const AXES := Basis(Vector3.RIGHT, -PI / 2)

static func valid(keys: Variant) -> bool:
	if not keys is Array: return false
	var previous := -1.0
	for row in keys:
		if not row is Array or row.size() != 9 or row[1] not in ["main","hand","other","free","base"]: return false
		for i in [0,2,3,4,5,6,7,8]:
			if typeof(row[i]) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(row[i])): return false
		if row[0] < 0 or row[0] <= previous or row[8] <= 0: return false
		previous = row[0]
	return true

static func sample(keys: Array, at: float) -> Array:
	var next := keys.bsearch_custom(at+0.0000001,func(row,t): return row[0] < t)
	if next == 0: return []
	var a: Array = keys[next-1]
	if next == keys.size() or keys[next][1] != a[1]: return a
	var b: Array = keys[next]
	var t := clampf(inverse_lerp(a[0],b[0],at),0,1)
	var result := a.duplicate()
	for i in range(2,9): result[i] = lerpf(a[i],b[i],t)
	return result

static func offset(row: Array) -> Transform3D:
	# Blender XYZ Euler applies X first (Rz * Ry * Rx).
	var rotation := Basis(Vector3.BACK,row[7]) * Basis(Vector3.UP,row[6]) * Basis(Vector3.RIGHT,row[5])
	return Transform3D((AXES * rotation * AXES.inverse()).scaled(Vector3.ONE*float(row[8])), AXES*Vector3(row[2],row[3],row[4]))

static func retime(keys: Array, start: float, end: float, tempo: float, reverse: bool) -> Array:
	var times: Array = [start,end]
	for i in keys.size():
		var at: float = keys[i][0]
		if at > start and at < end: times.append(at)
		# Keep both sides of a parent switch when running the timeline backwards.
		if reverse and (i == 0 or keys[i-1][1] != keys[i][1]) and at > start and at <= end:
			var before := maxf(start,at-1.0/6000.0)
			if before > start and (i==0 or before>keys[i-1][0]): times.append(before)
	times.sort()
	if reverse: times.reverse()
	var result := []
	for t: float in times:
		var row := sample(keys,t).duplicate()
		if row.is_empty():
			if result.is_empty(): continue
			row = [0,"base",0,0,0,0,0,0,1]
		row[0] = (end-t if reverse else t-start)/tempo
		result.append(row)
	return result
