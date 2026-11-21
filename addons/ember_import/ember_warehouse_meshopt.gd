@tool
extends RefCounted

const CONVERTER := "../Инструменты/AI-3D/meshoptimizer/v1.3/gltfpack-windows.zip"
const CONVERTER_HASH := "a082a0db2332908133100332caeeddaa304afcf5e8094adc755ebdea8c720984"


static func prepare_glb(root: String, source: String, key: String, cache: String) -> Dictionary:
	var executable := cache.path_join("gltfpack-1.3.exe")
	if OS.get_name() != "Windows":
		return {"error": "На этом складе доступен gltfpack для Windows."}
	if DirAccess.make_dir_recursive_absolute(cache) != OK:
		return {"error": "Не удалось открыть кэш склада."}
	if not FileAccess.file_exists(executable) or FileAccess.get_sha256(executable) != CONVERTER_HASH:
		var archive := ZIPReader.new()
		if archive.open(root.path_join(CONVERTER).simplify_path()) != OK or not archive.file_exists("gltfpack.exe"):
			return {"error": "На складе не найден gltfpack 1.3 для сжатых моделей."}
		var bytes := archive.read_file("gltfpack.exe")
		archive.close()
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		digest.update(bytes)
		if digest.finish().hex_encode() != CONVERTER_HASH:
			return {"error": "Контрольная сумма gltfpack на складе отличается."}
		var installer := FileAccess.open(executable, FileAccess.WRITE)
		if installer == null:
			return {"error": "Не удалось подготовить gltfpack в кэше."}
		installer.store_buffer(bytes)
		var status := installer.get_error()
		installer.close()
		if status != OK:
			DirAccess.remove_absolute(executable)
			return {"error": "Не удалось записать gltfpack в кэш."}
	# The Windows tool expects a path it can open with the native narrow API.
	var stem := "%s_%d_%d" % [key, OS.get_process_id(), Time.get_ticks_usec()]
	var input := cache.path_join(stem + "_packed.glb")
	var output := cache.path_join(stem + ".glb")
	if DirAccess.copy_absolute(source, input) != OK:
		return {"error": "Не удалось подготовить модель для чтения."}
	var log := []
	var result := OS.execute(executable, ["-noq", "-kn", "-km", "-ke", "-i", input, "-o", output], log, true)
	DirAccess.remove_absolute(input)
	if result != 0 or not FileAccess.file_exists(output):
		DirAccess.remove_absolute(output)
		return {"error": "Не удалось преобразовать модель: %s" % "".join(log).strip_edges()}
	return {"path": output, "temporary": true}

