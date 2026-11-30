uniform bool _water_ownership_bound = false;
uniform bool _receiving_river = false;
uniform sampler2D _river_ownership : repeat_disable, filter_linear_mipmap;
uniform vec2 _river_ownership_origin;
uniform vec2 _river_ownership_span = vec2(1.0);

float river_handoff_height(float height, float sea) {
	if (!_receiving_river || !_water_ownership_bound) return height;
	float rise = max(0.0, height - sea);
	// At the mask boundary both meshes meet at the same rendered elevation.
	return sea + rise * smoothstep(0.024, 0.12, rise);
}

float river_handoff_nearby(vec2 at) {
	if (!_water_ownership_bound) return 0.0;
	vec2 uv = (at - _river_ownership_origin) / _river_ownership_span;
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) return 0.0;
	vec2 spacing = vec2(textureSize(_river_ownership, 0)) / _river_ownership_span;
	float lod = max(0.0, log2(max(spacing.x, spacing.y) * 0.8));
	return smoothstep(0.02, 0.24, textureLod(_river_ownership, uv, lod).r);
}

bool river_owns_surface(vec2 at) {
	if (!_water_ownership_bound) return false;
	vec2 uv = (at - _river_ownership_origin) / _river_ownership_span;
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThanEqual(uv, vec2(1.0)))) return false;
	return textureLod(_river_ownership, uv, 0.0).r >= 0.5;
}
