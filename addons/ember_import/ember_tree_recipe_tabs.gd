@tool
extends RefCounted

const TABS := {
	"Materials": ["Материалы", "Texture2D"],
	"Shape": ["Форма", "MeshInstance3D"],
	"Crown": ["Крона", "MultiMeshInstance3D"],
	"Branch": ["Ветвь", "Curve3D"],
}


static func field_parent(root: VBoxContainer, field: Dictionary) -> VBoxContainer:
	var group := str(field.get("group", field.get("section", "")))
	var category := "Shape"
	match group:
		"Текстуры дерева", "Кора", "Цвет листвы":
			category = "Materials"
		"Листва", "Листва и свет":
			category = "Crown"
		"Отдельная ветвь":
			category = "Branch"
	var tabs := root.get_node_or_null("TreeRecipeTabs") as TabContainer
	if tabs == null:
		tabs = TabContainer.new()
		tabs.name = "TreeRecipeTabs"
		tabs.use_hidden_tabs_for_min_size = false
		tabs.get_tab_bar().theme_type_variation = &"WorkshopSubTabBar"
		root.add_child(tabs)
	var page := tabs.get_node_or_null(category) as VBoxContainer
	if page == null:
		page = VBoxContainer.new()
		page.name = category
		page.add_theme_constant_override("separation", 6)
		tabs.add_child(page)
		var index := tabs.get_tab_idx_from_control(page)
		var caption: Array = TABS[category]
		tabs.set_tab_title(index, caption[0])
		if tabs.has_theme_icon(caption[1], "EditorIcons"):
			tabs.set_tab_icon(index, tabs.get_theme_icon(caption[1], "EditorIcons"))
	return page


static func show_branch(root: VBoxContainer) -> void:
	var tabs := root.get_node_or_null("TreeRecipeTabs") as TabContainer
	if tabs == null:
		return
	var page := tabs.get_node_or_null("Branch") as Control
	if page != null:
		tabs.current_tab = tabs.get_tab_idx_from_control(page)
