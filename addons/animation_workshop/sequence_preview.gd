@tool
extends VBoxContainer

const Profile = preload("profile.gd")
const ReviewSet = preload("review_set.gd")
const LIBRARY := &"workshop_sequence"
const MASKS := {"all": "Всё тело", "legs": "Ноги", "hips_legs": "Таз и ноги", "upper": "Верх тела"}

signal play_requested(wait_for_release: bool, skip_selected: bool)
signal stop_requested
signal add_requested
signal replace_requested

var entries: Array[Dictionary] = []
var transport: HFlowContainer
var _active_entries: Array[Dictionary] = []
var clips: ItemList
var duration: SpinBox
var blend: SpinBox
var entry_phase: SpinBox
var exit_phase: SpinBox
var mask: OptionButton
var release_button: Button
var playback_status: Label
var playing: AnimationPlayer
var current_index := -1
var _showing_values := false
var _waiting_for_release := false
var _prepared: Array[Animation] = []
var _skeleton: Skeleton3D
var _rig: Dictionary
var _path: NodePath
var _exit_time := 0.0
var _scrub_paused := false
var _source_animation := &""


func _ready() -> void:
	transport = HFlowContainer.new()
	add_child(transport)
	_button(transport, "Добавить клип", func() -> void: add_requested.emit())
	_button(transport, "Заменить строку", func() -> void: replace_requested.emit())
	_button(transport, "Проиграть", func() -> void: play_requested.emit(false, false))
	var skip := _button(transport, "Без выбранной", func() -> void: play_requested.emit(false, true))
	skip.tooltip_text = "Разово пропустить выбранный промежуточный клип, сохранив очередь и настройки."
	_button(transport, "Бежать до отпускания", func() -> void: play_requested.emit(true, false))
	release_button = _button(transport, "Отпустить ввод", release_input)
	release_button.disabled = true
	_button(transport, "Стоп", func() -> void: stop_requested.emit())
	playback_status = Label.new()
	transport.add_child(playback_status)
	clips = ItemList.new()
	clips.custom_minimum_size.y = 78
	add_child(clips)
	clips.item_selected.connect(_select)
	var row := HFlowContainer.new()
	add_child(row)
	_button(row, "Выше", func() -> void: _move(-1))
	_button(row, "Ниже", func() -> void: _move(1))
	_button(row, "Убрать", _remove)
	entry_phase = _number(row, "Вход, %", 100, 1)
	entry_phase.tooltip_text = "С какой фазы начать выбранный клип"
	exit_phase = _number(row, "Выход, %", 100, 1)
	exit_phase.tooltip_text = "На какой фазе уйти из этого клипа при автоматическом проигрывании"
	duration = _number(row, "Лимит, с", 120)
	duration.tooltip_text = "0 — проиграть до фазы выхода"
	blend = _number(row, "Смешивание, с", 2)
	mask = OptionButton.new()
	for id: String in MASKS:
		mask.add_item(MASKS[id])
		mask.set_item_metadata(mask.item_count - 1, id)
	mask.tooltip_text = "Какие кости берёт новый клип. Остальные удерживают предыдущую позу."
	row.add_child(mask)
	entry_phase.value_changed.connect(_set_value.bind("entry_phase"))
	exit_phase.value_changed.connect(_set_value.bind("exit_phase"))
	duration.value_changed.connect(_set_value.bind("duration"))
	blend.value_changed.connect(_set_value.bind("blend"))
	mask.item_selected.connect(func(index: int) -> void: _set_value(mask.get_item_metadata(index), "mask"))


func _button(row: Control, caption: String, callback: Callable) -> Button:
	var control := Button.new()
	control.text = caption
	control.pressed.connect(callback)
	row.add_child(control)
	return control


func _number(row: Control, caption: String, maximum: float, step := 0.01) -> SpinBox:
	var field := HBoxContainer.new()
	row.add_child(field)
	var label := Label.new()
	label.text = caption
	field.add_child(label)
	var control := SpinBox.new()
	control.max_value = maximum
	control.step = step
	control.custom_minimum_size.x = 62
	field.add_child(control)
	return control


func append_clip(clip: Animation, title: String, scene_path: String, skeleton_path: NodePath, source := "") -> void:
	entries.append({"clip": clip.duplicate(), "title": title, "scene": scene_path,
		"path": skeleton_path, "source": source, "duration": 0.0, "blend": 0.15, "entry_phase": 0.0,
		"exit_phase": 100.0, "mask": "all"})
	_refresh(entries.size() - 1)


func replace_clip(clip: Animation, title: String, scene_path: String, skeleton_path: NodePath, source := "") -> bool:
	var index := _index()
	if index < 0: return false
	stop_playback()
	entries[index].merge({"clip": clip.duplicate(), "title": title, "scene": scene_path,
		"path": skeleton_path, "source": source}, true)
	_refresh(index)
	return true


func play_on(motion: AnimationPlayer, skeleton: Skeleton3D, scene_path: String, wait_for_release := false, skip_selected := false) -> String:
	if entries.is_empty() or (wait_for_release and entries.size() < 2):
		return "Добавь бег и остановку." if wait_for_release else "Добавь клипы в очередь."
	if not is_instance_valid(motion) or not is_instance_valid(skeleton):
		return "Открой библиотеку и выбери модель."
	for control in [duration, blend, entry_phase, exit_phase]: control.apply()
	var rows := entries.duplicate(true)
	if skip_selected:
		var index := _index()
		if index <= 0 or index >= rows.size() - 1: return "Выбери промежуточный клип, который нужно пропустить."
		rows.remove_at(index)
	var root := motion.get_node(motion.root_node)
	var target_path := root.get_path_to(skeleton)
	var prepared: Array[Animation] = []
	for entry in rows:
		var clip := _clip_for(entry, skeleton, scene_path, target_path)
		if clip == null or clip.length <= 0.0:
			return "Клип «%s» несовместим с выбранным скелетом." % entry.title
		if entry.entry_phase >= entry.exit_phase:
			return "В «%s» фаза выхода должна быть после фазы входа." % entry.title
		# Game clips can animate props absent from the currently previewed model.
		for track in range(clip.get_track_count() - 1, -1, -1):
			var node_path := clip.track_get_path(track).get_concatenated_names()
			if not node_path.is_empty() and root.get_node_or_null(NodePath(node_path)) == null:
				clip.remove_track(track)
		prepared.append(clip)
	stop_playback()
	playing = motion
	_source_animation = motion.assigned_animation
	_skeleton = skeleton
	preload("humanoid_clavicles.gd").install(skeleton)
	_path = target_path
	_rig = Profile.describe_rig(skeleton)
	_prepared = prepared
	_active_entries = rows
	_waiting_for_release = wait_for_release
	release_button.disabled = not wait_for_release
	motion.add_animation_library(LIBRARY, AnimationLibrary.new())
	_start(0)
	return ""


func release_input() -> void:
	if not _waiting_for_release or not is_instance_valid(playing): return
	_waiting_for_release = false
	release_button.disabled = true
	_start(1)


func _start(index: int) -> void:
	_scrub_paused = false
	var entry := _active_entries[index]
	var clip := _prepared[index].duplicate() as Animation
	var begin: float = clip.length * entry.entry_phase / 100.0
	_exit_time = clip.length * entry.exit_phase / 100.0
	if entry.duration > 0.0:
		_exit_time = minf(_exit_time, begin + entry.duration)
	if index > 0:
		_align_incoming_pose(clip, begin, entry.mask)
	clip.loop_mode = Animation.LOOP_LINEAR if _waiting_for_release else Animation.LOOP_NONE
	var library := playing.get_animation_library(LIBRARY)
	library.add_animation(StringName(str(index)), clip)
	var id := _animation(index)
	var fade := minf(entry.blend, _exit_time - begin) if index > 0 else 0.0
	if index > 0:
		playing.set_blend_time(_animation(index - 1), id, fade)
	current_index = index
	playing.play(id, fade)
	# Deferred evaluation retains AnimationPlayer's outgoing fade. The target
	# begins at the requested phase on the next animation tick.
	playing.seek(begin, false)


func _align_incoming_pose(clip: Animation, begin: float, mask_id: String) -> void:
	var rig_roles: Dictionary = _rig.roles
	var hips := String(rig_roles.get("hips", ""))
	var preserved := mask_id != "all"
	var included := PackedStringArray(_rig.groups.get("legs" if mask_id == "hips_legs" else mask_id, []))
	if mask_id == "hips_legs": included.append(hips)
	for track in range(clip.get_track_count() - 1, -1, -1):
		var path := clip.track_get_path(track)
		if path.get_subname_count() != 1 or path.get_concatenated_names() != String(_path): continue
		var bone := String(path.get_subname(0))
		if preserved and bone not in included:
			clip.remove_track(track)
	# A missing track defaults to rest in the mixer. Explicitly carry the
	# outgoing pose for excluded bones, including tracks missing in the new pack.
	if preserved:
		for bone in _skeleton.get_bone_count():
			var name := _skeleton.get_bone_name(bone)
			if String(name) not in included:
				_hold_bone(clip, bone, NodePath("%s:%s" % [_path, name]))
	if preserved and hips not in included: return
	var hips_bone := _skeleton.find_bone(hips)
	var root_track := clip.find_track(NodePath("%s:%s" % [_path, hips]), Animation.TYPE_POSITION_3D)
	if hips_bone < 0: return
	if root_track < 0:
		_hold_channel(clip, NodePath("%s:%s" % [_path, hips]), Animation.TYPE_POSITION_3D,
			_skeleton.get_bone_pose_position(hips_bone))
		return
	var offset := (_skeleton.get_bone_pose_position(hips_bone) -
		clip.position_track_interpolate(root_track, begin)).slide(Vector3.UP)
	for key in clip.track_get_key_count(root_track):
		var sample: Vector3 = clip.track_get_key_value(root_track, key)
		clip.track_set_key_value(root_track, key, sample + offset)


func _hold_bone(clip: Animation, bone: int, path: NodePath) -> void:
	_hold_channel(clip, path, Animation.TYPE_POSITION_3D, _skeleton.get_bone_pose_position(bone))
	_hold_channel(clip, path, Animation.TYPE_ROTATION_3D, _skeleton.get_bone_pose_rotation(bone))
	_hold_channel(clip, path, Animation.TYPE_SCALE_3D, _skeleton.get_bone_pose_scale(bone))


func _hold_channel(clip: Animation, path: NodePath, kind: Animation.TrackType, value: Variant) -> void:
	var track := clip.add_track(kind)
	clip.track_set_path(track, path)
	clip.track_insert_key(track, 0.0, value)


func _process(_delta: float) -> void:
	if not is_instance_valid(playing) or current_index < 0: return
	if playing.assigned_animation != _animation(current_index):
		stop_playback()
		return
	var phase := playing.current_animation_position / maxf(0.001, _prepared[current_index].length)
	playback_status.text = "%s · %.0f%%" % [_active_entries[current_index].title, phase * 100.0]
	if _scrub_paused or _waiting_for_release or playing.current_animation_position + 0.0001 < _exit_time: return
	if current_index + 1 < _prepared.size():
		_start(current_index + 1)
	elif playing.is_playing():
		playing.pause()


func toggle_pause() -> bool:
	if not is_instance_valid(playing) or current_index < 0:
		return false
	if not _waiting_for_release and current_index == _prepared.size() - 1 and playing.current_animation_position >= _exit_time:
		return false
	_scrub_paused = playing.is_playing()
	if _scrub_paused: playing.pause()
	else: playing.play()
	return true


func scrub(time: float) -> void:
	if not is_instance_valid(playing) or current_index < 0:
		return
	_scrub_paused = true
	playing.pause()
	playing.seek(clampf(time, 0.0, _prepared[current_index].length), true)


func stop_playback() -> void:
	_scrub_paused = false
	_waiting_for_release = false
	release_button.disabled = true
	playback_status.text = ""
	current_index = -1
	_prepared.clear()
	_active_entries.clear()
	if not is_instance_valid(playing): return
	var prior := playing
	playing = null
	if String(prior.assigned_animation).begins_with(String(LIBRARY) + "/"):
		prior.clear_queue()
		prior.stop()
		if prior.has_animation(_source_animation): prior.assigned_animation = _source_animation
	if prior.has_animation_library(LIBRARY):
		prior.remove_animation_library(LIBRARY)


func _clip_for(entry: Dictionary, target: Skeleton3D, scene_path: String, target_path: NodePath) -> Animation:
	var clip: Animation = entry.clip
	if entry.scene == scene_path and entry.path == target_path: return clip.duplicate()
	var packed := load(entry.scene) as PackedScene
	if packed == null: return null
	var model := packed.instantiate()
	var source := ReviewSet.skeleton_in(model)
	var adapted := ReviewSet._adapt_clip(clip, source, target, entry.path, target_path) if source != null else null
	model.free()
	return adapted


func _animation(index: int) -> StringName:
	return StringName("%s/%d" % [LIBRARY, index])


func _index() -> int:
	var selected := clips.get_selected_items()
	return selected[0] if not selected.is_empty() else -1


func _select(index: int) -> void:
	_showing_values = true
	var entry := entries[index]
	for pair in [[duration, entry.duration], [blend, entry.blend], [entry_phase, entry.entry_phase], [exit_phase, entry.exit_phase]]:
		var control: SpinBox = pair[0]
		control.value = pair[1]
		control.get_line_edit().text = str(control.value)
	mask.select(MASKS.keys().find(entry.mask))
	_showing_values = false


func _set_value(value: Variant, field: String) -> void:
	if _showing_values: return
	var index := _index()
	if index >= 0:
		entries[index][field] = value


func _refresh(index: int) -> void:
	clips.clear()
	for entry in entries:
		var source: String = entry.get("source", "")
		clips.add_item(entry.title if source.is_empty() else ("%s  ·  %s" % [entry.title, source]))
	if index >= 0 and index < clips.item_count:
		clips.select(index)
		_select(index)


func _move(offset: int) -> void:
	var index := _index()
	var target := index + offset
	if index < 0 or target < 0 or target >= entries.size(): return
	stop_playback()
	var entry := entries.pop_at(index)
	entries.insert(target, entry)
	_refresh(target)


func _remove() -> void:
	var index := _index()
	if index < 0: return
	stop_playback()
	entries.remove_at(index)
	_refresh(mini(index, entries.size() - 1))

