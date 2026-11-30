@tool
extends Node3D
const NativeBridge=preload("res://scripts/ember_terrain3d_bridge.gd")
var _editor_overrides:Array=[]
var _settings_before:Dictionary={}
var _configuring:=false
var _units:=1.0
func _init()->void:
	set("render_layers",NativeBridge.surface_render_layers(self))
## The real Terrain3D node stays editable/selectable in the saved scene. Ember's
## GPU material banks are rebuilt by MapLoader, never serialized as artwork.
func _validate_property(property:Dictionary)->void:
	if property.name in ["material","assets","render_layers"]:property.usage&=~PROPERTY_USAGE_STORAGE
	if property.name in ["material","assets","data_directory","region_size","vertex_spacing","save_16_bit","free_editor_textures","collision_mode","collision_layer","render_layers"]:
		property.usage|=PROPERTY_USAGE_READ_ONLY

func _enter_tree()->void:
	set("collision_mode",0)
	# Saved map children enter before the game's player camera is created.
	# Keep native snapping alive until that camera exists, then release this target.
	if not Engine.is_editor_hint():
		call("set_clipmap_target",self)
		set_process(DisplayServer.get_name()!="headless")
	hide()

func _process(_delta:float)->void:
	if Engine.is_editor_hint():set_process(false);return
	var camera:=get_viewport().get_camera_3d()
	if camera==null:return
	call("set_camera",camera)
	if call("get_clipmap_target")==self:call("set_clipmap_target",null)
	set_process(false)

func supports_editor_tool(tool:int)->bool:
	for name:String in ["SCULPT","HEIGHT","TEXTURE","COLOR","ROUGHNESS","HOLES"]:
		if tool==ClassDB.class_get_integer_constant("Terrain3DEditor",name):return true
	return false

func _override(control:Object,property:String,value:Variant)->void:
	_editor_overrides.append([weakref(control),property,control.get(property)])
	_set_ui_value(control,property,value)

func _set_ui_value(control:Object,property:String,value:Variant)->void:
	if property=="value" and control.has_method("set_value_no_signal"):control.call("set_value_no_signal",value)
	elif property=="button_pressed" and control is BaseButton:control.set_pressed_no_signal(value)
	else:control.set(property,value)

## Invoked by the Terrain3D editor plugin. The saved node also loads in export templates.
func adapt_editor_brush_data(data:Dictionary,plugin:Object)->void:
	_units=maxf(0.0001,float(get_parent().get("imported_tile_size")))
	for id:String in ["size","height"]:
		if not data.has(id):continue
		if not _configuring and not _editor_overrides.is_empty():plugin.set_setting("ember/terrain3d/"+id+"_m",data[id])
		data[id]=float(data[id])*_units

func adapt_editor_picked_value(tool:int,color:Color)->Color:
	if tool in [ClassDB.class_get_integer_constant("Terrain3DEditor","HEIGHT"),ClassDB.class_get_integer_constant("Terrain3DEditor","SCULPT")]:color.r/=_units
	return color

func configure_editor_ui(plugin:Object)->void:
	restore_editor_ui(plugin)
	_configuring=true
	_units=maxf(0.0001,float(get_parent().get("imported_tile_size")))
	for id:String in ["size","height"]:
		var slider:Control=plugin.ui.tool_settings.settings[id]
		var old_value:float=slider.get("value")
		_settings_before[id]=plugin.get_setting("terrain3d/tool_settings/"+id,old_value)
		for field:String in ["min_value","max_value","step"]:_override(slider,field,float(slider.get(field))/_units)
		_override(slider,"value",plugin.get_setting("ember/terrain3d/"+id+"_m",old_value/_units))
	for button:Node in plugin.ui.toolbar.get_children():
		if button is BaseButton and button.has_meta("Tool") and not supports_editor_tool(int(button.get_meta("Tool"))):
			_override(button,"disabled",true)
			_override(button,"tooltip_text","Этот инструмент ещё не связан со слоями карты Ember. Доступны лепка, высота, материалы, цвет, влажность и отверстия.")
	for id:String in ["auto_regions","enable_angle","dynamic_angle","enable_scale","angle","angle_picker","scale","scale_picker"]:
		var control:Control=plugin.ui.tool_settings.settings.get(id)
		if control==null:continue
		if control is BaseButton:
			if control.toggle_mode:_override(control,"button_pressed",false)
			_override(control,"disabled",true)
		for child:Node in control.find_children("*","Control",true,false):
			if child is BaseButton:_override(child,"disabled",true)
			elif child is LineEdit or child is SpinBox or child is Slider:_override(child,"editable",false)
		_override(control,"tooltip_text","Этот параметр не переносится в материалы Ember. Масштаб рисунка меняется в общей библиотеке материалов.")
	for list:Control in [plugin.asset_dock.texture_list,plugin.asset_dock.mesh_list]:
		for entry:Control in list._entries:
			if entry.resource==null:_override(entry,"visible",false)
			for button:BaseButton in [entry.button_clear,entry.button_edit]:
				_override(button,"disabled",true)
				_override(button,"tooltip_text","Слоты соответствуют библиотеке материалов Ember; здесь выбирается материал для кисти.")
	if not supports_editor_tool(plugin.editor.get_tool()):
		plugin.ui._on_tool_changed(ClassDB.class_get_integer_constant("Terrain3DEditor","SCULPT"),0)
	plugin.ui._on_setting_changed()
	_configuring=false

func restore_editor_ui(plugin:Object)->void:
	_configuring=true
	for entry:Array in _editor_overrides:
		var control:Object=entry[0].get_ref()
		if is_instance_valid(control):_set_ui_value(control,entry[1],entry[2])
	_editor_overrides.clear()
	for id:String in _settings_before:plugin.set_setting("terrain3d/tool_settings/"+id,_settings_before[id])
	_settings_before.clear();_configuring=false
