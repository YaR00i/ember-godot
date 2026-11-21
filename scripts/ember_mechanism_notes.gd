extends RefCounted
## Text and placement owned by the circuit's editor metadata.

static func errors(notes: Variant, groups: Array) -> Array[String]:
	if not notes is Array: return ["Некорректный список заметок."]
	var ids := {}
	for note in notes:
		if not note is Dictionary: return ["Некорректная заметка."]
		var id := str(note.get("id", ""))
		var text: Variant = note.get("text")
		var position: Variant = note.get("position")
		if not id.begins_with("note_") or not id.is_valid_identifier() or ids.has(id):
			return ["У заметок должны быть разные ID."]
		if not text is String or text.strip_edges().is_empty() or text.length() > 600:
			return ["Введи текст заметки до 600 символов."]
		if not position is Vector2 or not position.is_finite():
			return ["Некорректное положение заметки."]
		var group := str(note.get("group", ""))
		if not group.is_empty() and not groups.any(func(entry): return entry.id == group):
			return ["Группа заметки отсутствует в схеме."]
		ids[id] = true
	return []

static func release_from_removed_groups(document: Dictionary) -> void:
	var groups: Array = document.get("groups", [])
	for note in document.get("notes", []):
		var group := str(note.get("group", ""))
		if not group.is_empty() and not groups.any(func(entry): return entry.id == group):
			note.erase("group")

