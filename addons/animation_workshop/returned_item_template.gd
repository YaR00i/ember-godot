@tool
extends RefCounted
## Materialise an edited prop against the same template that Blender originally opened.
## The returned scene is immutable, so Undo and retry can still use the previous resource.

const AXES := Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3.ZERO)

static func apply(original: Dictionary, item_id: String, metadata: Dictionary, output: String, library_file: String) -> Dictionary:
	var fit = metadata.get("item_fit")
	var hash: String = str(metadata.get("item_fit_source_hash", ""))
	if fit is Dictionary: hash = str(fit.get("source_hash", hash))
	var prior: Dictionary = original.get("item_fit_base", {})
	if fit == null and (hash.is_empty() or prior.get("hash") != hash): return {}
	if metadata.get("item_id") != item_id or hash.length() != 64 or not hash.is_valid_hex_number():
		return {"error":"Не удалось сопоставить форму предмета с исходным сеансом Blender."}
	var source_glb := output.get_base_dir().path_join("source.glb")
	if FileAccess.file_exists(source_glb) and FileAccess.get_sha256(source_glb) != hash:
		return {"error":"Исходный предмет сеанса Blender изменился. Проверь выбранный клип."}
	var item := original.duplicate(true)
	var baseline := {}
	if prior.get("hash") == hash:
		if original.get("scene") != prior.get("result_scene") or not FileAccess.file_exists(original.scene) or FileAccess.get_sha256(original.scene) != prior.get("result_revision"):
			return {"error":"В проекте была заменена подогнанная заготовка. Проверь актуальный предмет перед возвратом."}
		baseline = prior.get("fields", {})
		for field in ["scene","primary","stow","secondary"]:
			if baseline.has(field): item[field] = baseline[field]
			else: item.erase(field)
		item.erase("item_fit_base")
	else:
		for field in ["scene","primary","stow","secondary"]:
			if item.has(field): baseline[field] = item[field]
	if not item.has("scene"): return {"error":"Не найдена исходная сцена заготовки."}
	var source_metadata_path := source_glb + ".json"
	if FileAccess.file_exists(source_metadata_path):
		var sent: Variant = JSON.parse_string(FileAccess.get_file_as_string(source_metadata_path))
		if not sent is Dictionary: return {"error":"Не удалось прочитать исходные данные предмета."}
		if sent.has("item_scene") and sent.item_scene != item.scene:
			return {"error":"Заготовка была заменена в библиотеке после открытия Blender."}
		if sent.has("item_scene_sha256") and sent.item_scene_sha256 != FileAccess.get_sha256(item.scene):
			return {"error":"Сцена заготовки на диске изменилась после открытия Blender."}
	if fit == null: return {"item":item}
	if not fit is Dictionary or fit.get("version") != 1 or not fit.get("meshes") is Array or not fit.get("transforms") is Dictionary:
		return {"error":"Неизвестный формат подгонки предмета."}
	var recorded: String = str(fit.get("source_scene", metadata.get("item_fit_source_scene","")))
	if not recorded.is_empty() and recorded != item.scene:
		return {"error":"Заготовка предмета была заменена после открытия клипа в Blender."}
	var scale_value = fit.get("scale")
	if not scale_value is float and not scale_value is int: return {"error":"В подгонке предмета отсутствует масштаб."}
	var factor := float(scale_value)
	if not is_finite(factor) or factor <= 0: return {"error":"Некорректный масштаб заготовки предмета."}
	for field in ["primary","stow"]:
		var frame = read_matrix(fit.get(field))
		if frame == null: return {"error":"Некорректная точка предмета: " + field}
		item[field] = frame
	var packed := ResourceLoader.load(item.scene, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if packed == null: return {"error":"Не удалось открыть исходную заготовку предмета."}
	var root := packed.instantiate() as Node3D
	if root == null: return {"error":"Для предмета нужна трёхмерная сцена."}
	var error := _fit(root, fit, factor, output)
	if error.is_empty() and item.has("secondary"):
		var contact := root.get_node_or_null(NodePath(item.get("contacts", {}).get("secondary",""))) as Node3D
		if contact != null:
			item.secondary = preload("item_import.gd")._relative(contact, root)
		else:
			var secondary: Transform3D = item.secondary
			secondary.origin *= factor
			item.secondary = secondary
	if error.is_empty():
		var directory := library_file.get_base_dir().path_join("items")
		if library_file.is_empty() or DirAccess.make_dir_recursive_absolute(directory) != OK:
			error = "Не удалось открыть папку заготовок библиотеки."
		else:
			var geometry_hash := FileAccess.get_sha256(mesh_path(output)) if not fit.meshes.is_empty() else ""
			var signature := (str(item.scene) + FileAccess.get_sha256(item.scene) + JSON.stringify(fit) + geometry_hash).sha256_text()
			var path := directory.path_join("%s-fit-%s.tscn" % [item_id.validate_filename(), signature.left(24)])
			error = _store(root, path)
			if error.is_empty():
				item.scene = path
				item.item_fit_base = {"hash":hash,"fields":baseline,"result_scene":path,"result_revision":FileAccess.get_sha256(path)}
	root.free()
	return {"item":item} if error.is_empty() else {"error":error}


static func mesh_path(output: String) -> String:
	return output.get_basename() + ".item.glb"


static func read_matrix(value: Variant) -> Variant:
	if not value is Array or value.size() != 4: return null
	for row in value:
		if not row is Array or row.size() != 4: return null
		for number in row:
			if not (number is float or number is int) or not is_finite(float(number)): return null
	if value[3] != [0,0,0,1] and value[3] != [0.,0.,0.,1.]: return null
	var columns: Array[Vector3] = []
	for index in 4:
		columns.append(Vector3(value[0][index],value[1][index],value[2][index]))
	var frame := AXES * Transform3D(Basis(columns[0],columns[1],columns[2]),columns[3]) * AXES.inverse()
	return frame if frame.is_finite() and absf(frame.basis.determinant()) > 0.00000001 else null


static func _part(root: Node3D, path: Variant) -> Node3D:
	if not path is String or path.is_empty() or path.begins_with("/") or ":" in path: return null
	var names: PackedStringArray = path.split("/")
	for name in names:
		if name in [".","..",""]: return null
	return root.get_node_or_null(NodePath(path)) as Node3D


static func _fit(root: Node3D, fit: Dictionary, factor: float, output: String) -> String:
	for path in fit.transforms:
		var frame = read_matrix(fit.transforms[path])
		var part := _part(root,path)
		if part == null or frame == null: return "Не найдена деталь или неверно задано её положение: " + str(path)
		part.transform = frame
	for child in root.get_children():
		if child is Node3D: child.transform = child.transform.scaled(Vector3.ONE * factor)
	if fit.meshes.is_empty(): return ""
	var path := mesh_path(output)
	if not FileAccess.file_exists(path): return "Рядом с клипом отсутствует геометрия предмета из Blender."
	if fit.has("mesh_sha256") and fit.mesh_sha256 != FileAccess.get_sha256(path): return "Геометрия предмета не совпадает с возвращённым клипом."
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(path,state) != OK: return "Не удалось прочитать геометрию предмета из Blender."
	return _replace_meshes(root, state, fit.meshes)


static func _replace_meshes(root: Node3D, state: GLTFState, entries: Array) -> String:
	# The sidecar addresses glTF node names. Read the imported geometry before
	# Godot chooses editor or runtime node types for a generated scene.
	var sources: Dictionary[String, ArrayMesh] = {}
	var nodes := state.get_nodes()
	var meshes := state.get_meshes()
	var raw_nodes: Array = state.json.get("nodes", [])
	for i in nodes.size():
		var node: GLTFNode = nodes[i]
		if node.mesh < 0: continue
		var key: String = raw_nodes[i].get("name", "")
		if key.is_empty(): return "У переданной сетки отсутствует имя в GLB."
		if sources.has(key): return "Повторяется имя переданной сетки: " + key
		var imported: GLTFMesh = meshes[node.mesh]
		if imported.mesh == null: return "В GLB отсутствует геометрия: " + key
		sources[key] = imported.mesh.get_mesh()
	var used := {}
	for entry in entries:
		if not entry is Dictionary: return "Неверная запись геометрии предмета."
		var destination := _part(root,entry.get("path")) as MeshInstance3D
		var source: ArrayMesh = sources.get(str(entry.get("node", "")))
		if destination == null or destination.mesh == null:
			return "В заготовке не найдена деталь с сеткой: " + str(entry.get("path",""))
		if source == null: return "В GLB не найдена переданная сетка: " + str(entry.get("node",""))
		if used.has(destination): return "Деталь заготовки назначена дважды: " + str(entry.get("path",""))
		var replacement := source.duplicate() as ArrayMesh
		if replacement == null or replacement.get_surface_count() != destination.mesh.get_surface_count():
			return "У детали изменилось число поверхностей материалов: " + String(destination.name)
		var overrides: Array[Material] = []
		for i in replacement.get_surface_count():
			overrides.append(destination.get_surface_override_material(i))
			replacement.surface_set_material(i,destination.mesh.surface_get_material(i))
		destination.mesh = replacement
		for i in overrides.size():
			if overrides[i] != null: destination.set_surface_override_material(i,overrides[i])
		used[destination] = true
		sources.erase(entry.node)
	return "" if sources.is_empty() else "В обмене есть сетки без привязки к исходной детали."


static func _store(root: Node3D, path: String) -> String:
	if FileAccess.file_exists(path):
		return "" if ResourceLoader.load(path, "PackedScene") != null else "Не удалось открыть сохранённую заготовку."
	root.scene_file_path = ""
	for node: Node in root.find_children("*","",true,false):
		node.scene_file_path = ""
		node.owner = root
	var result := PackedScene.new()
	if result.pack(root) != OK: return "Не удалось собрать заготовку предмета."
	var staging := path.get_basename() + ".%d-%d.tmp.tscn" % [OS.get_process_id(), Time.get_ticks_usec()]
	var error := ResourceSaver.save(result, staging, ResourceSaver.FLAG_BUNDLE_RESOURCES)
	if error == OK: error = DirAccess.rename_absolute(staging, path)
	if error != OK:
		DirAccess.remove_absolute(staging)
		if not FileAccess.file_exists(path): return "Не удалось сохранить заготовку предмета: " + error_string(error)
	return ""

