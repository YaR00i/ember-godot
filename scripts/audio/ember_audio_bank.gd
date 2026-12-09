extends Resource
## The runtime bank and the workshop use this same serializable data.

signal changed_live

const BANK_PATH := "res://content/audio/ember_audio_bank.tres"
const AUTHOR_PATH := "user://ember_audio/bank.json"
const LIBRARY := "user://ember_audio/library/"
const FORMATS := ["wav", "ogg", "mp3"]
const MAX_FILE := 32 * 1024 * 1024
const BUSES := ["Master", "Music", "Ambience", "IslandFoley", "Footsteps", "Cloth", "Equipment",
	"Vegetation", "Water", "World Objects", "Fishing", "Combat", "Magic", "UI", "Voice", "IslandWoodRoom"]

const EVENT_DEFAULT := {"name": "", "description": "", "category": "IslandFoley", "bus": "IslandFoley",
	"gain": -16.0, "gain_random": 0.6, "pitch": 1.0, "pitch_random": 0.035,
	"start": 0.0, "end": 0.0, "delay": 0.0, "fade_in": 0.0, "fade_out": 0.02,
	"loop": false, "polyphony": 4, "priority": 5, "interval": 0.045, "no_repeat": true,
	"fallback": "", "spatial": true, "attenuation": 0, "unit_size": 2.4, "distance": 15.0, "pan": 0.85,
	"cone": 180.0, "cone_db": -10.0, "lowpass": 5800.0, "filter_db": -10.0,
	"reverb": true, "occlusion": false, "force_gain": 7.0, "force_pitch": 0.08,
	"speed_gain": 2.0, "speed_pitch": 0.04, "variants": []}
const VARIANT_DEFAULT := {"path": "", "gain": 0.0, "weight": 1.0, "source": "", "license": "",
	"start": 0.0, "end": 0.0}
const PLACEMENT_DEFAULT := {"name": "", "kind": "emitter", "event": "", "position": [0.0, 0.0, 0.0],
	"radius": 4.0, "gain": 0.0, "yaw": 0.0, "density": 1.0, "wet": 0.55}
const PROFILE_DEFAULT := {"gain": 0.0, "pitch": 1.0, "weight": 1.0, "shoe": "soft",
	"cloth": "motion.cloth", "equipment": "", "companion_gain": -7.0, "curve": 1.35}

@export var payload: Dictionary = {}
var baseline: Dictionary = {}
var saved: Dictionary = {}
var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
var _last_key := ""
var _last_edit := 0


static func open(path := AUTHOR_PATH) -> Resource:
	var template := load(BANK_PATH) as Resource
	var bank: Resource = template.duplicate(true)
	bank.baseline = bank.payload.duplicate(true)
	var current := FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	if not current.is_empty():
		var parsed: Variant = JSON.parse_string(current)
		if bank.valid(parsed): bank.payload = bank.baseline.merged(parsed, true)
	bank.saved = bank.payload.duplicate(true)
	return bank


func valid(value: Variant) -> bool:
	if not value is Dictionary or value.get("version") != 1: return false
	for key in ["events", "surfaces", "profiles", "maps", "mix", "bindings", "listener"]:
		if not value.get(key) is Dictionary: return false
	for id: Variant in value.get("events", {}):
		var row: Variant = value.events[id]
		if not row is Dictionary or not _check_fields(row, EVENT_DEFAULT): return false
		for take: Variant in row.get("variants", []):
			if not take is Dictionary or not _check_fields(take, VARIANT_DEFAULT): return false
			var path := str(take.get("path", ""))
			if not path.begins_with("res://") and not path.begins_with(LIBRARY): return false
			if ".." in str(take.path).split("/"): return false
	for section: String in ["surfaces", "bindings"]:
		for id: Variant in value[section].values():
			if not id is String: return false
	for profile: Variant in value.profiles.values():
		if not profile is Dictionary or not _check_fields(profile, PROFILE_DEFAULT): return false
	for mix: Variant in value.mix.values():
		if not mix is Dictionary or not _check_fields(mix, {"db": 0.0, "mute": false, "solo": false}): return false
	if not _check_fields(value.listener, {"mode": "", "offset": 0.0, "height": 0.0, "max_offset": 0.0}): return false
	for map_id: Variant in value.maps:
		if not value.maps[map_id] is Array: return false
		for point: Variant in value.maps[map_id]:
			if not point is Dictionary or not _check_fields(point, PLACEMENT_DEFAULT) or not point.has("position") or point.position.size() != 3: return false
			for axis: Variant in point.position:
				if not (axis is float or axis is int) or not is_finite(float(axis)): return false
	return true


static func _check_fields(row: Dictionary, defaults: Dictionary) -> bool:
	for key: String in defaults:
		if not row.has(key): continue
		var setting: Variant = row[key]
		var model: Variant = defaults[key]
		if model is float or model is int:
			if not (setting is float or setting is int) or not is_finite(float(setting)): return false
		elif typeof(setting) != typeof(model):
			return false
	return true


func event(id: String) -> Dictionary:
	return EVENT_DEFAULT.merged(payload.events.get(id, {}), true)


func profile(id: String) -> Dictionary:
	return PROFILE_DEFAULT.merged(payload.profiles.get(id, {}), true)


func attach_map(map_id: String, authored: Array) -> void:
	baseline.maps[map_id] = authored.duplicate(true)
	if not payload.maps.has(map_id): payload.maps[map_id] = authored.duplicate(true)
	if not saved.maps.has(map_id): saved.maps[map_id] = authored.duplicate(true)


func placement(map_id: String, index: int) -> Dictionary:
	return PLACEMENT_DEFAULT.merged(payload.maps.get(map_id, [])[index], true)


func foot_event(surface: String, shoe: String) -> String:
	return str(payload.surfaces.get(surface + ":" + shoe, payload.surfaces.get(surface, "step.stone")))


func change(section: String, id: String, key: String, value: Variant, variant := -1) -> void:
	var address := "%s/%s/%s/%s" % [section, id, key, variant]
	var row: Dictionary = {} if section == "maps" else payload[section].get(id, {}).duplicate(true) if section in ["events", "profiles", "mix"] else payload[section].duplicate(true)
	if section == "maps":
		var rows: Array = payload.maps.get(id, []).duplicate(true)
		if variant < 0 or variant >= rows.size() or rows[variant].get(key) == value: return
		_remember(address)
		rows[variant][key] = value
		payload.maps[id] = rows
	elif variant >= 0:
		var takes: Array = row.get("variants", [])
		if variant >= takes.size() or takes[variant].get(key) == value: return
		_remember(address)
		takes[variant][key] = value
		payload[section][id] = row
	elif row.get(key) != value:
		_remember(address)
		row[key] = value
		if section in ["events", "profiles", "mix"]: payload[section][id] = row
		else: payload[section] = row
	else:
		return
	changed_live.emit()


func replace(section: String, id: String, value: Variant) -> void:
	_remember("")
	payload[section][id] = value
	changed_live.emit()


func clear_parameter(section: String, id: String, key: String, variant := -1) -> void:
	var fallback: Variant
	match section:
		"events":
			if variant >= 0:
				var previous: Array = baseline.events.get(id, {}).get("variants", [])
				fallback = previous[variant].get(key, VARIANT_DEFAULT.get(key)) if variant < previous.size() else VARIANT_DEFAULT.get(key)
			else: fallback = baseline.events.get(id, {}).get(key, EVENT_DEFAULT.get(key))
		"profiles": fallback = baseline.profiles.get(id, {}).get(key, PROFILE_DEFAULT.get(key))
		"maps":
			var authored: Array = baseline.maps.get(id, [])
			fallback = authored[variant].get(key, PLACEMENT_DEFAULT.get(key)) if variant >= 0 and variant < authored.size() else PLACEMENT_DEFAULT.get(key)
		_: fallback = baseline[section].get(key, 0.0)
	if fallback != null: change(section, id, key, fallback, variant)


func add_event(from := "") -> String:
	var id := "custom.%s" % Time.get_ticks_usec()
	var row := event(from).duplicate(true)
	row.name = "Новое событие" if from.is_empty() else str(row.name) + " · копия"
	replace("events", id, row)
	return id


func _remember(key: String) -> void:
	var now := Time.get_ticks_msec()
	if key.is_empty() or key != _last_key or now - _last_edit > 450:
		_undo.append(payload.duplicate(true))
		if _undo.size() > 35: _undo.pop_front()
	_redo.clear()
	_last_edit = now
	_last_key = key


func undo(redo := false) -> bool:
	var from := _redo if redo else _undo
	var to := _undo if redo else _redo
	if from.is_empty(): return false
	to.append(payload.duplicate(true))
	payload = from.pop_back()
	_last_key = ""
	changed_live.emit()
	return true


func discard() -> void:
	_remember("")
	payload = saved.duplicate(true)
	changed_live.emit()


func save(path := AUTHOR_PATH) -> Error:
	var error := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if error != OK: return error
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null: return FileAccess.get_open_error()
	var stock := payload.duplicate(true)
	for map: String in baseline.maps:
		if stock.maps.get(map) == baseline.maps[map]: stock.maps.erase(map)
	file.store_string(JSON.stringify(stock, "\t"))
	file.close()
	error = DirAccess.rename_absolute(path + ".tmp", path)
	if error == OK: saved = payload.duplicate(true)
	return error


static func stream(path: String) -> AudioStream:
	if path.is_empty(): return null
	if path.begins_with("res://") and ResourceLoader.exists(path):
		return load(path) as AudioStream
	if not FileAccess.file_exists(path): return null
	match path.get_extension().to_lower():
		"wav": return AudioStreamWAV.load_from_file(path)
		"ogg": return AudioStreamOggVorbis.load_from_file(path)
		"mp3": return AudioStreamMP3.load_from_file(path)
	return null


func import_clip(path: String, origin := "", license := "") -> Dictionary:
	var format := path.get_extension().to_lower()
	var file := FileAccess.open(path, FileAccess.READ)
	if format not in FORMATS or file == null or file.get_length() > MAX_FILE or stream(path) == null: return {}
	file.close()
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty(): return {}
	var destination := LIBRARY + FileAccess.get_sha256(path) + "." + format
	if not _write_asset(destination, bytes): return {}
	return VARIANT_DEFAULT.merged({"path": destination, "source": origin if not origin.is_empty() else path.get_file(), "license": license}, true)


func export_archive(path: String) -> Error:
	var archive := ZIPPacker.new()
	var result := archive.open(path)
	if result != OK: return result
	archive.start_file("bank.json")
	archive.write_file(JSON.stringify(payload, "\t").to_utf8_buffer())
	archive.close_file()
	var included := {}
	for event_data: Dictionary in payload.events.values():
		for take: Dictionary in event_data.get("variants", []):
			var asset := str(take.get("path", ""))
			if not asset.begins_with(LIBRARY) or included.has(asset): continue
			if not FileAccess.file_exists(asset):
				archive.close()
				return ERR_FILE_NOT_FOUND
			included[asset] = true
			archive.start_file("library/" + asset.get_file())
			archive.write_file(FileAccess.get_file_as_bytes(asset))
			archive.close_file()
	return archive.close()


func import_archive(path: String) -> Error:
	var reader := ZIPReader.new()
	var error := reader.open(path)
	if error != OK: return error
	var manifest := reader.read_file("bank.json")
	if manifest.size() > 4000000: return ERR_INVALID_DATA
	var data: Variant = JSON.parse_string(manifest.get_string_from_utf8())
	if not valid(data): return ERR_INVALID_DATA
	for item: Dictionary in data.events.values():
		for take: Dictionary in item.get("variants", []):
			var asset := str(take.path)
			if not asset.begins_with(LIBRARY): continue
			if asset != LIBRARY + asset.get_file() or asset.get_extension() not in FORMATS: return ERR_INVALID_DATA
			var bytes := reader.read_file("library/" + asset.get_file())
			if bytes.is_empty() or bytes.size() > MAX_FILE or not _write_asset(asset, bytes): return ERR_INVALID_DATA
			if stream(asset) == null: return ERR_FILE_CORRUPT
	_remember("")
	payload = baseline.merged(data, true)
	changed_live.emit()
	return OK


static func _write_asset(path: String, bytes: PackedByteArray) -> bool:
	if FileAccess.file_exists(path): return true
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK: return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null: return false
	file.store_buffer(bytes)
	file.close()
	return true
