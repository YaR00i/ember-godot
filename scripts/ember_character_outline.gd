extends RefCounted
## Local authoring values for a PackedScene, shared by preview and game visuals.

const DIRECTORY := "user://animation-workshop/character-shaders"
const WIDTHS := [0.0014632, 0.000826, 0.000767, 0.0, 0.001239]
const MATERIAL_KEYS := [&"cloth", &"skin", &"skin", &"skin", &"hair"]
const LIGHTING_KEYS := [&"strand_glint_strength", &"local_band_strength", &"skin_cast_shadow_mix"]
const DEFAULTS := {
	&"width": 1.0,
	&"skin": Color(0.809468150, 0.761112180, 0.779706220),
	&"hair": Color(0.741905271, 0.701410718, 0.735356983),
	&"cloth": Color(0.679975728, 0.665185085, 0.715240884),
	&"light_color": Color.WHITE,
	&"light_response": 1.0,
	&"strand_glint_strength": 1.0,
	&"local_band_strength": 1.0,
	&"skin_cast_shadow_mix": 1.0,
}


const FINISH_KEYS := ["finish_roughness","finish_metallic","fabric_sheen"]
const FINISH_PRESETS := {
	"Лён": [0.86,0.0,0.85],
	"Сатин": [0.38,0.0,0.48],
	"Кожа": [0.50,0.0,0.03],
	"Металл": [0.30,0.92,0.0],
}


static func validated(values: Dictionary) -> Dictionary:
	var result := DEFAULTS.duplicate()
	for key in DEFAULTS:
		var value: Variant = values.get(key)
		if DEFAULTS[key] is Color:
			if value is Color and is_finite(value.r) and is_finite(value.g) and is_finite(value.b):
				result[key] = Color(clampf(value.r, 0.0, 1.0), clampf(value.g, 0.0, 1.0), clampf(value.b, 0.0, 1.0))
		elif (value is float or value is int) and is_finite(value):
			result[key] = clampf(value, 0.0, maximum(key))
	var finishes := {}
	var entries: Variant = values.get("finishes",{})
	if entries is Dictionary:
		for id in entries:
			if not id is String or id.is_empty() or not entries[id] is Dictionary: continue
			var fields := {}
			for key in FINISH_KEYS:
				var value: Variant = entries[id].get(key)
				if (value is float or value is int) and is_finite(value):
					fields[key] = clampf(value,-1.0 if key == "fabric_sheen" else 0.0,1.0)
			if not fields.is_empty(): finishes[id] = fields
	result["finishes"] = finishes
	return result


static func maximum(key: StringName) -> float:
	return 1.0 if key in LIGHTING_KEYS else 3.0


static func _section(key: StringName) -> String:
	return "lighting" if key in LIGHTING_KEYS else "outline"


static func path_for(model_path: String) -> String:
	return DIRECTORY.path_join(model_path.sha256_text() + ".cfg")


static func read(model_path: String) -> Dictionary:
	var config := ConfigFile.new()
	var values := {}
	if not model_path.is_empty() and config.load(path_for(model_path)) == OK:
		values["finishes"] = config.get_value("clothing","materials",{})
		for key in DEFAULTS:
			values[key] = config.get_value(_section(key), key, DEFAULTS[key])
	return validated(values)


static func save(model_path: String, values: Dictionary) -> Error:
	if model_path.is_empty():
		return ERR_INVALID_PARAMETER
	var error := DirAccess.make_dir_recursive_absolute(DIRECTORY)
	if error != OK:
		return error
	var config := ConfigFile.new()
	var path := path_for(model_path)
	config.load(path)
	config.set_value("character", "scene", model_path)
	var clean := validated(values)
	config.set_value("clothing","materials",clean.finishes)
	for key in DEFAULTS:
		config.set_value(_section(key), key, clean[key])
	var temporary := "%s.%s.tmp" % [path, OS.get_process_id()]
	error = config.save(temporary)
	if error == OK:
		error = DirAccess.rename_absolute(temporary, path)
	if error != OK and FileAccess.file_exists(temporary):
		DirAccess.remove_absolute(temporary)
	return error


static func linear_rgb(srgb: Color) -> Vector3:
	var color := srgb.srgb_to_linear()
	return Vector3(color.r, color.g, color.b)
