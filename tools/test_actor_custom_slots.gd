extends SceneTree
## Native authoring controls, saved per-actor references and the gameplay rigs.
const Catalog = preload("res://addons/ember_animation/ember_animation_catalog.gd")
const Assignments = preload("res://scripts/ember_actor_animations.gd")
var errors := PackedStringArray()

class ProbePlayer extends EmberPlayer:
	var hits := 0

	func _resolve_world_strike(_direction: Vector3) -> bool:
		hits += 1
		return true

func press_primary(player: EmberPlayer) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	player._unhandled_input(press)

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)
		push_error(message)

func verify_preview(ui: Catalog, expected: PackedStringArray) -> void:
	var desk := ui._actor_desk
	desk.preview_primary.pressed.emit()
	var dialog: Catalog.SeriesPreview
	for child in ui.get_children():
		if child is Catalog.SeriesPreview and child.visible: dialog = child
	check(dialog != null, "editor opened native series preview")
	if dialog == null: return
	check(dialog.steps == expected and dialog.drawing, "preview starts with draft Kai sword draw")
	dialog.continue_window.value = 0.7
	check(desk.has_changes(), "preview window edits draft immediately")
	dialog.point.value = 60.0
	dialog.blend_time.value = 0.16
	var saw_blend := false
	var shown := PackedStringArray()
	for frame in 460:
		dialog.runtime._process_modification_with_delta(1.0 / 60.0)
		dialog._process(1.0 / 60.0)
		if not dialog.series.is_empty() and dialog.series.layer.id not in shown:
			shown.append(dialog.series.layer.id)
		if dialog.runtime.actions.size() == 2:
			var outgoing: Dictionary = dialog.runtime.actions.front()
			var incoming: Dictionary = dialog.runtime.actions.back()
			if outgoing.cancel > 0.0 and incoming.weight > 0.0 and incoming.weight < 1.0:
				saw_blend = true
				check(absf(outgoing.seconds - outgoing.clip.length * 0.6) < 0.018 and is_equal_approx(incoming.data.fade_in, 0.16), "transition follows edited point and blend")
	check(saw_blend, "observed both animated layers during preview handoff")
	check(shown == expected and dialog.status.text == "Стойка" and dialog.runtime.stance.get("id") == &"sword_held", "auto series shows both slots then held pose")
	dialog.automatic.button_pressed = false
	dialog.replay.pressed.emit()
	for frame in 180:
		dialog.runtime._process_modification_with_delta(1.0 / 60.0)
		dialog._process(1.0 / 60.0)
	check(dialog.series.is_empty(), "manual mode waits after draw")
	dialog.strike.button_down.emit()
	for frame in 240:
		dialog.runtime._process_modification_with_delta(1.0 / 60.0)
		dialog._process(1.0 / 60.0)
		if dialog.runtime.actions.is_empty(): break
	dialog._process(0.43)
	check(not dialog.series.is_empty() and dialog.status.text.begins_with("Стойка"), "extended window remains open")
	dialog.continue_window.value = 0.15
	dialog._process(0.02)
	check(dialog.series.is_empty(), "shorter live window expires without reloading")
	dialog.strike.button_down.emit()
	check(dialog.series.layer.get("id") == StringName(expected[0]), "after pause manual click starts from first")
	dialog.continue_window.value = 0.7
	dialog.point.value = 100.0
	dialog.strike.button_down.emit()
	var blended_at_end := false
	for frame in ceili(dialog.series.layer.clip.length * 60) + 20:
		dialog.runtime._process_modification_with_delta(1.0 / 60)
		dialog._process(1.0 / 60)
		if dialog.runtime.actions.size() == 2:
			var source: Dictionary = dialog.runtime.actions.front()
			if source.cancel > 0.0 and is_equal_approx(source.seconds, source.clip.length): blended_at_end = true
	check(blended_at_end, "queued click crossfades even at the last frame")
	dialog.point.value = 60.0
	dialog.get_ok_button().pressed.emit()
	check(desk.save_assignments(), "persist preview timing")


func run() -> void:
	var path := "user://slots-%d.tres" % OS.get_process_id()
	var fixture := Assignments.read()
	# Exercise creation from an unbound weapon even when the published hero has a series.
	fixture.set_primary_slot("protagonist", "sword", null)
	fixture.set_primary_slot("mira", "staff", null)
	check(fixture.save(path) == OK, "stage disposable assignments")
	ProjectSettings.set_setting("ember/animation_assignments_path", path)
	var ui := Catalog.new()
	root.add_child(ui)
	var desk := ui._actor_desk
	desk.storage_path = path
	await process_frame
	await process_frame
	var level := Node3D.new()
	root.add_child(level)
	current_scene = level
	var state := root.get_node("EmberExploreProgress") as EmberExploreState
	state.persistence_enabled = false
	check(state.reset_new_game(), "canonical equipment")
	var keys := {}
	for actor: String in ["protagonist", "mira"]:
		var weapon := "sword" if actor == "protagonist" else "staff"
		for i in desk.entity_picker.item_count:
			if desk.entity_picker.get_item_metadata(i).id == actor:
				desk.entity_picker.select(i)
				desk._choose_actor(i)
				break
		var roles := ["stance", "action", "combat"]
		if actor == "protagonist": roles.append("second")
		for role: String in roles:
			desk._open_slot_dialog()
			desk.slot_name.text = "Высокая стойка" if role == "stance" else "Жест"
			if role == "second": desk.slot_name.text = "Второй удар"
			desk.slot_role.select(1 if role == "stance" else 0)
			desk.slot_section.select(1 if role == "action" else 0)
			desk.slot_item.select(0)
			for i in desk.slot_item.item_count:
				if role != "action" and desk.slot_item.get_item_metadata(i) == weapon: desk.slot_item.select(i)
			desk.slot_dialog.get_ok_button().pressed.emit()
			var key := desk.slot
			keys[actor + role] = key
			check(not key.is_empty() and desk.has_changes() and desk.shown.is_empty(), actor + " empty slot")
			check(desk.save_assignments(), "save empty slot")
			var source := "wave" if role == "action" else weapon + "_held"
			if role == "second": source = "wave"
			if role == "combat" and weapon == "staff": source = "staff_cast"
			if role == "stance" and weapon == "staff": source = "idle"
			var other_weapon := "sword" if weapon == "staff" else "staff"
			check(desk.slots.get_item_metadata(desk.slots.get_selected_items()[0]) == key, "selected newly created slot")
			if role == "combat":
				for i in desk.slots.item_count:
					check(desk.slots.get_item_metadata(i) != keys[actor + "action"], "field slot leaked into combat filter")
			for i in desk.results.item_count:
				var row: Dictionary = desk.results.get_item_metadata(i)
				check(row.get("weapon", "") != other_weapon and not row.get("handoff", false), "library offered incompatible equipment")
				if row.library == Assignments.EQUIPMENT_LIBRARY and row.clip == source:
					desk._choose_clip(i)
					break
			check(is_instance_valid(ui._review_motion), "assigned clip preview missing")
			if is_instance_valid(ui._review_motion):
				var settings := Assignments.Action.settings(ui._review_motion.get_animation(source))
				check(settings.get("authored_slot", false) and settings.weapon == (""
					if role == "action" else weapon), actor + " preview matches slot")
			desk.assign_selected()
			check(desk.draft.choice(actor, key).get("clip") == source, actor + " assign " + role)
			desk.history.undo()
			check(desk.draft.choice(actor, key).is_empty(), "undo assignment")
			desk.history.redo()
			check(desk.save_assignments(), "save assignment")
			if role == "combat":
				check(desk.primary_weapon == weapon, "primary picker uses selected item")
				var option := -1
				for i in desk.primary_picker.item_count:
					var value = desk.primary_picker.get_item_metadata(i)
					if value == key: option = i
					check(value not in [keys[actor + "stance"], keys[actor + "action"], weapon + "_draw"], "offered ineligible slot")
				check(option >= 0, "assigned move missing from primary picker")
				if option >= 0:
					desk.primary_picker.select(option)
					desk.primary_picker.item_selected.emit(option)
					check(desk.has_changes(), "binding did not mark draft dirty")
					desk.history.undo()
					check(desk.draft.primary_slots_for(actor).get(weapon, "") != key, "undo binding")
					desk.history.redo()
					check(desk.save_assignments(), "save primary binding")
			if role == "second":
				var menu := desk.add_primary_step.get_popup()
				var option := -1
				for i in menu.item_count:
					if menu.get_item_metadata(i) == key: option = i
				check(option >= 0 and desk.add_primary_step.visible, "second attack available in series editor")
				if option >= 0:
					menu.id_pressed.emit(menu.get_item_id(option))
					var expected := PackedStringArray([keys.protagonistcombat, key])
					check(desk._primary_sequence() == expected, "append second move")
					var row := desk.primary_steps.get_child(0)
					row.get_child(2).pressed.emit()
					check(desk._primary_sequence()[0] == key, "reorder series")
					desk.history.undo()
					desk.primary_steps.get_child(0).get_child(3).pressed.emit()
					check(desk._primary_sequence().size() == 1, "remove second step")
					desk.history.undo()
					check(desk._primary_sequence() == expected, "ordered draft steps")
					verify_preview(ui, expected)
	var saved := Assignments.read(path)
	var kai_edge := str(keys.protagonistcombat) + ">" + str(keys.protagonistsecond)
	check(saved.primary_transitions_for("protagonist").sword[kai_edge] == {"phase": 0.6, "blend": 0.16, "trigger": "press"}, "preview pair settings persisted")
	var prep: String = saved.add_slot("mira", "Test staff preparation", "combat", "staff", "action")
	var prep_clip: Dictionary = saved.choice("mira", keys.miracombat).duplicate()
	prep_clip.clip = "staff_guard"
	saved.assign("mira", prep, prep_clip)
	check(saved.save(path) == OK, "save disposable Mira preparation slot")
	var civilian := "civilian/act/example"
	saved.set_primary_slot("civilian", "staff", "staff_cast")
	check(saved.has_equipment_choices(civilian) and saved.primary_slots_for(civilian).get("staff") == "staff_cast", "inherited primary action loads runtime")
	saved.set_primary_slot(civilian, "staff", "")
	check(saved.primary_slots_for(civilian).get("staff") == "", "explicit stock overrides inherited binding")
	saved.set_primary_slot(civilian, "staff", null)
	check(saved.primary_slots_for(civilian).get("staff") == "staff_cast", "restore inheritance")
	var npc_slot: String = saved.add_slot("civilian", "Оглядеться", "field", "", "action")
	var gesture: Dictionary = saved.choice("mira", keys.miraaction)
	saved.assign("civilian", npc_slot, gesture)
	check(saved.authored_slots("civilian/act/example").has(npc_slot) and Assignments.human_choice(saved, "civilian/act/example", npc_slot) == gesture, "civilian slot inheritance")
	check(not saved.authored_slots("mira").has(npc_slot), "NPC slot leaked into hero")
	check(saved.add_slot("civilian", "Оглядеться", "field", "", "action").is_empty(), "duplicate name accepted")
	for actor: String in ["protagonist", "mira"]:
		var other := "mira" if actor == "protagonist" else "protagonist"
		check(not saved.authored_slots(actor).has(keys[other + "stance"]), "slots leaked between actors")
		var player := ProbePlayer.new()
		player.tile_size = 1.0
		player.progress_state = root.get_node("EmberExploreProgress")
		level.add_child(player)
		player.set_physics_process(false)
		player.controlled_hero_id = actor
		player._refresh_active_visual()
		var rt = player._hoshi_visual.animation_runtime
		var weapon := "sword" if actor == "protagonist" else "staff"
		var key: String = keys[actor + "stance"]
		check(rt.library.has_animation(key), actor + " reload on game rig")
		check(str(rt.item_action(weapon, "held")) == weapon + "_held", "default stance changed")
		check(rt.play(keys[actor + "action"]).is_empty(), "unarmed gesture")
		rt.cancel()
		rt._process_modification_with_delta(2)
		check(not rt.set_stance(key).is_empty(), "stance needs weapon in hand")
		var ordered := PackedStringArray([keys[actor + "combat"]])
		if actor == "protagonist": ordered.append(keys.protagonistsecond)
		check(rt.bound_primary_sequence() == ordered, actor + " reload authored LMB")
		press_primary(player)
		check(rt.actions.size() == 1 and rt.actions[0].id == StringName(weapon + "_draw"), actor + " LMB draws equipped item")
		var checked_grip := false
		for n in 200:
			rt._process_modification_with_delta(1.0 / 60.0)
			if not checked_grip and rt.active_id == weapon and not rt.actions.is_empty():
				checked_grip = true
				press_primary(player)
				check(rt.actions.size() == 1 and rt.actions[0].id == StringName(weapon + "_draw"), "press during grip interrupted draw")
		check(checked_grip and rt.actions.is_empty() and player.hits == 0, "draw finished without attack")
		check(rt.set_stance(key).is_empty() and rt.stance.get("id") == StringName(key), actor + " play alternate stance")
		check(not rt.play(keys[actor + "action"]).is_empty(), "empty hands required")
		var combat: String = keys[actor + "combat"]
		var clip: Animation = rt.library.get_animation(combat)
		check(clip.loop_mode == Animation.LOOP_NONE and Assignments.Action.settings(clip).section == "combat", "combat role and section")
		if actor == "protagonist":
			var hit := clip.duplicate() as Animation
			hit.add_marker(&"impact", hit.length * 0.5)
			check(Assignments.configure_authored_clip(hit, saved.authored_slots(actor)[combat], rt.profile, rt.get_skeleton()).is_empty() and Assignments.Action.settings(hit).slot == "strike", "authored impact preserved")
			rt.library.remove_animation(combat)
			rt.library.add_animation(combat, hit)
			var second := hit.duplicate() as Animation
			check(Assignments.configure_authored_clip(second, saved.authored_slots(actor)[keys.protagonistsecond], rt.profile, rt.get_skeleton()).is_empty(), "configure second impact")
			rt.library.remove_animation(keys.protagonistsecond)
			rt.library.add_animation(keys.protagonistsecond, second)
		press_primary(player)
		check(rt.actions.size() == 1 and rt.actions[0].id == StringName(combat), actor + " next LMB plays bound move")
		if actor == "protagonist":
			# No further click. The held stance survives and an expired series starts at step one.
			for n in 200:
				rt._process_modification_with_delta(1.0 / 60.0)
				player._update_primary_series(1.0 / 60.0)
			check(rt.actions.is_empty() and player.hits == 1 and rt.stance.id == StringName(key), "idle after one hit")
			press_primary(player)
			check(rt.actions.size() == 1 and rt.actions[0].id == StringName(combat), "pause reset to first hit")
			press_primary(player)
			press_primary(player)
			check(rt.actions.size() == 1 and player.hits == 1, "buffer without interrupting or duplicating first hit")
			var saw_second := false
			for n in 240:
				rt._process_modification_with_delta(1.0 / 60.0)
				player._update_primary_series(1.0 / 60.0)
				if not rt.actions.is_empty() and rt.actions[0].id == StringName(keys.protagonistsecond): saw_second = true
			check(saw_second and player.hits == 3 and rt.actions.is_empty() and rt.stance.id == StringName(key), "second hit once and return to held stance")
			press_primary(player)
			for n in 240:
				if rt.actions.is_empty(): break
				rt._process_modification_with_delta(1.0 / 60.0)
				player._update_primary_series(1.0 / 60.0)
			player._update_primary_series(0.43)
			press_primary(player)
			check(rt.actions.size() == 1 and rt.actions[0].id == StringName(keys.protagonistsecond), "late follow-up inside grace window")
			rt.cancel()
			player._update_primary_series(0.0)
			check(player._primary_series.is_empty(), "cancelled attack clears continuation")
			for n in 200: rt._process_modification_with_delta(1.0 / 60.0)
			press_primary(player)
			press_primary(player)
			rt.sync_equipment("", {})
			player._update_primary_series(0.0)
			check(player._primary_series.is_empty() and rt.active_id.is_empty(), "unequip drops buffered attack")
		else:
			press_primary(player)
			for n in 200: rt._process_modification_with_delta(1.0 / 60.0)
		if actor == "mira": check(player._hoshi_visual._spell_released and not player._staff_shot_pending, "bound staff spell fired")
		if actor == "mira":
			# Exercise a second binding on the real rig; the production cast stays single-click.
			saved.set_primary_slot(actor, weapon, PackedStringArray([prep, combat]))
			saved.set_primary_transition(actor, weapon, prep + ">" + combat, {"phase": 1.0, "blend": 0.12, "trigger": "release"})
			rt.primary_slots = saved.primary_slots_for(actor)
			rt.primary_transitions = saved.primary_transitions_for(actor)
			check(rt.bound_primary_sequence() == PackedStringArray([prep, combat]), "staff phase sequence eligible")
			var impacts: Array = []
			rt.marker_reached.connect(func(marker, action):
				if marker == &"impact": impacts.append(action))
			for early in [false, true]:
				# Frames above advance simulation time while the field cooldown uses wall time.
				player._next_world_strike_ms = 0
				press_primary(player)
				check(player._primary_series.waits_for_release(), "staff preparation started")
				var release := InputEventMouseButton.new()
				release.button_index = MOUSE_BUTTON_LEFT
				if early: player._input(release)
				else:
					for frame in ceili((rt.library.get_animation(prep).length + 1.0) * 60):
						rt._process_modification_with_delta(1.0 / 60)
						player._update_primary_series(1.0 / 60)
					check(rt.actions.size() == 1 and is_equal_approx(rt.actions[0].seconds, rt.actions[0].clip.length) and impacts.is_empty() and not player._staff_shot_pending, "held preparation waits at end without spell")
					player._input(release)
				var mixed := false
				for frame in ceili((rt.library.get_animation(prep).length + clip.length + 1.0) * 60):
					rt._process_modification_with_delta(1.0 / 60)
					player._update_primary_series(1.0 / 60)
					if rt.actions.size() == 2 and rt.actions.back().weight > 0.0: mixed = true
				check(mixed and impacts == [StringName(combat)] and rt.actions.is_empty() and player._primary_series.is_empty() and not player._staff_shot_pending, "staff prep to cast once, including early release")
				impacts.clear()
		rt.primary_slots[weapon] = "obsolete_slot"
		check(rt.bound_primary_sequence().is_empty(), "missing binding falls back to stock")
		if actor == "mira": check(clip.has_marker(&"impact") and rt.item_action("staff", "cast") == &"staff_cast", "cast marker / stock dispatch")
		player.free()
	ui.free()
	DirAccess.remove_absolute(path)
	print("ACTOR_CUSTOM_SLOTS ", "PASS" if errors.is_empty() else "FAIL", " ", errors)
	quit(0 if errors.is_empty() else 1)
