uniform float sea_swash_available = 0.0;
uniform sampler2D sea_swash_info : filter_linear, repeat_disable;
uniform sampler2D sea_swash_state : filter_linear, repeat_disable;
uniform vec2 sea_swash_origin = vec2(0.0);
uniform vec2 sea_swash_extent = vec2(1.0);

vec4 coastal_info(vec2 world_point) {
	vec2 uv = (world_point - sea_swash_origin) / sea_swash_extent;
	if (sea_swash_available < 0.5 || any(lessThan(uv, vec2(0.0))) || any(greaterThanEqual(uv, vec2(1.0)))) { return vec4(0.0); }
	return texelFetch(sea_swash_info, ivec2(floor(world_point - sea_swash_origin)), 0);
}

vec4 coastal_smooth_info(vec2 world_point) {
	vec2 uv = (world_point - sea_swash_origin) / sea_swash_extent;
	if (sea_swash_available < 0.5 || any(lessThan(uv, vec2(0.0))) || any(greaterThanEqual(uv, vec2(1.0)))) { return vec4(0.0); }
	vec4 value = textureLod(sea_swash_info, uv, 0.0);
	// Sparse neighbours contain zeros. Interpolate only recorded heights and
	// distances, preserving the fractional coverage at the field boundary.
	if (value.a > 0.00001) { value.rgb /= value.a; }
	return value;
}

vec4 coastal_state(vec2 world_point) {
	vec2 uv = (world_point - sea_swash_origin) / sea_swash_extent;
	if (sea_swash_available < 0.5 || any(lessThan(uv, vec2(0.0))) || any(greaterThanEqual(uv, vec2(1.0)))) { return vec4(0.0); }
	return texelFetch(sea_swash_state, ivec2(floor(world_point - sea_swash_origin)), 0);
}

float coastal_wetness(vec2 world_point) {
	vec2 uv = (world_point - sea_swash_origin) / sea_swash_extent;
	if (sea_swash_available < 0.5 || any(lessThan(uv, vec2(0.0))) || any(greaterThanEqual(uv, vec2(1.0)))) { return 0.0; }
	return textureLod(sea_swash_state, uv, 0.0).b;
}

float coastal_surface(vec2 world_point) {
	vec2 uv = (world_point - sea_swash_origin) / sea_swash_extent;
	return textureLod(sea_swash_state, uv, 0.0).r;
}
