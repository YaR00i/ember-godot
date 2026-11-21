extends RefCounted
## Disposable geometry: each native index LOD references vertices carrying that
## level's colour. The renderer itself selects the colour; distance is not guessed.
const PALETTE=[Color("35b779"),Color("e6c84f"),Color("ed8b35"),Color("9470d8"),Color("4cc9d8"),Color("4c78d8"),Color("d36dc5"),Color("b293e4"),Color("98724e"),Color("e4b6ed"),Color("dab35a"),Color("f5e663"),Color("d96f27"),Color("613583"),Color("00a6a6"),Color("1c71d8"),Color("a347ba"),Color("8f6fc0"),Color("bd8555"),Color("77d4ef"),Color("99c1f1"),Color("c061cb"),Color("5c57a3"),Color("c9a227"),Color("a567d3"),Color("338f98"),Color("6269c9"),Color("a56b9e"),Color("e5d793"),Color("5896c4"),Color("7861b5"),Color("caba77")]
const MAX_VERTICES=350000

class Job extends RefCounted:
	var surfaces:Array=[]
	var names:PackedStringArray=[]
	var blend_mode=Mesh.BLEND_SHAPE_MODE_NORMALIZED
	var bounds:AABB
	var output:Array=[]
	var error=""
	var bytes=0
	func run()->void:
		for surface:Dictionary in surfaces:
			if surface.levels.size()>PALETTE.size():error="diagnostic palette needs more levels";return
			var input:Array=surface.arrays
			var count:int=input[Mesh.ARRAY_VERTEX].size()
			var order=PackedInt32Array()
			var shades=PackedColorArray()
			var indices:Array=[]
			for level in surface.levels.size():
				var index_remap:Dictionary={}
				var next=PackedInt32Array()
				for old:int in surface.levels[level].indices:
					if old<0 or old>=count:error="invalid source index";return
					if not index_remap.has(old):
						index_remap[old]=order.size();order.append(old);shades.append(PALETTE[level].srgb_to_linear())
					next.append(index_remap[old])
				indices.append(next)
			var arrays=expand(input,order,count)
			arrays[Mesh.ARRAY_COLOR]=shades;arrays[Mesh.ARRAY_INDEX]=indices[0]
			var lods:Dictionary={}
			for i in range(1,indices.size()):lods[surface.levels[i].error]=indices[i]
			var blends:Array=[]
			for shape:Array in surface.blends:blends.append(expand(shape,order,count))
			output.append({"arrays":arrays,"lods":lods,"blends":blends,"flags":surface.flags,"name":surface.name})
			bytes+=order.size()*80
	func expand(input:Array,order:PackedInt32Array,count:int)->Array:
		var result:Array=[];result.resize(Mesh.ARRAY_MAX)
		for channel in Mesh.ARRAY_MAX:
			if channel in [Mesh.ARRAY_INDEX,Mesh.ARRAY_COLOR] or input[channel]==null:continue
			var values=input[channel]
			if values.is_empty():continue
			if values.size()%count!=0:error="invalid source attribute stride";return result
			var stride:int=values.size()/count
			var expanded=values.duplicate();expanded.resize(order.size()*stride)
			var target=0
			for old:int in order:
				for j in stride:expanded[target]=values[old*stride+j];target+=1
			result[channel]=expanded
		return result

static func snapshot(source:Mesh)->Job:
	var job=Job.new();job.bounds=source.get_aabb()
	if not source is ArrayMesh and not source is PrimitiveMesh:job.error="unsupported mesh type";return job
	if source is ArrayMesh:
		job.blend_mode=source.blend_shape_mode
		for i in source.get_blend_shape_count():job.names.append(source.get_blend_shape_name(i))
	for surface in source.get_surface_count():
		if (source is ArrayMesh and source.surface_get_primitive_type(surface)!=Mesh.PRIMITIVE_TRIANGLES) or source is PointMesh:job.error="non triangle geometry";return job
		var arrays:Array=source.surface_get_arrays(surface) if source is ArrayMesh else source.get_mesh_arrays()
		var count:int=arrays[Mesh.ARRAY_VERTEX].size()
		if count==0 or count>MAX_VERTICES:job.error="diagnostic vertex limit";return job
		var base:PackedInt32Array=arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
		if base.is_empty():
			base.resize(count)
			for i in count:base[i]=i
		var levels:Array=[{"error":0.,"indices":base}]
		var flags=0;var blends:Array=[];var name=""
		if source is ArrayMesh:
			flags=source.surface_get_format(surface)
			name=source.surface_get_name(surface)
			blends=source.surface_get_blend_shape_arrays(surface)
			var stored:Array=source.get("_surfaces")[surface].get("lods",[])
			var stride=RenderingServer.mesh_surface_get_format_index_stride(flags,count)
			for i in range(0,stored.size(),2):
				var raw:PackedByteArray=stored[i+1]
				if stride not in [2,4] or raw.size()%stride!=0:job.error="unsupported native LOD encoding";return job
				var next=PackedInt32Array();next.resize(int(float(raw.size())/stride))
				for j in next.size():next[j]=raw.decode_u16(j*stride) if stride==2 else raw.decode_u32(j*stride)
				levels.append({"error":float(stored[i]),"indices":next})
		job.surfaces.append({"arrays":arrays,"levels":levels,"blends":blends,"flags":flags,"name":name})
	return job

static func publish(job:Job)->ArrayMesh:
	if not job.error.is_empty() or job.output.is_empty():return null
	var mesh=ArrayMesh.new();mesh.blend_shape_mode=job.blend_mode
	for name in job.names:mesh.add_blend_shape(name)
	for surface:Dictionary in job.output:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,surface.arrays,surface.blends,surface.lods,surface.flags)
		mesh.surface_set_name(mesh.get_surface_count()-1,surface.name)
	mesh.custom_aabb=job.bounds
	return mesh
