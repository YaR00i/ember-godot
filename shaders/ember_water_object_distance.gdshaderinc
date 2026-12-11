// Shared metric footprint from EmberWaterSurfaceContacts. An optional
// reach avoids fetching the mesh atlas for distant fragments.
uniform sampler2D object_contact_distance_map : repeat_disable, filter_linear;
uniform vec4 object_shapes[8];
uniform vec2 object_shape_meta[8];
uniform int object_shape_count = 0;

float ember_water_object_distance(vec2 point, float units, float reach) {
	float closest = 1000.0;
	for (int i = 0; i < object_shape_count; i++) {
		vec4 shape = object_shapes[i];
		vec2 local = point - shape.xy;
		if (reach > 0.0 && max(abs(local.x), abs(local.y)) > length(shape.zw) + reach) continue;
		vec2 meta = object_shape_meta[i];
		float clearance;
		if (meta.x > 0.5 && meta.x <= 1.5) {
			clearance = (length(local) - shape.z) * units;
		} else {
			float cs = cos(meta.y);
			float sn = sin(meta.y);
			local = vec2(local.x * cs + local.y * sn, -local.x * sn + local.y * cs);
			vec2 outside = abs(local) - shape.zw;
			float extra = length(max(outside, vec2(0.0))) * units;
			if (meta.x > 1.5) {
				vec2 uv = clamp(local / (shape.zw * 2.0) + vec2(0.5), vec2(0.5 / 64.0), vec2(63.5 / 64.0));
				clearance = textureLod(object_contact_distance_map, vec2(uv.x, (float(i) + uv.y) / 8.0), 0.0).r + extra;
			} else {
				clearance = extra + min(max(outside.x, outside.y), 0.0) * units;
			}
		}
		closest = min(closest, clearance);
	}
	return closest;
}
