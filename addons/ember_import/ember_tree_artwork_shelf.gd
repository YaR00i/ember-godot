@tool
extends ItemList

const Surface = preload("res://scripts/ember_tree_surface.gd")
const Library = Surface.Artwork
const EditorFiles = preload("res://addons/ember_import/ember_editor_filesystem.gd")
const LEAF_NAMES := ["Авто", "Мелкие", "Дуб", "Лопасти", "Берёза", "Клён", "Саванна", "Ель"]
const LEAF_DESCRIPTIONS := [
	"Рисунок по породе дерева", "Мелкие заострённые листья", "Дуб · крупные отдельные листья",
	"Лопастные листья", "Берёзовые листья", "Кленовые листья", "Листва саванны", "Хвоя ели",
]
const BARK_NAMES := ["Авто", "Саванна", "Дуб", "Берёза", "Клён", "Ель"]

signal artwork_selected(value: Variant)

var leaves := true
var _parameters := {}
var _custom_paths := PackedStringArray()
var _default_path := ""
var _file_dialog: EditorFileDialog


static func add_to_tabs(parent: Control, shelf: ItemList, leaf_tab: bool) -> void:
	var tabs := parent.get_node_or_null("TreeArtworkTabs") as TabContainer
	if tabs == null:
		tabs = TabContainer.new()
		tabs.name = "TreeArtworkTabs"
		tabs.get_tab_bar().theme_type_variation = &"WorkshopSubTabBar"
		parent.add_child(tabs)
	tabs.add_child(shelf)
	tabs.set_tab_title(tabs.get_tab_count() - 1, "Листва" if leaf_tab else "Кора")


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	auto_height = true
	max_columns = 0
	fixed_column_width = 74
	same_column_width = true
	fixed_icon_size = Vector2i(52, 52)
	icon_mode = ItemList.ICON_MODE_TOP
	max_text_lines = 1
	add_theme_constant_override("h_separation", 4)
	add_theme_constant_override("v_separation", 4)
	add_theme_constant_override("icon_margin", 3)
	item_selected.connect(_choose)


func _ready() -> void:
	name = "TreeFoliageShelf" if leaves else "TreeBarkShelf"
	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().filesystem_changed.connect(_refresh)


func configure(parameters: Dictionary) -> void:
	_parameters = parameters
	_refresh()


func _parameter() -> String:
	return "tree_leaf_atlas" if leaves else "tree_bark_texture"


func _refresh() -> void:
	if _parameters.is_empty():
		return
	var defaults := _parameters.duplicate()
	defaults[_parameter()] = 0
	var default_path := Surface.leaf_art_path(defaults) if leaves else Surface.bark_art_path(defaults)
	var custom_paths := Library.entries(leaves)
	if item_count == 0 or custom_paths != _custom_paths:
		clear()
		var names := LEAF_NAMES if leaves else BARK_NAMES
		for index in names.size():
			var path := default_path
			if index > 0:
				path = Surface.LEAF_ATLASES[index] if leaves else Surface.Species.BARK_ART[index - 1]
			var title: String = LEAF_DESCRIPTIONS[index] if leaves else ("Кора по породе дерева" if index == 0 else "Кора · " + names[index])
			_add_tile(index, names[index], title, load(path) as Texture2D)
		var extra := []
		for path in custom_paths:
			var texture := Library.custom_texture(path, leaves)
			if texture != null:
				extra.append({"path": path, "name": texture.resource_name, "texture": texture})
		extra.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.name.naturalnocasecmp_to(b.name) < 0)
		for entry in extra:
			_add_tile(entry.path, entry.name, entry.name, entry.texture)
		var add_icon := get_theme_icon("Add", "EditorIcons") if has_theme_icon("Add", "EditorIcons") else null
		var add_index := add_item("Добавить" if add_icon != null else "+ Добавить", add_icon)
		set_item_tooltip(add_index, "Добавить свой атлас 2×2 (PNG с прозрачностью)" if leaves else "Добавить свой рисунок коры (PNG)")
		_custom_paths = custom_paths
		_default_path = default_path
	elif _default_path != default_path:
		set_item_icon(0, _thumbnail(load(default_path) as Texture2D))
		_default_path = default_path
	_select_value(_parameters.get(_parameter(), 0))


func _add_tile(value: Variant, title: String, tooltip: String, texture: Texture2D) -> void:
	var index := add_item(title, _thumbnail(texture))
	set_item_metadata(index, value)
	set_item_tooltip(index, tooltip)


func _select_value(value: Variant) -> void:
	for index in item_count:
		var entry: Variant = get_item_metadata(index)
		if typeof(entry) == typeof(value) and entry == value:
			select(index)
			return
	select(0)


func _choose(index: int) -> void:
	var value: Variant = get_item_metadata(index)
	if value != null:
		artwork_selected.emit(value)
		return
	_select_value(_parameters.get(_parameter(), 0))
	if not Engine.is_editor_hint():
		return
	if not is_instance_valid(_file_dialog):
		_file_dialog = EditorFileDialog.new()
		_file_dialog.title = "Добавить атлас листвы 2×2 с прозрачностью" if leaves else "Добавить рисунок коры"
		_file_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
		_file_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
		_file_dialog.filters = PackedStringArray(["*.png ; PNG"])
		_file_dialog.file_selected.connect(_import_selected)
		add_child(_file_dialog)
	_file_dialog.popup_centered_ratio(0.65)


func _import_selected(path: String) -> void:
	var imported := Library.import_png(path, leaves)
	if imported.has("error"):
		var dialog := AcceptDialog.new()
		dialog.title = "Добавление текстуры"
		dialog.dialog_text = imported.error
		dialog.confirmed.connect(dialog.queue_free)
		dialog.canceled.connect(dialog.queue_free)
		add_child(dialog)
		dialog.popup_centered()
		return
	EditorFiles.request_file(imported.path)
	_refresh()
	_select_value(imported.path)
	artwork_selected.emit(imported.path)


func _thumbnail(texture: Texture2D) -> Texture2D:
	if texture == null or not leaves:
		return texture
	# The crown renderer samples a 2×2 atlas. Show the first leaf patch at tile size.
	var tile := AtlasTexture.new()
	tile.atlas = texture
	tile.region = Rect2(Vector2.ZERO, texture.get_size() * 0.5)
	tile.filter_clip = true
	return tile
