extends RefCounted

const ROOT := "res://content/tree_artwork"
const MAX_PNG_BYTES := 32 * 1024 * 1024


static func directory(leaves: bool) -> String:
	return ROOT.path_join("leaves" if leaves else "bark")


static func normalize_selection(value: Variant, maximum: int, leaves: bool) -> Variant:
	if value is int:
		return clampi(value, 0, maximum)
	if value is String and _is_custom_path(value, leaves):
		return value
	return 0


static func _is_custom_path(path: String, leaves: bool) -> bool:
	return path.get_base_dir() == directory(leaves) and path.get_extension() == "res" and path.simplify_path() == path


static func custom_texture(path: String, leaves: bool) -> Texture2D:
	if not _is_custom_path(path, leaves) or not ResourceLoader.exists(path, "Texture2D"):
		return null
	return ResourceLoader.load(path, "Texture2D") as Texture2D


static func entries(leaves: bool) -> PackedStringArray:
	var paths := PackedStringArray()
	var folder := directory(leaves)
	var dir := DirAccess.open(folder)
	if dir == null:
		return paths
	for filename in dir.get_files():
		if filename.get_extension() == "res":
			paths.append(folder.path_join(filename))
	return paths


static func import_png(path: String, leaves: bool) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if path.get_extension().to_lower() != "png" or file == null or file.get_length() > MAX_PNG_BYTES:
		return {"error": "Выбери PNG размером до 32 МБ."}
	var bytes := file.get_buffer(file.get_length())
	file.close()
	var image := Image.new()
	if image.load_png_from_buffer(bytes) != OK or image.is_empty():
		return {"error": "Не удалось прочитать PNG."}
	if image.get_width() > 4096 or image.get_height() > 4096:
		return {"error": "Размер изображения должен быть не больше 4096 × 4096."}
	image.convert(Image.FORMAT_RGBA8)
	if leaves and (image.get_width() % 2 != 0 or image.get_height() % 2 != 0 or not image.get_used_rect().has_area() or image.detect_alpha() == Image.ALPHA_NONE):
		return {"error": "Для листвы нужен PNG с прозрачностью и атласом 2×2. Ширина и высота должны быть чётными."}

	var folder := directory(leaves)
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder)) != OK:
		return {"error": "Не удалось открыть папку материалов дерева."}
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(bytes)
	var target := folder.path_join(digest.finish().hex_encode() + ".res")
	if custom_texture(target, leaves) != null:
		return {"path": target}
	if leaves:
		image = preload("res://scripts/ember_tree_bark_surface.gd")._alpha_safe_mips(image)
	else:
		image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	texture.resource_name = path.get_file().get_basename()
	if ResourceSaver.save(texture, target, ResourceSaver.FLAG_COMPRESS) != OK:
		return {"error": "Не удалось сохранить текстуру в библиотеке проекта."}
	return {"path": target}
