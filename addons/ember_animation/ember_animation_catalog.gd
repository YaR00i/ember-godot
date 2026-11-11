@tool
extends "res://addons/animation_workshop/catalog.gd"
## Ember entry; authoring and saved data live in the portable workshop.

func _ready() -> void:
	var skin = preload("res://addons/ember_import/ember_voxel_workshop_theme.gd")
	theme = skin.build(EditorInterface.get_editor_theme())
	ui_scale = EditorInterface.get_editor_scale()
	super._ready()
	_apply_button.theme_type_variation = &"WorkshopPrimaryButton"
	_save_button.theme_type_variation = &"WorkshopPrimaryButton"
	get_viewport().size_changed.connect(_queue_layout)
	visibility_changed.connect(_queue_layout)

func _update_state() -> void:
	super._update_state()
	if is_instance_valid(_save_button):
		_save_button.theme_type_variation = &"" if form_dirty else &"WorkshopPrimaryButton"
