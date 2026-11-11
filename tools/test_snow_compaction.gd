extends "res://tools/test_wall_moss.gd"
const Surface := preload("res://scripts/ember_surface_cover.gd")
const Patch := preload("res://scripts/ember_grass_patch.gd")
const Detail := preload("res://scripts/ember_detail_scatter.gd")
const SnowRuntime := preload("res://scripts/ember_snow_runtime.gd")

class FootVisual extends Node3D:
	var actor: CharacterBody3D
	var skeleton: Skeleton3D
	var _gait_foot_bones: Array[int] = [0,1]
	var unit := 16.0
	var motion: AnimationPlayer
	var current_motion := "walk"
	var avatar: Node3D
	func _gait_contact_phase(_clip: String) -> float: return 0.0

func _run() -> void:
	print("SNOW_COMPACTION start")
	if DisplayServer.get_name()=="headless":quit(2);return
	var scene:=Node3D.new();scene.name="SnowCompactionFixture";root.add_child(scene);current_scene=scene
	var camera:=Camera3D.new();scene.add_child(camera)
	camera.look_at_from_position(Vector3(78,56,104),Vector3(64,5,32));camera.make_current()
	var light:=DirectionalLight3D.new();light.rotation_degrees=Vector3(-50,-25,0);scene.add_child(light)
	var map:=EmberMapLoader.new();map.name="Map";map.compact_ground_style=1
	var terrain:=_terrain();terrain.width=128
	for name in ["heights","top_materials","base_materials","cap_depths","water_levels","water_materials"]:
		var channel:Variant=terrain.get(name);channel.resize(8192);channel.fill(5 if name=="heights" else 1 if name in ["top_materials","base_materials","cap_depths"] else 0);terrain.set(name,channel)
	map.compact_terrain=terrain;scene.add_child(map);map.owner=scene
	var props:=Node3D.new();props.name="Props";map.add_child(props);props.owner=scene
	var terrain_deadline:=Time.get_ticks_msec()+30000
	while map._visual_surface_projection.pending_tile_count()>0 and Time.get_ticks_msec()<terrain_deadline:await process_frame
	var masks:Dictionary={}
	for y in Detail.CELLS:
		for x in Detail.CELLS:masks[Vector2i(x,y)]=200
	var patches:Array[Node3D]=[]
	for x in 2:
		var patch:=Patch.new();patch.name="Snow%d"%x;patch.detail_kind=Surface.SNOW;patch.painted_only=true
		patch.density_cells=masks;patch.position=Vector3(x*64,0,0);props.add_child(patch);patch.owner=scene;patches.append(patch)
	var deadline:=Time.get_ticks_msec()+30000
	while Time.get_ticks_msec()<deadline:
		if patches.all(func(p:Node3D):return p._folded_leaves!=null and p._folded_leaves.visible):break
		await process_frame
	_check(patches.all(func(p:Node3D):return p._folded_leaves!=null and p._folded_leaves.visible),"snow prepared on both sides of a seam")
	if map.get_node_or_null("SnowRuntime")==null:scene.free();quit(1);return
	var runtime:=map.get_node("SnowRuntime")
	print("SNOW_COMPACTION prepared")
	runtime.automatic_contacts=false
	var source:=terrain.heights.duplicate()
	var pressure_point:=Vector3(63.8,5,32)
	_check(runtime.apply_contact(pressure_point,Vector3.FORWARD,0)==2,"one foot presses both overlapping snow tiles")
	print("SNOW_COMPACTION stamped")
	deadline=Time.get_ticks_msec()+15000
	while Time.get_ticks_msec()<deadline:
		if runtime._records.values().all(func(r:Dictionary):return not r.building):break
		await process_frame
	for frame in 6:await process_frame
	print("SNOW_COMPACTION floor ready")
	await RenderingServer.frame_post_draw
	for record:Dictionary in runtime._records.values():
		_check(record.dense,"a touched nearby tile uses the dense native mesh")
		var actual:Image=record.gpu.get_image()
		var expected:Image=record.cpu
		var max_error:=0.0;var pressed:=0;var piled:=0
		for y in 256:
			for x in 256:
				var a:=actual.get_pixel(x,y);var b:=expected.get_pixel(x,y)
				max_error=maxf(max_error,maxf(absf(a.r-b.r),absf(a.g-b.g)))
				if a.r>0.5:pressed+=1
				if a.g>0.1:piled+=1
		_check(max_error<0.025 and pressed>15 and piled>10,"GPU depression/rim matches CPU across the seam: "+str([max_error,pressed,piled]))
	var mesh_before:Mesh=patches[0]._folded_leaves.mesh
	print("SNOW_COMPACTION GPU checked")
	var saved:Dictionary={}
	for id in runtime._records:saved[id]=runtime._records[id].cpu.get_data()
	_check(runtime.apply_contact(Vector3(64,17,32),Vector3.FORWARD,0)==0,"a higher support does not deform snow below")
	_check(runtime._records[patches[0].get_instance_id()].cpu.get_data()==saved[patches[0].get_instance_id()],"rejected contact changes no pressure")
	var old_camera:=camera.global_transform
	camera.position+=Vector3(1000,0,0)
	runtime.release_render_cache()
	_check(runtime.stats().gpu_patches==0,"release frees all pressure render allocations")
	for id in runtime._records:_check(runtime._records[id].cpu.get_data()==saved[id],"release keeps anchored backing data")
	camera.global_transform=old_camera;runtime._residency()
	for frame in 5:await process_frame
	await RenderingServer.frame_post_draw
	for id in runtime._records:
		var record:Dictionary=runtime._records[id]
		_check(record.gpu.get_image().get_data()==saved[id],"return uploads the exact old footprint field")
	runtime.apply_contact(Vector3(63.8,5,34),Vector3.FORWARD,1)
	_check(patches[0]._folded_leaves.mesh==mesh_before,"new steps change pressure, not mesh resources")
	_check(terrain.heights==source,"ground and collision source unchanged")
	var brush:=Brush.new();root.add_child(brush);brush.add_child(brush.build_panel());brush.select_kind(Surface.SNOW-1)
	var original_settings:=Vector2(Surface.Snow.cover_depth_m,Surface.Snow.cover_grain_m)
	brush._snow_depth.value=42;brush._snow_grain.value=2.2;brush._preview_snow()
	_check(is_equal_approx(patches[0]._folded_leaves.material_override.get_shader_parameter("snow_depth_m"),0.42),"thickness preview updates existing snow")
	brush._snow_history.undo()
	_check(is_equal_approx(patches[0]._folded_leaves.material_override.get_shader_parameter("snow_depth_m"),Surface.Snow.cover_depth_m),"undo restores thickness")
	brush._snow_history.redo();brush._save_snow("user://snow_compaction_preset.tres")
	var preset:=ResourceLoader.load("user://snow_compaction_preset.tres","",ResourceLoader.CACHE_MODE_IGNORE) as EmberCompactTerrainPattern
	_check(preset!=null and is_equal_approx(preset.cover_depth_m,0.42) and preset.validation_errors().is_empty(),"preset reopens with physical depth and grain")
	preset.cover_depth_m=NAN
	_check(not preset.validation_errors().is_empty(),"nonfinite thickness is rejected")
	preset.cover_depth_m=0.20;preset.cover_grain_m=0
	_check(not preset.validation_errors().is_empty(),"zero grain is rejected")
	brush.select_kind(0)
	_check(Surface.snow_preview==Vector2.ZERO,"switching brush discards snow preview")
	_check(brush.controls.density_per_m2.max_value==200.0,"leaving Snow restores other brush ranges")
	Surface.Snow.set("cover_depth_m",original_settings.x);Surface.Snow.set("cover_grain_m",original_settings.y);brush._reset_snow();brush.free()
	var noise:=FastNoiseLite.new()
	var dust:=Surface.finish(Vector2.ZERO,0.10,Surface.SNOW,noise)
	_check(dust.a>0.5 and dust.r<0.15 and Surface.snow_mass(dust.r)==0,"a weak brush retains loose powder without a solid bank")
	# Observe actual Skeleton3D poses and floor contact, not synthetic stride times.
	var actor:=CharacterBody3D.new();scene.add_child(actor);actor.position=Vector3(64,5.1,40)
	var collision:=CollisionShape3D.new();var capsule:=CapsuleShape3D.new();capsule.radius=0.5;capsule.height=3;collision.shape=capsule;collision.position.y=1.5;actor.add_child(collision)
	var visual:=FootVisual.new();visual.actor=actor;actor.add_child(visual)
	visual.skeleton=Skeleton3D.new();visual.add_child(visual.skeleton)
	for side in 2:
		visual.skeleton.add_bone("Foot%d"%side)
		visual.skeleton.set_bone_rest(side,Transform3D(Basis.IDENTITY,Vector3((-1 if side==0 else 1)*1.5,1.44,0)))
	visual.motion=AnimationPlayer.new();visual.add_child(visual.motion)
	var animation:=Animation.new();animation.length=1.0;var library:=AnimationLibrary.new();library.add_animation("walk",animation);visual.motion.add_animation_library("",library);visual.motion.play("walk");visual.motion.seek(0,true)
	await physics_frame;actor.velocity=Vector3.DOWN*5;actor.move_and_slide();await physics_frame;actor.move_and_slide()
	_check(actor.is_on_floor(),"pose fixture is physically supported")
	var stamps:int=runtime.contact_stamps;runtime._sample_feet(visual)
	_check(runtime.contact_stamps>stamps,"a real supported foot pose creates a print")
	stamps=runtime.contact_stamps;runtime._sample_feet(visual)
	_check(runtime.contact_stamps==stamps,"standing still does not repeatedly stamp")
	actor.position.y+=16;actor.velocity=Vector3.UP*10;await physics_frame;actor.move_and_slide();runtime._sample_feet(visual)
	_check(runtime.contact_stamps==stamps,"airborne feet create no print")
	# A save with live GPU fields must contain only authoring source data.
	scene.propagate_notification(Node.NOTIFICATION_EDITOR_PRE_SAVE)
	var packed:=PackedScene.new()
	_check(packed.pack(scene)==OK and ResourceSaver.save(packed,"user://snow_pressed_fixture.tscn")==OK,"save after walking")
	var text:=FileAccess.get_file_as_string("user://snow_pressed_fixture.tscn")
	_check(not "DrawableTexture2D" in text and not "SnowRuntime" in text and not "snow_pressure" in text,"runtime pressure and dense meshes are excluded from authoring save")
	scene.propagate_notification(Node.NOTIFICATION_EDITOR_POST_SAVE)
	var reopened:Node3D=(ResourceLoader.load("user://snow_pressed_fixture.tscn","",ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
	_check(reopened.get_node("Map/Props/Snow0").density_cells==masks and reopened.get_node("Map/Props/Snow1").density_cells==masks,"reopen retains both authored masks after footsteps")
	reopened.free()
	root.get_texture().get_image().save_png("user://snow_compaction_fixture.png")
	print("SNOW_COMPACTION stats=",runtime.stats())
	scene.free()
	print("SNOW_COMPACTION failures=",_failures)
	quit(1 if _failures else 0)
