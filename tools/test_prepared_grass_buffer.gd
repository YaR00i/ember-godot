extends SceneTree
const Profile = preload("res://scripts/ember_grass_profile.gd")
const Cache = preload("res://scripts/ember_detail_preparation.gd")
const Storage = preload("res://scripts/prototypes/ember_derived_data_cache.gd")
var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func expect(value: bool, label: String) -> void:
	if not value: errors.append(label)

func run() -> void:
	var poses: Array[Transform3D] = []
	for i in 21:
		var axis := Vector3(1.0+i*0.1,2.0,0.5).normalized()
		poses.append(Transform3D(Basis(axis,float(i)*0.3),Vector3(float(i)*1.7,-0.2*i,6.1+i)))
	var mesh := BoxMesh.new()
	for amount in [0.0, 33.33333333333, 50.0, 100.0]:
		var settings := {"grass_amount":amount,"grass_width":2.25,"grass_height":0.7}
		var profile := Profile.buffer_profile(settings)
		var legacy := MultiMesh.new()
		legacy.transform_format = MultiMesh.TRANSFORM_3D
		legacy.mesh = mesh
		Profile.fill_native(legacy, poses, settings)
		var packed := MultiMesh.new()
		packed.transform_format = MultiMesh.TRANSFORM_3D
		packed.mesh = mesh
		var buffer := Profile.packed_buffer(poses, profile)
		packed.instance_count = buffer.size() / Profile.BUFFER_STRIDE
		if not buffer.is_empty(): packed.buffer = buffer
		expect(legacy.instance_count == packed.instance_count,"same density %s" % amount)
		for i in legacy.instance_count:
			expect(legacy.get_instance_transform(i).is_equal_approx(packed.get_instance_transform(i)), "same packed pose %s %s" % [amount,i])

	var profile := Profile.buffer_profile({"grass_amount":50.0,"grass_width":3.0,"grass_height":0.7})
	var looks := {0: poses, 1: poses, 2: poses}
	var prepared := Profile.prepared_record(looks, profile, 4096*64)
	var read: Variant = Profile.saved_buffer(prepared,0,poses.size(),profile)
	expect(read == Profile.packed_buffer(poses,profile), "prepared bytes round trip")
	expect(Profile.saved_buffer(prepared,0,poses.size(),Profile.UNSCALED)==null, "profile edits reject incompatible buffers")
	expect(not Profile.prepared_record(looks,profile,32).has("buffers"), "large payload falls back to placement records")
	var damaged: PackedFloat32Array = prepared.buffers[0].duplicate()
	damaged[0] = NAN
	prepared.buffers[0] = damaged
	expect(Profile.saved_buffer(prepared,0,poses.size(),profile)==null, "invalid float rejected")
	print("GRASS_BUFFER_TEST ", JSON.stringify({"pass":errors.is_empty(),"errors":errors}))
	quit(0 if errors.is_empty() else 1)

