extends CanvasLayer
## Render the outgoing view only during the short crossfade.

const SECONDS := 0.24

var _source: Camera3D
var _view: SubViewport
var _outgoing: Camera3D
var _picture: TextureRect
var _tween: Tween
var _finished: Callable
var _switched: Callable
var _next_mask: int
var _next_environment: Environment


func start(source: Camera3D, mask: int, environment: Environment, finished := Callable(), switched := Callable()) -> void:
	_source = source
	_finished = finished
	_switched = switched
	_next_mask = mask
	_next_environment = environment
	layer = 0
	_view = SubViewport.new()
	_view.world_3d = source.get_world_3d()
	_view.size = Vector2i(source.get_viewport().get_visible_rect().size).max(Vector2i(2, 2))
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_view.use_hdr_2d = source.get_viewport().use_hdr_2d
	_view.msaa_3d = source.get_viewport().msaa_3d
	add_child(_view)
	_outgoing = Camera3D.new()
	_outgoing.cull_mask = source.cull_mask
	_outgoing.environment = source.environment
	_outgoing.attributes = source.attributes
	_view.add_child(_outgoing)
	_outgoing.make_current()
	_sync_camera()

	_picture = TextureRect.new()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.texture = _view.get_texture()
	add_child(_picture)
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picture.hide()
	RenderingServer.frame_pre_draw.connect(_sync_camera)
	RenderingServer.frame_post_draw.connect(_begin_fade, CONNECT_ONE_SHOT)


func finish() -> void:
	if not is_instance_valid(_view) or is_queued_for_deletion(): return
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_picture.hide()
	_apply_destination()
	if is_instance_valid(_tween): _tween.kill()
	if _finished.is_valid(): _finished.call()
	queue_free()


func _begin_fade() -> void:
	if is_queued_for_deletion(): return
	_apply_destination()
	_picture.show()
	_tween = create_tween()
	_tween.tween_property(_picture, "modulate:a", 0.0, SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_callback(finish)


func _apply_destination() -> void:
	if not is_instance_valid(_source): return
	if _switched.is_valid():
		var switched := _switched
		_switched = Callable()
		switched.call()
	_source.cull_mask = _next_mask
	_source.environment = _next_environment


func _sync_camera() -> void:
	if not is_instance_valid(_source) or is_queued_for_deletion(): return
	copy_camera_pose(_source, _outgoing)


static func copy_camera_pose(source: Camera3D, destination: Camera3D) -> void:
	destination.global_transform = source.global_transform
	destination.projection = source.projection
	destination.fov = source.fov
	destination.size = source.size
	destination.near = source.near
	destination.far = source.far
	destination.keep_aspect = source.keep_aspect
	destination.h_offset = source.h_offset
	destination.v_offset = source.v_offset
	destination.frustum_offset = source.frustum_offset
