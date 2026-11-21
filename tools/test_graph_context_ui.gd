extends SceneTree
## Context chrome only. Catalogs are read; no Resource, scene or user save is written.
const Workspace = preload("res://addons/ember_import/ember_graph_workspace.gd")
var errors: Array[String] = []

func _initialize() -> void: run.call_deferred()
func check(value: bool, message: String) -> void:
	if not value: errors.append(message)
func frames(count := 8) -> void:
	for i in count: await process_frame

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(1280, 750)
	var host := Control.new(); host.position = Vector2(358, 50); host.size = Vector2(1280, 650); root.add_child(host)
	var w := Workspace.new(); w.configure(null); host.add_child(w)
	await frames()
	for kind in ["action", "dialogue", "quest", "combat_content", "systems", "loot", "voxel_sculpt", "dialogue", "combat_content", "action"]:
		w._apply_navigation(kind, "")
		await frames()
		var graph_mode: bool = kind in ["action", "dialogue", "quest"]
		for control in [w._graph_save_button, w._draft_undo_button, w._draft_redo_button, w._secondary_tools_button, w._graph_delete_button, w._arrange_button]:
			check(control.visible == graph_mode, "%s: foreign or missing command %s" % [kind, control.name])
		check(w._quest_event_button.visible == (kind in ["action", "dialogue"]), kind + ": wrong quest-event command")
		check(w.find_child("GraphToolRow", true, false).visible == graph_mode, kind + ": wrong tool row")
		check(w.find_child("GraphStatusRow", true, false).visible == (graph_mode or kind == "voxel_sculpt"), kind + ": redundant graph status row")
		check(w.find_child("CreateStoryScene", true, false).visible == graph_mode, kind + ": wrong story creation command")
		if kind == "dialogue":
			w._show_secondary_tools()
			check(w._secondary_tools_popup.visible, "dialogue overflow cannot open")
		elif not graph_mode:
			check(not w._secondary_tools_popup.visible, kind + ": stale graph popup survives navigation")
	w._apply_navigation("loot", "")
	await frames()
	var loot := w._loot_workspace
	var loot_pages := loot.find_child("CombatLootCompactPages", true, false) as TabContainer
	check(loot_pages != null and loot_pages.visible, "compact loot table remains clipped in two columns")
	if loot_pages != null:
		var table_id: String = loot._selected_id
		loot._on_item_selected(0)
		check(loot_pages.current_tab == 1 and loot._selected_id == table_id, "loot catalog/card navigation changes the selected resource")
		root.size = Vector2i(2560, 1400); host.size = Vector2(1980, 1300)
		await frames()
		check(not loot_pages.visible and loot._library.get_parent() == loot, "wide loot split does not restore")
		root.size = Vector2i(1280, 750); host.size = Vector2(1280, 650)
		await frames()
		check(loot_pages.visible and loot_pages.current_tab == 1, "compact loot table loses the active page")
	var body := w.find_child("GraphWorkspaceContent", true, false) as Control
	check(body != null, "workspace content has no bounded owner")
	if body != null: check(body.get_global_rect().end.x <= root.size.x + 1, "content escapes the visible window")
	w._apply_navigation("combat_content", "combat_library")
	await frames()
	var combat := w._combat_content_workspace
	var pages := combat.find_child("CombatContentCompactPages", true, false) as TabContainer
	check(pages != null and pages.visible, "compact combat library has no reachable catalog/card pages")
	if pages != null:
		pages.current_tab = 0
		combat.refresh(); await frames()
		check(pages.current_tab == 0, "catalog refresh steals the active compact page")
		combat._on_item_selected()
		check(pages.current_tab == 1, "catalog selection does not reveal its card")
		root.size = Vector2i(2560, 1400); host.size = Vector2(1980, 1300)
		await frames()
		check(not pages.visible, "wide combat view does not restore both panels")
		root.size = Vector2i(1280, 750); host.size = Vector2(1280, 650)
		await frames()
		check(pages.visible and pages.current_tab == 1, "compact card page selection is lost on resize")
	host.queue_free(); await frames()
	print("GRAPH_CONTEXT_UI ", "PASS" if errors.is_empty() else "FAIL", " ", errors)
	quit(0 if errors.is_empty() else 1)
