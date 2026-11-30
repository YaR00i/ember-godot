uniform sampler2D runoff_shore_lookup : filter_nearest, repeat_disable;
uniform vec4 runoff_shore_layout; // World origin, tile width and texels per metre.
uniform vec2 runoff_shore_atlas; // Slots per row and texels per slot.

vec4 runoff_shore_address(vec2 world_xz, vec2 atlas_size) {
	vec2 tile = (world_xz - runoff_shore_layout.xy) / runoff_shore_layout.z;
	ivec2 page = ivec2(floor(tile));
	ivec2 extent = textureSize(runoff_shore_lookup, 0);
	if (any(lessThan(page, ivec2(0))) || page.x >= extent.x || page.y >= extent.y - 1) {
		return vec4(0.0);
	}
	vec2 entry = texelFetch(runoff_shore_lookup, page, 0).rg;
	float slot = entry.r - 1.0;
	if (slot < 0.0) return vec4(0.0);
	vec2 corner = vec2(mod(slot, runoff_shore_atlas.x), floor(slot / runoff_shore_atlas.x)) * runoff_shore_atlas.y;
	vec2 texel = corner + fract(tile) * runoff_shore_layout.z * runoff_shore_layout.w + 2.5;
	return vec4(texel / atlas_size, 1.0, entry.g);
}

float runoff_shore_wet_blend(vec2 world_xz, int absent) {
	if (absent == 0) return 1.0;
	float tile_width = runoff_shore_layout.z;
	vec2 near_edge = fract((world_xz - runoff_shore_layout.xy) / tile_width) * tile_width;
	vec2 far_edge = vec2(tile_width) - near_edge;
	float distance_to_edge = tile_width;
	if ((absent & 1) != 0) distance_to_edge = min(distance_to_edge, near_edge.x);
	if ((absent & 2) != 0) distance_to_edge = min(distance_to_edge, far_edge.x);
	if ((absent & 4) != 0) distance_to_edge = min(distance_to_edge, near_edge.y);
	if ((absent & 8) != 0) distance_to_edge = min(distance_to_edge, far_edge.y);
	if ((absent & 16) != 0) distance_to_edge = min(distance_to_edge, length(near_edge));
	if ((absent & 32) != 0) distance_to_edge = min(distance_to_edge, length(vec2(far_edge.x, near_edge.y)));
	if ((absent & 64) != 0) distance_to_edge = min(distance_to_edge, length(vec2(near_edge.x, far_edge.y)));
	if ((absent & 128) != 0) distance_to_edge = min(distance_to_edge, length(far_edge));
	return smoothstep(0.0, 0.75, distance_to_edge);
}
